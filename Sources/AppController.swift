import AppKit
import ApplicationServices

/// 串起各个模块：收集事件，判断输入目标，决定展示、隐藏和位置。
final class AppController: NSObject, NSApplicationDelegate {
    var systemLayout = { SystemIME.shuangpinLayout }   // 测试时替换
    let panel = OverlayPanel(scheme: .system(SystemIME.shuangpinLayout))
    var model = VisibilityModel(mode: .load())
    var guidesUser = true   // 首次引导和授权提示，测试时关掉
    var showError: (String, String) -> Void = showAlert
    private(set) var hotKey: HotKey?
    private(set) var shortcut = Shortcut.load()

    private let tracker = FocusTracker()
    private let inputSource = InputSourceMonitor()
    private let diagnostics = Diagnostics()
    private(set) var layout = Scheme.loadLayout()   // 用户选的双拼布局，nil 表示跟随系统
    private var menu: StatusMenu?
    private var onboarding: OnboardingWindow?
    private var timer: Timer?
    private var tickCount = 0
    private var isTrusted = AccessibilityPermission.isGranted

    private(set) var frontApp: NSRunningApplication?
    private var frontPID: pid_t? { frontApp?.processIdentifier }
    private var session = AppSession()
    private var rowMemory = RowMemory()

    // 当前输入目标
    private var targetKey: TargetKey?
    private var targetCounter = 0
    private var pendingLoss: DispatchWorkItem?
    private var placed: PlacedPanel?

    // MARK: 启动和退出

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerHotKey()
        setUpMenu()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        tracker.onSnapshot = { [weak self] in self?.received($0) }
        tracker.isNeeded = { [weak self] in self?.model.needsTracking ?? false }
        panel.onToggleLock = { [weak self] in self?.toggleLock() }
        inputSource.onChange = { [weak self] in self?.inputSourceChanged() }
        inputSource.start()
        // 鼠标事件不需要额外权限
        NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in self?.mouseUp() }

        if guidesUser {
            if !Onboarding.isCompleted() {
                showOnboarding()
            } else if !isTrusted, model.mode == .auto {
                AccessibilityPermission.request()
            }
        }
        appActivated()
    }

    /// 引导途中再次打开 app 时，把窗口带回来
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        onboarding?.bringToFront()
        return true
    }

    private func showOnboarding() {
        let state = Onboarding(isTrusted: isTrusted, systemLayout: systemLayout(), layout: layout) { [weak self] in self?.choose(layout: $0) }
        onboarding = OnboardingWindow(state: state, readSystemLayout: systemLayout) { [weak self] in
            self?.onboarding = nil
            self?.updateTimer()
        }
        onboarding?.present()
    }

    func applicationWillTerminate(_ notification: Notification) { tracker.restoreElectronApps() }

    private func setUpMenu() {
        menu = StatusMenu(
            currentState: { [unowned self] in   // 与 app 同生命周期
                tick()   // 手动模式下没有定时器，打开菜单时补查授权状态
                return StatusMenu.State(isPanelVisible: panel.isVisible, mode: model.mode, shortcut: shortcut,
                                        isShortcutRegistered: hotKey != nil, isTrusted: isTrusted,
                                        layout: layout, systemLayout: systemLayout())
            },
            onToggle: { [weak self] in self?.toggle() },
            onToggleMode: { [weak self] in self?.toggleMode() },
            onChangeShortcut: { [weak self] in self?.changeShortcut() },
            onChooseLayout: { [weak self] in self?.choose(layout: $0) })
        menu?.showPermission(isTrusted: isTrusted)
    }

    // MARK: 事件

    @objc private func appActivated(_ notification: Notification? = nil) {
        // 收到通知时 frontmostApplication 可能还是上一个 app，所以以通知里的为准
        frontApp = notification?.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            ?? NSWorkspace.shared.frontmostApplication
        if frontPID == getpid() { frontApp = nil }   // 自己的对话框不算
        session = AppSession()
        pendingLoss?.cancel()
        pendingLoss = nil
        model.appSwitched()
        setTarget(nil)
        model.isShuangpin = InputSourceMonitor.isShuangpin
        syncScheme()
        if let frontApp { tracker.attach(to: frontApp) }
        update()
    }

    private func inputSourceChanged() {
        model.isShuangpin = InputSourceMonitor.isShuangpin
        syncScheme()
        modelChanged()
    }

    func choose(layout new: Int?) {
        layout = new
        Scheme.saveLayout(new)
        syncScheme()
        update()
    }

    /// 用户没有手动选时，跟随系统设置里的双拼布局。改设置要离开当前 app，所以在切换 app、切换输入法和按快捷键时读就够了。
    private func syncScheme() {
        let new = Scheme.system(layout ?? systemLayout())
        guard new != panel.scheme else { return }
        panel.use(new)
        placed = nil   // 尺寸可能变了，重新选位置
    }

    private func toggle() {
        syncScheme()
        if !model.needsTracking {
            // 之前没有跟踪，记着的输入目标可能已经过时。先等新的焦点，免得悬浮窗先出现在别处再跳过来
            setTarget(nil)
            if isTrusted { waitForFocus() }
        }
        model.hotKeyPressed()
        modelChanged()
    }

    private func toggleMode() {
        model.mode = model.mode == .auto ? .manual : .auto
        model.mode.save()
        modelChanged()
    }

    private func toggleLock() {
        model.isLocked.toggle()
        modelChanged()
    }

    private func modelChanged() {
        tracker.refresh()
        update()
    }

    private func received(_ snapshot: FocusSnapshot) {
        guard snapshot.pid == frontPID, model.needsTracking else { return }
        session.focus = snapshot
        update()
    }

    @objc private func screensChanged() {
        placed = nil
        // 锁定时不会重新选位置，显示器断开或分辨率变化后要保证还看得到
        if model.isLocked, let screen = (panel.screen ?? NSScreen.main)?.visibleFrame {
            panel.setFrameOrigin(Placement.clamp(panel.frame.origin, size: panel.frame.size, to: screen))
        }
        update()
    }

    private func mouseUp() {
        session.isDragging = false
        session.click = NSEvent.mouseLocation
        guard model.needsTracking else { return }
        tracker.refresh()
        update()
    }

    private func tick() {
        tickCount += 1
        let trusted = AccessibilityPermission.isGranted
        if trusted != isTrusted {   // 授权或撤销授权都立即生效
            isTrusted = trusted
            session.focus = nil
            menu?.showPermission(isTrusted: trusted)
            onboarding?.permissionChanged(isTrusted: trusted)
            if let frontApp { tracker.attach(to: frontApp) }
        }
        if panel.isVisible, tickCount % 2 == 0 { tracker.refresh() }   // 有些 app 不发通知
        update()
    }

    /// 只在需要时轮询：等候选词窗口出现、悬浮窗可见，或等用户授权。
    private func updateTimer() {
        let interval: TimeInterval?
        if model.isAutoArmed || panel.isVisible && model.needsTracking { interval = 0.2 } else { interval = isTrusted ? nil : onboarding == nil ? 2 : 0.5 }
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        timer = interval.map { interval in
            let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
            t.tolerance = interval / 10   // 让系统合并唤醒，省电
            RunLoop.main.add(t, forMode: .common)
            return t
        }
    }

    // MARK: 判断输入目标

    private func update() {
        if panel.isLocked != model.isLocked {
            panel.isLocked = model.isLocked
            placed = nil   // 解锁后回到光标旁
        }
        if model.needsTracking { track() }
        if !model.needsTracking { stopTracking() }   // 跟踪时发现输入目标变了，手动展示也会随之结束
        updateTimer()
    }

    /// 输入目标留着不清，这样切走双拼再切回来，临时隐藏仍然有效。
    private func stopTracking() {
        session = AppSession(click: session.click)
        pendingLoss?.cancel()
        pendingLoss = nil
        render(Anchors(), hidden: true)
    }

    private func track() {
        let scan = frontPID.map(WindowScanner.scan)
        let candidate = scan?.candidate.map(flip)
        let windows = scan?.windows.mapValues(flip) ?? [:]

        resolveTarget(hasCandidate: candidate != nil)
        trackDragging(windows)
        let anchors = locateAnchors(candidate: candidate, windows: Array(windows.values))

        // 光标滚出窗口也算消失
        let scrolledOut = anchors.caret.map { c in !windows.isEmpty && !windows.values.contains { $0.intersects(c) } } ?? false
        // 焦点短暂丢失的过渡期内保持原样，不移动也不重新出现
        if pendingLoss == nil || session.isDragging { render(anchors, hidden: session.isDragging || scrolledOut) }
    }

    /// 焦点元素可编辑，或者在它上面出现过候选词窗口，就是输入目标。
    private func resolveTarget(hasCandidate: Bool) {
        let focus = session.focus
        model.isSecure = focus?.isSecure ?? false
        guard let frontPID else { return }
        let key = TargetKey(pid: frontPID, element: focus?.element)
        let isEditable = focus?.isEditable ?? false
        if hasCandidate, !isEditable, session.typedInto != key {
            session.typedInto = key
            tracker.refresh()
        }
        if isEditable || session.typedInto == key { targetFound(key) } else { targetLost() }
    }

    private func targetFound(_ key: TargetKey) {
        pendingLoss?.cancel()
        pendingLoss = nil
        setTarget(key)
    }

    /// 焦点短暂丢失（例如打开菜单）时先等一下，避免闪烁
    private func targetLost() {
        if targetKey != nil, pendingLoss == nil { waitForFocus() }
    }

    /// 等一小会儿，期间悬浮窗保持原样。仍然没有输入目标才算真的没有。
    private func waitForFocus() {
        let work = DispatchWorkItem { [weak self] in
            self?.pendingLoss = nil
            self?.setTarget(nil)
            self?.update()
        }
        pendingLoss = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func setTarget(_ key: TargetKey?) {
        guard key != targetKey else { return }
        targetKey = key
        if key != nil { targetCounter += 1 }
        model.setTarget(key == nil ? nil : targetCounter)
    }

    /// 按住鼠标时窗口位置或大小在变，就是在拖动。
    private func trackDragging(_ windows: [Int: CGRect]) {
        let isPressed = NSEvent.pressedMouseButtons & 1 == 1
        if !isPressed { session.isDragging = false }
        for (id, window) in windows {
            guard let last = session.windows[id], window != last else { continue }
            if isPressed { session.isDragging = true }
            if let frontPID { rowMemory.windowChanged(from: last, to: window, for: frontPID) }
        }
        session.windows = windows
    }

    private func locateAnchors(candidate: CGRect?, windows: [CGRect]) -> Anchors {
        var anchors = Anchors(caret: session.focus?.caret.map(flip), control: session.focus?.control.map(flip), candidate: candidate)
        let host = WindowScanner.host(of: anchors.reference, in: windows)
        anchors.window = host
        if let frontPID {
            // 拿不到光标的 app 里，点击的位置就是光标所在行。还没读到焦点时先留着
            if let focus = session.focus, let click = session.click {
                if focus.caret == nil, anchors.control?.contains(click) == true {
                    rowMemory.remember(Placement.row(at: click), in: host, for: frontPID)
                }
                session.click = nil
            }
            if let row = anchors.row { rowMemory.remember(row, in: host, for: frontPID) }
            anchors.remembered = rowMemory.row(in: host, for: frontPID)
        }
        return anchors
    }

    // MARK: 展示

    private func render(_ anchors: Anchors, hidden: Bool) {
        if model.isLocked { return }   // 停在用户放的位置
        guard model.isVisible, !hidden else {
            panel.hide()
            placed = nil
            log(anchors, level: nil)
            return
        }
        guard let screen = screen(for: anchors.reference)?.visibleFrame else { return }
        let size = panel.frame.size
        let zone = Placement.avoidZone(anchors, screen: screen)
        let same = panel.isVisible && placed.map { $0.target == model.target && $0.window == anchors.window } ?? false

        if var zone {
            // 同一个输入目标里只跟着换行上下移动，横向不动
            if same, let x = placed?.anchorX { zone.anchorX = x }
            let origin = Placement.origin(size: size, zone: zone, screen: screen)
            if !same || Placement.shouldMove(from: panel.frame, to: origin, zone: zone) { panel.show(at: origin) }
            placed = PlacedPanel(target: model.target, window: anchors.window, anchorX: zone.anchorX)
        } else if !same {
            panel.show(at: Placement.corner(size: size, of: anchors.window, screen: screen))
            placed = PlacedPanel(target: model.target, window: anchors.window, anchorX: nil)
        }
        log(anchors, level: zone?.level ?? .window)
    }

    private func screen(for rect: CGRect?) -> NSScreen? {
        let point = rect?.center ?? NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }

    /// 屏幕坐标（主屏左上角为原点）换算为 AppKit 坐标（主屏左下角为原点）
    private func flip(_ r: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height)
    }

    private func log(_ anchors: Anchors, level: Placement.Level?) {
        diagnostics?.record(app: frontApp?.bundleIdentifier, role: session.focus?.role, target: model.target, trusted: isTrusted,
                            shuangpin: model.isShuangpin, level: level, anchors: anchors,
                            panel: panel.isVisible ? panel.frame : nil)
    }

    // MARK: 快捷键

    private func registerHotKey() {
        hotKey = nil   // 先释放旧的，否则同一组合无法重新注册
        hotKey = HotKey(shortcut) { [weak self] in self?.toggle() }
    }

    private func changeShortcut() {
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
}

/// 只对当前前台 app 有效的状态，切换 app 时整体重置。
private struct AppSession {
    var focus: FocusSnapshot?
    var typedInto: TargetKey?   // 识别不到输入目标、但出现过候选词窗口的焦点元素
    var windows: [Int: CGRect] = [:]
    var click: CGPoint?         // 还没处理的点击位置
    var isDragging = false
}

/// 悬浮窗上次按什么条件摆放，用来判断要不要重新选位置。
private struct PlacedPanel {
    let target: Int?
    let window: CGRect?
    let anchorX: CGFloat?
}

/// 输入目标的身份：同一个 app 里的同一个焦点元素。
private struct TargetKey: Equatable {
    let pid: pid_t
    let element: AXUIElement?
}
