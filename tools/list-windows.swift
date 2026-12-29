// 列出屏幕上的浮层窗口（所属程序、层级和边框），用来重新确认候选词窗口的特征，见 Sources/SystemIME.swift。
// 用法：运行 swift tools/list-windows.swift，切到别的 app 里用双拼打字，按 Ctrl+C 结束。不需要任何权限。
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)   // 输出到文件时也逐行写入
var seen = Set<String>()
while true {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    let front = list.first { $0[kCGWindowLayer as String] as? Int == 0 }?[kCGWindowOwnerName as String] as? String ?? "?"
    for window in list {
        guard let layer = window[kCGWindowLayer as String] as? Int, layer > 0,
              let owner = window[kCGWindowOwnerName as String] as? String,
              let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: dictionary) else { continue }
        let line = "前台=\(front) 所属=\(owner) 层级=\(layer) 位置=\(Int(r.minX)),\(Int(r.minY)) 尺寸=\(Int(r.width))×\(Int(r.height))"
        if seen.insert(line).inserted { print(line) }
    }
    Thread.sleep(forTimeInterval: 0.2)
}
