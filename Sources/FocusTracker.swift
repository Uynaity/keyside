import AppKit
import ApplicationServices

/// 当前焦点元素的信息，屏幕坐标（左上角为原点）。只含类型和位置，不含文字内容。
struct FocusSnapshot {
    var pid: pid_t
    var element: AXUIElement?
    var role = "-"
    var isEditable = false
    var isSecure = false
    var control: CGRect?
    var caret: CGRect?
}

/// 用辅助功能 API 跟踪前台 app 的焦点元素。AX 调用都在专用队列上，结果回到主线程。
final class FocusTracker {
    var onSnapshot: ((FocusSnapshot) -> Void)?
    /// 是否允许为 Electron app 打开界面元素（只在需要时打开，减少对目标 app 的影响）
    var enablesElectron = false

    private let queue = DispatchQueue(label: "focus-tracker")
    private var pid: pid_t = 0                 // 主线程
    private var isElectron = false             // 主线程
    private var isWord = false                 // 主线程
    private var word: (root: AXUIElement, text: AXUIElement)?   // 专用队列：Word 当前窗口里真正的正文元素
    private var isRefreshing = false, needsRefresh = false
    private var observer: AXObserver?
    private var enabledPIDs = Set<pid_t>()     // 主线程，退出时还原

    init() { AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25) }

    // MARK: 主线程接口

    func attach(to app: NSRunningApplication) {
        detach()
        pid = app.processIdentifier
        isElectron = app.bundleURL.map(Self.isElectron) ?? false
        isWord = app.bundleIdentifier == "com.microsoft.Word"
        guard AXIsProcessTrusted() else { return }
        observe(pid: pid, attempt: 1)
        refresh()
        // 刚激活的 app 可能还没准备好界面元素
        for delay in [0.3, 1, 2.5] {
            let expected = pid
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                if self?.pid == expected { self?.refresh() }
            }
        }
    }

    func refresh() {
        guard pid != 0, AXIsProcessTrusted() else { return }
        if isRefreshing { needsRefresh = true; return }
        isRefreshing = true
        let pid = pid, isWord = isWord
        if isElectron, enablesElectron, enabledPIDs.insert(pid).inserted {
            queue.async { [self] in
                let responded = Self.setElementsExposed(pid, true)
                DispatchQueue.main.async { [self] in
                    // 有些 app 要过两三秒才给出界面元素；app 刚启动时还不响应，1 秒后重试
                    for delay in responded ? [1, 2.5, 4] : [1] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
                            if !responded { enabledPIDs.remove(pid) }
                            if self.pid == pid { refresh() }
                        }
                    }
                }
            }
        }
        queue.async { [self] in   // 与 app 同生命周期
            let snapshot = isWord ? readWord(pid: pid) : Self.read(pid: pid)
            DispatchQueue.main.async { [self] in
                isRefreshing = false
                if pid == self.pid { onSnapshot?(snapshot) }
                if needsRefresh { needsRefresh = false; refresh() }
            }
        }
    }

    func restoreElectronApps() {
        let pids = enabledPIDs
        queue.sync { pids.forEach { Self.setElementsExposed($0, false) } }
    }

    private func detach() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
    }

    private func observe(pid: pid_t, attempt: Int) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        queue.async { [self] in
            var created: AXObserver?
            let app = AXUIElementCreateApplication(pid)
            var ok = AXObserverCreate(pid, { _, _, _, context in
                Unmanaged<FocusTracker>.fromOpaque(context!).takeUnretainedValue().refresh()
            }, &created) == .success
            if let created {
                for name in [kAXFocusedUIElementChangedNotification, kAXSelectedTextChangedNotification,
                             kAXWindowMovedNotification, kAXWindowResizedNotification] {
                    let result = AXObserverAddNotification(created, app, name as CFString, context)
                    if result == .cannotComplete { ok = false }   // app 刚启动，稍后重试
                }
            }
            DispatchQueue.main.async { [self] in
                guard self.pid == pid else { return }
                if ok, let created {
                    detach()
                    observer = created
                    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
                } else if attempt < 5 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                        if self?.pid == pid { self?.observe(pid: pid, attempt: attempt + 1) }
                    }
                }
            }
        }
    }

    // MARK: AX 读取（专用队列）

    /// ChatGPT 把框架改了名，所以再看 Electron 打包时写进 Info.plist 的键。
    static func isElectron(_ bundle: URL) -> Bool {
        FileManager.default.fileExists(atPath: bundle.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
            || Bundle(url: bundle)?.object(forInfoDictionaryKey: "ElectronAsarIntegrity") != nil
    }

    /// 返回 app 是否响应了请求。
    @discardableResult
    private static func setElementsExposed(_ pid: pid_t, _ on: Bool) -> Bool {
        let app = AXUIElementCreateApplication(pid), value = on ? kCFBooleanTrue! : kCFBooleanFalse!
        // ChatGPT 的内核不支持第一个开关，只认 Chromium 自带的这个；它即使生效也返回错误码
        var result = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, value)
        if result == .attributeUnsupported {
            result = AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, value)
        }
        return result != .cannotComplete
    }

    private static func read(pid: pid_t) -> FocusSnapshot {
        var s = FocusSnapshot(pid: pid)
        guard let v = attribute(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute),
              CFGetTypeID(v) == AXUIElementGetTypeID() else { return s }
        let e = v as! AXUIElement
        s.element = e
        s.role = attribute(e, kAXRoleAttribute) as? String ?? "-"
        s.isSecure = attribute(e, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
        var writable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(e, kAXSelectedTextRangeAttribute as CFString, &writable)
        s.isEditable = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(s.role) || writable.boolValue
        guard s.isEditable else { return s }
        s.control = frame(e)
        if !s.isSecure { s.caret = caret(e, control: s.control) }
        return s
    }

    /// Word 把正文的焦点报成 AXSplitGroup，不报光标。这里视为输入目标，再到下级元素里找能给出光标的正文。
    private func readWord(pid: pid_t) -> FocusSnapshot {
        var s = Self.read(pid: pid)
        guard !s.isEditable, s.role == kAXSplitGroupRole, let root = s.element else { return s }
        s.isEditable = true
        s.control = Self.frame(root)
        // 同时开着多个文档时，不能用另一个窗口里的光标
        if let word, CFEqual(word.root, root), let r = Self.caret(word.text, control: Self.frame(word.text)) { s.caret = r; return s }
        word = Self.findText(under: root).map { (root, $0) }
        if let text = word?.text { s.caret = Self.caret(text, control: Self.frame(text)) }
        return s
    }

    /// 广度优先查找能读出选区的文字元素。限制数量和时间，避免拖慢目标 app。
    private static func findText(under root: AXUIElement) -> AXUIElement? {
        let deadline = Date().addingTimeInterval(0.3)
        var level = [root], visited = 0
        for _ in 0..<8 {
            var next: [AXUIElement] = []
            for e in level {
                visited += 1
                guard visited < 200, Date() < deadline else { return nil }
                if attribute(e, kAXSelectedTextRangeAttribute) != nil { return e }
                if let c = attribute(e, kAXChildrenAttribute) as? [AXUIElement] { next += c }
            }
            level = next
        }
        return nil
    }

    /// 依次尝试三种取法，结果不合理就换下一种。
    private static func caret(_ e: AXUIElement, control: CGRect?) -> CGRect? {
        if let v = attribute(e, kAXSelectedTextRangeAttribute), CFGetTypeID(v) == AXValueGetTypeID() {
            var range = CFRange()
            if AXValueGetValue(v as! AXValue, .cfRange, &range) {
                if let r = CaretRules.normalize(bounds(e, range), control: control) { return r }
                // 选区为空时有些 app 返回空矩形，改用前一个字符的右边缘
                if range.length == 0, range.location > 0,
                   let p = bounds(e, CFRange(location: range.location - 1, length: 1)),
                   let r = CaretRules.normalize(CGRect(x: p.maxX, y: p.minY, width: 1, height: p.height), control: control) {
                    return r
                }
            }
        }
        // 网页内核的 app 用文本标记（未公开属性）
        guard let marker = attribute(e, "AXSelectedTextMarkerRange") else { return nil }
        return CaretRules.normalize(rect(parameterized(e, "AXBoundsForTextMarkerRange", marker)), control: control)
    }

    private static func attribute(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }
    private static func parameterized(_ e: AXUIElement, _ name: String, _ argument: CFTypeRef) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyParameterizedAttributeValue(e, name as CFString, argument, &v) == .success ? v : nil
    }
    private static func rect(_ v: CFTypeRef?) -> CGRect? {
        guard let v, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        return AXValueGetValue(v as! AXValue, .cgRect, &r) ? r : nil
    }
    private static func bounds(_ e: AXUIElement, _ range: CFRange) -> CGRect? {
        var range = range
        guard let v = AXValueCreate(.cfRange, &range) else { return nil }
        return rect(parameterized(e, kAXBoundsForRangeParameterizedAttribute, v))
    }
    private static func frame(_ e: AXUIElement) -> CGRect? {
        guard let p = attribute(e, kAXPositionAttribute), let s = attribute(e, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size), size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }
}

/// 过滤 app 返回的错误光标矩形。
enum CaretRules {
    static func normalize(_ r: CGRect?, control: CGRect?) -> CGRect? {
        guard let r, [r.minX, r.minY, r.width, r.height].allSatisfy(\.isFinite), r.height > 4, r.height < 200 else { return nil }
        if let control, !control.insetBy(dx: -6, dy: -6).contains(CGPoint(x: r.midX, y: r.midY)) { return nil }
        // 宽矩形是整行或整个控件，只有纵向位置可信
        return r.width > 40 ? CGRect(x: control?.minX ?? r.minX, y: r.minY, width: 1, height: r.height) : r
    }
}
