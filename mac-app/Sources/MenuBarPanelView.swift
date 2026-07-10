import SwiftUI
import AppKit

/// The popover panel shown when the menu bar icon is clicked.
struct MenuBarPanelView: View {
    @ObservedObject var syncManager: SyncManager

    @State private var searchText = ""
    @State private var showClearHistoryConfirmation = false

    private var filteredHistory: [ClipboardHistoryItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return syncManager.clipboardHistory }
        return syncManager.clipboardHistory.filter {
            $0.text.localizedCaseInsensitiveContains(query) ||
            $0.deviceName.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            searchBar

            if syncManager.pendingImageDeviceName != nil {
                pendingImage
            }

            historyList
        }
        .frame(width: 430, height: 540)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.rayClipAppBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.black.opacity(0.12), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .tint(Color.black)
        .foregroundStyle(Color.black)
        .alert("Clear clipboard history?", isPresented: $showClearHistoryConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear All", role: .destructive) {
                syncManager.clearClipboardHistory()
                searchText = ""
            }
        } message: {
            Text("This will permanently remove every saved clipboard item from Rayclip on this Mac.")
        }
    }

    // MARK: Header

    private var topBar: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Rayclip")
                    .font(.system(size: 22, weight: .bold))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Circle()
                        .fill(syncManager.isPaired ? Color.green : Color.black.opacity(0.38))
                        .frame(width: 7, height: 7)
                    Text(syncManager.isPaired ? "Synced with \(peerName)" : "Open Settings to pair your phone")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                PanelIconButton(
                    systemImage: "trash",
                    title: "Clear all clipboard history",
                    tint: Color.red,
                    isDestructive: true,
                    isEnabled: !syncManager.clipboardHistory.isEmpty
                ) {
                    showClearHistoryConfirmation = true
                }
                PanelIconButton(systemImage: "slider.horizontal.3", title: "Settings") {
                    openSettingsWindow()
                }
                PanelIconButton(systemImage: "power", title: "Quit Rayclip") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private var peerName: String {
        syncManager.peerDeviceName.isEmpty ? "your phone" : syncManager.peerDeviceName
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.black.opacity(0.56))
                .frame(width: 20)

            TextField("Search", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 17))
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.52))
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }

    // MARK: Pending screenshot

    private var pendingImage: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "photo.badge.arrow.down")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.orange)
                    .frame(width: 34)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Screenshot from \(syncManager.pendingImageDeviceName ?? "phone")")
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                    Text(syncManager.fetchingImage ? "Working..." : "Copy it, or save to Downloads")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.black.opacity(0.58))
                }

                Spacer()

                if syncManager.fetchingImage {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            HStack(spacing: 10) {
                Button {
                    syncManager.fetchPendingImage()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    syncManager.downloadPendingImage()
                } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.regular)
            .disabled(syncManager.fetchingImage)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }

    // MARK: History

    private var historyList: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(Color.black.opacity(0.08))

            if syncManager.clipboardHistory.isEmpty {
                emptyState(title: "No clipboard history yet",
                           subtitle: syncManager.isPaired ? "Copied text will appear here." : "Pair your phone to start syncing clips.")
            } else if filteredHistory.isEmpty {
                emptyState(title: "No matching clips",
                           subtitle: "Try a different search.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredHistory) { item in
                            ClipboardHistoryRow(item: item) {
                                syncManager.copyHistoryItem(item)
                            } deleteAction: {
                                syncManager.deleteHistoryItem(item)
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyState(title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "clipboard")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Color.black.opacity(0.36))
            Text(title)
                .font(.system(size: 15, weight: .bold))
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(Color.black.opacity(0.56))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }

    // MARK: Actions logic

    private func openSettingsWindow() {
        DispatchQueue.main.async {
            AppDelegate.shared?.showSettings()
        }
    }
}

private struct ClipboardHistoryRow: View {
    let item: ClipboardHistoryItem
    let copyAction: () -> Void
    let deleteAction: () -> Void

    @State private var hovering = false
    @State private var deleteHovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: deleteAction) {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(deleteHovering ? Color.red : Color.black.opacity(0.48))
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(deleteHovering ? Color.red.opacity(0.1) : Color.black.opacity(0.055))
                    )
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help("Delete")
            .onHover { deleteHovering = $0 }

            Button(action: copyAction) {
                HStack(spacing: 8) {
                    deviceIcon

                    Text(item.text)
                        .font(.system(size: 14, weight: .regular))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(item.deviceName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.54))
                            .lineLimit(1)
                        Text(item.createdAt, format: .relative(presentation: .numeric))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.black.opacity(0.38))
                            .lineLimit(1)
                    }
                    .frame(width: 92, alignment: .trailing)
                }
                .padding(.leading, 0)
                .padding(.trailing, 10)
                .padding(.vertical, 8)
                .frame(minHeight: 54)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help("Copy to clipboard")
            .onHover { hovering = $0 }
        }
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(hovering ? Color.white.opacity(0.82) : Color.white.opacity(0.58))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.black.opacity(hovering ? 0.1 : 0.05), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var deviceIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.055))
            if item.source == .android {
                RayClipPhoneGlyph(size: 20, color: Color.black.opacity(0.54))
            } else {
                Image(systemName: "macbook")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.54))
            }
        }
        .frame(width: 36, height: 36)
    }
}

private struct PanelIconButton: View {
    let systemImage: String
    let title: String
    var tint: Color = Color.black.opacity(0.66)
    var isDestructive = false
    var isEnabled = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isEnabled ? tint : Color.black.opacity(0.22))
                .frame(width: 34, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(buttonBackground)
                )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!isEnabled)
        .help(title)
        .onHover { hovering = isEnabled && $0 }
    }

    private var buttonBackground: Color {
        guard isEnabled else { return Color.black.opacity(0.035) }
        if isDestructive {
            return hovering ? Color.red.opacity(0.14) : Color.red.opacity(0.07)
        }
        return hovering ? Color.black.opacity(0.1) : Color.black.opacity(0.04)
    }
}
