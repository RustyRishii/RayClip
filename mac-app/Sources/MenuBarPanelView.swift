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
            themedDivider
            if syncManager.pendingImageDeviceName != nil {
                pendingImage
                themedDivider
            }
            lastClip
            themedDivider
            actions
        }
        .frame(width: 280)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.black.opacity(0.12), lineWidth: 1)
        )
        .tint(Color.black)
        .foregroundStyle(Color.black)
    }

    private var themedDivider: some View {
        Rectangle()
            .fill(Color.black.opacity(0.12))
            .frame(height: 1)
            .padding(.horizontal, 8)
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
                        .foregroundStyle(Color.black.opacity(0.58))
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
            Text("Rayclip")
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
                .fill(syncManager.isPaired ? Color.green : Color.black.opacity(0.38))
                .frame(width: 6, height: 6)
            Text(syncManager.isPaired ? "Synced" : "Not paired")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.66))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.08)))
    }

    // MARK: Last clip card

    private var lastClip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAST CLIP")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.black.opacity(0.5))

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
                    .foregroundStyle(Color.black.opacity(0.42))
                Text(syncManager.isPaired
                     ? "Waiting for clips…"
                    : "Open Settings to pair your phone")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.black.opacity(0.62))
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
            .foregroundStyle(Color.black.opacity(0.58))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.06)))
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
            PanelButton(title: "Quit Rayclip", systemImage: "power") {
                NSApplication.shared.terminate(nil)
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
                    .fill(hovering ? Color.black.opacity(0.07) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
