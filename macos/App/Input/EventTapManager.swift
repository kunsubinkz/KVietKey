import Foundation
import CoreGraphics
import os

/// Quản lý CGEventTap: bắt phím/chuột, tự bật lại khi hệ thống vô hiệu hóa tap.
///
/// Tap chạy trên một luồng riêng ưu tiên cao, nên giao diện, lưu cài đặt hay hộp thoại trên luồng chính không làm phím phải chờ.
/// `start`, `stop`, `repairIfNeeded` gọi từ luồng chính; `handler` và `onDisabled` được gọi trên luồng của tap.
final class EventTapManager {
    typealias Handler = (CGEventTapProxy, CGEventType, CGEvent) -> Unmanaged<CGEvent>?

    var handler: Handler?
    /// Hệ thống vừa tắt tap (`true`: do xử lý quá hạn). Tap đã được bật lại; có thể đã lọt mất vài phím.
    var onDisabled: ((Bool) -> Void)?

    /// Một lần bắt phím: cổng sự kiện và luồng chạy nó.
    private final class Session {
        let port: CFMachPort
        private let source: CFRunLoopSource
        private var runLoop: CFRunLoop?
        private let finished = DispatchSemaphore(value: 0)

        init(port: CFMachPort) {
            self.port = port
            source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        }

        func run() {
            let ready = DispatchSemaphore(value: 0)
            let thread = Thread { [self] in
                runLoop = CFRunLoopGetCurrent()
                CFRunLoopAddSource(runLoop, source, .commonModes)
                CGEvent.tapEnable(tap: port, enable: true)
                ready.signal()
                CFRunLoopRun()
                finished.signal()
            }
            thread.name = "vn.kvietkey.tap"
            thread.qualityOfService = .userInteractive
            thread.start()
            ready.wait()
        }

        /// Dừng và chờ lần xử lý phím đang dở (nếu có) kết thúc.
        func end() {
            CGEvent.tapEnable(tap: port, enable: false)
            CFRunLoopSourceInvalidate(source)
            CFMachPortInvalidate(port)
            if let runLoop { CFRunLoopStop(runLoop) }
            _ = finished.wait(timeout: .now() + 1)
        }
    }

    private let session = OSAllocatedUnfairLock<Session?>(uncheckedState: nil)
    private let logger = Logger(subsystem: "vn.kvietkey.app", category: "tap")

    private var current: Session? { session.withLockUnchecked { $0 } }
    var isRunning: Bool { current != nil }

    @discardableResult
    func start() -> Bool {
        guard current == nil else { return true }
        // keyUp: cần biết phím nào còn đang giữ để không mượn mã của nó (xem EventSender.unicodeKeyCandidates).
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let callback: CGEventTapCallBack = { proxy, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<EventTapManager>.fromOpaque(refcon).takeUnretainedValue()
            // Luồng riêng không có vòng lặp AppKit dọn bộ nhớ tạm sau mỗi sự kiện, phải tự dọn.
            return autoreleasepool { manager.dispatch(proxy: proxy, type: type, event: event) }
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            logger.error("tapCreate failed (missing permission?)")
            return false
        }
        let new = Session(port: port)
        session.withLockUnchecked { $0 = new }
        new.run()
        return true
    }

    func stop() {
        let old = session.withLockUnchecked { s -> Session? in
            defer { s = nil }
            return s
        }
        old?.end()
    }

    /// Kiểm tra tap còn hoạt động không, bật lại hoặc tạo mới nếu cần. Trả về `true` nếu đã phải sửa.
    func repairIfNeeded() -> Bool {
        guard let port = current?.port else { return false }
        if CFMachPortIsValid(port) {
            if CGEvent.tapIsEnabled(tap: port) { return false }
            CGEvent.tapEnable(tap: port, enable: true)
            if CGEvent.tapIsEnabled(tap: port) { return true }
        }
        logger.notice("tap is dead, recreating")
        stop()
        return start()
    }

    private func dispatch(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Khi `stop()` chủ động tắt thì không bật lại.
            guard let port = current?.port else { return Unmanaged.passUnretained(event) }
            logger.notice("tap disabled by system, re-enabling")
            InputController.trace?("TAP-DISABLED type=\(type.rawValue) → bật lại")
            CGEvent.tapEnable(tap: port, enable: true)
            onDisabled?(type == .tapDisabledByTimeout)
            return Unmanaged.passUnretained(event)
        }
        // nil từ handler nghĩa là "nuốt phím" — không được đổi thành cho qua (chỉ cho qua khi chưa có handler).
        guard let handler else { return Unmanaged.passUnretained(event) }
        return handler(proxy, type, event)
    }
}
