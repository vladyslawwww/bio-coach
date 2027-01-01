public import Foundation

/// When the sun rises and sets, in minutes after midnight on the clock people look at.
public struct Daylight: Equatable, Sendable {
    public let sunrise: Double
    public let sunset: Double

    public init(sunrise: Double, sunset: Double) {
        self.sunrise = sunrise
        self.sunset = sunset
    }

    /// From the main city of the time zone, so no location is needed. Within a wide zone it can be off
    /// by more than half an hour. Where the sun stays up or down, the day keeps a bright and a dark part.
    public init(on day: Date, calendar: Calendar) {
        // Noon, because the clock may have changed since midnight.
        let date = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
        let zone = calendar.timeZone
        let place = TimeZonePlaces.place(for: zone, on: date)
        let dayOfYear = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let year = 2 * Double.pi * (dayOfYear - 1) / 365
        // Spencer's series, the standard short form for the tilt of the sun and the drift of noon.
        let tilt = 0.006918 - 0.399912 * cos(year) + 0.070257 * sin(year)
            - 0.006758 * cos(2 * year) + 0.000907 * sin(2 * year)
        let drift = 229.18 * (0.000075 + 0.001868 * cos(year) - 0.032077 * sin(year)
            - 0.014615 * cos(2 * year) - 0.040849 * sin(2 * year))
        let clock = 720 - 4 * place.longitude - drift + Double(zone.secondsFromGMT(for: date)) / 60
        // Zones just across the date line are a whole day off by longitude alone.
        let noon = clock - ((clock - 720) / 1440).rounded() * 1440
        let latitude = min(max(place.latitude, -89), 89) * .pi / 180
        // 0.833 degrees below the horizon, where the upper edge of the sun appears.
        let height = (sin(-0.833 * .pi / 180) - sin(latitude) * sin(tilt)) / (cos(latitude) * cos(tilt))
        let half = acos(min(max(height, -1), 1)) * 180 / .pi * 4
        self.init(
            sunrise: min(max(noon - half, 180), 600),
            sunset: min(max(noon + half, 900), 1380)
        )
    }

    /// The moments at which a still picture of the sky should be drawn again, closer together while the light
    /// changes fast.
    public static func changes(on date: Date, calendar: Calendar) -> [Date] {
        let sun = Self(on: date, calendar: calendar)
        let minutes = [
            sun.sunrise - 60, sun.sunrise, sun.sunrise + 90, 720, sun.sunset - 150, sun.sunset - 45,
            sun.sunset, sun.sunset + 45, sun.sunset + 120,
        ].map { Int($0.rounded(.up)) }.filter { (1 ..< 1440).contains($0) }
        return Set(minutes).sorted().compactMap {
            calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: date)
        }
    }

    /// Minutes after midnight, for the sky at this moment.
    public static func minute(of date: Date, calendar: Calendar) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }
}
