import AppKit
import SwiftUI

/// 承载键位图的悬浮窗：不获取焦点，不响应鼠标。
final class OverlayPanel: NSPanel {
    static let hoverOpacity: CGFloat = 0.25
    private var isFaded = false
    private var mouseMonitor: Any?

    init(scheme: Scheme) {
        let view = KeymapView(keymap: Keymap(scheme))
        super.init(contentRect: CGRect(origin: .zero, size: view.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating   // 低于输入法候选词窗口
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: view)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(at origin: CGPoint) {
        setFrameOrigin(origin)
        orderFrontRegardless()
        // 悬浮窗不接收鼠标事件，所以用全局监听判断鼠标是否移到上面。只在展示期间监听。
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
                self?.updateHover(mouse: NSEvent.mouseLocation)
            }
        }
        updateHover(mouse: NSEvent.mouseLocation)
    }

    func hide() {
        orderOut(nil)
        mouseMonitor.map(NSEvent.removeMonitor)
        mouseMonitor = nil
        isFaded = false
        alphaValue = 1
    }

    /// 鼠标在悬浮窗上时变淡，方便看清下面的内容。
    func updateHover(mouse: CGPoint) {
        let fade = isVisible && frame.contains(mouse)
        guard fade != isFaded else { return }
        isFaded = fade
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.12
            animator().alphaValue = fade ? Self.hoverOpacity : 1
        }
    }
}
