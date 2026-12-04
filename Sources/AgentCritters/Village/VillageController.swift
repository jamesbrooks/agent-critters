import AppKit

extension DayStore {
    var postcards: URL { base.appendingPathComponent("postcards") }

    /// Every stored day, oldest first.
    func dayNames() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: days.path)) ?? []
        return names.filter { $0.count == 15 && $0.hasSuffix(".json") && !$0.hasPrefix(".") }.map { String($0.prefix(10)) }.sorted()
    }

    /// Totals and landmarks from every stored day before `day`, folded in date order.
    func lifetime(before day: String) -> Lifetime {
        let saved = savedLifetime().flatMap { $0.through < day ? $0 : nil }
        var life = saved?.life ?? Lifetime()
        for name in dayNames() where name < day && name > (saved?.through ?? "") {
            guard let file = load(name) else { continue }
            life = life.adding(file, village: VillageSim.fold(day: file, lifetime: life))
        }
        return life
    }

    func savePostcard(_ png: Data, day: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: postcards, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let target = postcards.appendingPathComponent(day + ".png")
        let temp = postcards.appendingPathComponent(".\(day).\(getpid()).tmp")
        guard fm.createFile(atPath: temp.path, contents: png, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(temp.path, target.path) == 0 else {
            try? fm.removeItem(at: temp)
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

extension VillageLive {
    /// The live signals from the agents on screen now.
    init(_ agents: [Agent]) {
        self.init()
        working = agents.contains { $0.state == .working }
        blocked = agents.contains { if case .blocked = $0.state { true } else { false } }
        commandRunning = agents.contains { $0.signals?.commandRunning == true }
        if agents.contains(where: { $0.signals?.testsFailing == true }) {
            lastTest = false
        } else if agents.contains(where: { $0.signals?.lastPassAt != nil }) {
            lastTest = true
        }
        litClans = Set(agents.filter { $0.state == .working }.compactMap { $0.signals?.clan })
        fires = Campfire.burning(agents)
    }
}

/// Keeps today's village folded from the ledger, its strip art rendered, and catch-up reveals queued while nobody can see the strip.
@MainActor
final class VillageController {
    static let revealAfter: TimeInterval = 300
    static let revealStep: TimeInterval = 0.4
    static let revealCap: TimeInterval = 5

    let store: DayStore
    private var lifetimeDay: String?
    private(set) var lifetime = Lifetime()
    private(set) var village: Village?
    /// What the strip shows; behind `village` only while a reveal plays.
    private(set) var shown: Village?
    /// The home strip's width in village pixels; the village is laid out across all of it.
    var width = VillageLayout.width {
        didSet { if width != oldValue { renderKey = nil; render(now: Date()) } }
    }
    /// What the strip draws: `shown` widened to the strip, the sim's world against the shore and frontier to its left.
    var displayed: Village? { shown?.widened(to: width) }

    func x(_ art: Int) -> Int { Village.widen(art, to: width) }
    private(set) var live = VillageLive()
    private(set) var art: StripArt?
    private(set) var artHash: UInt64 = 0
    private var day: DayFile?
    private var hiddenSince: Date?
    private var eventsWhenHidden = 0
    private var reveal: [VillageEvent] = []
    private var revealTimer: Timer?
    private var lastDay: String?
    /// Called when the strip should show new art, and with an x (art pixels) to puff at for a reveal.
    var changed: ((Int?) -> Void)?
    /// A milestone to throw at the village: a lamp for a commit (from a clan's critter), or stones for a pass (from an agent).
    enum Flight: Equatable {
        case lamp(clan: String?, x: Int)
        case stones(agent: String, x: Int)
    }
    var flew: ((Flight) -> Void)?
    /// A new day began while the strip was showing yesterday.
    var morning: (() -> Void)?
    private var passes: [String: Date] = [:]
    var postcards = true

    init(store: DayStore = DayStore()) {
        self.store = store
    }

    var isRevealing: Bool { !reveal.isEmpty }

    func clear() {
        revealTimer?.invalidate()
        revealTimer = nil
        reveal = []
        village = nil
        shown = nil
        art = nil
        artHash = 0
        renderKey = nil
        day = nil
    }

    /// Folds `today` again, renders the strip art if anything visible changed, and writes yesterday's postcard after a rollover.
    func update(today: DayFile?, agents: [Agent], now: Date = Date()) {
        guard let today else { return clear() }
        if lastDay != today.day { store.prune(today: today.day) }
        if let lastDay, lastDay != today.day {
            rolledOver(from: lastDay)
            if hiddenSince == nil { morning?() }
        }
        lastDay = today.day
        if lifetimeDay != today.day {
            lifetime = store.lifetime(before: today.day)
            lifetimeDay = today.day
        }
        day = today
        let folded = VillageSim.fold(day: today, lifetime: lifetime)
        let before = village?.day == folded.day ? village?.events.count : nil
        village = folded
        live = VillageLive(agents)
        if let before, hiddenSince == nil, reveal.isEmpty {
            for event in folded.events.dropFirst(before) {
                if case .lamp(let clan) = event.kind { flew?(.lamp(clan: clan, x: x(event.x))) }
            }
        }
        for agent in agents {
            guard let pass = agent.signals?.lastPassAt else { continue }
            if let seen = passes[agent.id], pass > seen, hiddenSince == nil, let store = folded.store {
                flew?(.stones(agent: agent.id, x: x(store)))
            }
            passes[agent.id] = pass
        }
        if reveal.isEmpty { shown = folded }
        render(now: now)
    }

    /// Only what the strip art can show, with progress rounded to what a pixel can tell apart.
    struct RenderKey: Equatable {
        var village: Village
        var live: VillageLive
        var time: TimeOfDay
        var season: Season

        init(_ v: Village, live: VillageLive, time: TimeOfDay, season: Season) {
            var v = v
            v.totals = Counts(commits: v.totals.commits)
            v.events = []
            v.next = nil
            v.sites = v.sites.map { var s = $0; s.progress = ($0.progress * 32).rounded(.down) / 32; return s }
            v.farms = v.farms.map { var f = $0; f.growth = ($0.growth * 16).rounded(.down) / 16; return f }
            self.village = v
            self.live = live
            self.time = time
            self.season = season
        }
    }

    private var renderKey: RenderKey?

    private func render(now: Date) {
        guard let shown = displayed else { return }
        let hour = clock(now), season = Season.current(date: now)
        let key = RenderKey(shown, live: live, time: TimeOfDay(hour: hour), season: season)
        guard key != renderKey || art == nil else { return }
        renderKey = key
        let next = VillageArt.strip(village: shown, live: live, hour: hour, season: season)
        let hash = next.flattened().contentHash ^ UInt64(truncatingIfNeeded: next.parts.map { $0.active ? 1 : 0 }.reduce(0) { $0 * 2 + $1 })
        art = next
        guard hash != artHash else { return }
        artHash = hash
        changed?(nil)
    }

    /// Today's sunrise and sunset; tests swap it for a fixed one.
    var daylight: (Date) -> Daylight = { Daylight.current(date: $0) }

    /// The hour on the village's fixed schedule that the real sun puts `now` at, for the strip, peek and outskirts.
    func clock(_ now: Date) -> Double { daylight(now).clock(Self.hour(now)) }

    static func hour(_ date: Date, calendar: Calendar = .current) -> Double {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }

    // MARK: Catch-up reveals

    func hidden(at now: Date = Date()) {
        guard hiddenSince == nil else { return }
        hiddenSince = now
        eventsWhenHidden = village?.events.count ?? 0
    }

    /// After 5 minutes or more out of sight, steps through what happened meanwhile, one event every 0.4 s, 5 s at most.
    func visible(at now: Date = Date()) {
        guard let since = hiddenSince else { return }
        hiddenSince = nil
        guard now.timeIntervalSince(since) >= Self.revealAfter, let village, let day,
              village.events.count > eventsWhenHidden
        else { return }
        let missed = Array(village.events[eventsWhenHidden...])
        let steps = Int(Self.revealCap / Self.revealStep)
        reveal = missed.count > steps ? Array(missed.prefix(steps - 1)) + [missed.last!] : missed
        shown = VillageSim.fold(day: day, lifetime: lifetime, through: max(reveal[0].minute - 15, 0))
        if reveal[0].minute < 15 { shown = Village(width: village.width, day: village.day) }
        render(now: now)
        revealTimer?.invalidate()
        let t = Timer(timeInterval: Self.revealStep, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step() } }
        RunLoop.main.add(t, forMode: .common)
        revealTimer = t
    }

    func step() {
        guard let day, !reveal.isEmpty else {
            revealTimer?.invalidate()
            revealTimer = nil
            return
        }
        let event = reveal.removeFirst()
        shown = reveal.isEmpty ? village : VillageSim.fold(day: day, lifetime: lifetime, through: event.minute)
        render(now: Date())
        changed?(x(event.x))
        if reveal.isEmpty {
            revealTimer?.invalidate()
            revealTimer = nil
        }
    }

    // MARK: Postcards

    private func rolledOver(from previous: String) {
        guard postcards, let file = store.load(previous) else { return }
        let life = store.lifetime(before: previous)
        let village = VillageSim.fold(day: file, lifetime: life).widened(to: width)
        guard !village.districts.isEmpty else { return }
        let season = Season.current(date: Date().addingTimeInterval(-86_400))
        do {
            try store.savePostcard(VillageArt.postcard(village: village, season: season).png(scale: 4), day: previous)
        } catch {
            NSLog("AgentCritters: couldn't save the village postcard for \(previous)")
        }
    }
}
