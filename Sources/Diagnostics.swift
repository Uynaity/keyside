import Foundation

/// 诊断日志，只在用 `--log 路径` 启动时开启。只记录 app、控件类型和位置，不记录文字内容和窗口标题。
final class Diagnostics {
    private let file: FileHandle
    private let started = Date()
    private var last = ""

    init?() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--log"), i + 1 < args.count else { return nil }
        FileManager.default.createFile(atPath: args[i + 1], contents: nil)
        guard let file = FileHandle(forWritingAtPath: args[i + 1]) else { return nil }
        self.file = file
    }

    func record(app: String?, role: String?, target: Int?, trusted: Bool, shuangpin: Bool,
                level: Placement.Level?, anchors a: Anchors, panel: CGRect?) {
        func s(_ r: CGRect?) -> String { r.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" } ?? "-" }
        let line = [
            "trusted=\(trusted)", "app=\(app ?? "-")", "role=\(role ?? "-")", "target=\(target.map(String.init) ?? "-")",
            "shuangpin=\(shuangpin)", "level=\(level?.rawValue ?? "hidden")",
            "caret=\(s(a.caret))", "control=\(s(a.control))", "candidate=\(s(a.candidate))",
            "window=\(s(a.window))", "remembered=\(s(a.remembered))", "panel=\(s(panel))",
        ].joined(separator: " ")
        guard line != last else { return }
        last = line
        file.write(Data(String(format: "%.1f ", Date().timeIntervalSince(started)).utf8) + Data((line + "\n").utf8))
    }
}
