import Foundation

/// 一套双拼方案：每个键代表哪些声母和韵母。只有数据，不涉及键盘排列。
/// 新增方案时在下面加一个静态值，接到 system(_:) 和 layouts 上，并在 Tests/main.swift 里用 checkScheme 核对。
struct Scheme: Equatable {
    let initials: [Character: String]   // 只列与字母不同的声母
    let finals: [Character: [String]]
}

/// macOS 自带的六种布局，名称与系统“双拼布局”菜单一致。数据由系统输入引擎逐键读出。
extension Scheme {
    /// 系统设置里保存的布局编号。没设置过或遇到不认识的编号时按“默认”处理，与系统一致。
    static func system(_ layout: Int?) -> Scheme {
        switch layout {
        case 2: return .microsoft
        case 4: return .xiaohe
        case 5: return .ziranma
        case 6: return .pinyinJiajia
        case 7: return .sogou
        default: return .standard
        }
    }

    /// 布局编号和名称，顺序与系统“双拼布局”菜单一致
    static let layouts: [(id: Int, name: String)] = [
        (1, "默认"), (7, "搜狗"), (6, "拼音加加"), (2, "微软"), (4, "小鹤"), (5, "自然码"),
    ]
    static func followSystemTitle(_ systemLayout: Int?) -> String {
        "跟随系统（\(layouts.first { $0.id == systemLayout }?.name ?? layouts[0].name)）"
    }

    // 用户手动选的布局编号，nil 表示跟随系统
    private static let defaultsKey = "schemeLayout"
    static func loadLayout(from defaults: UserDefaults = .standard) -> Int? { defaults.object(forKey: defaultsKey) as? Int }
    static func saveLayout(_ layout: Int?, to defaults: UserDefaults = .standard) {
        if let layout { defaults.set(layout, forKey: defaultsKey) } else { defaults.removeObject(forKey: defaultsKey) }
    }

    /// 默认（与智能 ABC 相同）
    static let standard = Scheme(
        initials: ["A": "zh", "E": "ch", "V": "sh"],
        finals: [
            "Q": ["ei"], "W": ["ian"], "E": ["e"], "R": ["iu"], "T": ["iang", "uang"],
            "Y": ["ing"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["uan"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["ia", "ua"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ao"], "L": ["ai"],

            "Z": ["iao"], "X": ["ie"], "C": ["in", "uai"], "V": ["ü"], "B": ["ou"], "N": ["un"], "M": ["ui", "ue", "üe"],
        ])

    /// 微软
    static let microsoft = Scheme(
        initials: ["U": "sh", "I": "ch", "V": "zh"],
        finals: [
            "Q": ["iu"], "W": ["ia", "ua"], "E": ["e"], "R": ["uan"], "T": ["ue", "üe"],
            "Y": ["uai", "ü"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["un"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["iang", "uang"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ao"], "L": ["ai"], ";": ["ing"],

            "Z": ["ei"], "X": ["ie"], "C": ["iao"], "V": ["ui", "ue", "üe"], "B": ["ou"], "N": ["in"], "M": ["ian"],
        ])

    /// 小鹤
    static let xiaohe = Scheme(
        initials: ["U": "sh", "I": "ch", "V": "zh"],
        finals: [
            "Q": ["iu"], "W": ["ei"], "E": ["e"], "R": ["uan"], "T": ["ue", "üe"],
            "Y": ["un"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["ie"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["ai"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ing", "uai"], "L": ["iang", "uang"],

            "Z": ["ou"], "X": ["ia", "ua"], "C": ["ao"], "V": ["ui", "ü"], "B": ["in"], "N": ["iao"], "M": ["ian"],
        ])

    /// 常用（即自然码）
    static let ziranma = Scheme(
        initials: ["U": "sh", "I": "ch", "V": "zh"],
        finals: [
            "Q": ["iu"], "W": ["ia", "ua"], "E": ["e"], "R": ["uan"], "T": ["ue", "üe"],
            "Y": ["ing", "uai"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["un"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["iang", "uang"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ao"], "L": ["ai"],

            "Z": ["ei"], "X": ["ie"], "C": ["iao"], "V": ["ui", "ü"], "B": ["ou"], "N": ["in"], "M": ["ian"],
        ])

    /// 拼音加加
    static let pinyinJiajia = Scheme(
        initials: ["U": "ch", "I": "sh", "V": "zh"],
        finals: [
            "Q": ["ing"], "W": ["ei"], "E": ["e"], "R": ["en"], "T": ["eng"],
            "Y": ["ong", "iong"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["ou"],

            "A": ["a"], "S": ["ai"], "D": ["ao"], "F": ["an"], "G": ["ang"],
            "H": ["iang", "uang"], "J": ["ian"], "K": ["iao"], "L": ["in"],

            "Z": ["un"], "X": ["uai", "ue", "üe"], "C": ["uan"], "V": ["ui", "ü"], "B": ["ia", "ua"], "N": ["iu"], "M": ["ie"],
        ])

    /// 搜狗
    static let sogou = Scheme(
        initials: ["U": "sh", "I": "ch", "V": "zh"],
        finals: [
            "Q": ["iu"], "W": ["ia", "ua"], "E": ["e"], "R": ["uan"], "T": ["ue", "üe"],
            "Y": ["uai", "ü"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["un"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["iang", "uang"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ao"], "L": ["ai"], ";": ["ing"],

            "Z": ["ei"], "X": ["ie"], "C": ["iao"], "V": ["ui"], "B": ["ou"], "N": ["in"], "M": ["ian"],
        ])
}
