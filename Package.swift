// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WallpaperTodo",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "WallpaperTodo", targets: ["WallpaperTodo"])
    ],
    targets: [
        .executableTarget(
            name: "WallpaperTodo",
            path: "Sources/WallpaperTodo"
        )
    ]
)
