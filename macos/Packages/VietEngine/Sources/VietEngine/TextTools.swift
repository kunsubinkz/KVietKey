import Foundation

/// Các phép biến đổi văn bản tiếng Việt thường dùng.
public enum TextTools {
    /// `Đường phố` → `Duong pho`.
    public static func removeDiacritics(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for u in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u {
            case "đ": out.append("d")
            case "Đ": out.append("D")
            // Dấu thanh, mũ, trăng, móc của tiếng Việt; không đụng tới dấu của chữ viết khác.
            case "\u{0300}", "\u{0301}", "\u{0302}", "\u{0303}", "\u{0306}", "\u{0309}", "\u{031B}", "\u{0323}": continue
            default: out.append(u)
            }
        }
        return String(out).precomposedStringWithCanonicalMapping
    }

    /// `Hà Nội, mùa thu!` → `ha-noi-mua-thu`.
    public static func slug(_ text: String) -> String {
        removeDiacritics(text).lowercased()
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
            .joined(separator: "-")
    }

    public static func uppercase(_ text: String) -> String { text.uppercased() }
    public static func lowercase(_ text: String) -> String { text.lowercased() }

    /// Viết hoa chữ đầu mỗi từ, phần còn lại viết thường.
    public static func titleCase(_ text: String) -> String {
        var startOfWord = true
        return String(text.lowercased().flatMap { ch -> String in
            defer { startOfWord = !(ch.isLetter || ch.isNumber || ch == "'" || ch == "’") }
            return startOfWord ? ch.uppercased() : String(ch)
        })
    }

    /// Viết hoa chữ đầu câu, phần còn lại viết thường.
    public static func sentenceCase(_ text: String) -> String {
        var startOfSentence = true
        var afterPunctuation = false
        return String(text.lowercased().flatMap { ch -> String in
            if ch.isLetter || ch.isNumber {
                defer { startOfSentence = false; afterPunctuation = false }
                return startOfSentence ? ch.uppercased() : String(ch)
            }
            // Dấu chấm chỉ kết thúc câu khi có khoảng trắng theo sau (không phải 3.5 hay vnexpress.net).
            if ch.isNewline || (ch.isWhitespace && afterPunctuation) { startOfSentence = true }
            if ".!?…".contains(ch) { afterPunctuation = true } else if !"\"”’')]".contains(ch) { afterPunctuation = false }
            return String(ch)
        })
    }
}
