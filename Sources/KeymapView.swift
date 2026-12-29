import SwiftUI

struct KeymapView: View {
    static let pitch: CGFloat = 48   // 每键占位，含间隙
    static let padding: CGFloat = 8
    let keymap: Keymap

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
        .background(Color(nsColor: .windowBackgroundColor), in: shape)
        .overlay(shape.strokeBorder(Color(nsColor: .separatorColor)))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }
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
