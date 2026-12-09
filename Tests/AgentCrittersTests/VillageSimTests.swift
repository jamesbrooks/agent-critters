import Foundation
import Testing
@testable import AgentCritters

@Suite struct VillageSimTests {
    static let fixture = #"""
    {"v":1,"day":"2026-12-02","tz":"+00:00","seed":0,
     "clans":{"k3f9a":{"hamlet":"Mossbury","hue":27},"k81c0":{"hamlet":"Pebblewick","hue":174}},
     "cols":["slot","clan","edits","reads","cmds","testsPass","commits","compactions","agents","workSec","doneSec","idleSec"],
     "b":[
      ["09:00","k3f9a",5,4,6,0,1,0,1,900,0,0],
      ["09:00","k81c0",1,1,1,0,0,0,1,600,0,0],
      ["09:15","k3f9a",4,2,6,1,2,0,1,900,0,0],
      ["09:30","k3f9a",0,0,0,0,0,1,1,0,0,900],
      ["09:30","k81c0",0,0,0,0,1,0,1,300,600,0]
     ]}
    """#

    static func day(_ json: String = fixture) throws -> DayFile {
        try JSONDecoder().decode(DayFile.self, from: Data(json.utf8))
    }

    static func counts(_ change: (inout Counts) -> Void) -> Counts {
        var c = Counts()
        change(&c)
        return c
    }

    @Test func fixtureFoldsToAnExactVillage() throws {
        let v = VillageSim.fold(day: try Self.day(), lifetime: Lifetime())
        #expect(v.width == 504)
        #expect(v.districts == [
            District(clan: "k3f9a", hamlet: "Mossbury", hue: 27, x: 176, fireX: 156, level: .tent),
            District(clan: "k81c0", hamlet: "Pebblewick", hue: 174, x: 330, fireX: 310, level: .tent),
        ])
        #expect(v.buildings == [Building(civic: .well, x: 150)])
        #expect(v.sites == [Site(blueprint: .home(clan: "k3f9a", level: .hut), x: 176, progress: 725.0 / 4400)])
        #expect(v.lamps == [Lamp(x: 162, clan: "k3f9a"), Lamp(x: 189, clan: "k3f9a"), Lamp(x: 316, clan: "k81c0")])
        #expect(v.farms == [Farm(x: 80, growth: 100.0 / 600)])
        #expect(v.stock == Stock())
        #expect(v.next == NextBuild(blueprint: .civic(.windmill), cost: Stock(timber: 8, stone: 8, grain: 18), labour: 84, gate: "5 commits today"))
        #expect(v.totals.commits == 4)
        #expect(v.events == [
            VillageEvent(minute: 540, kind: .pitched(clan: "k3f9a"), x: 176),
            VillageEvent(minute: 540, kind: .lamp(clan: "k3f9a"), x: 162),
            VillageEvent(minute: 540, kind: .started(.civic(.well)), x: 150),
            VillageEvent(minute: 540, kind: .finished(.home(clan: "k3f9a", level: .tent)), x: 176),
            VillageEvent(minute: 555, kind: .lamp(clan: "k3f9a"), x: 189),
            VillageEvent(minute: 555, kind: .finished(.civic(.well)), x: 150),
            VillageEvent(minute: 570, kind: .pitched(clan: "k81c0"), x: 330),
            VillageEvent(minute: 570, kind: .farm, x: 80),
            VillageEvent(minute: 570, kind: .lamp(clan: "k81c0"), x: 316),
            VillageEvent(minute: 570, kind: .started(.home(clan: "k3f9a", level: .hut)), x: 176),
            VillageEvent(minute: 570, kind: .finished(.home(clan: "k81c0", level: .tent)), x: 330),
        ])
    }

    @Test func foldingPartWayStopsAtThatSlot() throws {
        let v = VillageSim.fold(day: try Self.day(), lifetime: Lifetime(), through: 9 * 60 + 15)
        #expect(v.buildings == [Building(civic: .well, x: 150)])
        #expect(v.sites.isEmpty)
        #expect(v.lamps.count == 2)
        #expect(v.farms.isEmpty)
        let empty = VillageSim.fold(day: try Self.day(), lifetime: Lifetime(), through: 8 * 60)
        #expect(empty.districts.isEmpty && empty.events.isEmpty && empty.totals.isEmpty)
        #expect(empty.next == NextBuild(blueprint: .civic(.well), cost: Stock(timber: 2, stone: 4), labour: 24, gate: nil))
    }

    @Test func foldIsDeterministicAndNeverUnbuilds() {
        for busy in SampleDays.Busy.allCases {
            let day = SampleDays.make(busy, seed: 3, day: "2026-12-03")
            #expect(day == SampleDays.make(busy, seed: 3, day: "2026-12-03"))
            let whole = VillageSim.fold(day: day, lifetime: Lifetime())
            #expect(whole == VillageSim.fold(day: day, lifetime: Lifetime()))

            var last = VillageSim.fold(day: day, lifetime: Lifetime(), through: 0)
            for through in stride(from: 15, through: 24 * 60, by: 15) {
                let v = VillageSim.fold(day: day, lifetime: Lifetime(), through: through)
                #expect(Array(v.events.prefix(last.events.count)) == last.events)
                #expect(Array(v.buildings.prefix(last.buildings.count)) == last.buildings)
                #expect(Array(v.lamps.prefix(last.lamps.count)) == last.lamps)
                #expect(v.farms.count >= last.farms.count)
                #expect(v.districts.count >= last.districts.count)
                for (now, before) in zip(v.districts, last.districts) {
                    #expect(now.clan == before.clan && now.x == before.x && now.level >= before.level)
                }
                last = v
            }
            #expect(last == whole)
        }
    }

    @Test func districtsKeepTheirSpotsInOrderOfArrival() {
        var day = DayFile(day: "2026-12-04", tz: "+00:00", seed: 1)
        let work = Self.counts { $0.workSec = 900; $0.agents = 1 }
        day.buckets = [
            Bucket(minute: 600, clan: "kzzzz", counts: work),
            Bucket(minute: 615, clan: "kbbbb", counts: work),
            Bucket(minute: 615, clan: "kaaaa", counts: work),
            Bucket(minute: 630, clan: "kcccc", counts: work),
            Bucket(minute: 645, clan: "kdddd", counts: Self.counts { $0.workSec = 900; $0.agents = 1; $0.commits = 1 }),
            Bucket(minute: 645, clan: "kempty", counts: Counts()),
        ]
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.districts.map(\.clan) == ["kzzzz", "kaaaa", "kbbbb", "kcccc"])
        #expect(v.districts.map(\.x) == VillageLayout.plan(seed: 1).homeSpots)
        #expect(v.districts.map(\.hamlet) == ["kzzzz", "kaaaa", "kbbbb", "kcccc"])
        #expect(v.lamps == [Lamp(x: VillageLayout.roadLamps[0], clan: nil)])
        #expect(v.totals.workSec == 5 * 900)
    }

    @Test func materialsComeFromWorkingTimeTiltedByTheKindOfWork() {
        let spam = Self.counts { $0.edits = 500; $0.cmds = 500; $0.reads = 500; $0.subagents = 40; $0.testsPass = 30; $0.agents = 1; $0.workSec = 900 }
        #expect(VillageSim.materialThirds(spam) == Stock(timber: 7, stone: 7, grain: 7))
        #expect(VillageSim.materialThirds(Self.counts { $0.edits = 500; $0.agents = 1 }) == Stock())
        #expect(VillageSim.materialThirds(Self.counts { $0.workSec = 1800 }) == Stock(timber: 15, stone: 15, grain: 15))
        #expect(VillageSim.materialThirds(Self.counts { $0.cmds = 100; $0.workSec = 1800 }) == Stock(timber: 10, stone: 25, grain: 10))

        var day = DayFile(day: "2026-12-05", tz: "+00:00", seed: 1)
        day.buckets = [Bucket(minute: 600, clan: "k3f9a", counts: spam)]
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.stock.timber + v.stock.stone + v.stock.grain <= 10)
    }

    @Test func onlyRealWorkSettlesAHomeAndWorkingTimeDigsFarms() {
        var day = DayFile(day: "2026-12-07", tz: "+00:00", seed: 0)
        let idle = Self.counts { $0.agents = 1; $0.idleSec = 900 }
        let busy = Self.counts { $0.cmds = 40; $0.agents = 2; $0.workSec = 1800 }
        day.buckets = (0..<4).flatMap { i in ["kaaaa", "kbbbb", "kcccc", "kdddd"].map { Bucket(minute: 240 + i * 15, clan: $0, counts: idle) } }
        day.buckets += [Bucket(minute: 300, clan: "keeee", counts: Self.counts { $0.agents = 1; $0.workSec = 600 })]
        day.buckets += [Bucket(minute: 315, clan: "keeee", counts: Self.counts { $0.agents = 1; $0.workSec = 300 })]
        day.buckets += (0..<6).map { Bucket(minute: 540 + $0 * 15, clan: "kffff", counts: busy) }
        day.buckets += [Bucket(minute: 600, clan: "kgggg", counts: Self.counts { $0.agents = 1; $0.commits = 1 })]
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.districts.map(\.clan) == ["keeee", "kffff", "kgggg"])
        #expect(v.events.first { $0.kind == .pitched(clan: "keeee") }?.minute == 315)
        #expect(v.farms.count == 2)
        #expect(v.events.filter { $0.kind == .farm }.map(\.minute) == [570, 615])
    }

    @Test func gatesBlockUntilMet() {
        var day = DayFile(day: "2026-12-06", tz: "+00:00", seed: 1)
        let busy = Self.counts { $0.edits = 9; $0.cmds = 9; $0.reads = 9; $0.agents = 3; $0.workSec = 2700 }
        day.buckets = (0..<20).map { Bucket(minute: 540 + $0 * 15, clan: "k3f9a", counts: busy) }
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.buildings.map(\.civic) == [.well, .bakery])
        #expect(v.districts.map(\.level) == [.tent])
        #expect(v.next?.blueprint == .civic(.windmill))
        #expect(v.next?.gate == "5 commits today")

        var life = Lifetime()
        life.counts = Self.counts { $0.commits = 20; $0.testsPass = 20; $0.waits = 20 }
        life.clans["k3f9a"] = Self.counts { $0.commits = 20 }
        let earlier = VillageSim.fold(day: day, lifetime: life)
        #expect(earlier.next?.gate == "5 commits today")
        #expect(earlier.districts.map(\.level) == [.tent])
        for i in [2, 4, 6, 8, 10] { day.buckets[i].counts.commits = 1 }
        let opened = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(opened.buildings.map(\.civic) == [.well, .bakery, .windmill])
        #expect(opened.districts.map(\.level) == [.cottage])
        #expect(opened.events.contains(VillageEvent(minute: 690, kind: .started(.civic(.windmill)), x: VillageLayout.plan(seed: 1).civicX(.windmill))))

        #expect(VillageSim.gate(.home(clan: "k3f9a", level: .hut), VillageSim.Progress()) == "2 commits in this repo today")
        #expect(VillageSim.gate(.home(clan: "k3f9a", level: .cottage), VillageSim.Progress()) == "4 commits in this repo today")
        #expect(VillageSim.gate(.home(clan: "k3f9a", level: .house), VillageSim.Progress()) == "15 commits in this repo today")
        #expect(VillageSim.gate(.civic(.bell), VillageSim.Progress()) == "5 waits answered today")
        #expect(VillageSim.gate(.civic(.bell), VillageSim.Progress(counts: Self.counts { $0.waits = 50 })) == "5 waits answered today")
        #expect(VillageSim.gate(.civic(.library), VillageSim.Progress(counts: Self.counts { $0.commits = 25 })) == nil)
        #expect(VillageSim.gate(.civic(.bakery), VillageSim.Progress(farms: 2)) == nil)
    }

    @Test func aLandmarkFinishedTodayStandsForGood() {
        var life = Lifetime()
        life.days = 12
        life.counts.commits = 30
        life.project = .library
        life.fund = VillageSim.cost(.civic(.library)).stock - Stock(timber: 1, stone: 1, grain: 1)

        let quiet = DayFile(day: "2026-12-07", tz: "+00:00", seed: 1)
        let waiting = VillageSim.fold(day: quiet, lifetime: life)
        #expect(waiting.buildings.isEmpty)
        #expect(waiting.sites.map(\.blueprint) == [.civic(.library)])
        #expect(waiting.project == .library)

        let day = SampleDays.make(.medium, seed: 4, day: "2026-12-08")
        let v = VillageSim.fold(day: day, lifetime: life)
        #expect(v.buildings.contains(Building(civic: .library, x: 232)))
        #expect(v.events.contains { $0.kind == .finished(.civic(.library)) })
        #expect(v.project == nil)

        let next = life.adding(day, village: v)
        #expect(next.landmarks == [.library])
        #expect(next.days == 13)
        #expect(next.counts.commits == 30 + day.totals.commits)
        #expect(next.clans["k3f9a"] == day.totals(clan: "k3f9a"))

        let tomorrow = VillageSim.fold(day: quiet, lifetime: next)
        #expect(tomorrow.buildings == [Building(civic: .library, x: 232)])
        #expect(tomorrow.districts.isEmpty && tomorrow.lamps.isEmpty && tomorrow.stock == Stock())
        #expect(next.adding(quiet, village: tomorrow).days == 13)
    }

    @Test func landmarksTakeASliceOfEveryMaterial() {
        var life = Lifetime()
        life.counts.commits = 25
        var day = DayFile(day: "2026-12-09", tz: "+00:00", seed: 1)
        let work = Self.counts { $0.edits = 9; $0.cmds = 9; $0.reads = 9; $0.agents = 3; $0.workSec = 2700 }
        day.buckets = (0..<8).map { Bucket(minute: 540 + $0 * 15, clan: "k3f9a", counts: work) }
        let v = VillageSim.fold(day: day, lifetime: life)
        #expect(v.project == .library)
        #expect(v.fund == Stock(timber: 9, stone: 9, grain: 10))
        #expect(v.events.first { $0.kind == .started(.civic(.library)) }?.minute == 540)
        #expect(v.sites.last == Site(blueprint: .civic(.library), x: 232, progress: 28.0 / 660))
    }

    @Test func eachDaySeedArrangesTheVillage() {
        let classic = VillageLayout.plan(seed: 0)
        #expect(classic.homeSpots == VillageLayout.homeSpots && classic.moved.isEmpty)
        #expect(classic.civicX(.windmill) == VillageLayout.civic(.windmill).x)
        let plans = (1...400 as ClosedRange<UInt32>).map(VillageLayout.plan)
        #expect(plans == (1...400 as ClosedRange<UInt32>).map(VillageLayout.plan))
        #expect(plans.allSatisfy { $0.homeSpots.sorted() == VillageLayout.homeSpots.sorted() })
        #expect(Set(plans.map(\.homeSpots)).count == 24)
        #expect(Set(plans.map(\.moved)).count == 16)
        for civic in VillageLayout.alternatives.keys {
            #expect((150...250).contains(plans.filter { $0.moved.contains(civic) }.count), "\(civic)")
        }
        #expect(plans.allSatisfy { $0.civicX(.library) == VillageLayout.civic(.library).x && $0.civicX(.well) == VillageLayout.civic(.well).x })

        let seed = plans.indices.first { plans[$0].moved.contains(.windmill) && plans[$0].homeSpots.first != VillageLayout.homeSpots[0] }!
        var day = DayFile(day: "2026-12-10", tz: "+00:00", seed: UInt32(seed + 1))
        day.buckets = (0..<12).map { i in Bucket(minute: 540 + i * 15, clan: "k3f9a", counts: Self.counts {
            $0.edits = 9; $0.cmds = 9; $0.reads = 9; $0.agents = 3; $0.workSec = 2700; $0.commits = 1 }) }
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.districts.first?.x == plans[seed].homeSpots[0])
        #expect(v.buildings.contains(Building(civic: .windmill, x: VillageLayout.alternatives[.windmill]!)))
    }

    @Test func lampsComeWithTheFirstCommitThenEverySecond() {
        var day = DayFile(day: "2026-12-11", tz: "+00:00", seed: 0)
        let work = Self.counts { $0.workSec = 900; $0.agents = 1; $0.commits = 1 }
        day.buckets = (0..<6).map { Bucket(minute: 540 + $0 * 15, clan: "k3f9a", counts: work) }
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.events.filter { if case .lamp = $0.kind { true } else { false } }.map(\.minute) == [540, 570, 600])
        day.buckets += (0..<40).map { Bucket(minute: 630 + $0 * 15, clan: "k81c0", counts: work) }
        #expect(VillageSim.fold(day: day, lifetime: Lifetime()).lamps.count == VillageLayout.maxLamps)
    }

    @Test func theDaysWorkPicksTheNextCivicBuilding() {
        func day(_ change: (inout Counts) -> Void) -> DayFile {
            var day = DayFile(day: "2026-12-12", tz: "+00:00", seed: 0)
            let base = Self.counts { $0.edits = 9; $0.cmds = 9; $0.reads = 9; $0.agents = 3; $0.workSec = 2700 }
            var first = base, lean = base
            first.commits = 5; first.testsPass = 3; first.waits = 5
            change(&lean)
            day.buckets = [Bucket(minute: 540, clan: "k3f9a", counts: first)]
                + (1..<8).map { Bucket(minute: 540 + $0 * 15, clan: "k3f9a", counts: lean) }
            return day
        }
        func firstCivic(_ d: DayFile) -> Civic? {
            VillageSim.fold(day: d, lifetime: Lifetime()).events.compactMap {
                if case .started(.civic(let c)) = $0.kind, c != .well { c } else { nil }
            }.first
        }
        #expect(firstCivic(day { _ in }) == .windmill)
        #expect(firstCivic(day { $0.testsPass = 4 }) == .workshop)
        #expect(firstCivic(day { $0.waits = 4 }) == .bell)
        #expect(VillageSim.favour(.bakery, Counts(), farms: 4) == 1000)
        #expect(VillageSim.favour(.well, Self.counts { $0.commits = 9 }, farms: 0) == 0)
    }

    @Test func aBusyRepoBuildsItsCottageWithoutWaitingForEveryHut() {
        var day = DayFile(day: "2026-12-13", tz: "+00:00", seed: 0)
        let work = Self.counts { $0.edits = 9; $0.cmds = 9; $0.reads = 9; $0.agents = 3; $0.workSec = 2700 }
        var busy = work
        busy.commits = 1
        day.buckets = (0..<12).flatMap { i in
            [Bucket(minute: 540 + i * 15, clan: "k3f9a", counts: busy), Bucket(minute: 540 + i * 15, clan: "k81c0", counts: work)]
        }
        let v = VillageSim.fold(day: day, lifetime: Lifetime())
        #expect(v.districts.map(\.level) == [.cottage, .tent])
    }

    @Test func statsFoldFreshAndSteadyDays() {
        let fresh = VillageStats.tallies(.typical, seeds: 3)
        #expect(fresh.tallies.count == VillageStats.marks.count + 1 && fresh.tallies.allSatisfy { $0.seeds == 3 } && fresh.landmarks.isEmpty)
        let steady = VillageStats.tallies(.medium, seeds: 10, warm: 15)
        #expect(steady.landmarks[.library] != nil)
        #expect(VillageCLI.run(["stats", "low", "2", "--warm", "1"]).text.contains("landmarks:"))
        #expect(VillageCLI.run(["stats", "low", "--warm"]).status == 2)
        #expect(VillageCLI.run(["stats", "busy"]).status == 2)
    }

    @Test func layoutKeepsDistrictsClearOfEverythingElse() {
        let spots = Civic.allCases.map { ($0, VillageLayout.civic($0)) }
            + VillageLayout.alternatives.map { civic, x in (civic, VillageLayout.Box(x: x, w: VillageLayout.civic(civic).w, h: 0)) }
        let civics = spots.map(\.1)
        let stream = VillageLayout.Box(x: (VillageLayout.stream.lowerBound + VillageLayout.stream.upperBound) / 2,
                                       w: VillageLayout.stream.count, h: 0)
        let store = VillageLayout.Box(x: VillageLayout.storeX + 7, w: 26, h: 0)
        let farms = VillageLayout.farmSpots.map { VillageLayout.Box(x: $0 + VillageLayout.farmWidth / 2, w: VillageLayout.farmWidth, h: 0) }
        let fixed = civics + [stream, store] + farms
        func lamp(_ x: Int) -> VillageLayout.Box { VillageLayout.Box(x: x, w: VillageLayout.lampWidth, h: 0) }

        var lamps = VillageLayout.roadLamps.map(lamp)
        var homes: [VillageLayout.Box] = []
        for x in VillageLayout.homeSpots {
            let home = VillageLayout.home(.house, x: x)
            let fire = VillageLayout.fire(home: x)
            homes += [home, fire]
            lamps += VillageLayout.districtLamps.map { lamp(x + $0) }
        }
        for box in homes + lamps {
            #expect(box.left >= 0 && box.right < VillageLayout.width)
            #expect(!fixed.contains { $0.overlaps(box) }, "\(box) overlaps a building")
        }
        for (i, a) in (homes + lamps).enumerated() {
            for b in (homes + lamps).dropFirst(i + 1) { #expect(!a.overlaps(b), "\(a) overlaps \(b)") }
        }
        for (i, a) in spots.enumerated() {
            for b in spots.dropFirst(i + 1) where a.0 != b.0 { #expect(!a.1.overlaps(b.1), "\(a) overlaps \(b)") }
        }
        let homeLamps = VillageLayout.homeSpots.flatMap { x in VillageLayout.districtLamps.map { x + $0 } }
        for road in VillageLayout.roadLamps {
            #expect(homeLamps.allSatisfy { abs($0 - road) >= 8 }, "road lamp \(road) stands too close to a home's lamp")
        }
        for (civic, x) in VillageLayout.alternatives {
            let span = VillageArt.span(civic)
            #expect(x + span.left >= 0 && x + span.right < VillageArt.seaX(Village(width: VillageLayout.width, day: "")), "\(civic)")
            #expect(!civic.isLandmark)
        }
    }

    @Test func sampleDaysHitTheTuningRanges() {
        func builds(_ v: Village) -> Int {
            v.buildings.filter { !$0.civic.isLandmark }.count + v.districts.map { max(0, $0.level.rawValue - 1) }.reduce(0, +)
        }
        for seed: UInt32 in 1...4 {
            let medium = VillageSim.fold(day: SampleDays.make(.medium, seed: seed, day: "2026-12-1\(seed)"), lifetime: Lifetime())
            #expect((7...10).contains(builds(medium)), "medium \(seed): \(builds(medium))")
            #expect(medium.districts.count == 3)
            #expect(medium.lamps.count >= 6)
            #expect(medium.farms.count >= 3)
            #expect(medium.events.contains { $0.kind == .harvest })

            let high = VillageSim.fold(day: SampleDays.make(.high, seed: seed, day: "2026-12-1\(seed)"), lifetime: Lifetime())
            #expect((12...16).contains(builds(high)), "high \(seed): \(builds(high))")
            #expect(high.districts.count == 4)
            #expect(high.districts.allSatisfy { $0.level >= .hut })
            #expect(high.stock.total > 100)

            let typical = VillageSim.fold(day: SampleDays.make(.typical, seed: seed, day: "2026-12-1\(seed)"), lifetime: Lifetime())
            #expect((6...10).contains(builds(typical)), "typical \(seed): \(builds(typical))")
            #expect(typical.districts.filter { $0.level >= .hut }.count >= 2)

            let low = VillageSim.fold(day: SampleDays.make(.low, seed: seed, day: "2026-12-1\(seed)"), lifetime: Lifetime())
            #expect(low.districts.count == 1)
            #expect(builds(low) <= 2)

            let weekend = VillageSim.fold(day: SampleDays.make(.weekend, seed: seed, day: "2026-12-1\(seed)"), lifetime: Lifetime())
            #expect(weekend.districts.count <= 1 && builds(weekend) <= 1)
        }
        let lows = (1...5 as ClosedRange<UInt32>).map { VillageSim.fold(day: SampleDays.make(.low, seed: $0, day: "2026-12-2\($0)"), lifetime: Lifetime()) }
        #expect(lows.filter { $0.buildings.map(\.civic) == [.well] }.count >= 3)
    }

    @Test func firstLandmarkTakesWeeksOfMediumDays() {
        var life = Lifetime()
        var libraryDay: Int?
        for n in 0..<42 where libraryDay == nil {
            let day = SampleDays.make(n % 7 >= 5 ? .weekend : .medium, seed: 900 + UInt32(n), day: "day-\(n)")
            let v = VillageSim.fold(day: day, lifetime: life)
            if v.buildings.contains(where: { $0.civic == .library }) { libraryDay = n + 1 }
            life = life.adding(day, village: v)
        }
        #expect((20...32).contains(libraryDay ?? 0), "library on day \(String(describing: libraryDay))")
    }
}
