import AppKit
import OpenTypelessCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let state = AppState()
    private lazy var controller = DictationController(state: state)
    private var statusItem: NSStatusItem!
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would both react to the key and type everything twice.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        NSApp.mainMenu = makeMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        state.onPhaseChange = { [weak self] in self?.updateIcon() }
        updateIcon()
        controller.activate()
        Task { await state.watchForUpdates() }
        if !state.isReady { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func updateIcon() {
        let name: String
        switch state.phase {
        case .idle: name = "waveform"
        case .recording: name = "mic.fill"
        case .processing: name = "ellipsis"
        }
        statusItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "OpenTypeless")
    }

    // MARK: Menu bar

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: state.statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if let update = state.update { add(menu, "有新版本 \(update.version)，去下载…", #selector(openUpdate)) }
        menu.addItem(.separator())
        add(menu, state.phase == .recording ? "结束并输入" : "开始听写", #selector(toggleDictation))
        if state.lastText != nil { add(menu, "复制上一条结果", #selector(copyLast)) }
        let polish = add(menu, "AI 润色", #selector(togglePolish))
        polish.state = state.settings.polishEnabled ? .on : .off
        menu.addItem(.separator())
        add(menu, "设置…", #selector(showSettings), ",")
        add(menu, "退出 OpenTypeless", #selector(quit), "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func toggleDictation() { controller.toggleFromMenu() }
    @objc private func copyLast() { if let t = state.lastText { TextInserter.copy(t) } }
    @objc private func togglePolish() { state.settings.polishEnabled.toggle() }
    @objc private func openUpdate() { if let page = state.update?.page { NSWorkspace.shared.open(page) } }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Settings window

    @objc private func showSettings() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "OpenTypeless 设置"
            w.contentView = NSHostingView(rootView: SettingsView(state: state))
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }

    /// Text fields only get Cmd+C / Cmd+V when the app has an Edit menu.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem(), editItem = NSMenuItem(), windowItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 OpenTypeless", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let win = NSMenu(title: "窗口")
        win.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appItem.submenu = appMenu; editItem.submenu = edit; windowItem.submenu = win
        [appItem, editItem, windowItem].forEach(main.addItem)
        return main
    }
}
