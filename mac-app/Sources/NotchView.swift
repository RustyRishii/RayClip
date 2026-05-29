import SwiftUI

/// The notch panel content. A black `NotchShape` sits at the top center; its
/// frame animates between compact and expanded with the bouncy notch spring.
/// Only the shape is hit-testable — the surrounding area passes clicks through.
struct NotchView: View {
    @ObservedObject var controller: NotchController

    private var shapeSize: CGSize {
        controller.expanded ? NotchController.expandedShapeSize : controller.compactSize
    }

    var body: some View {
        VStack(spacing: 0) {
            NotchShape(
                topCornerRadius: controller.expanded ? 12 : 6,
                bottomCornerRadius: controller.expanded ? 24 : 14
            )
            .fill(Color.black)
            .frame(width: shapeSize.width, height: shapeSize.height)
            .overlay(alignment: .top) {
                if controller.expanded {
                    expandedContent
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(width: NotchController.expandedShapeSize.width,
                               height: NotchController.expandedShapeSize.height,
                               alignment: .center)
                        .transition(.opacity)
                }
            }
            .onHover { controller.setHovering($0) }
            .animation(.notch, value: controller.expanded)

            Spacer(minLength: 0) // empty → not hit-testable → clicks pass through
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var expandedContent: some View {
        switch controller.content {
        case .idle:            idleCard
        case .screenshot(let d): screenshotCard(device: d)
        case .message(let s, let t): messageCard(symbol: s, text: t)
        case .demo(let step):  demoCard(step: step)
        }
    }

    // MARK: Idle (hovering, nothing pending)

    private var idleCard: some View {
        HStack(spacing: 12) {
            if let pct = controller.phoneBattery {
                Image(systemName: "iphone")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                HStack(spacing: 5) {
                    Image(systemName: batterySymbol(pct, charging: controller.phoneCharging))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(batteryColor(pct, charging: controller.phoneCharging))
                    Text("\(pct)%")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
            } else {
                Image(systemName: "paperclip")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Text("RayClip — clipboard synced")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    private func batterySymbol(_ pct: Int, charging: Bool) -> String {
        if charging { return "battery.100.bolt" }
        switch pct {
        case ...10: return "battery.0"
        case ...35: return "battery.25"
        case ...60: return "battery.50"
        case ...85: return "battery.75"
        default: return "battery.100"
        }
    }

    private func batteryColor(_ pct: Int, charging: Bool) -> Color {
        if charging { return .green }
        return pct <= 15 ? .red : .white.opacity(0.9)
    }

    // MARK: Screenshot

    private func screenshotCard(device: String) -> some View {
        HStack(spacing: 14) {
            thumb
            VStack(alignment: .leading, spacing: 8) {
                Text("Screenshot from \(device)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    notchButton("Copy", "doc.on.doc", prominent: true) {
                        SyncManager.shared.fetchPendingImage()
                        controller.clearScreenshot()
                    }
                    notchButton("Download", "arrow.down.circle", prominent: false) {
                        SyncManager.shared.downloadPendingImage()
                        controller.clearScreenshot()
                    }
                }
            }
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
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.12)))
    }

    // MARK: Message

    private func messageCard(symbol: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(.green)
            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    // MARK: Demo

    private func demoCard(step: Int) -> some View {
        let steps = [
            ("paperclip", "RayClip keeps your clipboard in sync"),
            ("doc.on.doc", "Copy on your phone — it lands here"),
            ("photo", "Screenshots drop in right here. Hover anytime."),
        ]
        let s = steps[min(step, steps.count - 1)]
        return HStack(spacing: 14) {
            Image(systemName: s.0)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 42)
            Text(s.1)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Button

    private func notchButton(_ title: String, _ symbol: String, prominent: Bool,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(prominent ? Color.white : Color.white.opacity(0.16))
            )
            .foregroundStyle(prominent ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
    }
}
