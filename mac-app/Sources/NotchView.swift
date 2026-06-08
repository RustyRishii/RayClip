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
    @State private var panelContentVisible = false
    @State private var panelRevealWork: DispatchWorkItem?
    @State private var showFileSendCompletion = false
    @State private var fileSendCompletionWork: DispatchWorkItem?

    private var shapeSize: CGSize {
        controller.expanded ? controller.expandedSize : controller.compactSize
    }

    private let fileContentWidth: CGFloat = 360
    private let panelRevealDelay: TimeInterval = 0.36

    private func isWifiWarning(_ text: String) -> Bool {
        let normalized = text.lowercased()
        return normalized.contains("same wi-fi") ||
            normalized.contains("same wifi") ||
            normalized.contains("connect your android device") ||
            normalized.contains("couldn't reach your phone")
    }

    private var transferProgressPercentText: String {
        let ratio = max(0, min(1, fileTransfer.progress ?? 0))
        return "\(Int((ratio * 100).rounded()))%"
    }

    @ViewBuilder
    private func transferProgress(_ width: CGFloat) -> some View {
        if let progress = fileTransfer.progress {
            VStack(spacing: 4) {
                ProgressView(value: max(0, min(1, progress)))
                    .progressViewStyle(.linear)
                    .tint(.notchTextSecondary)
                    .animation(.linear(duration: 0.12), value: progress)
                Text(transferProgressPercentText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchTextSecondary)
            }
            .frame(width: width)
        }
    }

    @ViewBuilder
    private var queuedNextHint: some View {
        if fileTransfer.busy, !fileTransfer.queuedFiles.isEmpty {
            Text(fileTransfer.queuedFiles.count == 1
                 ? "1 file saved for next send"
                 : "\(fileTransfer.queuedFiles.count) files saved for next send")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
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
                if controller.expanded && panelContentVisible {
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
            .onAppear {
                syncPanelVisibility(animated: false)
            }
            .onChange(of: controller.expanded) { _, _ in
                syncPanelVisibility(animated: true)
            }
            .onChange(of: fileTransfer.sendCompletionToken) { _, token in
                guard token > 0 else { return }
                playFileSendCompletionAnimation()
            }
            .onDisappear {
                panelRevealWork?.cancel()
                fileSendCompletionWork?.cancel()
            }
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

    private func syncPanelVisibility(animated: Bool) {
        panelRevealWork?.cancel()
        panelRevealWork = nil

        guard controller.expanded else {
            if animated {
                withAnimation(.easeOut(duration: 0.08)) {
                    panelContentVisible = false
                }
            } else {
                panelContentVisible = false
            }
            return
        }

        panelContentVisible = false
        let work = DispatchWorkItem {
            guard controller.expanded else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                panelContentVisible = true
            }
        }
        panelRevealWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + panelRevealDelay, execute: work)
    }

    private func playFileSendCompletionAnimation() {
        fileSendCompletionWork?.cancel()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            showFileSendCompletion = true
        }
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.2)) {
                showFileSendCompletion = false
            }
        }
        fileSendCompletionWork = work
        // Hold long enough for the full (slowed) tick sequence to land and rest,
        // so the user clearly sees it finish before the badge dismisses.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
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
                            .foregroundStyle(Color.notchTextPrimary)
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
                .foregroundStyle(Color.notchTextPrimary)
            Text("Please connect to internet")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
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
                        .foregroundStyle(Color.notchTextSecondary)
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
                .foregroundStyle(selected ? Color.notchTextPrimary : Color.notchTextTertiary)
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
                    .foregroundStyle(Color.notchTextPrimary)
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

    // Unpaired: first-run shows a welcome + Get started CTA. Later launches
    // show the regular Pair CTA.
    private var pairPrompt: some View {
        VStack(spacing: 8) {
            if controller.showFirstRunWelcome {
                Image(systemName: "paperclip.circle.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.rayClipBrand)
                Text("Welcome to RayClip")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                    .multilineTextAlignment(.center)
                Text("Sync clipboard, screenshots, and files with your Android phone")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                getStartedButton.padding(.top, 6)
            } else if let b = controller.banner {
                Image(systemName: b.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Color.notchTextPrimary)
                Text(b.text)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                    .multilineTextAlignment(.center)
                pairButton.padding(.top, 4)
            } else {
                Image(systemName: "paperclip")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.notchTextPrimary)
                Text("RayClip")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                Text("Sync clipboard, screenshots & share files with your Android phone")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                pairButton.padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    private var getStartedButton: some View {
        Button { controller.startPairingFromWelcome() } label: {
            Text("Get started")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 22).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.rayClipBrand))
                .foregroundStyle(Color.notchTextPrimary)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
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
            .foregroundStyle(selected ? Color.notchTextPrimary : Color.notchTextTertiary)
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
                centeredHint("doc.on.clipboard", "No copied text yet", .notchTextTertiary)
            }
        }
    }

    private var screenshotSubview: some View {
        Group {
            if controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else {
                centeredHint("photo", "No screenshot yet", .notchTextTertiary)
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
                .foregroundStyle(Color.notchTextSecondary)
            Text(controller.lastClipText)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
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
        ZStack {
            VStack(spacing: 10) {
                if fileTransfer.dropTargeted {
                    VStack(spacing: 9) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.notchTextPrimary)
                        Text("Drop to ready files")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.notchTextPrimary)
                        Text("Up to 5 files, sent over local Wi-Fi")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.notchTextTertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                } else if !fileTransfer.pendingFiles.isEmpty {
                    VStack(spacing: 0) {
                        let warning = isWifiWarning(fileTransfer.statusText)
                        Spacer(minLength: 6)
                        VStack(spacing: 3) {
                            HStack(alignment: .center, spacing: 7) {
                                Image(systemName: warning ? "exclamationmark.triangle.fill" : "paperplane.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(warning ? Color.yellow : Color.notchTextPrimary)
                                Text(fileTransfer.statusText)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.notchTextPrimary)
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
                                .foregroundStyle(Color.notchTextSecondary)
                                .lineLimit(1)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)

                        fileShelf(fileTransfer.pendingFiles)
                            .frame(height: 92)
                        if fileTransfer.progress != nil {
                            transferProgress(280)
                                .padding(.top, 8)
                        }
                        queuedNextHint
                            .padding(.top, fileTransfer.queuedFiles.isEmpty ? 0 : 4)
                        Spacer(minLength: 10)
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
                        Spacer(minLength: 6)
                    }
                    .frame(width: fileContentWidth)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if !fileTransfer.lastReceivedFiles.isEmpty {
                    VStack(spacing: 0) {
                        Spacer(minLength: 6)
                        HStack(alignment: .center, spacing: 9) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(fileTransfer.statusText)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.notchTextPrimary)
                                    .lineLimit(1)
                                Text("saved to Downloads/RayClip")
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color.notchTextTertiary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.bottom, 8)
                        fileShelf(fileTransfer.lastReceivedFiles)
                            .frame(height: 92)
                        if fileTransfer.progress != nil {
                            transferProgress(280)
                                .padding(.top, 8)
                        }
                        Spacer(minLength: 10)
                        HStack(spacing: 10) {
                            notchButton(fileTransfer.lastReceivedFiles.count == 1 ? "Open" : "Open Folder",
                                        "arrow.up.right", prominent: true, iconTrailing: true) {
                                fileTransfer.openReceived()
                            }
                        }
                        Spacer(minLength: 6)
                    }
                    .frame(width: fileContentWidth)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    VStack(spacing: 0) {
                        VStack(spacing: 10) {
                            Image(systemName: fileTransfer.busy ? "arrow.down.doc.fill" : "folder.fill")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(Color.notchTextPrimary)
                            Text(fileTransfer.busy ? fileTransfer.statusText : "Shared files")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.notchTextPrimary)
                                .lineLimit(1)
                            Text(fileTransfer.busy ? "Keep both devices on the same Wi-Fi" : "Drop files on the notch or send from Downloads")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Color.notchTextSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            transferProgress(220)
                            queuedNextHint
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if !fileTransfer.busy {
                            Text("Files can be shared only if both devices are on the same Wi-Fi")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Color.notchTextTertiary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 7)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 20)
                }
            }
            // Hold the screen's content hidden while the completion tick plays, so
            // the default text renders only once the animation has finished —
            // instead of showing through behind the badge.
            .opacity(showFileSendCompletion ? 0 : 1)
            if showFileSendCompletion {
                FaceIDCompletionBadge()
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                    .allowsHitTesting(false)
                    .zIndex(3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.notch, value: fileTransfer.pendingFiles)
        .animation(.notch, value: fileTransfer.queuedFiles)
        .animation(.notch, value: fileTransfer.lastReceivedFiles)
        .animation(.notch, value: fileTransfer.busy)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: showFileSendCompletion)
    }

    private func fileShelf(_ files: [LocalTransferFile]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(files.enumerated()), id: \.element.id) { idx, file in
                    LocalFileCard(
                        file: file,
                        index: idx,
                        removable: fileTransfer.pendingFiles.contains(where: { $0.id == file.id }),
                        renamable: fileTransfer.pendingFiles.contains(where: { $0.id == file.id }) && !fileTransfer.busy,
                        onRemove: { fileTransfer.removePendingFile(id: file.id) },
                        onRename: { baseName in
                            fileTransfer.renamePendingFile(id: file.id, baseName: baseName)
                        }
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
                centeredHint("tray", "No downloads yet", .notchTextTertiary)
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
                .foregroundStyle(Color.notchTextSecondary)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            HStack(spacing: 6) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text("Keep both devices on the same Wi-Fi to share files")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextTertiary)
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
                .foregroundStyle(Color.notchTextPrimary)
            Text("Let RayClip see your Downloads")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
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
                .foregroundStyle(Color.notchTextPrimary)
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
                .foregroundStyle(Color.notchTextPrimary)
            Text(b.text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private func centeredHint(_ symbol: String, _ text: String, _ color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(color)
            Text(text).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Color.notchTextPrimary)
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
        return pct <= 15 ? .red : .notchTextPrimary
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
            .foregroundStyle(Color.notchTextPrimary)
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
            .foregroundStyle(Color.notchTextPrimary)
            .scaleEffect(pressedPulse ? 0.97 : 1.0)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }
}

private struct FaceIDCompletionBadge: View {
    // Each property is its own actor in the sequence, so they can overlap and
    // follow through independently rather than moving as one block.
    @State private var badgeScale: CGFloat = 0.62   // anticipation → overshoot pop
    @State private var ringProgress: CGFloat = 0    // the framing sweep (leads)
    @State private var ringTrail: CGFloat = 0        // a short tail that closes the loop
    @State private var checkProgress: CGFloat = 0   // the focal mark, drawn on
    @State private var checkPop: CGFloat = 1         // squash & stretch as it lands
    @State private var glow: Double = 0.06           // secondary action + follow-through
    @State private var labelOpacity: Double = 0      // overlapping action, arrives last
    @State private var labelLift: CGFloat = 6

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.rayClipBrand.opacity(0.22), lineWidth: 3)
                    .frame(width: 62, height: 62)
                Circle()
                    .trim(from: ringTrail, to: ringProgress)
                    .stroke(
                        Color.rayClipBrand,
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 62, height: 62)
                CheckmarkPath()
                    .trim(from: 0, to: checkProgress)
                    .stroke(
                        Color.notchTextPrimary,
                        style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 28, height: 21)
                    .scaleEffect(checkPop)   // the mark bumps; the ring does not
                    .offset(y: 1)
            }
            .shadow(color: Color.rayClipBrand.opacity(glow), radius: 12)
            .scaleEffect(badgeScale)

            Text("Completed")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
                .opacity(labelOpacity)
                .offset(y: labelLift)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 13)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
        .onAppear { runSequence() }
    }

    private func runSequence() {
        // Reset so a re-appearance always replays cleanly.
        badgeScale = 0.62; ringProgress = 0; ringTrail = 0
        checkProgress = 0; checkPop = 1; glow = 0.06
        labelOpacity = 0; labelLift = 6

        // 1 — Anticipation + overshoot: the badge springs up from small, settling
        //     past 1.0 (slow-in/slow-out comes free from the spring).
        withAnimation(.spring(response: 0.58, dampingFraction: 0.6)) {
            badgeScale = 1
        }
        // 2 — Staging: the ring sweeps around an arc to frame the mark, and leads
        //     the action. The trailing edge follows a touch behind so the stroke
        //     reads as a moving comet that snaps shut (overlapping action).
        withAnimation(.easeInOut(duration: 0.62)) {
            ringProgress = 1
        }
        withAnimation(.easeIn(duration: 0.54).delay(0.2)) {
            ringTrail = 1
        }
        // 3 — Secondary action: a warm glow blooms with the pop…
        withAnimation(.easeOut(duration: 0.5)) {
            glow = 0.5
        }
        // 4 — The focal checkmark draws on once the ring is most of the way round
        //     (overlap), unhurried so the stroke is clearly seen.
        withAnimation(.easeOut(duration: 0.4).delay(0.5)) {
            checkProgress = 1
        }
        // 5 — Squash & stretch + exaggeration: the instant the mark lands it
        //     bumps, then springs back (follow-through).
        withAnimation(.spring(response: 0.26, dampingFraction: 0.5).delay(0.88)) {
            checkPop = 1.16
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(1.02)) {
            checkPop = 1
        }
        // 6 — Follow-through: the glow eases back down to a calm resting level.
        withAnimation(.easeInOut(duration: 0.75).delay(0.9)) {
            glow = 0.3
        }
        // 7 — Overlapping action: the label rises and fades in just after the
        //     mark has landed, so the eye reaches it last.
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85).delay(0.92)) {
            labelOpacity = 1
            labelLift = 0
        }
    }
}

private struct CheckmarkPath: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.13, y: rect.minY + rect.height * 0.57))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.41, y: rect.minY + rect.height * 0.83))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.89, y: rect.minY + rect.height * 0.18))
        return path
    }
}

private struct LocalFileCard: View {
    let file: LocalTransferFile
    let index: Int
    let removable: Bool
    let renamable: Bool
    let onRemove: () -> Void
    let onRename: (String) -> Void
    @State private var shown = false
    @State private var editing = false
    @State private var draftBaseName = ""
    @FocusState private var renameFocused: Bool

    private var extensionLabel: String {
        let ext = (file.name as NSString).pathExtension
        return ext.isEmpty ? "" : ".\(ext)"
    }

    private var currentBaseName: String {
        let base = (file.name as NSString).deletingPathExtension
        return base.isEmpty ? file.name : base
    }

    private func beginRename() {
        guard renamable else { return }
        draftBaseName = currentBaseName
        editing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            renameFocused = true
        }
    }

    private func commitRename() {
        let cleaned = draftBaseName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            onRename(cleaned)
        }
        editing = false
        renameFocused = false
    }

    private func cancelRename() {
        editing = false
        renameFocused = false
        draftBaseName = currentBaseName
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 7) {
                Text(file.badge)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                    .frame(width: 34, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
                if editing {
                    HStack(spacing: 3) {
                        TextField("Name", text: $draftBaseName)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.notchTextPrimary)
                            .textFieldStyle(.plain)
                            .lineLimit(1)
                            .focused($renameFocused)
                            .onSubmit { commitRename() }
                        if !extensionLabel.isEmpty {
                            Text(extensionLabel)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Color.notchTextSecondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.08)))
                } else {
                    Text(file.name)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.notchTextPrimary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(file.sizeText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextTertiary)
                    .lineLimit(1)
            }
            .frame(width: 122, height: 82, alignment: .leading)
            .padding(.horizontal, 10)

            HStack(spacing: 4) {
                if editing {
                    Button(action: cancelRename) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.notchTextPrimary, Color.white.opacity(0.15))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .pointingHand()
                    .help("Cancel")

                    Button(action: commitRename) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.notchTextPrimary, Color.rayClipBrand)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .pointingHand()
                    .help("Save name")
                } else {
                    if renamable {
                        Button(action: beginRename) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Color.notchTextPrimary, Color.white.opacity(0.15))
                        }
                        .buttonStyle(PressableButtonStyle())
                        .pointingHand()
                        .help("Rename")
                    }
                    if removable {
                        Button(action: onRemove) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Color.notchTextPrimary, Color.rayClipBrand)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .pointingHand()
                        .help("Remove")
                    }
                }
            }
            .padding(5)
        }
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.08)))
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .onAppear { withAnimation(.notch.delay(Double(index) * 0.035)) { shown = true } }
        .onChange(of: file.name) { _, _ in
            if !editing { draftBaseName = currentBaseName }
        }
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
                .foregroundStyle(Color.notchTextPrimary)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                    .lineLimit(1).truncationMode(.middle)
                Text("\(item.sizeText) · downloaded \(item.timeAgoText)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextTertiary)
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
                .foregroundStyle(paired ? Color.black : Color.notchTextTertiary)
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
                ZStack { Color.white.opacity(0.1); Image(systemName: "photo").foregroundStyle(Color.notchTextSecondary) }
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
    static let notchSurface = Color.black
    static let notchTextPrimary = Color(red: 0.93, green: 0.94, blue: 0.96)
    static let notchTextSecondary = Color(red: 0.79, green: 0.81, blue: 0.85)
    static let notchTextTertiary = Color(red: 0.67, green: 0.69, blue: 0.73)
}
