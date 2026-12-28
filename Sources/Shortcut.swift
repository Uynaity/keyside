import AppKit
import Carbon.HIToolbox

/// 一个快捷键组合。modifiers 用 Carbon 的取值。
struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: Int
    var label: String   // 主键的显示名

    static let standard = Shortcut(keyCode: kVK_ANSI_K, modifiers: controlKey | optionKey, label: "K")

    init(keyCode: Int, modifiers: Int, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    init(event: NSEvent) {
        var m = 0
        for (flag, carbon) in Self.flags where event.modifierFlags.contains(flag) { m |= carbon }
        let code = Int(event.keyCode)
        let base = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        self.init(keyCode: code, modifiers: m, label: Self.names[code] ?? (base.isEmpty ? "键 \(code)" : base))
    }

    var display: String {
        Self.flags.filter { modifiers & $0.1 != 0 }.map { Self.symbols[$0.1]! }.joined() + label
    }

    var cocoaModifiers: NSEvent.ModifierFlags {
        Self.flags.filter { modifiers & $0.1 != 0 }.reduce(into: []) { $0.insert($1.0) }
    }

    /// 全局快捷键会抢走其他 app 的按键，所以要求包含 ⌃ 或 ⌥，单独的功能键除外。返回 nil 表示可用。
    var problem: String? {
        if modifiers & (controlKey | optionKey) == 0, !Self.functionKeys.contains(keyCode) { return "需要包含 ⌃ 或 ⌥" }
        if isUsedBySystem { return "\(display) 已被系统快捷键占用" }
        return nil
    }

    private var isUsedBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        let mask = cmdKey | shiftKey | optionKey | controlKey
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true
                && $0[kHISymbolicHotKeyCode] as? Int == keyCode
                && (($0[kHISymbolicHotKeyModifiers] as? Int) ?? 0) & mask == modifiers
        }
    }

    // MARK: 保存

    private static let defaultsKey = "shortcut"
    static func load(from defaults: UserDefaults = .standard) -> Shortcut {
        defaults.data(forKey: defaultsKey).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
    }
    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.defaultsKey)
    }

    // 按 macOS 的习惯顺序：⌃⌥⇧⌘
    private static let flags: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
    private static let symbols = [controlKey: "⌃", optionKey: "⌥", shiftKey: "⇧", cmdKey: "⌘"]
    private static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                                       kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
    private static let names: [Int: String] = {
        var n = [kVK_Space: "空格", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
                 kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                 kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]
        for (i, code) in functionKeys.enumerated() { n[code] = "F\(i + 1)" }
        return n
    }()
}
