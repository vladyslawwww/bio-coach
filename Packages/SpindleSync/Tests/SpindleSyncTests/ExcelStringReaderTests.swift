import Testing

// WHITEBOX: a workbook this damaged is refused earlier, before its text is read
@testable import SpindleSync

@Suite("Text in an Excel file")
struct ExcelStringReaderTests {
    @Test("Text may continue in the next record, in another width")
    func continues() throws {
        var reader = ExcelStringReader(segments: [[3, 0, 0, 65], [1, 66, 0, 67, 0]])
        #expect(try reader.string() == "ABC")
    }

    @Test("Text that runs past the last record is refused", arguments: [
        [[3, 0, 0, 65]], [[3, 0, 0, 65], [0, 66]], [[3]], [[2, 0, 1, 65, 0, 66]],
    ] as [[[UInt8]]])
    func endsEarly(segments: [[UInt8]]) {
        var reader = ExcelStringReader(segments: segments)
        #expect(throws: ExcelWorkbookError.self) { try reader.string() }
    }
}
