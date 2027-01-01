import AppKit
import ApplicationServices
import os

/// Loại ô đang nhận phím, quyết định có phải dọn gợi ý tự hoàn thành trước khi xóa chữ không.
enum FocusKind {
    /// Ô nhập thường (kể cả nội dung trang web).
    case other
    /// Thanh địa chỉ trình duyệt: tự điền phần còn lại và bôi chọn nó.
    case addressBar
    /// Spotlight: cũng tự điền, và nằm đè lên ứng dụng phía trước mà không thay thế nó.
    case launcher
}

/// Tìm hiểu ô đang focus bằng Accessibility trên luồng nền, để lúc xử lý phím chỉ việc đọc kết quả có sẵn.
/// Không có thông báo hệ thống nào báo Spotlight mở, nên hỏi lại sau mỗi thao tác có thể đổi focus (`refresh`).
final class FocusTracker {
    /// Hỏi lại vài lần vì ô mới có thể mất một lúc mới nhận focus.
    static let defaultDelays = [0.06, 0.3, 1.0]
    /// Từ mốc này kết quả được coi là chắc chắn.
    static let settledAfter = 0.3

    /// Gọi trên luồng nền. `kind == nil`: không đọc được. `settled == false`: ô mới có thể chưa kịp nhận focus.
    var onUpdate: ((_ kind: FocusKind?, _ settled: Bool) -> Void)?

    private let delays: [Double]
    private let probe: () -> FocusKind?
    private let queue = DispatchQueue(label: "vn.kvietkey.focus", qos: .userInitiated)
    private let generation = OSAllocatedUnfairLock(initialState: 0)

    init(delays: [Double] = FocusTracker.defaultDelays, probe: @escaping () -> FocusKind? = FocusTracker.focusedKind) {
        self.delays = delays
        self.probe = probe
    }

    /// Gọi được từ mọi luồng, trả về ngay. Lần gọi sau hủy các lượt hỏi còn chờ của lần trước.
    func refresh() {
        guard !delays.isEmpty else { return }
        let mine = generation.withLock { g -> Int in
            g += 1
            return g
        }
        for delay in delays {
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.generation.withLock({ $0 }) == mine else { return }
                let kind = self.probe()
                guard self.generation.withLock({ $0 }) == mine else { return }
                self.onUpdate?(kind, delay >= Self.settledAfter)
            }
        }
    }

    // MARK: Accessibility

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    /// Khung Spotlight đang hiện trên màn hình. Không hỏi qua Accessibility, vì khung này không phải lúc nào cũng được báo là
    /// ô đang focus: hệ thống có khi vẫn trả về ô của ứng dụng nằm phía sau.
    static func isSpotlightOnScreen() -> Bool {
        let pids = Set(AppCompat.spotlight.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }.map(\.processIdentifier))
        guard !pids.isEmpty,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        return windows.contains { isSpotlightPanel($0, pids: pids) }
    }

    /// Khung nổi trên các cửa sổ thường (layer > 0) và đủ rộng; cửa sổ trò chuyện của Siri hay biểu tượng nhỏ thì không tính.
    static func isSpotlightPanel(_ window: [String: Any], pids: Set<pid_t>) -> Bool {
        guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
              let layer = window[kCGWindowLayer as String] as? Int, layer > 0,
              (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
              let dict = window[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: dict) else { return false }
        return bounds.width >= 400 && bounds.height >= 40
    }

    /// nil nếu không đọc được.
    static func focusedKind() -> FocusKind? {
        if isSpotlightOnScreen() { return .launcher }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        // Một số trình duyệt không trả lời câu hỏi cấp hệ thống nhưng trả lời khi hỏi thẳng ứng dụng.
        guard let focused = element(attribute(system, kAXFocusedUIElementAttribute))
                ?? element(attribute(system, kAXFocusedApplicationAttribute)).flatMap({ element(attribute($0, kAXFocusedUIElementAttribute)) })
        else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(focused, &pid) == .success,
              let app = NSRunningApplication(processIdentifier: pid), let id = app.bundleIdentifier else { return nil }
        if AppCompat.spotlight.contains(id) { return .launcher }
        guard AppCompat.detectKind(of: id, at: app.bundleURL) == .browser else { return .other }

        var roles: [String] = []
        var node: AXUIElement? = focused
        while let n = node, roles.count < 16, let role = attribute(n, kAXRoleAttribute) as? String {
            roles.append(role)
            // Đa số trường hợp dừng ngay ở bước đầu: không phải ô một dòng, hoặc đang ở trong trang web.
            if let kind = browserKind(rolesFromFocused: roles) { return kind }
            node = element(attribute(n, kAXParentAttribute))
        }
        return .other
    }

    /// Xếp loại ô trong trình duyệt từ vai trò của nó và các phần tử cha. nil: chưa đủ dữ kiện, cần đi tiếp lên cha.
    static func browserKind(rolesFromFocused roles: [String]) -> FocusKind? {
        guard let first = roles.first else { return nil }
        guard [kAXTextFieldRole, kAXComboBoxRole].contains(first) else { return .other }
        switch roles.last! {
        case "AXWebArea": return .other
        case kAXToolbarRole, kAXWindowRole: return .addressBar
        default: return nil
        }
    }
}
