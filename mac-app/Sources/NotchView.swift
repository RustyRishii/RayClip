import SwiftUI

/// The notch panel content. A black `NotchShape` sits at the top center; its
/// frame animates between compact and expanded with the bouncy notch spring.
/// Expanded, it shows a persistent top bar (tabs · device · battery+settings)
/// over a Home or Files screen. Only the shape is hit-testable — the surrounding
/// area passes clicks through.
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
                    panelContent
                        .frame(width: NotchController.expandedShapeSize.width,
                               height: NotchController.expandedShapeSize.height)
                        .transition(.opacity)
                }
            }
            .onHover { controller.setHovering($0) }
            .animation(.notch, value: controller.expanded)

            Spacer(minLength: 0) // empty → not hit-testable → clicks pass through
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Panel (top bar + screen)

    @ViewBuilder
    private var panelContent: some View {
        if controller.isPaired {
            pairedPanel
        } else {
            unpairedPanel
        }
    }

    // Unpaired: centered prompt + Pair button (opens the app).
    private var unpairedPanel: some View {
        VStack(spacing: 12) {
            Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
            Text("Pair your phone to start syncing")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Button { controller.openSettings() } label: {
                Text("Pair")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 26).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.white))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, max(controller.compactSize.height, 30)) // clear the notch
        .padding(.bottom, 14)
        .padding(.horizontal, 18)
    }

    private var pairedPanel: some View {
        VStack(spacing: 0) {
            // Top bar aligned with the menu bar, flanking the physical notch.
            menuBarRow
                .frame(height: max(controller.compactSize.height, 30))

            // Below the notch line: centered device label + the active screen.
            VStack(spacing: 10) {
                Text("Connected to \(controller.peerName)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)

                Group {
                    if let b = controller.banner {
                        bannerView(b)
                    } else if controller.tab == .home {
                        homeScreen
                    } else {
                        filesScreen
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
    }

    // MARK: Top bar (menu-bar level)

    private var menuBarRow: some View {
        HStack(spacing: 0) {
            // Left: Home / Files tabs
            HStack(spacing: 8) {
                tabButton("house.fill", tab: .home)
                tabButton("folder.fill", tab: .files)
            }
            Spacer()
            // Right: Settings first, then battery.
            HStack(spacing: 14) {
                Button { controller.openSettings() } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
                batteryView
            }
        }
        .padding(.horizontal, 24) // horizontal margin for the icons
    }

    private func tabButton(_ symbol: String, tab: NotchController.Tab) -> some View {
        let selected = controller.tab == tab
        return Button { controller.tab = tab } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(selected ? Color.white : Color.white.opacity(0.45))
                .frame(width: 32, height: 26)
                .background(RoundedRectangle(cornerRadius: 7)
                    .fill(selected ? Color.white.opacity(0.16) : Color.clear))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var batteryView: some View {
        if let pct = controller.phoneBattery {
            HStack(spacing: 5) {
                Text("\(pct)%")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Image(systemName: batterySymbol(pct, charging: controller.phoneCharging))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(batteryColor(pct, charging: controller.phoneCharging))
            }
        }
    }

    // MARK: Home screen

    private var homeScreen: some View {
        Group {
            if controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else if !controller.lastClipText.isEmpty {
                lastClipRow
            } else {
                centeredHint("checkmark.circle.fill", "All synced", .green)
            }
        }
    }

    private var lastClipRow: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text(controller.lastClipText)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }

    // MARK: Files screen

    private var filesScreen: some View {
        Group {
            if controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else if !controller.lastClipText.isEmpty {
                lastClipRow
            } else {
                centeredHint("tray", "No recent files yet", .white.opacity(0.5))
            }
        }
    }

    // MARK: Screenshot card

    private func screenshotCard(device: String) -> some View {
        VStack(spacing: 10) {
            thumb
            Text("Screenshot from \(device)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            HStack(spacing: 12) {
                notchButton("Copy", "doc.on.doc", prominent: true) {
                    SyncManager.shared.fetchPendingImage(); controller.clearScreenshot()
                }
                notchButton("Download", "arrow.down.circle", prominent: false) {
                    SyncManager.shared.downloadPendingImage(); controller.clearScreenshot()
                }
            }
        }
    }

    private var thumb: some View {
        Group {
            if let img = controller.thumbnail {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack { Color.white.opacity(0.1); Image(systemName: "photo").foregroundStyle(.white.opacity(0.6)) }
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.12)))
    }

    // MARK: Banner / hint

    private func bannerView(_ b: NotchController.Banner) -> some View {
        VStack(spacing: 10) {
            Image(systemName: b.symbol)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text(b.text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private func centeredHint(_ symbol: String, _ text: String, _ color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(color)
            Text(text).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Bits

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

    private func notchButton(_ title: String, _ symbol: String, prominent: Bool,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9)
                .fill(prominent ? Color.white : Color.white.opacity(0.16)))
            .foregroundStyle(prominent ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
    }
}
