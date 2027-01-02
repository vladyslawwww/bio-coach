import Foundation
import Observation
import SpindleDomain
import SpindleSync
import SpindleVision

/// Turns a scan or typed words into a food: own foods first, then the table in the app, then Open Food Facts.
@Observable
@MainActor
final class FoodFinder {
    enum Scan: Equatable {
        case idle
        case lookingUp(String)
        case storeCode
        /// Nobody has complete numbers for it yet.
        case unknown(barcode: String, name: String?)
        case failed(barcode: String, message: String)
    }

    var query = "" {
        didSet {
            if isSearching {
                stopLookingUp()
            }
        }
    }

    private(set) var scan = Scan.idle
    private(set) var reference: ReferenceFoods?
    private let client: OpenFoodFactsClient

    init(client: OpenFoodFactsClient) {
        self.client = client
    }

    /// Without the table, search still covers the foods saved here.
    func loadReference() async {
        guard reference == nil else { return }
        do {
            reference = try await Task.detached { try ReferenceFoods() }.value
        } catch {
            reference = nil
        }
    }

    var isSearching: Bool {
        FoodSearch(query) != nil
    }

    func results(in saved: [Food]) -> [Food] {
        guard let search = FoodSearch(query) else { return [] }
        let own = search.matches(
            in: saved,
            names: { FoodSearch.Names([$0.name, "\($0.brand ?? "") \($0.name)"]) },
            limit: 20
        )
        let known = Set(saved.map(\.id))
        return own + (reference?.search(query) ?? []).filter { !known.contains($0.id) }
    }

    func clear() {
        scan = .idle
    }

    /// The user went on to something else, so a late answer must not open a screen.
    func stopLookingUp() {
        if case .lookingUp = scan {
            scan = .idle
        }
    }

    /// The food to log, or `nil` after setting `scan` to what the user can do instead.
    func food(for code: ScannedBarcode, saved: Food?) async -> Food? {
        if let saved {
            scan = .idle
            return saved
        }
        if code.isStoreCode {
            scan = .storeCode
            return nil
        }
        // The camera keeps seeing the code while it is looked up.
        guard scan != .lookingUp(code.digits) else { return nil }
        return await lookUp(code.digits)
    }

    func lookUp(_ barcode: String) async -> Food? {
        scan = .lookingUp(barcode)
        let outcome: Scan
        do {
            switch try await client.product(barcode: barcode) {
            case let .found(food):
                guard scan == .lookingUp(barcode) else { return nil }
                scan = .idle
                return food
            case let .incomplete(name): outcome = .unknown(barcode: barcode, name: name)
            case .notFound: outcome = .unknown(barcode: barcode, name: nil)
            }
        } catch FoodLookupError.busy {
            outcome = .failed(barcode: barcode, message: "Open Food Facts is busy.")
        } catch {
            outcome = .failed(barcode: barcode, message: "Could not reach Open Food Facts.")
        }
        // A newer scan replaced this one.
        if scan == .lookingUp(barcode) {
            scan = outcome
        }
        return nil
    }
}
