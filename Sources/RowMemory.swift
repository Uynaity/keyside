import CoreGraphics
import Darwin

/// 记住每个 app 上次打字或点击的那一行，拿不到光标时用来定位。所在窗口变了就不再有效，窗口平移时跟着平移。
struct RowMemory {
    private var entries: [pid_t: (row: CGRect, window: CGRect?)] = [:]

    mutating func remember(_ row: CGRect, in window: CGRect?, for pid: pid_t) {
        entries[pid] = (row, window)
    }

    func row(in window: CGRect?, for pid: pid_t) -> CGRect? {
        guard let entry = entries[pid], entry.window == window else { return nil }
        return entry.row
    }

    mutating func windowChanged(from old: CGRect, to new: CGRect, for pid: pid_t) {
        guard new.size == old.size, let entry = entries[pid], entry.window == old else { return }
        entries[pid] = (entry.row.offsetBy(dx: new.minX - old.minX, dy: new.minY - old.minY), new)
    }
}
