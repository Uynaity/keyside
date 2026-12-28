import AppKit

extension NSImage {
    /// app 图标的单色版：光标 + 键帽。模板图，颜色由系统按菜单栏深浅决定。
    static let menuBarIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSBezierPath(roundedRect: NSRect(x: 1.5, y: 2, width: 2, height: 14), xRadius: 1, yRadius: 1).fill()
            let key = NSBezierPath(roundedRect: NSRect(x: 6.25, y: 3.25, width: 10.5, height: 11.5), xRadius: 3, yRadius: 3)
            key.lineWidth = 1.5
            key.stroke()
            NSBezierPath(roundedRect: NSRect(x: 8.5, y: 7, width: 6, height: 5.5), xRadius: 1.5, yRadius: 1.5).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "键畔"
        return image
    }()
}
