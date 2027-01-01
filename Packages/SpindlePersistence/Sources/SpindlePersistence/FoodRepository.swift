public import Foundation
public import SpindleDomain

/// Keeps the user's foods and what they ate on this device. Entries are split by month, so logging and
/// showing a day stay fast after years of use.
public actor FoodRepository {
    private static let foodsFile = "foods.json"
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private let folder: URL?
    private var memory: [String: Data] = [:]

    /// Without a folder, everything is kept in memory.
    public init(folder: URL?) {
        self.folder = folder
    }

    public func foods() throws -> [Food] {
        try read(Food.self, from: Self.foodsFile)
            .sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
    }

    public func food(barcode: String) throws -> Food? {
        try read(Food.self, from: Self.foodsFile).first { $0.barcodes.contains(barcode) }
    }

    /// Adds or replaces a food. A barcode belongs to one food, so it leaves any other food that had it.
    public func save(_ food: Food) throws {
        try locked {
            let others = try read(Food.self, from: Self.foodsFile).filter { $0.id != food.id }
            try write(others.map { try $0.removing(barcodes: food.barcodes) } + [food], to: Self.foodsFile)
        }
    }

    /// Removes the food. Its past entries stay.
    public func deleteFood(id: UUID) throws {
        try locked {
            try write(read(Food.self, from: Self.foodsFile).filter { $0.id != id }, to: Self.foodsFile)
        }
    }

    /// Entries from the start of the interval up to, but not including, its end, oldest first.
    public func entries(in interval: DateInterval) throws -> [FoodEntry] {
        var months: [String] = []
        var date = interval.start
        while date < interval.end {
            months.append(Self.entriesFile(for: date))
            guard let next = Self.calendar.dateInterval(of: .month, for: date)?.end else { break }
            date = next
        }
        return try locked {
            try months.flatMap { try read(FoodEntry.self, from: $0) }
                .filter { $0.loggedAt >= interval.start && $0.loggedAt < interval.end }
                .sorted { ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString) }
        }
    }

    public func save(_ entry: FoodEntry) throws {
        try replace(entry, with: entry)
    }

    /// Corrects an entry, including its time.
    public func replace(_ old: FoodEntry, with new: FoodEntry) throws {
        try locked {
            let file = Self.entriesFile(for: new.loggedAt)
            let kept = try read(FoodEntry.self, from: file).filter { $0.id != old.id && $0.id != new.id }
            try write(kept + [new], to: file)
            if Self.entriesFile(for: old.loggedAt) != file {
                try delete(old)
            }
        }
    }

    public func delete(_ entry: FoodEntry) throws {
        try locked {
            let file = Self.entriesFile(for: entry.loggedAt)
            try write(read(FoodEntry.self, from: file).filter { $0.id != entry.id }, to: file)
        }
    }

    private static func entriesFile(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return String(format: "entries-%04d-%02d.json", parts.year ?? 0, parts.month ?? 0)
    }

    /// Keeps a read and the write that follows it together, even across repository instances.
    private func locked<Result>(_ body: () throws -> Result) throws -> Result {
        guard let folder else { return try body() }
        return try CanonicalFileLockRegistry.shared.lock(for: folder).withLock(body)
    }

    private func read<Value: Decodable>(_: Value.Type, from name: String) throws -> [Value] {
        guard let folder else {
            return try memory[name].map { try JSONDecoder().decode([Value].self, from: $0) } ?? []
        }
        return try JSONFileStorage.read([Value].self, from: folder.appending(path: name), default: [])
    }

    private func write(_ values: [some Encodable], to name: String) throws {
        guard let folder else {
            memory[name] = try JSONEncoder().encode(values)
            return
        }
        try JSONFileStorage.write(values, to: folder.appending(path: name))
    }
}

private extension Food {
    func removing(barcodes taken: Set<String>) throws -> Self {
        guard !barcodes.isDisjoint(with: taken) else { return self }
        return try Self(
            id: id,
            name: name,
            brand: brand,
            barcodes: barcodes.subtracting(taken),
            unit: unit,
            facts: facts,
            portions: portions,
            origin: origin,
            estimateMargin: estimateMargin
        )
    }
}
