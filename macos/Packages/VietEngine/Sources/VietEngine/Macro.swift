import Foundation

/// Bảng gõ tắt: `viết_tắt` → `nội dung`.
public struct MacroTable: Codable, Equatable, Sendable {
    public var entries: [String: String] = [:]

    public init(entries: [String: String] = [:]) {
        self.entries = entries
    }

    public var isEmpty: Bool { entries.isEmpty }

    /// Tìm nội dung mở rộng cho `typed` (chuỗi phím đã gõ).
    /// Khi `keepCase` bật: `VN` → toàn bộ hoa, `Vn` → viết hoa chữ đầu.
    public func expand(_ typed: String, keepCase: Bool) -> String? {
        if let exact = entries[typed] { return exact }
        guard keepCase else { return nil }
        let lower = typed.lowercased()
        guard let value = entries[lower] else { return nil }
        let letters = typed.filter { $0.isLetter }
        if letters.count >= 2, letters.allSatisfy({ $0.isUppercase }) { return value.uppercased() }
        if let first = typed.first, first.isUppercase {
            return value.prefix(1).uppercased() + value.dropFirst()
        }
        return value
    }

    // MARK: Import / Export (.txt, mỗi dòng `viết_tắt:nội dung`)
    // Cùng dạng với file của UniKey, EVKey, OpenKey (có thêm một dòng đầu `;… ***version=1 ***`).

    /// Đọc file gõ tắt của KVietKey hoặc bộ gõ khác: UTF-8 (có hoặc không BOM) hay UTF-16.
    public static func parse(data: Data) -> MacroTable? {
        let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard let text = String(data: data, encoding: isUTF16 ? .utf16 : .utf8) else { return nil }
        return parse(text: text)
    }

    public static func parse(text: String) -> MacroTable {
        var table = MacroTable()
        for line in text.replacingOccurrences(of: "\u{FEFF}", with: "").split(whereSeparator: \.isNewline) {
            if line.hasPrefix(";"), line.contains("***") { continue }
            guard let idx = line.firstIndex(of: ":") else { continue }
            let key = line[..<idx].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty, !value.isEmpty { table.entries[key] = value.replacingOccurrences(of: MacroTemplate.newlineToken, with: "\n") }
        }
        return table
    }

    public func exportText() -> String {
        entries.keys.sorted().map { key in
            let value = entries[key]!.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: MacroTemplate.newlineToken)
            return "\(key):\(value)"
        }.joined(separator: "\n") + "\n"
    }

    public mutating func merge(_ other: MacroTable) {
        entries.merge(other.entries) { _, new in new }
    }

    // MARK: Lưu trữ JSON

    public static func load(from url: URL) -> MacroTable {
        guard let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode(MacroTable.self, from: data) else { return MacroTable() }
        return table
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
