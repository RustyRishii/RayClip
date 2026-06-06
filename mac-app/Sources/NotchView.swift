import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The notch panel content. A black `NotchShape` sits at the top center; its
/// frame animates between compact and expanded with the bouncy notch spring.
/// Expanded, it shows a persistent top bar (Home/Downloads tabs · device ·
/// battery+settings) over a Home or Downloads screen that slides in/out. Only
/// the shape is hit-testable — the surrounding area passes clicks through.
struct NotchView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var downloads = DownloadsManager.shared
    @ObservedObject private var fileTransfer = LocalFileTransferManager.shared
    @Namespace private var tabPill
    @Namespace private var homePill
    @State private var wifiWarningShake: CGFloat = 0

    private var shapeSize: CGSize {
        controller.expanded ? controller.expandedSize : controller.compactSize
    }

    private let fileContentWidth: CGFloat = 360

    private func isWifiWarning(_ text: String) -> Bool {
        let normalized = text.lowercased()
        return normalized.contains("same wi-fi") ||
            normalized.contains("same wifi") ||
            normalized.contains("connect your android device")
    }

    var body: some View {
        VStack(spacing: 0) {
            NotchShape(
                topCornerRadius: controller.expanded ? 12 : 6,
                bottomCornerRadius: controller.expanded ? 24 : 14
            )
            .fill(Color.notchSurface)
            .frame(width: shapeSize.width, height: shapeSize.height)
            .overlay {
                if fileTransfer.dropTargeted {
                    NotchShape(
                        topCornerRadius: controller.expanded ? 12 : 6,
                        bottomCornerRadius: controller.expanded ? 24 : 14
                    )
                    .stroke(Color.white.opacity(0.38),
                            style: StrokeStyle(lineWidth: 1.4, dash: [7, 6]))
                    .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                if controller.expanded {
                    panelContent
                        // Top-align so the toolbar stays pinned to the very top
                        // while the panel grows/shrinks between screens.
                        .frame(width: controller.expandedSize.width,
                               height: controller.expandedSize.height,
                               alignment: .top)
                        .clipped()
                        .transition(.opacity)
                }
            }
            .onHover { controller.setHovering($0) }
            .animation(.notch, value: controller.expanded)
            .animation(.notch, value: controller.tab)
            .animation(.notch, value: controller.homeTab)
            .animation(.notch, value: controller.isOffline)
            .animation(.notch, value: fileTransfer.dropTargeted)
            .animation(.notch, value: fileTransfer.pendingFiles)
            .animation(.notch, value: fileTransfer.lastReceivedFiles)
            .animation(.notch, value: fileTransfer.busy)
            .onDrop(
                of: [UTType.fileURL.identifier],
                isTargeted: Binding(
                    get: { fileTransfer.dropTargeted },
                    set: { LocalFileTransferManager.shared.setDropTargeted($0) }
                )
            ) { providers in
                LocalFileTransferManager.shared.stage(providers: providers)
            }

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
                        StatusDot()
                        Text("Paired with \(controller.peerName)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                    .transition(.opacity)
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
                            .fill(Color.rayClipBrand.opacity(0.28))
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
                    Capsule().fill(Color.rayClipBrand.opacity(0.28))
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
            if let url = controller.lastClipURL {
                LaunchingNotchButton(title: "Open", symbol: "arrow.up.right", prominent: true) {
                    NSWorkspace.shared.open(url)
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }

    // MARK: Files screen

    private var filesScreen: some View {
        VStack(spacing: 10) {
            if fileTransfer.dropTargeted {
                VStack(spacing: 9) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Drop to ready files")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Up to 5 files, sent over local Wi-Fi")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else if !fileTransfer.pendingFiles.isEmpty {
                VStack(spacing: 12) {
                    let warning = isWifiWarning(fileTransfer.statusText)
                    VStack(spacing: 3) {
                        HStack(alignment: .center, spacing: 7) {
                            Image(systemName: warning ? "exclamationmark.triangle.fill" : "paperplane.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(warning ? Color.yellow : Color.white)
                            Text(fileTransfer.statusText)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.84)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if warning {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.rayClipBrand.opacity(0.14))
                            }
                        }
                        .overlay {
                            if warning {
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.yellow.opacity(0.52), lineWidth: 1)
                            }
                        }
                        .modifier(ShakeEffect(animatableData: wifiWarningShake, amplitude: warning ? 5 : 0))
                        .onChange(of: fileTransfer.statusText) { _, value in
                            guard isWifiWarning(value) else { return }
                            withAnimation(.linear(duration: 0.38)) {
                                wifiWarningShake += 1
                            }
                        }

                        Text("to \(controller.peerName)")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)

                    fileShelf(fileTransfer.pendingFiles)
                        .frame(height: 92)
                    if let progress = fileTransfer.progress {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(width: 280)
                    }
                    HStack(spacing: 10) {
                        notchButton("Clear", "xmark", prominent: false) {
                            fileTransfer.clearPending()
                        }
                        if fileTransfer.busy {
                            notchButton("Sending", "paperplane.fill", prominent: true) {}
                        } else {
                            LaunchingNotchButton(title: "Send", symbol: "paperplane.fill", prominent: true) {
                                fileTransfer.sendPending()
                            }
                        }
                    }
                }
                .frame(width: fileContentWidth)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if !fileTransfer.lastReceivedFiles.isEmpty {
                VStack(spacing: 12) {
                    HStack(alignment: .center, spacing: 9) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fileTransfer.statusText)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("saved to Downloads/RayClip")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                    }
                    fileShelf(fileTransfer.lastReceivedFiles)
                        .frame(height: 92)
                    if let progress = fileTransfer.progress {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                    }
                    HStack(spacing: 10) {
                        notchButton(fileTransfer.lastReceivedFiles.count == 1 ? "Open" : "Open Folder",
                                    "arrow.up.right", prominent: true, iconTrailing: true) {
                            fileTransfer.openReceived()
                        }
                    }
                }
                .frame(width: fileContentWidth)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                VStack(spacing: 10) {
                    Image(systemName: fileTransfer.busy ? "arrow.down.doc.fill" : "folder.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(fileTransfer.busy ? fileTransfer.statusText : "Shared files")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(fileTransfer.busy ? "Keep both devices on the same Wi-Fi" : "Drop files on the notch or send from Downloads")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if !fileTransfer.busy {
                        Text("Files can be shared only if both devices are on same Wi-Fi")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.46))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                    }
                    if let progress = fileTransfer.progress {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(width: 220)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.notch, value: fileTransfer.pendingFiles)
        .animation(.notch, value: fileTransfer.lastReceivedFiles)
        .animation(.notch, value: fileTransfer.busy)
    }

    private func fileShelf(_ files: [LocalTransferFile]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(files.enumerated()), id: \.element.id) { idx, file in
                    LocalFileCard(
                        file: file,
                        index: idx,
                        removable: fileTransfer.pendingFiles.contains(file),
                        onRemove: { fileTransfer.removePendingFile(id: file.id) }
                    )
                }
            }
            .frame(minWidth: fileContentWidth, alignment: files.count < 3 ? .center : .leading)
            .padding(.horizontal, 1)
            .padding(.vertical, 2)
        }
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
                notchButton("Open", "arrow.up.right", prominent: false, iconTrailing: true) {
                    SyncManager.shared.editPendingImage(); controller.clearScreenshot()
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

    private func notchButton(_ title: String, _ symbol: String, prominent: Bool, iconTrailing _: Bool = false,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
            }
            .frame(minWidth: 92)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9)
                .fill(prominent ? Color.rayClipBrand : Color.white.opacity(0.16)))
            .foregroundStyle(.white)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }
}

private struct LaunchingNotchButton: View {
    let title: String
    let symbol: String
    let prominent: Bool
    let action: () -> Void

    @State private var launching = false
    @State private var pressedPulse = false

    var body: some View {
        Button {
            guard !launching else { return }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.58)) {
                pressedPulse = true
            }
            withAnimation(.easeOut(duration: 0.34).delay(0.06)) {
                launching = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                action()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) {
                launching = false
                pressedPulse = false
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                ZStack {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .bold))
                        .opacity(launching ? 0 : 1)
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .bold))
                        .offset(x: launching ? 20 : 0, y: launching ? -20 : 0)
                        .scaleEffect(launching ? 1.25 : 0.85)
                        .opacity(launching ? 0 : 1)
                }
                .frame(width: 16, height: 16)
            }
            .frame(minWidth: 92)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9)
                .fill(prominent ? Color.rayClipBrand : Color.white.opacity(0.16)))
            .foregroundStyle(.white)
            .scaleEffect(pressedPulse ? 0.97 : 1.0)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }
}

private struct LocalFileCard: View {
    let file: LocalTransferFile
    let index: Int
    let removable: Bool
    let onRemove: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 7) {
                Text(file.badge)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
                Text(file.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(file.sizeText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            .frame(width: 122, height: 82, alignment: .leading)
            .padding(.horizontal, 10)

            if removable {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.rayClipBrand)
                }
                .buttonStyle(PressableButtonStyle())
                .pointingHand()
                .help("Remove")
                .padding(5)
            }
        }
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.08)))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .onAppear { withAnimation(.notch.delay(Double(index) * 0.035)) { shown = true } }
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

private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    var amplitude: CGFloat
    var shakesPerUnit: CGFloat = 3

    func effectValue(size _: CGSize) -> ProjectionTransform {
        guard amplitude > 0 else { return ProjectionTransform(.identity) }
        let angle = Double(animatableData * .pi * shakesPerUnit)
        let x = amplitude * CGFloat(sin(angle))
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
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

/// Steady green "paired" dot shown next to "Connected to {peer}".
private struct StatusDot: View {
    var body: some View {
        Circle()
            .fill(Color.green)
            .frame(width: 7, height: 7)
    }
}

private extension Color {
    static let rayClipBrand = Color(red: 1.0, green: 4.0 / 255.0, blue: 54.0 / 255.0)
    static let notchSurface = Color(red: 0.075, green: 0.075, blue: 0.085)
}
