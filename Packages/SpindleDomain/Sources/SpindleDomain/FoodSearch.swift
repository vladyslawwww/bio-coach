import Foundation

/// Finds foods by what the user typed, in any order of words, without accents and in any of a food's names.
public struct FoodSearch: Sendable {
    /// A food's names, split into words once so that every keystroke stays fast.
    public struct Names: Sendable {
        fileprivate let names: [Name]
        fileprivate let isCommon: Bool

        /// All names, such as translations. Common foods come before rarer ones that match equally well.
        public init(_ names: [String], isCommon: Bool = false) {
            self.isCommon = isCommon
            self.names = names.map(Name.init).filter { !$0.words.isEmpty }
        }
    }

    fileprivate struct Name {
        let words: [String]
        /// Words before the first comma: one in "Potato, peeled, raw" but two in "Potato starch".
        let headCount: Int

        init(_ text: String) {
            words = FoodSearch.words(text)
            headCount = text.split(separator: ",").first.map { FoodSearch.words(String($0)).count } ?? 0
        }
    }

    private let query: [String]

    /// `nil` when the text has nothing to search for.
    public init?(_ text: String) {
        query = Self.words(text)
        if query.isEmpty {
            return nil
        }
    }

    /// The best matches first. Foods that match equally well keep their order.
    public func matches<Item>(in items: [Item], names: (Item) -> Names, limit: Int) -> [Item] {
        items.enumerated()
            .compactMap { offset, item in rank(names(item)).map { (rank: $0, offset: offset, item: item) } }
            .sorted { ($0.rank, $0.offset) < ($1.rank, $1.offset) }
            .prefix(limit)
            .map(\.item)
    }

    /// Lower is better. `nil` when a typed word is missing.
    private func rank(_ food: Names) -> Int? {
        food.names.compactMap(rank).min().map { food.isCommon ? $0 - 40 : $0 }
    }

    private func rank(_ name: Name) -> Int? {
        var total = min(max(name.headCount - query.count, 0), 3)
        for (index, typed) in query.enumerated() {
            let best = name.words.enumerated().compactMap { position, word in
                Self.distance(typed, word).map { $0 * 20 + (position == index ? 0 : position == 0 ? 3 : 8) }
            }.min()
            guard let best else { return nil }
            total += best
        }
        // Among equals, the shorter description first: "Egg, raw" before "Egg, hard-boiled, peeled".
        return total * 4 + min(max(name.words.count - query.count, 0), 3)
    }

    /// 0 for the same word or its English plural, 1 for its beginning and 2 for another ending, as in "jajka"
    /// and "jajko".
    private static func distance(_ typed: String, _ word: String) -> Int? {
        if typed == word || typed == word + "s" || typed == word + "es" {
            return 0
        }
        if word.hasPrefix(typed) {
            return 1
        }
        guard typed.count >= 4 else { return nil }
        let stem = typed.dropLast(typed.count >= 7 ? 2 : 1)
        return word.hasPrefix(stem) && word.count <= typed.count + 2 ? 2 : nil
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "ł", with: "l")
            .folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}
