import Foundation
import SpindleDomain
import SwiftUI
import Testing

// WHITEBOX: The app, widgets and Watch compile these sources directly, with no public library API.
@testable import SpindleBrand

@Suite("The sky and what stands on it")
struct SpindleSkyTests {
    private static let minutes = Array(stride(from: 0.0, to: 1440, by: 5))

    private func sky(_ minute: Double, keepingDark: Bool? = nil) -> SpindleSky {
        SpindleSky(minute: minute, sunrise: 420, sunset: 1200, keepingDark: keepingDark)
    }

    @Test("Text and pillar colours can be read at every minute of the day", arguments: [nil, true, false])
    func contrast(keepingDark: Bool?) {
        for sky in Self.minutes.map({ sky($0, keepingDark: keepingDark) }) {
            for ground in [sky.top, sky.base, sky.raised, sky.sunken] {
                #expect(sky.ink.contrast(with: ground) >= 4.5)
                #expect(sky.inkMuted.contrast(with: ground) >= 4.5)
            }
            for index in 0 ..< 5 {
                #expect(sky.dye(index).contrast(with: sky.base) >= 4.5)
                #expect(sky.dye(index).contrast(with: sky.raised) >= 4.5)
                #expect(sky.dye(index).contrast(with: sky.sunken) >= 4.5)
                #expect(sky.textDye(index).contrast(with: sky.top) >= 4.5)
                #expect(sky.textDye(index).contrast(with: sky.base) >= 4.5)
            }
        }
    }

    @Test("It is light from sunrise until sunset, and stars wait for the dark")
    func day() {
        #expect(sky(419).isDark)
        #expect(!sky(420).isDark)
        #expect(!sky(1199).isDark)
        #expect(sky(1200).isDark)
        #expect(!sky(1200).hasStars)
        #expect(sky(0).hasStars)
        #expect(!sky(720).hasStars)
        #expect(sky(720) != sky(1100))
    }

    @Test("A fixed look never changes sides and still follows its own half of the day")
    func fixed() {
        #expect(Self.minutes.allSatisfy { sky($0, keepingDark: true).isDark })
        #expect(Self.minutes.allSatisfy { !sky($0, keepingDark: false).isDark })
        #expect(sky(1210, keepingDark: true) == sky(1210))
        #expect(sky(600, keepingDark: false) == sky(600))
    }

    @Test("Ink and dyes are the same as in the colour files", arguments: [false, true])
    func assets(isDark: Bool) throws {
        let sky = sky(720, keepingDark: isDark)
        let names = ["Food", "Movement", "Strength", "Mind", "Sleep"].map { "Pillar\($0)" }
        #expect(try asset("Ink", isDark: isDark) == sky.ink)
        #expect(try asset("InkMuted", isDark: isDark) == sky.inkMuted)
        #expect(try names.map { try asset($0, isDark: isDark) } == (0 ..< 5).map(sky.dye))
    }

    private func asset(_ name: String, isDark: Bool) throws -> SpindleRGB {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Resources/SpindleTokens.xcassets/\(name).colorset/Contents.json")
        let colors = try JSONDecoder().decode(ColorFile.self, from: Data(contentsOf: file)).colors
        let entry = try #require(colors.first {
            ($0.appearances ?? []).map(\.value) == (isDark ? ["dark"] : [])
        })
        let parts = try ["red", "green", "blue"].map { part in
            let hex = try #require(entry.color.components[part])
            return try #require(Int(hex.dropFirst(2), radix: 16))
        }
        return SpindleRGB(parts[0] << 16 | parts[1] << 8 | parts[2])
    }

    @Test("Every next action has a scene of the same name")
    func names() {
        #expect(SpindleScene.allCases.map(\.rawValue) == NextAction.allCases.map(\.rawValue))
    }

    @Test("Threads and light stay inside the stage, whatever the time", arguments: SpindleScene.allCases)
    func inside(scene: SpindleScene) {
        for size in [CGSize(width: 402, height: 180), CGSize(width: 158, height: 70)] {
            let stage = CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -size.height * 0.1)
            for time in stride(from: 0.0, to: 60, by: 1.3) {
                for thread in 0 ..< 5 {
                    for along in stride(from: 0.0, through: 1, by: 0.1) {
                        #expect(stage.contains(scene.point(
                            thread: thread,
                            along: along,
                            time: time,
                            in: size
                        )))
                    }
                }
                #expect(stage.contains(scene.light(time: time, in: size).center))
            }
        }
    }

    @Test("The first number is marked with its unit", arguments: [
        ("1,750 mL to go today.", "1,750 mL"), ("7 h 30 min sleep", "7 h 30 min"),
        ("7.6 h sleep", "7.6 h"), ("175 of 170 g protein", "175"), ("Mood 4, energy 4 of 5", "4"),
        ("3 working sets", "3"), ("It is 5.", "5"),
        ("Mind led at 100%.", "100%"), ("In bed by 23:00.", "23:00"),
    ])
    func number(words: String, marked: String) throws {
        let range = try #require(SpindleAccent.number(in: words))
        #expect(words[range] == marked)
    }

    @Test("Words without a number stay as they are, and so does a zero", arguments: [
        "Any answer counts.", "0 mL", "0 of 1,500 mL water",
    ])
    func noNumber(words: String) {
        #expect(SpindleAccent.number(in: words) == nil)
    }
}

/// The parts of a colour file in an asset catalog that a test needs.
private struct ColorFile: Decodable {
    let colors: [ColorEntry]
}

private struct ColorEntry: Decodable {
    struct Appearance: Decodable {
        let value: String
    }

    struct Value: Decodable {
        let components: [String: String]
    }

    let appearances: [Appearance]?
    let color: Value
}
