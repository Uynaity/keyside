import AppKit
import ApplicationServices
import ServiceManagement

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let panel = OverlayPanel()
    var model = VisibilityModel()
    var promptsForPermission = true
    private(set) var hotKey: HotKey?
    private(set) var shortcut = Shortcut.load()

    private let tracker = FocusTracker()
    private let inputSource = InputSourceMonitor()
    private let diagnostics = Diagnostics()
    private var timer: Timer?
    private var tickCount = 0
    private var wasTrusted = AXIsProcessTrusted()

    // 当前 app 和焦点
    private(set) var frontApp: NSRunningApplication?
    private var focus: FocusSnapshot?
    private var typedInto: TargetKey?       // 识别不到输入目标、但出现过候选词窗口的焦点元素
    private var targetKey: TargetKey?
    private var targetCounter = 0
    private var pendingLoss: DispatchWorkItem?
    private var placed: (target: Int?, window: CGRect?, anchorX: CGFloat?)?
    private var rows: [pid_t: (row: CGRect, window: CGRect?)] = [:]   // 每个 app 上次打字或点击的那一行
    private var lastWindows: [Int: CGRect] = [:]
    private var hostWindow: CGRect?
    private var isDragging = false

    private var statusItem: NSStatusItem?
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggle), keyEquivalent: "")
    private let autoItem = NSMenuItem(title: "自动展示", action: #selector(toggleMode), keyEquivalent: "")
    private let shortcutItem = NSMenuItem(title: "修改快捷键…", action: #selector(changeShortcut), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "开机启动", action: #selector(toggleLogin), keyEquivalent: "")
    private let permissionItem = NSMenuItem(title: "授予辅助功能（无障碍）权限…", action: #selector(openPermissionSettings), keyEquivalent: "")

    // MARK: 启动和退出

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerHotKey()
        setUpMenu()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        tracker.onSnapshot = { [weak self] in self?.received($0) }
        inputSource.onChange = { [weak self] in self?.inputSourceChanged() }
        inputSource.start()
        // 鼠标事件不需要额外权限
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in self?.mouseUp() }

        if promptsForPermission, !wasTrusted, model.mode == .auto { requestPermission() }
        appActivated()
    }

    func applicationWillTerminate(_ notification: Notification) { tracker.restoreElectronApps() }

    // MARK: 事件

    @objc private func appActivated(_ notification: Notification? = nil) {
        // 收到通知时 frontmostApplication 可能还是上一个 app，所以以通知里的为准
        frontApp = notification?.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            ?? NSWorkspace.shared.frontmostApplication
        if frontApp?.processIdentifier == getpid() { frontApp = nil }   // 自己的对话框不算
        focus = nil
        typedInto = nil
        lastWindows = [:]
        hostWindow = nil
        isDragging = false
        pendingLoss?.cancel()
        pendingLoss = nil
        model.appSwitched()
        setTarget(nil)
        model.isShuangpin = InputSourceMonitor.isShuangpin
        updateElectronPolicy()
        if let frontApp { tracker.attach(to: frontApp) }
        update()
    }

    private func inputSourceChanged() {
        model.isShuangpin = InputSourceMonitor.isShuangpin
        updateElectronPolicy()
        tracker.refresh()
        update()
    }

    private func received(_ snapshot: FocusSnapshot) {
        guard snapshot.pid == frontApp?.processIdentifier else { return }
        focus = snapshot
        update()
    }

    @objc private func screensChanged() { placed = nil; update() }

    @objc func toggle() {
        model.hotKeyPressed()
        updateElectronPolicy()
        tracker.refresh()
        update()
    }

    /// 拿不到光标的 app 里，点击的位置就是光标所在行。
    private func mouseUp() {
        isDragging = false
        if let pid = frontApp?.processIdentifier, focus?.caret == nil, let control = focus?.control.map(flip) {
            let p = NSEvent.mouseLocation
            if control.contains(p) { rows[pid] = (CGRect(x: p.x, y: p.y - 11, width: 1, height: 22), hostWindow) }
        }
        tracker.refresh()
        update()
    }

    private func updateElectronPolicy() {
        tracker.enablesElectron = model.isForced || (model.mode == .auto && model.isShuangpin)
    }

    private func tick() {
        tickCount += 1
        let trusted = AXIsProcessTrusted()
        if trusted != wasTrusted {   // 授权或撤销授权都立即生效
            wasTrusted = trusted
            focus = nil
            updatePermissionStatus()
            if let frontApp { tracker.attach(to: frontApp) }
        }
        if panel.isVisible, tickCount % 2 == 0 { tracker.refresh() }   // 有些 app 不发通知
        update()
    }

    /// 只在需要时轮询：等候选词窗口出现、悬浮窗可见，或等用户授权。
    private func updateTimer() {
        let interval: TimeInterval? = panel.isVisible || (model.mode == .auto && model.isShuangpin) ? 0.2 : wasTrusted ? nil : 2
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        timer = interval.map { interval in
            let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(t, forMode: .common)
            return t
        }
    }

    // MARK: 判断输入目标

    private func update() {
        let scan = frontApp.map { WindowScanner.scan(pid: $0.processIdentifier) }
        let candidate = model.isShuangpin || model.isForced ? scan?.candidate : nil

        if let pid = frontApp?.processIdentifier {
            let key = TargetKey(pid: pid, element: focus?.element)
            if candidate != nil, focus?.isEditable != true, typedInto != key {
                typedInto = key
                tracker.refresh()
            }
            resolve(focus?.isEditable == true || typedInto == key ? key : nil)
        }
        model.isSecure = focus?.isSecure ?? false

        let windows = scan?.windows.mapValues(flip) ?? [:]
        trackDragging(windows)
        var anchors = Anchors(caret: focus?.caret.map(flip), control: focus?.control.map(flip),
                              candidate: candidate.map(flip), window: nil)
        hostWindow = WindowScanner.host(of: anchors.caret ?? anchors.candidate ?? anchors.control, in: Array(windows.values))
        anchors.window = hostWindow
        if let pid = frontApp?.processIdentifier {
            if let row = anchors.caret ?? anchors.candidate.map(Placement.row(above:)) { rows[pid] = (row, hostWindow) }
            if let r = rows[pid], r.window == hostWindow { anchors.remembered = r.row }
        }
        // 光标滚出窗口也算消失
        let scrolledOut = anchors.caret.map { c in !windows.isEmpty && !windows.values.contains { $0.intersects(c) } } ?? false
        // 焦点短暂丢失的过渡期内保持原样，不移动也不重新出现
        if pendingLoss == nil || isDragging { render(anchors, hidden: isDragging || scrolledOut) }
        updateTimer()
    }

    /// 按住鼠标时窗口位置或大小在变，就是在拖动。松开后把记住的行一起平移。
    private func trackDragging(_ windows: [Int: CGRect]) {
        defer { lastWindows = windows }
        let isPressed = NSEvent.pressedMouseButtons & 1 == 1
        if !isPressed { isDragging = false }
        for (id, window) in windows {
            guard let last = lastWindows[id], window != last else { continue }
            if isPressed { isDragging = true }
            if window.size == last.size, let pid = frontApp?.processIdentifier, let r = rows[pid], r.window == last {
                rows[pid] = (r.row.offsetBy(dx: window.minX - last.minX, dy: window.minY - last.minY), window)
            }
        }
    }

    private func resolve(_ key: TargetKey?) {
        if let key {
            pendingLoss?.cancel()
            pendingLoss = nil
            setTarget(key)
        } else if targetKey != nil, pendingLoss == nil {
            // 焦点短暂丢失（例如打开菜单）时先等一下，避免闪烁
            let work = DispatchWorkItem { [weak self] in
                self?.pendingLoss = nil
                self?.setTarget(nil)
                self?.update()
            }
            pendingLoss = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    private func setTarget(_ key: TargetKey?) {
        guard key != targetKey else { return }
        targetKey = key
        if key != nil { targetCounter += 1 }
        model.setTarget(key == nil ? nil : targetCounter)
    }

    // MARK: 展示

    private func render(_ anchors: Anchors, hidden: Bool) {
        guard model.isVisible, !hidden else {
            panel.hide()
            placed = nil
            log(anchors, level: nil)
            return
        }
        let reference = anchors.caret ?? anchors.candidate ?? anchors.remembered ?? anchors.control ?? anchors.window
        guard let screen = screen(for: reference)?.visibleFrame else { return }
        let size = panel.frame.size
        let zone = Placement.avoidZone(anchors, screen: screen)
        let same = panel.isVisible && placed.map { $0.target == model.target && $0.window == anchors.window } ?? false

        if var zone {
            // 同一个输入目标里只跟着换行上下移动，横向不动
            if same, let x = placed?.anchorX { zone.anchorX = x }
            let origin = Placement.origin(size: size, zone: zone, screen: screen)
            if !same || Placement.shouldMove(from: panel.frame, to: origin, zone: zone) { panel.show(at: origin) }
            placed = (model.target, anchors.window, zone.anchorX)
        } else if !same {
            panel.show(at: Placement.corner(size: size, of: anchors.window, screen: screen))
            placed = (model.target, anchors.window, nil)
        }
        log(anchors, level: zone?.level ?? .window)
    }

    private func screen(for rect: CGRect?) -> NSScreen? {
        let point = rect.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }

    /// 屏幕坐标（主屏左上角为原点）换算为 AppKit 坐标（主屏左下角为原点）
    private func flip(_ r: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height)
    }

    private func log(_ a: Anchors, level: Placement.Level?) {
        diagnostics?.record(app: frontApp?.bundleIdentifier, role: focus?.role, target: model.target, trusted: wasTrusted,
                            shuangpin: model.isShuangpin, level: level, anchors: a,
                            panel: panel.isVisible ? panel.frame : nil)
    }

    // MARK: 菜单

    private func setUpMenu() {
        let menu = NSMenu()
        menu.delegate = self
        for item in [toggleItem, autoItem, shortcutItem, loginItem, permissionItem] { item.target = self }
        menu.addItem(toggleItem)
        menu.addItem(autoItem)
        menu.addItem(.separator())
        menu.addItem(shortcutItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(permissionItem)
        menu.addItem(NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = .menuBarIcon
        item.menu = menu
        statusItem = item
        updatePermissionStatus()
    }

    /// 未授权时在图标旁直接写出来，避免误以为已经生效
    private func updatePermissionStatus() {
        statusItem?.length = NSStatusItem.variableLength
        statusItem?.button?.imagePosition = .imageLeading
        statusItem?.button?.title = wasTrusted ? "" : "未授权"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        tick()   // 手动模式下没有定时器，打开菜单时补查授权状态
        toggleItem.title = panel.isVisible ? "隐藏键位图" : "显示键位图"
        let isSingle = shortcut.label.count == 1 && shortcut.label.first!.isASCII
        toggleItem.keyEquivalent = hotKey != nil && isSingle ? shortcut.label.lowercased() : ""
        toggleItem.keyEquivalentModifierMask = shortcut.cocoaModifiers
        if hotKey == nil { toggleItem.title += "（\(shortcut.display) 被占用）" }
        else if !isSingle { toggleItem.title += "（\(shortcut.display)）" }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        autoItem.state = model.mode == .auto ? .on : .off
        permissionItem.isHidden = AXIsProcessTrusted()
    }

    @objc private func toggleMode() {
        model.mode = model.mode == .auto ? .manual : .auto
        UserDefaults.standard.set(model.mode == .manual, forKey: Self.manualModeKey)
        updateElectronPolicy()
        tracker.refresh()
        update()
    }

    // MARK: 快捷键

    private func registerHotKey() {
        hotKey = nil   // 先释放旧的，否则同一组合无法重新注册
        hotKey = HotKey(shortcut) { [weak self] in self?.toggle() }
    }

    @objc private func changeShortcut() {
        hotKey = nil   // 录制期间停用，否则按下当前快捷键会触发它
        if let new = ShortcutRecorder.run(current: shortcut) { apply(new) } else { registerHotKey() }
    }

    /// 注册失败时保留原来的快捷键。
    func apply(_ new: Shortcut) {
        let old = shortcut
        shortcut = new
        registerHotKey()
        if hotKey != nil {
            new.save()
        } else {
            shortcut = old
            registerHotKey()
            showError("无法使用 \(new.display)", "它已被其他 app 占用，仍使用 \(old.display)。")
        }
    }

    // MARK: 开机启动

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            if service.status != .requiresApproval { showError("无法更改开机启动", error.localizedDescription) }
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    var showError: (String, String) -> Void = { title, detail in
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        runReturningFocus(alert)
    }

    static let manualModeKey = "manualMode"

    /// 系统的授权提示只弹一次，之后从菜单直接打开对应的设置页。
    @objc private func openPermissionSettings() {
        requestPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
    }

    private func requestPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }
}

/// 输入目标的身份：同一个 app 里的同一个焦点元素。
private struct TargetKey: Equatable {
    let pid: pid_t
    let element: AXUIElement?

    static func == (a: Self, b: Self) -> Bool {
        guard a.pid == b.pid else { return false }
        switch (a.element, b.element) {
        case (nil, nil): return true
        case let (x?, y?): return CFEqual(x, y)
        default: return false
        }
    }
}
