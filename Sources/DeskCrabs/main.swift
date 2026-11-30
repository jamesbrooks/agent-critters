import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let source = RexSource()
    private var windows: [NSWindow] = []
    private var agents: [Agent] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildWindows()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        poll()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
    }

    @objc private func screensChanged() {
        buildWindows()
    }

    private func poll() {
        source.poll { [weak self] agents in
            guard let self else { return }
            self.agents = agents
            self.windows.forEach { ($0.contentView as? PondView)?.update(agents) }
        }
    }

    private func buildWindows() {
        windows.forEach { $0.close() }
        windows = NSScreen.screens.map { screen in
            let frame = NSRect(
                x: screen.frame.minX, y: screen.visibleFrame.minY,
                width: screen.frame.width, height: pondHeight
            )
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            let view = PondView(frame: NSRect(origin: .zero, size: frame.size))
            window.contentView = view
            window.setFrame(frame, display: false)
            window.orderFront(nil)
            view.update(agents)
            return window
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
