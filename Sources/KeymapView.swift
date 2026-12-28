import SwiftUI

struct KeymapView: View {
    static let pitch: CGFloat = 48
    static let padding: CGFloat = 8
    static let size = CGSize(width: pitch * 10 + padding * 2, height: pitch * 3 + padding * 2)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Keymap.rows, id: \.offset) { row in
                HStack(spacing: 0) {
                    ForEach(row.keys, id: \.letter) { KeycapView(key: $0) }
                }
                .padding(.leading, row.offset * Self.pitch)
            }
        }
        .padding(Self.padding)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor), in: shape)
        .overlay(shape.strokeBorder(Color(nsColor: .separatorColor)))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }
}

private struct KeycapView: View {
    let key: Keycap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(key.letter).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let initial = key.initial {
                    Text(initial).fontWeight(.medium).foregroundStyle(Color(nsColor: .linkColor))
                }
            }
            .font(.system(size: 12))
            Spacer(minLength: 0)
            ForEach(key.finals, id: \.self) {
                Text($0).font(.system(size: 11, weight: .medium)).frame(height: 12)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(width: 44, height: 44)
        .background(Color(nsColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
        .frame(width: KeymapView.pitch, height: KeymapView.pitch)
    }
}
