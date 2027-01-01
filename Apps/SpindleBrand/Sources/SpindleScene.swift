import Foundation

/// Five threads and one light. Each next action only changes the shape they take.
enum SpindleScene: String, CaseIterable {
    case weighIn, drink, eat, walk, train, checkIn, windDown, rest, covered

    struct Light: Equatable {
        var center: CGPoint
        var radius: Double
        var opacity = 1.0
    }

    /// The thread whose colour the light and the land take.
    var dye: Int {
        switch self {
        case .weighIn, .drink, .eat: 0
        case .walk: 1
        case .train: 2
        case .checkIn, .rest, .covered: 3
        case .windDown: 4
        }
    }

    /// Whether the space under each thread is filled, like hills or water.
    var hasLand: Bool {
        switch self {
        case .weighIn, .drink, .walk, .train, .windDown: true
        case .eat, .checkIn, .rest, .covered: false
        }
    }

    /// Where the light is hidden behind the threads in front of it.
    var threadsBeforeLight: Int {
        switch self {
        case .windDown: 0
        case .walk: 3
        default: 5
        }
    }

    func thickness(in size: CGSize) -> Double {
        switch self {
        case .covered: SpindleGeometry(fitting: Self.markFrame(in: size)).line(0).thickness
        case .train: 3.5 * Self.scale(size)
        case .windDown: 2 * Self.scale(size)
        default: 2.5 * Self.scale(size)
        }
    }

    private static func scale(_ size: CGSize) -> Double {
        min(1, 0.55 + size.height / 420)
    }

    private static func markFrame(in size: CGSize) -> CGRect {
        let side = min(size.width, size.height) * 0.84
        return CGRect(
            x: (size.width - side) / 2, y: size.height * 0.49 - side / 2, width: side, height: side
        )
    }

    /// A smooth hill around `center`.
    private func bell(_ value: Double, _ center: Double, _ width: Double) -> Double {
        exp(-pow((value - center) / width, 2))
    }

    /// One slow repetition: up, a short hold, and a slower way down.
    private func lift(_ time: Double) -> Double {
        let phase = time.truncatingRemainder(dividingBy: 4.6) / 4.6
        if phase < 0.38 {
            return (1 - cos(phase / 0.38 * .pi)) / 2
        }
        if phase < 0.55 {
            return 1
        }
        return phase < 0.95 ? (1 + cos((phase - 0.55) / 0.4 * .pi)) / 2 : 0
    }

    /// A point of a thread. `along` runs from 0 to 1, and `time` is in seconds.
    func point(thread: Int, along: Double, time: Double, in size: CGSize) -> CGPoint {
        let index = Double(thread)
        let width = size.width
        let height = size.height
        func across(_ level: Double) -> CGPoint {
            CGPoint(x: along * width, y: height * level)
        }
        switch self {
        case .weighIn:
            let sway = 0.02 * sin(time * 0.8) * (along - 0.5) * (1 + index * 0.2)
            return across(0.46 + index * 0.115 + sway + (0.13 - index * 0.022) * bell(along, 0.5, 0.15))
        case .drink:
            let wave = 0.028 * sin(along * 7 + time * 0.9 + index * 1.4) + 0.014 *
                sin(along * 13 - time * 0.6 + index)
            return across(0.4 + index * 0.125 + wave)
        case .eat:
            let share = 1 - index * 0.15
            let angle = Double.pi * (1 - along)
            return CGPoint(
                x: width * 0.5 + min(width * 0.34, height * 0.72) * share * cos(angle),
                y: height * (0.44 + index * 0.012 + 0.44 * share * sin(angle))
            )
        case .walk:
            let place = along + time * 0.014 * (index + 1)
            let hill = 0.085 * sin(place * (4.2 - index * 0.35) + index * 2.1)
            return across(0.3 + index * 0.145 + hill + 0.03 * sin(place * 9 + index * 1.3))
        case .train:
            let bend = (lift(time) * 0.34 - 0.05) * bell(along, 0.5, 0.2) * (1 - index * 0.16)
            return across(0.62 + index * 0.085 - bend)
        case .checkIn, .rest:
            let angle = along * 2 * .pi - .pi / 2
            let breath = 1 + 0.055 * sin(time * 0.75 - index * 0.45)
            let radius = min(width * 0.4, height * 0.42) * (1 - index * 0.185) * breath
            return CGPoint(x: width * 0.5 + radius * cos(angle), y: height * 0.48 + radius * sin(angle))
        case .windDown:
            return across(0.6 + index * 0.095 + 0.012 * sin(along * 5 + time * 0.28 + index * 1.7))
        case .covered:
            return SpindleGeometry(fitting: Self.markFrame(in: size)).line(thread).point(at: along)
        }
    }

    func light(time: Double, in size: CGSize) -> Light {
        let width = size.width
        let height = size.height
        func at(_ x: Double, _ y: Double, _ radius: Double) -> Light {
            Light(center: CGPoint(x: width * x, y: y), radius: radius * min(1, 0.5 + height / 380))
        }
        switch self {
        case .weighIn: return at(0.5, height * 0.59 - 15, 13)
        case .drink:
            let level = 0.4 + 0.028 * sin(0.68 * 7 + time * 0.9) + 0.014 * sin(0.68 * 13 - time * 0.6)
            return at(0.68, height * level - 6, 11)
        case .eat: return at(0.5, height * 0.36 + 2 * sin(time * 0.9), 14)
        case .walk:
            let along = 0.06 + (time * 0.045).truncatingRemainder(dividingBy: 0.88)
            let path = point(thread: 2, along: along, time: time, in: size)
            var light = at(along, path.y - 9 - abs(sin(time * 2.6)) * 3, 8)
            light.opacity = max(0, min(1, (along - 0.06) * 12, (0.94 - along) * 12))
            return light
        case .train: return at(0.5, height * (0.67 - lift(time) * 0.34) - 17, 16)
        case .checkIn, .rest: return at(0.5, height * 0.48, 9 + 1.6 * sin(time * 0.75 - 2))
        case .windDown: return at(0.72, height * 0.24 + 2 * sin(time * 0.3), 19)
        case .covered:
            var light = at(0.5, height * 0.5, 0)
            light.opacity = 0
            return light
        }
    }
}
