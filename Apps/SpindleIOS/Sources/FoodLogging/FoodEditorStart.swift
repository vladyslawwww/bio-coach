import SpindleDomain

/// What is already known about a food that has to be typed in.
struct FoodEditorStart: Hashable {
    var name = ""
    var barcode: String?
    /// Set when correcting a saved food instead of adding one.
    var food: Food?
}
