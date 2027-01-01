import XCTest
@testable import VietEngine

final class TextToolsTests: XCTestCase {
    func testTextTools() {
        XCTAssertEqual(TextTools.removeDiacritics("Đường phố Hà Nội, người ơi! café ñ"), "Duong pho Ha Noi, nguoi oi! cafe n")
        XCTAssertEqual(TextTools.removeDiacritics("Việt".decomposedStringWithCanonicalMapping), "Viet")
        XCTAssertEqual(TextTools.removeDiacritics("日本 が"), "日本 が")
        XCTAssertEqual(TextTools.slug("  Hà Nội, mùa thu 2026! "), "ha-noi-mua-thu-2026")
        XCTAssertEqual(TextTools.titleCase("nguyễn VĂN an, tp. hồ chí minh"), "Nguyễn Văn An, Tp. Hồ Chí Minh")
        XCTAssertEqual(TextTools.sentenceCase("XIN CHÀO. hôm nay 3.5 độ! vào vnexpress.net\nđược"), "Xin chào. Hôm nay 3.5 độ! Vào vnexpress.net\nĐược")
        XCTAssertEqual(TextTools.uppercase("đặng"), "ĐẶNG")
    }

    private let noon = Date(timeIntervalSince1970: 1_798_779_900)  // 01/01/2027 05:05 UTC, thứ Sáu
    private func resolve(_ t: String, clipboard: String = "") -> MacroTemplate.Output {
        MacroTemplate.resolve(t, now: noon, timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!) { clipboard }
    }

    func testTemplates() {
        XCTAssertEqual(resolve("Ngày {ngày} lúc {GIỜ}").text, "Ngày 01/01/2027 lúc 12:05")
        XCTAssertEqual(resolve("{thứ}").text.lowercased(), "thứ sáu")
        XCTAssertEqual(resolve("[{clipboard}]", clipboard: "a\r\nb").text, "[a\nb]")
        XCTAssertEqual(resolve("<b>{con trỏ}</b>"), .init(text: "<b></b>", afterCursor: "</b>"))
        XCTAssertEqual(resolve("{khác} {").text, "{khác} {")
        XCTAssertTrue(MacroTemplate.isTemplate("a\nb") && MacroTemplate.isTemplate("{date}"))
        XCTAssertFalse(MacroTemplate.isTemplate("Việt Nam") || MacroTemplate.isTemplate("{ x }") || MacroTemplate.isTemplate("}{"))
        // Nội dung clipboard trông giống biến thì không được hiểu là biến.
        XCTAssertEqual(resolve("{clipboard}", clipboard: "{ngày}").text, "{ngày}")
    }

    func testEngineReturnsTemplateOnlyWhenSupported() {
        let e = Engine()
        e.macros = MacroTable(entries: ["hn": "{ngày}", "vn": "Việt Nam"])
        for c in "hn" { _ = e.process(c) }
        XCTAssertEqual(e.process(" "), EngineResult(backspaces: 2, text: "{ngày}", passthrough: true))
        e.expandsTemplates = true
        for c in "hn" { _ = e.process(c) }
        XCTAssertEqual(e.process(" "), EngineResult(backspaces: 2, text: "", passthrough: true, template: "{ngày}"))
        for c in "vn" { _ = e.process(c) }
        XCTAssertEqual(e.process(" ").text, "Việt Nam")
    }

    func testMacroFiles() {
        let table = MacroTable(entries: ["ky": "Trân trọng,\nAn", "gio": "{giờ}", "url": "https://a.vn:80"])
        XCTAssertEqual(MacroTable.parse(text: table.exportText()), table)
        let unikey = ";DO NOT DELETE THIS LINE*** version=1 ***\r\nvn:Việt Nam\r\nhn:Hà Nội\r\n"
        let want = MacroTable(entries: ["vn": "Việt Nam", "hn": "Hà Nội"])
        XCTAssertEqual(MacroTable.parse(data: Data([0xEF, 0xBB, 0xBF]) + Data(unikey.utf8)), want)
        XCTAssertEqual(MacroTable.parse(data: unikey.data(using: .utf16)!), want)
        XCTAssertEqual(MacroTable.parse(text: ";Compatible OpenKey Macro Data file for UniKey*** version=1 ***\n" + "vn:Việt Nam\nhn:Hà Nội"), want)
    }
}
