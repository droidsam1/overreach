// swift-tools-version: 6.0
// OverreachKit: modules that need Apple frameworks (SwiftUI, SwiftData, HealthKit, Keychain).
// Dependency rules are documented in CLAUDE.md and ADR-0002. Features never depend on each other
// or on concrete data modules.
import PackageDescription

let core = "OverreachCore"

/// What every feature may depend on (ADR-0014): value types, shared display helpers and the design system. Its own
/// presentation module is added per target. No Analytics: views don't run rules (also checked by SwiftLint, because
/// SwiftPM lets a target import the modules of its transitive dependencies).
let uiDependencies: [Target.Dependency] = [
    .product(name: "Domain", package: core),
    .product(name: "PresentationKit", package: core),
    "DesignSystem",
    "DomainDisplay",
]

let package = Package(
    name: "OverreachKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "Persistence", targets: ["Persistence"]),
        .library(name: "HealthKitSource", targets: ["HealthKitSource"]),
        .library(name: "GarminSource", targets: ["GarminSource"]),
        .library(name: "WeatherSource", targets: ["WeatherSource"]),
        .library(name: "AIKit", targets: ["AIKit"]),
        .library(name: "LocalAlerts", targets: ["LocalAlerts"]),
        .library(name: "DiagnosticsStore", targets: ["DiagnosticsStore"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "DomainDisplay", targets: ["DomainDisplay"]),
        .library(name: "FeatureToday", targets: ["FeatureToday"]),
        .library(name: "FeatureWorkout", targets: ["FeatureWorkout"]),
        .library(name: "FeatureHistory", targets: ["FeatureHistory"]),
        .library(name: "FeatureTrends", targets: ["FeatureTrends"]),
        .library(name: "FeatureExercises", targets: ["FeatureExercises"]),
        .library(name: "FeaturePlan", targets: ["FeaturePlan"]),
        .library(name: "FeatureAssistant", targets: ["FeatureAssistant"]),
        .library(name: "FeatureSettings", targets: ["FeatureSettings"]),
        .library(name: "FeatureOnboarding", targets: ["FeatureOnboarding"]),
    ],
    dependencies: [
        .package(path: "../OverreachCore"),
    ],
    targets: [
        // MARK: Data
        .target(name: "Persistence", dependencies: [.product(name: "Domain", package: core)]),
        .target(name: "HealthKitSource", dependencies: [.product(name: "Domain", package: core)]),
        .target(name: "WeatherSource", dependencies: [
            .product(name: "Domain", package: core),
            .product(name: "WeatherImport", package: core),
        ]),
        .target(name: "GarminSource", dependencies: [
            .product(name: "Domain", package: core),
            .product(name: "GarminImport", package: core),
        ]),
        .target(name: "AIKit", dependencies: [
            .product(name: "Domain", package: core),
            .product(name: "Reports", package: core),
        ]),

        .target(name: "LocalAlerts", dependencies: [.product(name: "Domain", package: core)]),
        .target(name: "DiagnosticsStore", dependencies: [.product(name: "Domain", package: core)]),

        // MARK: UI foundation
        // Generic components that take display values: no domain types (ADR-0014).
        .target(name: "DesignSystem"),
        // The only place domain states become DesignSystem display values, so screens cannot map them differently.
        .target(name: "DomainDisplay", dependencies: [
            .product(name: "Domain", package: core), .product(name: "PresentationKit", package: core), "DesignSystem",
        ]),

        // MARK: Features (UI only; logic comes from the presentation modules)
        .target(name: "FeatureToday", dependencies: uiDependencies + [
            "AIKit", .product(name: "TodayPresentation", package: core),
        ]),
        .target(name: "FeatureWorkout", dependencies: uiDependencies + [
            .product(name: "WorkoutPresentation", package: core),
        ]),
        .target(name: "FeatureHistory", dependencies: uiDependencies + [
            .product(name: "HistoryPresentation", package: core),
        ]),
        .target(name: "FeatureTrends", dependencies: uiDependencies + [
            .product(name: "TrendsPresentation", package: core),
        ]),
        .target(name: "FeatureExercises", dependencies: uiDependencies + [
            .product(name: "ExercisesPresentation", package: core),
        ], resources: [.process("Resources")]),
        .target(name: "FeaturePlan", dependencies: uiDependencies + [
            .product(name: "PlanPresentation", package: core),
        ]),
        .target(name: "FeatureAssistant", dependencies: uiDependencies + [
            "AIKit", .product(name: "AssistantPresentation", package: core),
        ]),
        .target(name: "FeatureSettings", dependencies: uiDependencies + [
            .product(name: "SettingsPresentation", package: core),
        ]),
        .target(name: "FeatureOnboarding", dependencies: uiDependencies + [
            .product(name: "OnboardingPresentation", package: core),
        ]),

        // MARK: Tests
        .testTarget(name: "HealthKitSourceTests", dependencies: [
            "HealthKitSource", .product(name: "Domain", package: core),
        ]),
        .testTarget(name: "AIKitTests", dependencies: ["AIKit", .product(name: "Domain", package: core)]),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem"]),
        .testTarget(name: "DiagnosticsStoreTests", dependencies: [
            "DiagnosticsStore", .product(name: "Domain", package: core),
        ]),
        .testTarget(name: "DomainDisplayTests", dependencies: [
            "DomainDisplay", "DesignSystem", .product(name: "Domain", package: core),
        ]),
        .testTarget(name: "PersistenceTests", dependencies: [
            "Persistence", .product(name: "Domain", package: core), .product(name: "Fixtures", package: core),
        ], resources: [.copy("Fixtures")]),
        // Backup model against the real backup service (Persistence); the rest of Settings is tested in Core.
        .testTarget(name: "SettingsIntegrationTests", dependencies: [
            "Persistence", .product(name: "Domain", package: core),
            .product(name: "SettingsPresentation", package: core),
        ]),
    ]
)
