import AppKit

func showAlert(_ title: String, _ detail: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    runReturningFocus(alert)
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
