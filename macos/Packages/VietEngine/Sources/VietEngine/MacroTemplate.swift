import Foundation

/// Nội dung gõ tắt có biến (`{ngày}`, `{giờ}`, `{clipboard}`…), nhiều dòng hoặc vị trí con trỏ.
public enum MacroTemplate {
    enum Token { case date, time, weekday, clipboard, cursor, newline }

    /// Tên biến (viết thường), có cả tiếng Việt và tiếng Anh.
    private static let names: [String: Token] = [
        "ngày": .date, "date": .date, "giờ": .time, "time": .time, "thứ": .weekday, "weekday": .weekday,
        "clipboard": .clipboard, "con trỏ": .cursor, "cursor": .cursor, "xuống dòng": .newline, "enter": .newline,
    ]

    /// Cách viết chuẩn của ký tự xuống dòng trong file `.txt` (mỗi mục một dòng).
    static let newlineToken = "{xuống dòng}"

    private enum Piece { case text(String), token(Token) }

    /// Biến không nhận ra được giữ nguyên như chữ thường.
    private static func pieces(_ template: String) -> [Piece] {
        var result: [Piece] = []
        var text = ""
        var rest = Substring(template)
        while let ch = rest.first {
            if ch == "{", let end = rest.firstIndex(of: "}"),
               let token = names[rest[rest.index(after: rest.startIndex)..<end].lowercased().precomposedStringWithCanonicalMapping] {
                if !text.isEmpty { result.append(.text(text)); text = "" }
                result.append(.token(token))
                rest = rest[rest.index(after: end)...]
            } else {
                text.append(ch)
                rest = rest.dropFirst()
            }
        }
        if !text.isEmpty { result.append(.text(text)) }
        return result
    }

    /// Cần xử lý riêng thay vì gõ thẳng ra.
    public static func isTemplate(_ text: String) -> Bool {
        text.contains(where: \.isNewline) || (text.contains("{") && pieces(text).contains { if case .token = $0 { return true } else { return false } })
    }

    public struct Output: Equatable, Sendable {
        /// Văn bản Unicode, xuống dòng bằng `\n`.
        public var text: String
        /// Phần văn bản nằm sau con trỏ; nil nếu không đặt vị trí con trỏ.
        public var afterCursor: String?
    }

    /// `clipboard` chỉ được gọi khi nội dung có dùng tới.
    public static func resolve(_ template: String, now: Date = Date(), timeZone: TimeZone = .current, clipboard: () -> String) -> Output {
        func format(_ pattern: String) -> String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "vi_VN")
            f.timeZone = timeZone
            f.dateFormat = pattern
            return f.string(from: now)
        }
        var text = ""
        var cursor: Int?
        for piece in pieces(template) {
            switch piece {
            case .text(let s): text += s
            case .token(.date): text += format("dd/MM/yyyy")
            case .token(.time): text += format("HH:mm")
            case .token(.weekday): text += format("EEEE")
            case .token(.clipboard): text += clipboard()
            case .token(.newline): text += "\n"
            case .token(.cursor): cursor = text.utf16.count
            }
        }
        let after = cursor.map { String(decoding: Array(text.utf16)[$0...], as: UTF16.self) }
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n") }
        return Output(text: clean(text), afterCursor: after.map(clean))
    }
}
