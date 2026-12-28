// 记录所有浮层窗口（layer > 0）的所属程序、层级和边框，用来找候选词窗口。不需要任何权限。
import AppKit
let url = URL(fileURLWithPath: CommandLine.arguments[1])
FileManager.default.createFile(atPath: url.path, contents: nil)
let h = try! FileHandle(forWritingTo: url)
var seen = Set<String>()
let start = Date()
while Date().timeIntervalSince(start) < 1500 {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    let front = list.first { ($0[kCGWindowLayer as String] as? Int) == 0 }?[kCGWindowOwnerName as String] as? String ?? "?"
    for w in list {
        guard let layer = w[kCGWindowLayer as String] as? Int, layer > 0,
              let owner = w[kCGWindowOwnerName as String] as? String, owner != "CaretProbe",
              let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d) else { continue }
        let b = "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"
        guard seen.insert("\(front)|\(owner)|\(layer)|\(b)").inserted else { continue }
        let o: [String: Any] = ["t": Int(Date().timeIntervalSince(start)), "clock": Int(Date().timeIntervalSince1970), "front": front, "owner": owner, "layer": layer, "bounds": b]
        h.write(try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) + Data("\n".utf8))
    }
    Thread.sleep(forTimeInterval: 0.2)
}
