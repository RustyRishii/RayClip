import SwiftUI
import ServiceManagement
import AppKit

struct SettingsView: View {
    @ObservedObject var syncManager: SyncManager

    @State private var launchAtLogin = false
    @State private var deviceName = PairStore.deviceName
    @State private var enteredCode = ""
    @State private var mode: Mode = .choose
    @State private var working = false

    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showPrivacy = false
    @State private var notificationsAuthorized = true

    enum Mode { case choose, entering }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView { content.padding(20) }
            Divider()
            footer
        }
        .frame(width: 460, height: 560)
        .sheet(isPresented: $showPrivacy) { PrivacyView(isPresented: $showPrivacy) }
        .onAppear {
            if #available(macOS 13.0, *) {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
            refreshNotificationStatus()
        }
    }

    private func refreshNotificationStatus() {
        NotificationManager.shared.authorizationStatus { status in
            notificationsAuthorized = (status == .authorized || status == .provisional)
        }
    }

    private func enableNotificationsTapped() {
        NotificationManager.shared.authorizationStatus { status in
            if status == .notDetermined {
                // First time — we can show the system prompt directly.
                NotificationManager.shared.requestAuthorization { _ in refreshNotificationStatus() }
            } else {
                // Already decided (usually denied) — the OS won't re-prompt, so
                // send the user to System Settings to flip it on.
                openNotificationSettings()
            }
        }
    }

    private func openNotificationSettings() {
        // Works on Ventura+ (new Settings) and older System Preferences.
        let urls = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.notifications",
        ]
        for s in urls {
            if let url = URL(string: s), NSWorkspace.shared.open(url) { return }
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
                Text("Link this Mac and your Android phone to start syncing your clipboard. Nothing to type — just a 6-digit code.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            deviceNameField

            VStack(spacing: 10) {
                Button {
                    Task { working = true; await syncManager.generateCode(); working = false }
                } label: {
                    Label("Show a pairing code", systemImage: "number.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(working)

                Button {
                    mode = .entering
                    syncManager.pairError = nil
                } label: {
                    Label("Enter a code from my other device", systemImage: "keyboard")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
            }

            if working { ProgressView().controlSize(.small) }
            errorText
            Spacer(minLength: 0)
        }
    }

    // MARK: Not paired — showing a code

    private func showingCodeView(_ code: String) -> some View {
        VStack(spacing: 18) {
            Text("On your phone, open RayClip → \"Enter a code\" and type:")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(spaced(code))
                .font(.system(size: 44, weight: .bold, design: .monospaced))
                .tracking(4)
                .textSelection(.enabled)
                .padding(.vertical, 8)

            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for your phone…").foregroundStyle(.secondary)
            }
            Text("This code expires in 2 minutes.")
                .font(.caption).foregroundStyle(.tertiary)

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
            Text("Open RayClip on your other device, choose \"Show a pairing code\", and type the code here.")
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
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Paired").font(.title3).fontWeight(.semibold)
                    Text(syncManager.peerDeviceName.isEmpty
                         ? "Your clipboard is syncing."
                         : "Synced with \(syncManager.peerDeviceName)")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }

            deviceNameField

            if !notificationsAuthorized { notificationsCallout }

            generalSection

            Button {
                showPrivacy = true
            } label: {
                Label("Privacy & permissions", systemImage: "lock.shield")
            }
            .buttonStyle(.link)

            Button(role: .destructive) {
                syncManager.unpair()
                mode = .choose
                enteredCode = ""
            } label: {
                Label("Unpair this device", systemImage: "xmark.circle")
            }
            .controlSize(.large)

            Spacer(minLength: 0)
        }
    }

    private var notificationsCallout: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bell.badge").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Turn on notifications").font(.subheadline).fontWeight(.medium)
                Text("Get an alert when a screenshot arrives from your phone — with a Copy button.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Enable notifications") { enableNotificationsTapped() }
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.1)))
    }

    // MARK: Shared pieces

    private var deviceNameField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("This device's name").font(.subheadline).fontWeight(.medium)
            TextField("e.g. Kevin's Mac", text: $deviceName)
                .textFieldStyle(.roundedBorder)
                .onChange(of: deviceName) { _, new in PairStore.deviceName = new }
            Text("Shown on your phone when a clip arrives.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var generalSection: some View {
        Toggle("Launch RayClip at Login", isOn: Binding(
            get: { launchAtLogin },
            set: { launchAtLogin = $0; updateLaunchAtLogin($0) }
        ))
    }

    @ViewBuilder
    private var errorText: some View {
        if let err = syncManager.pairError {
            Text(err).font(.callout).foregroundStyle(.red)
        }
    }

    // MARK: Header / footer

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "paperclip.circle.fill")
                .resizable().frame(width: 38, height: 38)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("RayClip").font(.title3).fontWeight(.semibold)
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
                .fill(syncManager.isPaired ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(syncManager.isPaired ? "Sync active" : "Not paired")
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer()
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
