/// 键位图上的一个键帽。
struct Keycap {
    let letter: String
    let initial: String?   // 只有 zh、ch、sh 与字母不同，需要标出
    let finals: [String]

    init(_ letter: String, _ finals: String..., initial: String? = nil) {
        self.letter = letter
        self.initial = initial
        self.finals = finals
    }
}

/// 自然码键位。每排的 offset 是相对第一排的右移量，单位为键宽，与 MacBook 键盘一致。
enum Keymap {
    static let rows: [(offset: Double, keys: [Keycap])] = [
        (0, [
            Keycap("Q", "iu"), Keycap("W", "ia", "ua"), Keycap("E", "e"), Keycap("R", "uan"),
            Keycap("T", "ue", "üe"), Keycap("Y", "ing", "uai"), Keycap("U", "u", initial: "sh"),
            Keycap("I", "i", initial: "ch"), Keycap("O", "o", "uo"), Keycap("P", "un"),
        ]),
        (0.25, [
            Keycap("A", "a"), Keycap("S", "ong", "iong"), Keycap("D", "iang", "uang"), Keycap("F", "en"),
            Keycap("G", "eng"), Keycap("H", "ang"), Keycap("J", "an"), Keycap("K", "ao"), Keycap("L", "ai"),
        ]),
        (0.75, [
            Keycap("Z", "ei"), Keycap("X", "ie"), Keycap("C", "iao"), Keycap("V", "ui", "ü", initial: "zh"),
            Keycap("B", "ou"), Keycap("N", "in"), Keycap("M", "ian"),
        ]),
    ]
}
