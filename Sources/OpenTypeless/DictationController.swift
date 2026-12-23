import AppKit
import OpenTypelessCore
import SpeechEngine

/// Runs one dictation from key press to inserted text.
@MainActor
final class DictationController {
    private static let maxSeconds: Double = 600

    private let state: AppState
    private let recorder = AudioRecorder()
    private let hotkeys = HotkeyMonitor()
    private let hud = HUDController()
    private var machine = HotkeyStateMachine()
    private var transcription: Task<String, Never>?
    private var work: Task<Void, Never>?
    private var limit: Task<Void, Never>?
    private var reveal: Task<Void, Never>?
    private var startedAt = Date()
    /// Changes with every dictation so that late callbacks from an old one are ignored.
    private var session = 0

    init(state: AppState) { self.state = state }

    func activate() {
        hotkeys.onEvent = { [weak self] in self?.handle($0) }
        hotkeys.shouldConsumeEscape = { [weak self] in self?.state.phase != .idle }
        state.scheduleEngineReload(delay: 0)
        // Permissions are granted in System Settings, which sends no notification.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    private func refresh() {
        state.refreshPermissions()
        if state.phase == .idle { hotkeys.trigger = state.settings.trigger }
        if state.accessibilityGranted { _ = hotkeys.start() } else { hotkeys.stop() }
    }

    func toggleFromMenu() {
        switch state.phase {
        case .recording:
            _ = machine.handle(.reset)
            finish()
        case .idle:
            if start() { _ = machine.handle(.startedExternally) }
        case .processing: break
        }
    }

    private func handle(_ event: HotkeyStateMachine.Event) {
        if event == .escape, state.phase == .processing {
            cancel()
            return
        }
        switch machine.handle(event) {
        case .start: if !start() { _ = machine.handle(.reset) }
        case .finish: finish()
        case .cancel: cancel()
        case nil: break
        }
    }

    // MARK: Steps

    private func start() -> Bool {
        guard state.phase == .idle else { return false }
        guard state.micGranted, state.engine == .ready, let recognizer = state.recognizer else {
            hud.showMessage(state.statusText)
            return false
        }
        session += 1
        let id = session
        startedAt = Date()
        state.phase = .recording
        let stream = recorder.start(
            deviceID: state.settings.microphoneUID,
            onLevel: { level in Task { @MainActor [weak self] in
                if self?.session == id { self?.hud.push(level: level) }
            } },
            onFailure: { why in Task { @MainActor [weak self] in
                if self?.session == id { self?.fail(why) }
            } })
        transcription = Task.detached(priority: .userInitiated) {
            var segmenter = AudioSegmenter()
            var parts: [String] = []
            for await chunk in stream {
                for segment in segmenter.append(chunk) where !Task.isCancelled {
                    parts.append(await recognizer.transcribe(segment))
                }
            }
            if Task.isCancelled { return "" }
            parts.append(await recognizer.transcribe(segmenter.finish()))
            return TextCleaner.join(parts)
        }
        // Wait a moment, so that shortcuts such as Fn+Arrow do not flash the panel.
        reveal = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, session == id, state.phase == .recording else { return }
            hud.showRecording(since: startedAt)
            play("Tink")
        }
        limit = Task {
            try? await Task.sleep(for: .seconds(Self.maxSeconds))
            guard !Task.isCancelled, session == id, state.phase == .recording else { return }
            _ = machine.handle(.reset)
            finish()
        }
        return true
    }

    private func finish() {
        guard state.phase == .recording, let transcription else { return }
        limit?.cancel()
        reveal?.cancel()
        recorder.stop()
        state.phase = .processing
        hud.showProcessing()
        let id = session
        let stopped = Date()
        let seconds = stopped.timeIntervalSince(startedAt)
        let model = state.recognizer?.model
        let target = NSWorkspace.shared.frontmostApplication
        work = Task {
            let raw = await transcription.value
            let recognized = Date()
            var polished: Date?
            guard session == id, !Task.isCancelled else { return }
            let settings = state.settings
            let script = settings.simplifiedChinese ? TextCleaner.simplified(raw) : raw
            let cleaned = settings.dictionary.apply(
                to: TextCleaner.clean(script, removeFillers: settings.removeFillers))
            guard !cleaned.isEmpty else {
                end(message: "没有听到内容")
                return
            }
            var text = cleaned
            var warning: String?
            let translate = settings.translateTo.isEmpty ? nil : settings.translateTo
            // Very short phrases gain nothing from a network round trip.
            if settings.polishEnabled, translate != nil || cleaned.count > 5 {
                let request = PolishRequest(
                    transcript: cleaned, style: settings.polishStyle, vocabulary: settings.promptVocabulary,
                    appName: settings.sendAppName ? target?.localizedName : nil, translateTo: translate,
                    rules: settings.polishRules)
                do {
                    let timeout = min(40, 10 + Double(cleaned.count) / 60)
                    text = settings.dictionary.apply(to: try await state.polisher(timeout: timeout).polish(request))
                    polished = Date()
                } catch PolishError.missingKey {
                    // Not set up yet; the settings window says so. No need to nag on every dictation.
                } catch {
                    warning = "未润色，已输入原文：\(error.localizedDescription)"
                }
            }
            guard session == id, !Task.isCancelled else { return }
            state.record(HistoryEntry(raw: raw, text: text, app: target?.localizedName, seconds: seconds, model: model,
                recognizeSeconds: recognized.timeIntervalSince(stopped),
                polishSeconds: polished?.timeIntervalSince(recognized)))
            // Never type into a different app than the one the user was dictating to.
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == target?.processIdentifier {
                TextInserter.insert(text)
                end(message: warning)
            } else {
                TextInserter.copy(text)
                end(message: "窗口已切换，结果已复制到剪贴板")
            }
        }
    }

    private func cancel() {
        guard state.phase != .idle else { return }
        let wasVisible = hud.isVisible
        abandon()
        if wasVisible { hud.showMessage("已取消", seconds: 0.8) }
    }

    private func fail(_ why: String) {
        abandon()
        _ = machine.handle(.reset)
        hud.showMessage(why)
    }

    private func abandon() {
        session += 1
        transcription?.cancel()
        work?.cancel()
        limit?.cancel()
        reveal?.cancel()
        recorder.stop(tail: 0)
        transcription = nil
        state.phase = .idle
        hud.hide()
    }

    private func end(message: String?) {
        transcription = nil
        state.phase = .idle
        if let message { hud.showMessage(message) } else { hud.hide(); play("Pop") }
    }

    private func play(_ name: String) {
        guard state.settings.playSounds, let sound = NSSound(named: name) else { return }
        sound.volume = 0.3
        sound.play()
    }
}
