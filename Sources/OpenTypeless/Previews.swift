import AppKit
import OpenTypelessCore
import SwiftUI

/// Draws each screen to a PNG so the UI can be checked on a build machine.
@MainActor
enum Previews {
    static func render(to folder: URL) -> Bool {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = AppState(folder: temp)
        state.settings.dictionary = PersonalDictionary(text: "DeepSeek\nKubernetes\n迪普西克 -> DeepSeek")
        state.settings.learned = [LearnedTerm(term: "merge", heard: "帽子"), LearnedTerm(term: "张小凡")]
        for e in Showcase.history { state.record(e) }

        state.countUsage(TokenUsage(cached: 412_000, uncached: 88_000, output: 41_000), cost: 0.31)

        var ok = true
        for (i, name) in ["general", "models", "polish", "dictionary", "history"].enumerated() {
            ok = snapshot(SettingsView(state: state, tab: i), NSSize(width: 640, height: 560),
                          folder.appendingPathComponent("settings-\(name).png")) && ok
        }
        ok = snapshot(GeneralTab(state: state, openPolish: {}), NSSize(width: 640, height: 1000), folder.appendingPathComponent("general-full.png")) && ok
        // The parts below the fold, then the unfolded prompt.
        ok = snapshot(PolishTab(state: state), NSSize(width: 640, height: 860), folder.appendingPathComponent("polish-full.png")) && ok
        state.settings.promptText += "\n7. 数字用阿拉伯数字。"
        state.settings.savePrompt(as: "我的版本 1")
        ok = snapshot(Form { PromptSection(state: state, expanded: true) }.formStyle(.grouped), NSSize(width: 640, height: 520),
                      folder.appendingPathComponent("prompt.png")) && ok
        let modes: [(String, HUDModel.Mode)] = [
            ("recording", .recording(since: Date(timeIntervalSinceNow: -7))), ("processing", .processing),
            ("message", .message("未润色，已输入原文：账户余额不足")),
        ]
        for (name, mode) in modes {
            let model = HUDModel()
            model.mode = mode
            model.levels = (0..<HUDModel.bars).map { abs(sin(Float($0) * 0.7)) }
            ok = snapshot(HUDView(model: model), HUDController.size, folder.appendingPathComponent("hud-\(name).png")) && ok
        }
        for (name, text) in [("zh", Showcase.zh), ("en", Showcase.en)] {
            ok = write(Showcase(text: text), folder.appendingPathComponent("banner-\(name).png")) && ok
        }
        return ok
    }

    private static func snapshot<V: View>(_ view: V, _ size: NSSize, _ url: URL) -> Bool {
        let content = view.environment(\.controlActiveState, .key)
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
        // Twice the point size, so that the images are sharp on the project page.
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return false }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: url)) != nil
    }

    private static func write<V: View>(_ view: V, _ url: URL) -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { return false }
        return (try? png.write(to: url)) != nil
    }

    /// Writes the app icon as an .iconset folder for iconutil.
    static func renderIcon(to folder: URL) -> Bool {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return [16, 32, 128, 256, 512].allSatisfy { size in
            [1, 2].allSatisfy { scale in
                let renderer = ImageRenderer(content: IconView(side: CGFloat(size)))
                renderer.scale = CGFloat(scale)
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { return false }
                let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                return (try? png.write(to: folder.appendingPathComponent(name))) != nil
            }
        }
    }
}

private struct IconView: View {
    let side: CGFloat
    var body: some View {
        HStack(spacing: side * 0.045) {
            ForEach([0.18, 0.36, 0.5, 0.28, 0.14], id: \.self) { h in
                Capsule().fill(.white).frame(width: side * 0.06, height: side * h)
            }
        }
        .frame(width: side * 0.82, height: side * 0.82)
        .background(RoundedRectangle(cornerRadius: side * 0.185, style: .continuous).fill(Color(white: 0.13)))
        .frame(width: side, height: side)
    }
}

/// The picture at the top of the project page. The example is a real dictation.
private struct Showcase: View {
    struct Words { var title, subtitle, heard, typed: String }
    static let zh = Words(title: "开口说话，落笔成文", subtitle: "中英混说也不怕的 Mac 语音输入", heard: "识别到的原话", typed: "输入到光标处的文字")
    static let en = Words(title: "Speak. Get clean text.", subtitle: "Voice typing for Mac, built for mixed Chinese and English", heard: "What was heard", typed: "What gets typed")

    static let raw = "那个，你帮我艾特一下凯文。哦哦，哦不对，是 Jason。"
    static let clean = "你帮我 @ 一下 Jason。"

    @MainActor static var history: [HistoryEntry] {
        [HistoryEntry(raw: "嗯那个我们周三，不对，周四下午开会", text: "我们周四下午开会。", app: "微信", seconds: 4,
                      model: .qwen3, recognizeSeconds: 0.9, polishSeconds: 0.4),
         HistoryEntry(raw: "我刚才看了一下 dashboard，发现 conversation rate 掉了有两个点，可能是昨天那个 release 引起的。",
                      text: "我刚才看了一下 dashboard，发现 conversion rate 掉了两个点，可能是昨天那个 release 引起的。", app: "Slack",
                      seconds: 9, model: .qwen3, recognizeSeconds: 1.2, polishSeconds: 0.5),
         HistoryEntry(raw: raw, text: clean, app: "Slack", seconds: 7, model: .qwen3, recognizeSeconds: 1.0, polishSeconds: 0.3)]
    }

    let text: Words

    var body: some View {
        VStack(spacing: 0) {
            Text(text.title).font(.system(size: 46, weight: .bold)).foregroundStyle(.white)
            Text(text.subtitle).font(.system(size: 19)).foregroundStyle(.white.opacity(0.65)).padding(.top, 12)
            HStack(spacing: 22) {
                card(text.heard, Self.raw, dim: true)
                Image(systemName: "arrow.right").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                card(text.typed, Self.clean, dim: false)
            }
            .padding(.top, 42)
            wave.padding(.top, 36)
        }
        .frame(width: 1100, height: 500)
        .background(LinearGradient(colors: [Color(red: 0.13, green: 0.14, blue: 0.2), Color(red: 0.05, green: 0.05, blue: 0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func card(_ label: String, _ words: String, dim: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(.system(size: 14, weight: .medium)).foregroundStyle(dim ? .white.opacity(0.5) : .black.opacity(0.5))
            Text(words).font(.system(size: 21, weight: dim ? .regular : .semibold)).lineSpacing(5)
                .foregroundStyle(dim ? .white.opacity(0.8) : .black)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(22)
        .frame(width: 420, height: 136)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(dim ? .white.opacity(0.08) : .white))
    }

    private var wave: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<28, id: \.self) { i in
                Capsule().fill(.white).frame(width: 2.5, height: 3 + CGFloat(abs(sin(Double(i) * 0.7))) * 21)
            }
            Text("0:07").font(.system(size: 12).monospacedDigit()).foregroundStyle(.white.opacity(0.7)).padding(.leading, 8)
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
        .background(Capsule().fill(.black.opacity(0.86)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
    }
}
