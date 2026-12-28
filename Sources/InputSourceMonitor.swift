import Carbon.HIToolbox
import Foundation

/// 当前输入法是否为系统的简体双拼。只在主线程使用。
final class InputSourceMonitor: NSObject {
    var onChange: (() -> Void)?

    static var isShuangpin: Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let p = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return false }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String == "com.apple.inputmethod.SCIM.Shuangpin"
    }

    func start() {
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(changed),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    @objc private func changed() { onChange?() }
}
