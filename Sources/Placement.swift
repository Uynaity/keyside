import CoreGraphics

/// 已知的屏幕位置，AppKit 坐标（左下角为原点，y 轴向上）。
struct Anchors: Equatable {
    var caret: CGRect?
    var control: CGRect?
    var candidate: CGRect?   // 候选词窗口
    var window: CGRect?
    var remembered: CGRect?  // 拿不到光标时，上次打字或点击的那一行

    /// 光标所在行。候选词窗口上方就是光标行。
    var row: CGRect? { caret ?? candidate.map(Placement.row(above:)) }
    /// 最能代表输入位置的矩形，用来判断在哪个窗口、哪块屏幕
    var reference: CGRect? { caret ?? candidate ?? remembered ?? control ?? window }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
    var area: CGFloat { width * height }
}

/// 计算悬浮窗位置。规则见 docs/development.md 2.2 节。
enum Placement {
    static let gap: CGFloat = 8
    static let cornerInset: CGFloat = 16
    static let smallControlHeight: CGFloat = 200
    static let rowHeight: CGFloat = 22      // 拿不到光标时假定的行高
    static let jitterTolerance: CGFloat = 12

    /// 采用的定位级别
    enum Level: String { case caret, candidate, remembered, control, window }

    struct Zone: Equatable {
        var rect: CGRect
        var anchorX: CGFloat
        var level: Level
    }

    /// 避让区。拿不到可用位置时返回 nil，由调用方退到窗口右上角。
    static func avoidZone(_ a: Anchors, screen: CGRect) -> Zone? {
        let small = a.control.flatMap { $0.height > 0 && $0.height <= smallControlHeight ? $0 : nil }
        let row = a.row ?? (small == nil ? a.remembered : nil)
        guard let base = small ?? row else { return nil }

        let candidate = a.candidate ?? expectedCandidate(row: row ?? base, screen: screen)
        var rect = base
        if small == nil {
            // 大编辑区：整行都要避开，否则放在左右两侧会盖住同一行的文字
            let span = a.control ?? a.window ?? screen
            rect = CGRect(x: span.minX, y: base.minY, width: span.width, height: base.height)
        }
        if let row { rect = rect.union(row) }
        let level: Level = a.caret != nil ? .caret : a.candidate != nil ? .candidate : small != nil ? .control : .remembered
        return Zone(rect: rect.union(candidate), anchorX: small?.minX ?? base.minX, level: level)
    }

    static func row(above candidate: CGRect) -> CGRect {
        CGRect(x: candidate.minX, y: candidate.maxY + SystemIME.candidateGap, width: 1, height: rowHeight)
    }

    /// 以点击位置为中心的一行
    static func row(at point: CGPoint) -> CGRect {
        CGRect(x: point.x, y: point.y - rowHeight / 2, width: 1, height: rowHeight)
    }

    /// 跟随光标：换行或碰到避让区时移动，几个点的误差不动，避免抖动。
    static func shouldMove(from current: CGRect, to origin: CGPoint, zone: Zone) -> Bool {
        abs(origin.y - current.minY) > jitterTolerance || abs(origin.x - current.minX) > 0.5 || current.intersects(zone.rect)
    }

    /// 候选词窗口还没出现时预留的位置：光标行下方，屏幕底部放不下时改到上方。
    static func expectedCandidate(row: CGRect, screen: CGRect) -> CGRect {
        let size = SystemIME.candidateSize, gap = SystemIME.candidateGap
        let below = row.minY - gap - size.height
        let y = below >= screen.minY ? below : row.maxY + gap
        return CGRect(origin: CGPoint(x: row.minX, y: y), size: size)
    }

    /// 按上、下、右、左的顺序选第一个放得下的位置，都不行时取遮挡最少的。
    static func origin(size: CGSize, zone: Zone, screen: CGRect) -> CGPoint {
        let r = zone.rect
        let aligned = clamp(CGPoint(x: zone.anchorX, y: r.midY - size.height / 2), size: size, to: screen)
        let options = [
            CGPoint(x: aligned.x, y: r.maxY + gap),
            CGPoint(x: aligned.x, y: r.minY - gap - size.height),
            CGPoint(x: r.maxX + gap, y: aligned.y),
            CGPoint(x: r.minX - gap - size.width, y: aligned.y),
        ]
        if let fit = options.first(where: { screen.contains(CGRect(origin: $0, size: size)) }) { return fit }
        func overlap(_ p: CGPoint) -> CGFloat { CGRect(origin: p, size: size).intersection(r).area }
        return options
            .map { clamp($0, size: size, to: screen) }
            .min { overlap($0) < overlap($1) }!
    }

    /// 窗口右上角，限制在屏幕可见区域内。
    static func corner(size: CGSize, of window: CGRect?, screen: CGRect) -> CGPoint {
        let w = window.map { $0.intersection(screen) }.flatMap { $0.isNull ? nil : $0 } ?? screen
        let origin = CGPoint(x: w.maxX - size.width - cornerInset, y: w.maxY - size.height - cornerInset)
        return clamp(origin, size: size, to: screen)
    }

    /// 移动 origin，使该尺寸的矩形不越出屏幕
    private static func clamp(_ p: CGPoint, size: CGSize, to screen: CGRect) -> CGPoint {
        CGPoint(x: max(screen.minX, min(p.x, screen.maxX - size.width)),
                y: max(screen.minY, min(p.y, screen.maxY - size.height)))
    }
}
