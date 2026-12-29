/// 一套双拼方案：每个键代表哪些声母和韵母。只有数据，不涉及键盘排列。
/// 新增方案时在下面加一个静态值，并在 Tests/main.swift 里用 checkScheme 核对。
struct Scheme {
    let initials: [Character: String]   // 只列与字母不同的声母
    let finals: [Character: [String]]
}

extension Scheme {
    static let ziranma = Scheme(
        initials: ["U": "sh", "I": "ch", "V": "zh"],
        finals: [
            "Q": ["iu"], "W": ["ia", "ua"], "E": ["e"], "R": ["uan"], "T": ["ue", "üe"],
            "Y": ["ing", "uai"], "U": ["u"], "I": ["i"], "O": ["o", "uo"], "P": ["un"],

            "A": ["a"], "S": ["ong", "iong"], "D": ["iang", "uang"], "F": ["en"], "G": ["eng"],
            "H": ["ang"], "J": ["an"], "K": ["ao"], "L": ["ai"],

            "Z": ["ei"], "X": ["ie"], "C": ["iao"], "V": ["ui", "ü"], "B": ["ou"], "N": ["in"], "M": ["ian"],
        ])
}
