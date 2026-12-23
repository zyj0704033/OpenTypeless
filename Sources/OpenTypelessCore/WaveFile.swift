import Foundation

/// Minimal 16-bit PCM WAV reader, used by the command-line test tool.
public enum WaveFile {
    public static func read(_ url: URL) throws -> (samples: [Float], rate: Int) {
        let d = [UInt8](try Data(contentsOf: url))
        func u16(_ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        func fail() -> Error { CocoaError(.fileReadCorruptFile) }
        guard d.count > 44, d[0..<4].elementsEqual("RIFF".utf8) else { throw fail() }
        var i = 12, rate = 0, channels = 0
        while i + 8 <= d.count {
            let size = u32(i + 4), body = i + 8
            if d[i..<i + 4].elementsEqual("fmt ".utf8), body + 16 <= d.count {
                guard u16(body + 14) == 16 else { throw fail() }
                channels = u16(body + 2); rate = u32(body + 4)
            } else if d[i..<i + 4].elementsEqual("data".utf8), channels > 0 {
                let end = min(body + size, d.count)
                let samples = stride(from: body, to: end - 1, by: 2 * channels).map {
                    Float(Int16(bitPattern: UInt16(u16($0)))) / 32768
                }
                return (samples, rate)
            }
            i = body + size + size % 2
        }
        throw fail()
    }

    /// Linear resampling; good enough for tests.
    public static func resample(_ x: [Float], from: Int, to: Int) -> [Float] {
        guard from != to, x.count > 1 else { return x }
        let step = Double(from) / Double(to)
        return (0..<Int(Double(x.count - 1) / step)).map {
            let p = Double($0) * step, k = Int(p), f = Float(p - Double(k))
            return x[k] * (1 - f) + x[k + 1] * f
        }
    }
}
