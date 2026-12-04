import Foundation

/// `village stats <profile> [days] [--warm N]`: folds many sample days of one profile and reports what they built, for tuning the sim.
/// Without `--warm` every day starts from nothing; with it, N warm-up days run first and the lifetime carries through every day.
enum VillageStats {
    struct Tally {
        var seeds = 0
        var homes = [Int](repeating: 0, count: HomeLevel.allCases.count)
        var civics: [Civic: Int] = [:]
        var lamps = 0
        var farms = 0
        var commits = 0
        var cottageDays = 0

        mutating func add(_ v: Village) {
            seeds += 1
            for d in v.districts { homes[d.level.rawValue] += 1 }
            if v.districts.contains(where: { $0.level >= .cottage }) { cottageDays += 1 }
            for b in v.buildings where !b.civic.isLandmark { civics[b.civic, default: 0] += 1 }
            lamps += v.lamps.count
            farms += v.farms.count
            commits += v.totals.commits
        }
    }

    static let marks = [1, 2, 3, 4]

    /// One tally per hour mark from the day's first bucket, then one for the whole day, and the day each landmark was finished.
    static func tallies(_ busy: SampleDays.Busy, seeds: Int, warm: Int? = nil) -> (tallies: [Tally], landmarks: [Civic: Int]) {
        var out = [Tally](repeating: Tally(), count: marks.count + 1)
        var life = Lifetime(), landmarks: [Civic: Int] = [:], n = 0
        func roll(_ day: DayFile, _ v: Village) {
            guard warm != nil else { return }
            n += 1
            for b in v.buildings where b.civic.isLandmark && landmarks[b.civic] == nil { landmarks[b.civic] = n }
            life = life.adding(day, village: v)
        }
        for k in 0..<(warm ?? 0) {
            let day = SampleDays.make(busy, seed: UInt32(1001 + k), day: "2026-12-02")
            roll(day, VillageSim.fold(day: day, lifetime: life))
        }
        for seed in 1...max(1, seeds) {
            let day = SampleDays.make(busy, seed: UInt32(seed), day: "2026-12-02")
            let start = warm == nil ? Lifetime() : life
            let whole = VillageSim.fold(day: day, lifetime: start)
            let first = day.sorted.first(where: { !$0.counts.isEmpty })?.minute
            for (i, h) in marks.enumerated() {
                out[i].add(first.map { VillageSim.fold(day: day, lifetime: start, through: $0 + h * 60 - 1) } ?? whole)
            }
            out[marks.count].add(whole)
            roll(day, whole)
        }
        return (out, landmarks)
    }

    static func report(_ busy: SampleDays.Busy, seeds: Int, warm: Int? = nil) -> String {
        let (t, landmarks) = tallies(busy, seeds: seeds, warm: warm)
        let n = Double(max(1, t[0].seeds))
        func avg(_ x: Int) -> String { String(format: "%.1f", Double(x) / n) }
        let heads = marks.map { "+\($0)h" } + ["end"]
        var rows: [(String, [String])] = []
        for level in HomeLevel.allCases.dropFirst() {
            rows.append(("\(level) homes", t.map { avg($0.homes[level.rawValue]) }))
        }
        rows.append(("cottage days", t.map { "\($0.cottageDays)/\($0.seeds)" }))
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
        let mode = warm.map { "\(t[0].seeds) days after \($0) warm-up days, lifetime carried" } ?? "\(t[0].seeds) fresh days"
        var out = ["\(busy.rawValue), \(mode) (homes, lamps, farms and commits are averages; civics count days)"]
        out.append(line("", heads))
        out += rows.map(line)
        if warm != nil {
            let done = VillageSim.landmarkOrder.compactMap { c in landmarks[c].map { "\(c.rawValue) on day \($0)" } }
            out.append("landmarks: " + (done.isEmpty ? "none" : done.joined(separator: ", ")))
        }
        return out.joined(separator: "\n")
    }
}
