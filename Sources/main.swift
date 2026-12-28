import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = AppController()
controller.model.mode = UserDefaults.standard.bool(forKey: AppController.manualModeKey) ? .manual : .auto
app.delegate = controller
app.run()
