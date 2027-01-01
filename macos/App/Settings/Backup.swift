import AppKit
import UniformTypeIdentifiers
import VietEngine

/// Sao lưu cài đặt, gõ tắt và quy tắc ứng dụng vào một file JSON, dùng chung được giữa bản macOS và Windows (`Backup.cs`).
enum Backup {
    static let platform = "macos"

    enum Failure: Error { case notABackup }

    /// Gắn với máy này, không bao giờ lấy từ file.
    private static let machineKeys: Set<String> = ["launchAtLogin", "onboardingDone"]
    /// Khác nhau giữa các hệ điều hành (mã phím, bundle ID so với tên exe): bỏ qua khi file đến từ hệ khác.
    private static let platformKeys: Set<String> = ["hotkey", "restoreHotkey", "toolsHotkey", "appRules", "lastAppState", "electronDelayMicros"]

    private static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any] ?? [:]
    }

    static func export(settings: Settings, macros: MacroTable) throws -> Data {
        var s = try object(settings)
        machineKeys.forEach { s.removeValue(forKey: $0) }
        let root: [String: Any] = ["app": "KVietKey", "format": 1, "platform": platform, "settings": s, "macros": macros.entries]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// Ghép nội dung file vào cài đặt hiện tại: khóa không có trong file giữ nguyên, gõ tắt trùng thì lấy theo file.
    static func restore(_ data: Data, settings: Settings, macros: MacroTable) throws -> (settings: Settings, macros: MacroTable) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], root["app"] as? String == "KVietKey",
              let incoming = root["settings"] as? [String: Any] else { throw Failure.notABackup }
        let skipped = root["platform"] as? String == platform ? machineKeys : machineKeys.union(platformKeys)
        let merged = try object(settings).merging(incoming.filter { !skipped.contains($0.key) }) { _, new in new }
        var table = macros
        table.merge(MacroTable(entries: root["macros"] as? [String: String] ?? [:]))
        return (try JSONDecoder().decode(Settings.self, from: JSONSerialization.data(withJSONObject: merged)), table)
    }

    // MARK: Hộp thoại

    static func saveWithPanel(_ prefs: Preferences) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "kvietkey-backup.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try export(settings: prefs.settings, macros: prefs.macros).write(to: url, options: .atomic) } catch {
            alert(tr("Không lưu được file sao lưu", "Could not save the backup"), error.localizedDescription)
        }
    }

    static func restoreWithPanel(_ prefs: Preferences) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url),
              let result = try? restore(data, settings: prefs.settings, macros: prefs.macros) else {
            alert(tr("Không đọc được file", "Could not read the file"),
                  tr("Đây không phải file sao lưu của KVietKey.", "This is not a KVietKey backup."))
            return
        }
        let confirm = NSAlert()
        confirm.messageText = tr("Khôi phục từ “\(url.lastPathComponent)”?", "Restore from “\(url.lastPathComponent)”?")
        confirm.informativeText = tr("Cài đặt hiện tại sẽ được thay bằng cài đặt trong file. Gõ tắt được gộp, mục trùng lấy theo file.",
                                     "Current settings will be replaced by those in the file. Macros are merged, duplicates use the file.")
        confirm.addButton(withTitle: tr("Khôi phục", "Restore"))
        confirm.addButton(withTitle: tr("Hủy", "Cancel"))
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        prefs.settings = result.settings
        prefs.macros = result.macros
    }

    private static func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.runModal()
    }
}
