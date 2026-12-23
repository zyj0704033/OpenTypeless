import AppKit
import Observation
import SwiftUI

@MainActor @Observable
final class HUDModel {
    enum Mode: Equatable { case recording(since: Date), processing, message(String) }
    static let bars = 28
    var mode: Mode = .processing
    var levels = [Float](repeating: 0, count: HUDModel.bars)
}

struct HUDView: View {
    let model: HUDModel

    var body: some View {
        HStack(spacing: 10) {
            switch model.mode {
            case .recording(let since):
                HStack(spacing: 2.5) {
                    ForEach(Array(model.levels.enumerated()), id: \.offset) { _, level in
                        Capsule().fill(.white).frame(width: 2.5, height: 3 + CGFloat(level) * 21)
                    }
                }
                .frame(height: 24)
                .animation(.linear(duration: 0.08), value: model.levels)
                TimelineView(.periodic(from: since, by: 1)) { context in
                    let s = max(0, Int(context.date.timeIntervalSince(since)))
                    Text(String(format: "%d:%02d", s / 60, s % 60))
                        .font(.system(size: 12).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                }
            case .processing:
                ProgressView().controlSize(.small).colorScheme(.dark)
                Text("正在整理…").font(.system(size: 13)).foregroundStyle(.white)
            case .message(let text):
                Text(text).font(.system(size: 13)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
        .background(Capsule().fill(.black.opacity(0.86)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .fixedSize()
        .frame(width: HUDController.size.width, height: HUDController.size.height)
    }
}

/// The small floating panel near the bottom of the screen. It never takes focus.
@MainActor
final class HUDController {
    static let size = NSSize(width: 460, height: 70)
    private let model = HUDModel()
    private lazy var panel = makePanel()
    private var hideTask: Task<Void, Never>?
    private(set) var isVisible = false

    func showRecording(since: Date) {
        model.levels = Array(repeating: 0, count: HUDModel.bars)
        show(.recording(since: since))
    }
    func showProcessing() { show(.processing) }

    func showMessage(_ text: String, seconds: Double = 3) {
        show(.message(text))
        hideTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { hide() }
        }
    }

    func push(level: Float) {
        model.levels.removeFirst()
        model.levels.append(level)
    }

    func hide() {
        hideTask?.cancel()
        isVisible = false
        panel.orderOut(nil)
    }

    private func show(_ mode: HUDModel.Mode) {
        hideTask?.cancel()
        model.mode = mode
        if !isVisible { place() }
        isVisible = true
        panel.orderFrontRegardless()
    }

    /// Use the screen the pointer is on.
    private func place() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        panel.setFrameOrigin(NSPoint(x: area.midX - Self.size.width / 2, y: area.minY + 28))
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.contentView = NSHostingView(rootView: HUDView(model: model))
        return p
    }
}
