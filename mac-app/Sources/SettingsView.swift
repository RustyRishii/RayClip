import SwiftUI
import ServiceManagement
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

struct SettingsView: View {
    static let preferredWindowSize = CGSize(width: 840, height: 540)

    @ObservedObject var syncManager: SyncManager
    @ObservedObject private var notch = NotchController.shared
    @ObservedObject private var fileTransfer = LocalFileTransferManager.shared
    @ObservedObject private var downloads = DownloadsManager.shared
    @ObservedObject private var updaterManager = UpdaterManager.shared
    let forcePairPrompt: Bool

    @State private var launchAtLogin = false
    @State private var deviceName = PairStore.deviceName
    @State private var enteredCode = ""
    @State private var mode: Mode = .choose
    @State private var working = false
    @State private var showUnpairConfirmation = false
    @State private var showLeaveConfirmation = false
    @State private var editingDeviceName = false
    @State private var deviceNameWarning: String?
    @State private var didAutoStartPairing = false
    @State private var selectedTab: SettingsTab = .overview
    private let ciContext = CIContext()

    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showPrivacy = false

    enum Mode { case choose, entering }

    private enum SettingsTab: String, CaseIterable, Identifiable {
        case overview
        case settings
        case updates
        case files
        case privacy

        var id: Self { self }

        var title: String {
            switch self {
            case .overview: return "Overview"
            case .settings: return "Settings"
            case .updates: return "Updates"
            case .files: return "Files"
            case .privacy: return "Privacy"
            }
        }

        var subtitle: String {
            switch self {
            case .overview: return "Your paired phone and this Mac."
            case .settings: return "Launch, battery alerts, and notification sound."
            case .updates: return "Automatic updates for the Mac app."
            case .files: return "Drop behavior and received files."
            case .privacy: return "Permissions and pairing controls."
            }
        }

        var systemImage: String {
            switch self {
            case .overview: return "checkmark.circle"
            case .settings: return "gearshape"
            case .updates: return "arrow.down.circle"
            case .files: return "folder"
            case .privacy: return "lock.shield"
            }
        }
    }

    private enum Layout {
        static let horizontalPadding: CGFloat = 40
        static let topPadding: CGFloat = 58
        static let bottomPadding: CGFloat = 32
        static let leftColumnWidth: CGFloat = 320
        static let columnSpacing: CGFloat = 34
        static let sidebarWidth: CGFloat = 190
    }

    init(syncManager: SyncManager, forcePairPrompt: Bool = false) {
        self.syncManager = syncManager
        self.forcePairPrompt = forcePairPrompt
    }

    var body: some View {
        ZStack {
            settingsBackdrop
            content
        }
        .frame(width: Self.preferredWindowSize.width, height: Self.preferredWindowSize.height)
        .tint(.black)
        .sheet(isPresented: $showPrivacy) { PrivacyView(isPresented: $showPrivacy) }
        .alert(syncManager.isSharedWithOtherMacs ? "Unpair all devices?" : "Unpair this device?",
               isPresented: $showUnpairConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button(syncManager.isSharedWithOtherMacs ? "Unpair All" : "Unpair", role: .destructive) {
                syncManager.unpair()
                mode = .choose
                enteredCode = ""
            }
        } message: {
            if syncManager.isSharedWithOtherMacs {
                Text("Your phone and every Mac (including other macOS users) sharing this pairing will stop syncing and need to pair again.")
            } else {
                Text("Rayclip will stop syncing with \(syncManager.peerDeviceName.isEmpty ? "your paired device" : syncManager.peerDeviceName).")
            }
        }
        .alert("Remove this Mac?", isPresented: $showLeaveConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                syncManager.leaveSharedPairing()
                mode = .choose
                enteredCode = ""
            }
        } message: {
            Text("Only this Mac user stops syncing. \(syncManager.peerDeviceName.isEmpty ? "Your phone" : syncManager.peerDeviceName) stays paired with your other Mac.")
        }
        .onAppear {
            if #available(macOS 13.0, *) {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
            if forcePairPrompt && !syncManager.isPaired {
                hasSeenWelcome = true
                mode = .choose
                enteredCode = ""
                syncManager.cancelPairing()
                syncManager.pairError = nil
                startPairingQRCodeIfNeeded()
            }
            deviceName = PairStore.deviceName
        }
        .onChange(of: syncManager.isPaired) { _ in
            deviceName = PairStore.deviceName
            editingDeviceName = false
            deviceNameWarning = nil
        }
    }

    // MARK: Content router

    @ViewBuilder
    private var content: some View {
        if !hasSeenWelcome && !syncManager.isPaired {
            paddedContent { welcomeView }
        } else if syncManager.isPaired {
            pairedView
        } else if let code = syncManager.displayedCode {
            paddedContent { showingCodeView(code) }
        } else if mode == .entering {
            paddedContent { enteringView }
        } else {
            paddedContent { chooseView }
        }
    }

    private func paddedContent<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, Layout.horizontalPadding)
            .padding(.top, Layout.topPadding)
            .padding(.bottom, Layout.bottomPadding)
    }

    // MARK: Horizontal shell

    private var settingsBackdrop: some View {
        Color.rayClipAppBackground
            .ignoresSafeArea()
    }

    private func horizontalSurface<Left: View, Right: View>(
        @ViewBuilder left: () -> Left,
        @ViewBuilder right: () -> Right
    ) -> some View {
        HStack(alignment: .center, spacing: Layout.columnSpacing) {
            left()
                .frame(width: Layout.leftColumnWidth, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            right()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private func heroCopy(eyebrow: String? = nil, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            if let eyebrow, !eyebrow.isEmpty {
                Text(eyebrow)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Color.black.opacity(0.58))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.78))
                            .shadow(color: Color.black.opacity(0.06), radius: 12, y: 5)
                    )
            }

            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.system(size: 34, weight: .bold, design: .default))
                    .foregroundStyle(Color.black.opacity(0.96))
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.system(size: 16, weight: .regular, design: .default))
                    .lineSpacing(5)
                    .foregroundStyle(Color.black.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func actionPillLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .bold))
                .frame(width: 28)
            Text(title)
                .font(.system(size: 18, weight: .semibold, design: .default))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .allowsTightening(true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.black.opacity(0.94))
        .padding(.horizontal, 26)
        .frame(height: 56)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(Color.white.opacity(0.92)))
        .overlay(Capsule().stroke(Color.black.opacity(0.08), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.10), radius: 14, y: 7)
    }

    private func primaryPillLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .default))
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .frame(height: 54)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(Color.black))
        .shadow(color: Color.black.opacity(0.16), radius: 14, y: 7)
    }

    private func secondaryPillLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .bold))
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .default))
        }
        .foregroundStyle(Color.black.opacity(0.72))
        .padding(.horizontal, 18)
        .frame(height: 42)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(Color.white.opacity(0.62)))
        .overlay(Capsule().stroke(Color.black.opacity(0.10), lineWidth: 1))
    }

    private func logoShowcase(title: String, subtitle: String) -> some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.44),
                                Color.white.opacity(0.12),
                                Color.black.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.white.opacity(0.45), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.12), radius: 42, y: 26)

                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 166, height: 166)
                    .shadow(color: Color.black.opacity(0.28), radius: 30, y: 18)
            }
            .frame(width: 260, height: 230)

            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold, design: .default))
                    .foregroundStyle(Color.black.opacity(0.86))
                Text(subtitle)
                    .font(.system(size: 14, weight: .medium, design: .default))
                    .foregroundStyle(Color.black.opacity(0.48))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 360)
            }
            Spacer(minLength: 0)
        }
    }

    private func qrShowcase(code: String, qrValue: String) -> some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            if let qrImage = makeBrandedQRCode(from: qrValue, moduleScale: 8) {
                Image(nsImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 242, height: 242)
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.black.opacity(0.10), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.12), radius: 24, y: 14)
            }

            VStack(spacing: 8) {
                Text("If the QR code did not work, enter this code on your Android device.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.black.opacity(0.52))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 330)
                Text(spaced(code))
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .tracking(5)
                    .foregroundStyle(Color.black.opacity(0.96))
                    .textSelection(.enabled)
                    .padding(.horizontal, 30)
                    .frame(height: 62)
                    .background(Capsule().fill(Color.white.opacity(0.82)))
                    .overlay(Capsule().stroke(Color.black.opacity(0.08), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.08), radius: 12, y: 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settingsFooter: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(syncManager.isPaired ? Color.green : Color.black.opacity(0.28))
                .frame(width: 8, height: 8)
            Text(syncManager.isPaired ? "Sync active" : "Ready to pair")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.48))
        }
    }

    // MARK: Welcome (first run)

    private var welcomeView: some View {
        horizontalSurface {
            VStack(alignment: .leading, spacing: 22) {
                heroCopy(
                    title: "Welcome to Rayclip",
                    subtitle: "Connect your Android once to instantly sync your clipboard, screenshots, and files."
                )

                VStack(alignment: .leading, spacing: 14) {
                    welcomeRow("lock.shield.fill", "End-to-end encrypted",
                               "Only your paired devices can read your clips.")
                    welcomeRow("number.circle.fill", "Pair with QR or code",
                               "Scan the QR first. The 6-digit code stays as fallback.")
                    welcomeRow("photo.on.rectangle.angled", "Text, screenshots, files",
                               "Send everyday items without opening a chat app.")
                }

                Button {
                    hasSeenWelcome = true
                } label: {
                    primaryPillLabel("Get started", systemImage: "arrow.right")
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
                settingsFooter
            }
        } right: {
            logoShowcase(
                title: "One private bridge",
                subtitle: "Rayclip stays local-first, with the server only there when your devices need help finding each other."
            )
        }
    }

    private func welcomeRow(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(.tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).fontWeight(.medium)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Not paired — choose how

    private var chooseView: some View {
        horizontalSurface {
            VStack(alignment: .leading, spacing: 20) {
                heroCopy(
                    title: "Welcome to Rayclip",
                    subtitle: "Connect your Android once to instantly sync your clipboard, screenshots, and files."
                )

                Button {
                    Task { working = true; await syncManager.generateCode(); working = false }
                } label: {
                    actionPillLabel("Scan with the Rayclip Android app", systemImage: "qrcode")
                }
                .buttonStyle(.plain)
                .disabled(working)

                deviceNameField

                joinExistingPairingButton

                if working {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Creating pairing QR…")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                proTipBanner
                errorText
                Spacer(minLength: 0)
                settingsFooter
            }
        } right: {
            logoShowcase(
                title: "Ready for your phone",
                subtitle: "Use the Android app to scan the pairing QR and start syncing."
            )
        }
    }

    // MARK: Not paired — showing a code

    private func showingCodeView(_ code: String) -> some View {
        let qrValue = syncManager.displayedPairQRValue ?? "rayclip://pair?code=\(code)&v=1"
        return horizontalSurface {
            VStack(alignment: .leading, spacing: 20) {
                heroCopy(
                    eyebrow: "PAIRING MODE",
                    title: "Scan QR code with the Android app",
                    subtitle: "Open Rayclip on Android, tap Scan QR to pair, and point it at the code on this screen."
                )

                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for your phone…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Text("This code expires in 2 minutes.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                proTipBanner
                Button {
                    syncManager.cancelPairing()
                } label: {
                    secondaryPillLabel("Cancel pairing", systemImage: "xmark")
                }
                .buttonStyle(.plain)
                joinExistingPairingButton
                errorText
                Spacer(minLength: 0)
                settingsFooter
            }
        } right: {
            qrShowcase(code: code, qrValue: qrValue)
        }
    }

    // MARK: Not paired — entering a code

    private var enteringView: some View {
        horizontalSurface {
            VStack(alignment: .leading, spacing: 18) {
                heroCopy(
                    eyebrow: "JOIN AN EXISTING PAIRING",
                    title: "Enter the 6-digit code",
                    subtitle: "On the Mac user that's already paired, open Rayclip Settings → Overview → Add Another Mac, then type the code shown there."
                )

                TextField("123456", text: $enteredCode)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 32, weight: .semibold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .onChange(of: enteredCode) { new in
                        enteredCode = String(new.filter(\.isNumber).prefix(6))
                    }
                    .onSubmit { submit() }

                HStack(spacing: 12) {
                    Button {
                        mode = .choose
                        enteredCode = ""
                        syncManager.pairError = nil
                    } label: {
                        secondaryPillLabel("Back", systemImage: "chevron.left")
                    }
                    .buttonStyle(.plain)

                    Button {
                        submit()
                    } label: {
                        if working {
                            HStack { ProgressView().controlSize(.small); Text("Pairing") }
                                .frame(maxWidth: .infinity)
                        } else {
                            primaryPillLabel("Pair", systemImage: "checkmark")
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.plain)
                    .disabled(enteredCode.count != 6 || working)
                }
                proTipBanner
                errorText
                Spacer(minLength: 0)
                settingsFooter
            }
        } right: {
            logoShowcase(
                title: "One phone, every Mac user",
                subtitle: "Join the pairing your other Mac user already has. Only the Mac user on screen syncs, so switching profiles just works."
            )
        }
    }

    /// Unpaired entry point for a second macOS user (or Mac) joining a pairing
    /// that already exists, instead of re-pairing the phone.
    private var joinExistingPairingButton: some View {
        Button {
            syncManager.cancelPairing()
            syncManager.pairError = nil
            enteredCode = ""
            mode = .entering
        } label: {
            secondaryPillLabel("Join an existing pairing", systemImage: "person.2.fill")
        }
        .buttonStyle(.plain)
        .disabled(working)
    }

    private func submit() {
        guard enteredCode.count == 6, !working else { return }
        Task { working = true; await syncManager.submitCode(enteredCode); working = false }
    }

    // MARK: Paired

    private var pairedView: some View {
        HStack(spacing: 0) {
            settingsSidebar
            Divider()
                .overlay(Color.black.opacity(0.08))
            pairedTabContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var settingsSidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rayclip")
                        .font(.system(size: 15, weight: .bold))
                    Text(syncManager.isPaired ? "Sync active" : "Not paired")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.black.opacity(0.48))
                }
            }
            .padding(.bottom, 4)

            VStack(spacing: 6) {
                ForEach(SettingsTab.allCases) { tab in
                    SidebarTabButton(
                        title: tab.title,
                        systemImage: tab.systemImage,
                        selected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                Text(syncManager.peerDeviceName.isEmpty ? "Phone paired" : syncManager.peerDeviceName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.56))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.58))
            )
        }
        .padding(.top, 54)
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
        .frame(width: Layout.sidebarWidth, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white.opacity(0.28))
    }

    private var pairedTabContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                pairedTabHeader
                switch selectedTab {
                case .overview:
                    pairedSummarySection
                    addAnotherMacSection
                    pairedDeviceNameSection
                case .settings:
                    generalSection
                case .updates:
                    updatesSection
                case .files:
                    fileSharingSection
                case .privacy:
                    privacySection
                    accountSection
                }
            }
            .padding(.top, 54)
            .padding(.horizontal, 28)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pairedTabHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(selectedTab.title)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.96))
            Text(selectedTab.subtitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.52))
        }
    }

    // MARK: Shared pieces

    private var deviceNameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("This Mac's name").font(.subheadline).fontWeight(.medium)
                Spacer()
                Button(editingDeviceName ? "Save" : "Rename") {
                    if editingDeviceName {
                        saveDeviceName()
                    } else {
                        deviceName = PairStore.deviceName
                        deviceNameWarning = nil
                        editingDeviceName = true
                    }
                }
                .disabled(editingDeviceName && !canSaveDeviceName)
            }
            TextField("e.g. Kevin's Mac", text: $deviceName)
                .textFieldStyle(.roundedBorder)
                .disabled(!editingDeviceName)
                .onChange(of: deviceName) { new in
                    if new.trimmingCharacters(in: .whitespacesAndNewlines).count > PairStore.maxDeviceNameLength {
                        deviceNameWarning = "Device name must be 20 characters or less."
                    } else {
                        deviceNameWarning = nil
                    }
                }
                .onSubmit { if canSaveDeviceName { saveDeviceName() } }
            if let deviceNameWarning {
                Text(deviceNameWarning)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Text("This name appears on your Android device.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var canSaveDeviceName: Bool {
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= PairStore.maxDeviceNameLength
    }

    private func saveDeviceName() {
        guard canSaveDeviceName else {
            deviceNameWarning = "Device name must be 20 characters or less."
            return
        }
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        syncManager.updateLocalDeviceName(trimmed)
        deviceName = PairStore.deviceName
        editingDeviceName = false
        deviceNameWarning = nil
    }

    private func startPairingQRCodeIfNeeded() {
        guard !didAutoStartPairing, !syncManager.isPaired, syncManager.displayedCode == nil else { return }
        didAutoStartPairing = true
        Task {
            working = true
            await syncManager.generateCode()
            working = false
        }
    }

    private var pairedSummarySection: some View {
        settingsSection("Paired Phone", systemImage: "checkmark.seal.fill") {
            HStack(alignment: .center, spacing: 12) {
                RayClipPhoneGlyph(size: 30, color: Color.black.opacity(0.48))
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(syncManager.peerDeviceName.isEmpty ? "Paired device" : syncManager.peerDeviceName)
                        .font(.headline)
                    Text("Clipboard, screenshots, and files are synced with this Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Label("Active", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.green)
                    .labelStyle(.titleAndIcon)
            }
        }
    }

    private var addAnotherMacSection: some View {
        settingsSection("Add Another Mac", systemImage: "person.2.fill") {
            if let code = syncManager.inviteCode {
                VStack(alignment: .leading, spacing: 12) {
                    Text("On the other Mac user, open Rayclip, choose **Join an existing pairing**, and enter:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .center, spacing: 12) {
                        Text(spaced(code))
                            .font(.system(size: 26, weight: .bold, design: .monospaced))
                            .tracking(4)
                            .textSelection(.enabled)
                        Spacer(minLength: 0)
                        ProgressView().controlSize(.small)
                        Button("Cancel") { syncManager.cancelInvite() }
                    }
                    Text("This code expires in 2 minutes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(syncManager.isSharedWithOtherMacs ? "Shared with another Mac" : "Use this phone on another Mac user")
                            .font(.subheadline.weight(.medium))
                        Text("Work and personal macOS users can share one pairing. Only the user on screen syncs, and Macs never sync with each other.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button {
                        Task { await syncManager.generateInvite() }
                    } label: {
                        if syncManager.creatingInvite {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Show Code")
                        }
                    }
                    .disabled(syncManager.creatingInvite)
                }
            }
            if let err = syncManager.inviteError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var pairedDeviceNameSection: some View {
        settingsSection("Mac Name", systemImage: "macbook") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    TextField("e.g. Kevin's Mac", text: $deviceName)
                        .textFieldStyle(.roundedBorder)
                        .disabled(!editingDeviceName)
                        .onChange(of: deviceName) { new in
                            if new.trimmingCharacters(in: .whitespacesAndNewlines).count > PairStore.maxDeviceNameLength {
                                deviceNameWarning = "Device name must be 20 characters or less."
                            } else {
                                deviceNameWarning = nil
                            }
                        }
                        .onSubmit { if canSaveDeviceName { saveDeviceName() } }
                    Button(editingDeviceName ? "Save" : "Rename") {
                        if editingDeviceName {
                            saveDeviceName()
                        } else {
                            deviceName = PairStore.deviceName
                            deviceNameWarning = nil
                            editingDeviceName = true
                        }
                    }
                    .controlSize(.regular)
                    .disabled(editingDeviceName && !canSaveDeviceName)
                }
                if let deviceNameWarning {
                    Text(deviceNameWarning)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Text("This name appears on your Android device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var generalSection: some View {
        settingsSection("General", systemImage: "gearshape") {
            settingToggle("Launch Rayclip at Login", isOn: Binding(
                get: { launchAtLogin },
                set: { launchAtLogin = $0; updateLaunchAtLogin($0) }
            ))

            Divider()

            settingToggle("Phone battery alerts",
                          note: "Low: 20%, 10%, 5%. Charging: start, 80%, 100%.",
                          isOn: Binding(
                get: { notch.batteryAlertsEnabled },
                set: { notch.setBatteryAlertsEnabled($0) }
            ))

            Divider()

            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Battery alert style")
                        .font(.subheadline.weight(.medium))
                    Text("Choose the shape used for battery alerts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Picker("", selection: Binding(
                    get: { notch.batteryAlertPresentation },
                    set: { notch.setBatteryAlertPresentation($0) }
                )) {
                    ForEach(NotchController.BatteryAlertPresentation.allCases) { presentation in
                        Text(presentation.label).tag(presentation)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250)
            }

            Divider()

            settingToggle("Notification sound", isOn: Binding(
                get: { notch.soundEnabled },
                set: { notch.setSoundEnabled($0) }
            ))
        }
    }

    private var updatesSection: some View {
        settingsSection("Updates", systemImage: "arrow.down.circle") {
            settingToggle("Automatically check for updates",
                          note: updaterManager.statusMessage,
                          isOn: Binding(
                get: { updaterManager.automaticallyChecksForUpdates },
                set: { updaterManager.automaticallyChecksForUpdates = $0 }
            ))
            .disabled(!updaterManager.isSparkleAvailable)

            Divider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Manual update check")
                        .font(.subheadline.weight(.medium))
                    Text(updaterManager.isSparkleAvailable ? "Look for a new Rayclip version now." : "Sparkle is not included in this build.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check Now") {
                    updaterManager.checkForUpdates()
                }
                .disabled(!updaterManager.canCheckForUpdates)
            }
        }
    }

    private var fileSharingSection: some View {
        settingsSection("File Sharing", systemImage: "folder") {
            settingToggle("Send files automatically on drop",
                          note: "Dropping files on the notch sends them immediately over local Wi-Fi.",
                          isOn: Binding(
                get: { fileTransfer.autoSendOnDropEnabled },
                set: { fileTransfer.setAutoSendOnDropEnabled($0) }
            ))

            Divider()

            settingToggle("Show latest Downloads in notch",
                          note: "When enabled, Rayclip can show recent Downloads so you can send them quickly.",
                          isOn: Binding(
                get: { downloads.showLatestInNotch },
                set: { downloads.setShowLatestInNotch($0) }
            ))

            Divider()

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                Text(receivedFilesStorageNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var privacySection: some View {
        settingsSection("Privacy", systemImage: "lock.shield") {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Privacy & permissions")
                        .font(.subheadline.weight(.medium))
                    Text("Review what Rayclip can access on this Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open") { showPrivacy = true }
            }
        }
    }

    private var accountSection: some View {
        settingsSection("Device", systemImage: "person.crop.circle.badge.xmark") {
            if syncManager.isSharedWithOtherMacs {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remove this Mac")
                            .font(.subheadline.weight(.medium))
                        Text("Stop syncing on this Mac user only. Your phone and other Mac stay paired.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button {
                        showLeaveConfirmation = true
                    } label: {
                        Text("Remove")
                    }
                }

                Divider()
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(syncManager.isSharedWithOtherMacs ? "Unpair all devices" : "Unpair this device")
                        .font(.subheadline.weight(.medium))
                    Text(syncManager.isSharedWithOtherMacs
                         ? "Disconnect your phone and every Mac sharing this pairing."
                         : "Stop syncing with \(syncManager.peerDeviceName.isEmpty ? "your paired phone" : syncManager.peerDeviceName).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(role: .destructive) {
                    showUnpairConfirmation = true
                } label: {
                    Text(syncManager.isSharedWithOtherMacs ? "Unpair All" : "Unpair")
                }
            }
        }
    }

    private var receivedFilesStorageNote: AttributedString {
        var note = AttributedString("Files received from your Android device are stored in Downloads/Rayclip.")
        if let range = note.range(of: "Downloads/Rayclip") {
            note[range].font = .caption.bold()
        }
        return note
    }

    private func settingToggle(_ title: String, note: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Color.black.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private func settingsSection<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.70))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.035), radius: 10, y: 5)
    }

    @ViewBuilder
    private var errorText: some View {
        if let err = syncManager.pairError {
            Text(err).font(.callout).foregroundStyle(.primary)
        }
    }

    private var proTipBanner: some View {
        HStack(alignment: .center, spacing: 9) {
            Image(systemName: "wifi")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.black.opacity(0.72))
            Text("Pro tip: Keep both devices on same Wi-Fi for faster sync")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.70))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.56))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
    }

    private func makeBrandedQRCode(from text: String, moduleScale: CGFloat) -> NSImage? {
        guard let data = text.data(using: .utf8), moduleScale > 0 else { return nil }

        let qr = CIFilter.qrCodeGenerator()
        qr.setValue(data, forKey: "inputMessage")
        qr.setValue("Q", forKey: "inputCorrectionLevel")
        guard let raw = qr.outputImage else { return nil }

        let falseColor = CIFilter.falseColor()
        falseColor.inputImage = raw
        falseColor.color0 = CIColor(red: 0, green: 0, blue: 0)
        falseColor.color1 = CIColor(red: 1, green: 1, blue: 1)
        let colored = falseColor.outputImage ?? raw
        let scaled = colored.transformed(by: CGAffineTransform(scaleX: moduleScale, y: moduleScale))

        guard let cg = ciContext.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }

    private func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        let i = code.index(code.startIndex, offsetBy: 3)
        return code[..<i] + " " + code[i...]
    }

    private func updateLaunchAtLogin(_ newValue: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch { print("Failed to update login items: \(error)") }
        }
    }
}

private struct SidebarTabButton: View {
    let title: String
    let systemImage: String
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.white : Color.black.opacity(0.72))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.black : (hovering ? Color.black.opacity(0.07) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
    }
}
