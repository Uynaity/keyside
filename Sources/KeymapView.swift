import SwiftUI

struct KeymapView: View {
    static let pitch: CGFloat = 48   // 每键占位，含间隙
    static let padding: CGFloat = 8
    static let cornerRadius: CGFloat = 12
    let keymap: Keymap
    var isFrosted = true   // 导出配图时用纯色，离屏绘制拍不到毛玻璃

    var size: CGSize {
        CGSize(width: Self.pitch * keymap.columns + Self.padding * 2,
               height: Self.pitch * CGFloat(keymap.rows.count) + Self.padding * 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(keymap.rows, id: \.offset) { row in
                HStack(spacing: 0) {
                    ForEach(row.keycaps, id: \.key) { KeycapView(keycap: $0) }
                }
                .padding(.leading, row.offset * Self.pitch)
            }
        }
        .padding(Self.padding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background {
            if isFrosted { FrostedGlass(cornerRadius: Self.cornerRadius) } else { shape.fill(Color(nsColor: .windowBackgroundColor)) }
        }
        .overlay(shape.strokeBorder(Color(nsColor: .separatorColor)))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.cornerRadius) }
}

/// 模糊窗口后面内容的背景。系统开启“降低透明度”时自动变为不透明。
struct FrostedGlass: NSViewRepresentable {
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active   // 悬浮窗从不获取焦点，跟随窗口状态会一直是失效的样子
        guard cornerRadius > 0 else { return view }
        // 窗口后面的模糊由系统合成，圆角要用 maskImage 裁，窗口阴影才会跟着变圆
        let side = cornerRadius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) {
            NSBezierPath(roundedRect: $0, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private struct KeycapView: View {
    static let side = KeymapView.pitch - 4
    let keycap: Keycap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(String(keycap.key)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let initial = keycap.initial {
                    Text(initial).fontWeight(.medium).foregroundStyle(Color(nsColor: .linkColor))
                }
            }
            .font(.system(size: 12))
            Spacer(minLength: 0)
            ForEach(keycap.finals, id: \.self) {
                Text($0).font(.system(size: 11, weight: .medium)).frame(height: 12)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(width: Self.side, height: Self.side)
        .background(Color(nsColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
        .frame(width: KeymapView.pitch, height: KeymapView.pitch)
    }
}
