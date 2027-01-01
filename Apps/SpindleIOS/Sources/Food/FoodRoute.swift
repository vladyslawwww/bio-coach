import SpindleDomain

/// What an amount is being entered for.
enum FoodPurpose: Hashable {
    case log
    case ingredient
}

/// Screens pushed inside the Food sheet.
enum FoodRoute: Hashable {
    case amount(Food, FoodPurpose)
    case correct(FoodEntry, FoodPurpose)
    case editor(FoodEditorStart, FoodPurpose)
    case dish
    case nutrients
    case goals
    case fitatuImport
}
