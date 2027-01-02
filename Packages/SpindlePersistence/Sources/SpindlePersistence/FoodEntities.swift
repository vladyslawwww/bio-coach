import Foundation
import SpindleDomain
import SwiftData

@Model
final class FoodEntity {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

@Model
final class FoodEntryEntity {
    #Index<FoodEntryEntity>([\.loggedAt])

    @Attribute(.unique) var id: UUID
    var loggedAt: Date
    var payload: Data

    init(id: UUID, loggedAt: Date, payload: Data) {
        self.id = id
        self.loggedAt = loggedAt
        self.payload = payload
    }
}

extension Food {
    func removing(barcodes taken: Set<String>) throws -> Self {
        try Self(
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
