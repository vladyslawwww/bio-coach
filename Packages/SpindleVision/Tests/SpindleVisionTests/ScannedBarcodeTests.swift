import SpindleVision
import Testing

@Suite("Scanned barcodes")
struct ScannedBarcodeTests {
    @Test("Product codes become the digits a database stores", arguments: [
        ("5901234123457", ScannedBarcode.Symbology.ean13, "5901234123457"),
        ("036000291452", .ean13, "0036000291452"),
        ("0036000291452", .ean13, "0036000291452"),
        ("96385074", .ean8, "96385074"),
        ("04252614", .upcE, "0042100005264"),
        ("01234558", .upcE, "0012345000058"),
    ])
    func productCodesBecomeTheDigitsADatabaseStores(
        payload: String,
        symbology: ScannedBarcode.Symbology,
        digits: String
    ) {
        #expect(ScannedBarcode(payload: payload, symbology: symbology)?.digits == digits)
    }

    @Test("A misread code is refused", arguments: [
        ("5901234123450", ScannedBarcode.Symbology.ean13),
        ("59012341234", .ean13),
        ("590123412345X", .ean13),
        ("٥٩٠١٢٣٤١٢٣٤٥٧", .ean13),
        ("", .ean8),
        ("96385075", .ean8),
        ("24252614", .upcE),
    ])
    func aMisreadCodeIsRefused(payload: String, symbology: ScannedBarcode.Symbology) {
        #expect(ScannedBarcode(payload: payload, symbology: symbology) == nil)
    }

    @Test("Codes printed by a shop are marked", arguments: [
        ("2001234567893", ScannedBarcode.Symbology.ean13, true),
        ("0212345678909", .ean13, true),
        ("20123451", .ean8, true),
        ("00100052", .upcE, true),
        ("00099907", .upcE, true),
        ("04252614", .upcE, false),
        ("0000000009997", .ean13, true),
        ("5901234123457", .ean13, false),
        ("5001000000057", .ean13, false),
        ("0036000291452", .ean13, false),
        ("96385074", .ean8, false),
    ])
    func codesPrintedByAShopAreMarked(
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

    @Test("A code held in view is reported once") func aCodeHeldInViewIsReportedOnce() throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        for frame in 1 ... 20 {
            #expect(gate.admit([code], at: start + .milliseconds(200 * frame)).isEmpty)
        }
    }

    @Test("A code is reported again after it left the view") func aCodeIsReportedAgainAfterItLeftTheView(
    ) throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        #expect(gate.admit([code], at: start + .milliseconds(999)).isEmpty)
        #expect(gate.admit([code], at: start + .milliseconds(1999)) == [code])
    }

    @Test(
        "A second product does not wait for the first to leave"
    ) func aSecondProductDoesNotWaitForTheFirstToLeave() throws {
        let first = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        let second = try #require(ScannedBarcode(payload: "96385074", symbology: .ean8))
        var gate = BarcodeGate()
        #expect(gate.admit([first], at: start) == [first])
        #expect(gate.admit([first, second], at: start) == [second])
    }

    @Test("One product shown in two symbologies is reported once")
    func oneProductInTwoSymbologies() throws {
        let short = try #require(ScannedBarcode(payload: "04252614", symbology: .upcE))
        let long = try #require(ScannedBarcode(payload: "0042100005264", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([short, long], at: start) == [short])
    }

    @Test("Resuming reports the code still in view") func resumingReportsTheCodeStillInView() throws {
        let code = try #require(ScannedBarcode(payload: "5901234123457", symbology: .ean13))
        var gate = BarcodeGate()
        #expect(gate.admit([code], at: start) == [code])
        gate.reset()
        #expect(gate.admit([code], at: start) == [code])
    }
}
