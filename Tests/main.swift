// 自动测试：键位数据，以及悬浮窗和快捷键的行为。用 ./test.sh 运行。
import AppKit
import Carbon.HIToolbox
import SwiftUI

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "  ok  " : " FAIL ", name)
    if !ok { failures += 1 }
}
func spin(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

// MARK: 键位数据

/// 用方案把拼音编成两个键。
func encode(_ pinyin: String, _ scheme: Scheme) -> String? {
    let two = String(pinyin.prefix(2))
    let initial = ["zh", "ch", "sh"].contains(two) ? two : String(pinyin.prefix(1))
    let first = scheme.initials.first { $0.value == initial }.map { String($0.key) } ?? initial
    guard let last = scheme.finals.first(where: { $0.value.contains(String(pinyin.dropFirst(initial.count))) }) else { return nil }
    return (first + String(last.key)).lowercased()
}
/// 新增方案时用它核对。cases 是交替排列的拼音和编码。
func checkScheme(_ scheme: Scheme, _ name: String, cases: String) {
    let letters = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    let used = Set(scheme.finals.keys)
    check(used.isSuperset(of: letters) && used.subtracting(letters).isSubset(of: [";"]), "\(name)：26 个字母都有韵母，此外只能用分号键")
    let words = cases.split(separator: " ").map(String.init)
    let wrong = stride(from: 0, to: words.count, by: 2).filter { encode(words[$0], scheme) != words[$0 + 1] }.map { words[$0] }
    check(!words.isEmpty && words.count % 2 == 0 && wrong.isEmpty, "\(name)：\(words.count / 2) 个音节的编码正确 \(wrong)")
}
// 与开发文档 7.2 节相同，已在 macOS 双拼里实测
checkScheme(.ziranma, "自然码", cases: """
    niu nq jia jw gua gw de de guan gr xue xt lüe lt ming my kuai ky tu tu shi ui ni ni \
    chi ii bo bo guo go cun cp ba ba dong ds xiong xs liang ld guang gd men mf leng lg mang mh \
    san sj hao hk lai ll hei hz xie xx xiao xc zhu vu shui uv nü nv dou db lin ln tian tm
    """)
let ziranmaFinals = Scheme.ziranma.finals.values.flatMap { $0 }
check(Set(ziranmaFinals).count == ziranmaFinals.count, "自然码：韵母没有重复")

// 以下编码同样核对过系统引擎。微软的 ue 在 T 和 V 两个键上，这里不取
checkScheme(.standard, "默认", cases: """
    zhang ah chi ei shui vm niu nr jia jd guang gt lei lq xiong xs dian dw kuai kc lun ln miao mz \
    xue xm nü nv duan dp ting ty
    """)
checkScheme(.microsoft, "微软", cases: "shui uv zhong vs chang ih niu nq duan dr ting t; lun lp nü ny guai gy lei lz liang ld dian dm")
checkScheme(.xiaohe, "小鹤", cases: """
    shui uv zhong vs niu nq lei lw duan dr lun ly xie xp hai hd ting tk liang ll jia jx kou kz hao hc \
    lin lb miao mn dian dm xue xt
    """)
checkScheme(.pinyinJiajia, "拼音加加", cases: """
    zhong vy chang ug shui iv ting tq lei lw men mr leng lt dou dp hai hs hao hd san sf liang lh \
    dian dj miao mk lin ll lun lz kuai kx duan dc gua gb niu nn xie xm
    """)
checkScheme(.sogou, "搜狗", cases: "shui uv zhong vs niu nq ting t; nü ny guai gy xue xt lei lz jia jw")
let layouts: [Scheme] = [1, 2, 4, 5, 6, 7].map { .system($0) }
check(layouts == [.standard, .microsoft, .xiaohe, .ziranma, .pinyinJiajia, .sogou]
      && Scheme.system(nil) == .standard && Scheme.system(99) == .standard, "系统的布局编号对应到方案")
check(layouts.allSatisfy { Keymap($0).rows.flatMap(\.keycaps).allSatisfy { $0.finals.count <= 2 } }, "每个键帽最多两行韵母")

let keymap = Keymap(.ziranma)
check(keymap.rows.flatMap(\.keycaps).count == 26 && keymap.columns == 10, "不用分号键的方案只画 26 个键帽")
let withSemicolon = Keymap(Scheme(initials: [:], finals: [";": ["ing"]]))
check(withSemicolon.rows[1].keycaps.last?.finals == ["ing"] && KeymapView(keymap: withSemicolon).size.width == 508,
      "用到分号键的方案会画出它，悬浮窗随之变宽")

// MARK: 展示规则

func model(_ mode: VisibilityModel.Mode = .auto, shuangpin: Bool = true, target: Int? = 1) -> VisibilityModel {
    var m = VisibilityModel()
    m.mode = mode; m.isShuangpin = shuangpin; m.setTarget(target)
    return m
}
var m = model()
check(m.isVisible, "自动模式：双拼且有输入目标时展示")
m.isShuangpin = false
check(!m.isVisible, "自动模式：切走双拼后隐藏")
check(!model(target: nil).isVisible, "自动模式：没有输入目标时不展示")
m = model(); m.isSecure = true
check(!m.isVisible, "自动模式：密码框不展示")
m = model(); m.hotKeyPressed()
check(!m.isVisible, "自动模式：按快捷键临时隐藏")
m.hotKeyPressed()
check(m.isVisible && !m.isForced, "自动模式：再按恢复")
m.hotKeyPressed(); m.setTarget(2)
check(m.isVisible, "临时隐藏只对当前输入目标有效")
m = model(shuangpin: false); m.hotKeyPressed()
check(m.isVisible, "自动模式：全拼时按快捷键仍可展示")
m.isShuangpin = true; m.hotKeyPressed()
check(!m.isVisible, "手动展示后切到双拼，按一次就隐藏")
m = model(.manual)
check(!m.isVisible, "手动模式：不自动展示")
m.hotKeyPressed()
check(m.isVisible, "手动模式：按快捷键展示")
m.setTarget(nil)
check(!m.isVisible, "手动模式：失去焦点后隐藏")
m = model(.manual, target: nil); m.hotKeyPressed(); m.setTarget(5)
check(m.isVisible, "没有目标时展示，点进输入控件后保留")
m.appSwitched()
check(!m.isVisible, "切换 app 后隐藏")
check(model(target: nil).needsTracking && !model(shuangpin: false).needsTracking && !model(.manual).needsTracking,
      "只有自动模式下用双拼时才在后台跟踪")
m = model(.manual, shuangpin: false); m.hotKeyPressed()
check(m.needsTracking, "手动展示期间也要跟踪")
m = model(shuangpin: false); m.hotKeyPressed(); m.isLocked = true
m.setTarget(2); m.setTarget(nil); m.appSwitched()
check(m.isVisible && !m.needsTracking, "锁定后切换输入目标和 app 都不消失，也不用跟踪")
m.isLocked = false
check(!m.isVisible, "解锁后恢复原来的规则")
m = model(); m.isLocked = true; m.hotKeyPressed()
check(!m.isVisible && !m.isLocked, "锁定时按快捷键：解锁并隐藏")

// MARK: 位置计算（AppKit 坐标，y 轴向上）

let screen = CGRect(x: 0, y: 0, width: 1733, height: 1130)
let size = CGSize(width: 496, height: 160)
func place(_ a: Anchors, _ s: CGRect = screen) -> (panel: CGRect, zone: Placement.Zone)? {
    Placement.avoidZone(a, screen: s).map { (CGRect(origin: Placement.origin(size: size, zone: $0, screen: s), size: size), $0) }
}
func clear(_ a: Anchors, _ s: CGRect = screen) -> Bool {
    guard let (p, z) = place(a, s) else { return false }
    return s.contains(p) && !p.intersects(z.rect) && [a.caret, a.candidate].allSatisfy { $0.map { !p.intersects($0) } ?? true }
}
let chat = Anchors(caret: CGRect(x: 644, y: 343, width: 1, height: 16), control: CGRect(x: 586, y: 290, width: 541, height: 74))
check(clear(chat) && place(chat)!.panel.minY > chat.control!.maxY, "聊天输入控件：放在上方，不遮挡")
check(place(chat)!.panel.minX == 586, "小控件：与控件左边缘对齐")
let bottom = Anchors(caret: CGRect(x: 400, y: 10, width: 1, height: 20), control: CGRect(x: 320, y: 5, width: 1170, height: 27))
check(clear(bottom) && place(bottom)!.panel.minY >= 10 + 20 + 6 + 28, "屏幕底部：为翻到上方的候选词留出位置")
let top = Anchors(control: CGRect(x: 266, y: 1095, width: 1218, height: 24))
check(clear(top) && place(top)!.panel.maxY < 1095 - 34, "屏幕顶部（地址栏）：放在候选词下方")
let editor = CGRect(x: 200, y: 50, width: 1400, height: 1000)
let line = Anchors(caret: CGRect(x: 900, y: 600, width: 1, height: 18), control: editor)
check(clear(line) && place(line)!.panel.minY >= 618, "大编辑区：放在光标行上方")
let word = Anchors(candidate: CGRect(x: 477, y: 809, width: 397, height: 28), window: CGRect(x: 347, y: 0, width: 623, height: 986))
check(clear(word) && place(word)!.zone.level == .candidate && place(word)!.panel.minY >= 809 + 28 + 6 + 22, "Word：按候选词窗口定位，不遮挡光标行")
let left = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
let external = Anchors(caret: CGRect(x: -100, y: 500, width: 1, height: 18), control: CGRect(x: -1900, y: 0, width: 1900, height: 1000))
check(clear(external, left), "外接显示器（负坐标）：不越出屏幕")
check(Placement.avoidZone(Anchors(control: editor), screen: screen) == nil, "只知道大编辑区边框时，退到窗口右上角")
check(Placement.corner(size: size, of: nil, screen: screen) == CGPoint(x: 1221, y: 954), "没有窗口时放在屏幕右上角")
let tiny = CGRect(x: 0, y: 0, width: 520, height: 200)
let squeezed = Anchors(caret: CGRect(x: 100, y: 90, width: 1, height: 18), control: CGRect(x: 0, y: 80, width: 520, height: 40))
check(tiny.contains(place(squeezed, tiny)!.panel), "四边都放不下时仍在屏幕内")

func follow(_ a: Anchors, from b: Anchors) -> (moves: Bool, dy: CGFloat, dx: CGFloat) {
    let (p, z) = place(b)!
    var next = Placement.avoidZone(a, screen: screen)!
    next.anchorX = z.anchorX
    let o = Placement.origin(size: size, zone: next, screen: screen)
    return (Placement.shouldMove(from: p, to: o, zone: next), o.y - p.minY, o.x - p.minX)
}
func row(_ y: CGFloat, x: CGFloat = 900) -> Anchors { Anchors(caret: CGRect(x: x, y: y, width: 1, height: 18), control: editor) }
var f = follow(row(564, x: 210), from: row(600))
check(f.moves && f.dy == -36 && f.dx == 0, "换行后跟着向下移动，横向不动")
check(!follow(row(600, x: 1000), from: row(600)).moves, "同一行内打字时不动")
check(!follow(row(596), from: row(600)).moves, "几个点的误差不抖动")
let wordNext = Anchors(candidate: CGRect(x: 477, y: 737, width: 397, height: 28), window: word.window)
f = follow(wordNext, from: word)
check(f.moves && f.dy == -72, "Word：按候选词窗口向下跟随")
let clicked = Anchors(control: editor, window: editor, remembered: CGRect(x: 500, y: 400, width: 1, height: 22))
check(clear(clicked) && place(clicked)!.zone.level == .remembered && place(clicked)!.panel.minY >= 422, "拿不到光标时按点击的行定位")

// MARK: 光标矩形过滤（来自里程碑 1 的真实数据，左上角为原点）

let wechat = CGRect(x: 586, y: 805, width: 541, height: 74)
check(CaretRules.normalize(CGRect(x: 0, y: 0, width: 1, height: 0), control: wechat) == nil, "过滤微信的空矩形")
check(CaretRules.normalize(CGRect(x: 0, y: 1169, width: 0, height: 0), control: wechat) == nil, "过滤 Chromium 的错误坐标")
check(CaretRules.normalize(CGRect(x: 588, y: 850, width: 509, height: 16), control: wechat) == CGRect(x: 586, y: 850, width: 1, height: 16), "整行矩形只取纵向位置")
check(CaretRules.normalize(CGRect(x: 510, y: 1080, width: 0, height: 23), control: CGRect(x: 355, y: 1078, width: 1135, height: 27)) != nil, "接受宽度为 0 的光标")
check(WindowScanner.isCandidate(layer: 20, bounds: CGRect(x: 477, y: 331, width: 397, height: 28)), "识别候选词窗口")
check(!WindowScanner.isCandidate(layer: 20, bounds: CGRect(x: 0, y: 0, width: 1800, height: 1169)), "不把全屏浮层当成候选词窗口")

let chromeMain = CGRect(x: 0, y: 0, width: 1733, height: 1130), dropdown = CGRect(x: 207, y: 727, width: 1319, height: 418)
check(WindowScanner.host(of: CGRect(x: 279, y: 1095, width: 10, height: 24), in: [dropdown, chromeMain]) == chromeMain, "Chrome 的下拉建议不算换窗口")

// MARK: 记住的行

let oldWindow = CGRect(x: 0, y: 0, width: 800, height: 600), newWindow = oldWindow.offsetBy(dx: 30, dy: -20)
let typedRow = CGRect(x: 100, y: 300, width: 1, height: 22)
var memory = RowMemory()
memory.remember(typedRow, in: oldWindow, for: 1)
check(memory.row(in: oldWindow, for: 1) == typedRow && memory.row(in: oldWindow, for: 2) == nil, "每个 app 各记一行")
check(memory.row(in: newWindow, for: 1) == nil, "换了窗口就不再有效")
memory.windowChanged(from: oldWindow, to: newWindow, for: 1)
check(memory.row(in: newWindow, for: 1) == typedRow.offsetBy(dx: 30, dy: -20), "窗口平移时跟着平移")

// MARK: 识别 Electron app

func bundle(_ info: [String: Any]) -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).app")
    try! FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
    try! PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: url.appendingPathComponent("Contents/Info.plist"))
    return url
}
let renamed = bundle(["ElectronAsarIntegrity": [String: Any]()]), native = bundle(["CFBundleName": "x"])
check(FocusTracker.isElectron(renamed), "框架改了名的 Electron app（ChatGPT）也能认出")
check(!FocusTracker.isElectron(native), "普通 app 不当作 Electron")
for url in [renamed, native] { try! FileManager.default.removeItem(at: url) }

// MARK: 行为

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = AppController()
controller.guidesUser = false
var layout = 5   // 不受本机设置影响
controller.systemLayout = { layout }
// 测试不进入 app.run()，系统不会发启动通知，所以直接调用
controller.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
// 测试期间用户可能切换 app，这会按设计取消手动展示，所以不接收真实的切换通知
NSWorkspace.shared.notificationCenter.removeObserver(controller)
spin(0.5)

func pressHotKey() {
    var event: EventRef?
    CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
    SendEventToEventTarget(event, GetApplicationEventTarget())
    spin(0.3)
}
let frontBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier
check(controller.hotKey != nil, "⌃⌥K 注册成功")
check(!controller.panel.isVisible, "启动时不展示")
pressHotKey()
check(controller.panel.isVisible, "按快捷键后展示")
check(!app.isActive && !controller.panel.isKeyWindow, "展示时没有获取焦点")
check(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontBefore, "前台 app 不变")
check(controller.panel.ignoresMouseEvents, "点击穿透")
check(controller.panel.frame.size == CGSize(width: 496, height: 160), "尺寸为 496×160")
check(NSScreen.screens.contains { $0.visibleFrame.contains(controller.panel.frame) }, "完整位于屏幕可见区域内")
let inside = CGPoint(x: controller.panel.frame.midX, y: controller.panel.frame.midY)
controller.panel.updateHover(mouse: inside); spin(0.4)
check(abs(controller.panel.alphaValue - 0.25) < 0.01, "鼠标移到上面时变为 25% 不透明度")
controller.panel.updateHover(mouse: CGPoint(x: inside.x, y: controller.panel.frame.minY - 20)); spin(0.4)
check(controller.panel.alphaValue == 1, "鼠标移开后恢复")
pressHotKey()
check(!controller.panel.isVisible, "再按一次后隐藏")
pressHotKey()
// 模拟切换瞬间：通知说的是访达，而 frontmostApplication 还是原来的 app
let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")[0]
controller.perform(NSSelectorFromString("appActivated:"), with: Notification(
    name: NSWorkspace.didActivateApplicationNotification, userInfo: [NSWorkspace.applicationUserInfoKey: finder]))
check(controller.frontApp == finder, "以通知里的 app 为准")
check(!controller.panel.isVisible, "切换 app 后隐藏")

// 锁定
let panel = controller.panel
pressHotKey()
let lockCenter = panel.convertToScreen(panel.lockButton.frame).center
panel.updateHover(mouse: lockCenter)
check(!panel.ignoresMouseEvents, "鼠标在锁按钮上时接收点击")
check(panel.contentView!.trackingAreas.count == 1, "接收点击时由跟踪区发现鼠标移开")
panel.updateHover(mouse: panel.frame.center)
check(panel.ignoresMouseEvents, "移开锁按钮后恢复穿透")
panel.lockButton.performClick(nil)
panel.updateHover(mouse: panel.frame.center); spin(0.4)
check(panel.isLocked && !panel.ignoresMouseEvents && panel.alphaValue == 1, "锁定后整个悬浮窗可拖动，不变淡")
panel.setFrameOrigin(CGPoint(x: 300, y: 300))
controller.perform(NSSelectorFromString("appActivated:"), with: Notification(
    name: NSWorkspace.didActivateApplicationNotification, userInfo: [NSWorkspace.applicationUserInfoKey: finder]))
spin(0.5)
check(panel.isVisible && panel.frame.origin == CGPoint(x: 300, y: 300), "锁定后切换 app 不消失，停在拖到的位置")
panel.setFrameOrigin(CGPoint(x: -9000, y: -9000))
controller.perform(NSSelectorFromString("screensChanged"))
check(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) }, "显示器变化后锁定的悬浮窗仍在屏幕内")
pressHotKey()
check(!panel.isVisible && !panel.isLocked, "锁定时按快捷键解锁并隐藏")

check(HotKey(.standard) {} == nil, "快捷键被占用时返回 nil")

layout = 2; pressHotKey()
check(controller.panel.scheme == .microsoft && controller.panel.frame.width == 508
      && controller.panel.contentView!.frame.width == 508, "系统改用微软双拼后换图，并为分号键加宽")
layout = 5; pressHotKey(); pressHotKey()
check(controller.panel.scheme == .ziranma && controller.panel.frame.width == 496, "改回后恢复")
controller.choose(layout: 4)
check(controller.panel.scheme == .xiaohe && Scheme.loadLayout() == 4, "手动选的方案优先于系统布局，立即生效并保存")
controller.choose(layout: nil)
check(controller.panel.scheme == .ziranma && Scheme.loadLayout() == nil, "改回跟随系统")
pressHotKey()

// MARK: 首次引导

var chosen: [Int?] = []
func makeOnboarding(trusted: Bool) -> Onboarding {
    Onboarding(isTrusted: trusted, systemLayout: 4, layout: nil) { chosen.append($0) }
}
check(makeOnboarding(trusted: true).steps == [.welcome, .scheme], "已授权时跳过权限一步")
let onboarding = makeOnboarding(trusted: false)
check(onboarding.steps == [.welcome, .permission, .scheme] && onboarding.scheme == .xiaohe, "未授权时三步，默认用系统的方案")
onboarding.next(); onboarding.next(); onboarding.back()
check(onboarding.step == .permission, "可以返回上一步")
onboarding.layout = 2
check(onboarding.scheme == .microsoft && chosen == [2], "手动改方案后预览随之改变")
var finished = false
onboarding.onFinish = { finished = true }
onboarding.next()
check(!finished, "最后一步之前不算完成")
onboarding.next()
check(finished, "最后一步点按钮后完成")
check(Set(Scheme.layouts.map(\.id)) == [1, 2, 4, 5, 6, 7], "可选的方案与系统布局一一对应")
check(Scheme.followSystemTitle(4) == "跟随系统（小鹤）" && Scheme.followSystemTitle(nil) == "跟随系统（默认）", "标出系统当前的方案")

// MARK: 菜单

var menuState = StatusMenu.State(isPanelVisible: false, mode: .auto, shortcut: .standard, isShortcutRegistered: true, isTrusted: true,
                                 layout: nil, systemLayout: 5)
var clicks: [String] = []
let statusMenu = StatusMenu(currentState: { menuState }, onToggle: { clicks.append("toggle") },
                            onToggleMode: { clicks.append("mode") }, onChangeShortcut: { clicks.append("shortcut") },
                            onChooseLayout: { clicks.append("layout \($0 ?? 0)") })
func openMenu() -> [NSMenuItem] {
    statusMenu.menuNeedsUpdate(statusMenu.menu)
    return statusMenu.menu.items.filter { !$0.isSeparatorItem && !$0.isHidden }
}
check(openMenu().map(\.title) == ["显示键位图", "自动展示", "双拼方案", "修改快捷键…", "开机启动", "退出"], "已授权时的菜单项")
check(openMenu()[0].keyEquivalent == Shortcut.standard.menuKeyEquivalent && openMenu()[1].state == .on, "菜单标出快捷键和展示模式")
for title in ["显示键位图", "自动展示", "修改快捷键…"] { statusMenu.menu.performActionForItem(at: statusMenu.menu.indexOfItem(withTitle: title)) }
check(clicks == ["toggle", "mode", "shortcut"], "点击菜单项执行对应操作")
let schemeMenu = openMenu()[2].submenu!
check(schemeMenu.items.filter { $0.state == .on }.map(\.title) == ["跟随系统（自然码）"], "菜单标出当前方案")
schemeMenu.performActionForItem(at: schemeMenu.indexOfItem(withTitle: "小鹤"))
check(clicks.last == "layout 4", "在菜单里改方案")
menuState = .init(isPanelVisible: true, mode: .manual, shortcut: .standard, isShortcutRegistered: false, isTrusted: false,
                  layout: nil, systemLayout: 5)
check(openMenu()[0].title == "隐藏键位图（\(Shortcut.standard.display) 被占用）" && openMenu()[0].keyEquivalent.isEmpty, "快捷键被占用时写在菜单里")
check(openMenu()[1].state == .off && openMenu().contains { $0.title.hasPrefix("授予辅助功能") }, "未授权时出现授权入口")

// MARK: 修改快捷键

func key(_ code: Int, _ flags: NSEvent.ModifierFlags, _ chars: String = "") -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(code))!
}
let j = Shortcut(event: key(kVK_ANSI_J, [.control, .shift], "J"))
check(j.display == "⌃⇧J" && j.modifiers == controlKey | shiftKey, "录制并显示组合键 \(j.display)")
check(j.problem == nil, "⌃⇧J 可用")
check(Shortcut(event: key(kVK_ANSI_C, .command, "c")).problem != nil, "拒绝只有 ⌘ 的组合，避免抢走 ⌘C")
check(Shortcut(event: key(kVK_ANSI_A, [], "a")).problem != nil, "拒绝单个字母")
check(Shortcut(event: key(kVK_F6, [])).display == "F6" && Shortcut(event: key(kVK_F6, [])).problem == nil, "允许单独的功能键")
check(Shortcut(event: key(kVK_Space, .control, " ")).problem != nil, "拒绝系统占用的 ⌃空格（切换输入法）")

let store = UserDefaults(suiteName: "shuangpin-tests")!
check(Shortcut.load(from: store) == .standard, "没有保存过时用默认快捷键")
j.save(to: store)
check(Shortcut.load(from: store) == j, "保存后能读回")
VisibilityModel.Mode.manual.save(to: store)
check(VisibilityModel.Mode.load(from: store) == .manual && store.bool(forKey: "manualMode"), "展示模式保存后能读回")
store.removePersistentDomain(forName: "shuangpin-tests")

var errors: [String] = []
controller.showError = { title, _ in errors.append(title) }
controller.apply(j)
check(controller.shortcut == j && errors.isEmpty && HotKey(j) {} == nil, "换成新快捷键并注册")
var released: HotKey? = HotKey(.standard) {}
check(released != nil, "旧快捷键已释放")
controller.apply(.standard)
check(controller.shortcut == j && controller.hotKey != nil && errors.count == 1, "新快捷键被占用时提示并保留原来的")
released = nil
pressHotKey()
check(controller.panel.isVisible, "换快捷键后仍能展示")
controller.panel.hide()
UserDefaults.standard.removeObject(forKey: Shortcut.defaultsKey)

check(Shortcut.standard.menuKeyEquivalent == "k" && Shortcut(event: key(kVK_F6, [])).menuKeyEquivalent == nil, "菜单右侧只显示单个字符的主键")

let field = RecorderField(shortcut: .standard)
var reported: Shortcut?
field.onChange = { reported = $0 }
check(field.performKeyEquivalent(with: key(kVK_ANSI_J, [.control, .shift], "J")) && reported == j, "录制框能接到组合键")
check(!field.performKeyEquivalent(with: key(kVK_Escape, [])) && reported == j, "Esc 留给取消按钮")

// MARK: 外观截图

func snapshot(_ view: NSView, to path: String) {
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
if let dir = CommandLine.arguments.dropFirst().first {
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        // 离屏绘制拍不到毛玻璃，用纯色背景的键位图
        let keymap = KeymapView(keymap: Keymap(.ziranma), isFrosted: false)
        // 放进窗口里才会按屏幕的分辨率绘制
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: keymap.size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: appearance)
        window.contentView = NSHostingView(rootView: keymap)
        window.contentView!.layoutSubtreeIfNeeded()
        snapshot(window.contentView!, to: "\(dir)/keymap-\(name).png")
    }

    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
        let state = makeOnboarding(trusted: false)
        let window = OnboardingWindow(state: state, readSystemLayout: { 4 }, onClose: {})
        window.appearance = NSAppearance(named: appearance)
        for page in ["welcome", "permission", "granted", "scheme"] {
            if page == "granted" { state.isTrusted = true } else if page != "welcome" { state.next() }
            spin(0.6)
            snapshot(window.contentView!, to: "\(dir)/onboarding-\(page)-\(name).png")
        }
        check(window.contentView!.frame.size == OnboardingView.size, "引导窗口尺寸不随内容改变")
    }

    let (alert, field) = ShortcutRecorder.makeAlert(current: .standard)
    field.record(key(kVK_ANSI_C, .command, "c"))
    alert.window.appearance = NSAppearance(named: .aqua)
    alert.layout()
    snapshot(alert.window.contentView!, to: "\(dir)/recorder.png")
    check(!alert.buttons[0].isEnabled, "组合不可用时不能保存")

    let bar = NSImage(size: NSSize(width: 72, height: 18), flipped: false) { _ in
        NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 72, height: 18).fill()
        NSImage.menuBarIcon.draw(in: NSRect(x: 9, y: 0, width: 18, height: 18)); return true
    }
    try! bar.tiffRepresentation!.write(to: URL(fileURLWithPath: "\(dir)/menubar.tiff"))
}

print(failures == 0 ? "全部通过" : "\(failures) 项失败")
exit(failures == 0 ? 0 : 1)
