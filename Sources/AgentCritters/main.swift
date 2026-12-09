import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let ledger = VillageLedger()
    private lazy var source = AgentSource(ledger: ledger)
    private let launch = Date()
    private var settings = AppDelegate.loadSettings()
    private var windows: [NSWindow] = []
    private var agents: [Agent] = []
    private var timer: Timer?
    private var asleep = false
    private var polling = false
    private let watcher = UpdateWatcher()
    private var waiting: Release?
    private var tried: Release?
    private var updatingSince: Date?
    private static let demo = CommandLine.arguments.contains("--demo")
    private lazy var village = VillageController(store: Self.demo ? DemoAgents.store : DayStore())
    private let peek = Peek()
    private lazy var hotKey = HotKey { [weak self] in self?.togglePeek() }
    private var homeStrip = 0
    private var mainStrip = 0
    private var lastPoll = Date.distantPast
    private static let hiddenPoll = 10.0

    /// The saved settings, with the village extras always on under `--demo`.
    private static func loadSettings() -> Settings {
        var settings = Settings.load()
        if demo { settings.villageExtras = true }
        return settings
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildWindows()
        if let installed = Release.installed() {
            watcher.found = { [weak self] latest in
                guard let self else { return }
                self.waiting = Release.waiting(latest: latest, installed: installed)
                self.autoUpdate()
                self.refresh()
            }
            watcher.start()
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sleep), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wake), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(sleep), name: .init("com.apple.screenIsLocked"), object: nil)
        distributed.addObserver(self, selector: #selector(wake), name: .init("com.apple.screenIsUnlocked"), object: nil)
        distributed.addObserver(self, selector: #selector(peekRequested), name: VillageCLI.peekNotification, object: nil)
        distributed.addObserver(self, selector: #selector(forgetRequested), name: VillageCLI.forgetNotification, object: nil)
        village.changed = { [weak self] x in self?.showVillage(puffAt: x) }
        village.flew = { [weak self] flight in self?.fly(flight) }
        village.morning = { [weak self] in if self?.settings.villageExtras == true { self?.villagePonds.forEach { $0.playMorning() } } }
        poll()
        schedule()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if settings.mode == .village { ledger.flush() }
    }

    @objc private func sleep() {
        if settings.mode == .village { ledger.flush() }
        asleep = true
        visibilityChanged()
    }

    @objc private func wake() {
        asleep = false
        visibilityChanged()
    }

    /// Pauses strips nobody can see, and catches up with a poll when one comes back.
    @objc private func visibilityChanged() {
        var resumed = false
        for window in windows {
            guard let pond = window.contentView as? PondView else { continue }
            let hide = asleep || !window.occlusionState.contains(.visible)
            if pond.paused && !hide { resumed = true }
            pond.setPaused(hide)
        }
        if resumed { poll() }
        if settings.mode == .village {
            if allPaused { village.hidden() } else { village.visible() }
        }
    }

    private var allPaused: Bool {
        windows.allSatisfy { ($0.contentView as? PondView)?.paused ?? true }
    }

    @objc private func screensChanged() {
        buildWindows()
    }

    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: settings.pollInterval, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.poll() } }
    }

    private func poll() {
        let fresh = Self.loadSettings()
        let old = settings
        settings = fresh
        if fresh.layout != old.layout || fresh.villageDisplay != old.villageDisplay { buildWindows() }
        if fresh.pollInterval != old.pollInterval { schedule() }
        if fresh.autoUpdate && !old.autoUpdate { autoUpdate() }
        if old.mode == .village && fresh.mode != .village {
            ledger.suspend()
            village.clear()
            peek.close()
            showVillage(puffAt: nil)
        }
        hotKey.set(fresh.mode == .village ? fresh.villageKey : nil)
        // The village keeps counting while windows cover the strip, more slowly, but not while the Mac sleeps or is locked.
        guard !allPaused || (fresh.mode == .village && !asleep), !polling else { return }
        var polled = fresh
        if allPaused {
            guard Date().timeIntervalSince(lastPoll) >= Self.hiddenPoll - 0.5 else { return }
            polled.pollInterval = max(fresh.pollInterval, Self.hiddenPoll)
        }
        lastPoll = Date()
        if Self.demo {
            agents = DemoAgents.agents(at: Date().timeIntervalSince(launch), start: launch)
            if fresh.mode == .village { village.update(today: DemoAgents.today(), agents: agents, fireside: fireside) }
            refresh()
            return
        }
        polling = true
        source.poll(settings: polled) { [weak self] agents in
            guard let self else { return }
            self.polling = false
            self.agents = agents
            if self.settings.mode == .village { self.village.update(today: self.ledger.today, agents: agents, fireside: self.fireside) }
            self.refresh()
        }
    }

    private func refresh() {
        let widths = villagePonds.map(\.villageWidth)
        if !widths.isEmpty { village.widths = widths }
        for (i, window) in windows.enumerated() {
            let mine = Strips.agents(agents, strip: i, of: windows.count, spread: settings.spread)
            let pond = window.contentView as? PondView
            pond?.village = pond.flatMap { displayed(on: $0, strip: i) }
            pond?.update(mine, settings: settings)
            pond?.show(i == mainStrip ? notice : nil)
        }
    }

    /// What the update frog says, or nil when there's no newer release.
    private var notice: UpdateNotice? {
        guard let waiting else { return nil }
        let updating = updatingSince.map { Date().timeIntervalSince($0) < 180 } ?? false
        return UpdateNotice(release: waiting, updating: updating)
    }

    /// Installs the waiting release when autoUpdate is on, once per release so a failed update doesn't repeat.
    private func autoUpdate() {
        guard settings.autoUpdate, let waiting, tried != waiting else { return }
        tried = waiting
        updatingSince = Date()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let started = Updater.start()
            DispatchQueue.main.async {
                guard let self else { return }
                if !started {
                    NSLog("AgentCritters: couldn't start the update to \(waiting.tag)")
                    self.updatingSince = nil
                }
                self.refresh()
            }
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
        let frames = windows.map { $0.screen?.frame ?? .zero }, main = NSScreen.screens.first?.frame
        homeStrip = Self.home(frames, main: main, choice: settings.villageDisplay)
        mainStrip = Self.home(frames, main: main, choice: .main)
        refresh()
        showVillage(puffAt: nil)
        visibilityChanged()
    }

    /// The critters who can sit at the village's fires: all of them when mirrored, those on its display when split.
    private var fireside: [Agent] {
        Strips.agents(agents, strip: homeStrip, of: windows.count, spread: settings.spread)
    }

    /// The strips that show the village itself, the home strip first.
    private var villagePonds: [PondView] {
        let order = [homeStrip] + windows.indices.filter { $0 != homeStrip }
        return order.filter { windows.indices.contains($0) && Strips.holdsVillage($0, home: homeStrip, spread: settings.spread) }
            .compactMap { windows[$0].contentView as? PondView }
    }

    /// The village as this strip draws it, or nil when the strip doesn't hold it.
    private func displayed(on pond: PondView, strip: Int) -> Village? {
        guard settings.mode == .village, Strips.holdsVillage(strip, home: homeStrip, spread: settings.spread) else { return nil }
        return village.displayed(width: pond.villageWidth)
    }

    /// Puts the village's art on every strip that holds it and the outskirts on the rest, or takes it all away outside village mode.
    private func showVillage(puffAt x: Int?) {
        for (i, window) in windows.enumerated() {
            guard let pond = window.contentView as? PondView else { continue }
            if let shown = displayed(on: pond, strip: i) {
                guard let art = village.arts[shown.width] else { continue }
                pond.village = shown
                if pond.backRowKey != art.hash {
                    pond.backRowKey = art.hash
                    pond.showStripArt(art.art, village: shown)
                }
                if let x { pond.revealPuff(atArt: Village.widen(x, to: shown.width), in: shown) }
                continue
            }
            pond.village = nil
            if settings.mode == .village, let shown = village.shown, windows.indices.contains(homeStrip) {
                let left = (windows[homeStrip].screen?.frame.midX ?? 0) < (window.screen?.frame.midX ?? 0)
                pond.showOutskirts(shown, homeIsLeft: left, hour: village.clock(Date()))
            } else {
                if pond.backRowKey != 0 { pond.setBackRow(nil, frame: .zero, parts: []) }
                pond.backRowKey = 0
            }
        }
        if peek.isOpen { peek.content = peekContent() }
    }

    /// `agent-critters village forget` is deleting the files, so drop today's counts rather than write them back.
    @objc private func forgetRequested() {
        ledger.suspend(save: false)
        village.clear()
        peek.close()
        showVillage(puffAt: nil)
    }

    /// The strip that holds the village: on the main display, or the widest one.
    static func home(_ frames: [CGRect], main: CGRect?, choice: Settings.VillageDisplay) -> Int {
        switch choice {
        case .main: return frames.firstIndex { $0 == main } ?? 0
        case .widest: return frames.indices.max { frames[$0].width < frames[$1].width } ?? 0
        }
    }

    /// Throws a commit's lamp or a pass's stones from the critter that earned them, on every strip that holds the village.
    private func fly(_ flight: VillageController.Flight) {
        for pond in villagePonds {
            guard let shown = pond.village else { continue }
            switch flight {
            case .lamp(let clan, let x):
                let thrower = pond.avatars.values.first { $0.agent.signals?.clan == clan && $0.stage == .walking }
                let from = thrower.map { $0.x + $0.width / 2 } ?? shown.districts.first { $0.clan == clan }.map { pond.stripX($0.x, in: shown) }
                if let from { pond.fly(.lamp, from: from, toArt: Village.widen(x, to: shown.width)) }
            case .stones(let agent, let x):
                guard settings.villageExtras, let thrower = pond.avatars[agent], thrower.stage == .walking else { continue }
                pond.fly(.stone, from: thrower.x + thrower.width / 2, toArt: Village.widen(x, to: shown.width), count: 4)
            }
        }
    }

    @objc private func peekRequested() {
        guard settings.mode == .village else { return }
        togglePeek()
    }

    private func togglePeek() {
        guard settings.mode == .village, let content = peekContent(),
              let screen = windows.indices.contains(homeStrip) ? windows[homeStrip].screen : NSScreen.main
        else { return }
        peek.toggle(on: screen, content)
    }

    private func peekContent() -> PeekContent? {
        guard let shown = village.displayed, windows.indices.contains(homeStrip),
              let pond = windows[homeStrip].contentView as? PondView
        else { return nil }
        let live = village.live
        let names = ledger.names
        let name = { (clan: String) in names[clan] ?? shown.districts.first { $0.clan == clan }?.hamlet ?? "A clan" }
        let now = Date()
        let hour = village.clock(now)
        let season = Season.current(date: now)
        let dot = pond.villageDot
        return PeekContent(
            scene: { clock in VillageArt.scene(village: shown, live: live, hour: hour, season: season, clock: clock, sky: false).cgImage() },
            worldWidth: shown.width, origin: pond.villageOrigin(shown), dot: dot,
            bottom: ground - CGFloat(VillageArt.sceneHeight - VillageArt.sceneGround) * dot, hour: hour,
            chips: PeekText.chips(shown), next: PeekText.next(shown, name: name), log: PeekText.log(shown, name: name))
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

    /// Whether a strip shows the village itself: every strip when critters are mirrored, only the home strip when they're split.
    static func holdsVillage(_ strip: Int, home: Int, spread: Settings.Spread) -> Bool {
        spread == .mirror || strip == home
    }
}

if CommandLine.arguments.dropFirst().first == "--critters" {
    print(Critter.report(Critter.loadRoster(), folder: Critter.packsFolder))
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--village" {
    let settings = Settings.load()
    let screens = Strips.screens(NSScreen.screens, displays: settings.displays)
    let home = AppDelegate.home(screens.map(\.frame), main: NSScreen.screens.first?.frame, choice: settings.villageDisplay)
    let width = screens.indices.contains(home)
        ? PondView.villageWidth(points: screens[home].frame.width, scale: CGFloat(settings.scale), backing: screens[home].backingScaleFactor)
        : VillageCLI.defaultStripWidth
    let result = VillageCLI.run(Array(CommandLine.arguments.dropFirst(2)), dayEnd: settings.villageDayEnd, stripWidth: width)
    if result.status == 0 { if !result.text.isEmpty { print(result.text) } } else if !result.text.isEmpty {
        FileHandle.standardError.write(Data((result.text + "\n").utf8))
    }
    exit(result.status)
}

if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) {
    FileHandle.standardError.write(Data("Agent Critters is already running, so this copy is quitting.\n".utf8))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
