import Foundation
import OpenTypelessCore

public protocol SpeechRecognizer: Sendable {
    nonisolated var model: ModelID { get }
    /// Expects 16 kHz mono samples.
    func transcribe(_ samples: [Float]) async -> String
    /// Returns false if the model has to be loaded again to use new words.
    func updateVocabulary(_ words: [String]) async -> Bool
}

public enum SpeechEngine {
    /// Slow; call it off the main thread.
    public static func load(_ model: ModelID, directory: URL, vocabulary: [String]) async throws -> any SpeechRecognizer {
        let missing = ModelCatalog.info(model).requiredFiles.filter {
            !FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
        guard missing.isEmpty else {
            throw SpeechEngineError(errorDescription: "模型文件不完整，缺少 \(missing.joined(separator: "、"))")
        }
        switch model {
        case .senseVoice, .qwen3: return try Recognizer(model: model, directory: directory, vocabulary: vocabulary)
        case .qwen3Large: return try await LlamaRecognizer(model: model, directory: directory, vocabulary: vocabulary)
        }
    }
}
