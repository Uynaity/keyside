import AppKit

/// 菜单栏图标和菜单。只负责显示，状态由外部在打开菜单时提供。
final class StatusMenu: NSObject, NSMenuDelegate {
    struct State {
        let isPanelVisible: Bool
        let mode: VisibilityModel.Mode
        let shortcut: Shortcut
        let isShortcutRegistered: Bool
        let isTrusted: Bool
    }

    let menu = NSMenu()
    private let currentState: () -> State
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let toggleItem: ActionItem
    private let autoItem: ActionItem
    private let loginItem: ActionItem
    private let permissionItem: ActionItem

    init(currentState: @escaping () -> State, onToggle: @escaping () -> Void,
         onToggleMode: @escaping () -> Void, onChangeShortcut: @escaping () -> Void) {
        self.currentState = currentState
        toggleItem = ActionItem("", onToggle)
        autoItem = ActionItem("自动展示", onToggleMode)
        loginItem = ActionItem("开机启动") {
            do { try LoginItem.toggle() } catch { showAlert("无法更改开机启动", error.localizedDescription) }
        }
        // 系统的授权提示只弹一次，所以同时打开对应的设置页
        permissionItem = ActionItem("授予辅助功能（无障碍）权限…") {
            AccessibilityPermission.request()
            AccessibilityPermission.openSettings()
        }
        super.init()

        menu.delegate = self
        menu.items = [
            toggleItem,
            autoItem,
            .separator(),
            ActionItem("修改快捷键…", onChangeShortcut),
            loginItem,
            .separator(),
            permissionItem,
            NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""),
        ]
        statusItem.menu = menu
        statusItem.button?.image = .menuBarIcon
        statusItem.button?.imagePosition = .imageLeading
    }

    /// 未授权时在图标旁直接写出来，避免误以为已经生效
    func showPermission(isTrusted: Bool) { statusItem.button?.title = isTrusted ? "" : "未授权" }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let state = currentState(), shortcut = state.shortcut
        toggleItem.title = state.isPanelVisible ? "隐藏键位图" : "显示键位图"
        toggleItem.keyEquivalent = ""
        toggleItem.keyEquivalentModifierMask = shortcut.cocoaModifiers
        if !state.isShortcutRegistered {
            toggleItem.title += "（\(shortcut.display) 被占用）"
        } else if let key = shortcut.menuKeyEquivalent {
            toggleItem.keyEquivalent = key
        } else {
            toggleItem.title += "（\(shortcut.display)）"
        }
        autoItem.state = state.mode == .auto ? .on : .off
        loginItem.state = LoginItem.isEnabled ? .on : .off
        permissionItem.isHidden = state.isTrusted
    }
}

/// 点击时执行闭包的菜单项。
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError("不从 nib 加载") }

    @objc private func run() { handler() }
}
