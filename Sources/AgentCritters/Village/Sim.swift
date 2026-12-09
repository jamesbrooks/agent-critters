import Foundation

/// Hands & Harvest: folds one day file, slot by slot, into the village. Pure and deterministic: integer resources, no clock, fixed order.
enum VillageSim {
    /// Labour is counted in hundredths of a labour-minute: working, done and dozing agents give these per minute.
    static let workRate = 100
    static let doneRate = 50
    static let idleRate = 15
    /// At most three builders per site, so a site takes at most three working agents' worth of a 15-minute slot.
    static let builderCap = 3 * 15 * workRate
    /// A farm plot ripens after this much growth; each slot with anyone present adds 100, spare hands add up to 50 more.
    static let ripe = 600
    static let harvestGrain = 2
    /// A landmark under way takes one in this many of every material earned.
    static let tithe = 6
    /// Every this many working seconds earn one of each material, and dig a farm plot every `plotSec`.
    static let materialSec = 360
    static let plotSec = 5400
    /// A repo gets a home once it has this many working seconds today, or a commit.
    static let settleSec = 900

    /// Daily civic buildings in build order. Landmarks are built across days, one at a time, in `landmarkOrder`.
    static let civicOrder: [Civic] = [.well, .windmill, .workshop, .bell, .bakery]
    static let landmarkOrder: [Civic] = [.library, .dock, .lighthouse, .bridge]

    struct Cost: Equatable, Sendable {
        var stock: Stock
        /// Labour-minutes; landmarks need none, only materials.
        var labour: Int
    }

    static func cost(_ blueprint: Blueprint) -> Cost {
        func c(_ t: Int, _ s: Int, _ g: Int, _ l: Int) -> Cost { Cost(stock: Stock(timber: t, stone: s, grain: g), labour: l) }
        switch blueprint {
        case .home(_, let level):
            switch level {
            case .none: return c(0, 0, 0, 0)
            case .tent: return c(0, 0, 0, 5)
            case .hut: return c(5, 4, 6, 44)
            case .cottage: return c(6, 6, 12, 60)
            case .house: return c(40, 32, 36, 220)
            }
        case .civic(let civic):
            switch civic {
            case .well: return c(2, 4, 0, 24)
            case .windmill: return c(8, 8, 18, 84)
            case .workshop: return c(8, 8, 16, 80)
            case .bell: return c(8, 14, 10, 88)
            case .bakery: return c(12, 10, 22, 112)
            case .library: return c(200, 220, 240, 0)
            case .dock: return c(260, 300, 320, 0)
            case .lighthouse: return c(320, 440, 360, 0)
            case .bridge: return c(440, 560, 400, 0)
            }
        }
    }

    /// What the gates read: daily buildings and homes go by today's counts, landmarks by lifetime plus today.
    struct Progress: Sendable {
        var counts = Counts()
        var today = Counts()
        var clans: [String: Counts] = [:]
        var farms = 0
    }

    /// The unmet gate in plain words, or nil when the blueprint may be built.
    static func gate(_ blueprint: Blueprint, _ p: Progress) -> String? {
        func need(_ have: Int, _ want: Int, _ words: String) -> String? { have >= want ? nil : "\(want) \(words)" }
        let c = p.counts, t = p.today
        switch blueprint {
        case .home(let clan, let level):
            let commits = p.clans[clan]?.commits ?? 0
            switch level {
            case .none, .tent: return nil
            case .hut: return need(commits, 2, "commits in this repo today")
            case .cottage: return need(commits, 4, "commits in this repo today")
            case .house: return need(commits, 15, "commits in this repo today")
            }
        case .civic(let civic):
            switch civic {
            case .well: return nil
            case .windmill: return need(t.commits, 5, "commits today")
            case .workshop: return need(t.testsPass + t.testsFail, 3, "test runs today")
            case .bell: return need(t.waits, 5, "waits answered today")
            case .bakery: return need(p.farms, 2, "farm plots")
            case .library: return need(c.commits, 25, "commits")
            case .dock: return need(c.compactions, 30, "compactions")
            case .lighthouse: return need(c.fixes, 30, "fixes")
            case .bridge: return need(c.commits, 100, "commits")
            }
        }
    }

    /// After the well, the old order holds unless today's work favours another open building by more than this many percent.
    static let lead = 50

    /// About what a typical 4-hour, 4-agent day counts of each kind, so no one kind swamps the others when the day's work picks a building.
    static let typicalDay = (commits: 14, tests: 17, waits: 12, farms: 4)

    /// How much today's work so far favours a daily civic building, in thousandths of a typical day's worth.
    static func favour(_ civic: Civic, _ today: Counts, farms: Int) -> Int {
        let t = typicalDay
        switch civic {
        case .windmill: return today.commits * 1000 / t.commits
        case .workshop: return (today.testsPass + today.testsFail) * 1000 / t.tests
        case .bell: return today.waits * 1000 / t.waits
        case .bakery: return farms * 1000 / t.farms
        default: return 0
        }
    }

    /// Hundredths of a labour-minute from one bucket's state seconds.
    static func labour(_ c: Counts) -> Int {
        (c.workSec * workRate + c.doneSec * doneRate + c.idleSec * idleRate) / 60
    }

    /// Materials one bucket earns, in thirds: working time pays one of each kind per `materialSec`, two thirds of it split evenly and a third by the kinds of work done (edits and subagents timber, commands and tests stone, reads grain).
    static func materialThirds(_ c: Counts) -> Stock {
        let weights = Stock(timber: c.edits + c.subagents, stone: c.cmds + c.testsPass + c.testsFail, grain: c.reads)
        let total = weights.total
        var out = Stock()
        for kind in Stock.kinds {
            let tilt = total > 0 ? 3 * c.workSec * weights[keyPath: kind] / total : c.workSec
            out[keyPath: kind] = (2 * c.workSec + tilt) / materialSec
        }
        return out
    }

    /// The village after folding the day's buckets up to and including minute `through` (nil for the whole day).
    static func fold(day: DayFile, lifetime: Lifetime, through: Int? = nil) -> Village {
        var fold = Fold(day: day, lifetime: lifetime)
        let buckets = day.sorted.filter { !$0.counts.isEmpty && $0.minute <= (through ?? .max) }
        var i = 0
        while i < buckets.count {
            let minute = buckets[i].minute
            var slot: [String: Counts] = [:]
            while i < buckets.count, buckets[i].minute == minute {
                slot[buckets[i].clan, default: Counts()] += buckets[i].counts
                i += 1
            }
            fold.step(minute: minute, slot: slot.sorted { $0.key < $1.key })
        }
        return fold.result()
    }
}

extension Stock {
    nonisolated(unsafe) static let kinds: [WritableKeyPath<Stock, Int>] = [\.timber, \.stone, \.grain]

    var total: Int { timber + stone + grain }

    func covers(_ other: Stock) -> Bool { Self.kinds.allSatisfy { self[keyPath: $0] >= other[keyPath: $0] } }

    static func - (a: Stock, b: Stock) -> Stock {
        Stock(timber: a.timber - b.timber, stone: a.stone - b.stone, grain: a.grain - b.grain)
    }

    static func + (a: Stock, b: Stock) -> Stock {
        Stock(timber: a.timber + b.timber, stone: a.stone + b.stone, grain: a.grain + b.grain)
    }
}

extension Lifetime {
    /// Rolls the totals forward past `day`, keeping landmarks finished that day and the landmark still under way.
    func adding(_ day: DayFile, village: Village) -> Lifetime {
        var out = self
        let active = day.buckets.filter { !$0.counts.isEmpty }
        if !active.isEmpty { out.days += 1 }
        for bucket in active {
            out.counts += bucket.counts
            out.clans[bucket.clan, default: Counts()] += bucket.counts
        }
        out.landmarks.formUnion(village.buildings.map(\.civic).filter(\.isLandmark))
        out.project = village.project
        out.fund = village.fund
        return out
    }
}

private struct Fold {
    struct Work {
        var blueprint: Blueprint
        var x: Int
        var done = 0
        var need: Int

        var isTent: Bool { if case .home(_, .tent) = blueprint { true } else { false } }
        var isCivic: Bool { if case .civic = blueprint { true } else { false } }
    }

    let day: DayFile
    let lifetime: Lifetime
    var village: Village
    var today = Counts()
    var todayClans: [String: Counts] = [:]
    var thirds = Stock()
    var plotsDug = 0
    var work: [Work] = []
    var built: Set<Civic>
    var growth: [Int] = []
    var districtLamps: [String: Int] = [:]
    var roadLamps = 0
    var clanCommits: [String: Int] = [:]
    let plan: VillageLayout.Plan
    var project: Civic?
    var fund = Stock()
    var titheCarry = Stock()

    init(day: DayFile, lifetime: Lifetime) {
        self.day = day
        self.lifetime = lifetime
        plan = VillageLayout.plan(seed: day.seed)
        village = Village(width: VillageLayout.width, day: day.day)
        built = lifetime.landmarks
        for civic in VillageSim.landmarkOrder where built.contains(civic) {
            village.buildings.append(Building(civic: civic, x: VillageLayout.civic(civic).x))
        }
        if let p = lifetime.project, !built.contains(p) {
            project = p
            fund = lifetime.fund
        }
    }

    var progress: VillageSim.Progress {
        VillageSim.Progress(counts: lifetime.counts + today, today: today, clans: todayClans, farms: growth.count)
    }

    func districtX(_ clan: String) -> Int? { village.districts.first { $0.clan == clan }?.x }

    mutating func note(_ minute: Int, _ kind: VillageEvent.Kind, _ x: Int) {
        village.events.append(VillageEvent(minute: minute, kind: kind, x: x))
    }

    mutating func step(minute: Int, slot: [(key: String, value: Counts)]) {
        for (clan, c) in slot {
            today += c
            todayClans[clan, default: Counts()] += c
        }
        for (clan, _) in slot where districtX(clan) == nil && village.districts.count < VillageLayout.maxDistricts {
            let c = todayClans[clan]!
            guard c.workSec >= VillageSim.settleSec || c.commits > 0 else { continue }
            let x = plan.homeSpots[village.districts.count]
            let info = day.clans[clan]
            village.districts.append(District(clan: clan, hamlet: info?.hamlet ?? clan, hue: info?.hue ?? 0,
                                              x: x, fireX: x + VillageLayout.fireOffset, level: .none))
            work.append(Work(blueprint: .home(clan: clan, level: .tent), x: x, need: VillageSim.cost(.home(clan: clan, level: .tent)).labour * 100))
            note(minute, .pitched(clan: clan), x)
        }
        pickProject(minute)

        while plotsDug < today.workSec / VillageSim.plotSec {
            plotsDug += 1
            dig(minute)
        }
        for (clan, c) in slot {
            thirds = thirds + VillageSim.materialThirds(c)
            earn(Stock(timber: thirds.timber / 3, stone: thirds.stone / 3, grain: thirds.grain / 3))
            thirds = Stock(timber: thirds.timber % 3, stone: thirds.stone % 3, grain: thirds.grain % 3)
            for _ in 0..<c.commits {
                clanCommits[clan, default: 0] += 1
                if clanCommits[clan]! % 2 == 1 { lamp(minute, clan) }
            }
            for _ in 0..<c.compactions { dig(minute) }
            for _ in 0..<c.fixes { note(minute, .fix(clan: clan), districtX(clan) ?? VillageLayout.storeX) }
        }
        finishProject(minute)
        startSites(minute)

        var hands = slot.reduce(0) { $0 + VillageSim.labour($1.value) }
        let order = work.indices.filter { work[$0].isTent } + work.indices.filter { !work[$0].isTent }
        for i in order {
            let take = min(hands, VillageSim.builderCap, work[i].need - work[i].done)
            work[i].done += take
            hands -= take
        }
        for w in work where w.done >= w.need { finish(minute, w) }
        work.removeAll { $0.done >= $0.need }

        if slot.contains(where: { $0.value.presentSec > 0 || $0.value.agents > 0 }) {
            let spare = min(50, hands / 30)
            for i in growth.indices {
                growth[i] += 100 + spare
                while growth[i] >= VillageSim.ripe {
                    growth[i] -= VillageSim.ripe
                    earn(Stock(grain: VillageSim.harvestGrain))
                    note(minute, .harvest, VillageLayout.farmSpots[i] + VillageLayout.farmWidth / 2)
                }
            }
            finishProject(minute)
        }
    }

    mutating func earn(_ income: Stock) {
        for kind in Stock.kinds {
            let n = income[keyPath: kind]
            guard n > 0 else { continue }
            var give = 0
            if let project {
                titheCarry[keyPath: kind] += n
                let share = titheCarry[keyPath: kind] / VillageSim.tithe
                titheCarry[keyPath: kind] -= share * VillageSim.tithe
                give = min(share, max(0, VillageSim.cost(.civic(project)).stock[keyPath: kind] - fund[keyPath: kind]))
            }
            fund[keyPath: kind] += give
            village.stock[keyPath: kind] += n - give
        }
    }

    mutating func lamp(_ minute: Int, _ clan: String) {
        guard village.lamps.count < VillageLayout.maxLamps else { return }
        let lit = districtLamps[clan, default: 0]
        if let home = districtX(clan), lit < VillageLayout.lampsPerDistrict {
            districtLamps[clan] = lit + 1
            let x = home + VillageLayout.districtLamps[lit]
            village.lamps.append(Lamp(x: x, clan: clan))
            note(minute, .lamp(clan: clan), x)
        } else if roadLamps < VillageLayout.roadLamps.count {
            let x = VillageLayout.roadLamps[roadLamps]
            roadLamps += 1
            village.lamps.append(Lamp(x: x, clan: nil))
            note(minute, .lamp(clan: nil), x)
        }
    }

    mutating func dig(_ minute: Int) {
        if growth.count < VillageLayout.maxFarms {
            let x = VillageLayout.farmSpots[growth.count]
            growth.append(0)
            note(minute, .farm, x)
        } else {
            for i in growth.indices { growth[i] += VillageSim.ripe / 4 }
        }
    }

    mutating func pickProject(_ minute: Int) {
        guard project == nil else { return }
        let p = progress
        guard let next = VillageSim.landmarkOrder.first(where: { !built.contains($0) && VillageSim.gate(.civic($0), p) == nil }) else { return }
        project = next
        fund = Stock()
        titheCarry = Stock()
        note(minute, .started(.civic(next)), VillageLayout.civic(next).x)
    }

    mutating func finishProject(_ minute: Int) {
        guard let p = project, fund.covers(VillageSim.cost(.civic(p)).stock) else { return }
        built.insert(p)
        village.buildings.append(Building(civic: p, x: VillageLayout.civic(p).x))
        note(minute, .finished(.civic(p)), VillageLayout.civic(p).x)
        project = nil
        fund = Stock()
        titheCarry = Stock()
    }

    func building(_ blueprint: Blueprint) -> Bool { work.contains { $0.blueprint == blueprint } }

    /// The well first, then the first open gate in `civicOrder` unless today's work favours another open one by more than `lead` percent.
    func nextCivic(_ p: VillageSim.Progress) -> Civic? {
        let open = VillageSim.civicOrder.filter { !built.contains($0) && !building(.civic($0)) && VillageSim.gate(.civic($0), p) == nil }
        guard let first = open.first else { return nil }
        if first == .well { return .well }
        func score(_ c: Civic) -> Int { VillageSim.favour(c, today, farms: growth.count) }
        var best = first
        for civic in open where score(civic) > score(best) { best = civic }
        return score(best) * 100 > score(first) * (100 + VillageSim.lead) ? best : first
    }

    /// Home upgrades that could come next, lowest level first, then by district order. The first open one the stock covers starts.
    func homeCandidates() -> [Blueprint] {
        village.districts.enumerated()
            .filter { $0.element.level >= .tent && $0.element.level < .house }
            .sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }
            .compactMap { d in HomeLevel(rawValue: d.element.level.rawValue + 1).map { Blueprint.home(clan: d.element.clan, level: $0) } }
    }

    mutating func startSites(_ minute: Int) {
        let p = progress
        if !work.contains(where: \.isCivic), let civic = nextCivic(p) {
            start(minute, .civic(civic))
        }
        if !work.contains(where: { !$0.isCivic && !$0.isTent }),
           let home = homeCandidates().first(where: { VillageSim.gate($0, p) == nil && village.stock.covers(VillageSim.cost($0).stock) }) {
            start(minute, home)
        }
    }

    mutating func start(_ minute: Int, _ blueprint: Blueprint) {
        let cost = VillageSim.cost(blueprint)
        guard village.stock.covers(cost.stock) else { return }
        village.stock = village.stock - cost.stock
        let x = position(blueprint)
        work.append(Work(blueprint: blueprint, x: x, need: cost.labour * 100))
        note(minute, .started(blueprint), x)
    }

    func position(_ blueprint: Blueprint) -> Int {
        switch blueprint {
        case .home(let clan, _): districtX(clan) ?? 0
        case .civic(let civic): plan.civicX(civic)
        }
    }

    mutating func finish(_ minute: Int, _ w: Work) {
        switch w.blueprint {
        case .home(let clan, let level):
            if let i = village.districts.firstIndex(where: { $0.clan == clan }) { village.districts[i].level = level }
        case .civic(let civic):
            built.insert(civic)
            village.buildings.append(Building(civic: civic, x: w.x))
        }
        note(minute, .finished(w.blueprint), w.x)
    }

    func nextBuild() -> NextBuild? {
        let p = progress
        let first = nextCivic(p)
        var candidates: [Blueprint] = first.map { [.civic($0)] } ?? []
        candidates += VillageSim.civicOrder.filter { !built.contains($0) && !building(.civic($0)) && $0 != first }.map { .civic($0) }
        candidates += homeCandidates().filter { !building($0) }
        if let project { candidates.append(.civic(project)) }
        candidates += VillageSim.landmarkOrder.filter { !built.contains($0) && $0 != project }.map { .civic($0) }
        guard let pick = candidates.first(where: { VillageSim.gate($0, p) == nil }) ?? candidates.first else { return nil }
        var cost = VillageSim.cost(pick)
        if case .civic(let civic) = pick, civic == project { cost.stock = cost.stock - fund }
        return NextBuild(blueprint: pick, cost: cost.stock, labour: cost.labour, gate: VillageSim.gate(pick, p))
    }

    func result() -> Village {
        var out = village
        out.sites = work.map { Site(blueprint: $0.blueprint, x: $0.x, progress: Double($0.done) / Double(max(1, $0.need))) }
        if let project {
            let need = VillageSim.cost(.civic(project)).stock.total
            out.sites.append(Site(blueprint: .civic(project), x: VillageLayout.civic(project).x,
                                  progress: Double(fund.total) / Double(max(1, need))))
        }
        out.farms = growth.indices.map { Farm(x: VillageLayout.farmSpots[$0], growth: Double(growth[$0]) / Double(VillageSim.ripe)) }
        out.store = VillageLayout.storeX
        out.stream = VillageLayout.stream.lowerBound
        if out.buildings.contains(where: { $0.civic == .dock || $0.civic == .lighthouse }) { out.sea = VillageLayout.seaX }
        out.totals = today
        out.project = project
        out.fund = fund
        out.next = nextBuild()
        return out
    }
}
