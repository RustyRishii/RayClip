import Foundation
import AppKit

/// One file in the Downloads list, prepared for display.
struct DownloadItem: Identifiable, Equatable {
    let id: String        // absolute path (stable per file)
    let url: URL
    let name: String
    let sizeText: String  // "2.4 MB"
    let timeAgoText: String // "1 min ago"
    let badge: String     // "PDF", "IMG", …
}

/// Reads the user's Downloads folder for the notch's Downloads screen.
///
/// macOS guards `~/Downloads` behind TCC. Rather than trip an automatic prompt
/// at launch, Rayclip asks explicitly: the Downloads screen shows an "Allow
/// access" button that opens an `NSOpenPanel` pointed at Downloads. Picking the
/// folder grants access; we persist that grant as a security-scoped bookmark so
/// it survives relaunches.
final class DownloadsManager: ObservableObject {
    static let shared = DownloadsManager()

    @Published private(set) var hasAccess = false
    @Published private(set) var items: [DownloadItem] = []
    @Published private(set) var showLatestInNotch = DownloadsManager.loadShowLatestInNotch()

    private let bookmarkKey = "downloadsFolderBookmark"
    private let showLatestInNotchKey = "rayclip.downloads.show-latest-in-notch"
    private var scopedURL: URL?

    init() {
        restoreBookmark()
        refresh()
    }

    // MARK: - Access

    /// Prompt the user to grant access to their Downloads folder.
    func requestAccess() {
        guard showLatestInNotch else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Allow Access"
        panel.message = "Choose your Downloads folder so Rayclip can show your latest files."
        panel.directoryURL = defaultDownloadsURL
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saveBookmark(for: url)
        scopedURL = url
        refresh()
    }

    func setShowLatestInNotch(_ enabled: Bool) {
        guard showLatestInNotch != enabled else { return }
        showLatestInNotch = enabled
        UserDefaults.standard.set(enabled, forKey: showLatestInNotchKey)
        if enabled {
            refresh()
        } else {
            items = []
        }
    }

    private var defaultDownloadsURL: URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    private func saveBookmark(for url: URL) {
        guard let data = try? url.bookmarkData(options: .withSecurityScope,
                                               includingResourceValuesForKeys: nil,
                                               relativeTo: nil) else { return }
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return }
        scopedURL = url
        if stale { saveBookmark(for: url) } // re-mint silently
    }

    // MARK: - Listing

    /// Re-read the latest 5 files. Cheap enough to run on the main thread.
    func refresh() {
        guard showLatestInNotch else {
            items = []
            hasAccess = scopedURL != nil
            return
        }
        guard let dir = scopedURL else { hasAccess = false; items = []; return }

        let didScope = dir.startAccessingSecurityScopedResource()
        defer { if didScope { dir.stopAccessingSecurityScopedResource() } }

        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            hasAccess = false; items = []; return
        }
        hasAccess = true

        let latest = contents
            .compactMap { url -> (URL, Date, Int)? in
                guard let v = try? url.resourceValues(forKeys: Set(keys)),
                      v.isRegularFile == true,
                      let date = v.contentModificationDate else { return nil }
                // Skip Safari/Chrome in-progress download stubs.
                if url.pathExtension == "download" || url.pathExtension == "crdownload" { return nil }
                return (url, date, v.fileSize ?? 0)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(5)

        items = latest.map { (url, date, size) in
            DownloadItem(id: url.path, url: url, name: url.lastPathComponent,
                         sizeText: Self.sizeText(size),
                         timeAgoText: Self.timeAgo(date),
                         badge: Self.badge(forExtension: url.pathExtension))
        }
    }

    // MARK: - Formatting

    private static func sizeText(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024
        if kb < 1024 { return String(format: "%.0f KB", kb) }
        let mb = kb / 1024
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        return String(format: "%.2f GB", mb / 1024)
    }

    private static func timeAgo(_ date: Date) -> String {
        let secs = Date().timeIntervalSince(date)
        if secs < 60 { return "just now" }
        if secs < 3600 { return "\(Int(secs / 60)) min ago" }
        if secs < 86_400 { return "\(Int(secs / 3600)) hr ago" }
        let days = Int(secs / 86_400)
        if days == 1 { return "yesterday" }
        if days < 7 { return "\(days) days ago" }
        let fmt = DateFormatter()
        fmt.dateFormat = "d MMM"
        return fmt.string(from: date)
    }

    private static func badge(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "pdf": return "PDF"
        case "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp": return "IMG"
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2": return "ZIP"
        case "dmg", "pkg", "iso": return "DMG"
        case "txt", "md", "rtf", "log": return "TXT"
        case "doc", "docx", "pages": return "DOC"
        case "xls", "xlsx", "csv", "numbers": return "XLS"
        case "ppt", "pptx", "key": return "PPT"
        case "mp4", "mov", "avi", "mkv", "webm", "m4v": return "VID"
        case "mp3", "wav", "aac", "flac", "m4a", "ogg": return "AUD"
        case "app": return "APP"
        case "": return "FILE"
        default: return String(ext.uppercased().prefix(3))
        }
    }

    private static func loadShowLatestInNotch() -> Bool {
        let key = "rayclip.downloads.show-latest-in-notch"
        guard UserDefaults.standard.object(forKey: key) != nil else { return false }
        return UserDefaults.standard.bool(forKey: key)
    }
}
