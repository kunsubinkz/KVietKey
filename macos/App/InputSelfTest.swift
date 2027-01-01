import AppKit
import os
import VietEngine

/// Kiểm thử `InputController` bằng CGEvent dựng sẵn và màn hình giả lập: không gửi phím thật, không cần quyền.
/// Chạy trong `--selftest`.
enum InputSelfTest {
    /// Ô văn bản giả: nhận kết quả bộ gõ gửi ra và các phím được cho qua.
    private final class Screen: KeySender {
        var text = ""
        var lastOptions = EventSender.Options()
        /// Các phím đặc biệt đã nhấn, vd. "⇧36".
        var presses: [String] = []
        func press(_ key: Int, flags: CGEventFlags, count: Int, proxy: CGEventTapProxy?) {
            for _ in 0..<count {
                presses.append((flags.contains(.maskShift) ? "⇧" : "") + "\(key)")
                if key == KeyCode.returnKey { text += "\n" }
            }
        }
        func send(backspaces: Int, text new: String, proxy: CGEventTapProxy?, options: EventSender.Options) {
            lastOptions = options
            text.removeLast(min(backspaces, text.count))
            text += new
        }
        func repost(_ original: CGEvent, proxy: CGEventTapProxy?) {
            if let ch = InputController.typedCharacter(original) { text.append(ch) }
        }
    }

    private final class Rig {
        let screen = Screen()
        let monitor = AppMonitor(simulating: "app.a")
        let prefs: Preferences
        let controller: InputController
        /// Giả lập ô mật khẩu đang giữ bàn phím.
        let secure = OSAllocatedUnfairLock(initialState: false)
        private let suiteName = "vn.kvietkey.selftest.\(UUID().uuidString)"
        private let suite: UserDefaults

        init(sender: KeySender? = nil, _ configure: (inout Settings) -> Void = { _ in }) {
            suite = UserDefaults(suiteName: suiteName)!
            let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(suiteName).json")
            prefs = Preferences(defaults: suite, macroFile: file)
            configure(&prefs.settings)
            controller = InputController(prefs: prefs, sender: sender ?? screen, monitor: monitor,
                                         focusTracker: FocusTracker(delays: [], probe: { nil }),
                                         isSecureInputOn: { [secure] in secure.withLock { $0 } })
        }

        deinit { suite.removePersistentDomain(forName: suiteName) }

        private func event(_ key: Int, _ flags: CGEventFlags, _ ch: Character?) -> CGEvent {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: true)!
            e.flags = flags
            if let ch {
                let units = Array(String(ch).utf16)
                e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            return e
        }

        func key(_ key: Int, _ flags: CGEventFlags = [], _ ch: Character? = nil) {
            let e = event(key, flags, ch)
            guard controller.handle(proxy: nil, type: .keyDown, event: e) != nil, flags.isDisjoint(with: [.maskCommand, .maskControl]) else { return }
            if key == KeyCode.delete { _ = screen.text.popLast() } else if let ch { screen.text.append(ch) }
        }

        func type(_ text: String) {
            for ch in text { ch == "⌫" ? key(KeyCode.delete) : key(0, [], ch) }
        }

        func modifiers(_ steps: CGEventFlags...) {
            for s in steps { _ = controller.handle(proxy: nil, type: .flagsChanged, event: event(0, s, nil)) }
        }

        func release(_ key: Int) {
            _ = controller.handle(proxy: nil, type: .keyUp, event: event(key, [], nil))
        }

        func click(_ flags: CGEventFlags = []) {
            _ = controller.handle(proxy: nil, type: .leftMouseDown, event: event(0, flags, nil))
        }
    }

    static func run(_ check: (Bool, String) -> Void) {
        func expect(_ name: String, _ got: String, _ want: String) { check(got == want, got == want ? name : "\(name): được \"\(got)\", mong đợi \"\(want)\"") }

        var r = Rig()
        r.type("tieengs vieetj serc⌫ver issue tesst ")
        expect("Gõ qua InputController, sửa bằng Backspace, từ có chữ lặp", r.screen.text, "tiếng việt server issue test ")

        // L3: thông báo đổi ứng dụng / cài đặt tới giữa từ.
        r = Rig()
        r.key(KeyCode.tab, .maskCommand)
        r.modifiers([])
        r.type("tie"); r.monitor.simulateActivation("app.b"); r.type("engs")
        expect("⌘⇥ rồi gõ ngay: thông báo đổi app tới trễ không làm hỏng từ", r.screen.text, "tiếng")
        r = Rig()
        r.click(); r.type("vie"); r.monitor.simulateActivation("app.b"); r.type("etj")
        expect("Click cửa sổ khác rồi gõ ngay", r.screen.text, "việt")
        r = Rig()
        r.type("vie"); r.monitor.simulateActivation("app.b"); r.screen.text = ""; r.type("etj")
        expect("App khác tự giành focus: bỏ từ cũ, không xóa chữ của app mới", r.screen.text, "ẹt")
        check(r.controller.stats.data.midWordResets["appSwitch"] == 1, "Đếm số từ bị ngắt khi đổi app")
        r = Rig()
        r.type("tie"); r.prefs.settings.soundOnToggle.toggle(); r.type("engs")
        expect("Đổi cài đặt không liên quan giữa từ", r.screen.text, "tiếng")
        r = Rig { $0.appRules["app.b"] = AppRule(mode: .english) }
        r.click(); r.type("vie"); r.monitor.simulateActivation("app.b"); r.type("etj")
        expect("Sang app đặt tiếng Anh: ngừng biến đổi ngay", r.screen.text, "vieetj")

        // L4: phím tắt ⌃⇧.
        let c = CGEventFlags.maskControl, s = CGEventFlags.maskShift, m = CGEventFlags.maskCommand
        r = Rig(); r.modifiers(c, [c, s], c, [])
        check(!r.controller.vietnamese, "⌃⇧ nhấn rồi nhả: chuyển sang tiếng Anh")
        r.modifiers(c, [c, s], c, [])
        check(r.controller.vietnamese, "⌃⇧ lần nữa: chuyển lại tiếng Việt")
        r = Rig(); r.modifiers(m, [m, s], [m, s, c]); r.key(21, [m, s, c], "4"); r.modifiers([c, s], c, [])
        check(r.controller.vietnamese, "⌘⇧⌃4 (chụp màn hình) không chuyển chế độ")
        var toggles = 0
        r = Rig { $0.rememberAppState = true }
        r.prefs.settings.lastAppState = [:]
        r.modifiers(c, [c, s]); toggles += r.controller.vietnamese ? 0 : 1
        r.modifiers([c, s, m]); toggles += r.controller.vietnamese ? 0 : 1
        r.key(21, [c, s, m], "4"); r.modifiers([c, s], c, [])
        check(toggles == 0 && r.controller.vietnamese, "⌃⇧⌘4 không chuyển chế độ ở bất kỳ bước nào")
        r = Rig(); r.modifiers(c, [c, s]); r.click([c, s]); r.modifiers(c, [])
        check(r.controller.vietnamese, "⌃⇧ + click không chuyển chế độ")
        r = Rig(); r.modifiers(c, [c, s]); r.key(KeyCode.tab, [c, s]); r.modifiers(c, [c, s], c, [])
        check(r.controller.vietnamese, "⌃⇧⇥ nhiều lần không chuyển chế độ")
        r = Rig(); r.key(0, .maskShift, "A"); r.modifiers([], c, [c, s], c, [])
        check(!r.controller.vietnamese, "⌃⇧ vẫn hoạt động ngay sau khi gõ chữ hoa")

        // L7: cách gửi phím theo loại ứng dụng.
        r = Rig { $0.electronDelayMicros = 1500 }
        r.monitor.simulateActivation("app.e", kind: .electron); r.type("aa")
        check(r.screen.lastOptions.delayMicros == 1500 && r.screen.lastOptions.suggestion == .none, "App Electron: có độ trễ")
        detection(check)

        // L9: hệ thống tắt tap giữa từ.
        r = Rig()
        r.type("tie"); r.screen.text += "e"; r.controller.tapWasDisabled(timeout: true); r.type(" vieetj")
        expect("Tap bị tắt giữa từ: từ sau vẫn đúng", r.screen.text, "tiee việt")
        check(r.controller.stats.data.tapTimeouts == 1, "Đếm số lần tap bị tắt")

        // L13: chế độ của ứng dụng chưa từng dùng.
        for follow in [false, true] {
            r = Rig { $0.newAppsFollowCurrent = follow }
            r.controller.toggle(); r.monitor.simulateActivation("app.new")
            check(r.controller.vietnamese == !follow, follow ? "App mới theo chế độ đang dùng" : "App mới bắt đầu bằng tiếng Việt (mặc định)")
            r.monitor.simulateActivation("app.a")
            check(!r.controller.vietnamese, "Quay lại app cũ vẫn nhớ tiếng Anh")
        }

        suggestions(check)
        spotlight(check)
        focus(check)
        secureInput(check)
        keyCodes(check)
        restoreAndResume(check)
        sendingProfiles(check)
        macrosAndTools(check)
        backup(check)
        threading(check)
        histogram(check)
    }

    // MARK: L1, L8 — gợi ý tự hoàn thành

    /// Thanh địa chỉ giả: nhận đúng các CGEvent mà `EventSender` gửi; sau mỗi chữ gõ thêm thì tự điền và bôi chọn phần gợi ý.
    private final class AddressBar {
        private(set) var text: String
        private(set) var selection = ""
        /// Chữ nằm bên phải con trỏ, không được đụng tới.
        private(set) var after: String
        var suggests = true
        /// Như Spotlight: gợi ý hiện lại sau mọi ký tự gõ thêm, kể cả khoảng trắng.
        var suggestsAfterSpace = false

        init(text: String = "", after: String = "") { self.text = text; self.after = after }

        func receive(_ event: CGEvent) {
            guard event.type == .keyDown else { return }
            let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
            if key == KeyCode.delete {
                if selection.isEmpty { _ = text.popLast() } else { selection = "" }
            } else if key == KeyCode.forwardDelete {
                if selection.isEmpty { after = String(after.dropFirst()) } else { selection = "" }
            } else {
                var n = 0
                var buffer = [UniChar](repeating: 0, count: 20)
                event.keyboardGetUnicodeString(maxStringLength: 20, actualStringLength: &n, unicodeString: &buffer)
                text += String(utf16CodeUnits: buffer, count: n)
                let endsInSpace = text.last?.isWhitespace ?? true
                selection = suggests && (suggestsAfterSpace || !endsInSpace) ? "-goi-y" : ""
            }
        }
    }

    private static func typeInto(_ bar: AddressBar, _ keys: String, dismiss: Bool, spotlight: Bool = false) {
        let rig = Rig(sender: EventSender { event, _ in bar.receive(event) }) { $0.browserAutocompleteFix = dismiss }
        rig.monitor.simulateActivation("app.w", kind: .browser)
        if spotlight { rig.key(KeyCode.space, .maskCommand) } else { rig.key(37, .maskCommand) }  // ⌘Space, ⌘L
        for ch in keys {
            let units = Array(String(ch).utf16)
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
            e.flags = []
            e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            if let passed = rig.controller.handle(proxy: nil, type: .keyDown, event: e) { bar.receive(passed.takeUnretainedValue()) }
        }
    }

    private static func suggestions(_ check: (Bool, String) -> Void) {
        let words = [("dduwowcj", "được"), ("vieetj", "việt"), ("tieengs", "tiếng"), ("nhaf", "nhà"), ("nguwowif", "người"),
                     ("hoaf binhf", "hoà bình"), ("windows ", "windows "), ("issue ", "issue ")]
        for suggests in [true, false] {
            let wrong = words.filter { keys, want in
                let bar = AddressBar(text: "x ", after: "|sau")
                bar.suggests = suggests
                typeInto(bar, keys, dismiss: true)
                return bar.text != "x " + want || bar.after != "|sau"
            }
            check(wrong.isEmpty, "Thanh địa chỉ \(suggests ? "có" : "không có") gợi ý: gõ đúng, không mất chữ hai bên\(wrong.isEmpty ? "" : " — sai: \(wrong)")")
        }
        let bar = AddressBar()
        typeInto(bar, "vieetj", dismiss: false)
        check(bar.text != "việt", "Thanh địa chỉ giả tái hiện được lỗi lặp chữ khi tắt phần sửa (\(bar.text))")
    }

    /// Ảnh người dùng gửi: gõ "tiếng việt" trong Spotlight của macOS 27 ra `tieêng vieêt — Search iCloud Drive`.
    private static func spotlight(_ check: (Bool, String) -> Void) {
        func field() -> AddressBar { let f = AddressBar(); f.suggestsAfterSpace = true; return f }
        var f = field()
        typeInto(f, "tieeng vieet", dismiss: false, spotlight: true)
        check(f.text == "tieêng vieêt", "Spotlight giả tái hiện đúng lỗi trong ảnh (\(f.text))")
        f = field()
        typeInto(f, "tieeng vieet", dismiss: true)  // cách dùng cho trình duyệt
        check(f.text == "tieêng vieêt", "Cách của trình duyệt không đủ cho Spotlight (\(f.text))")
        for (keys, want) in [("tieengs vieetj", "tiếng việt"), ("dduwowcj", "được"), ("windows ", "windows "), ("nguwowif nhaf", "người nhà")] {
            f = field()
            typeInto(f, keys, dismiss: true, spotlight: true)
            expectEqual(f.text, want, "Spotlight: \(keys)", check)
        }

        let r = Rig()
        r.key(KeyCode.space, .maskCommand); r.type("aa")
        check(r.screen.lastOptions.suggestion == .deleteForward, "Spotlight: con trỏ ở cuối thì xóa xuôi phần gợi ý")
        r.key(KeyCode.leftArrow); r.type(" aa")
        check(r.screen.lastOptions.suggestion == .overwrite, "Spotlight: đã dời con trỏ thì không xóa xuôi, để không mất chữ bên phải")
        r.key(KeyCode.space, .maskCommand); r.type("aa")
        check(r.screen.lastOptions.suggestion == .deleteForward, "Mở lại Spotlight: con trỏ lại ở cuối")

        func window(_ pid: Int, _ layer: Int, _ width: Double, _ height: Double) -> [String: Any] {
            [kCGWindowOwnerPID as String: pid_t(pid), kCGWindowLayer as String: layer,
             kCGWindowBounds as String: ["X": 0.0, "Y": 0.0, "Width": width, "Height": height] as NSDictionary]
        }
        check(FocusTracker.isSpotlightPanel(window(1342, 23, 640, 247), pids: [1342]), "Nhận ra khung Spotlight của macOS 27")
        check(!FocusTracker.isSpotlightPanel(window(1342, 0, 900, 700), pids: [1342])
            && !FocusTracker.isSpotlightPanel(window(1342, 25, 30, 24), pids: [1342])
            && !FocusTracker.isSpotlightPanel(window(7, 23, 640, 247), pids: [1342]), "Không nhầm với cửa sổ Siri, biểu tượng nhỏ hay app khác")
    }

    private static func focus(_ check: (Bool, String) -> Void) {
        func dismisses(_ r: Rig) -> Bool { r.type(" aa"); return r.screen.lastOptions.suggestion == .overwrite }

        var r = Rig()
        r.monitor.simulateActivation("app.w", kind: .browser)
        check(!dismisses(r), "Trong trang web: không gửi ký tự tạm")
        r.key(37, .maskCommand)
        check(dismisses(r), "⌘L: xử lý gợi ý ngay, không đợi dò ô")
        r.controller.focusUpdated(.other, settled: false)
        check(dismisses(r), "Kết quả dò quá sớm không xóa phỏng đoán")
        r.controller.focusUpdated(.other, settled: true)
        check(!dismisses(r), "Kết quả dò chắc chắn thay thế phỏng đoán")
        r.controller.focusUpdated(.addressBar, settled: true)
        r.monitor.simulateActivation("app.n")
        check(!dismisses(r), "Rời trình duyệt: thôi xử lý gợi ý")

        r = Rig { $0.appRules["app.e"] = AppRule(mode: .vietnamese, charset: .tcvn3) }
        r.monitor.simulateActivation("app.e", kind: .electron)
        r.key(KeyCode.space, .maskCommand)
        r.screen.text = ""; r.type("vieetj")
        check(r.screen.text == "việt" && r.screen.lastOptions.suggestion == .deleteForward && r.screen.lastOptions.delayMicros == 0,
              "Spotlight mở trên app khác: xử lý gợi ý, không theo bảng mã và độ trễ của app đó")
        r.controller.focusUpdated(.other, settled: true)
        r.screen.text = ""; r.type("vieetj")
        check(r.screen.text == Charset.tcvn3.encode("việt"), "Đóng Spotlight: trở lại bảng mã của app")

        let kinds: [([String], FocusKind?)] = [
            (["AXTextField", "AXGroup", "AXToolbar"], .addressBar), (["AXTextField", "AXGroup", "AXWindow"], .addressBar),
            (["AXComboBox", "AXToolbar"], .addressBar), (["AXTextField", "AXGroup", "AXWebArea"], .other),
            (["AXTextArea"], .other), (["AXWebArea"], .other), (["AXTextField", "AXGroup"], nil),
        ]
        check(kinds.allSatisfy { FocusTracker.browserKind(rolesFromFocused: $0.0) == $0.1 }, "Phân biệt thanh địa chỉ với ô trong trang web")

        // Nhiều thao tác dồn dập chỉ dò một lượt, và `refresh` không bắt người gọi phải chờ.
        let probes = OSAllocatedUnfairLock(initialState: 0), done = DispatchSemaphore(value: 0)
        let tracker = FocusTracker(delays: [0.05]) { probes.withLock { $0 += 1 }; usleep(50_000); return .other }
        tracker.onUpdate = { _, _ in done.signal() }
        let start = InputStats.now()
        for _ in 0..<50 { tracker.refresh() }
        let cost = Double(InputStats.now() - start) / 1e6
        _ = done.wait(timeout: .now() + 2)
        usleep(100_000)
        check(probes.withLock { $0 } == 1 && cost < 20, "Dò ô focus chạy nền và gộp các lần gọi dồn dập")
    }

    // MARK: L12, L10

    private static func secureInput(_ check: (Bool, String) -> Void) {
        let r = Rig()
        var changes = 0
        r.controller.onStateChange = { changes += 1 }
        r.type("vie")
        r.secure.withLock { $0 = true }
        r.controller.checkSecureInput()
        check(r.controller.secureInput && changes == 1, "Ô bảo mật: biết ngay cả khi không có phím nào tới")
        r.secure.withLock { $0 = false }
        r.controller.checkSecureInput()
        r.screen.text = ""; r.type("vieetj")
        expectEqual(r.screen.text, "việt", "Hết ô bảo mật: gõ tiếng Việt lại bình thường", check)
    }

    private static func expectEqual(_ got: String, _ want: String, _ name: String, _ check: (Bool, String) -> Void) {
        check(got == want, got == want ? name : "\(name): được \"\(got)\", mong đợi \"\(want)\"")
    }

    private static func keyCodes(_ check: (Bool, String) -> Void) {
        let all = EventSender.unicodeKeyCandidates
        check(EventSender.freeUnicodeKeyCode(held: []) { _ in false } == all[0]
            && EventSender.freeUnicodeKeyCode(held: [Int(all[0])]) { $0 == all[1] } == all[2], "Mã phím mượn tránh cả phím đang giữ lẫn phím chưa nhả xong")
        check(EventSender.freeUnicodeKeyCode(held: Set(all.dropLast().map(Int.init))) { _ in true } == all.last, "Giữ gần hết các phím vẫn chọn được mã")
        let r = Rig()
        r.key(38, [], "j"); r.key(40, [], "k"); r.release(38); r.type(" aa")
        check(r.screen.lastOptions.heldKeys.contains(40) && !r.screen.lastOptions.heldKeys.contains(38), "Theo dõi phím nhấn/nhả theo luồng sự kiện")
    }

    // MARK: T1, T2, T4

    private static func restoreAndResume(_ check: (Bool, String) -> Void) {
        let chord: CGEventFlags = [.maskControl, .maskAlternate]
        var r = Rig()
        r.type("car "); r.key(6, chord, "z")
        expectEqual(r.screen.text, "car ", "⌃⌥Z trả lại phím gốc của từ vừa gõ", check)
        r.key(6, chord, "z")
        expectEqual(r.screen.text, "cả ", "⌃⌥Z lần nữa đổi lại bản có dấu", check)
        r.type("vieet ⌫j ")
        expectEqual(r.screen.text, "cả việt ", "Xóa dấu cách rồi gõ tiếp dấu", check)
        r.click(); r.type("⌫j")
        expectEqual(r.screen.text, "cả việtj", "Sau khi click thì không nối vào từ cũ", check)
        r = Rig { $0.restoreHotkey = .none }
        r.type("car "); r.key(6, chord, "z")
        expectEqual(r.screen.text, "cả ", "Bỏ phím khôi phục thì không còn tác dụng", check)
        check((try? JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(r.prefs.settings)))?.restoreHotkey.isNone == true,
              "Lưu được lựa chọn không dùng phím khôi phục")

        r = Rig()
        Hotkey.recording.withLock { $0 = true }
        r.modifiers(.maskControl, [.maskControl, .maskShift], .maskControl, [])
        r.type("aa")
        Hotkey.recording.withLock { $0 = false }
        check(r.controller.vietnamese && r.screen.text == "aa", "Đang ghi phím tắt mới: không chuyển chế độ, không biến đổi phím")
    }

    private static func sendingProfiles(_ check: (Bool, String) -> Void) {
        func delay(_ rule: AppRule?, _ kind: AppKind) -> Int {
            let r = Rig { $0.electronDelayMicros = 1500; if let rule { $0.appRules["app.x"] = rule } }
            r.monitor.simulateActivation("app.x", kind: kind)
            r.type("aa")
            return r.screen.lastOptions.delayMicros
        }
        check(delay(nil, .electron) == 1500 && delay(nil, .native) == 0, "Cách gửi tự động theo loại app")
        check(delay(AppRule(sending: .slow), .native) == 1500 && delay(AppRule(sending: .slow, delayMicros: 3000), .native) == 3000,
              "Ép gửi chậm, độ trễ chung hoặc riêng")
        check(delay(AppRule(sending: .fast, delayMicros: 3000), .electron) == 0 && delay(AppRule(delayMicros: 500), .electron) == 500,
              "Ép gửi nhanh; chỉ chỉnh độ trễ của app Electron")
        check((try? JSONDecoder().decode(AppRule.self, from: Data(#"{"mode":"english"}"#.utf8))) == AppRule(mode: .english), "Đọc được quy tắc app của bản cũ")
        check(InputSources.isVietnamese(id: "com.apple.inputmethod.VietnameseIM.VietnameseSimpleTelex")
            && !InputSources.isVietnamese(id: "com.apple.keylayout.ABC"), "Nhận ra bàn phím tiếng Việt của macOS")
    }

    // MARK: T5, T6, T7, T8

    private static func macrosAndTools(_ check: (Bool, String) -> Void) {
        let r = Rig { $0.keepWords = ["car"] }
        r.prefs.macros = MacroTable(entries: ["ky": "Trân trọng,\nAn", "dan": "[{clipboard}]", "the": "<b>{con trỏ}</b>", "vn": "Việt Nam"])
        r.controller.readClipboard = { "đã copy" }
        r.type("ky ")
        check(r.screen.text == "Trân trọng,\nAn " && r.screen.presses == ["⇧36"], "Gõ tắt nhiều dòng: xuống dòng bằng ⇧Return, giữ dấu cách")
        r.screen.text = ""; r.type("dan. vn ")
        expectEqual(r.screen.text, "[đã copy]. Việt Nam ", "Gõ tắt có {clipboard}", check)
        r.screen.text = ""; r.screen.presses = []; r.type("the ")
        check(r.screen.text == "<b></b>" && r.screen.presses == Array(repeating: "123", count: 4), "Gõ tắt đặt con trỏ giữa nội dung, không thêm dấu cách")
        r.screen.text = ""; r.type("car cars keep ")
        expectEqual(r.screen.text, "car cá keep ", "Từ luôn giữ nguyên và từ điển tiếng Anh", check)
        r.prefs.settings.keepWords = []
        r.screen.text = ""; r.type("car ")
        expectEqual(r.screen.text, "cả ", "Bỏ từ khỏi danh sách có hiệu lực ngay", check)

        let board = NSPasteboard(name: NSPasteboard.Name("vn.kvietkey.selftest"))
        board.clearContents()
        check(!ClipboardTools.run(TextTools.slug, on: board), "Clipboard trống: báo không làm được")
        board.setString("Hà Nội mùa thu", forType: .string)
        check(ClipboardTools.run(TextTools.slug, on: board) && board.string(forType: .string) == "ha-noi-mua-thu", "Công cụ văn bản đổi nội dung clipboard")
        board.releaseGlobally()

        var toggles: [Bool] = []
        var tools = 0
        let h = Rig { $0.toolsHotkey = Hotkey(modifiers: CGEventFlags.maskControl.rawValue | CGEventFlags.maskAlternate.rawValue, keyCode: 7) }
        h.controller.onHotkeyToggle = { toggles.append($0) }
        h.controller.onToolsHotkey = { tools += 1 }
        h.modifiers(.maskControl, [.maskControl, .maskShift], .maskControl, [])
        h.controller.setVietnamese(true)
        h.key(7, [.maskControl, .maskAlternate], "x")
        check(toggles == [false] && tools == 1, "Chỉ báo V/E khi chuyển bằng phím tắt; phím tắt mở công cụ văn bản")

        let screen = NSRect(x: 0, y: 0, width: 1000, height: 800), size = NSSize(width: 100, height: 30)
        let below = ToggleHUD.origin(size: size, anchor: NSRect(x: 200, y: 400, width: 1, height: 20), screens: [screen])
        let corner = ToggleHUD.origin(size: size, anchor: NSRect(x: 990, y: 10, width: 1, height: 20), screens: [screen])
        check(below == NSPoint(x: 200, y: 364) && corner == NSPoint(x: 896, y: 36), "Bảng V/E nằm cạnh con trỏ và trọn trong màn hình")
        check(CaretLocator.toAppKit(.zero, mainHeight: 800) == nil
            && CaretLocator.toAppKit(CGRect(x: 10, y: 100, width: 0, height: 20), mainHeight: 800) == NSRect(x: 10, y: 680, width: 0, height: 20),
              "Đổi tọa độ con trỏ, bỏ qua vị trí không hợp lệ")
    }

    private static func backup(_ check: (Bool, String) -> Void) {
        var s = Settings()
        s.method = .vni; s.launchAtLogin = true; s.onboardingDone = true; s.keepWords = ["car"]
        s.hotkey = .controlSpace; s.appRules["app.a"] = AppRule(mode: .english, delayMicros: 900)
        let macros = MacroTable(entries: ["ky": "Trân trọng,\nAn"])
        guard let data = try? Backup.export(settings: s, macros: macros),
              let same = try? Backup.restore(data, settings: Settings(), macros: MacroTable(entries: ["vn": "Việt Nam"])) else {
            return check(false, "Sao lưu/khôi phục")
        }
        check(same.settings.method == .vni && same.settings.hotkey == .controlSpace && same.settings.appRules == s.appRules
            && !same.settings.launchAtLogin && same.macros.entries.count == 2, "Sao lưu rồi khôi phục, không đụng mục gắn với máy")
        let other = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"macos\"", with: "\"windows\"").utf8)
        let cross = try? Backup.restore(other, settings: Settings(), macros: MacroTable())
        check(cross?.settings.method == .vni && cross?.settings.keepWords == ["car"] && cross?.settings.hotkey == .controlShift
            && cross?.settings.appRules.isEmpty == true, "File từ Windows: lấy cách gõ, giữ phím tắt và quy tắc app của máy này")
        check((try? Backup.restore(Data("{}".utf8), settings: s, macros: macros)) == nil, "Từ chối file không phải bản sao lưu")
    }

    // MARK: L2 — luồng bắt phím tách khỏi luồng giao diện

    private static func threading(_ check: (Bool, String) -> Void) {
        // Luồng chính bị chặn hoàn toàn (đang chờ semaphore) trong khi luồng khác gõ và bấm phím tắt.
        var r = Rig()
        var done = DispatchSemaphore(value: 0)
        Thread.detachNewThread { [r, done] in
            r.type("tieengs ")
            r.modifiers(.maskControl, [.maskControl, .maskShift], .maskControl, [])
            r.type("tieengs ")
            done.signal()
        }
        let finished = done.wait(timeout: .now() + 3) == .success
        check(finished && r.screen.text == "tiếng tieengs ", "Luồng giao diện bị kẹt: vẫn gõ và chuyển chế độ được ngay")
        let saved = { r.prefs.settings.isVietnamese == false && r.prefs.settings.lastAppState["app.a"] == false }
        for _ in 0..<50 where !saved() { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check(saved(), "Trạng thái được lưu khi luồng giao diện rảnh lại")

        // Vừa gõ liên tục vừa đổi cài đặt không liên quan, mở Spotlight giả, đọc trạng thái.
        r = Rig()
        done = DispatchSemaphore(value: 0)
        let rounds = 3000
        Thread.detachNewThread { [r, done] in
            for _ in 0..<rounds { r.type("tieengs ") }
            done.signal()
        }
        var spins = 0
        while done.wait(timeout: .now()) != .success {
            spins += 1
            r.prefs.settings.soundOnToggle.toggle()
            r.controller.focusUpdated(spins % 2 == 0 ? .launcher : .other, settled: true)
            r.controller.checkSecureInput()
            _ = (r.controller.vietnamese, r.controller.isActive, r.controller.stats.data.keys)
            RunLoop.main.run(until: Date().addingTimeInterval(0.0005))
        }
        check(spins > 10 && r.screen.text == String(repeating: "tiếng ", count: rounds), "Gõ trong lúc luồng giao diện liên tục đổi trạng thái (\(spins) lượt)")
        let h = r.controller.stats.data.handling
        check(h.total == rounds * 8 && h.percentile(0.99) <= 2, String(format: "Xử lý một phím khi đang tranh chấp: p99 ≤ %.2f ms, lâu nhất %.2f ms", h.percentile(0.99), h.maxMs))
    }

    /// Ứng dụng giả trong thư mục tạm, để không phụ thuộc máy đang cài gì.
    private static func detection(_ check: (Bool, String) -> Void) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("kvietkey-apps-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        func app(_ name: String, framework: String?, scheme: String) -> URL {
            let url = root.appendingPathComponent("\(name).app")
            try? fm.createDirectory(at: url.appendingPathComponent("Contents/Frameworks/\(framework ?? "")"), withIntermediateDirectories: true)
            let info: [String: Any] = ["CFBundleIdentifier": "test.\(name)", "CFBundleURLTypes": [["CFBundleURLSchemes": [scheme]]]]
            (info as NSDictionary).write(to: url.appendingPathComponent("Contents/Info.plist"), atomically: true)
            return url
        }
        check(AppCompat.detectKind(of: "test.e", at: app("e", framework: "Electron Framework.framework", scheme: "zalo")) == .electron, "Tự nhận diện Electron")
        check(AppCompat.detectKind(of: "test.b", at: app("b", framework: nil, scheme: "https")) == .browser, "Tự nhận diện trình duyệt")
        check(AppCompat.detectKind(of: "test.n", at: app("n", framework: nil, scheme: "mailto")) == .native, "Ứng dụng thường không bị nhận nhầm")
    }

    private static func histogram(_ check: (Bool, String) -> Void) {
        var h = LatencyHistogram()
        for _ in 0..<99 { h.add(0.3) }
        h.add(300)
        check(h.percentile(0.5) == 0.5 && h.percentile(0.99) == 0.5 && h.percentile(1) == 300 && h.maxMs == 300, "Phân vị độ trễ")
        let now: UInt64 = 50_000_000_000
        check(InputStats.age(ofTimestamp: now - 5_000_000, now: now) == 5 && InputStats.age(ofTimestamp: 0, now: now) == nil, "Tính thời gian chờ từ dấu thời gian")

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kvietkey-stats-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let stats = InputStats(file: file)
        stats.key(handlingMs: 25, waitingMs: 3, app: "app.a")
        stats.save(wait: true)
        check(InputStats(file: file).data.slowByApp == ["app.a": 1] && InputStats(file: file).data.keys == 1, "Lưu/đọc số liệu chẩn đoán")
    }
}
