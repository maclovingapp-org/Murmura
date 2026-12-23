// swift-tools-version: 6.2
import PackageDescription

// Murmura's domain logic: the sound catalogue, mixes and their storage, the timer, drift, fades,
// the noise generators, the loop preparation and the real-time voice kernel. No interface code,
// no AVFoundation: everything here runs (and is tested) headless.
let package = Package(
    name: "MurmuraCore",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "MurmuraCore", targets: ["MurmuraCore"]),
    ],
    targets: [
        .target(name: "MurmuraCore"),
        .testTarget(name: "MurmuraCoreTests", dependencies: ["MurmuraCore"]),
    ]
)
