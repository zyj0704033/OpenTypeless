import AVFoundation
import OpenTypelessCore

struct AppError: Error, LocalizedError { var errorDescription: String? }

/// Captures the microphone as 16 kHz mono float samples.
final class AudioRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    // All mutable state is confined to `queue`.
    private let queue = DispatchQueue(label: "OpenTypeless.audio", qos: .userInteractive)
    private var session: AVCaptureSession?
    private var sink: AsyncStream<[Float]>.Continuation?
    private var onLevel: (@Sendable (Float) -> Void)?

    static func microphones() -> [(id: String, name: String)] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
        ).devices.map { ($0.uniqueID, $0.localizedName) }
    }

    func start(deviceID: String?, onLevel: @escaping @Sendable (Float) -> Void,
               onFailure: @escaping @Sendable (String) -> Void) -> AsyncStream<[Float]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [Float].self)
        queue.async { [self] in
            teardown()
            sink = continuation
            self.onLevel = onLevel
            do { try open(deviceID) } catch {
                teardown()
                onFailure(error.localizedDescription)
            }
        }
        return stream
    }

    /// Stops after a short tail so the last syllable is not clipped.
    func stop(tail: Double = 0.15) {
        queue.asyncAfter(deadline: .now() + tail) { [self] in teardown() }
    }

    private func open(_ deviceID: String?) throws {
        // A chosen microphone that is unplugged falls back to the system default.
        guard let device = deviceID.flatMap(AVCaptureDevice.init(uniqueID:)) ?? AVCaptureDevice.default(for: .audio)
        else { throw AppError(errorDescription: "没有找到麦克风") }
        let s = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Double(AudioSegmenter.sampleRate),
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard s.canAddInput(input), s.canAddOutput(output) else {
            throw AppError(errorDescription: "麦克风“\(device.localizedName)”无法使用")
        }
        s.addInput(input)
        s.addOutput(output)
        s.startRunning()
        guard s.isRunning else { throw AppError(errorDescription: "麦克风启动失败") }
        session = s
    }

    private func teardown() {
        session?.stopRunning()
        session = nil
        sink?.finish()
        sink = nil
        onLevel = nil
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return }
        let bytes = CMBlockBufferGetDataLength(block)
        var samples = [Float](repeating: 0, count: bytes / MemoryLayout<Float>.size)
        guard !samples.isEmpty else { return }
        let status = samples.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
        }
        guard status == kCMBlockBufferNoErr else { return }
        onLevel?(AudioLevel.meter(AudioLevel.rms(samples)))
        sink?.yield(samples)
    }
}
