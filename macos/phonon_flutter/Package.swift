// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "phonon_flutter",
    platforms: [
        .macOS("15.0")
    ],
    products: [
        .library(name: "phonon-flutter", targets: ["phonon_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "phonon_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                "phonon_flutter_keepalive",
            ]
        ),
        // C, as a target of its own: a Swift Package target holds one language.
        .target(
            name: "phonon_flutter_keepalive",
            dependencies: ["PhononCore"]
        ),
        // Phonon runtime 0.8.4 (MIT OR Apache-2.0), a dynamic library built by
        // scripts/build_native.sh. Dynamic, so its exported symbols survive
        // the App Store archive's stripping: the Dart side finds them with
        // DynamicLibrary.process(). A plain dylib rather than a framework:
        // pub would turn a macOS framework's symlinks into copies.
        .binaryTarget(
            name: "PhononCore",
            path: "Frameworks/PhononCore.xcframework"
        ),
    ]
)
