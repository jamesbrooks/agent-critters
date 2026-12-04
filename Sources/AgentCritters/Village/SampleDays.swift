import Foundation

/// Made-up day files for the renderer, the CLI and tests: a deterministic simulated day of agents, written straight into buckets.
enum SampleDays {
    enum Busy: String, CaseIterable, Sendable {
        case low, medium, high, weekend, typical
    }

    /// Invented clans only, since the repo is public.
    static let clans: [(id: String, info: ClanInfo)] = [
        ("k3f9a", ClanInfo(hamlet: "Mossbury", hue: 27)),
        ("k81c0", ClanInfo(hamlet: "Pebblewick", hue: 174)),
        ("k5d27", ClanInfo(hamlet: "Fernholm", hue: 330)),
        ("kb4e1", ClanInfo(hamlet: "Wickford", hue: 262)),
    ]

    struct Profile {
        var agents: Int
        var repos: Int
        var start: ClosedRange<Double>
        var hours: ClosedRange<Double>
        var leftOpen: Double
        var turn: Double
        var gap: Double
        var blocked: Double
        var wait: Double
        var test: Double
        var commit: Double
        var subagent: Double
    }

    static func profile(_ busy: Busy) -> Profile {
        switch busy {
        case .low, .weekend:
            Profile(agents: 2, repos: 1, start: 9...14, hours: 1.5...3, leftOpen: 0.6, turn: 8, gap: 25,
                    blocked: 0.30, wait: 4, test: 0.35, commit: 0.3, subagent: 0.01)
        case .medium:
            Profile(agents: 4, repos: 3, start: 8...13, hours: 3...6, leftOpen: 0.4, turn: 14, gap: 10,
                    blocked: 0.35, wait: 8, test: 0.5, commit: 0.45, subagent: 0.03)
        case .typical:
            Profile(agents: 4, repos: 3, start: 9...10, hours: 3.5...4.5, leftOpen: 0.4, turn: 14, gap: 10,
                    blocked: 0.35, wait: 8, test: 0.5, commit: 0.45, subagent: 0.03)
        case .high:
            Profile(agents: 7, repos: 4, start: 8...11, hours: 5...10, leftOpen: 0.3, turn: 22, gap: 4,
                    blocked: 0.40, wait: 13, test: 0.6, commit: 0.45, subagent: 0.04)
        }
    }

    /// How likely the human is to answer at each hour; gaps between prompts stretch when it's low.
    static func availability(_ minute: Int) -> Double {
        let curve: [Int: Double] = [8: 0.5, 9: 0.9, 10: 1, 11: 1, 12: 0.4, 13: 0.8, 14: 1, 15: 1, 16: 0.9, 17: 0.7, 18: 0.4, 19: 0.2]
        return curve[minute / 60] ?? 0.05
    }

    private enum State { case working, done, idle, blocked }

    private struct Random {
        var rng: SeededRandom
        mutating func unit() -> Double { Double(rng.next() >> 11) / Double(1 << 53) }
        mutating func range(_ r: ClosedRange<Double>) -> Double { r.lowerBound + unit() * (r.upperBound - r.lowerBound) }
        mutating func exp(_ mean: Double) -> Double { -mean * log(1 - unit()) }
        mutating func chance(_ p: Double) -> Bool { unit() < p }
    }

    private struct Tally {
        var buckets: [Int: [String: Counts]] = [:]
        var present: [Int: [String: Set<Int>]] = [:]

        mutating func add(_ minute: Int, _ clan: String, _ change: (inout Counts) -> Void) {
            guard minute >= 0, minute < 24 * 60 else { return }
            let slot = minute / 15 * 15
            change(&buckets[slot, default: [:]][clan, default: Counts()])
        }

        mutating func state(_ minute: Int, _ clan: String, _ agent: Int, _ state: State) {
            guard minute >= 0, minute < 24 * 60 else { return }
            present[minute / 15 * 15, default: [:]][clan, default: []].insert(agent)
            add(minute, clan) {
                switch state {
                case .working: $0.workSec += 60
                case .done: $0.doneSec += 60
                case .idle: $0.idleSec += 60
                case .blocked: $0.blockedSec += 60
                }
            }
        }
    }

    static func make(_ busy: Busy, seed: UInt32, day: String) -> DayFile {
        var rng = Random(rng: SeededRandom(seed: "sample-day:\(busy.rawValue):\(seed):\(day)"))
        let p = profile(busy)
        let agents = busy == .weekend ? (rng.chance(0.3) ? 1 : 0) : p.agents
        let repos = clans.prefix(p.repos)
        var tally = Tally()
        var failing: [String: Bool] = [:]
        let close = 20 * 60

        for agent in 0..<agents {
            let clan = repos[repos.startIndex + agent % repos.count].id
            let window = rng.chance(0.7) ? 200.0 : 256.0
            var context = rng.range(0.1...0.3) * window
            let start = Int(rng.range(p.start) * 60)
            let end = start + Int(rng.range(p.hours) * 60)
            let leftOpen = rng.chance(p.leftOpen)
            var t = start

            while t < end, t < close {
                let length = min(60, max(2, Int(rng.exp(p.turn).rounded())))
                let blockAt = rng.chance(p.blocked) ? Int(Double(length) * rng.range(0.3...0.8)) : nil
                for m in 0..<length {
                    if m == blockAt {
                        let wait = max(1, Int(rng.exp(p.wait).rounded()))
                        for w in 0..<wait { tally.state(t + w, clan, agent, .blocked) }
                        t += wait
                        tally.add(t, clan) { $0.waits += 1 }
                    }
                    tally.state(t, clan, agent, .working)
                    let edit = rng.chance(0.45), read = rng.chance(0.70), search = rng.chance(0.30)
                    let cmd = rng.chance(0.55), web = rng.chance(0.05)
                    tally.add(t, clan) {
                        $0.edits += edit ? 1 : 0
                        $0.reads += (read ? 1 : 0) + (search ? 1 : 0) + (web ? 1 : 0)
                        $0.cmds += cmd ? 1 : 0
                    }
                    context += (edit ? 0.8 : 0) + (read ? 1.2 : 0) + (search ? 0.4 : 0) + (cmd ? 0.6 : 0) + (web ? 2 : 0)
                    if context > 0.8 * window {
                        context = 0.15 * window
                        tally.add(t, clan) { $0.compactions += 1 }
                    }
                    if rng.chance(p.subagent) {
                        let back = t + Int(rng.range(3...8))
                        tally.add(back, clan) { $0.subagents += 1 }
                    }
                    t += 1
                }

                var passed = true
                if rng.chance(p.test) {
                    let wasFailing = failing[clan] ?? false
                    passed = rng.chance(wasFailing ? 0.85 : 0.75)
                    let fixed = passed && wasFailing
                    failing[clan] = !passed
                    tally.add(t, clan) {
                        if passed { $0.testsPass += 1 } else { $0.testsFail += 1 }
                        if fixed { $0.fixes += 1 }
                    }
                }
                if passed, rng.chance(p.commit) { tally.add(t, clan) { $0.commits += 1 } }

                let gap = max(1, Int(rng.exp(p.gap / availability(t)).rounded()))
                let stop = leftOpen ? close : end
                for g in 0..<gap where t + g < stop { tally.state(t + g, clan, agent, g < 10 ? .done : .idle) }
                t += gap
            }
            if leftOpen {
                while t < close { tally.state(t, clan, agent, .idle); t += 1 }
            }
        }

        var file = DayFile(day: day, tz: "+00:00", seed: seed)
        for (slot, byClan) in tally.buckets {
            for (clan, counts) in byClan {
                var c = counts
                c.agents = tally.present[slot]?[clan]?.count ?? 0
                file.buckets.append(Bucket(minute: slot, clan: clan, counts: c))
            }
        }
        file.buckets = file.sorted
        for (id, info) in repos where file.buckets.contains(where: { $0.clan == id }) { file.clans[id] = info }
        return file
    }
}
