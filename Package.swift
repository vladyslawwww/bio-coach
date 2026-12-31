// swift-tools-version: 6.0
import PackageDescription

let strictConcurrencySettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .unsafeFlags(["-warnings-as-errors"], .when(configuration: .debug)),
]

#if os(macOS)
    let macOSTargets: [Target] = [
        .target(
            name: "BioCoachCalendarPlanning",
            dependencies: ["BioCoachAnalytics", "BioCoachDomain", "BioCoachPersistence", "BioCoachSync"],
            path: "Apps/BioCoachIOS/Sources/CalendarPlanning",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachCalendarPlanningTests",
            dependencies: [
                "BioCoachCalendarPlanning",
                "BioCoachDomain",
                "BioCoachPersistence",
                "BioCoachSync",
            ],
            path: "Apps/BioCoachIOS/Tests/CalendarPlanning",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Voice Input (Apple Speech + downloadable TinyASR packs)

        // Built from pinned source by scripts/build-tinyasr.sh.
        .binaryTarget(name: "CTinyASR", path: "Vendor/CTinyASR.xcframework"),
        .target(
            name: "BioCoachVoice",
            dependencies: ["CTinyASR"],
            path: "Packages/BioCoachVoice/Sources/BioCoachVoice",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachVoiceTests",
            dependencies: ["BioCoachVoice"],
            path: "Packages/BioCoachVoice/Tests/BioCoachVoiceTests",
            swiftSettings: strictConcurrencySettings
        ),
        .target(
            name: "BioCoachVoiceInput",
            dependencies: ["BioCoachVoice"],
            path: "Apps/BioCoachIOS/Sources/VoiceInput",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachVoiceInputTests",
            dependencies: ["BioCoachVoice", "BioCoachVoiceInput"],
            path: "Apps/BioCoachIOS/Tests/VoiceInput",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Spindle brand drawing, shared by the app, widget and Watch

        .target(
            name: "SpindleBrand",
            path: "Apps/SpindleBrand/Sources",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleBrandTests",
            dependencies: ["SpindleBrand"],
            path: "Apps/SpindleBrand/Tests",
            swiftSettings: strictConcurrencySettings
        ),
    ]
    let macOSProducts: [Product] = [.library(name: "BioCoachVoice", targets: ["BioCoachVoice"])]
#else
    let macOSTargets: [Target] = []
    let macOSProducts: [Product] = []
#endif

let package = Package(
    name: "BioCoachWorkspace",
    platforms: [
        .iOS(.v18),
        .watchOS(.v11),
        .macOS(.v15),
    ],
    products: [
        .library(name: "BioCoachDomain", targets: ["BioCoachDomain"]),
        .library(name: "BioCoachAnalytics", targets: ["BioCoachAnalytics"]),
        .library(name: "BioCoachSync", targets: ["BioCoachSync"]),
        .library(name: "BioCoachCoach", targets: ["BioCoachCoach"]),
        .library(name: "BioCoachPersistence", targets: ["BioCoachPersistence"]),
    ] + macOSProducts,
    targets: [
        // MARK: - Pure Deterministic Test Support (Property Testing + Shrinking)

        .target(
            name: "BioCoachTestSupport",
            path: "Packages/BioCoachTestSupport/Sources/BioCoachTestSupport",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Pure Domain Layer (ZERO framework/IO/UI dependencies)

        .target(
            name: "BioCoachDomain",
            path: "Packages/BioCoachDomain/Sources/BioCoachDomain",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachDomainTests",
            dependencies: ["BioCoachDomain", "BioCoachTestSupport"],
            path: "Packages/BioCoachDomain/Tests/BioCoachDomainTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Pure Deterministic Analytics & Scoring Engine

        .target(
            name: "BioCoachAnalytics",
            dependencies: ["BioCoachDomain"],
            path: "Packages/BioCoachAnalytics/Sources/BioCoachAnalytics",
            resources: [.copy("OpenIPF.json")],
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachAnalyticsTests",
            dependencies: ["BioCoachAnalytics", "BioCoachDomain", "BioCoachTestSupport"],
            path: "Packages/BioCoachAnalytics/Tests/BioCoachAnalyticsTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Health Sync & Source Adapters (HealthKit / Fitatu / Manual)

        .target(
            name: "BioCoachSync",
            dependencies: ["BioCoachDomain"],
            path: "Packages/BioCoachSync/Sources/BioCoachSync",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachSyncTests",
            dependencies: ["BioCoachSync", "BioCoachDomain", "BioCoachTestSupport"],
            path: "Packages/BioCoachSync/Tests/BioCoachSyncTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - BYOK AI Coaching & Privacy Redaction Layer

        .target(
            name: "BioCoachCoach",
            dependencies: ["BioCoachDomain", "BioCoachAnalytics"],
            path: "Packages/BioCoachCoach/Sources/BioCoachCoach",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachCoachTests",
            dependencies: [
                "BioCoachCoach",
                "BioCoachDomain",
                "BioCoachAnalytics",
                "BioCoachSync",
                "BioCoachPersistence",
                "BioCoachTestSupport",
            ],
            path: "Packages/BioCoachCoach/Tests/BioCoachCoachTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Local-First Persistence Protocols & Adapters

        .target(
            name: "BioCoachPersistence",
            dependencies: ["BioCoachDomain"],
            path: "Packages/BioCoachPersistence/Sources/BioCoachPersistence",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachPersistenceTests",
            dependencies: ["BioCoachPersistence", "BioCoachDomain", "BioCoachTestSupport"],
            path: "Packages/BioCoachPersistence/Tests/BioCoachPersistenceTests",
            swiftSettings: strictConcurrencySettings
        ),
        .target(
            name: "BioCoachWidgetShared",
            path: "Apps/BioCoachIOS/WidgetShared",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "BioCoachWidgetSharedTests",
            dependencies: ["BioCoachWidgetShared"],
            path: "Apps/BioCoachIOS/Tests/WidgetShared",
            swiftSettings: strictConcurrencySettings
        ),
    ] + macOSTargets
)
