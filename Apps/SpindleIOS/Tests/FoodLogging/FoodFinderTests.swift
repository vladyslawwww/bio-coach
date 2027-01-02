import Foundation
import SpindleDomain
import SpindleSync
import SpindleVision
import Testing

// WHITEBOX: the finder is app-internal; the tests replace only the network below it.
@testable import SpindleFoodLogging

/// Holds each request until the test answers it.
private actor Shop {
    private var waiting: [CheckedContinuation<Data, any Error>] = []
    private var watchers: [CheckedContinuation<Void, Never>] = []
    private(set) var requests = 0

    func ask() async throws -> Data {
        requests += 1
        return try await withCheckedThrowingContinuation { continuation in
            waiting.append(continuation)
            watchers.forEach { $0.resume() }
            watchers = []
        }
    }

    /// Returns once a request is waiting for its answer.
    func isAsked() async {
        guard waiting.isEmpty else { return }
        await withCheckedContinuation { watchers.append($0) }
    }

    func answer(_ body: String) {
        waiting.removeFirst().resume(returning: Data(body.utf8))
    }

    func fail() {
        waiting.removeFirst().resume(throwing: URLError(.notConnectedToInternet))
    }
}

@MainActor
@Suite("Food finder", .timeLimit(.minutes(1)))
struct FoodFinderTests {
    private static let product = #"{"status":1,"product":{"product_name":"Jogurt","nutriments":{"#
        + #""energy-kcal_100g":64,"proteins_100g":6,"carbohydrates_100g":9,"fat_100g":0}}}"#

    private let shop = Shop()
    private let finder: FoodFinder

    init() {
        finder = FoodFinder(client: OpenFoodFactsClient { [shop] request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil, headerFields: nil
            ))
            return try await (shop.ask(), response)
        })
    }

    private func code(_ digits: String = "5900000000008") throws -> ScannedBarcode {
        try #require(ScannedBarcode(payload: digits, symbology: .ean13))
    }

    @Test("A product is looked up once while the camera keeps seeing its code") func looksUpOnce(
    ) async throws {
        let code = try code()
        async let found = finder.food(for: code, saved: nil)
        await shop.isAsked()
        #expect(await finder.food(for: code, saved: nil) == nil)
        await shop.answer(Self.product)
        #expect(await found?.name == "Jogurt")
        #expect(await shop.requests == 1)
        #expect(finder.scan == .idle)
    }

    @Test("An answer that comes after moving on opens nothing") func movedOn() async throws {
        let code = try code()
        async let found = finder.food(for: code, saved: nil)
        await shop.isAsked()
        finder.stopLookingUp()
        await shop.answer(Self.product)
        #expect(await found == nil)
        #expect(finder.scan == .idle)
    }

    @Test("Starting a search drops the lookup") func searchStarts() async throws {
        let code = try code()
        async let found = finder.food(for: code, saved: nil)
        await shop.isAsked()
        finder.query = "egg"
        await shop.answer(#"{"status":0}"#)
        #expect(await found == nil)
        #expect(finder.scan == .idle)
    }

    @Test("An unknown product and a failed lookup each say what to do") func outcomes() async throws {
        let code = try code()
        async let unknown = finder.food(for: code, saved: nil)
        await shop.isAsked()
        await shop.answer(#"{"status":0}"#)
        #expect(await unknown == nil)
        #expect(finder.scan == .unknown(barcode: code.digits, name: nil))
        finder.stopLookingUp()
        #expect(finder.scan == .unknown(barcode: code.digits, name: nil), "Only a pending lookup is dropped")

        async let failed = finder.food(for: code, saved: nil)
        await shop.isAsked()
        await shop.fail()
        #expect(await failed == nil)
        #expect(finder.scan == .failed(barcode: code.digits, message: "Could not reach Open Food Facts."))
        finder.clear()
        #expect(finder.scan == .idle)
    }

    private func food(_ name: String) throws -> Food {
        let facts = try FoodFacts(energyKcal: 64, proteinGrams: 12, carbsGrams: 4, fatGrams: 0)
        return try Food(name: name, facts: facts, origin: .manual)
    }

    @Test("Saved foods and shop codes are never looked up") func offline() async throws {
        let saved = try food("Skyr")
        #expect(try await finder.food(for: code(), saved: saved) == saved)
        #expect(try await finder.food(for: code("2001234567893"), saved: nil) == nil)
        #expect(finder.scan == .storeCode)
        #expect(await shop.requests == 0)
    }

    @Test("Search puts saved foods first") func searchOrder() async throws {
        let own = try food("Egg salad")
        #expect(finder.results(in: [own]).isEmpty)
        await finder.loadReference()
        finder.query = "egg"
        let results = finder.results(in: [own])
        #expect(results.first == own)
        #expect(results.count > 1)
    }
}
