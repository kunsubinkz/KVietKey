import AppKit
import ApplicationServices
import VietEngine

/// Bảng nhỏ hiện gần con trỏ rồi tự ẩn: chế độ V/E vừa chuyển, hoặc thông báo ngắn. Chỉ dùng trên luồng chính.
final class ToggleHUD {
    private var panel: NSPanel?
    private var generation = 0

    func show(vietnamese: Bool) {
        show(letter: vietnamese ? "V" : "E", text: vietnamese ? "Tiếng Việt" : "English", active: vietnamese)
    }

    func show(message: String) { show(letter: "✓", text: message, active: true) }

    private func show(letter: String, text: String, active: Bool) {
        generation += 1
        let mine = generation
        // Hỏi vị trí con trỏ có thể phải chờ ứng dụng đang gõ: làm ở luồng nền.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let caret = CaretLocator.caretRect()
            DispatchQueue.main.async {
                guard let self, self.generation == mine else { return }
                self.present(Self.view(letter: letter, text: text, active: active), near: caret)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                    guard let self, self.generation == mine else { return }
                    self.hide()
                }
            }
        }
    }

    static func view(letter: String, text: String, active: Bool) -> NSView {
        let badge = NSTextField(labelWithString: letter)
        badge.font = .systemFont(ofSize: 13, weight: .bold)
        badge.textColor = .white
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        let stack = NSStackView(views: [badge, label])
        stack.spacing = 7
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 11, bottom: 6, right: 12)
        stack.wantsLayer = true
        stack.layer?.cornerRadius = 9
        stack.layer?.backgroundColor = (active ? NSColor(red: 0x1F / 255, green: 0x5B / 255, blue: 1, alpha: 0.96)
                                               : NSColor(white: 0.22, alpha: 0.96)).cgColor
        stack.setFrameSize(stack.fittingSize)
        return stack
    }

    private func present(_ view: NSView, near caret: NSRect?) {
        let panel = self.panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .popUpMenu
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            self.panel = p
            return p
        }()
        panel.contentView = view
        panel.setContentSize(view.frame.size)
        let mouse = NSEvent.mouseLocation
        let anchor = caret ?? NSRect(x: mouse.x + 12, y: mouse.y - 12, width: 0, height: 0)
        panel.setFrameOrigin(Self.origin(size: view.frame.size, anchor: anchor, screens: NSScreen.screens.map(\.visibleFrame)))
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    /// Ngay dưới con trỏ; nếu không đủ chỗ thì lên trên, và luôn nằm trọn trong màn hình chứa con trỏ.
    static func origin(size: NSSize, anchor: NSRect, screens: [NSRect]) -> NSPoint {
        let screen = screens.first { $0.insetBy(dx: -1, dy: -1).contains(NSPoint(x: anchor.minX, y: anchor.midY)) } ?? screens.first ?? .zero
        var p = NSPoint(x: anchor.minX, y: anchor.minY - size.height - 6)
        if p.y < screen.minY { p.y = anchor.maxY + 6 }
        p.x = min(max(p.x, screen.minX + 4), screen.maxX - size.width - 4)
        p.y = min(max(p.y, screen.minY + 4), screen.maxY - size.height - 4)
        return p
    }

    private func hide() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel?.animator().alphaValue = 0
        } completionHandler: { [weak self, generation] in
            guard let self, self.generation == generation else { return }
            self.panel?.orderOut(nil)
        }
    }
}

/// Vị trí con trỏ nhập liệu trong ứng dụng đang dùng.
enum CaretLocator {
    /// Tọa độ AppKit (gốc dưới trái). nil nếu ứng dụng không cho biết. Có thể phải chờ, không gọi trên luồng chính hay luồng của tap.
    static func caretRect() -> NSRect? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.1)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        var range: CFTypeRef?
        var bounds: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range,
              AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect) else { return nil }
        return toAppKit(rect, mainHeight: CGDisplayBounds(CGMainDisplayID()).height)
    }

    /// Nhiều ứng dụng trả về khung rỗng ở góc màn hình khi không biết vị trí: coi như không có.
    static func toAppKit(_ rect: CGRect, mainHeight: CGFloat) -> NSRect? {
        guard rect.height > 0, rect.height < 400, rect.origin != .zero else { return nil }
        return NSRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
