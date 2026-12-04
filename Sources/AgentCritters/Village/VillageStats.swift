import Foundation

/// `village stats <profile> [seeds]`: folds many sample days of one profile and reports what they built, for tuning the sim.
enum VillageStats {
    struct Tally {
        var seeds = 0
        var homes = [Int](repeating: 0, count: HomeLevel.allCases.count)
        var civics: [Civic: Int] = [:]
        var lamps = 0
        var farms = 0
        var commits = 0

        mutating func add(_ v: Village) {
            seeds += 1
            for d in v.districts { homes[d.level.rawValue] += 1 }
            for b in v.buildings where !b.civic.isLandmark { civics[b.civic, default: 0] += 1 }
            lamps += v.lamps.count
            farms += v.farms.count
            commits += v.totals.commits
        }
    }

    static let marks = [1, 2, 3, 4]

    /// One tally per hour mark from the day's first bucket, then one for the whole day.
    static func tallies(_ busy: SampleDays.Busy, seeds: Int) -> [Tally] {
        var out = [Tally](repeating: Tally(), count: marks.count + 1)
        for seed in 1...max(1, seeds) {
            let day = SampleDays.make(busy, seed: UInt32(seed), day: "2026-12-02")
            guard let first = day.sorted.first(where: { !$0.counts.isEmpty })?.minute else {
                for i in out.indices { out[i].add(VillageSim.fold(day: day, lifetime: Lifetime())) }
                continue
            }
            for (i, h) in marks.enumerated() {
                out[i].add(VillageSim.fold(day: day, lifetime: Lifetime(), through: first + h * 60 - 1))
            }
            out[marks.count].add(VillageSim.fold(day: day, lifetime: Lifetime()))
        }
        return out
    }

    static func report(_ busy: SampleDays.Busy, seeds: Int) -> String {
        let t = tallies(busy, seeds: seeds)
        let n = Double(max(1, t[0].seeds))
        func avg(_ x: Int) -> String { String(format: "%.1f", Double(x) / n) }
        let heads = marks.map { "+\($0)h" } + ["end"]
        var rows: [(String, [String])] = []
        for level in HomeLevel.allCases.dropFirst() {
            rows.append(("\(level) homes", t.map { avg($0.homes[level.rawValue]) }))
        }
        for civic in VillageSim.civicOrder {
            rows.append((civic.rawValue, t.map { "\($0.civics[civic] ?? 0)/\($0.seeds)" }))
        }
        rows.append(("lamps", t.map { avg($0.lamps) }))
        rows.append(("farms", t.map { avg($0.farms) }))
        rows.append(("commits", t.map { avg($0.commits) }))
        let w = 14
        func line(_ a: String, _ cells: [String]) -> String {
            a.padding(toLength: w, withPad: " ", startingAt: 0) + cells.map { String(repeating: " ", count: max(0, 7 - $0.count)) + $0 }.joined()
        }
        var out = ["\(busy.rawValue), \(t[0].seeds) seeds (homes, lamps, farms and commits are averages; civics count seeds)"]
        out.append(line("", heads))
        out += rows.map(line)
        return out.joined(separator: "\n")
    }
}
