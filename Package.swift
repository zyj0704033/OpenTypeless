// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Folder holding the prebuilt sherpa-onnx library; scripts/fetch-sherpa.sh fills it.
let sherpaLib = ProcessInfo.processInfo.environment["SHERPA_LIB"]
    ?? Context.packageDirectory + "/vendor/sherpa-onnx/lib"

#if os(macOS)
let sherpaLinking: [LinkerSetting] = [
    .unsafeFlags(["-L\(sherpaLib)"]),
    .linkedLibrary("c++"), .linkedFramework("Foundation"),
] + [
    "sherpa-onnx-c-api", "sherpa-onnx-core", "sherpa-onnx-fst", "sherpa-onnx-fstfar", "sherpa-onnx-fstlookahead",
    "sherpa-onnx-fstngram", "sherpa-onnx-kaldifst-core", "kaldi-decoder-core", "kaldi-hmm-gmm-core",
    "kaldi-native-fbank-core", "kaldi-native-io-core", "kissfft-float", "ssentencepiece_core", "utf8proc", "onnxruntime",
].map { .linkedLibrary($0) }
#else
let sherpaLinking: [LinkerSetting] = [
    .unsafeFlags(["-L\(sherpaLib)", "-Xlinker", "-rpath", "-Xlinker", sherpaLib]),
    .linkedLibrary("sherpa-onnx-c-api"), .linkedLibrary("onnxruntime"),
]
#endif

var targets: [Target] = [
    .target(name: "OpenTypelessCore"),
    .target(name: "CSherpaOnnx"),
    .target(name: "SpeechEngine", dependencies: ["OpenTypelessCore", "CSherpaOnnx"], linkerSettings: sherpaLinking),
    .executableTarget(name: "otcli", dependencies: ["OpenTypelessCore", "SpeechEngine"]),
    .testTarget(name: "OpenTypelessCoreTests", dependencies: ["OpenTypelessCore"]),
]
#if os(macOS)
targets.append(.executableTarget(
    name: "OpenTypeless", dependencies: ["OpenTypelessCore", "SpeechEngine"],
    swiftSettings: [.swiftLanguageMode(.v5)]))
#endif

let package = Package(name: "OpenTypeless", platforms: [.macOS(.v15)], targets: targets)
