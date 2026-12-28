import AppKit
import Carbon.HIToolbox

/// 录制新快捷键的对话框。
enum ShortcutRecorder {
    /// 返回新的快捷键；取消时返回 nil。
    static func run(current: Shortcut) -> Shortcut? {
        let (alert, field) = makeAlert(current: current)
        switch runReturningFocus(alert) {
        case .alertFirstButtonReturn: return field.shortcut
        case .alertThirdButtonReturn: return .standard
        default: return nil
        }
    }

    static func makeAlert(current: Shortcut) -> (NSAlert, RecorderField) {
        let field = RecorderField(shortcut: current)
        let alert = NSAlert()
        alert.messageText = "按下新的快捷键"
        alert.accessoryView = field
        let save = alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "恢复默认")
        field.onChange = { save.isEnabled = $0.problem == nil }
        alert.window.initialFirstResponder = field
        return (alert, field)
    }
}

/// 显示对话框，关闭后把焦点还给原来的 app。
@discardableResult
func runReturningFocus(_ alert: NSAlert) -> NSApplication.ModalResponse {
    let previous = NSWorkspace.shared.frontmostApplication
    NSApp.activate()
    let response = alert.runModal()
    if let previous, previous.processIdentifier != getpid() {
        NSApp.yieldActivation(to: previous)
        previous.activate()
    }
    return response
}

final class RecorderField: NSView {
    private(set) var shortcut: Shortcut
    var onChange: ((Shortcut) -> Void)?
    private let label = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")

    init(shortcut: Shortcut) {
        self.shortcut = shortcut
        super.init(frame: CGRect(x: 0, y: 0, width: 230, height: 62))
        label.font = .systemFont(ofSize: 22, weight: .medium)
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .systemRed
        for (view, y, height) in [(label, 26.0, 30.0), (hint, 2.0, 16.0)] {
            view.frame = CGRect(x: 0, y: y, width: 230, height: height)
            view.alignment = .center
            addSubview(view)
        }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    // 带修饰键的组合先走这里，拦下来以免触发菜单或按钮
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, !isPlain(event) else { return false }
        record(event)
        return true
    }
    override func keyDown(with event: NSEvent) {
        isPlain(event) ? super.keyDown(with: event) : record(event)
    }

    /// 单独的回车和 Esc 留给“保存”和“取消”
    private func isPlain(_ event: NSEvent) -> Bool {
        event.modifierFlags.intersection([.control, .option, .shift, .command]).isEmpty
            && [kVK_Return, kVK_ANSI_KeypadEnter, kVK_Escape].contains(Int(event.keyCode))
    }

    func record(_ event: NSEvent) {
        shortcut = Shortcut(event: event)
        refresh()
        onChange?(shortcut)
    }

    private func refresh() {
        label.stringValue = shortcut.display
        hint.stringValue = shortcut.problem ?? ""
    }
}
