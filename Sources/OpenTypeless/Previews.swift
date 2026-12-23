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
        state.record(HistoryEntry(raw: "嗯那个我们周三，不对，周四下午开会", text: "我们周四下午开会。", app: "微信", seconds: 4))
        state.record(HistoryEntry(raw: "这个 PR 我看过了没问题", text: "这个 PR 我看过了，没问题。", app: "Slack", seconds: 3, model: .qwen3Large, recognizeSeconds: 1.2, polishSeconds: 0.9))

        var ok = true
        for (i, name) in ["general", "models", "polish", "dictionary", "history"].enumerated() {
            ok = snapshot(SettingsView(state: state, tab: i), NSSize(width: 640, height: 560),
                          folder.appendingPathComponent("settings-\(name).png")) && ok
        }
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
        return ok
    }

    private static func snapshot<V: View>(_ view: V, _ size: NSSize, _ url: URL) -> Bool {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.6))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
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
