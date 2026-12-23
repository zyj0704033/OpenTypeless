import AppKit
import AVFoundation
import Observation
import OpenTypelessCore
import SpeechEngine

/// Settings, history, permissions and model status shared by the UI and the controller.
@MainActor @Observable
final class AppState {
    enum Phase { case idle, recording, processing }
    enum Engine: Equatable { case missing, loading, ready, failed(String) }

    nonisolated static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("OpenTypeless")

    var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            do { try settings.save(to: settingsURL) } catch { problem = "设置没有保存：\(error.localizedDescription)" }
            if settings.model != oldValue.model
                || (settings.model != .senseVoice && settings.vocabulary != oldValue.vocabulary) {
                scheduleEngineReload()
            }
        }
    }
    private(set) var history: History
    private(set) var usage: UsageLog
    var phase: Phase = .idle { didSet { onPhaseChange?() } }
    var engine: Engine = .missing
    var micGranted = false
    var accessibilityGranted = false
    var fnKeyConflict = false
    var problem: String?
    private(set) var findingTerms = false
    /// A version newer than this one, if there is any.
    private(set) var update: Release?
    let models: ModelStore

    @ObservationIgnored var onPhaseChange: (() -> Void)?
    @ObservationIgnored private(set) var recognizer: (any SpeechRecognizer)?
    @ObservationIgnored private var reload: Task<Void, Never>?
    @ObservationIgnored private let settingsURL: URL

    init(folder: URL = AppState.folder) {
        settingsURL = folder.appendingPathComponent("settings.json")
        settings = Settings.load(from: settingsURL)
        history = History(url: folder.appendingPathComponent("history.json"))
        usage = UsageLog(url: folder.appendingPathComponent("usage.json"))
        models = ModelStore(folder: folder.appendingPathComponent("Models"))
        models.onInstalled = { [weak self] id in
            if self?.settings.model == id { self?.scheduleEngineReload(delay: 0) }
        }
        refreshPermissions()
    }

    var isReady: Bool { micGranted && accessibilityGranted && models.isInstalled(settings.model) }

    var lastText: String? { history.entries.first?.text ?? unsavedLastText }
    @ObservationIgnored private var unsavedLastText: String?

    var statusText: String {
        if !micGranted { return "需要麦克风权限" }
        if !accessibilityGranted { return "需要辅助功能权限" }
        switch engine {
        case .missing: return "需要下载语音模型"
        case .loading: return "正在加载语音模型…"
        case .failed(let why): return why
        case .ready: return "就绪：按住 \(settings.trigger.label) 说话"
        }
    }

    // MARK: Permissions

    func refreshPermissions() {
        // Runs every few seconds; assign only real changes so that views do not redraw for nothing.
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if mic != micGranted { micGranted = mic }
        let accessibility = AXIsProcessTrusted()
        if accessibility != accessibilityGranted { accessibilityGranted = accessibility }
        // 0 means "do nothing"; anything else makes macOS react to the Fn/Globe key too.
        CFPreferencesAppSynchronize("com.apple.HIToolbox" as CFString)
        let usage = CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int
        let conflict = settings.trigger == .fn && usage != 0
        if conflict != fnKeyConflict { fnKeyConflict = conflict }
    }

    func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                Task { @MainActor in self.refreshPermissions() }
            }
        } else {
            Self.openSettings("com.apple.preference.security?Privacy_Microphone")
        }
    }

    func requestAccessibility() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        Self.openSettings("com.apple.preference.security?Privacy_Accessibility")
    }

    static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
    }

    // MARK: Speech engine

    func scheduleEngineReload(delay: Double = 1.5) {
        reload?.cancel()
        let id = settings.model
        guard models.isInstalled(id) else {
            recognizer = nil
            engine = .missing
            return
        }
        reload = Task {
            // Typing in the dictionary changes the vocabulary on every keystroke; wait for a pause.
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            if Task.isCancelled { return }
            if recognizer?.model != id { recognizer = nil; engine = .loading }
            let folder = models.folder(id), words = settings.vocabulary
            if let recognizer, await recognizer.updateVocabulary(words) { return }
            let result = await Task.detached(priority: .userInitiated) { () -> Result<any SpeechRecognizer, Error> in
                do { return .success(try await SpeechEngine.load(id, directory: folder, vocabulary: words)) }
                catch { return .failure(error) }
            }.value
            if Task.isCancelled { return }
            switch result {
            case .success(let r): recognizer = r; engine = .ready
            case .failure(let e): recognizer = nil; engine = .failed(e.localizedDescription)
            }
        }
    }

    // MARK: Updates

    nonisolated static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

    func checkForUpdate() async throws {
        let latest = try await Release.latest()
        update = latest.isNewer(than: Self.version) ? latest : nil
    }

    /// Looks once a day. Failures are ignored: the next look will do.
    func watchForUpdates() async {
        var last: Date?
        while !Task.isCancelled {
            if settings.checkUpdates, last.map({ Date().timeIntervalSince($0) > 86_400 }) ?? true,
               (try? await checkForUpdate()) != nil { last = Date() }
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    // MARK: History

    func record(_ entry: HistoryEntry) {
        unsavedLastText = entry.text
        guard settings.keepHistory else { return }
        save { try history.add(entry, keepDays: settings.historyDays) }
        let since = settings.lastTermSearch ?? .distantPast
        if settings.learnTerms, settings.polishEnabled, history.entries.prefix(20).filter({ $0.date > since }).count >= 20 {
            Task { _ = try? await findTerms(since: since) }
        }
    }
    func deleteHistory(_ id: UUID) { save { try history.remove(id) } }
    func clearHistory() { unsavedLastText = nil; save { try history.clear() } }
    private func save(_ work: () throws -> Void) {
        do { try work() } catch { problem = "历史记录没有保存：\(error.localizedDescription)" }
    }

    /// Looks through recent history for names and jargon. They take effect at once. Returns how many are new.
    func findTerms(since: Date = .distantPast) async throws -> Int {
        guard !findingTerms else { return 0 }
        findingTerms = true
        defer { findingTerms = false }
        settings.lastTermSearch = Date()
        let known = settings.vocabulary + settings.blockedTerms
        let found = try await polisher(timeout: 40).findTerms(in: history.entries, since: since, exclude: known)
        // Something may have been removed by hand while the request was running.
        let blocked = Set(settings.blockedTerms)
        let fresh = found.filter { !blocked.contains($0.term) }
        if !fresh.isEmpty { settings.learn(fresh) }
        return fresh.count
    }

    func countUsage(_ tokens: TokenUsage, cost: Double) {
        // Only an estimate for display: not worth interrupting the user if it cannot be saved.
        try? usage.add(tokens, cost: cost)
    }

    func polisher(timeout: TimeInterval = 12) -> Polisher {
        let url = settings.baseURL, model = settings.llmModel
        var p = Polisher(baseURL: url, model: model, apiKey: APIKeyStore.read() ?? "", timeout: timeout)
        p.onUsage = { [weak self] tokens in
            guard let cost = DeepSeekPrice.cost(tokens, baseURL: url, model: model, at: Date()) else { return }
            Task { @MainActor in self?.countUsage(tokens, cost: cost) }
        }
        return p
    }
}

extension TriggerKey {
    var label: String {
        switch self {
        case .fn: return "Fn"
        case .rightOption: return "右 Option"
        case .rightCommand: return "右 Command"
        case .rightControl: return "右 Control"
        }
    }
}
