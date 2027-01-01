import AppKit
import VietEngine
import os

/// Điều phối: nhận sự kiện từ event tap → gọi engine → gửi kết quả; quản lý trạng thái Việt/Anh.
///
/// Luồng: `handle` và `tapWasDisabled` chạy trên luồng của tap, còn lại chạy trên luồng chính. Mọi dữ liệu dùng chung nằm trong
/// `State` và chỉ được đụng tới qua `locked`. Trong khóa không làm việc gì có thể phải chờ (gửi phím, lưu đĩa, hỏi ứng dụng khác,
/// đọc danh sách cửa sổ), để luồng chính không bao giờ giữ chân một phím.
final class InputController: ObservableObject {
    let prefs: Preferences
    let tap = EventTapManager()
    let monitor: AppMonitor
    let stats: InputStats
    private let sender: KeySender
    private let focusTracker: FocusTracker
    private let isSecureInputOn: () -> Bool
    private let logger = Logger(subsystem: "vn.kvietkey.app", category: "input")

    private struct State {
        let engine = Engine()
        /// Bản chụp cài đặt và ứng dụng phía trước, do luồng chính cập nhật.
        var settings: Settings
        var bundleID: String?
        var kind: AppKind = .native

        /// Trạng thái gõ tiếng Việt hiện tại (theo ứng dụng đang dùng).
        var vietnamese: Bool
        var secureInput = false
        var fullscreenSuspended = false

        var focus: FocusKind = .other
        /// `focus` là đoán từ phím tắt vừa bấm (⌘L, ⌘Space), chưa được xác nhận.
        var focusIsGuess = false
        /// Người dùng đã di chuyển con trỏ trong ô Spotlight, nên bên phải con trỏ có thể có chữ thật.
        var caretMovedInLauncher = false

        var modifierHotkey = ModifierHotkey()
        var heldModifiers: UInt64 = 0
        /// Phím thường đang giữ, tính theo luồng sự kiện.
        var heldKeys = Set<Int>()
        /// Lần gần nhất người dùng làm thao tác có thể dẫn tới đổi ô nhập (click, phím tắt, Return).
        var lastSwitchAction: UInt64 = 0
        /// Lúc bắt đầu từ đang gõ.
        var wordStart: UInt64 = 0

        var rule: AppRule? { bundleID.flatMap { settings.appRules[$0] } }
        /// Đang thực sự biến đổi phím (bật tiếng Việt, không bị tạm dừng).
        var isActive: Bool { vietnamese && !secureInput && !fullscreenSuspended && rule?.mode != .off }

        /// Áp cấu hình gõ cho ô hiện tại. Trả về `true` nếu có thay đổi (khi đó từ đang gõ dở không còn dùng được).
        func applyConfig() -> Bool {
            // Spotlight nằm đè lên ứng dụng phía trước: không dùng bảng mã riêng của ứng dụng đó.
            let config = settings.engineConfig(charsetOverride: focus == .launcher ? nil : rule?.charset)
            guard config != engine.config else { return false }
            engine.config = config
            return true
        }

        /// Thông báo đổi ứng dụng tới trễ, có khi người dùng đã gõ vài chữ vào ứng dụng mới. Nếu từ đang gõ bắt đầu
        /// ngay sau một thao tác chuyển (⌘⇥, click, Return) thì nó thuộc về ứng dụng mới và phải được giữ lại.
        var wordBelongsToNewApp: Bool {
            engine.hasPendingWord && wordStart > lastSwitchAction
                && InputStats.now() - lastSwitchAction < 1_000_000_000
        }

        private var sendingDelay: Int {
            let slow = rule?.sending.map { $0 == .slow } ?? (kind == .electron)
            return slow ? rule?.delayMicros ?? settings.electronDelayMicros : 0
        }

        func sendOptions() -> EventSender.Options {
            var options = EventSender.Options()
            options.heldKeys = heldKeys
            if settings.browserAutocompleteFix {
                switch focus {
                case .other: break
                case .addressBar: options.suggestion = .overwrite
                case .launcher: options.suggestion = caretMovedInLauncher ? .overwrite : .deleteForward
                }
            }
            if focus != .launcher { options.delayMicros = sendingDelay }
            return options
        }
    }

    /// Khóa này nâng ưu tiên cho luồng đang giữ nó, nên luồng chính bận cũng không bắt luồng bắt phím chờ lâu.
    private let state: OSAllocatedUnfairLock<State>
    private func locked<T>(_ body: (inout State) -> T) -> T { state.withLockUnchecked(body) }

    var vietnamese: Bool { locked { $0.vietnamese } }
    var secureInput: Bool { locked { $0.secureInput } }
    var fullscreenSuspended: Bool { locked { $0.fullscreenSuspended } }
    var isActive: Bool { locked { $0.isActive } }
    /// Dùng engine trực tiếp (chỉ các chế độ test).
    func withEngine<T>(_ body: (Engine) -> T) -> T { locked { body($0.engine) } }

    /// Quyền Trợ năng bị thu hồi khi đang chạy; tự bắt phím lại khi được cấp lại.
    private(set) var permissionLost = false
    /// Loại ứng dụng phía trước mà bộ gõ nhận ra.
    var frontmostKind: AppKind { locked { $0.kind } }
    /// Ứng dụng có thể đang giữ chế độ nhập bảo mật.
    private(set) var secureInputHolder: String?
    var onStateChange: (() -> Void)?
    /// Vừa chuyển Việt/Anh bằng phím tắt (gọi trên luồng chính).
    var onHotkeyToggle: ((_ vietnamese: Bool) -> Void)?
    /// Vừa bấm phím tắt mở công cụ văn bản (gọi trên luồng chính).
    var onToolsHotkey: (() -> Void)?
    /// Đọc clipboard cho gõ tắt có `{clipboard}`.
    var readClipboard: () -> String = { ClipboardTools.text() }
    /// Chỉ dùng khi chẩn đoán: ghi vết từng sự kiện. Đặt trước `start()`; được gọi trên luồng của tap.
    static var trace: ((String) -> Void)?

    private var healthTimer: Timer?
    private var untrustedChecks = 0
    private var healthCheckCount = 0
    /// Giữ app không bị App Nap trong lúc bắt phím.
    private var activity: NSObjectProtocol?

    private static func onMain(_ body: @escaping () -> Void) {
        if Thread.isMainThread { body() } else { DispatchQueue.main.async(execute: body) }
    }

    /// Gọi trên luồng chính.
    private func notify() {
        objectWillChange.send()
        onStateChange?()
    }

    init(prefs: Preferences, sender: KeySender = EventSender(), monitor: AppMonitor = AppMonitor(),
         stats: InputStats = InputStats(file: nil), focusTracker: FocusTracker = FocusTracker(),
         isSecureInputOn: @escaping () -> Bool = { SecureInput.isOn }) {
        self.prefs = prefs
        self.sender = sender
        self.monitor = monitor
        self.stats = stats
        self.focusTracker = focusTracker
        self.isSecureInputOn = isSecureInputOn
        state = OSAllocatedUnfairLock(uncheckedState: State(settings: prefs.settings, vietnamese: prefs.settings.isVietnamese))
        tap.handler = { [unowned self] proxy, type, event in handle(proxy: proxy, type: type, event: event) }
        tap.onDisabled = { [unowned self] timeout in tapWasDisabled(timeout: timeout) }
        monitor.onChange = { [unowned self] _ in appChanged() }
        prefs.onChange = { [unowned self] old, new in settingsChanged(old: old, new: new) }
        prefs.onMacrosChange = { [unowned self] in macrosChanged() }
        focusTracker.onUpdate = { [weak self] kind, settled in
            // Không đọc được thì giữ nguyên hiểu biết (hoặc phỏng đoán) hiện có.
            if let kind { self?.focusUpdated(kind, settled: settled) }
            self?.checkSecureInput()
        }
        locked {
            $0.engine.expandsTemplates = true
            $0.engine.keepWords = Set(prefs.settings.keepWords)
        }
        Engine.preload()
        macrosChanged()
        appChanged()
    }

    // MARK: Bật / tắt

    func start() -> Bool {
        guard tap.start() else { return false }
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Keyboard input")
        }
        startHealthChecks()
        return true
    }

    func stop() {
        healthTimer?.invalidate()
        healthTimer = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        tap.stop()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        locked { $0.engine.reset() }
        stats.save(wait: true)
    }

    func toggle() { setVietnamese(!vietnamese) }

    /// Có hiệu lực ngay cho phím kế tiếp; việc lưu, âm thanh và giao diện chạy sau trên luồng chính.
    func setVietnamese(_ on: Bool, userInitiated: Bool = true) {
        let (changed, app) = locked { s -> (Bool, String?) in
            if userInitiated, s.rule?.mode == .off { return (false, nil) }
            guard s.vietnamese != on else { return (false, nil) }
            s.vietnamese = on
            s.engine.reset()
            return (true, s.bundleID)
        }
        guard changed else { return }
        Self.onMain { [self] in
            var s = prefs.settings
            s.isVietnamese = on
            if userInitiated, s.rememberAppState, let app { s.lastAppState[app] = on }
            prefs.settings = s
            if userInitiated, s.soundOnToggle { NSSound(named: on ? "Pop" : "Tink")?.play() }
            notify()
        }
    }

    // MARK: Giữ bộ bắt phím hoạt động

    private func startHealthChecks() {
        guard healthTimer == nil else { return }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.checkHealth() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        healthTimer = timer
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(systemResumed), name: name, object: nil)
        }
    }

    @objc private func systemResumed() {
        forgetKeyboardState()
        focusTracker.refresh()
        checkHealth()
    }

    private func checkHealth() {
        healthCheckCount += 1
        if healthCheckCount % 12 == 0 { stats.save() }  // mỗi phút
        // Khi ô bảo mật giữ bàn phím thì không có phím nào tới để biết, phải tự hỏi.
        checkSecureInput()
        // Hỏi quyền có thể phải chờ tiến trình khác.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let trusted = AccessibilityGuard.isTrusted
            DispatchQueue.main.async { self?.healthChecked(trusted: trusted) }
        }
    }

    private func healthChecked(trusted: Bool) {
        guard healthTimer != nil else { return }
        if trusted {
            untrustedChecks = 0
            if permissionLost {
                guard tap.start() else { return }
                permissionLost = false
                notify()
            } else if tap.repairIfNeeded() {
                stats.tapRepaired()
                forgetKeyboardState()
            }
            return
        }
        // Cần hai lần liên tiếp để không tắt nhầm vì một lần đọc lỗi. Giữ tap khi đã mất quyền có thể làm kẹt bàn phím.
        untrustedChecks += 1
        guard untrustedChecks >= 2, !permissionLost else { return }
        permissionLost = true
        stats.permissionLost()
        tap.stop()
        locked { $0.engine.reset() }
        notify()
    }

    /// Hệ thống tắt tap rồi bật lại: có phím đã tới ứng dụng mà engine không thấy, nên bỏ từ đang theo dõi.
    func tapWasDisabled(timeout: Bool) {
        stats.tapDisabled(timeout: timeout)
        forgetKeyboardState()
    }

    private func forgetKeyboardState() {
        locked { s in
            resetWord(&s, cause: .tapDisabled)
            s.modifierHotkey.reset()
            s.heldKeys.removeAll()
        }
    }

    private func resetWord(_ s: inout State, cause: InputStats.ResetCause) {
        if s.engine.hasPendingWord { stats.midWordReset(cause) }
        s.engine.reset()
    }

    // MARK: Cài đặt, ứng dụng, ô nhập

    private func macrosChanged() {
        let macros = prefs.macros
        locked { $0.engine.macros = macros }
    }

    private func settingsChanged(old: Settings, new: Settings) {
        // Nhiều cài đặt không liên quan tới cách gõ (trạng thái theo app, âm thanh…): không được làm mất từ đang gõ.
        locked { s in
            s.settings = new
            if old.keepWords != new.keepWords { s.engine.keepWords = Set(new.keepWords) }
            if s.applyConfig() { resetWord(&s, cause: .settings) }
        }
        if old.appRules != new.appRules || old.disableInFullscreen != new.disableInFullscreen { appChanged() }
        notify()
    }

    private func appChanged() {
        let new = prefs.settings
        let id = monitor.frontmostBundleID, kind = monitor.frontmostKind
        let fullscreen = new.disableInFullscreen && AppMonitor.isFrontmostAppFullscreen()
        locked { s in
            let keepWord = s.wordBelongsToNewApp
            s.settings = new
            if s.bundleID != id {
                // Ô của ứng dụng cũ không còn ý nghĩa; `refresh` bên dưới sẽ dò ô mới.
                s.focus = .other
                s.focusIsGuess = false
            }
            s.bundleID = id
            s.kind = kind
            if let id {
                switch new.appRules[id]?.mode ?? .auto {
                case .vietnamese: s.vietnamese = true
                case .english, .off: s.vietnamese = false
                case .auto:
                    if new.rememberAppState {
                        s.vietnamese = new.lastAppState[id] ?? (new.newAppsFollowCurrent ? new.isVietnamese : true)
                    }
                }
            }
            s.fullscreenSuspended = fullscreen
            let configChanged = s.applyConfig()
            if !keepWord || configChanged || !s.isActive { resetWord(&s, cause: .appSwitch) }
        }
        focusTracker.refresh()
        notify()
    }

    /// Kết quả dò ô đang focus (gọi trên luồng nền).
    func focusUpdated(_ kind: FocusKind, settled: Bool) {
        locked { s in
            // Vừa bấm ⌘L/⌘Space mà ô mới chưa kịp nhận focus: tin phỏng đoán thêm một lúc.
            if s.focusIsGuess, !settled, kind == .other { return }
            s.focusIsGuess = false
            guard s.focus != kind else { return }
            s.focus = kind
            s.caretMovedInLauncher = false
            if s.applyConfig() { resetWord(&s, cause: .appSwitch) }
        }
    }

    /// Cập nhật trạng thái ô bảo mật khi không có phím nào tới để kiểm tra. Gọi được từ mọi luồng.
    func checkSecureInput() {
        setSecureInput(isSecureInputOn())
    }

    private func setSecureInput(_ on: Bool) {
        let changed = locked { s -> Bool in
            guard s.secureInput != on else { return false }
            s.secureInput = on
            s.engine.reset()
            s.heldKeys.removeAll()
            return true
        }
        guard changed else { return }
        Self.onMain { [weak self] in
            self?.secureInputHolder = on ? SecureInput.likelyHolder : nil
            self?.notify()
        }
    }

    // MARK: Xử lý sự kiện (luồng của tap)

    func handle(proxy: CGEventTapProxy?, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        if event.getIntegerValueField(.eventSourceUserData) == EventSender.magic {
            Self.trace?("SEEN-MAGIC type=\(type.rawValue) key=\(keyCode)")
            return pass
        }
        let modifiers = event.flags.rawValue & Hotkey.relevantMask

        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            locked { s in
                s.modifierHotkey.interrupt(held: modifiers)
                s.lastSwitchAction = InputStats.now()
                s.caretMovedInLauncher = true
                s.engine.reset()
            }
            focusTracker.refresh()
            return pass
        case .flagsChanged:
            if modifiersChanged(to: modifiers) { toggleByHotkey() }
            return pass
        case .keyDown:
            if Self.trace != nil, event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                Self.trace?("AUTOREPEAT key=\(keyCode)")
            }
            let start = InputStats.now()
            let waiting = InputStats.age(ofTimestamp: event.timestamp, now: start)
            defer {
                stats.key(handlingMs: Double(InputStats.now() - start) / 1e6, waitingMs: waiting, app: locked { $0.bundleID })
            }
            setSecureInput(isSecureInputOn())
            let decision = locked { decide(&$0, event: event, keyCode: keyCode, modifiers: modifiers) }
            if decision.refreshFocus { focusTracker.refresh() }
            switch decision.action {
            case .pass: return pass
            case .toggle:
                toggleByHotkey()
                return nil
            case .tools:
                Self.onMain { [weak self] in self?.onToolsHotkey?() }
                return nil
            case .emit(let result, let options):
                return emit(result, options: options, event: event, proxy: proxy)
            }
        case .keyUp:
            locked { _ = $0.heldKeys.remove(keyCode) }
            Self.trace?("up   key=\(keyCode)")
            return pass
        default:
            return pass
        }
    }

    private func toggleByHotkey() {
        let before = vietnamese
        toggle()
        let now = vietnamese
        guard now != before else { return }
        Self.onMain { [weak self] in self?.onHotkeyToggle?(now) }
    }

    /// Trả về `true` nếu phím tắt chỉ gồm phím bổ trợ vừa được nhấn xong.
    private func modifiersChanged(to current: UInt64) -> Bool {
        locked { s in
            // Nhả ⌘ là lúc ⌘⇥ thật sự chuyển ứng dụng.
            let command = CGEventFlags.maskCommand.rawValue
            if s.heldModifiers & command != 0, current & command == 0 { s.lastSwitchAction = InputStats.now() }
            s.heldModifiers = current
            guard s.settings.hotkey.keyCode == nil, !s.settings.hotkey.isNone, !Hotkey.recording.withLock({ $0 }) else { return false }
            return s.modifierHotkey.modifiersChanged(to: current, hotkey: s.settings.hotkey.modifiers)
        }
    }

    private struct Decision {
        enum Action {
            case pass, toggle, tools
            case emit(EngineResult, EventSender.Options)
        }
        var action: Action = .pass
        /// Phím này có thể làm đổi ô đang focus.
        var refreshFocus = false
    }

    private func decide(_ s: inout State, event: CGEvent, keyCode: Int, modifiers: UInt64) -> Decision {
        s.modifierHotkey.interrupt(held: modifiers)
        s.heldKeys.insert(keyCode)

        if Hotkey.recording.withLock({ $0 }) { return Decision() }
        if s.settings.hotkey.matches(keyCode: keyCode, modifiers: modifiers) { return Decision(action: .toggle) }
        if s.settings.toolsHotkey.matches(keyCode: keyCode, modifiers: modifiers) { return Decision(action: .tools) }
        // Không có từ nào để đổi thì phím tắt vẫn tới ứng dụng như bình thường.
        if s.settings.restoreHotkey.matches(keyCode: keyCode, modifiers: modifiers), s.isActive,
           let change = s.engine.toggleLastWord() {
            return Decision(action: .emit(change, s.sendOptions()))
        }

        let isShortcut = modifiers & ~CGEventFlags.maskShift.rawValue != 0
        let isBreaker = KeyCode.wordBreakers.contains(keyCode)
        var decision = Decision()
        if isShortcut || isBreaker || keyCode == KeyCode.escape {
            decision.refreshFocus = true
            s.lastSwitchAction = InputStats.now()
            if isShortcut { guessFocus(&s, keyCode: keyCode, modifiers: modifiers) }
        }

        guard s.isActive else {
            Self.trace?("down key=\(keyCode) bỏ qua (isActive=false: viet=\(s.vietnamese) secure=\(s.secureInput))")
            return decision
        }
        if isShortcut || KeyCode.navigation.contains(keyCode) {
            // ⌘Space chỉ mở hoặc đóng Spotlight, không dời con trỏ bên trong.
            if !(isShortcut && keyCode == KeyCode.space) { s.caretMovedInLauncher = true }
            s.engine.reset()
            return decision
        }
        if keyCode == KeyCode.delete {
            s.engine.backspace()
            return decision
        }
        if isBreaker {
            decision.action = .emit(s.engine.processBreak(keyCode == KeyCode.tab ? "\t" : "\n"), s.sendOptions())
            return decision
        }
        guard let ch = Self.typedCharacter(event) else {
            Self.trace?("REAL key=\(keyCode) no-char → reset")
            s.engine.reset()
            return decision
        }
        if !s.engine.hasPendingWord { s.wordStart = InputStats.now() }
        let result = s.engine.process(ch)
        Self.trace?("down key=\(keyCode) ch=\(ch) → xoá=\(result.backspaces) gửi=\(result.text) choQua=\(result.passthrough) từ=\(s.engine.currentWord) app=\(s.bundleID ?? "?")")
        decision.action = .emit(result, s.sendOptions())
        return decision
    }

    /// Ô mới chỉ được dò ra sau vài chục ms, trong khi người dùng có thể gõ ngay: đoán trước từ phím tắt quen thuộc.
    private func guessFocus(_ s: inout State, keyCode: Int, modifiers: UInt64) {
        guard modifiers == CGEventFlags.maskCommand.rawValue else { return }
        if keyCode == KeyCode.space {
            s.focus = .launcher
            s.caretMovedInLauncher = false
        } else if s.kind == .browser, KeyCode.addressBarShortcuts.contains(keyCode) {
            s.focus = .addressBar
        } else {
            return
        }
        s.focusIsGuess = true
        if s.applyConfig() { s.engine.reset() }
    }

    private func emit(_ result: EngineResult, options: EventSender.Options, event: CGEvent, proxy: CGEventTapProxy?) -> Unmanaged<CGEvent>? {
        if result.isEmpty { return result.passthrough ? Unmanaged.passUnretained(event) : nil }
        if let template = result.template {
            return type(template, replacing: result.backspaces, options: options, event: event, proxy: proxy)
        }
        sender.send(backspaces: result.backspaces, text: result.text, proxy: proxy, options: options)
        if locked({ $0.settings.debugLog }) {
            logger.debug("emit backspaces=\(result.backspaces) chars=\(result.text.count) passthrough=\(result.passthrough)")
        }
        if result.passthrough { sender.repost(event, proxy: proxy) }
        return nil
    }

    /// Gõ nội dung gõ tắt có biến, nhiều dòng hoặc vị trí con trỏ.
    private func type(_ template: String, replacing backspaces: Int, options: EventSender.Options,
                      event: CGEvent, proxy: CGEventTapProxy?) -> Unmanaged<CGEvent>? {
        let charset = locked { $0.engine.config.charset }
        let output = MacroTemplate.resolve(template, clipboard: readClipboard)
        var pending = backspaces
        for (i, line) in output.text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            // ⇧Return: xuống dòng mà không gửi tin trong các ứng dụng chat.
            if i > 0 { sender.press(KeyCode.returnKey, flags: .maskShift, count: 1, proxy: proxy) }
            sender.send(backspaces: pending, text: charset.encode(String(line)), proxy: proxy, options: options)
            pending = 0
        }
        guard let after = output.afterCursor else {
            sender.repost(event, proxy: proxy)
            return nil
        }
        // Con trỏ đã nằm giữa nội dung nên phím kích hoạt (dấu cách, Return) không còn chỗ hợp lý để gõ ra.
        sender.press(KeyCode.leftArrow, flags: [], count: charset.encode(after).count, proxy: proxy)
        return nil
    }

    /// Ký tự thực sự được tạo ra bởi phím (đã tính bố cục bàn phím, Shift, CapsLock).
    static func typedCharacter(_ event: CGEvent) -> Character? {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &buffer)
        guard length > 0 else { return nil }
        let string = String(utf16CodeUnits: buffer, count: length)
        guard string.count == 1, let ch = string.first,
              let scalar = ch.unicodeScalars.first, scalar.value >= 0x20, scalar.value != 0x7F,
              !(0xF700...0xF8FF).contains(scalar.value) else { return nil }
        return ch
    }
}
