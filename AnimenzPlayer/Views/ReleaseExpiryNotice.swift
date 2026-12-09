#if os(iOS)
import SwiftUI

struct ReleaseExpiryNotice: View {
    @Environment(\.isSearching) private var isSearching
    let deadline: String
    let dismiss: () -> Void

    var body: some View {
        if !isSearching {
            notice
                .padding(.vertical, 8)
        }
    }

    private var notice: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Color.accentColor)
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Reinstall by \(deadline)")
                    .font(.subheadline.weight(.medium))
                Text("This build stops opening after that. Reinstall from your Mac over the current app to keep your library and history.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            Button(action: dismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.title3)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss reminder")
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 12)
    }
}
#endif
