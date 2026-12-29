import Foundation

/// 决定悬浮窗是否展示。规则见 docs/development.md 2.1 节。
struct VisibilityModel {
    enum Mode { case auto, manual }

    var mode: Mode = .auto
    var isShuangpin = false
    var isSecure = false
    private(set) var target: Int?
    private(set) var dismissedTarget: Int?   // 被临时隐藏的输入目标
    private(set) var isForced = false        // 手动展示中

    /// 自动模式下正在用双拼：一有输入目标就要展示
    var isAutoArmed: Bool { mode == .auto && isShuangpin }
    private var autoEligible: Bool { isAutoArmed && target != nil && !isSecure }
    private var autoVisible: Bool { autoEligible && target != dismissedTarget }
    var isVisible: Bool { isForced || autoVisible }
    /// 是否有可能展示。不可能时不读焦点、不查窗口，减少后台开销。
    var needsTracking: Bool { isForced || isAutoArmed }

    mutating func setTarget(_ new: Int?) {
        guard new != target else { return }
        if target != nil { isForced = false }   // 从“没有目标”变为“有目标”时保留手动展示
        dismissedTarget = nil
        target = new
    }

    mutating func appSwitched() { isForced = false }

    mutating func hotKeyPressed() {
        if isVisible {
            if autoVisible { dismissedTarget = target }
            isForced = false
        } else if autoEligible {
            dismissedTarget = nil
        } else {
            isForced = true
        }
    }
}

// MARK: 保存

extension VisibilityModel.Mode {
    private static let defaultsKey = "manualMode"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        defaults.bool(forKey: defaultsKey) ? .manual : .auto
    }
    func save(to defaults: UserDefaults = .standard) {
        defaults.set(self == .manual, forKey: Self.defaultsKey)
    }
}
