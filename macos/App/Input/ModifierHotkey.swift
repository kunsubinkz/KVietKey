import Foundation

/// Nhận biết phím tắt chỉ gồm phím bổ trợ (vd. ⌃⇧: nhấn đủ rồi nhả).
/// Không kích hoạt khi tổ hợp chỉ là một phần của thao tác khác: ⌘⇧⌃4, ⌃⇧⇥, ⌃⇧ + click…
struct ModifierHotkey {
    private var armed = false
    /// Đã có phím khác tham gia: bỏ qua cho tới khi nhả hết phím bổ trợ.
    private var blocked = false

    /// Trạng thái phím bổ trợ thay đổi. Trả về `true` nếu phím tắt vừa được nhấn xong.
    mutating func modifiersChanged(to current: UInt64, hotkey: UInt64) -> Bool {
        if current & ~hotkey != 0 {
            armed = false
            blocked = true
            return false
        }
        if current == hotkey {
            armed = !blocked
            return false
        }
        let fire = armed
        armed = false
        if current == 0 { blocked = false }
        return fire
    }

    /// Một phím thường hoặc nút chuột được nhấn trong lúc đang giữ `held`.
    mutating func interrupt(held: UInt64) {
        armed = false
        blocked = held != 0
    }

    mutating func reset() { self = ModifierHotkey() }
}
