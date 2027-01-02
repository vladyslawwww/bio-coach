import Foundation

/// Something the user does that the next day may follow.
enum PatternHabit: String, CaseIterable {
    case sleep, bedtime, steps, protein, calories, caffeine, training, stress, mood

    /// What is worth comparing. Pairs that are linked by definition are left out.
    var outcomes: [PatternOutcome] {
        switch self {
        case .sleep: [.mood, .energy, .stress, .training, .strength, .hrv, .restingHeartRate]
        case .bedtime: [.mood, .energy, .stress, .training, .strength, .hrv, .restingHeartRate]
        case .steps: [.mood, .energy, .stress, .sleep]
        case .protein: [.energy, .strength]
        case .calories: [.energy, .strength, .training]
        case .caffeine: [.sleep, .energy, .hrv, .restingHeartRate]
        case .training: [.mood, .energy, .stress, .sleep, .hrv]
        case .stress: [.sleep, .training, .hrv]
        case .mood: [.training, .sleep]
        }
    }

    var isYesOrNo: Bool {
        self == .training
    }

    var title: String {
        switch self {
        case .sleep: "Sleep"
        case .bedtime: "Bedtime"
        case .steps: "Steps"
        case .protein: "Protein"
        case .calories: "Calories"
        case .caffeine: "Caffeine"
        case .training: "Training"
        case .stress: "Stress"
        case .mood: "Mood"
        }
    }

    /// The days above the split, as in "after nights over 7 h".
    func more(_ split: Double) -> String {
        let whole = split.formatted(.number.precision(.fractionLength(0)))
        let short = split.formatted(.number.precision(.fractionLength(0 ... 1)))
        return switch self {
        case .sleep: "nights over \(short) h"
        case .bedtime: "going to bed later than \(Self.clock(split))"
        case .steps: "days over \(whole) steps"
        case .protein: "days over \(whole) g of protein"
        case .calories: "days over \(whole) kcal"
        case .caffeine: "days over \(whole) mg of caffeine"
        case .training: "training days"
        case .stress: "days with stress over \(short) of 5"
        case .mood: "days with mood over \(short) of 5"
        }
    }

    func less() -> String {
        switch self {
        case .sleep: "shorter nights"
        case .bedtime: "earlier nights"
        case .training: "rest days"
        case .steps, .protein, .calories, .caffeine: "days with less"
        case .stress: "calmer days"
        case .mood: "other days"
        }
    }

    /// Hours after noon as a clock time.
    private static func clock(_ hoursAfterNoon: Double) -> String {
        let minutes = Int((hoursAfterNoon * 60).rounded()) + 12 * 60
        return String(format: "%02d:%02d", minutes / 60 % 24, minutes % 60)
    }
}

/// Something that may follow from the day or night before.
enum PatternOutcome: String {
    case mood, energy, stress, training, sleep, hrv, restingHeartRate, strength

    var title: String {
        switch self {
        case .mood: "mood"
        case .energy: "energy"
        case .stress: "stress"
        case .training: "training"
        case .sleep: "sleep"
        case .hrv: "heart rate variability"
        case .restingHeartRate: "resting heart rate"
        case .strength: "strength"
        }
    }

    /// Starts a sentence that goes on with the average.
    var sentence: String {
        switch self {
        case .mood: "Mood averaged"
        case .energy: "Energy averaged"
        case .stress: "Stress averaged"
        case .training: "You trained on"
        case .sleep: "You slept"
        case .hrv: "Heart rate variability averaged"
        case .restingHeartRate: "Resting heart rate averaged"
        case .strength: "Estimated strength changed by"
        }
    }

    /// Smaller differences are not worth telling.
    var noticeableDifference: Double {
        switch self {
        case .mood, .energy, .stress: 0.4
        case .training: 0.2
        case .sleep: 0.4
        case .hrv: 5
        case .restingHeartRate: 2
        case .strength: 0.02
        }
    }

    func format(_ value: Double) -> String {
        let one = value.formatted(.number.precision(.fractionLength(1)))
        return switch self {
        case .mood, .energy, .stress: "\(one) of 5"
        case .training: "\(value.formatted(.percent.precision(.fractionLength(0)))) of days"
        case .sleep: "\(one) h"
        case .hrv: "\(value.formatted(.number.precision(.fractionLength(0)))) ms"
        case .restingHeartRate: "\(value.formatted(.number.precision(.fractionLength(0)))) bpm"
        case .strength: value.formatted(.percent.precision(.fractionLength(1)).sign(strategy: .always()))
        }
    }
}
