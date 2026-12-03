// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TasksPlus",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "TasksPlus", path: "Sources/TasksPlus")
    ]
)
