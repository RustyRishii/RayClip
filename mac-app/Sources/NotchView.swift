import SwiftUI

/// The black, rounded panel that drops down from the notch and renders the
/// current NotchController content. Collapsed = a thin lozenge flush with the
/// top; expanded = a card with the screenshot/message/demo.
struct NotchView: View {
    @ObservedObject var controller: NotchController

    var body: some View {
        VStack {
            panel
                .frame(width: controller.expanded ? NotchController.panelWidth - 12 : 200,
                       height: controller.expanded ? NotchController.panelHeight - 14 : 32)
                .animation(.spring(response: 0.45, dampingFraction: 0.78), value: controller.expanded)
            Spacer(minLength: 0)
        }
        .frame(width: NotchController.panelWidth, height: NotchController.panelHeight)
    }

    private var panel: some View {
        ZStack {
            // The notch body: black, rounded, hard top corners so it reads as
            // "hanging from the top edge."
            UnevenRoundedRectangle(
                topLeadingRadius: 0, bottomLeadingRadius: 22,
                bottomTrailingRadius: 22, topTrailingRadius: 0
            )
            .fill(Color.black)

            if controller.expanded {
                content
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: 0, bottomLeadingRadius: 22,
            bottomTrailingRadius: 22, topTrailingRadius: 0))
    }

    @ViewBuilder
    private var content: some View {
        switch controller.content {
        case .hidden:
            EmptyView()
        case .screenshot(let device):
            screenshotCard(device: device)
        case .message(let symbol, let text):
            messageCard(symbol: symbol, text: text)
        case .demo(let step):
            demoCard(step: step)
        }
    }

    // MARK: Screenshot

    private func screenshotCard(device: String) -> some View {
        HStack(spacing: 12) {
            thumb
            VStack(alignment: .leading, spacing: 6) {
                Text("Screenshot from \(device)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    notchButton("Copy", "doc.on.doc", prominent: true) {
                        controller.dismiss(); SyncManager.shared.fetchPendingImage()
                    }
                    notchButton("Download", "arrow.down.circle", prominent: false) {
                        controller.dismiss(); SyncManager.shared.downloadPendingImage()
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var thumb: some View {
        Group {
            if let img = controller.thumbnail {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.1)
                    Image(systemName: "photo").foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.12)))
    }

    // MARK: Message

    private func messageCard(symbol: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.green)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    // MARK: Demo

    private func demoCard(step: Int) -> some View {
        let steps = [
            ("paperclip", "RayClip keeps your clipboard in sync"),
            ("doc.on.doc", "Copy on your phone — it lands here"),
            ("photo", "Screenshots arrive right here, in the notch"),
        ]
        let s = steps[min(step, steps.count - 1)]
        return HStack(spacing: 12) {
            Image(systemName: s.0)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 40)
            Text(s.1)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: Button

    private func notchButton(_ title: String, _ symbol: String, prominent: Bool,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(prominent ? Color.white : Color.white.opacity(0.14))
            )
            .foregroundStyle(prominent ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
    }
}
