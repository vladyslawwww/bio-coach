import SpindleVision
import Testing

@Suite("Scanned barcodes")
struct ScannedBarcodeTests {
    @Test(arguments: [
        ("5901234123457", ScannedBarcode.Symbology.ean13, "5901234123457"),
        ("036000291452", .ean13, "0036000291452"),
        ("0036000291452", .ean13, "0036000291452"),
        ("96385074", .ean8, "96385074"),
        ("04252614", .upcE, "0042100005264"),
        ("01234558", .upcE, "0012345000058"),
    ])
    func `product codes become the digits a database stores`(
        payload: String,
        symbology: ScannedBarcode.Symbology,
        digits: String
    ) {
        #expect(ScannedBarcode(payload: payload, symbology: symbology)?.digits == digits)
    }

    @Test(arguments: [
        ("5901234123450", ScannedBarcode.Symbology.ean13),
        ("59012341234", .ean13),
        ("590123412345X", .ean13),
        ("٥٩٠١٢٣٤١٢٣٤٥٧", .ean13),
        ("", .ean8),
        ("96385075", .ean8),
        ("24252614", .upcE),
    ])
    func `a misread code is refused`(payload: String, symbology: ScannedBarcode.Symbology) {
        #expect(ScannedBarcode(payload: payload, symbology: symbology) == nil)
    }

    @Test(arguments: [
        ("2001234567893", ScannedBarcode.Symbology.ean13, true),
        ("0212345678909", .ean13, true),
        ("20123451", .ean8, true),
        ("5901234123457", .ean13, false),
        ("0036000291452", .ean13, false),
        ("96385074", .ean8, false),
    ])
    func `codes printed by a shop are marked`(
        payload: String,
        symbology: ScannedBarcode.Symbology,
        isStoreCode: Bool
    ) throws {
        #expect(try #require(ScannedBarcode(payload: payload, symbology: symbology))
            .isStoreCode == isStoreCode)
    }
}

@Suite("Barcode gate")
struct BarcodeGateTests {
    private let start = ContinuousClock.now

    @Test func `a code held in view is reported once`() throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        for frame in 1 ... 20 {
            #expect(gate.admit([code], at: start + .milliseconds(200 * frame)).isEmpty)
        }
    }

    @Test func `a code is reported again after it left the view`() throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        #expect(gate.admit([code], at: start + .milliseconds(999)).isEmpty)
        #expect(gate.admit([code], at: start + .milliseconds(1999)) == [code])
    }

    @Test func `a second product does not wait for the first to leave`() throws {
        let first = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        let second = try #require(ScannedBarcode(payload: "96385074", symbology: .ean8))
        var gate = BarcodeGate()
        #expect(gate.admit([first], at: start) == [first])
        #expect(gate.admit([first, second], at: start) == [second])
    }

    @Test func `resuming reports the code still in view`() throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        gate.reset()
        #expect(gate.admit([code], at: start) == [code])
    }
}
