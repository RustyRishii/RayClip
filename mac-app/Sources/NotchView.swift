import SwiftUI
import AppKit

/// The notch panel content. A black `NotchShape` sits at the top center; its
/// frame animates between compact and expanded with the bouncy notch spring.
/// Expanded, it shows a persistent top bar (Home/Downloads tabs · device ·
/// battery+settings) over a Home or Downloads screen that slides in/out. Only
/// the shape is hit-testable — the surrounding area passes clicks through.
struct NotchView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var downloads = DownloadsManager.shared
    @Namespace private var tabPill
    @Namespace private var homePill

    private var shapeSize: CGSize {
        controller.expanded ? controller.expandedSize : controller.compactSize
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
                        // Top-align so the toolbar stays pinned to the very top
                        // while the panel grows/shrinks between screens.
                        .frame(width: controller.expandedSize.width,
                               height: controller.expandedSize.height,
                               alignment: .top)
                        .transition(.opacity)
                }
            }
            .onHover { controller.setHovering($0) }
            .animation(.notch, value: controller.expanded)
            .animation(.notch, value: controller.tab)
            .animation(.notch, value: controller.homeTab)
            .animation(.notch, value: controller.isOffline)

            Spacer(minLength: 0) // empty → not hit-testable → clicks pass through
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Panel (top bar + sliding screen)

    private var panelContent: some View {
        VStack(spacing: 0) {
            // Top bar aligned with the menu bar, flanking the physical notch.
            menuBarRow
                .frame(height: max(controller.compactSize.height, 30))

            VStack(spacing: 8) {
                // Hidden while offline — the panel shows the connectivity prompt.
                if controller.isPaired && !controller.isOffline {
                    HStack(spacing: 5) {
                        StatusDot(online: controller.peerOnline)
                        Text(controller.peerOnline
                             ? "Connected to \(controller.peerName)"
                             : "\(controller.peerName) disconnected")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                    .transition(.opacity)
                    .animation(.notch, value: controller.peerOnline)
                }
                screenStack
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
    }

    /// The active screen, sliding left/right when the tab changes. Offline takes
    /// over the whole area with a gentle pop.
    private var screenStack: some View {
        ZStack {
            switch controller.tab {
            case .home:
                // Only Home depends on the internet; the offline prompt lives here.
                if controller.isOffline {
                    offlineView.transition(.scale(scale: 0.92).combined(with: .opacity))
                } else {
                    homeOrPair.transition(slide)
                }
            case .files:
                // Local — always available, even with no internet.
                filesScreen.transition(slide)
            case .downloads:
                // Local files — has nothing to do with the internet, always shown.
                downloadsScreen.transition(slide)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(.notch, value: controller.tab)
        .animation(.notch, value: controller.isOffline)
    }

    private var offlineView: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
            Text("Please connect to internet")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var slide: AnyTransition {
        let f = controller.slideForward
        return .asymmetric(
            insertion: .move(edge: f ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: f ? .leading : .trailing).combined(with: .opacity))
    }

    // MARK: Top bar (menu-bar level)

    private var menuBarRow: some View {
        HStack(spacing: 0) {
            // Left: Home / Downloads tabs (always shown, paired or not).
            HStack(spacing: 8) {
                tabButton("house.fill", tab: .home)
                tabButton("folder.fill", tab: .files)
                tabButton("arrow.down.circle.fill", tab: .downloads)
            }
            Spacer()
            // Right: Settings first, then battery.
            HStack(spacing: 14) {
                Button { controller.openSettings() } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(PressableButtonStyle())
                .pointingHand()
                batteryView
            }
        }
        .padding(.horizontal, 24) // horizontal margin for the icons
    }

    private func tabButton(_ symbol: String, tab: NotchController.Tab) -> some View {
        let selected = controller.tab == tab
        return Button { controller.select(tab: tab) } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(selected ? Color.white : Color.white.opacity(0.45))
                .frame(width: 32, height: 26)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(Color.white.opacity(0.16))
                            .matchedGeometryEffect(id: "tabPill", in: tabPill)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
        .animation(.notch, value: controller.tab)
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

    @ViewBuilder
    private var homeOrPair: some View {
        if let b = controller.banner {
            bannerView(b)
        } else if controller.isPaired {
            homeScreen
        } else {
            pairPrompt
        }
    }

    // Unpaired: the RayClip welcome (or an unpair confirmation) + a Pair button
    // that opens the app. The Pair button is always present here.
    private var pairPrompt: some View {
        VStack(spacing: 8) {
            if let b = controller.banner {
                Image(systemName: b.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                Text(b.text)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                pairButton.padding(.top, 4)
            } else {
                Image(systemName: "paperclip")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                Text("RayClip")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Sync clipboard, screenshots & share files with your Android phone")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                pairButton.padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    private var pairButton: some View {
        Button { controller.openSettings() } label: {
            Text("Pair")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 26).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white))
                .foregroundStyle(.black)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }

    // Two pills (Text · Screenshot) over a sliding sub-view, so the latest clip
    // and the latest screenshot are both kept and reachable — a new clip no
    // longer erases a screenshot you forgot to save.
    private var homeScreen: some View {
        VStack(spacing: 10) {
            homePills
            ZStack {
                switch controller.homeTab {
                case .text:       textSubview.transition(homeSlide)
                case .screenshot: screenshotSubview.transition(homeSlide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(.notch, value: controller.homeTab)
        }
    }

    private var homePills: some View {
        HStack(spacing: 8) {
            homePillButton("Text", "doc.on.clipboard.fill", .text)
            homePillButton("Screenshot", "photo.fill", .screenshot)
        }
    }

    private func homePillButton(_ title: String, _ icon: String,
                                _ tab: NotchController.HomeTab) -> some View {
        let selected = controller.homeTab == tab
        return Button { controller.selectHome(tab) } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.5))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background {
                if selected {
                    Capsule().fill(Color.white.opacity(0.16))
                        .matchedGeometryEffect(id: "homePill", in: homePill)
                }
            }
            // Make the whole pill tappable, not just the glyphs — an unselected
            // pill has no background, so without this only the text registered.
            .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
        .animation(.notch, value: controller.homeTab)
    }

    private var textSubview: some View {
        Group {
            if !controller.lastClipText.isEmpty {
                lastClipRow
            } else {
                centeredHint("doc.on.clipboard", "No copied text yet", .white.opacity(0.5))
            }
        }
    }

    private var screenshotSubview: some View {
        Group {
            if controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else {
                centeredHint("photo", "No screenshot yet", .white.opacity(0.5))
            }
        }
    }

    private var homeSlide: AnyTransition {
        let f = controller.homeSlideForward
        return .asymmetric(
            insertion: .move(edge: f ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: f ? .leading : .trailing).combined(with: .opacity))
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

    // Placeholder hub for the upcoming file-sharing feature — files sent and
    // received between this Mac and the phone will live here.
    private var filesScreen: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
            Text("Shared files")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text("Files you send and receive will show up here. Coming soon.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 20)
    }

    // MARK: Downloads screen

    private var downloadsScreen: some View {
        VStack(spacing: 10) {
            if !downloads.hasAccess {
                downloadsAccessPrompt
            } else if downloads.items.isEmpty {
                centeredHint("tray", "No downloads yet", .white.opacity(0.5))
            } else {
                VStack(spacing: 7) {
                    ForEach(Array(downloads.items.enumerated()), id: \.element.id) { idx, item in
                        DownloadRowView(
                            item: item, index: idx,
                            paired: controller.isPaired, peerName: controller.peerName,
                            onOpen: { NSWorkspace.shared.open(item.url) },
                            onSend: { controller.sendDownload(item) })
                    }
                }
            }
            Text("Latest 5 from Downloads")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            HStack(spacing: 6) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text("Keep both devices on the same Wi-Fi to share files")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        // Top-align so the list hugs the top and the labels sit right beneath it
        // (any spare height falls below the labels, not as a gap above them).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var downloadsAccessPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
            Text("Let RayClip see your Downloads")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Button { downloads.requestAccess() } label: {
                Text("Allow access")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.white))
                    .foregroundStyle(.black)
            }
            .buttonStyle(PressableButtonStyle())
            .pointingHand()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Screenshot card

    private func screenshotCard(device: String) -> some View {
        VStack(spacing: 10) {
            Button { SyncManager.shared.openPendingImage() } label: {
                ScreenshotThumb(image: controller.thumbnail)
            }
            .buttonStyle(PressableButtonStyle())
            .pointingHand()
            .help("Open the full screenshot")
            Text("Screenshot from \(device)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            HStack(spacing: 10) {
                notchButton("Copy", "doc.on.doc", prominent: true) {
                    SyncManager.shared.fetchPendingImage(); controller.clearScreenshot()
                }
                notchButton("Edit", "pencil.tip.crop.circle", prominent: false) {
                    SyncManager.shared.editPendingImage(); controller.clearScreenshot()
                }
                notchButton("Download", "arrow.down.circle", prominent: false) {
                    SyncManager.shared.downloadPendingImage(); controller.clearScreenshot()
                }
            }
        }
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }
}

/// One Downloads row. Animates itself in with a staggered rise+fade (staging /
/// overlapping action), so the list cascades when the screen opens.
private struct DownloadRowView: View {
    let item: DownloadItem
    let index: Int
    let paired: Bool
    let peerName: String
    let onOpen: () -> Void
    let onSend: () -> Void

    @State private var shown = false

    var body: some View {
        HStack(spacing: 12) {
            Text(item.badge)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1).truncationMode(.middle)
                Text("\(item.sizeText) · downloaded \(item.timeAgoText)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            sendButton
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
        .contentShape(Rectangle())
        .onTapGesture { onOpen() }
        .pointingHand()
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 10)
        .onAppear {
            withAnimation(.notch.delay(Double(index) * 0.05)) { shown = true }
        }
    }

    private var sendButton: some View {
        Button { if paired { onSend() } } label: {
            Text("Send")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 16).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9)
                    .fill(paired ? Color.white : Color.white.opacity(0.12)))
                .foregroundStyle(paired ? Color.black : Color.white.opacity(0.4))
        }
        .buttonStyle(PressableButtonStyle())
        .help(paired ? "Send to \(peerName)" : "Pair your phone")
        .pointingHand()
    }
}

private extension View {
    /// Show the pointing-hand cursor while hovered. SwiftUI doesn't do this for
    /// `.onTapGesture`/plain buttons, so the notch sets it manually.
    func pointingHand() -> some View {
        onHover { inside in
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

/// Tactile button press: squashes on press, then springs back past 1.0 — squash
/// & stretch + anticipation + follow-through, with slow-in/out from the spring.
private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// The screenshot thumbnail. Pops in slightly after its card (secondary action /
/// overlapping action) so the focal image draws the eye.
private struct ScreenshotThumb: View {
    let image: NSImage?
    @State private var shown = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack { Color.white.opacity(0.1); Image(systemName: "photo").foregroundStyle(.white.opacity(0.6)) }
            }
        }
        .frame(width: 58, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.12)))
        .scaleEffect(shown ? 1 : 0.85)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.notch.delay(0.08)) { shown = true } }
    }
}

/// Connection dot. Steady green when connected; a slow attention-pulse in orange
/// when the peer is offline (staging — directs the eye to the status change).
private struct StatusDot: View {
    let online: Bool
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(online ? Color.green : Color.orange)
            .frame(width: 7, height: 7)
            .scaleEffect(pulse && !online ? 1.6 : 1.0)
            .opacity(pulse && !online ? 0.35 : 1.0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}
