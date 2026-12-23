import CSherpaOnnx
import Foundation
import OpenTypelessCore

public struct SpeechEngineError: Error, LocalizedError {
    public var errorDescription: String?
}

/// Local speech recognition. An actor, so only one decode runs at a time and never on the main thread.
public actor Recognizer {
    // Only touched inside the actor and in deinit.
    private nonisolated(unsafe) let handle: OpaquePointer
    public nonisolated let model: ModelID

    /// `vocabulary` is passed to models that accept hint words (Qwen3-ASR).
    public init(model: ModelID, directory: URL, vocabulary: [String] = [], threads: Int = Recognizer.defaultThreads) throws {
        self.model = model
        let missing = ModelCatalog.info(model).requiredFiles.filter {
            !FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
        guard missing.isEmpty else {
            throw SpeechEngineError(errorDescription: "模型文件不完整，缺少 \(missing.joined(separator: "、"))")
        }

        var owned: [UnsafeMutablePointer<CChar>] = []
        defer { owned.forEach { free($0) } }
        func c(_ s: String) -> UnsafePointer<CChar> {
            let p = strdup(s)!
            owned.append(p)
            return UnsafePointer(p)
        }
        func path(_ name: String) -> UnsafePointer<CChar> { c(directory.appendingPathComponent(name).path) }

        var config = SherpaOnnxOfflineRecognizerConfig()
        config.feat_config.sample_rate = Int32(AudioSegmenter.sampleRate)
        config.feat_config.feature_dim = 80
        config.decoding_method = c("greedy_search")
        config.model_config.num_threads = Int32(threads)
        config.model_config.provider = c("cpu")
        switch model {
        case .senseVoice:
            config.model_config.tokens = path("tokens.txt")
            config.model_config.sense_voice.model = path("model.int8.onnx")
            config.model_config.sense_voice.language = c("auto")
            config.model_config.sense_voice.use_itn = 1
        case .qwen3:
            config.model_config.tokens = c("")
            config.model_config.qwen3_asr.conv_frontend = path("conv_frontend.onnx")
            config.model_config.qwen3_asr.encoder = path("encoder.int8.onnx")
            config.model_config.qwen3_asr.decoder = path("decoder.int8.onnx")
            config.model_config.qwen3_asr.tokenizer = path("tokenizer")
            config.model_config.qwen3_asr.max_total_len = 1024
            config.model_config.qwen3_asr.max_new_tokens = 400
            config.model_config.qwen3_asr.temperature = 1e-6
            config.model_config.qwen3_asr.top_p = 0.8
            config.model_config.qwen3_asr.seed = 42
            config.model_config.qwen3_asr.hotwords = c(vocabulary.prefix(60).joined(separator: ","))
        }
        guard let h = SherpaOnnxCreateOfflineRecognizer(&config) else {
            throw SpeechEngineError(errorDescription: "语音模型加载失败")
        }
        handle = h
    }

    /// Efficiency cores slow the whole decode down, so count only performance cores.
    public static let defaultThreads: Int = {
        #if canImport(Darwin)
        var n: Int32 = 0, size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &n, &size, nil, 0) == 0, n > 0 { return min(8, max(2, Int(n))) }
        #endif
        return 4
    }()

    deinit { SherpaOnnxDestroyOfflineRecognizer(handle) }

    /// Expects 16 kHz mono samples.
    public func transcribe(_ samples: [Float]) -> String {
        guard AudioLevel.hasSpeech(samples), let stream = SherpaOnnxCreateOfflineStream(handle) else { return "" }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        samples.withUnsafeBufferPointer {
            SherpaOnnxAcceptWaveformOffline(
                stream, Int32(AudioSegmenter.sampleRate), $0.baseAddress, Int32($0.count))
        }
        SherpaOnnxDecodeOfflineStream(handle, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else { return "" }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        return result.pointee.text.map { String(cString: $0) } ?? ""
    }
}
