import SwiftUI
import AppKit

/// The notch panel content. A black `NotchShape` sits at the top center; its
/// frame animates between compact and expanded with the bouncy notch spring.
/// Expanded, it shows a persistent top bar (Home/Downloads tabs · device ·
/// battery+settings) over a Home or Downloads screen that slides in/out. Only
/// the notch and its small pointer activation halo are hit-testable; the rest
/// of the hosting window passes clicks through.
struct NotchView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var downloads = DownloadsManager.shared
    @ObservedObject private var fileTransfer = LocalFileTransferManager.shared
    @Namespace private var tabPill
    @State private var wifiWarningShake: CGFloat = 0
    @State private var panelContentVisible = false
    @State private var panelRevealWork: DispatchWorkItem?
    @State private var showFileSendCompletion = false
    @State private var fileSendCompletionWork: DispatchWorkItem?
    @State private var dropMagnetized = false
    @State private var textArrivalPulse = false
    @State private var screenshotArrivalPulse = false
    @State private var filesStatusPulse = false
    @State private var hoveredTopTab: NotchController.Tab?

    private var shapeSize: CGSize {
        controller.expanded ? controller.expandedSize : controller.compactSize
    }

    private var notchHitSize: CGSize {
        let horizontalSlop = controller.expanded ? 0 : NotchController.compactPointerHorizontalSlop
        return CGSize(width: shapeSize.width + horizontalSlop * 2, height: shapeSize.height)
    }

    private let fileContentWidth: CGFloat = 392

    private enum Motion {
        static let panelRevealDelay: TimeInterval = 0.08
        static let panelShow = Animation.easeOut(duration: 0.12)
        static let panelHide = Animation.easeOut(duration: 0.1)
        static let dropMagnet = Animation.spring(response: 0.28, dampingFraction: 0.76, blendDuration: 0.04)
        static let arrivalIn = Animation.spring(response: 0.26, dampingFraction: 0.72, blendDuration: 0.02)
        static let arrivalOut = Animation.easeOut(duration: 0.18)
        static let screenSlide = Animation.spring(response: 0.34, dampingFraction: 0.86, blendDuration: 0.08)
        static let hoverFade = Animation.easeOut(duration: 0.14)
        static let batteryPillDrop = Animation.spring(response: 0.34, dampingFraction: 0.78, blendDuration: 0.04)
    }

    private func isWifiWarning(_ text: String) -> Bool {
        let normalized = text.lowercased()
        return normalized.contains("same wi-fi") ||
            normalized.contains("same wifi") ||
            normalized.contains("keep both devices on wi-fi") ||
            normalized.contains("keep both devices on wifi") ||
            normalized.contains("connect your android device") ||
            normalized.contains("couldn't reach your phone")
    }

    private func triggerTextArrivalPulse() {
        withAnimation(Motion.arrivalIn) { textArrivalPulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(Motion.arrivalOut) { textArrivalPulse = false }
        }
    }

    private func triggerScreenshotArrivalPulse() {
        withAnimation(Motion.arrivalIn) { screenshotArrivalPulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(Motion.arrivalOut) { screenshotArrivalPulse = false }
        }
    }

    private func shouldPulseFilesStatus(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if lowered.hasPrefix("queue "), lowered.contains(": sending") { return false }
        if lowered.hasPrefix("receiving "), lowered.hasPrefix("resuming ") { return false }
        return lowered.contains("selected")
            || lowered.contains("sent")
            || lowered.contains("received")
            || lowered.contains("failed")
            || lowered.contains("couldn't")
            || lowered.contains("retry")
            || lowered.contains("canceled")
            || lowered.contains("wait for this transfer")
            || isWifiWarning(text)
    }

    private func statusHaptic(for text: String) -> NSHapticFeedbackManager.FeedbackPattern? {
        let lowered = text.lowercased()
        if lowered.hasPrefix("queue "), lowered.contains(": sending") { return nil }
        if lowered.hasPrefix("receiving "), lowered.hasPrefix("resuming ") { return nil }
        if lowered.contains("failed")
            || lowered.contains("couldn't")
            || lowered.contains("wait for this transfer")
            || isWifiWarning(text) {
            return .levelChange
        }
        if lowered.contains("sent")
            || lowered.contains("received")
            || lowered.contains("selected") {
            return .alignment
        }
        return nil
    }

    private func triggerFilesStatusPulse(_ text: String) {
        guard shouldPulseFilesStatus(text) else { return }
        withAnimation(Motion.arrivalIn) { filesStatusPulse = true }
        if let pattern = statusHaptic(for: text) {
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(Motion.arrivalOut) { filesStatusPulse = false }
        }
    }

    private func triggerWifiWarningShake(_ text: String) {
        guard isWifiWarning(text) else { return }
        withAnimation(.linear(duration: 0.38)) {
            wifiWarningShake += 1
        }
    }

    private var transferProgressPercentText: String {
        let ratio = max(0, min(1, fileTransfer.progress ?? 0))
        return "\(Int((ratio * 100).rounded()))%"
    }

    private var transferSubtitle: String {
        fileTransfer.transferDirection == .receiving
            ? "Receiving over local Wi-Fi"
            : "Sending over local Wi-Fi"
    }

    private var transferSymbol: String {
        fileTransfer.transferDirection == .receiving ? "arrow.down.doc.fill" : "paperplane.fill"
    }

    @ViewBuilder
    private func transferProgress(_ width: CGFloat) -> some View {
        if fileTransfer.busy, let progress = fileTransfer.progress {
            VStack(spacing: 4) {
                NotchProgressBar(progress: max(0, min(1, progress)))
                    .frame(width: width, height: 8)
                Text(transferProgressPercentText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchTextSecondary)
            }
            .frame(width: width, height: 28, alignment: .center)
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
            ZStack(alignment: .top) {
                NotchShape(
                    topCornerRadius: controller.expanded ? 12 : 6,
                    bottomCornerRadius: controller.expanded ? 24 : 14
                )
                .fill(Color.notchSurface)
                .frame(width: shapeSize.width, height: shapeSize.height)
                .overlay {
                    if fileTransfer.dropTargeted {
                        ZStack {
                            NotchShape(
                                topCornerRadius: controller.expanded ? 12 : 6,
                                bottomCornerRadius: controller.expanded ? 24 : 14
                            )
                            .fill(Color.rayClipMuted.opacity(0.12))
                            NotchShape(
                                topCornerRadius: controller.expanded ? 12 : 6,
                                bottomCornerRadius: controller.expanded ? 24 : 14
                            )
                            .stroke(Color.rayClipSecondary.opacity(0.72),
                                    style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                        }
                        .transition(.opacity)
                    }
                }
                .scaleEffect(dropMagnetized ? 1.012 : 1, anchor: .top)
                .shadow(color: Color.black.opacity(controller.expanded ? 0.34 : 0.26),
                        radius: controller.expanded ? 28 : 15,
                        y: controller.expanded ? 16 : 7)
                .shadow(color: Color.rayClipSecondary.opacity(dropMagnetized ? 0.22 : 0.08),
                        radius: dropMagnetized ? 30 : 10,
                        y: dropMagnetized ? 10 : 3)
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
                .frame(width: notchHitSize.width, height: notchHitSize.height, alignment: .top)
                .contentShape(Rectangle())
                .onHover { controller.setHovering($0) }
                .onTapGesture {
                    controller.openFromUserClick()
                }

                if let batteryPill = controller.batteryPill {
                    BatteryAlertPill(alert: batteryPill)
                        .offset(y: max(controller.compactSize.height + 9, 42))
                        .transition(.asymmetric(
                            insertion: .offset(y: -30)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.9, anchor: .top)),
                            removal: .offset(y: -18)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.96, anchor: .top))
                        ))
                        .zIndex(4)
                }
            }
            .animation(.notch, value: controller.expanded)
            .animation(.notch, value: controller.tab)
            .animation(.notch, value: controller.isOffline)
            .animation(Motion.batteryPillDrop, value: controller.batteryPill)
            .animation(.notch, value: fileTransfer.dropTargeted)
            .animation(.notch, value: fileTransfer.pendingFiles)
            .animation(.notch, value: fileTransfer.lastReceivedFiles)
            .animation(.notch, value: fileTransfer.busy)
            .onAppear {
                dropMagnetized = fileTransfer.dropTargeted
                syncPanelVisibility(animated: false)
            }
            .onChange(of: controller.expanded) { _ in
                syncPanelVisibility(animated: true)
            }
            .onChange(of: fileTransfer.dropTargeted) { targeted in
                withAnimation(Motion.dropMagnet) { dropMagnetized = targeted }
                if targeted {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                } else {
                    triggerWifiWarningShake(fileTransfer.statusText)
                }
            }
            .onChange(of: controller.lastClipText) { text in
                guard !text.isEmpty else { return }
                triggerTextArrivalPulse()
            }
            .onChange(of: controller.hasScreenshot) { hasScreenshot in
                guard hasScreenshot else { return }
                triggerScreenshotArrivalPulse()
            }
            .onChange(of: fileTransfer.statusText) { text in
                triggerFilesStatusPulse(text)
                triggerWifiWarningShake(text)
            }
            .onChange(of: fileTransfer.sendCompletionToken) { token in
                guard token > 0 else { return }
                controller.playIncomingFeedback()
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                playFileSendCompletionAnimation()
            }
            .onDisappear {
                panelRevealWork?.cancel()
                fileSendCompletionWork?.cancel()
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
                withAnimation(Motion.panelHide) {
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
            withAnimation(Motion.panelShow) {
                panelContentVisible = true
            }
        }
        panelRevealWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.panelRevealDelay, execute: work)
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
            controller.collapseFilesAfterCompletedAnimationIfIdle()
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
        .animation(Motion.screenSlide, value: controller.tab)
        .animation(Motion.screenSlide, value: controller.isOffline)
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
            // Right: settings, then battery.
            HStack(alignment: .center, spacing: 8) {
                Button { controller.openSettings() } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.notchTextSecondary)
                        .frame(width: 32, height: 26, alignment: .center)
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
        let hovering = hoveredTopTab == tab
        return Button {
            if controller.tab != tab {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            controller.select(tab: tab)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(selected ? Color.notchTextPrimary : Color.notchTextTertiary)
                .frame(width: 32, height: 26)
                .background {
                    ZStack {
                        if hovering && !selected {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Color.white.opacity(0.08))
                        }
                        if selected {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(Color.rayClipBrand.opacity(0.28))
                                .matchedGeometryEffect(id: "tabPill", in: tabPill)
                        }
                    }
                }
                .contentShape(Rectangle())
                .scaleEffect(hovering && !selected ? 1.04 : 1)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
        .onHover { inside in
            withAnimation(Motion.hoverFade) {
                hoveredTopTab = inside ? tab : (hoveredTopTab == tab ? nil : hoveredTopTab)
            }
        }
        .animation(.notch, value: controller.tab)
    }

    @ViewBuilder
    private var batteryView: some View {
        if let pct = controller.phoneBattery {
            let value = max(0, min(100, pct))
            BatteryValueIcon(
                percent: value,
                charging: controller.phoneCharging
            )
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
                Text("Welcome to Rayclip")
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
                Text("Rayclip")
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
                .foregroundStyle(Color.rayClipDeep)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }

    private var pairButton: some View {
        Button { controller.openPairingQRCode() } label: {
            Text("Pair")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 26).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.rayClipBrand))
                .foregroundStyle(Color.rayClipDeep)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Color.white.opacity(0.22), lineWidth: 0.8)
                )
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
    }

    private var homeScreen: some View {
        Group {
            if controller.latestHomeContent == .screenshot, controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else if !controller.lastClipText.isEmpty {
                lastClipRow
            } else if controller.hasScreenshot {
                screenshotCard(device: controller.screenshotDevice)
            } else {
                centeredHint("tray", "Nothing received yet", .notchTextTertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Motion.screenSlide, value: controller.latestHomeContent)
        .animation(.notch, value: controller.hasScreenshot)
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
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .scaleEffect(textArrivalPulse ? 1.015 : 1)
        .shadow(color: Color.white.opacity(textArrivalPulse ? 0.12 : 0), radius: textArrivalPulse ? 10 : 0)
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
                        Text(fileTransfer.autoSendOnDropEnabled ? "Drop to send" : "Drop to ready files")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.notchTextPrimary)
                        Text(fileTransfer.autoSendOnDropEnabled ? "Release to send over local Wi-Fi" : "Up to \(LocalFileTransferManager.maxFiles) files, sent over local Wi-Fi")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.notchTextTertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                } else if !controller.isPaired && fileTransfer.statusText == "Please pair your phone to send files" {
                    VStack(spacing: 12) {
                        Image(systemName: "iphone.gen2")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.notchTextPrimary)
                        Text("Please pair your phone to send files")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.notchTextPrimary)
                            .multilineTextAlignment(.center)
                        pairButton
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
                } else if fileTransfer.pendingFiles.isEmpty &&
                            fileTransfer.lastReceivedFiles.isEmpty &&
                            isWifiWarning(fileTransfer.statusText) {
                    Text(fileTransfer.statusText)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.notchTextPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.86)
                        .modifier(ShakeEffect(animatableData: wifiWarningShake, amplitude: 5))
                        .scaleEffect(filesStatusPulse ? 1.018 : 1)
                        .shadow(color: Color.white.opacity(filesStatusPulse ? 0.1 : 0),
                                radius: filesStatusPulse ? 8 : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 24)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.92).combined(with: .opacity),
                            removal: .opacity
                        ))
                } else if !fileTransfer.pendingFiles.isEmpty {
                    VStack(spacing: fileTransfer.busy ? 6 : 12) {
                        let warning = isWifiWarning(fileTransfer.statusText)
                        if warning {
                            HStack(alignment: .center, spacing: 7) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.notchTextPrimary)
                                Text(fileTransfer.statusText)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.notchTextPrimary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.88)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.rayClipBrand.opacity(0.14))
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.white.opacity(0.42), lineWidth: 1)
                            }
                            .modifier(ShakeEffect(animatableData: wifiWarningShake, amplitude: 5))
                            .scaleEffect(filesStatusPulse ? 1.012 : 1)
                            .shadow(color: Color.white.opacity(filesStatusPulse ? 0.09 : 0),
                                    radius: filesStatusPulse ? 8 : 0)
                        }

                        fileShelf(fileTransfer.pendingFiles, prominent: true)
                            .frame(height: 84)
                        if fileTransfer.progress != nil {
                            transferProgress(240)
                        }
                        queuedNextHint
                            .padding(.top, fileTransfer.queuedFiles.isEmpty ? 0 : 4)
                        if !fileTransfer.autoSendOnDropEnabled {
                            HStack(spacing: 10) {
                                notchButton("Clear", "xmark", prominent: false) {
                                    fileTransfer.clearPending()
                                }
                                if fileTransfer.busy {
                                    notchButton("Cancel", "xmark", prominent: true) {
                                        fileTransfer.cancelActiveTransfer()
                                    }
                                } else {
                                    LaunchingNotchButton(title: "Send", symbol: "paperplane.fill", prominent: true) {
                                        fileTransfer.sendPending()
                                    }
                                }
                            }
                            .padding(.top, fileTransfer.busy ? 0 : 8)
                        }
                    }
                    .frame(width: fileContentWidth)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if !fileTransfer.lastReceivedFiles.isEmpty {
                    VStack(spacing: 20) {
                        HStack(alignment: .center, spacing: 9) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.notchTextPrimary)
                            Text(fileTransfer.lastReceivedFiles.count == 1 ? "File Received" : "Files Received")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.notchTextPrimary)
                                .lineLimit(1)
                        }
                        .scaleEffect(filesStatusPulse ? 1.012 : 1)
                        .shadow(color: Color.white.opacity(filesStatusPulse ? 0.08 : 0),
                                radius: filesStatusPulse ? 8 : 0)
                        fileShelf(fileTransfer.lastReceivedFiles, prominent: true)
                            .frame(height: 84)
                    }
                    .frame(width: fileContentWidth)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    VStack(spacing: 0) {
                        VStack(spacing: fileTransfer.busy ? 8 : 10) {
                            Image(systemName: fileTransfer.busy ? transferSymbol : "folder.fill")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(Color.notchTextPrimary)
                            Text(fileTransfer.busy ? fileTransfer.statusText : "Shared files")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.notchTextPrimary)
                                .lineLimit(fileTransfer.busy ? 2 : 1)
                                .minimumScaleFactor(0.78)
                                .multilineTextAlignment(.center)
                            if fileTransfer.busy {
                                Text(transferSubtitle)
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(Color.notchTextSecondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            transferProgress(220)
                            queuedNextHint
                            if fileTransfer.busy, fileTransfer.transferDirection == .receiving {
                                notchButton("Cancel", "xmark", prominent: false) {
                                    fileTransfer.cancelActiveTransfer()
                                }
                                .frame(width: 160)
                                .padding(.top, 2)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        Text(fileTransfer.busy ? "" : "Drop files on the notch or send from Downloads")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.notchTextTertiary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(height: 28)
                            .padding(.bottom, 5)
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
        .animation(.notch, value: fileTransfer.statusText)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: showFileSendCompletion)
    }

    private func fileShelf(_ files: [LocalTransferFile], prominent: Bool = false) -> some View {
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
                        },
                        onOpen: fileTransfer.lastReceivedFiles.contains(where: { $0.id == file.id })
                            ? { NSWorkspace.shared.open(file.url) }
                            : nil,
                        prominent: prominent
                    )
                }
            }
            .frame(minWidth: fileContentWidth, alignment: files.count < 3 ? .center : .leading)
            .padding(.horizontal, 1)
            .padding(.vertical, prominent ? 2 : 2)
        }
    }

    // MARK: Downloads screen

    private var downloadsScreen: some View {
        VStack(spacing: 9) {
            if !downloads.showLatestInNotch {
                downloadsDisabledPrompt
            } else if !downloads.hasAccess {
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
            if downloads.showLatestInNotch {
                Text("Latest 5 from Downloads")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.notchTextSecondary)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Capsule().fill(Color.rayClipSecondary.opacity(0.2)))
                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text("Files are shared directly over local Wi-Fi")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.notchTextTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        // Top-align so the list hugs the top and the labels sit right beneath it
        // (any spare height falls below the labels, not as a gap above them).
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 14)
    }

    private var downloadsDisabledPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.notchTextPrimary)
            Text("Downloads previews are off")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
                .multilineTextAlignment(.center)
            Text("Turn them on in Settings to send recent Downloads from the notch.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Color.notchTextSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Button { controller.openSettings() } label: {
                Text("Open Settings")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.rayClipMuted))
                    .foregroundStyle(Color.rayClipDeep)
            }
            .buttonStyle(PressableButtonStyle())
            .pointingHand()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 30)
    }

    private var downloadsAccessPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.notchTextPrimary)
            Text("Enable quick sending from Downloads")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
                .multilineTextAlignment(.center)
            Button { downloads.requestAccess() } label: {
                Text("Allow access")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.rayClipMuted))
                    .foregroundStyle(Color.rayClipDeep)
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
            .interactiveHoverFeedback()
            .help("Open the full screenshot")
            Text("Screenshot from \(device)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.notchTextPrimary)
                .lineLimit(1)
            HStack(spacing: 10) {
                notchButton("Copy", "doc.on.doc", prominent: true) {
                    SyncManager.shared.fetchPendingImage(); controller.clearScreenshot()
                }
                LaunchingNotchButton(title: "Open", symbol: "arrow.up.right", prominent: false) {
                    SyncManager.shared.editPendingImage(); controller.clearScreenshot()
                }
            }
            .padding(.top, 8)
        }
        .scaleEffect(screenshotArrivalPulse ? 1.015 : 1)
        .shadow(color: Color.white.opacity(screenshotArrivalPulse ? 0.12 : 0), radius: screenshotArrivalPulse ? 10 : 0)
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
                .fill(prominent ? Color.rayClipBrand : Color.rayClipSecondary.opacity(0.26)))
            .foregroundStyle(prominent ? Color.rayClipDeep : Color.notchTextPrimary)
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
    @State private var hovering = false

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
                .fill(prominent ? Color.rayClipBrand : Color.rayClipSecondary.opacity(hovering ? 0.34 : 0.26)))
            .foregroundStyle(prominent ? Color.rayClipDeep : Color.notchTextPrimary)
            .scaleEffect(pressedPulse ? 0.97 : 1.0)
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(Color.rayClipMuted.opacity(hovering ? 0.34 : 0.16), lineWidth: 0.8)
            )
            .shadow(color: Color.rayClipSecondary.opacity(hovering ? 0.24 : 0),
                    radius: hovering ? 7 : 0,
                    y: hovering ? 3 : 0)
        }
        .buttonStyle(PressableButtonStyle())
        .pointingHand()
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.16)) { hovering = inside }
        }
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
                .fill(Color.rayClipSecondary.opacity(0.18))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(Color.rayClipMuted.opacity(0.26), lineWidth: 1)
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

private struct NotchProgressBar: View {
    let progress: Double

    var body: some View {
        let clamped = max(0, min(1, progress))
        ProgressView(value: clamped, total: 1)
            .progressViewStyle(.linear)
            .controlSize(.small)
            .tint(Color.notchTextPrimary.opacity(0.92))
            .frame(height: 6)
            .animation(.easeInOut(duration: 0.18), value: clamped)
    }
}

private struct LocalFileCard: View {
    let file: LocalTransferFile
    let index: Int
    let removable: Bool
    let renamable: Bool
    let onRemove: () -> Void
    let onRename: (String) -> Void
    let onOpen: (() -> Void)?
    let prominent: Bool
    @State private var shown = false
    @State private var editing = false
    @State private var draftBaseName = ""
    @State private var hovering = false
    @FocusState private var renameFocused: Bool

    private var contentWidth: CGFloat { prominent ? 150 : 122 }
    private var contentHeight: CGFloat { prominent ? 70 : 64 }
    private var horizontalPadding: CGFloat { prominent ? 12 : 10 }
    private var verticalPadding: CGFloat { prominent ? 7 : 0 }
    private var badgeSize: CGSize {
        prominent ? CGSize(width: 36, height: 26) : CGSize(width: 32, height: 24)
    }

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
            VStack(alignment: .leading, spacing: 5) {
                Text(file.badge)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.notchTextPrimary)
                    .frame(width: badgeSize.width, height: badgeSize.height)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
                if editing {
                    HStack(spacing: 4) {
                        TextField("Name", text: $draftBaseName)
                            .font(.system(size: prominent ? 13 : 12, weight: .semibold, design: .rounded))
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
                        Button(action: commitRename) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .symbolRenderingMode(.monochrome)
                                .foregroundStyle(Color.notchTextPrimary)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .pointingHand()
                        .help("Save name")
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.08)))
                } else {
                    Text(file.name)
                        .font(.system(size: prominent ? 13 : 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.notchTextPrimary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { beginRename() }
                        .help(renamable ? "Double-click to rename" : "")
                }
                Text(file.sizeText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.notchTextTertiary)
                    .lineLimit(1)
            }
            .frame(width: contentWidth, height: contentHeight, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)

            HStack(spacing: 4) {
                if editing {
                    Button(action: cancelRename) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .symbolRenderingMode(.monochrome)
                            .foregroundStyle(Color.notchTextPrimary)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .pointingHand()
                    .help("Cancel")
                } else {
                    if removable {
                        Button(action: onRemove) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .symbolRenderingMode(.monochrome)
                                .foregroundStyle(Color.notchTextPrimary)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .pointingHand()
                        .help("Remove")
                    }
                }
            }
            .padding(5)
        }
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(hovering ? 0.08 : 0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(Color.white.opacity(hovering ? 0.28 : 0.08), lineWidth: hovering ? 1.2 : 1)
                .padding(hovering ? 1 : 0)
        )
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .scaleEffect(hovering ? 1.01 : 1)
        .shadow(color: Color.white.opacity(hovering ? 0.08 : 0), radius: hovering ? 8 : 0, y: hovering ? 3 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 11))
        .onTapGesture {
            onOpen?()
        }
        .interactiveHoverFeedback(enabled: onOpen != nil)
        .help(onOpen == nil ? (renamable ? "Double-click to rename" : "") : "Open file")
        .onAppear { withAnimation(.notch.delay(Double(index) * 0.035)) { shown = true } }
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.16)) { hovering = inside }
        }
        .onChange(of: file.name) { _ in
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
    @State private var hovering = false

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
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(hovering ? 0.08 : 0.05)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(hovering ? 0.12 : 0), lineWidth: 0.8)
        )
        .contentShape(Rectangle())
        .onTapGesture { onOpen() }
        .pointingHand()
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 10)
        .scaleEffect(hovering ? 1.005 : 1)
        .shadow(color: Color.white.opacity(hovering ? 0.08 : 0), radius: hovering ? 6 : 0, y: hovering ? 2 : 0)
        .onAppear {
            withAnimation(.notch.delay(Double(index) * 0.05)) { shown = true }
        }
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.16)) { hovering = inside }
        }
    }

    private var sendButton: some View {
        Button { if paired { onSend() } } label: {
            Text("Send")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 16).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9)
                    .fill(paired ? Color.rayClipBrand : Color.rayClipSecondary.opacity(0.2)))
                .foregroundStyle(paired ? Color.rayClipDeep : Color.notchTextTertiary)
        }
        .buttonStyle(PressableButtonStyle())
        .help(paired ? "Send to \(peerName)" : "Pair your phone")
        .pointingHand()
    }
}

private struct HoverPointerModifier: ViewModifier {
    let enabled: Bool
    let haptics: Bool
    @State private var cursorPushed = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                guard enabled else { return }
                if inside, !cursorPushed {
                    cursorPushed = true
                    NSCursor.pointingHand.push()
                    if haptics {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                } else if !inside, cursorPushed {
                    cursorPushed = false
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if cursorPushed {
                    cursorPushed = false
                    NSCursor.pop()
                }
            }
    }
}

private extension View {
    /// Show the pointing-hand cursor while hovered. SwiftUI doesn't do this for
    /// `.onTapGesture`/plain buttons, so the notch sets it manually.
    func pointingHand() -> some View {
        modifier(HoverPointerModifier(enabled: true, haptics: false))
    }

    func interactiveHoverFeedback(enabled: Bool = true) -> some View {
        modifier(HoverPointerModifier(enabled: enabled, haptics: true))
    }
}

/// Tactile button press: squashes on press, then springs back past 1.0 — squash
/// & stretch + anticipation + follow-through, with slow-in/out from the spring.
private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .brightness(configuration.isPressed ? -0.01 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.76, blendDuration: 0.05),
                       value: configuration.isPressed)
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

private struct BatteryAlertPill: View {
    let alert: NotchController.BatteryPill

    private var tint: Color {
        switch alert.tone {
        case .charging:
            return Color(red: 0.16, green: 0.78, blue: 0.28)
        case .low:
            return Color(red: 1.0, green: 0.2, blue: 0.18)
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            AndroidPhoneGlyph(tint: Color(red: 0.05, green: 0.42, blue: 0.75))
                .frame(width: 32, height: 37, alignment: .center)

            VStack(spacing: 1.5) {
                Text(alert.title)
                    .font(.system(size: 12, weight: .bold, design: .default))
                    .foregroundStyle(Color.black.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Text(alert.subtitle)
                    .font(.system(size: 11.5, weight: .regular, design: .default))
                    .foregroundStyle(Color.black.opacity(0.66))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            BatteryPillRing(percent: alert.percent, tint: tint)
                .frame(width: 37, height: 37)
        }
        .padding(.leading, 13)
        .padding(.trailing, 7.5)
        .frame(width: 250, height: 52)
        .background {
            Capsule(style: .continuous)
                .fill(Color(nsColor: NSColor(calibratedWhite: 0.78, alpha: 0.98)))
        }
        .overlay {
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.32), radius: 12, y: 7)
        .shadow(color: tint.opacity(0.16), radius: 9, y: 3.5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(alert.title), \(alert.subtitle), \(alert.percent) percent")
    }
}

private struct AndroidPhoneGlyph: View {
    let tint: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(tint, lineWidth: 2.1)
                .frame(width: 17, height: 30)
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(tint.opacity(0.9))
                .frame(width: 7, height: 1.5)
                .offset(y: -10.5)
            Circle()
                .fill(tint.opacity(0.9))
                .frame(width: 2.8, height: 2.8)
                .offset(y: 10.5)
        }
        .accessibilityHidden(true)
    }
}

private struct BatteryPillRing: View {
    let percent: Int
    let tint: Color

    private var progress: CGFloat {
        CGFloat(max(0, min(100, percent))) / 100
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.black.opacity(0.18), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(max(0, min(100, percent)))")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.black.opacity(0.66))
        }
    }
}

private struct BatteryValueIcon: View {
    let percent: Int
    let charging: Bool

    var body: some View {
        let bodyWidth: CGFloat = percent >= 100 ? 33 : 29
        let fill = charging ? Color.green : Color.white.opacity(0.95)
        HStack(spacing: 2) {
            ZStack {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(fill)
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
                HStack(spacing: charging ? 1 : 0) {
                    Text("\(percent)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(Color.black)
                    if charging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(Color.black)
                    }
                }
                .padding(.horizontal, 2.5)
            }
            .frame(width: bodyWidth, height: 16)

            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(fill)
                .frame(width: 2, height: 7)
        }
        .frame(width: bodyWidth + 4, height: 26, alignment: .center)
    }
}

/// Steady green "paired" dot shown next to "Connected to {peer}".
private struct StatusDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        Circle()
            .fill(Color.green)
            .frame(width: 7, height: 7)
            .scaleEffect(breathing ? 1.1 : 0.95)
            .opacity(breathing ? 1 : 0.82)
            .shadow(color: Color.green.opacity(0.52), radius: breathing ? 5 : 2)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.15).repeatForever(autoreverses: true)) {
                    breathing = true
                }
            }
    }
}
