import XCTest
@testable import VietEngine

/// Lỗi phát hiện khi gõ thử văn bản dài (stress test).
final class RegressionTests: EngineTestCase {
    func testRepeatedToneKeyFarApartIsLiteral() {
        check([
            ("response ", "response "), ("order ", "order "), ("p99 response time ", "p99 response time "),
            ("user_profile_v2 ", "user_profile_v2 "), ("order-service#409 ", "order-service#409 "),
        ])
    }

    func testAdjacentRepeatStillUndoes() {
        check([("ass ", "as "), ("tieengss ", "tiêngs "), ("ddd ", "dd "), ("aaa ", "aa ")])
    }

    /// Gõ nhanh: dấu mũ / d / w gõ sau (lấy từ vết gõ thật của người dùng).
    func testLateModifiersFromRealTyping() {
        check([
            ("nhapaj ", "nhập "), ("chamaj ", "chậm "), ("loiox ", "lỗi "), ("cuoios ", "cuối "),
            ("dudowcj ", "được "), ("nuawx ", "nữa "), ("nuasw ", "nứa "), ("muaw ", "mưa "),
            ("cuarw ", "cửa "), ("tienge ", "tiêng "), ("vietej ", "việt "), ("dud ", "đu "),
            ("quaw ", "quă "), ("banana ", "banana "), ("home ", "home "), ("muaww ", "muaw "),
            ("ngoaawfn ngoeof ", "ngoằn ngoèo "), ("khoeo ", "khoeo "),
        ])
    }

    func testLoanSyllablesWithFinalK() {
        check([("DDAWKS LAWKS ", "ĐẮK LẮK "), ("ddawks lawks ", "đắk lắk "), ("Ddawks ", "Đắk ")])
    }

    /// Từ tiếng Anh có phím dấu lặp đôi được trả lại đủ chữ khi ngắt từ.
    func testEnglishWordsWithDoubledToneKeysAreRestored() {
        check([
            ("issue ", "issue "), ("error ", "error "), ("array ", "array "), ("tomorrow ", "tomorrow "),
            ("password ", "password "), ("Issue, ", "Issue, "), ("ERROR ", "ERROR "), ("issues ", "issues "),
            ("assigned ", "assigned "), ("passing ", "passing "), ("issuing ", "issuing "),
        ])
        for word in EnglishWords.doubled.sorted() { check([(word + " ", word + " ")]) }
    }

    /// Cố ý gõ lặp để hủy dấu vẫn phải giữ nguyên tác dụng.
    func testDeliberateUndoIsKept() {
        check([
            ("tesst ", "test "), ("iss ", "is "), ("ass ", "as "), ("off ", "of "), ("hiss ", "his "), ("passs ", "pass "),
            ("lisst ", "list "), ("carr ", "car "), ("tieengss ", "tiêngs "), ("dataa ", "dataa "),
        ])
        check([("issue ", "isue ")]) { $0.autoRestore = false }
    }

    /// Sửa từ bằng Backspace rồi gõ tiếp không làm mất khả năng khôi phục tiếng Anh.
    func testRestoreStillWorksAfterBackspace() {
        check([
            ("serc\u{8}ver ", "server "), ("windoe\u{8}ws ", "windows "), ("windowss\u{8}\u{8}ows ", "windows "),
            ("Serc\u{8}ver ", "Server "), ("iss\u{8}\u{8}ssue ", "ssue "), ("isst\u{8}ue ", "issue "),
        ])
    }

    func testVietnameseAfterBackspace() {
        check([
            ("tieengs\u{8}\u{8}t ", "tiết "), ("chaof\u{8}o ", "chào "), ("dduowcj\u{8}ng ", "đượng "),
            ("thuowng\u{8}\u{8}r ", "thuở "), ("thuowng\u{8}\u{8}\u{8} ", "thư "), ("thuowng\u{8}\u{8}\u{8}s ", "thứ "),
            ("hoanf\u{8} ", "hoà "), ("vieetj\u{8}\u{8}\u{8}ieetj ", "việt "),
        ])
        check([("hoanf\u{8} ", "hoà "), ("hoanf\u{8}s ", "hóa ")]) { $0.modernTone = false }
    }

    /// Xóa dấu cách sau từ vừa gõ rồi gõ tiếp dấu hoặc chữ cái.
    func testResumePreviousWord() {
        check([
            ("tieng \u{8}s ", "tiengs "), ("tieeng \u{8}s ", "tiếng "),
            ("vieet  \u{8}\u{8}j ", "việt "), ("vieet, \u{8}\u{8}j ", "việt "), ("toi viet \u{8}ej ", "toi việt "),
            ("vieet a\u{8}\u{8}j ", "việt "), ("tieengs \u{8}\u{8} ", "tiến "), ("vieet\n\u{8}j ", "viêtj "),
            ("windows \u{8}s ", "windowss "), ("hocx \u{8}\u{8}j ", "học "), ("tesst \u{8}s ", "tests "),
        ])
        check([("vieet \u{8}j ", Charset.vniWindows.encode("việt") + " ")]) { $0.charset = .vniWindows }
        check([("chao. \u{8} ban ", "chao. Ban "), ("chao. \u{8}\u{8} ban ", "chao ban ")]) { $0.autoCapitalize = true }
    }

    private func toggled(_ keys: String, then more: String = "", macros: [String: String] = [:]) -> String {
        let t = Typist(macros: MacroTable(entries: macros))
        t.type(keys)
        t.toggleLastWord()
        t.type(more)
        return t.screen
    }

    func testToggleLastWord() {
        XCTAssertEqual(toggled("data "), "dât ", "từ điển đã trả lại data, đổi lại ra bản có dấu")
        XCTAssertEqual(toggled("car "), "car ")
        XCTAssertEqual(toggled("keep"), "keep")
        XCTAssertEqual(toggled("keep", then: "s "), "keeps ")
        XCTAssertEqual(toggled("off, "), "off, ")
        XCTAssertEqual(toggled("Test.", then: " tieengs "), "Test. tiếng ")
        XCTAssertEqual(toggled("windows "), "ưindớ ", "đổi được cả từ đã tự khôi phục")
        XCTAssertEqual(toggled("windows", then: " "), "windows ")
        XCTAssertEqual(toggled("xin "), "xin ", "không có gì để đổi")
        XCTAssertEqual(toggled("vn ", macros: ["vn": "Việt Nam"]), "Việt Nam ")

        let t = Typist()
        t.type("data ")
        t.toggleLastWord()
        XCTAssertEqual(t.screen, "dât ")
        t.type("\u{8}j ")
        XCTAssertEqual(t.screen, "dật ")
        t.type("windows ")
        t.toggleLastWord()
        t.type("\u{8} ")
        XCTAssertEqual(t.screen, "dật ưindớ ", "bản người dùng đã chọn không bị tự khôi phục lại")
        t.engine.reset()
        XCTAssertNil(t.engine.toggleLastWord())
    }

    func testEnglishDictionary() {
        for word in EnglishWords.plain.sorted() { check([(word + " ", word + " ")]) }
        check([("Data, KEEP photo ", "Data, KEEP photo "), ("across address mattress ", "across address mattress ")])
        // Nhập nhằng thì vẫn ưu tiên tiếng Việt.
        check([("car ", "cả "), ("list ", "lít "), ("pow mu ", "pơ mu "), ("Pacs Bos ", "Pác Bó "), ("sins thaauf ", "sín thầu ")])
        check([("data ", "dât ")]) { $0.autoRestore = false }
    }

    /// Không từ tiếng Việt nào trong bộ ngữ liệu có chuỗi phím trùng từ điển tiếng Anh, kể cả khi gõ dấu ở cuối từ.
    func testDictionaryNeverTouchesVietnamese() {
        for word in Set(CorpusTests.words) {
            let keys = CorpusTests.telexKeys(for: word)
            XCTAssertFalse(EnglishWords.plain.contains(keys) || EnglishWords.containsDoubled(keys), "\(word): \(keys)")
        }
    }

    func testKeepWords() {
        let t = Typist()
        t.engine.keepWords = ["car", "test"]
        t.type("car Test cary tesst ")
        XCTAssertEqual(t.screen, "car Test cảy test ")
        t.engine.config.autoRestore = false
        t.type("car ")
        XCTAssertTrue(t.screen.hasSuffix(" car "), "danh sách riêng không phụ thuộc tự khôi phục")
    }

    /// Chỉ gõ móc cho `u`, chữ `o` theo sau tự thành `ơ` (người dùng gõ `dduwocj` trong Spotlight).
    func testHornOnUCompletesFollowingO() {
        check([
            ("dduwocj ", "được "), ("nguwoif ", "người "), ("thuwongf ", "thường "), ("nuwocs ", "nước "), ("truwongf ", "trường "),
            ("huwou ", "hươu "), ("tuwoij ", "tượi "), ("thuwor ", "thuở "), ("DDUWOCJ ", "ĐƯỢC "), ("dduwocj\u{8}ng ", "đượng "),
            // Các cách gõ cũ không đổi.
            ("dduwowcj ", "được "), ("dduowcj ", "được "), ("nguwowif ", "người "), ("uwowi ", "ươi "), ("thuwowng ", "thương "),
            // Từ tiếng Anh có w không bị ảnh hưởng.
            ("two ", "two "), ("word ", "word "), ("work ", "work "), ("would ", "would "), ("world ", "world "), ("sword ", "sword "),
        ])
        check([("d9u7oc5 ", "được "), ("ngu7oi2 ", "người "), ("ngu7o7i2 ", "người "), ("thu7o7ng2 ", "thường ")]) { $0.method = .vni }
    }
}
