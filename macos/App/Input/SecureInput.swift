import AppKit
import Carbon.HIToolbox

/// Chế độ nhập bảo mật của macOS: khi bật (ô mật khẩu…), hệ thống không chuyển phím cho bộ gõ.
enum SecureInput {
    static var isOn: Bool { IsSecureEventInputEnabled() }

    /// Ứng dụng macOS gắn với chế độ này. Có khi là ứng dụng mẹ của tiến trình thật sự bật nó, nên chỉ dùng làm gợi ý.
    static var likelyHolder: String? {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard let pid = session?["kCGSSessionSecureInputPID"] as? Int else { return nil }
        return NSRunningApplication(processIdentifier: pid_t(pid))?.localizedName
    }
}
