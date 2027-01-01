import Foundation
import CoreGraphics

/// Nơi nhận kết quả của bộ gõ (tách riêng để kiểm thử `InputController` mà không gửi phím thật).
protocol KeySender: AnyObject {
    func send(backspaces: Int, text: String, proxy: CGEventTapProxy?, options: EventSender.Options)
    func repost(_ original: CGEvent, proxy: CGEventTapProxy?)
    /// Nhấn một phím `count` lần.
    func press(_ key: Int, flags: CGEventFlags, count: Int, proxy: CGEventTapProxy?)
}

/// Gửi phím tổng hợp (Backspace + chuỗi Unicode) vào luồng sự kiện.
final class EventSender: KeySender {
    /// Gắn vào mọi sự kiện do KVietKey tạo ra để bỏ qua khi bị bắt lại.
    static let magic: Int64 = 0x4B56_4B31
    /// Mã phím cho sự kiện mang chuỗi Unicode. Phải là phím có thật (TextEdit bỏ qua mã không tồn tại) nhưng:
    /// - không có bảng dấu PressAndHold (a, e, o, u, i, y, c, n, s, l, z… có), và
    /// - không đang bị người dùng giữ. Khi gõ nhanh người dùng thường còn giữ phím trước (vd. còn giữ `a` lúc bấm `f`);
    ///   nếu gửi bằng mã của phím đang giữ, macOS coi là lặp phím và bỏ đi → "laf" chỉ còn "l".
    /// Các phím dấu Telex (j f x r) xếp cuối vì chúng hay vừa được bấm ngay trước lúc gửi.
    static let unicodeKeyCandidates: [CGKeyCode] = [40, 4, 5, 11, 46, 35, 17, 9, 38, 3, 7, 15]  // k h g b m p t v j f x r

    /// Ký tự tạm để dọn gợi ý tự hoàn thành: khoảng trắng hẹp không ngắt, không trình duyệt nào gợi ý tiếp sau nó.
    static let suggestionDismisser = "\u{202F}"

    /// `held`: phím còn đang giữ tính theo luồng sự kiện. Trạng thái phần cứng đi trước luồng sự kiện khi máy trễ
    /// (phím đã nhả nhưng ứng dụng chưa nhận được keyUp), nên phải tránh cả hai.
    static func freeUnicodeKeyCode(held: Set<Int>, isDown: (CGKeyCode) -> Bool = { CGEventSource.keyState(.hidSystemState, key: $0) }) -> CGKeyCode {
        unicodeKeyCandidates.first { !held.contains(Int($0)) && !isDown($0) }
            ?? unicodeKeyCandidates.first { !held.contains(Int($0)) } ?? unicodeKeyCandidates[0]
    }

    private let source = CGEventSource(stateID: .privateState)
    private let postEvent: (CGEvent, CGEventTapProxy?) -> Void

    /// `postEvent` chỉ thay khi kiểm thử.
    init(postEvent: @escaping (CGEvent, CGEventTapProxy?) -> Void = EventSender.postToSystem) {
        self.postEvent = postEvent
    }

    /// Cách dọn phần gợi ý đang bôi chọn. Cả hai cách đều không cần hỏi ứng dụng xem có gợi ý hay không.
    enum SuggestionHandling {
        case none
        /// Gõ một ký tự tạm đè lên rồi xóa thêm một lần: đúng ở mọi vị trí con trỏ, miễn là ô không gợi ý tiếp sau khoảng trắng.
        case overwrite
        /// Xóa xuôi một lần. Cho Spotlight, nơi gợi ý hiện lại sau mọi ký tự gõ thêm (nhưng không hiện sau khi xóa).
        /// Chỉ dùng khi con trỏ ở cuối, nếu không sẽ xóa mất chữ bên phải.
        case deleteForward
    }

    struct Options {
        /// Độ trễ (µs) giữa các bước gửi, cho ứng dụng xử lý sự kiện chậm (Electron).
        var delayMicros = 0
        /// Ô đang gõ có thể tự điền phần còn lại và bôi chọn nó: phải dọn trước khi gửi Backspace.
        var suggestion = SuggestionHandling.none
        /// Phím người dùng còn đang giữ.
        var heldKeys: Set<Int> = []
    }

    func send(backspaces: Int, text: String, proxy: CGEventTapProxy?, options: Options) {
        var backspaces = backspaces
        // Hệ thống tắt tap nếu xử lý một phím quá lâu: nội dung dài thì chỉ nghỉ trong giới hạn này rồi gửi liền.
        var pauseBudget = 200_000
        func pause() {
            guard options.delayMicros > 0, pauseBudget > 0 else { return }
            pauseBudget -= options.delayMicros
            usleep(UInt32(options.delayMicros))
        }
        if backspaces > 0, options.suggestion == .deleteForward {
            key(KeyCode.forwardDelete, proxy: proxy)
        } else if backspaces > 0, options.suggestion == .overwrite {
            // Nếu có phần đang bôi chọn, ký tự tạm thay thế nó; nếu không thì chỉ chèn thêm. Cả hai trường hợp đều chỉ cần
            // xóa thêm một lần, nên không phải hỏi ứng dụng xem có gợi ý hay không.
            unicode(Self.suggestionDismisser, held: options.heldKeys, proxy: proxy)
            backspaces += 1
        }
        for _ in 0..<backspaces {
            key(KeyCode.delete, proxy: proxy)
            pause()
        }
        if backspaces > 0 { pause() }
        for chunk in Self.chunks(of: text) {
            unicode(chunk, held: options.heldKeys, proxy: proxy)
            pause()
        }
    }

    /// Phát lại một phím gốc (sau phần thay thế) với đúng mã phím và cờ bổ trợ.
    func repost(_ original: CGEvent, proxy: CGEventTapProxy?) {
        guard let copy = original.copy() else { return }
        copy.setIntegerValueField(.eventSourceUserData, value: Self.magic)
        postEvent(copy, proxy)
    }

    func press(_ key: Int, flags: CGEventFlags, count: Int, proxy: CGEventTapProxy?) {
        for _ in 0..<count { self.key(key, flags: flags, proxy: proxy) }
    }

    private func key(_ code: Int, flags: CGEventFlags = [], proxy: CGEventTapProxy?) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down) else { continue }
            e.flags = flags
            e.setIntegerValueField(.eventSourceUserData, value: Self.magic)
            postEvent(e, proxy)
        }
    }

    private func unicode(_ string: String, held: Set<Int>, proxy: CGEventTapProxy?) {
        let units = Array(string.utf16)
        let keyCode = Self.freeUnicodeKeyCode(held: held)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else { continue }
            e.flags = []
            e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            e.setIntegerValueField(.eventSourceUserData, value: Self.magic)
            postEvent(e, proxy)
        }
    }

    static func postToSystem(_ event: CGEvent, proxy: CGEventTapProxy?) {
        if let proxy {
            event.tapPostEvent(proxy)
        } else {
            event.post(tap: .cgSessionEventTap)
        }
    }

    /// Mỗi sự kiện bàn phím chỉ mang được tối đa 20 đơn vị UTF-16.
    static func chunks(of text: String, maxUnits: Int = 16) -> [String] {
        var result: [String] = []
        var current = ""
        var count = 0
        for ch in text {
            let n = String(ch).utf16.count
            if count + n > maxUnits, !current.isEmpty {
                result.append(current)
                current = ""
                count = 0
            }
            current.append(ch)
            count += n
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}
