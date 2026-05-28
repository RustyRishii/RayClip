import SwiftUI
import AppKit

/// The rich popover panel shown when the menu bar icon is clicked.
/// Replaces the old plain dropdown menu.
struct MenuBarPanelView: View {
    @ObservedObject var syncManager: SyncManager
    @Binding var isMenuBarIconVisible: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if syncManager.pendingImageDeviceName != nil {
                pendingImage
                Divider()
            }
            lastClip
            Divider()
            actions
        }
        .frame(width: 280)
    }

    // MARK: Pending screenshot (on-demand)

    private var pendingImage: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "photo.badge.arrow.down")
                    .font(.system(size: 16))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Screenshot from \(syncManager.pendingImageDeviceName ?? "phone")")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Text(syncManager.fetchingImage ? "Working…" : "Copy it, or save to Downloads")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if syncManager.fetchingImage { ProgressView().controlSize(.small) }
            }

            HStack(spacing: 8) {
                Button {
                    syncManager.fetchPendingImage()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)

                Button {
                    syncManager.downloadPendingImage()
                } label: {
                    Label("Download", systemImage: "arrow.down.circle").frame(maxWidth: .infinity)
                }
                .controlSize(.small)
            }
            .disabled(syncManager.fetchingImage)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "paperclip")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)
            Text("RayClip")
                .font(.system(size: 13, weight: .semibold))
            Spacer()
            statusPill
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var statusPill: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(syncManager.isPaired ? Color.green : Color.orange)
                .frame(width: 6, height: 6)
            Text(syncManager.isPaired ? "Synced" : "Not paired")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.secondary.opacity(0.12)))
    }

    // MARK: Last clip card

    private var lastClip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAST CLIP")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)

            if syncManager.lastClipText.isEmpty {
                emptyState
            } else {
                clipCard
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var emptyState: some View {
        HStack {
            Spacer()
            VStack(spacing: 4) {
                Image(systemName: "tray")
                    .font(.system(size: 18))
                    .foregroundStyle(.tertiary)
                Text(syncManager.isPaired
                     ? "Waiting for clips…"
                     : "Open Settings to pair your phone")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(.vertical, 10)
    }

    private var clipCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(syncManager.lastClipText)
                .font(.system(size: 11))
                .lineLimit(3)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 9))
                Text(syncManager.lastClipDeviceName)
                    .lineLimit(1)
                Spacer()
                if let date = syncManager.lastClipDate {
                    Text(date, format: .relative(presentation: .numeric))
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 2) {
            PanelButton(title: "Settings…", systemImage: "gearshape") {
                openSettingsWindow()
            }
            PanelButton(title: "Hide Menu Bar Icon", systemImage: "eye.slash") {
                isMenuBarIconVisible = false
            }
            PanelButton(title: "Quit RayClip", systemImage: "power") {
                confirmQuit()
            }
        }
        .padding(8)
    }

    // MARK: Actions logic

    private func openSettingsWindow() {
        // Defer one runloop tick so the menu bar panel finishes dismissing
        // before we bring the Settings window forward — otherwise the panel's
        // teardown steals focus back and the window never appears.
        DispatchQueue.main.async {
            AppDelegate.shared?.showSettings()
        }
    }

    private func confirmQuit() {
        let alert = NSAlert()
        alert.messageText = "Stop Clipboard Sync?"
        alert.informativeText = "If you quit RayClip, your clipboard will no longer sync across your devices.\n\nIf you want to keep syncing but just want to hide the paperclip icon from your menu bar, choose 'Run in Background'."
        alert.addButton(withTitle: "Quit App")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Run in Background")

        NSApp.activate(ignoringOtherApps: true)

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            NSApplication.shared.terminate(nil)
        } else if response == .alertThirdButtonReturn {
            isMenuBarIconVisible = false
        }
    }
}

/// A flat, hover-highlighted row button used inside the menu bar panel.
struct PanelButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12))
                Spacer()
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovering ? Color.secondary.opacity(0.15) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
