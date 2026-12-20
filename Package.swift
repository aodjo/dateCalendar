// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "DateCalendar",
    platforms: [.macOS("26.0")],
    targets: [
        .executableTarget(name: "DateCalendar"),
        .testTarget(name: "DateCalendarTests", dependencies: ["DateCalendar"])
    ])
