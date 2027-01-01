import Foundation

public struct EngineConfig: Equatable, Sendable {
    public var method: InputMethod = .telex
    public var charset: Charset = .unicode
    /// Đặt dấu kiểu mới (hoà, thuý) thay vì kiểu cũ (hòa, thúy).
    public var modernTone = true
    /// Cho phép bỏ dấu/áp dấu phụ ở bất kỳ vị trí nào trong từ (vd. `tieengs`, `tungw`).
    public var freeMarking = true
    /// Không biến đổi khi phụ âm đầu không hợp lệ (vd. `class`, `show`).
    public var spellCheck = true
    /// Khi ngắt từ, nếu từ không hợp lệ thì khôi phục đúng các phím đã gõ (vd. `windows`).
    public var autoRestore = true
    public var autoCapitalize = false
    /// Cho phép z, f, w, j làm phụ âm đầu.
    public var allowZFWJ = false
    /// Phím `w` đứng một mình thành `ư` (Telex).
    public var wAsU = true
    public var macroEnabled = true
    public var macroKeepCase = true

    public init() {}
}

private enum CapState { case none, afterPunct, armed }

/// Bộ máy gõ tiếng Việt: nhận từng ký tự, trả về thao tác xóa/gõ cần thực hiện.
public final class Engine {
    public var config: EngineConfig
    public var macros = MacroTable()
    /// Ứng dụng biết xử lý `EngineResult.template`; tắt thì nội dung gõ tắt luôn được gõ ra nguyên văn.
    public var expandsTemplates = false
    /// Từ (viết thường) người dùng muốn luôn giữ đúng như phím đã gõ, kể cả khi trùng từ tiếng Việt.
    public var keepWords: Set<String> = []

    private var chars: [VChar] = []
    private var tone: Tone = .none
    private var raw: [Character] = []
    private var undone = Set<Character>()
    private var rawReliable = true
    /// Văn bản (đã mã hóa theo bảng mã đích) của từ hiện tại đang có trên màn hình.
    private var onScreen = ""
    private var capState: CapState = .none
    private var form: WordForm = .automatic
    /// Từ vừa gõ xong và các ký tự ngắt gõ sau nó, để xóa dấu cách là gõ tiếp được.
    private var previous: (word: Word, breaks: String)?

    /// Cách hiện từ đang gõ.
    private enum WordForm {
        /// Ghép dấu bình thường, khi ngắt từ có thể tự khôi phục.
        case automatic
        /// Người dùng đã chọn bản có dấu: không tự khôi phục nữa.
        case vietnamese
        /// Đã tự khôi phục phím gốc: gõ thêm chữ cái vẫn giữ nguyên.
        case restored
        /// Người dùng đã chọn phím gốc.
        case typedKeys

        var isLiteral: Bool { self == .restored || self == .typedKeys }
    }

    private struct Word {
        var chars: [VChar], tone: Tone, raw: [Character], undone: Set<Character>, rawReliable: Bool, onScreen: String, form: WordForm
    }

    private var word: Word {
        get { Word(chars: chars, tone: tone, raw: raw, undone: undone, rawReliable: rawReliable, onScreen: onScreen, form: form) }
        set {
            (chars, tone, raw, undone) = (newValue.chars, newValue.tone, newValue.raw, newValue.undone)
            (rawReliable, onScreen, form) = (newValue.rawReliable, newValue.onScreen, newValue.form)
        }
    }

    public init(config: EngineConfig = EngineConfig()) {
        self.config = config
    }

    // MARK: Trạng thái

    /// Từ đang gõ (Unicode), phục vụ debug/test.
    public var currentWord: String { renderUnicode() }
    public var hasPendingWord: Bool { !chars.isEmpty }

    /// Xóa bộ đệm: dùng khi click chuột, đổi ứng dụng, phím mũi tên, ⌘/⌃ + phím…
    public func reset() {
        resetWord()
        previous = nil
        capState = .none
    }

    private func resetWord() {
        chars.removeAll()
        tone = .none
        raw.removeAll()
        undone.removeAll()
        rawReliable = true
        onScreen = ""
        form = .automatic
    }

    // MARK: Xử lý phím

    /// Xử lý một ký tự người dùng gõ (đã tính Shift/CapsLock).
    public func process(_ input: Character) -> EngineResult {
        var key = input
        let isASCIILetter = input.isASCII && input.isLetter

        if form.isLiteral {
            guard isASCIILetter else { return processBreak(input) }
            appendLiteral(input)
            raw.append(input)
            onScreen += config.charset.encode(String(input))
            return .pass
        }

        if isASCIILetter, chars.isEmpty, capState == .armed {
            key = Character(input.uppercased())
            capState = .none
        } else if isASCIILetter, capState != .none {
            capState = .none
        }

        let lower = Character(key.lowercased())
        if let action = config.method.action(for: lower), !undone.contains(lower) {
            let backup = (chars, tone, undone)
            if apply(action, key: key) {
                raw.append(key)
                return refresh(typed: input)
            }
            (chars, tone, undone) = backup
        }

        guard isASCIILetter else { return processBreak(input) }
        appendLiteral(key)
        completeHorn()
        raw.append(key)
        return refresh(typed: input)
    }

    /// Xử lý phím ngắt từ (dấu cách, Enter, Tab, dấu câu…). Phần thay thế (nếu có) phải được gõ
    /// trước khi chuyển tiếp phím gốc.
    public func processBreak(_ input: Character) -> EngineResult {
        var result = EngineResult.pass
        // Chỉ nhớ từ khi ký tự ngắt nằm cùng dòng và xóa được bằng đúng một Backspace.
        let resumable = input.unicodeScalars.count == 1 && (" "..."~").contains(input)
        if !chars.isEmpty {
            var expanded = false
            if form == .automatic {
                if config.macroEnabled, let expansion = macroExpansion() {
                    result = expandsTemplates && MacroTemplate.isTemplate(expansion)
                        ? EngineResult(backspaces: onScreen.count, text: "", passthrough: true, template: expansion)
                        : replace(with: expansion)
                    expanded = true
                } else if rawReliable, isKeptWord || (config.autoRestore && shouldRestore()) {
                    result = replace(with: String(raw))
                    showTypedKeys(as: .restored)
                }
            }
            previous = resumable && !expanded ? (word, String(input)) : nil
        } else if resumable {
            previous?.breaks.append(input)
        } else {
            previous = nil
        }
        resetWord()
        updateCapState(afterBreak: input)
        return result
    }

    /// Người dùng nhấn Backspace (phím vẫn được chuyển tiếp tới ứng dụng).
    public func backspace() {
        guard !chars.isEmpty else {
            backspaceOverBreak()
            return
        }
        if !config.charset.singleBackspacePerLetter {
            resetWord()
            previous = nil
            return
        }
        if form.isLiteral {
            backspaceInTypedKeys()
            return
        }
        // Sau một lần Backspace màn hình có thể khác bản dựng lại (thương ⌫⌫ còn "thươ", dựng lại là "thuơ"):
        // chỉ chuẩn hóa `ươ` → `uơ` khi màn hình đang thật sự hiện như vậy.
        if onScreen == config.charset.encode(renderUnicode()) { chars = displayChars() }
        chars.removeLast()
        if chars.isEmpty {
            resetWord()
            return
        }
        onScreen.removeLast()
        if !chars.contains(where: { $0.isVowel }) { tone = .none }
        if rawReliable, let typed = typedKeysForCurrentWord() {
            // Xóa luôn chữ đã gõ lặp để hủy dấu thì việc hủy cũng hết hiệu lực.
            (raw, undone) = typed
        } else {
            raw = chars.map { $0.upper ? Character($0.base.uppercased()) : $0.base }
            // Phần còn lại không có dấu nào thì chính nó là chuỗi phím; nếu có dấu thì không biết chắc đã gõ thế nào.
            rawReliable = tone == .none && chars.allSatisfy { $0.mark == .none }
        }
    }

    /// Xóa ký tự ngắt ngay sau từ vừa gõ: hết ký tự ngắt thì quay lại gõ tiếp từ đó (`tieng ⌫s` → `tiếng`).
    private func backspaceOverBreak() {
        guard var p = previous else { return }
        p.breaks.removeLast()
        capState = .none
        if p.breaks.isEmpty {
            previous = nil
            word = p.word
        } else {
            previous = p
            p.breaks.forEach(updateCapState(afterBreak:))
        }
    }

    private func backspaceInTypedKeys() {
        chars.removeLast()
        raw.removeLast()
        onScreen.removeLast()
        if raw.isEmpty {
            resetWord()
            return
        }
        // Từ tự khôi phục vì gõ nhầm (`hocx ⌫⌫j`): khi phần còn lại không khác phím gốc thì ghép dấu lại như thường.
        guard form == .restored else { return }
        let replay = replaying(raw)
        if replay.renderUnicode() == String(raw) { adopt(replay, form: .automatic) }
    }

    private func replaying(_ keys: [Character]) -> Engine {
        let replay = Engine(config: config)
        for k in keys { _ = replay.process(k) }
        return replay
    }

    private func adopt(_ other: Engine, form newForm: WordForm) {
        (chars, tone, undone, form) = (other.chars, other.tone, other.undone, newForm)
    }

    /// Chuyển từ hiện tại sang hiện đúng các phím đã gõ.
    private func showTypedKeys(as newForm: WordForm) {
        chars = raw.map { VChar(base: Character($0.lowercased()), upper: $0.isUppercase) }
        tone = .none
        undone.removeAll()
        onScreen = config.charset.encode(String(raw))
        form = newForm
    }

    // MARK: Đổi từ vừa gõ

    /// Đổi từ đang gõ (hoặc từ vừa gõ xong) giữa bản có dấu và đúng các phím đã gõ: `dât` ⇄ `data`.
    /// nil nếu không có từ nào để đổi hoặc hai bản giống nhau.
    public func toggleLastWord() -> EngineResult? {
        let finished = chars.isEmpty ? previous : nil
        if let finished { word = finished.word }
        guard !chars.isEmpty else { return nil }
        let before = onScreen
        if form.isLiteral {
            let replay = replaying(raw)
            if replay.renderUnicode() != String(raw) {
                adopt(replay, form: .vietnamese)
                onScreen = config.charset.encode(renderUnicode())
            }
        } else if rawReliable, String(raw) != renderUnicode() {
            showTypedKeys(as: .typedKeys)
        }
        let after = onScreen, tail = finished?.breaks ?? ""
        if finished != nil {
            previous = (word, tail)
            resetWord()
        }
        guard after != before else { return nil }
        let change = diff(from: before + tail, to: after + tail)
        return EngineResult(backspaces: change.backspaces, text: change.text, passthrough: false)
    }

    /// Chuỗi phím gốc của phần từ còn lại sau khi xóa chữ cuối: bỏ bớt một hoặc hai phím đã gõ (chữ cái và phím dấu của nó)
    /// sao cho gõ lại ra đúng từ hiện tại. nil nếu không tìm được.
    private func typedKeysForCurrentWord() -> (raw: [Character], undone: Set<Character>)? {
        let target = renderUnicode()
        let replay = Engine(config: config)
        func matches(_ keys: [Character]) -> Bool {
            replay.reset()
            for k in keys { _ = replay.process(k) }
            return replay.tone == tone && replay.renderUnicode() == target
        }
        for i in raw.indices.reversed() {
            var keys = raw
            keys.remove(at: i)
            if matches(keys) { return (keys, replay.undone) }
        }
        guard raw.count <= 12 else { return nil }
        for j in raw.indices.reversed() {
            for i in raw.indices.prefix(j).reversed() {
                var keys = raw
                keys.remove(at: j)
                keys.remove(at: i)
                if matches(keys) { return (keys, replay.undone) }
            }
        }
        return nil
    }

    // MARK: Áp dụng hành động

    private func apply(_ action: KeyAction, key: Character) -> Bool {
        switch action {
        case .tone(let t): return applyTone(t, key: key)
        case .clearTone:
            guard tone != .none else { return false }
            tone = .none
            return true
        case .doubleVowel(let v): return applyDoubleVowel(v, key: key)
        case .doubleD: return applyDoubleD(key: key)
        case .w: return applyHornBreve(.w, key: key)
        case .circumflex: return applyCircumflex(key: key)
        case .horn: return applyHornBreve(.horn, key: key)
        case .breve: return applyHornBreve(.breve, key: key)
        case .stroke: return applyStroke(key: key)
        }
    }

    private func appendLiteral(_ key: Character) {
        let s = String(key)
        chars.append(VChar(base: Character(s.lowercased()), upper: key.isUppercase))
    }

    /// Tiếng Việt không có vần `ưo`: gõ `o` sau `ư` là muốn `ươ` (dduwocj → được, nguwoif → người).
    /// Không áp dụng cho `ư` sinh từ phím `w` đứng một mình, vì đó thường là từ tiếng Anh (two, word).
    private func completeHorn() {
        let n = chars.count
        guard n >= 2, chars[n - 1].base == "o", chars[n - 2].base == "u", chars[n - 2].mark == .horn, !chars[n - 2].fromW, spellGate() else { return }
        chars[n - 1].mark = .horn
        chars[n - 1].autoHorn = true
    }

    private func spellGate() -> Bool {
        !config.spellCheck || SpellChecker.initialIsValid(chars, allowForeign: config.allowZFWJ)
    }

    private func undo(_ key: Character) -> Bool {
        appendLiteral(key)
        undone.insert(Character(String(key).lowercased()))
        return true
    }

    private func applyTone(_ t: Tone, key: Character) -> Bool {
        guard chars.contains(where: { $0.isVowel }), spellGate() else { return false }
        if !config.freeMarking, let last = chars.last, !last.isVowel { return false }
        if tone == t {
            // Chỉ hoàn tác khi gõ lặp phím dấu ngay liền sau (ss, ff…). Lặp cách xa (response, order) là chữ thường,
            // để nguyên ký tự rồi khôi phục khi ngắt từ.
            guard let previous = raw.last, Character(previous.lowercased()) == Character(String(key).lowercased()) else { return false }
            tone = .none
            return undo(key)
        }
        tone = t
        return true
    }

    private func applyDoubleVowel(_ v: Character, key: Character) -> Bool {
        guard let last = chars.last, spellGate() else { return false }
        guard last.base == v else {
            // Gõ dấu mũ sau phụ âm cuối / nguyên âm khác: nhapa → nhâp, cuoio → cuôi, tiene → tiên.
            guard config.freeMarking, let i = nucleusIndex(of: v), chars[i].mark == .none else { return false }
            chars[i].mark = .circumflex
            // Chỉ khi ra vần hợp lệ: ngoeo (ngoèo) không thành "ngôe".
            guard SpellChecker.isValid(chars, tone: .none, allowForeign: config.allowZFWJ) else {
                chars[i].mark = .none
                return false
            }
            return true
        }
        switch last.mark {
        case .circumflex:
            chars[chars.count - 1].mark = .none
            return undo(key)
        case .none:
            chars[chars.count - 1].mark = .circumflex
            return true
        default:
            return false
        }
    }

    private func applyDoubleD(key: Character) -> Bool {
        guard let last = chars.last, spellGate() else { return false }
        guard last.base == "d" else {
            // Gõ d thứ hai sau nguyên âm: dud → đu, dudowcj → được.
            guard config.freeMarking, chars.count >= 2, chars[0].base == "d", chars[0].mark == .none,
                  nucleusRange() != nil else { return false }
            chars[0].mark = .stroke
            return true
        }
        if last.mark == .stroke {
            chars[chars.count - 1].mark = .none
            return undo(key)
        }
        guard last.mark == .none else { return false }
        chars[chars.count - 1].mark = .stroke
        return true
    }

    private func applyStroke(key: Character) -> Bool {
        guard spellGate() else { return false }
        let idx: Int?
        if config.freeMarking {
            idx = chars.first?.base == "d" ? 0 : nil
        } else {
            idx = chars.last?.base == "d" ? chars.count - 1 : nil
        }
        guard let i = idx else { return false }
        if chars[i].mark == .stroke {
            chars[i].mark = .none
            return undo(key)
        }
        chars[i].mark = .stroke
        return true
    }

    private func applyCircumflex(key: Character) -> Bool {
        guard spellGate(), let i = targetIndex(in: ["a", "e", "o"]) else { return false }
        if chars[i].mark == .circumflex {
            chars[i].mark = .none
            return undo(key)
        }
        chars[i].mark = .circumflex
        return true
    }

    private enum HornKind { case w, horn, breve }

    private func applyHornBreve(_ kind: HornKind, key: Character) -> Bool {
        guard spellGate() else { return false }

        if kind == .w, let last = chars.last, last.fromW {
            chars.removeLast()
            return undo(key)
        }

        if kind != .breve, let i = uoPairIndex() {
            let u = chars[i], o = chars[i + 1]
            if o.autoHorn {
                chars[i + 1].autoHorn = false
                return true
            }
            if u.mark == .horn, o.mark == .horn {
                chars[i].mark = .none
                chars[i + 1].mark = .none
                return undo(key)
            }
            if o.mark != .circumflex {
                chars[i].mark = .horn
                chars[i + 1].mark = .horn
                return true
            }
        }

        // Cụm "ua" (không sau q): w móc vào u → mưa, nữa, cửa (không phải "uă").
        if kind != .breve, let r = nucleusRange(), r.count == 2,
           chars[r.lowerBound].base == "u", chars[r.lowerBound + 1].base == "a",
           chars[r.lowerBound + 1].mark == .none,
           !(r.lowerBound > 0 && chars[r.lowerBound - 1].base == "q") {
            let i = r.lowerBound
            if chars[i].mark == .horn {
                chars[i].mark = .none
                return undo(key)
            }
            chars[i].mark = .horn
            return true
        }

        let allowed: Set<Character>
        switch kind {
        case .w: allowed = ["a", "o", "u"]
        case .horn: allowed = ["o", "u"]
        case .breve: allowed = ["a"]
        }
        if let i = targetIndex(in: allowed) {
            let want: Mark = chars[i].base == "a" ? .breve : .horn
            if chars[i].mark == want {
                chars[i].mark = .none
                return undo(key)
            }
            chars[i].mark = want
            return true
        }

        if kind == .w, config.wAsU, !chars.contains(where: { $0.isVowel }) {
            chars.append(VChar(base: "u", mark: .horn, upper: key.isUppercase, fromW: true))
            return true
        }
        return false
    }

    /// Cụm nguyên âm duy nhất của từ, chỉ khi phần sau nó là phụ âm cuối hợp lệ (hoặc trống).
    /// Từ có hai cụm nguyên âm (banana, data…) không phải âm tiết tiếng Việt → nil.
    private func nucleusRange() -> Range<Int>? {
        guard let start = chars.firstIndex(where: { $0.isVowel }) else { return nil }
        var end = start
        while end < chars.count, chars[end].isVowel { end += 1 }
        // "gi", "qu": nguyên âm đầu thuộc phụ âm đầu nhưng vẫn nằm trong cụm, không ảnh hưởng.
        let tail = String(chars[end...].map { $0.base })
        guard ["", "c", "ch", "m", "n", "ng", "nh", "p", "t"].contains(tail) else { return nil }
        return start..<end
    }

    /// Vị trí nguyên âm `v` (gần cuối nhất) trong cụm nguyên âm của từ.
    private func nucleusIndex(of v: Character) -> Int? {
        guard let r = nucleusRange() else { return nil }
        return r.reversed().first { chars[$0].base == v }
    }

    /// Chỉ số của `u` trong cặp `uo` (không tính `qu`) để gõ `ươ`.
    private func uoPairIndex() -> Int? {
        guard chars.count >= 2 else { return nil }
        for i in 0..<(chars.count - 1) where chars[i].base == "u" && chars[i + 1].base == "o" {
            if i > 0, chars[i - 1].base == "q" { continue }
            return i
        }
        return nil
    }

    /// Ký tự gần cuối nhất thuộc `allowed` (u sau q bị bỏ qua). Khi tắt bỏ dấu tự do phải là ký tự cuối.
    private func targetIndex(in allowed: Set<Character>) -> Int? {
        for i in stride(from: chars.count - 1, through: 0, by: -1) {
            let c = chars[i]
            guard allowed.contains(c.base) else { continue }
            if c.base == "u", i > 0, chars[i - 1].base == "q" { continue }
            if !config.freeMarking, i != chars.count - 1 { return nil }
            return i
        }
        return nil
    }

    // MARK: Dựng kết quả

    /// `ươ` ở cuối từ (chưa có phụ âm cuối) hiển thị là `uơ` như trong "thuở", "huơ";
    /// khi gõ thêm phụ âm cuối hoặc nguyên âm thì `u` lại có móc ("thương", "người").
    private func displayChars() -> [VChar] {
        var out = chars
        let n = out.count
        if n >= 2, out[n - 1].base == "o", out[n - 1].mark == .horn,
           out[n - 2].base == "u", out[n - 2].mark == .horn,
           !(n >= 3 && out[n - 3].base == "q") {
            out[n - 2].mark = .none
        }
        return out
    }

    private func renderUnicode() -> String {
        let display = displayChars()
        let position = ToneMarker.position(display, modern: config.modernTone)
        var out = ""
        for (i, c) in display.enumerated() {
            out += c.unicode(tone: i == position ? tone : .none)
        }
        return out
    }

    private func refresh(typed: Character) -> EngineResult {
        let new = config.charset.encode(renderUnicode())
        let result = diff(from: onScreen, to: new)
        onScreen = new
        if result.backspaces == 0, result.text == String(typed) {
            return .pass
        }
        return EngineResult(backspaces: result.backspaces, text: result.text, passthrough: false)
    }

    private func diff(from old: String, to new: String) -> (backspaces: Int, text: String) {
        let a = Array(old), b = Array(new)
        var common = 0
        while common < a.count, common < b.count, a[common] == b[common] { common += 1 }
        return (a.count - common, String(b[common...]))
    }

    private func replace(with text: String) -> EngineResult {
        let encoded = config.charset.encode(text)
        let result = diff(from: onScreen, to: encoded)
        if result.backspaces == 0, result.text.isEmpty { return .pass }
        return EngineResult(backspaces: result.backspaces, text: result.text, passthrough: true)
    }

    private func macroExpansion() -> String? {
        guard !macros.isEmpty else { return nil }
        return macros.expand(String(raw), keepCase: config.macroKeepCase)
    }

    private var isKeptWord: Bool {
        guard !keepWords.isEmpty else { return false }
        let typed = String(raw)
        return keepWords.contains(typed.lowercased()) && typed != renderUnicode()
    }

    /// Nạp sẵn từ điển (vài ms) để phím ngắt từ đầu tiên không phải chờ.
    public static func preload() { _ = (EnglishWords.plain.count, EnglishWords.doubled.count) }

    private func shouldRestore() -> Bool {
        let typed = String(raw)
        if typed == renderUnicode() { return false }
        let lower = typed.lowercased()
        if EnglishWords.plain.contains(lower) { return true }
        // Đã hủy dấu (tesst → test) là cố ý, trừ khi chuỗi phím đúng là một từ tiếng Anh có chữ lặp (issue, error).
        if !undone.isEmpty { return EnglishWords.containsDoubled(lower) }
        return !SpellChecker.isValid(displayChars(), tone: tone, allowForeign: config.allowZFWJ)
    }

    private func updateCapState(afterBreak ch: Character) {
        guard config.autoCapitalize else { capState = .none; return }
        switch ch {
        case ".", "!", "?": capState = .afterPunct
        case " ": capState = capState == .afterPunct ? .armed : (capState == .armed ? .armed : .none)
        case "\n", "\r": capState = .armed
        case "\t": break
        default: capState = .none
        }
    }
}
