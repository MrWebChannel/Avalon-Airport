// swift-tools-version: 5.9
// AvalonKit: the shared code for every Avalon app (iPhone + iPad, Apple TV, Apple Watch, widgets).
// One third-party dependency: Yams, for reading and writing YAML (.avj files, hub files, engine files).
//
// Modules (who may use what is in spec/domain-model.md, "Device roles"):
//   Model      Hub, Airport, Airline, Flight, Journey, BoardingPass, Passport parts, sample data. No Yams. All devices.
//   YAML       reading and writing hub files, manifests (.avj) and engine files. All devices.
//   Engine     EngineRunner (JavaScriptCore), default engines, FlightTower, Ground Crew. iPhone/iPad (and the demo).
//              Never linked by the watch app: watchOS has no JavaScriptCore.
//   JetStream  the Jet-Stream package format. All devices.
//   Passport   the Passport holder (results only, no logic). All devices.
//   Visuals    shared SwiftUI pieces. All devices.

import PackageDescription

let package = Package(
    name: "AvalonKit",
    platforms: [.iOS(.v17), .macOS(.v14), .tvOS(.v17), .watchOS(.v10)],
    products: [
        .library(name: "Model", targets: ["Model"]),
        .library(name: "YAML", targets: ["YAML"]),
        .library(name: "Engine", targets: ["Engine"]),
        .library(name: "JetStream", targets: ["JetStream"]),
        .library(name: "Passport", targets: ["Passport"]),
        .library(name: "Visuals", targets: ["Visuals"]),
        .executable(name: "avalon-demo", targets: ["avalon-demo"])
    ],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0")
    ],
    targets: [
        .target(name: "Model"),
        .target(name: "YAML", dependencies: ["Model", "Yams"]),
        .target(name: "Passport", dependencies: ["Model"]),
        .target(name: "Engine", dependencies: ["Model", "YAML", "Passport"]),
        .target(name: "JetStream", dependencies: ["Model", "Yams"]),
        .target(name: "Visuals", dependencies: ["Model"]),
        .executableTarget(name: "avalon-demo", dependencies: ["Model", "YAML", "Engine", "JetStream", "Passport"]),
        .testTarget(name: "AvalonKitTests", dependencies: ["Model", "YAML", "Engine", "JetStream", "Passport"])
    ]
)
