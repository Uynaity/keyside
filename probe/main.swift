// 定位验证程序（里程碑 1）。只读取控件的角色、位置和选区，不读取文字内容和窗口标题。
import AppKit
import ApplicationServices
import Carbon.HIToolbox

// MARK: - 日志

let logURL: URL = {
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--log"), i + 1 < args.count { return URL(fileURLWithPath: args[i + 1]) }
    return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("caret-probe.jsonl")
}()
FileManager.default.createFile(atPath: logURL.path, contents: nil)
let logHandle = try? FileHandle(forWritingTo: logURL)
let started = Date()

func log(_ kind: String, _ fields: [String: Any]) {
    var f = fields
    f["kind"] = kind
    f["t"] = (Date().timeIntervalSince(started) * 10).rounded() / 10
    guard let d = try? JSONSerialization.data(withJSONObject: f, options: [.sortedKeys]) else { return }
    logHandle?.write(d + Data("\n".utf8))
}

func str(_ r: CGRect?) -> String {
    guard let r else { return "-" }
    guard [r.minX, r.minY, r.width, r.height].allSatisfy({ $0.isFinite && abs($0) < 1e6 }) else { return "invalid" }
    return "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"
}

// MARK: - AX 读取

func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
func element(_ e: AXUIElement, _ name: String) -> AXUIElement? {
    guard let v = attr(e, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}
func rect(_ v: CFTypeRef?) -> CGRect? {
    guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
    var r = CGRect.zero
    return AXValueGetValue(v as! AXValue, .cgRect, &r) ? r : nil
}
func frame(_ e: AXUIElement) -> CGRect? {
    guard let p = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute),
          CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
    var o = CGPoint.zero, z = CGSize.zero
    guard AXValueGetValue(p as! AXValue, .cgPoint, &o), AXValueGetValue(s as! AXValue, .cgSize, &z) else { return nil }
    return CGRect(origin: o, size: z)
}
func param(_ e: AXUIElement, _ name: String, _ arg: CFTypeRef) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyParameterizedAttributeValue(e, name as CFString, arg, &v) == .success ? v : nil
}
func selection(_ e: AXUIElement) -> CFRange? {
    guard let v = attr(e, kAXSelectedTextRangeAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
    var r = CFRange()
    return AXValueGetValue(v as! AXValue, .cfRange, &r) ? r : nil
}
func bounds(_ e: AXUIElement, _ loc: Int, _ len: Int) -> CGRect? {
    var r = CFRange(location: loc, length: len)
    guard let a = AXValueCreate(.cfRange, &r) else { return nil }
    return rect(param(e, kAXBoundsForRangeParameterizedAttribute, a))
}
func settable(_ e: AXUIElement, _ name: String) -> Bool {
    var b: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(e, name as CFString, &b) == .success && b.boolValue
}

/// 高度合理，且中点落在控件边框内，才算可用的光标矩形。
func plausible(_ r: CGRect?, in f: CGRect?) -> Bool {
    guard let r, r.minX.isFinite, r.minY.isFinite, r.height > 4, r.height < 200 else { return false }
    guard let f, f.width > 0, f.height > 0 else { return true }
    return f.insetBy(dx: -6, dy: -6).contains(CGPoint(x: r.midX, y: r.midY))
}

struct Sample {
    var role = "-", subrole = "-"
    var isTarget = false
    var rangeWritable = false
    var frame: CGRect?, caret: CGRect?
    var a: CGRect?, b: CGRect?, c: CGRect?
    var level = "无焦点元素"
}

func sample(app: AXUIElement) -> Sample {
    var s = Sample()
    guard let e = element(app, kAXFocusedUIElementAttribute) else { return s }
    AXUIElementSetMessagingTimeout(e, 0.25)
    s.role = attr(e, kAXRoleAttribute) as? String ?? "-"
    s.subrole = attr(e, kAXSubroleAttribute) as? String ?? "-"
    s.frame = frame(e)
    s.rangeWritable = settable(e, kAXSelectedTextRangeAttribute)
    s.isTarget = ["AXTextField", "AXTextArea", "AXComboBox"].contains(s.role) || s.rangeWritable
    guard s.isTarget else { s.level = "非输入目标"; return s }

    if let r = selection(e) {
        s.a = bounds(e, r.location, r.length)
        if r.length == 0, r.location > 0, let p = bounds(e, r.location - 1, 1) {
            s.b = CGRect(x: p.maxX, y: p.minY, width: 1, height: p.height)
        }
    }
    if let m = attr(e, "AXSelectedTextMarkerRange") { s.c = rect(param(e, "AXBoundsForTextMarkerRange", m)) }

    if plausible(s.a, in: s.frame) { s.caret = s.a; s.level = "1A" }
    else if plausible(s.b, in: s.frame) { s.caret = s.b; s.level = "1B" }
    else if plausible(s.c, in: s.frame) { s.caret = s.c; s.level = "1C" }
    else if let f = s.frame, f.width > 0, f.height > 0 { s.level = f.height <= 200 ? "2" : "3（控件过大）" }
    else { s.level = "3" }
    return s
}

// MARK: - 屏幕上的描边

final class Outline {
    let panel: NSPanel
    init(_ color: NSColor) {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let v = NSView()
        v.wantsLayer = true
        v.layer?.borderColor = color.cgColor
        v.layer?.borderWidth = 2
        panel.contentView = v
    }
    /// 传入 AX 坐标（主屏左上角为原点）
    func show(_ r: CGRect?) {
        guard let r, let primary = NSScreen.screens.first else { panel.orderOut(nil); return }
        let g = r.insetBy(dx: -3, dy: -3)
        panel.setFrame(CGRect(x: g.minX, y: primary.frame.height - g.maxY, width: max(g.width, 6), height: g.height), display: true)
        panel.orderFrontRegardless()
    }
}

// MARK: - 主程序

func axCallback(_ o: AXObserver, _ e: AXUIElement, _ name: CFString, _ ctx: UnsafeMutableRawPointer?) {
    guard let ctx else { return }
    Unmanaged<Probe>.fromOpaque(ctx).takeUnretainedValue().counts[name as String, default: 0] += 1
}

final class Probe: NSObject, NSApplicationDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let caretBox = Outline(.systemRed), frameBox = Outline(.systemBlue)
    var counts: [String: Int] = [:]
    var observer: AXObserver?
    var current: NSRunningApplication?
    var axApp: AXUIElement?
    var lastSignature = ""
    var stuck = 0
    var toggled: [pid_t: [String]] = [:]      // 改过的 AX 开关，退出时还原
    var seenWindows = Set<String>()
    var wasTrusted = false

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu()
        menu.addItem(withTitle: "退出并还原", action: #selector(quit), keyEquivalent: "q").target = self
        status.menu = menu
        status.button?.title = "待授权"
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        log("start", ["trusted": AXIsProcessTrustedWithOptions(opts),
                      "screens": NSScreen.screens.map { str($0.frame) }])
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
    }

    @objc func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ n: Notification) {
        flushCounts()
        for (pid, names) in toggled {
            let e = AXUIElementCreateApplication(pid)
            for name in names { AXUIElementSetAttributeValue(e, name as CFString, kCFBooleanFalse) }
        }
        log("stop", [:])
        try? logHandle?.close()
    }

    func flushCounts() {
        guard let a = current else { return }
        log("notifications", ["app": a.bundleIdentifier ?? "?", "counts": counts])
        counts = [:]
    }

    func attach(_ a: NSRunningApplication) {
        flushCounts()
        if let o = observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes) }
        observer = nil
        current = a; stuck = 0; lastSignature = ""
        let e = AXUIElementCreateApplication(a.processIdentifier)
        AXUIElementSetMessagingTimeout(e, 0.25)
        axApp = e
        var o: AXObserver?
        guard AXObserverCreate(a.processIdentifier, axCallback, &o) == .success, let o else {
            log("observer", ["app": a.bundleIdentifier ?? "?", "error": "create"]); return
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        var results: [String: Int] = [:]
        for name in [kAXFocusedUIElementChangedNotification, kAXSelectedTextChangedNotification,
                     kAXWindowMovedNotification, kAXWindowResizedNotification] {
            results[name] = Int(AXObserverAddNotification(o, e, name as CFString, ctx).rawValue)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes)
        observer = o
        log("observer", ["app": a.bundleIdentifier ?? "?", "add": results])
    }

    func tick() {
        guard AXIsProcessTrusted() else { status.button?.title = "待授权"; return }
        if !wasTrusted { wasTrusted = true; log("trusted", [:]) }
        guard let a = NSWorkspace.shared.frontmostApplication, a.processIdentifier != getpid() else { return }
        if a.processIdentifier != current?.processIdentifier { attach(a) }
        guard let axApp else { return }

        let s = sample(app: axApp)
        status.button?.title = "定位 \(s.level)"
        caretBox.show(s.caret)
        frameBox.show(s.isTarget ? s.frame : nil)

        let source = inputSource()
        let typing = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 1
        let signature = [s.role, s.subrole, s.level, source, str(s.frame)].joined(separator: "|")
        if signature != lastSignature || (typing && s.caret != nil) {
            lastSignature = signature
            log("sample", ["app": a.bundleIdentifier ?? "?", "role": s.role, "subrole": s.subrole,
                           "target": s.isTarget, "rangeWritable": s.rangeWritable, "level": s.level,
                           "frame": str(s.frame), "A": str(s.a), "B": str(s.b), "C": str(s.c),
                           "typing": typing, "source": source, "toggled": toggled[a.processIdentifier] ?? []])
        }
        if typing { recordNearbyWindows(app: a, near: s.caret ?? s.frame) }

        // 正在打字却拿不到光标，持续约 2 秒后依次尝试两个开关
        stuck = (typing && s.caret == nil) ? stuck + 1 : (typing ? 0 : stuck)
        if stuck >= 4 {
            stuck = 0
            let tried = toggled[a.processIdentifier] ?? []
            if let name = ["AXManualAccessibility", "AXEnhancedUserInterface"].first(where: { !tried.contains($0) }) {
                let r = AXUIElementSetAttributeValue(axApp, name as CFString, kCFBooleanTrue)
                toggled[a.processIdentifier] = tried + [name]
                log("toggle", ["app": a.bundleIdentifier ?? "?", "name": name, "result": Int(r.rawValue), "before": s.level])
            }
        }
    }

    func inputSource() -> String {
        guard let s = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return "?" }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
    }

    /// 记录光标附近的浮层窗口（候选词窗口），只记所属进程、层级和边框
    func recordNearbyWindows(app: NSRunningApplication, near: CGRect?) {
        guard let near, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        let zone = near.insetBy(dx: -500, dy: -200)
        for w in list {
            guard let layer = w[kCGWindowLayer as String] as? Int, layer > 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(), pid != app.processIdentifier,
                  let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d),
                  r.height > 10, r.height < 500, r.width < 1200, zone.intersects(r) else { continue }
            let owner = w[kCGWindowOwnerName as String] as? String ?? "?"
            let key = "\(owner)|\(layer)|\(str(r))|\(app.processIdentifier)"
            guard seenWindows.insert(key).inserted else { continue }
            log("window", ["app": app.bundleIdentifier ?? "?", "owner": owner, "layer": layer, "bounds": str(r), "near": str(near)])
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let probe = Probe()
app.delegate = probe
app.run()
