import SwiftUI

/// Explains what Rayclip stores, where, and the one permission it asks for.
struct PrivacyView: View {
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Privacy & permissions").font(.headline)
                Spacer()
                Button("Done") { isPresented = false }
            }
            .padding(16)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    row("lock.shield.fill", .primary, "End-to-end encrypted",
                        "Every clip is encrypted on this Mac with AES-256 before it leaves. Only your paired phone holds the matching key.")
                    row("server.rack", .primary.opacity(0.82), "The server can't read your clips",
                        "The relay only forwards encrypted data and never writes it to disk. It can't decrypt anything it passes along.")
                    row("key.fill", .primary.opacity(0.74), "Pairing stays on this Mac",
                        "Your pairing key is stored locally in your macOS user account and is never uploaded.")
                    row("bell.badge", .primary.opacity(0.66), "Notifications (optional)",
                        "Only used to alert you when a screenshot arrives from your phone, with a Copy button. Nothing else.")
                    row("photo.on.rectangle.angled", .primary.opacity(0.58), "Screenshots stay on demand",
                        "A screenshot from your phone is fetched only when you click to copy it — it never silently overwrites your clipboard.")
                }
                .padding(20)
            }
        }
        .frame(width: 420, height: 460)
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(color)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline).fontWeight(.semibold)
                Text(body).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
