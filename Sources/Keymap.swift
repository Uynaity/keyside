/// 键位图上的一个键帽。
struct Keycap {
    let key: Character
    let initial: String?   // 与字母不同时才标出
    let finals: [String]
}

/// 键位图：把双拼方案排到键盘上。
struct Keymap {
    struct Row {
        let offset: Double   // 相对第一排的右移量，单位为键宽
        let keycaps: [Keycap]
    }

    let rows: [Row]

    /// 最宽一排的右端，单位为键宽
    var columns: Double { rows.map { $0.offset + Double($0.keycaps.count) }.max() ?? 0 }

    init(_ scheme: Scheme) {
        rows = Self.keyboard.map { offset, keys in
            // 字母键总是展示；分号键只在方案用到它时展示（例如微软双拼）
            let shown = keys.filter { $0.isLetter || scheme.finals[$0] != nil }
            return Row(offset: offset, keycaps: shown.map {
                var finals = scheme.finals[$0] ?? []
                // 键帽只放得下两行。üe 在 j、q、x、y 后写作 ue，三个韵母时只标 ue
                if finals.count > 2 { finals.removeAll { $0 == "üe" } }
                return Keycap(key: $0, initial: scheme.initials[$0], finals: finals)
            })
        }
    }

    /// 字母区的排列和错位，各型号 MacBook 相同
    private static let keyboard: [(offset: Double, keys: String)] = [
        (0, "QWERTYUIOP"),
        (0.25, "ASDFGHJKL;"),
        (0.75, "ZXCVBNM"),
    ]
}
