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
            name: "SpindleCalendarPlanning",
            dependencies: ["SpindleAnalytics", "SpindleDomain", "SpindlePersistence", "SpindleSync"],
            path: "Apps/SpindleIOS/Sources/CalendarPlanning",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleCalendarPlanningTests",
            dependencies: [
                "SpindleCalendarPlanning",
                "SpindleDomain",
                "SpindlePersistence",
                "SpindleSync",
            ],
            path: "Apps/SpindleIOS/Tests/CalendarPlanning",
            swiftSettings: strictConcurrencySettings
        ),

        .target(
            name: "SpindleFoodLogging",
            dependencies: ["SpindleDomain", "SpindleSync", "SpindleVision"],
            path: "Apps/SpindleIOS/Sources/FoodLogging",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleFoodLoggingTests",
            dependencies: ["SpindleDomain", "SpindleFoodLogging", "SpindleSync", "SpindleVision"],
            path: "Apps/SpindleIOS/Tests/FoodLogging",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Voice Input (Apple Speech + downloadable TinyASR packs)

        // Built from pinned source by scripts/build-tinyasr.sh.
        .binaryTarget(name: "CTinyASR", path: "Vendor/CTinyASR.xcframework"),
        .target(
            name: "SpindleVoice",
            dependencies: ["CTinyASR"],
            path: "Packages/SpindleVoice/Sources/SpindleVoice",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleVoiceTests",
            dependencies: ["SpindleVoice"],
            path: "Packages/SpindleVoice/Tests/SpindleVoiceTests",
            swiftSettings: strictConcurrencySettings
        ),
        .target(
            name: "SpindleVoiceInput",
            dependencies: ["SpindleVoice"],
            path: "Apps/SpindleIOS/Sources/VoiceInput",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleVoiceInputTests",
            dependencies: ["SpindleVoice", "SpindleVoiceInput"],
            path: "Apps/SpindleIOS/Tests/VoiceInput",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Barcode and label reading (Apple Vision)

        .target(
            name: "SpindleVision",
            path: "Packages/SpindleVision/Sources/SpindleVision",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleVisionTests",
            dependencies: ["SpindleVision"],
            path: "Packages/SpindleVision/Tests/SpindleVisionTests",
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
            dependencies: ["SpindleBrand", "SpindleDomain"],
            path: "Apps/SpindleBrand/Tests",
            swiftSettings: strictConcurrencySettings
        ),
    ]
    let macOSProducts: [Product] = [
        .library(name: "SpindleVision", targets: ["SpindleVision"]),
        .library(name: "SpindleVoice", targets: ["SpindleVoice"]),
    ]
#else
    let macOSTargets: [Target] = []
    let macOSProducts: [Product] = []
#endif

let package = Package(
    name: "SpindleWorkspace",
    platforms: [
        .iOS(.v18),
        .watchOS(.v11),
        .macOS(.v15),
    ],
    products: [
        .library(name: "SpindleDomain", targets: ["SpindleDomain"]),
        .library(name: "SpindleAnalytics", targets: ["SpindleAnalytics"]),
        .library(name: "SpindleSync", targets: ["SpindleSync"]),
        .library(name: "SpindleClew", targets: ["SpindleClew"]),
        .library(name: "SpindlePersistence", targets: ["SpindlePersistence"]),
    ] + macOSProducts,
    targets: [
        // MARK: - Pure Deterministic Test Support (Property Testing + Shrinking)

        .target(
            name: "SpindleTestSupport",
            path: "Packages/SpindleTestSupport/Sources/SpindleTestSupport",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Pure Domain Layer (ZERO framework/IO/UI dependencies)

        .target(
            name: "SpindleDomain",
            path: "Packages/SpindleDomain/Sources/SpindleDomain",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleDomainTests",
            dependencies: ["SpindleDomain", "SpindleTestSupport"],
            path: "Packages/SpindleDomain/Tests/SpindleDomainTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Pure Deterministic Analytics & Scoring Engine

        .target(
            name: "SpindleAnalytics",
            dependencies: ["SpindleDomain"],
            path: "Packages/SpindleAnalytics/Sources/SpindleAnalytics",
            resources: [.copy("OpenIPF.json")],
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleAnalyticsTests",
            dependencies: ["SpindleAnalytics", "SpindleDomain", "SpindleTestSupport"],
            path: "Packages/SpindleAnalytics/Tests/SpindleAnalyticsTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Health Sync & Source Adapters (HealthKit / Fitatu / Manual)

        .target(
            name: "SpindleSync",
            dependencies: ["SpindleDomain"],
            path: "Packages/SpindleSync/Sources/SpindleSync",
            resources: [.copy("Resources/reference-foods.tsv")],
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleSyncTests",
            dependencies: ["SpindleSync", "SpindleDomain", "SpindleTestSupport"],
            path: "Packages/SpindleSync/Tests/SpindleSyncTests",
            resources: [.copy("Fixtures")],
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Clew & Privacy Redaction Layer

        .target(
            name: "SpindleClew",
            dependencies: ["SpindleDomain", "SpindleAnalytics"],
            path: "Packages/SpindleClew/Sources/SpindleClew",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleClewTests",
            dependencies: [
                "SpindleClew",
                "SpindleDomain",
                "SpindleAnalytics",
                "SpindleSync",
                "SpindlePersistence",
                "SpindleTestSupport",
            ],
            path: "Packages/SpindleClew/Tests/SpindleClewTests",
            swiftSettings: strictConcurrencySettings
        ),

        // MARK: - Local-First Persistence Protocols & Adapters

        .target(
            name: "SpindlePersistence",
            dependencies: ["SpindleDomain"],
            path: "Packages/SpindlePersistence/Sources/SpindlePersistence",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindlePersistenceTests",
            dependencies: ["SpindlePersistence", "SpindleDomain", "SpindleTestSupport"],
            path: "Packages/SpindlePersistence/Tests/SpindlePersistenceTests",
            swiftSettings: strictConcurrencySettings
        ),
        .target(
            name: "SpindleGlance",
            dependencies: ["SpindleDomain"],
            path: "Apps/SpindleGlance/Sources",
            swiftSettings: strictConcurrencySettings
        ),
        .testTarget(
            name: "SpindleGlanceTests",
            dependencies: ["SpindleGlance", "SpindleDomain"],
            path: "Apps/SpindleGlance/Tests",
            swiftSettings: strictConcurrencySettings
        ),
    ] + macOSTargets
)
