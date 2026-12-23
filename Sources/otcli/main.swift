// Developer tool: runs the same pipeline as the app on WAV files.
//   otcli <senseVoice|qwen3|qwen3Large> <model-dir> [--terms a,b] [--polish] file.wav...
// --polish reads OPENTYPELESS_API_KEY (and optionally OPENTYPELESS_BASE_URL).
import Foundation
import OpenTypelessCore
import SpeechEngine

var args = Array(CommandLine.arguments.dropFirst())
var terms: [String] = []
if let i = args.firstIndex(of: "--terms"), i + 1 < args.count {
    terms = args[i + 1].split(separator: ",").map(String.init)
    args.removeSubrange(i...i + 1)
}
let polish = args.contains("--polish")
args.removeAll { $0 == "--polish" }
guard args.count >= 3, let model = ModelID(rawValue: args[0]) else {
    print("usage: otcli <senseVoice|qwen3> <model-dir> [--terms a,b] [--polish] file.wav...")
    exit(2)
}

let clock = ContinuousClock()
let t0 = clock.now
let recognizer = try await SpeechEngine.load(model, directory: URL(fileURLWithPath: args[1]), vocabulary: terms)
print("load \(clock.now - t0)")

for file in args.dropFirst(2) {
    let (x, rate) = try WaveFile.read(URL(fileURLWithPath: file))
    let samples = WaveFile.resample(x, from: rate, to: AudioSegmenter.sampleRate)
    var segmenter = AudioSegmenter()
    var parts: [String] = []
    var segments = 0
    let t = clock.now
    // Feed in 100 ms chunks, like the microphone does.
    for s in stride(from: 0, to: samples.count, by: 1600) {
        for seg in segmenter.append(Array(samples[s..<min(s + 1600, samples.count)])) {
            parts.append(await recognizer.transcribe(seg)); segments += 1
        }
    }
    parts.append(await recognizer.transcribe(segmenter.finish()))
    let took = clock.now - t
    let raw = TextCleaner.join(parts)
    let cleaned = PersonalDictionary(terms: terms).apply(to: TextCleaner.clean(TextCleaner.simplified(raw)))
    let seconds = Double(samples.count) / Double(AudioSegmenter.sampleRate)
    print("\n\(URL(fileURLWithPath: file).lastPathComponent) \(String(format: "%.1f", seconds))s, \(segments + 1) seg, \(took)")
    print("raw:   \(raw)\nclean: \(cleaned)")
    if polish {
        let env = ProcessInfo.processInfo.environment
        let p = Polisher(baseURL: env["OPENTYPELESS_BASE_URL"] ?? Settings().baseURL,
                         model: Settings().llmModel, apiKey: env["OPENTYPELESS_API_KEY"] ?? "")
        do { print("final: \(try await p.polish(PolishRequest(transcript: cleaned, style: .tidy, vocabulary: terms)))") }
        catch { print("polish failed: \(error.localizedDescription)") }
    }
}
