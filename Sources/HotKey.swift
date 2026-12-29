import Carbon.HIToolbox

/// 全局快捷键。用 Carbon 注册，不需要“输入监控”权限。
final class HotKey {
    private static let signature: OSType = 0x4B53_4445   // 'KSDE'
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    /// 快捷键已被占用时返回 nil。
    init?(_ shortcut: Shortcut, action: @escaping () -> Void) {
        self.action = action
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers),
                                         EventHotKeyID(signature: Self.signature, id: 1),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &hotKey)
        guard status == noErr else { return nil }

        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        if let handler { RemoveEventHandler(handler) }
        if let hotKey { UnregisterEventHotKey(hotKey) }
    }
}
