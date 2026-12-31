import BioCoachDomain
import Testing

@Suite("Supplement product label")
struct SupplementProductLabelTests {
    @Test("A product label keeps a brand or ingredients and rejects a blank label")
    func productLabelNeedsContent() {
        #expect(SupplementProductLabel(brand: "  ", ingredients: [" "]) == nil)
        #expect(SupplementProductLabel(brand: " NOW ", ingredients: [])?.brand == "NOW")
        let unbranded = SupplementProductLabel(brand: nil, ingredients: ["Zinc 10 mg", ""])
        #expect(unbranded?.brand == nil)
        #expect(unbranded?.ingredients == ["Zinc 10 mg"])
    }
}
