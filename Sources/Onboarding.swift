import AppKit
import SwiftUI

/// 首次启动引导的状态：欢迎、开启权限、选双拼方案。
@Observable
final class Onboarding {
    enum Step { case welcome, permission, scheme }

    let steps: [Step]
    private(set) var index = 0
    var isTrusted: Bool
    var systemLayout: Int?
    /// 用户选的布局编号；nil 表示跟随系统。选了立即生效。
    var layout: Int? { didSet { onChooseLayout(layout) } }

    @ObservationIgnored private let onChooseLayout: (Int?) -> Void
    @ObservationIgnored var onFinish: () -> Void = {}

    init(isTrusted: Bool, systemLayout: Int?, layout: Int?, onChooseLayout: @escaping (Int?) -> Void) {
        steps = isTrusted ? [.welcome, .scheme] : [.welcome, .permission, .scheme]   // 已授权就不再问
        self.isTrusted = isTrusted
        self.systemLayout = systemLayout
        self.layout = layout
        self.onChooseLayout = onChooseLayout
    }

    var step: Step { steps[index] }
    var scheme: Scheme { .system(layout ?? systemLayout) }

    func next() { if index + 1 < steps.count { index += 1 } else { onFinish() } }
    func back() { index = max(0, index - 1) }

    // MARK: 保存

    private static let defaultsKey = "onboarded"
    static func isCompleted(in defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: defaultsKey) }
    static func complete(in defaults: UserDefaults = .standard) { defaults.set(true, forKey: defaultsKey) }
}

// MARK: 窗口

final class OnboardingWindow: NSWindow, NSWindowDelegate {
    private let state: Onboarding
    private let readSystemLayout: () -> Int?
    private let onClose: () -> Void

    init(state: Onboarding, readSystemLayout: @escaping () -> Int?, onClose: @escaping () -> Void) {
        self.state = state
        self.readSystemLayout = readSystemLayout
        self.onClose = onClose
        super.init(contentRect: CGRect(origin: .zero, size: OnboardingView.size),
                   styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        title = "欢迎使用键畔"   // 不显示，供旁白和调度中心使用
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        collectionBehavior = .moveToActiveSpace   // 系统设置可能在另一个桌面空间
        delegate = self
        let view = NSHostingView(rootView: OnboardingView(state: state))
        view.safeAreaRegions = []   // 内容铺到标题栏下面，窗口高度不另加标题栏
        contentView = view
        setContentSize(OnboardingView.size)
        // 中途关掉不算完成，下次启动再引导
        state.onFinish = { [weak self] in
            Onboarding.complete()
            self?.close()
        }
    }

    /// 引导期间占一个 Dock 位置，去系统设置授权后还能找回窗口。
    func present() {
        NSApp.mainMenu = Self.mainMenu
        NSApp.setActivationPolicy(.regular)
        center()
        bringToFront()
    }

    func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)   // 菜单栏 app 启动时，不带参数的 activate() 拿不到焦点
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }

    /// 在系统设置里打开开关后，把窗口带回最前面。
    func permissionChanged(isTrusted: Bool) {
        state.isTrusted = isTrusted
        if isTrusted, state.step == .permission { bringToFront() }
    }

    func windowDidBecomeKey(_ notification: Notification) { state.systemLayout = readSystemLayout() }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        onClose()
    }

    /// 平时没有主菜单。引导期间要有它，⌘W 和 ⌘Q 才能用。
    private static let mainMenu: NSMenu = {
        let app = NSMenu()
        app.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "退出键畔", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        return main
    }()
}

// MARK: 界面

struct OnboardingView: View {
    static let size = CGSize(width: 640, height: 440)
    @Bindable var state: Onboarding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            page
                .id(state.step)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            buttons
        }
        .padding(20)
        .animation(.smooth(duration: 0.35), value: state.index)
        .animation(.smooth(duration: 0.35), value: state.isTrusted)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(FrostedGlass())
    }

    @ViewBuilder private var page: some View {
        switch state.step {
        case .welcome:
            VStack(spacing: 20) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128).accessibilityHidden(true)
                heading("欢迎使用键畔")
            }
        case .permission:
            VStack(spacing: 24) {
                Image(systemName: state.isTrusted ? "checkmark.circle.fill" : "accessibility")
                    .font(.system(size: 80))
                    .foregroundStyle(state.isTrusted ? Color.green : Color.accentColor)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(height: 96)
                    .accessibilityHidden(true)
                // 不写权限名：各版本系统叫法不同，系统的授权提示里会写明
                heading(state.isTrusted ? "键位图可以跟随光标了" : "允许键位图跟随光标")
            }
        case .scheme:
            VStack(spacing: 20) {
                heading("你在用哪种双拼？")
                Picker("双拼方案", selection: $state.layout) {
                    Text(Scheme.followSystemTitle(state.systemLayout)).tag(Int?.none)
                    Divider()
                    ForEach(Scheme.layouts, id: \.id) { Text($0.name).tag(Int?.some($0.id)) }
                }
                .labelsHidden()
                .controlSize(.large)
                .fixedSize()
                KeymapView(keymap: Keymap(state.scheme)).accessibilityHidden(true)
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if state.index > 0 { Button("返回") { state.back() } }
            Spacer()
            if state.step == .permission, !state.isTrusted {
                Button("以后再说") { state.next() }
                primary("打开系统设置") { AccessibilityPermission.guide() }
            } else {
                primary(state.index == state.steps.count - 1 ? "开始使用" : "继续") { state.next() }
            }
        }
        .controlSize(.large)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
    }
}
