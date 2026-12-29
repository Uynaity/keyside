import AppKit
import SwiftUI

/// 承载键位图的悬浮窗：不获取焦点。平时只有锁按钮响应鼠标，锁定后可以拖动。
final class OverlayPanel: NSPanel {
    static let hoverOpacity: CGFloat = 0.25
    private var isFaded = false
    private var mouseMonitor: Any?
    private(set) var scheme: Scheme
    private let keymapView: NSHostingView<KeymapView>
    let lockButton = LockButton()
    var onToggleLock: () -> Void = {}
    var isLocked = false {
        didSet {
            lockButton.isLocked = isLocked
            updateHover(mouse: NSEvent.mouseLocation)
        }
    }

    init(scheme: Scheme) {
        self.scheme = scheme
        let view = KeymapView(keymap: Keymap(scheme))
        keymapView = NSHostingView(rootView: view)
        super.init(contentRect: CGRect(origin: .zero, size: view.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating   // 低于输入法候选词窗口
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        allowsToolTipsWhenApplicationIsInactive = true

        let content = OverlayContentView(frame: CGRect(origin: .zero, size: view.size))
        keymapView.frame = content.bounds
        keymapView.autoresizingMask = [.width, .height]
        lockButton.frame = LockButton.frame(in: view.size)
        lockButton.autoresizingMask = [.minXMargin, .maxYMargin]
        lockButton.target = self
        lockButton.action = #selector(lockClicked)
        content.addSubview(keymapView)
        content.addSubview(lockButton)
        contentView = content
    }

    @objc private func lockClicked() { onToggleLock() }

    /// 换方案时重画键位图。用到分号键的方案更宽。
    func use(_ new: Scheme) {
        guard new != scheme else { return }
        scheme = new
        let view = KeymapView(keymap: Keymap(new))
        keymapView.rootView = view
        setContentSize(view.size)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(at origin: CGPoint) {
        setFrameOrigin(origin)
        orderFrontRegardless()
        // 点击穿透时收不到鼠标事件，所以用全局监听判断鼠标是否移到上面。只在展示期间监听。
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

    /// 鼠标在悬浮窗上时变淡，方便看清下面的内容。移到锁按钮上时恢复，并且只在这时接收点击。锁定时始终不变淡、不穿透。
    func updateHover(mouse: CGPoint) {
        let isOnLock = isVisible && convertToScreen(lockButton.frame).contains(mouse)
        ignoresMouseEvents = !(isLocked || isOnLock)
        let fade = isVisible && !isLocked && !isOnLock && frame.contains(mouse)
        guard fade != isFaded else { return }
        isFaded = fade
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.12
            animator().alphaValue = fade ? Self.hoverOpacity : 1
        }
    }
}

/// 悬浮窗的内容：键位图上叠一个锁按钮。锁定后按住任意位置都能拖动。
private final class OverlayContentView: NSView {
    private var panel: OverlayPanel? { window as? OverlayPanel }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // 不穿透时全局监听收不到悬浮窗上的鼠标移动，由这里接替
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError("不从 nib 加载") }

    override func mouseEntered(with event: NSEvent) { panel?.updateHover(mouse: NSEvent.mouseLocation) }
    override func mouseMoved(with event: NSEvent) { panel?.updateHover(mouse: NSEvent.mouseLocation) }
    override func mouseExited(with event: NSEvent) { panel?.updateHover(mouse: NSEvent.mouseLocation) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is LockButton ? hit : self
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if panel?.isLocked == true { panel?.performDrag(with: event) }
    }
}

/// 键盘右下角空位里的单色锁按钮。
final class LockButton: NSButton {
    private static let side: CGFloat = 28

    static func frame(in size: CGSize) -> CGRect {
        CGRect(x: size.width - KeymapView.padding - side, y: KeymapView.padding, width: side, height: side)
    }

    var isLocked = false { didSet { refresh() } }

    init() {
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        contentTintColor = .secondaryLabelColor
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("不从 nib 加载") }

    /// 悬浮窗从不是活跃窗口，第一次点击就要生效
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func refresh() {
        let title = isLocked ? "解锁" : "锁定，保持显示并可拖动"
        image = NSImage(systemSymbolName: isLocked ? "lock.fill" : "lock.open.fill", accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .medium))
        toolTip = title
        setAccessibilityLabel(title)
    }
}
