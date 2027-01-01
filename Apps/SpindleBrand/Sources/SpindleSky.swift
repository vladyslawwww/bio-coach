import SwiftUI

/// The colours of one minute of the day. Light and dark never blend into each other, because text would be
/// unreadable halfway.
struct SpindleSky: Equatable {
    let isDark: Bool
    /// Only once the last light is gone.
    let hasStars: Bool
    /// The top of a scene.
    let top: SpindleRGB
    /// The ground of every screen.
    let base: SpindleRGB

    private struct Key {
        let minute: Double
        let isDark: Bool
        let top: SpindleRGB
        let base: SpindleRGB

        init(_ minute: Double, dark: Bool, _ top: Int, _ base: Int) {
            self.minute = minute
            isDark = dark
            self.top = SpindleRGB(top)
            self.base = SpindleRGB(base)
        }
    }

    private static let sunrise = 390.0
    private static let sunset = 1140.0
    /// Drawn for a day with the sun up from 6:30 to 19:00, and stretched to the real one.
    private static let keys = [
        Key(0, dark: true, 0x121A3E, 0x0D1331), Key(300, dark: true, 0x1B1F4E, 0x11163A),
        Key(390, dark: true, 0x4A2F63, 0x1A1A40),
        Key(390, dark: false, 0xFFD8C2, 0xFAF0EB), Key(480, dark: false, 0xDFEAFF, 0xF3F6FC),
        Key(720, dark: false, 0xC9E3FF, 0xEEF5FC), Key(930, dark: false, 0xE6ECF6, 0xF6F5F1),
        Key(1080, dark: false, 0xFFE2B4, 0xFBF3E6), Key(1140, dark: false, 0xFFCFAE, 0xFAEEE6),
        Key(1140, dark: true, 0x5C2F58, 0x211A42), Key(1200, dark: true, 0x33285F, 0x181A40),
        Key(1290, dark: true, 0x172050, 0x10163A), Key(1440, dark: true, 0x121A3E, 0x0D1331),
    ]

    /// - Parameter keepingDark: Stays dark or light all day, in the colours of the night or of noon while the
    ///   sky outside is the other one. `nil` follows the day.
    init(minute: Double, sunrise: Double, sunset: Double, keepingDark: Bool? = nil) {
        let drawn = Self.drawnMinute(minute, sunrise: sunrise, sunset: sunset)
        let isNight = drawn < Self.sunrise || drawn >= Self.sunset
        if let keepingDark, keepingDark != isNight {
            self.init(drawn: keepingDark ? 0 : 720)
        } else {
            self.init(drawn: drawn)
        }
    }

    private init(drawn: Double) {
        let next = Self.keys.firstIndex { $0.minute > drawn } ?? Self.keys.count - 1
        let (from, to) = (Self.keys[next - 1], Self.keys[next])
        let share = min(1, (drawn - from.minute) / (to.minute - from.minute))
        isDark = from.isDark
        hasStars = drawn < 330 || drawn > 1200
        top = from.top.mixed(with: to.top, by: share)
        base = from.base.mixed(with: to.base, by: share)
    }

    private static func drawnMinute(_ minute: Double, sunrise: Double, sunset: Double) -> Double {
        if minute < sunrise {
            return minute / sunrise * Self.sunrise
        }
        if minute < sunset {
            return Self.sunrise + (minute - sunrise) / (sunset - sunrise) * (Self.sunset - Self.sunrise)
        }
        return Self.sunset + (minute - sunset) / (1440 - sunset) * (1440 - Self.sunset)
    }

    // MARK: - What stands on it

    /// The same values as the colour assets.
    var ink: SpindleRGB {
        SpindleRGB(isDark ? 0xF3F4FA : 0x141B3C)
    }

    var inkMuted: SpindleRGB {
        SpindleRGB(isDark ? 0xB4BBDC : 0x4A527A)
    }

    var raised: SpindleRGB {
        base.mixed(with: .white, by: isDark ? 0.045 : 0.6)
    }

    var sunken: SpindleRGB {
        base.mixed(with: isDark ? SpindleRGB(0x000000) : ink, by: isDark ? 0.3 : 0.05)
    }

    /// Food, movement, strength, mind, sleep.
    func dye(_ index: Int) -> SpindleRGB {
        let light = [0xB93A23, 0x276F48, 0x2A57BD, 0x855B00, 0x7D3D9E]
        let dark = [0xEE6A4E, 0x63B988, 0x7DA6FF, 0xF2B632, 0xCC94E6]
        let dyes = isDark ? dark : light
        return SpindleRGB(dyes[min(max(index, 0), dyes.count - 1)])
    }

    /// A dye as text on the scene. It moves toward the ink until it can be read anywhere on the sky.
    func textDye(_ index: Int) -> SpindleRGB {
        let pure = dye(index)
        for step in 0 ... 20 {
            let mixed = pure.mixed(with: ink, by: Double(step) / 20)
            if min(mixed.contrast(with: top), mixed.contrast(with: base)) >= 4.5 {
                return mixed
            }
        }
        return ink
    }
}
