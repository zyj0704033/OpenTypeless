import AppKit

// `--render-previews <dir>` draws the UI to PNG files and exits; the CI build uses it.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--render-previews"), i + 1 < args.count {
        app.setActivationPolicy(.prohibited)
        exit(Previews.render(to: URL(fileURLWithPath: args[i + 1])) ? 0 : 1)
    }
    if let i = args.firstIndex(of: "--render-icon"), i + 1 < args.count {
        exit(Previews.renderIcon(to: URL(fileURLWithPath: args[i + 1])) ? 0 : 1)
    }
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
