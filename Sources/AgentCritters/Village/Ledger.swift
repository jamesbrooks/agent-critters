import Foundation

/// Village mode's ledger: raw counts per clan per 15 minutes for the day file, and each agent's live signals in RAM.
/// Fed from the agent poll's queue and flushed from the main thread, so every entry point takes the lock.
final class VillageLedger: @unchecked Sendable {
    static let writeEvery: TimeInterval = 60
    static let recentFiles: TimeInterval = 10 * 60

    private struct Track {
        var clan: String
        var carry = 0.0
        var files: [String: Date] = [:]
        var testsFailing = false
        var lastPassAt: Date?
        var fixedAt: Date?
        var blockedSince: Date?
    }

    private let store: DayStore
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let lock = NSLock()
    private var clanSource: Clans?
    private var file: DayFile?
    private var index: [String: Int] = [:]
    private var skipThrough: Date?
    private var lastPoll: Date?
    private var lastWrite: Date?
    private var dirty = false
    private var tracks: [String: Track] = [:]
    private var failing: Set<String> = []
    private var present: [String: Set<String>] = [:]
    private var folders: [String: String] = [:]

    init(store: DayStore = DayStore(), clans: Clans? = nil, defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.store = store
        clanSource = clans
        self.defaults = defaults
        self.calendar = calendar
    }

    /// Clan id to the folder name it was last seen under. RAM only, for the user's own screen.
    var names: [String: String] { lock.withLock { folders } }

    /// The day as counted so far, including what hasn't been written yet.
    var today: DayFile? { lock.withLock { file } }

    /// The salt is made on first use, so simple mode never writes it.
    private var clans: Clans {
        if let clanSource { return clanSource }
        let made = Clans(defaults: defaults)
        clanSource = made
        return made
    }

    /// Counts one poll's agents and the work their logs found, and returns them with `signals` filled in.
    func feed(_ agents: [Agent], logs: [String: ActivityLog], pollInterval: Double, dayEnd: Int, now: Date) -> [Agent] {
        lock.withLock {
            let clock = VillageClock(dayEnd: dayEnd, calendar: calendar)
            let slot = clock.slot(now)
            open(day: slot.day, clock: clock, now: now)
            let elapsed = lastPoll.map { min(max(now.timeIntervalSince($0), 0), 2 * pollInterval) } ?? 0
            lastPoll = now

            var clanOf: [String: String] = [:]
            var events: [(agent: String, folder: String, event: WorkEvent)] = []
            for agent in agents {
                guard let path = agent.path, !path.isEmpty else { continue }
                let clan = clans.id(for: path)
                clanOf[agent.id] = clan
                folders[clan] = (clans.root(of: path) as NSString).lastPathComponent
                var track = tracks[agent.id] ?? Track(clan: clan)
                track.clan = clan
                join(agent.id, clan: clan, minute: slot.minute)
                track.carry += elapsed
                let seconds = Int(track.carry)
                track.carry -= Double(seconds)
                if seconds > 0 {
                    let column: WritableKeyPath<Counts, Int>
                    switch agent.state {
                    case .working: column = \.workSec
                    case .done: column = \.doneSec
                    case .blocked: column = \.blockedSec
                    case .idle, .error: column = \.idleSec
                    }
                    add(clan: clan, minute: slot.minute) { $0[keyPath: column] += seconds }
                }
                if case .blocked = agent.state {
                    track.blockedSince = track.blockedSince ?? now
                } else if track.blockedSince != nil {
                    track.blockedSince = nil
                    add(clan: clan, minute: slot.minute) { $0.waits += 1 }
                }
                track.files = track.files.filter { now.timeIntervalSince($0.value) < Self.recentFiles }
                tracks[agent.id] = track
                for event in logs[agent.id]?.events ?? [] where skipThrough.map({ event.at > $0 }) ?? true {
                    events.append((agent.id, path, event))
                }
            }
            tracks = tracks.filter { clanOf[$0.key] != nil }

            for (id, folder, event) in events.sorted(by: { $0.event.at < $1.event.at }) {
                let at = clock.slot(event.at)
                guard at.day == slot.day, let clan = clanOf[id], var track = tracks[id] else { continue }
                apply(event, agent: id, folder: folder, clan: clan, minute: at.minute, track: &track)
                tracks[id] = track
            }

            if dirty, lastWrite.map({ now.timeIntervalSince($0) >= Self.writeEvery }) ?? true { write(now: now) }

            return agents.map { agent in
                guard let track = tracks[agent.id] else { return agent }
                var agent = agent
                let log = logs[agent.id]
                agent.signals = AgentSignals(
                    clan: track.clan,
                    recentFiles: Set(track.files.keys),
                    subagents: log?.subagents ?? 0,
                    testsFailing: track.testsFailing,
                    lastPassAt: track.lastPassAt,
                    fixedAt: track.fixedAt,
                    commandRunning: agent.state == .working && log?.commandRunning == true,
                    blockedSince: track.blockedSince
                )
                return agent
            }
        }
    }

    /// Writes what's counted so far, if anything changed since the last write.
    func flush(now: Date = Date()) {
        lock.withLock { if dirty { write(now: now) } }
    }

    /// Writes what's counted and forgets everything in RAM, for when village mode is switched off.
    func suspend(now: Date = Date(), save: Bool = true) {
        lock.withLock {
            if dirty && save { write(now: now) }
            file = nil
            index = [:]
            skipThrough = nil
            lastPoll = nil
            lastWrite = nil
            tracks = [:]
            failing = []
            present = [:]
            folders = [:]
        }
    }

    private func open(day: String, clock: VillageClock, now: Date) {
        if file?.day == day { return }
        if file != nil, dirty { write(now: now) }
        present = [:]
        failing = []
        lastWrite = nil
        dirty = false
        if let loaded = store.load(day) {
            file = loaded
            skipThrough = loaded.through
        } else {
            file = DayFile(day: day, tz: clock.zone(now), seed: UInt32.random(in: 0...UInt32.max))
            skipThrough = nil
        }
        index = [:]
        for (i, bucket) in (file?.buckets ?? []).enumerated() { index["\(bucket.minute)|\(bucket.clan)"] = i }
    }

    private func add(clan: String, minute: Int, _ change: (inout Counts) -> Void) {
        guard file != nil else { return }
        if let known = file?.clans, known[clan] == nil { file?.clans[clan] = Clans.info(clan, among: Array(known.values)) }
        let key = "\(minute)|\(clan)"
        let i: Int
        if let found = index[key] {
            i = found
        } else {
            i = file?.buckets.count ?? 0
            file?.buckets.append(Bucket(minute: minute, clan: clan, counts: Counts()))
            index[key] = i
        }
        change(&file!.buckets[i].counts)
        dirty = true
    }

    private func join(_ agent: String, clan: String, minute: Int) {
        let key = "\(minute)|\(clan)"
        guard present[key, default: []].insert(agent).inserted else { return }
        let count = present[key]!.count
        if (index[key].flatMap { file?.buckets[$0].counts.agents } ?? 0) < count {
            add(clan: clan, minute: minute) { $0.agents = count }
        }
    }

    private func apply(_ event: WorkEvent, agent: String, folder: String, clan: String, minute: Int, track: inout Track) {
        join(agent, clan: clan, minute: minute)
        switch event.kind {
        case .edit:
            add(clan: clan, minute: minute) { $0.edits += max(event.paths.count, 1) }
            let recent = lastPoll.map { $0.timeIntervalSince(event.at) < Self.recentFiles } ?? true
            for path in event.paths where recent {
                let full = path.hasPrefix("/") ? path : folder + "/" + path
                track.files[clans.fileHash((full as NSString).standardizingPath)] = event.at
            }
        case .read: add(clan: clan, minute: minute) { $0.reads += 1 }
        case .command: add(clan: clan, minute: minute) { $0.cmds += 1 }
        case .commit: add(clan: clan, minute: minute) { $0.commits += 1 }
        case .compaction: add(clan: clan, minute: minute) { $0.compactions += 1 }
        case .subagent: add(clan: clan, minute: minute) { $0.subagents += 1 }
        case .test(let passed):
            if passed {
                let fixed = failing.remove(clan) != nil
                add(clan: clan, minute: minute) {
                    $0.testsPass += 1
                    if fixed { $0.fixes += 1 }
                }
                if fixed { track.fixedAt = event.at }
                track.lastPassAt = event.at
                track.testsFailing = false
            } else {
                failing.insert(clan)
                add(clan: clan, minute: minute) { $0.testsFail += 1 }
                track.testsFailing = true
            }
        }
    }

    private func write(now: Date) {
        guard var day = file else { return }
        day.through = lastPoll ?? now
        do {
            try store.save(day)
            file = day
            dirty = false
        } catch {
            NSLog("AgentCritters: couldn't write the village day file")
        }
        lastWrite = now
    }
}
