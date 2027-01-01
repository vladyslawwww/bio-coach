/// A retail product code with a correct check digit.
public struct ScannedBarcode: Hashable, Sendable {
    public enum Symbology: String, Hashable, Sendable {
        case ean13
        case ean8
        case upcE
    }

    /// EAN-13 or EAN-8 digits. American codes become EAN-13 with a leading zero, which is how product
    /// databases store
    /// them.
    public let digits: String
    public let symbology: Symbology
    /// Printed by a shop for its own or weighed goods, so no product database knows it.
    public let isStoreCode: Bool

    /// Fails unless the digits have the right length and check digit.
    public init?(payload: String, symbology: Symbology) {
        let values = payload.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
        guard
            values.count == payload.count,
            let full = Self.fullDigits(values, symbology: symbology),
            Self.hasValidCheckDigit(full)
        else { return nil }
        digits = full.map(String.init).joined()
        self.symbology = symbology
        isStoreCode = Self.isStoreNumber(full, symbology: symbology)
    }

    private static func fullDigits(_ values: [Int], symbology: Symbology) -> [Int]? {
        switch (symbology, values.count) {
        case (.ean13, 13), (.ean8, 8): values
        case (.ean13, 12): [0] + values
        case (.upcE, 8): expandedUPCE(values)
        default: nil
        }
    }

    /// UPC-E drops zeros from a UPC-A code. Its seventh digit says where they were.
    private static func expandedUPCE(_ values: [Int]) -> [Int]? {
        let (system, body, pattern, check) = (values[0], values[1 ... 5], values[6], values[7])
        guard system <= 1 else { return nil }
        let item = Array(body)
        let middle: [Int] = switch pattern {
        case 0 ... 2: [item[0], item[1], pattern, 0, 0, 0, 0, item[2], item[3], item[4]]
        case 3: [item[0], item[1], item[2], 0, 0, 0, 0, 0, item[3], item[4]]
        case 4: [item[0], item[1], item[2], item[3], 0, 0, 0, 0, 0, item[4]]
        default: item + [0, 0, 0, 0, pattern]
        }
        return [0, system] + middle + [check]
    }

    private static func hasValidCheckDigit(_ values: [Int]) -> Bool {
        let sum = values.reversed().enumerated().reduce(0) { total, digit in
            total + digit.element * (digit.offset.isMultiple(of: 2) ? 1 : 3)
        }
        return sum.isMultiple(of: 10)
    }

    /// GS1 keeps these prefixes for use inside one shop or company.
    private static func isStoreNumber(_ values: [Int], symbology: Symbology) -> Bool {
        if values.count == 8 {
            return values[0] == 0 || values[0] == 2
        }
        if values[0] == 2 || (values[0] == 0 && (values[1] == 2 || values[1] == 4)) {
            return true
        }
        let companyPrefix = values[1 ... 6].reduce(0) { $0 * 10 + $1 }
        // Shops give themselves UPC-E numbers from these company prefixes.
        return symbology == .upcE && (companyPrefix == 0 || (1000 ... 7999).contains(companyPrefix))
    }
}
