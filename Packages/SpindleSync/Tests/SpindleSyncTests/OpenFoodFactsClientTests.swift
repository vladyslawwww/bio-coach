import Foundation
import SpindleDomain
import SpindleSync
import Testing

private func client(_ body: String, status: Int = 200) -> OpenFoodFactsClient {
    OpenFoodFactsClient { request in
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil
        ))
        return (Data(body.utf8), response)
    }
}

private func product(_ fields: String, nutriments: String) -> String {
    #"{"status":1,"product":{\#(fields),"nutriments":{\#(nutriments)}}}"#
}

private let macros = #""energy-kcal_100g":64,"proteins_100g":"6,1","carbohydrates_100g":9.4,"fat_100g":0"#

@Test("A found product keeps its facts per 100, its unit, its pack and its barcode")
func foundProduct() async throws {
    let body = product(
        #""product_name_pl":"","product_name":"Jogurt pitny","brands":"Próbna, Inna","# +
            #""product_quantity":"330","product_quantity_unit":"ml","serving_quantity":110"#,
        nutriments: macros +
            #","salt_100g":0.1,"calcium_100g":0.12,"vitamin-d_100g":0.0000015,"iron_100g":"?""#
    )
    guard case let .found(food) = try await client(body).product(barcode: "5900000000008") else {
        Issue.record("Expected a product")
        return
    }
    #expect(food.name == "Jogurt pitny")
    #expect(food.brand == "Próbna")
    #expect(food.barcodes == ["5900000000008"])
    #expect(food.unit == .milliliters)
    #expect(food.facts.energyKcal == 64)
    #expect(food.facts.proteinGrams == 6.1)
    #expect(food.facts.nutrients[.salt] == 0.1)
    #expect(food.facts.nutrients[.calcium] == 120, "Stated in grams, kept in milligrams")
    #expect(try abs(#require(food.facts.nutrients[.vitaminD]) - 1.5) < 0.0001)
    #expect(food.facts.nutrients[.iron] == nil, "Unreadable is unknown, not zero")
    #expect(food.portions.map(\.amount) == [330, 110])
    #expect(food.origin == .openFoodFacts)
}

@Test(
    "A serving's unit stands in for a missing pack unit, and ounces never become grams",
    arguments: [
        (#""serving_quantity":250,"serving_quantity_unit":"ml""#, FoodUnit.milliliters, [250.0]),
        (#""product_quantity_unit":"","serving_quantity":30,"serving_quantity_unit":"G""#, .grams, [30]),
        (
            #""product_quantity":500,"product_quantity_unit":"g","# +
                #""serving_quantity":250,"serving_quantity_unit":"ml""#,
            .grams,
            [500]
        ),
        (#""product_quantity":12,"product_quantity_unit":"oz""#, .grams, []),
    ]
)
func units(fields: String, unit: FoodUnit, portions: [Double]) async throws {
    let body = product(#""product_name":"Sok","# + fields, nutriments: macros)
    guard case let .found(food) = try await client(body).product(barcode: "96385074") else {
        Issue.record("Expected a product")
        return
    }
    #expect(food.unit == unit)
    #expect(food.portions.map(\.amount) == portions)
}

@Test("Energy stated only in kilojoules is converted")
func kilojoules() async throws {
    let body = product(
        #""product_name":"Sok""#,
        nutriments: #""energy-kj_100g":418.4,"proteins_100g":1,"carbohydrates_100g":23,"fat_100g":0"#
    )
    guard case let .found(food) = try await client(body).product(barcode: "96385074") else {
        Issue.record("Expected a product")
        return
    }
    #expect(abs(food.facts.energyKcal - 100) < 0.001)
    #expect(food.unit == .grams)
    #expect(food.portions.isEmpty)
}

@Test("Pure fat is believable, and an empty pack size is ignored")
func extremeProduct() async throws {
    let body = product(
        #""product_name":"Olej","product_quantity":0,"serving_quantity":"0""#,
        nutriments: #""energy-kcal_100g":910,"proteins_100g":5,"carbohydrates_100g":0,"fat_100g":100"#
    )
    let full = body + String(repeating: " ", count: 1_048_576 - body.utf8.count)
    guard case let .found(food) = try await client(full).product(barcode: "96385074") else {
        Issue.record("Expected a product")
        return
    }
    #expect(food.portions.isEmpty)
}

@Test("Missing or impossible numbers ask for the label instead of guessing", arguments: [
    #""energy-kcal_100g":64,"proteins_100g":6"#,
    #""energy-kcal_100g":2000,"proteins_100g":6,"carbohydrates_100g":9,"fat_100g":0"#,
    #""energy-kcal_100g":400,"proteins_100g":60,"carbohydrates_100g":60,"fat_100g":0"#,
    #""energy-kcal_100g":-5,"proteins_100g":6,"carbohydrates_100g":9,"fat_100g":0"#,
])
func incompleteProduct(nutriments: String) async throws {
    let body = product(#""product_name":"Serek""#, nutriments: nutriments)
    #expect(try await client(body).product(barcode: "96385074") == .incomplete(name: "Serek"))
}

@Test("Replies other than a product are told apart")
func otherReplies() async throws {
    #expect(try await client(#"{"status":0}"#).product(barcode: "96385074") == .notFound)
    #expect(try await client("", status: 404).product(barcode: "96385074") == .notFound)
    await #expect(throws: FoodLookupError.busy) {
        try await client("", status: 429).product(barcode: "96385074")
    }
    await #expect(throws: FoodLookupError.unavailable) {
        try await client("", status: 500).product(barcode: "96385074")
    }
    await #expect(throws: FoodLookupError.unavailable) {
        try await client("<html>").product(barcode: "96385074")
    }
    let huge = #"{"status":0}"# + String(repeating: " ", count: 1_048_576)
    await #expect(throws: FoodLookupError.unavailable) {
        try await client(huge).product(barcode: "96385074")
    }
}

@Test("AC-4 only the barcode leaves the phone")
func sendsOnlyTheBarcode() async throws {
    let (requests, continuation) = AsyncStream.makeStream(of: URLRequest.self)
    let spy = OpenFoodFactsClient { request in
        continuation.yield(request)
        continuation.finish()
        throw URLError(.notConnectedToInternet)
    }
    await #expect(throws: FoodLookupError.unavailable) { try await spy.product(barcode: "5900000000008") }
    let request = try #require(await requests.first { _ in true })
    let url = try #require(request.url)
    #expect(url.absoluteString.hasPrefix(
        "https://world.openfoodfacts.org/api/v2/product/5900000000008.json?fields="
    ))
    #expect(request.httpBody == nil)
    #expect(request.allHTTPHeaderFields == [
        "User-Agent": "Spindle/1.0 (iOS)", "Accept-Language": "en",
    ])
}

@Test("Codes that are not product barcodes never leave the phone", arguments: [
    "", "1234567", "123456789012345", "59000000/0008", "５９００００００",
])
func rejectsOtherCodes(code: String) async {
    await #expect(throws: FoodLookupError.invalidBarcode) {
        try await client("{}").product(barcode: code)
    }
}
