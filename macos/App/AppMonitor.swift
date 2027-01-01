import AppKit

/// Theo dõi ứng dụng đang hoạt động phía trước.
final class AppMonitor {
    private(set) var frontmostBundleID: String?
    private(set) var frontmostName: String?
    private(set) var frontmostKind: AppKind = .native
    var onChange: ((String?) -> Void)?

    init() {
        if let front = NSWorkspace.shared.frontmostApplication { setFrontmost(front) }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(activated(_:)),
                           name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(spaceChanged),
                           name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    /// Không theo dõi hệ thống, chỉ dùng khi kiểm thử cùng `simulateActivation`.
    init(simulating bundleID: String?) { frontmostBundleID = bundleID }

    func simulateActivation(_ bundleID: String?, kind: AppKind = .native) {
        frontmostBundleID = bundleID
        frontmostKind = kind
        onChange?(bundleID)
    }

    private func setFrontmost(_ app: NSRunningApplication) {
        frontmostBundleID = app.bundleIdentifier
        frontmostName = app.localizedName
        frontmostKind = app.bundleIdentifier.map { AppCompat.kind(of: $0, at: app.bundleURL) } ?? .native
    }

    @objc private func activated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        setFrontmost(app)
        onChange?(frontmostBundleID)
    }

    @objc private func spaceChanged() {
        onChange?(frontmostBundleID)
    }

    /// Cửa sổ phía trước của ứng dụng đang active phủ kín một màn hình (full-screen/game).
    static func isFrontmostAppFullscreen() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let pid = app.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let screens = NSScreen.screens.map { $0.frame.size }
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            if screens.contains(where: { abs($0.width - bounds.width) < 1 && abs($0.height - bounds.height) < 1 })
                && bounds.origin.y <= 0.5 {
                return true
            }
        }
        return false
    }
}

/// Loại ứng dụng, quyết định cách gửi phím.
enum AppKind { case native, browser, electron }

/// Hồ sơ tương thích: nhận diện theo cấu trúc gói ứng dụng, danh sách bundle ID chỉ dùng cho ngoại lệ.
enum AppCompat {
    /// Ứng dụng vẽ khung Spotlight. Từ macOS 27 khung này thuộc về Siri (`Siri AI.app`), không còn là Spotlight.app.
    static let spotlight: Set<String> = ["com.apple.Spotlight", "com.apple.campo"]

    private static var cache: [String: AppKind] = [:]

    /// Có nhớ kết quả, chỉ gọi từ luồng chính.
    static func kind(of bundleID: String, at url: URL?) -> AppKind {
        if let known = cache[bundleID] { return known }
        let kind = detectKind(of: bundleID, at: url)
        cache[bundleID] = kind
        return kind
    }

    static func detectKind(of bundleID: String, at url: URL?) -> AppKind {
        if browsers.contains(bundleID) { return .browser }
        if electron.contains(bundleID) { return .electron }
        guard let url else { return .native }
        if FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) {
            return .electron
        }
        // Trình duyệt là ứng dụng đăng ký mở liên kết https (Cốc Cốc, Zen, Opera GX…).
        let types = Bundle(url: url)?.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return schemes.contains { $0.lowercased() == "https" } ? .browser : .native
    }

    static let browsers: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium",
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.microsoft.edgemac",
        "org.mozilla.firefox", "company.thebrowser.Browser", "com.brave.Browser",
        "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
    ]

    /// Gồm cả ứng dụng không phải Electron nhưng cũng xử lý phím chậm (Teams dùng WebView).
    static let electron: Set<String> = [
        "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.microsoft.VSCode",
        "com.microsoft.VSCodeInsiders", "notion.id", "com.facebook.archon", "com.todesktop.230313mzl4w4u92",
        "com.microsoft.teams2", "com.figma.Desktop",
    ]

    /// Terminal và trình soạn mã: thường hợp với chế độ tiếng Anh hơn.
    static let developerTools: [String] = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "com.termius-dmg.mac",
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.apple.dt.Xcode", "dev.zed.Zed", "com.sublimetext.4",
        "com.jetbrains.intellij", "com.jetbrains.pycharm", "com.jetbrains.WebStorm", "com.google.android.studio",
    ]

    /// Các bộ gõ khác dễ xung đột khi chạy cùng lúc.
    static let conflictingInputApps = ["EVKey", "OpenKey", "GoTiengViet", "UniKey", "Unikey", "GõKey", "Gõ Nhanh"]
}
