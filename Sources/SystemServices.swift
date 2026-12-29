import AppKit
import ApplicationServices
import ServiceManagement

/// 辅助功能权限。
enum AccessibilityPermission {
    static var isGranted: Bool { AXIsProcessTrusted() }

    /// 弹出系统的授权提示。系统只弹一次，之后调用没有效果。
    static func request() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// 系统的授权提示只弹一次，所以同时打开对应的设置页。
    static func guide() {
        request()
        openSettings()
    }

    private static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
    }
}

/// 开机启动。
enum LoginItem {
    private static var service: SMAppService { .mainApp }
    static var isEnabled: Bool { service.status == .enabled }

    /// 系统要求用户批准时不算错误，直接打开登录项设置页。
    static func toggle() throws {
        do {
            if isEnabled { try service.unregister() } else { try service.register() }
        } catch {
            if service.status != .requiresApproval { throw error }
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
