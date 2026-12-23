import CLlama
import Foundation
import OpenTypelessCore

/// Qwen3-ASR through llama.cpp, on the GPU where there is one.
public actor LlamaRecognizer: SpeechRecognizer {
    private nonisolated(unsafe) let handle: OpaquePointer
    public nonisolated let model: ModelID
    private var vocabulary: [String]

    init(model: ModelID, directory: URL, vocabulary: [String]) async throws {
        self.model = model
        self.vocabulary = vocabulary
        let files = ModelCatalog.info(model).requiredFiles.map { directory.appendingPathComponent($0).path }
        let backends = ProcessInfo.processInfo.environment["LLAMA_BACKENDS"]
        guard let h = ot_llama_load(files[0], files[1], backends, Int32(Recognizer.defaultThreads)) else {
            throw SpeechEngineError(errorDescription: "语音模型加载失败")
        }
        handle = h
        // The first run compiles GPU programs; do that now rather than on the first dictation.
        _ = run((0..<16_000).map { 0.05 * sin(Float($0) * 0.08) })
    }

    deinit { ot_llama_free(handle) }

    public func updateVocabulary(_ words: [String]) -> Bool {
        vocabulary = words
        return true
    }

    public func transcribe(_ samples: [Float]) -> String {
        AudioLevel.hasSpeech(samples) ? run(samples) : ""
    }

    private func run(_ samples: [Float]) -> String {
        // Only Chinese hints: with English words in the context, this model tends to take mixed speech
        // for English and translates it. It hears English words well anyway, and the LLM gets the full list.
        let hints = vocabulary.filter { $0.range(of: #"\p{Han}"#, options: .regularExpression) != nil }
        let context = hints.prefix(100).joined(separator: "、")
        let prompt = "<|im_start|>system\n\(context)<|im_end|>\n"
            + "<|im_start|>user\n\(String(cString: ot_llama_audio_marker()))<|im_end|>\n<|im_start|>assistant\n"
        // Nobody speaks more than about 12 tokens a second; the limit stops runaway repetition.
        let limit = 40 + samples.count * 12 / AudioSegmenter.sampleRate
        var out = [CChar](repeating: 0, count: 16_384)
        let n = ot_llama_run(handle, prompt, samples, samples.count, Int32(limit), &out, out.count)
        guard n > 0 else { return "" }
        return Self.parse(String(decoding: out.prefix(Int(n)).map(UInt8.init(bitPattern:)), as: UTF8.self))
    }

    /// The model answers `language Chinese<asr_text>你好`.
    static func parse(_ reply: String) -> String {
        guard let mark = reply.range(of: "<asr_text>") else { return "" }
        return String(reply[mark.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
