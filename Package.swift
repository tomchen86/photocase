// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Photocase",
    defaultLocalization: "zh-Hant",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "PhotocaseCore", targets: ["PhotocaseCore"]),
        .library(name: "PhotocaseAppModel", targets: ["PhotocaseAppModel"]),
        .executable(name: "photocase", targets: ["photocase"]),
    ],
    targets: [
        // The library's file formats and every rule about them. Imports no interface framework (ADR-0002).
        .target(name: "PhotocaseCore"),
        // What the app shows and decides, without its views. Imports no interface framework (ADR-0013).
        .target(
            name: "PhotocaseAppModel", dependencies: ["PhotocaseCore"], resources: [.process("Localizable.xcstrings")]),
        // The command-line tool an agent uses to organize a library.
        .executableTarget(name: "photocase", dependencies: ["PhotocaseCore"]),
        // The tool too: one test checks what it prints.
        .testTarget(name: "PhotocaseCoreTests", dependencies: ["PhotocaseCore", "photocase"]),
        .testTarget(name: "PhotocaseAppModelTests", dependencies: ["PhotocaseCore", "PhotocaseAppModel"]),
        // The tests that cite requirement IDs (AGENTS.md, "Acceptance tests").
        .testTarget(
            name: "AcceptanceTests",
            // The tool too: some tests run it as a person would.
            dependencies: ["PhotocaseCore", "PhotocaseAppModel", "photocase"],
            // Small photo files that carry tags (RECORDS-28.4). How they were made: Fixtures/make.sh.
            resources: [.copy("Fixtures")]
        ),
    ]
)
