import Foundation

/// Splits a growing 16 kHz mono recording into pieces the recognizer handles well,
/// cutting at pauses. Finished pieces can be recognized while the user keeps talking,
/// so a long dictation does not mean a long wait at the end.
public struct AudioSegmenter: Sendable {
    public static let sampleRate = 16_000

    let frame = 320  // 20 ms
    let minSegment: Int
    let maxSegment: Int
    let eagerAfter: Int
    let longPause: Int
    let shortPause: Int
    private var buffer: [Float] = []
    private var levels: [Float] = []
    /// Loudness of this speaker in the last finished segment; 0 before the first cut.
    private var speechLevel: Float = 0

    /// Cutting mid-sentence costs accuracy, so early on only a clear pause counts.
    /// After `eagerAfter` seconds a short one will do, to keep the final wait bounded.
    public init(minSeconds: Double = 6, eagerAfter: Double = 13, maxSeconds: Double = 24) {
        minSegment = Int(minSeconds * Double(Self.sampleRate))
        maxSegment = Int(maxSeconds * Double(Self.sampleRate))
        self.eagerAfter = Int(eagerAfter * Double(Self.sampleRate)) / 320
        longPause = 35  // 0.7 s
        shortPause = 16  // 0.32 s
    }

    /// Adds samples and returns every segment that is now complete.
    public mutating func append(_ samples: [Float]) -> [[Float]] {
        buffer += samples
        while (levels.count + 1) * frame <= buffer.count {
            let start = levels.count * frame
            levels.append(AudioLevel.rms(buffer[start..<start + frame]))
        }
        var out: [[Float]] = []
        while let cut = nextCut() {
            out.append(Array(buffer[..<cut]))
            speechLevel = levels[..<(cut / frame)].sorted()[cut / frame * 9 / 10]
            buffer.removeFirst(cut)
            levels.removeFirst(cut / frame)
        }
        return out
    }

    /// Returns whatever is left and clears the state. A remainder without any sustained
    /// sound (only breath, taps or key clicks) is dropped: recognizers turn it into invented words.
    public mutating func finish() -> [Float] {
        defer { buffer = []; levels = []; speechLevel = 0 }
        if speechLevel > 0 {
            let audible = max(0.003, speechLevel * 0.15)
            var run = 0, longest = 0
            for level in levels {
                run = level > audible ? run + 1 : 0
                longest = max(longest, run)
            }
            if longest < 5 { return [] }  // a spoken syllable lasts at least 100 ms
        }
        return buffer
    }

    private func nextCut() -> Int? {
        guard buffer.count >= minSegment else { return nil }
        let threshold = pauseThreshold()
        var run = 0
        for i in (minSegment / frame)..<max(minSegment / frame, min(levels.count, maxSegment / frame)) {
            run = levels[i] < threshold ? run + 1 : 0
            if run >= (i < eagerAfter ? longPause : shortPause) { return (i - run / 2) * frame }
        }
        guard buffer.count >= maxSegment else { return nil }
        // No clear pause: cut at the quietest 200 ms in the second half.
        let lo = maxSegment / frame / 2, hi = min(levels.count, maxSegment / frame) - 10
        var best = lo, bestSum = Float.greatestFiniteMagnitude
        for i in lo..<hi {
            let sum = levels[i..<i + 10].reduce(0, +)
            if sum < bestSum { bestSum = sum; best = i }
        }
        return (best + 5) * frame
    }

    /// Relative to this speaker and room: well below speech, above the noise floor.
    private func pauseThreshold() -> Float {
        let sorted = levels.sorted()
        let floor = sorted[sorted.count / 20], loud = sorted[sorted.count * 9 / 10]
        return max(0.0008, floor + (loud - floor) * 0.12)
    }
}

public enum AudioLevel {
    public static func rms<C: Collection>(_ samples: C) -> Float where C.Element == Float {
        guard !samples.isEmpty else { return 0 }
        return (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    /// 0...1 for the waveform display.
    public static func meter(_ rms: Float) -> Float {
        let db = 20 * log10(max(rms, 1e-6))
        return min(1, max(0, (db + 55) / 40))
    }

    /// Whether the recording holds anything worth recognizing. Recognizers tend to
    /// invent words when given silence.
    public static func hasSpeech(_ samples: [Float]) -> Bool {
        let frame = 320
        guard samples.count >= frame * 8 else { return false }
        var active = 0
        for start in stride(from: 0, to: samples.count - frame + 1, by: frame)
        where rms(samples[start..<start + frame]) > 0.003 { active += 1 }
        return active >= 6
    }
}
