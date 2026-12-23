import Foundation

public struct ModelInfo: Sendable {
    public var id: ModelID
    public var name: String
    public var detail: String
    public var archive: URL
    public var bytes: Int64
    public var sha256: String
    public var requiredFiles: [String]
}

public enum ModelCatalog {
    private static let base = "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/"

    public static func info(_ id: ModelID) -> ModelInfo {
        switch id {
        case .senseVoice:
            return ModelInfo(
                id: id, name: "SenseVoice", detail: "最快，内存占用约 0.7 GB，中英混说时容易出错",
                archive: URL(string: base + "sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17.tar.bz2")!,
                bytes: 163_002_883, sha256: "7d1efa2138a65b0b488df37f8b89e3d91a60676e416f515b952358d83dfd347e",
                requiredFiles: ["model.int8.onnx", "tokens.txt"])
        case .qwen3:
            return ModelInfo(
                id: id, name: "Qwen3-ASR 0.6B", detail: "推荐。更准，尤其是中英混说，内存占用约 2.5 GB",
                archive: URL(string: base + "sherpa-onnx-qwen3-asr-0.6B-int8-2026-03-25.tar.bz2")!,
                bytes: 878_702_423, sha256: "393f8a14e2f5fb96746aaab342997a40641001fbd5bf9592a080a8329178ee96",
                requiredFiles: ["conv_frontend.onnx", "encoder.int8.onnx", "decoder.int8.onnx",
                                "tokenizer/vocab.json", "tokenizer/merges.txt"])
        }
    }
}
