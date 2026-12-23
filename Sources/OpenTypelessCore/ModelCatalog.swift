import Foundation

public struct ModelFile: Sendable {
    /// Tried in order. Every download is checked against `sha256`, so a mirror cannot alter it.
    public var sources: [URL]
    public var bytes: Int64
    public var sha256: String
    /// nil for a .tar.bz2 archive that is unpacked into the model folder.
    public var name: String?
}

public struct ModelInfo: Sendable {
    public var id: ModelID
    public var name: String
    public var detail: String
    public var files: [ModelFile]
    public var requiredFiles: [String]
    public var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }
}

public enum ModelCatalog {
    private static func sherpa(_ name: String, _ bytes: Int64, _ sha256: String) -> ModelFile {
        let base = "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/"
        return ModelFile(sources: [URL(string: base + name + ".tar.bz2")!], bytes: bytes, sha256: sha256, name: nil)
    }

    private static func huggingFace(_ repo: String, _ revision: String, _ name: String,
                                    _ bytes: Int64, _ sha256: String) -> ModelFile {
        // The second host is a mirror for networks where Hugging Face is unreachable.
        let sources = ["huggingface.co", "hf-mirror.com"].map {
            URL(string: "https://\($0)/\(repo)/resolve/\(revision)/\(name)")!
        }
        return ModelFile(sources: sources, bytes: bytes, sha256: sha256, name: name)
    }

    public static func info(_ id: ModelID) -> ModelInfo {
        switch id {
        case .senseVoice:
            return ModelInfo(
                id: id, name: "SenseVoice", detail: "最快，内存占用约 0.7 GB，中英混说时容易出错",
                files: [sherpa("sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17", 163_002_883,
                               "7d1efa2138a65b0b488df37f8b89e3d91a60676e416f515b952358d83dfd347e")],
                requiredFiles: ["model.int8.onnx", "tokens.txt"])
        case .qwen3:
            return ModelInfo(
                id: id, name: "Qwen3-ASR 0.6B", detail: "中英混说较准，内存占用约 2.5 GB",
                files: [sherpa("sherpa-onnx-qwen3-asr-0.6B-int8-2026-03-25", 878_702_423,
                               "393f8a14e2f5fb96746aaab342997a40641001fbd5bf9592a080a8329178ee96")],
                requiredFiles: ["conv_frontend.onnx", "encoder.int8.onnx", "decoder.int8.onnx",
                                "tokenizer/vocab.json", "tokenizer/merges.txt"])
        case .qwen3Large:
            let repo = "ggml-org/Qwen3-ASR-1.7B-GGUF", revision = "3b2c29585c2180452ccb14d3b6b58127f352400d"
            let model = "Qwen3-ASR-1.7B-Q8_0.gguf", audio = "mmproj-Qwen3-ASR-1.7B-Q8_0.gguf"
            return ModelInfo(
                id: id, name: "Qwen3-ASR 1.7B", detail: "最准，使用 GPU 运行，内存占用约 4.5 GB",
                files: [
                    huggingFace(repo, revision, model, 2_165_035_232,
                                "cd5f5ce9d7c9c03ff47d54d7f2726e63a39e61e3001640c5d08b6e4d3aed1e6d"),
                    huggingFace(repo, revision, audio, 355_709_376,
                                "24eaf9a96fa94fe36ed0c1de68d44cccdb3f2229ee614e5b1b5bab951bc37883"),
                ],
                requiredFiles: [model, audio])
        }
    }
}
