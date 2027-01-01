import AppKit
import os
import VietEngine

/// Công cụ xử lý văn bản đã copy: bỏ dấu, slug, đổi hoa/thường, chuyển mã.
enum ClipboardTools {
    static var tools: [(title: String, apply: (String) -> String)] {
        [
            (tr("Bỏ dấu tiếng Việt", "Remove Vietnamese accents"), TextTools.removeDiacritics),
            (tr("Tạo slug (ha-noi-mua-thu)", "Make slug (ha-noi-mua-thu)"), TextTools.slug),
            (tr("CHỮ HOA", "UPPERCASE"), TextTools.uppercase),
            (tr("chữ thường", "lowercase"), TextTools.lowercase),
            (tr("Hoa Đầu Mỗi Từ", "Title Case"), TextTools.titleCase),
            (tr("Hoa đầu câu", "Sentence case"), TextTools.sentenceCase),
        ]
    }

    /// Biến đổi văn bản trong clipboard. `false` nếu clipboard không có văn bản.
    @discardableResult
    static func run(_ apply: (String) -> String, on board: NSPasteboard = .general) -> Bool {
        guard let text = board.string(forType: .string), !text.isEmpty else { return false }
        board.clearContents()
        return board.setString(apply(text), forType: .string)
    }

    /// Đọc văn bản clipboard cho gõ tắt. Ứng dụng nguồn có thể trả lời chậm nên chỉ chờ tối đa `timeout`, và cắt bớt nếu quá dài.
    static func text(timeout: TimeInterval = 0.15, limit: Int = 5000) -> String {
        let box = OSAllocatedUnfairLock(initialState: "")
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInteractive).async {
            let s = NSPasteboard.general.string(forType: .string) ?? ""
            box.withLock { $0 = s }
            done.signal()
        }
        guard done.wait(timeout: .now() + timeout) == .success else { return "" }
        return String(box.withLock { $0 }.prefix(limit))
    }

    /// `done` được gọi sau khi chọn một mục, với kết quả thành công hay không.
    static func addItems(to menu: NSMenu, target: MenuTarget, done: @escaping (Bool) -> Void) {
        for tool in tools { menu.addItem(target.item(tool.title) { done(run(tool.apply)) }) }
        menu.addItem(.separator())
        let convert = NSMenuItem(title: tr("Chuyển mã", "Convert charset"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for c in ClipboardConverter.conversions { sub.addItem(target.item(c.title) { done(ClipboardConverter.convert(c)) }) }
        convert.submenu = sub
        menu.addItem(convert)
    }

    /// Mở menu công cụ tại vị trí chuột (phím tắt).
    static func popUp(done: @escaping (Bool) -> Void) {
        let target = MenuTarget()
        let menu = NSMenu(title: tr("Văn bản đã copy", "Copied text"))
        let header = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        addItems(to: menu, target: target, done: done)
        withExtendedLifetime(target) { _ = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
    }
}
