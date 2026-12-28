// swift-tools-version: 6.0
import PackageDescription

// MilebookCore is plain Swift and is tested on Linux as well as on a Mac.
// MilebookStore needs SQLite through GRDB and is built on a Mac only.
var products: [Product] = [.library(name: "MilebookCore", targets: ["MilebookCore"])]
var dependencies: [Package.Dependency] = []
var targets: [Target] = [
    .target(name: "MilebookCore", resources: [.process("Resources")]),
    // Invented travel histories in the real file formats, for tests. Never anyone's own.
    .target(name: "MadeUpHistory", dependencies: ["MilebookCore"]),
    .executableTarget(name: "makehistory", dependencies: ["MadeUpHistory"]),
    .testTarget(name: "MilebookCoreTests", dependencies: ["MilebookCore", "MadeUpHistory"]),
]

#if os(macOS)
products.append(.library(name: "MilebookStore", targets: ["MilebookStore"]))
dependencies.append(.package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"))
targets += [
    .target(name: "MilebookStore", dependencies: ["MilebookCore", .product(name: "GRDB", package: "GRDB.swift")]),
    .testTarget(name: "MilebookStoreTests", dependencies: ["MilebookStore", "MadeUpHistory"]),
]
#endif

let package = Package(
    name: "MilebookKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: products,
    dependencies: dependencies,
    targets: targets
)
