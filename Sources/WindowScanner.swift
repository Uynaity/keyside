import CoreGraphics
import Foundation

/// 从系统窗口列表读取指定 app 的候选词窗口和普通窗口（按窗口编号）。不需要任何权限。返回屏幕坐标（左上角为原点）。
enum WindowScanner {
    static func scan(pid: pid_t) -> (candidate: CGRect?, windows: [Int: CGRect]) {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return (nil, [:]) }
        var candidate: CGRect?, windows: [Int: CGRect] = [:]
        for w in list where w[kCGWindowOwnerPID as String] as? pid_t == pid {
            guard let layer = w[kCGWindowLayer as String] as? Int,
                  let d = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: d) else { continue }
            if layer == 0, r.height > 60, let id = w[kCGWindowNumber as String] as? Int { windows[id] = r }
            if candidate == nil, isCandidate(layer: layer, bounds: r) { candidate = r }
        }
        return (candidate, windows)
    }

    /// 输入目标所在的窗口：包含该位置的最大窗口。下拉建议之类的小窗口会盖在上面，不能取最前面的。
    static func host(of anchor: CGRect?, in windows: [CGRect]) -> CGRect? {
        let hits = anchor.map { a in windows.filter { $0.contains(CGPoint(x: a.midX, y: a.midY)) } } ?? []
        return (hits.isEmpty ? windows : hits).max { $0.width * $0.height < $1.width * $1.height }
    }

    /// 实测：系统输入法的候选词窗口由当前 app 持有，层级 20，收起时 397×28。展开后更高，所以放宽高度。
    static func isCandidate(layer: Int, bounds r: CGRect) -> Bool {
        layer == 20 && (100...900).contains(r.width) && (20...400).contains(r.height)
    }
}
