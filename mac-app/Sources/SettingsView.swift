import SwiftUI
import ServiceManagement
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

struct SettingsView: View {
    @ObservedObject var syncManager: SyncManager
    @ObservedObject private var notch = NotchController.shared
    @ObservedObject private var fileTransfer = LocalFileTransferManager.shared
    let forcePairPrompt: Bool

    @State private var launchAtLogin = false
    @State private var deviceName = PairStore.deviceName
    @State private var enteredCode = ""
    @State private var mode: Mode = .choose
    @State private var working = false
    @State private var showUnpairConfirmation = false
    @State private var editingDeviceName = false
    @State private var deviceNameWarning: String?
    @State private var didAutoStartPairing = false
    private let ciContext = CIContext()

    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showPrivacy = false

    enum Mode { case choose, entering }

    init(syncManager: SyncManager, forcePairPrompt: Bool = false) {
        self.syncManager = syncManager
        self.forcePairPrompt = forcePairPrompt
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView { content.padding(20) }
            Divider()
            footer
        }
        .frame(width: 520, height: 620)
        .tint(.rayClipDeep)
        .sheet(isPresented: $showPrivacy) { PrivacyView(isPresented: $showPrivacy) }
        .alert("Unpair this device?", isPresented: $showUnpairConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Unpair", role: .destructive) {
                syncManager.unpair()
                mode = .choose
                enteredCode = ""
            }
        } message: {
            Text("Rayclip will stop syncing with \(syncManager.peerDeviceName.isEmpty ? "your paired device" : syncManager.peerDeviceName).")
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
        .onChange(of: syncManager.isPaired) { _, _ in
            deviceName = PairStore.deviceName
            editingDeviceName = false
            deviceNameWarning = nil
        }
    }

    // MARK: Content router

    @ViewBuilder
    private var content: some View {
        if !hasSeenWelcome && !syncManager.isPaired {
            welcomeView
        } else if syncManager.isPaired {
            pairedView
        } else if let code = syncManager.displayedCode {
            showingCodeView(code)
        } else if mode == .entering {
            enteringView
        } else {
            chooseView
        }
    }

    // MARK: Welcome (first run)

    private var welcomeView: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "paperclip.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                Text("Your clipboard, on every device.")
                    .font(.title2).fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Copy on your phone, paste on your Mac — and the other way around. No iCloud, no account.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                welcomeRow("lock.shield.fill", "End-to-end encrypted",
                           "Only your paired devices can read your clips.")
                welcomeRow("number.circle.fill", "Pair with a 6-digit code",
                           "Like setting up a TV. No email, no password.")
                welcomeRow("photo.on.rectangle.angled", "Text and screenshots",
                           "Send a screenshot from your phone, copy it here.")
            }

            Button {
                hasSeenWelcome = true
            } label: {
                Text("Get started").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)

            Spacer(minLength: 0)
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
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Pair with your phone")
                    .font(.title3).fontWeight(.semibold)
                Text("Link this Mac and your Android phone to start syncing your clipboard. Scan a QR in one step, or use the 6-digit code shown with it.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            deviceNameField

            VStack(spacing: 10) {
                Button {
                    Task { working = true; await syncManager.generateCode(); working = false }
                } label: {
                    Label("Show pairing QR", systemImage: "qrcode.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(working)
            }

            proTipBanner
            if working { ProgressView().controlSize(.small) }
            errorText
            Spacer(minLength: 0)
        }
    }

    // MARK: Not paired — showing a code

    private func showingCodeView(_ code: String) -> some View {
        let qrValue = syncManager.displayedPairQRValue ?? "rayclip://pair?code=\(code)&v=1"
        return VStack(spacing: 16) {
            Text("On your phone, open Rayclip and tap “Scan QR to pair”.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let qrImage = makeBrandedQRCode(from: qrValue, moduleScale: 8) {
                Image(nsImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 216, height: 216)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.black.opacity(0.18), lineWidth: 1)
                    )
            }

            Text("If the QR code did not work, Enter this code on your android device.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(spaced(code))
                .font(.system(size: 44, weight: .bold, design: .monospaced))
                .tracking(4)
                .textSelection(.enabled)
                .padding(.top, -2)
                .padding(.bottom, 2)

            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for your phone…").foregroundStyle(.secondary)
            }
            Text("This code expires in 2 minutes.")
                .font(.caption).foregroundStyle(.tertiary)
            proTipBanner

            Button("Cancel") { syncManager.cancelPairing() }
                .controlSize(.large)
            errorText
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Not paired — entering a code

    private var enteringView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Enter the 6-digit code")
                .font(.title3).fontWeight(.semibold)
            Text("Open Rayclip on your other device, choose \"Show a pairing code\", and type the code here.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextField("123456", text: $enteredCode)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .onChange(of: enteredCode) { _, new in
                    enteredCode = String(new.filter(\.isNumber).prefix(6))
                }
                .onSubmit { submit() }

            HStack {
                Button("Back") { mode = .choose; enteredCode = ""; syncManager.pairError = nil }
                Spacer()
                Button {
                    submit()
                } label: {
                    if working { ProgressView().controlSize(.small) } else { Text("Pair") }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(enteredCode.count != 6 || working)
            }
            proTipBanner
            errorText
            Spacer(minLength: 0)
        }
    }

    private func submit() {
        guard enteredCode.count == 6, !working else { return }
        Task { working = true; await syncManager.submitCode(enteredCode); working = false }
    }

    // MARK: Paired

    private var pairedView: some View {
        VStack(alignment: .leading, spacing: 16) {
            pairedSummarySection
            pairedDeviceNameSection
            generalSection
            fileSharingSection
            privacySection
            accountSection
            Spacer(minLength: 0)
        }
    }

    // MARK: Shared pieces

    private var deviceNameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("This device's name").font(.subheadline).fontWeight(.medium)
                Spacer()
                Button(editingDeviceName ? "Save" : "Edit") {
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
                .onChange(of: deviceName) { _, new in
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
            Text("Shown on your phone when a clip arrives.")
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
        settingsSection("Pairing", systemImage: "checkmark.seal.fill") {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "iphone.gen2")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28)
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
                    .foregroundStyle(Color.rayClipPrimary)
                    .labelStyle(.titleAndIcon)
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
                        .onChange(of: deviceName) { _, new in
                            if new.trimmingCharacters(in: .whitespacesAndNewlines).count > PairStore.maxDeviceNameLength {
                                deviceNameWarning = "Device name must be 20 characters or less."
                            } else {
                                deviceNameWarning = nil
                            }
                        }
                        .onSubmit { if canSaveDeviceName { saveDeviceName() } }
                    Button(editingDeviceName ? "Save" : "Edit") {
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
                Text("Shown on your phone when a clip arrives.")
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

    private var fileSharingSection: some View {
        settingsSection("File Sharing", systemImage: "folder") {
            settingToggle("Send files automatically on drop",
                          note: "Dropping files on the notch sends them immediately over local Wi-Fi.",
                          isOn: Binding(
                get: { fileTransfer.autoSendOnDropEnabled },
                set: { fileTransfer.setAutoSendOnDropEnabled($0) }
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
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unpair this device")
                        .font(.subheadline.weight(.medium))
                    Text("Stop syncing with \(syncManager.peerDeviceName.isEmpty ? "your paired phone" : syncManager.peerDeviceName).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    showUnpairConfirmation = true
                } label: {
                    Text("Unpair")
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
        VStack(alignment: .leading, spacing: 4) {
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 40)
            }
        }
    }

    private func settingsSection<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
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
                .foregroundStyle(Color.rayClipDeep)
            Text("Pro tip: Keep both devices on same Wi-Fi for faster sync")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primary.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.rayClipBrand.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.rayClipBrand.opacity(0.26), lineWidth: 1)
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

    // MARK: Header / footer

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "paperclip.circle.fill")
                .resizable().frame(width: 38, height: 38)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rayclip").font(.title3).fontWeight(.semibold)
                Text("Cross-device clipboard sync").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(syncManager.isPaired ? Color.rayClipPrimary : Color.rayClipSecondary)
                .frame(width: 8, height: 8)
            Text(syncManager.isPaired ? "Sync active" : "Not paired")
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if let url = URL(string: RayClipConfig.appURL) {
                Link(destination: url) {
                    Label("rayclip", systemImage: "link")
                        .font(.subheadline)
                }
            }
        }
        .padding(16)
        .background(Color(NSColor.windowBackgroundColor))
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
