import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let source = AgentSource()
    private let launch = Date()
    private var settings = Settings.load()
    private var windows: [NSWindow] = []
    private var agents: [Agent] = []
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildWindows()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        poll()
        schedule()
    }

    @objc private func screensChanged() {
        buildWindows()
    }

    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: settings.pollInterval, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let fresh = Settings.load()
        let old = settings
        settings = fresh
        if fresh.layout != old.layout { buildWindows() }
        if fresh.pollInterval != old.pollInterval { schedule() }
        source.poll { [weak self] agents in
            guard let self else { return }
            self.agents = agents
            self.refresh()
        }
    }

    private func refresh() {
        for (i, window) in windows.enumerated() {
            let mine = Strips.agents(agents, strip: i, of: windows.count, spread: settings.spread)
            (window.contentView as? PondView)?.update(mine, settings: settings)
        }
    }

    private func buildWindows() {
        windows.forEach { $0.close() }
        let height = PondView.height(scale: settings.scale)
        windows = Strips.screens(NSScreen.screens, displays: settings.displays).map { screen in
            let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width, height: height)
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.contentView = PondView(frame: NSRect(origin: .zero, size: frame.size), settings: settings, launch: launch)
            window.setFrame(frame, display: false)
            window.orderFront(nil)
            return window
        }
        refresh()
    }
}

/// Which screens get a strip, and which critters walk on each.
enum Strips {
    static func screens(_ screens: [NSScreen], displays: Settings.Displays) -> [NSScreen] {
        let chosen: [NSScreen]
        switch displays {
        case .main: chosen = []
        case .portrait: chosen = screens.filter { $0.frame.height > $0.frame.width }
        case .all: chosen = screens
        }
        let picked = chosen.isEmpty ? Array(screens.prefix(1)) : chosen
        return picked.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
    }

    static func agents(_ agents: [Agent], strip: Int, of count: Int, spread: Settings.Spread) -> [Agent] {
        guard spread == .split, count > 1 else { return agents }
        return agents.filter { self.strip(for: $0.id, of: count) == strip }
    }

    static func strip(for id: String, of count: Int) -> Int {
        var rng = SeededRandom(seed: "strip:" + id)
        return Int(rng.next() % UInt64(max(count, 1)))
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
