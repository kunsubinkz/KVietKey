import Carbon.HIToolbox

/// Nguồn nhập (Input Sources) của macOS. Chỉ gọi từ luồng chính.
enum InputSources {
    private static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        TISGetInputSourceProperty(source, key).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
    }

    static var currentName: String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(source, kTISPropertyLocalizedName)
    }

    /// Đang chọn bàn phím tiếng Việt của macOS: nó cũng ghép dấu nên sẽ gõ trùng với KVietKey.
    static var currentIsVietnamese: Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return false }
        return isVietnamese(id: string(source, kTISPropertyInputSourceID) ?? "")
    }

    static func isVietnamese(id: String) -> Bool { id.localizedCaseInsensitiveContains("vietnamese") }
}
