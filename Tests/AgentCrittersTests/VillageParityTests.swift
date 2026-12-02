import Foundation
import Testing
@testable import AgentCritters

/// The website's JS port (docs/village/sim.js) must fold the same villages; both sides print this summary and check docs/village/parity.txt.
@Suite struct VillageParityTests {
    static let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("docs/village/parity.txt")

    static func fnv32(_ text: String) -> String {
        var h: UInt32 = 0x811C_9DC5
        for byte in text.utf8 { h = (h ^ UInt32(byte)) &* 0x0100_0193 }
        return String(format: "%08x", h)
    }

    static func key(_ b: Blueprint) -> String {
        switch b {
        case .civic(let civic): civic.rawValue
        case .home(let clan, let level): "\(clan).\(level.rawValue)"
        }
    }

    static func code(_ kind: VillageEvent.Kind) -> String {
        switch kind {
        case .pitched(let clan): "p:\(clan)"
        case .started(let b): "s:\(key(b))"
        case .finished(let b): "f:\(key(b))"
        case .lamp(let clan): "l:\(clan ?? "-")"
        case .fix(let clan): "fix:\(clan)"
        case .farm: "farm"
        case .harvest: "harvest"
        }
    }

    static func q(_ x: Double) -> Int { Int((x * 10000).rounded()) }
    static func st(_ s: Stock) -> String { "\(s.timber)/\(s.stone)/\(s.grain)" }

    static func summary(_ label: String, _ day: DayFile, _ v: Village) -> String {
        let rows = day.sorted.map { b in "\(b.minute) \(b.clan) " + Counts.keys.map { String(b.counts[keyPath: $0]) }.joined(separator: " ") }
        let events = v.events.map { "\($0.minute)\(code($0.kind))@\($0.x)" }.joined(separator: ",")
        let next = v.next.map { "\(key($0.blueprint)) \(st($0.cost)) L\($0.labour) \($0.gate ?? "-")" } ?? "-"
        return [
            label,
            "rows \(day.buckets.count) \(fnv32(rows.joined(separator: "\n")))",
            "d " + v.districts.map { "\($0.clan)@\($0.x):\($0.level.rawValue)" }.joined(separator: " "),
            "b " + v.buildings.map { "\($0.civic.rawValue)@\($0.x)" }.joined(separator: " "),
            "s " + v.sites.map { "\(key($0.blueprint))@\($0.x):\(q($0.progress))" }.joined(separator: " "),
            "l " + v.lamps.map { String($0.x) }.joined(separator: " "),
            "f " + v.farms.map { "\($0.x):\(q($0.growth))" }.joined(separator: " "),
            "stock \(st(v.stock)) fund \(st(v.fund)) \(v.project?.rawValue ?? "-")",
            "next \(next)",
            "e \(v.events.count) \(fnv32(events))",
        ].joined(separator: " | ")
    }

    static func lines() -> String {
        var out: [String] = []
        for busy in SampleDays.Busy.allCases {
            for seed: UInt32 in 1...4 {
                let day = SampleDays.make(busy, seed: seed, day: "2026-12-0\(seed)")
                out.append(summary("\(busy.rawValue) \(seed)", day, VillageSim.fold(day: day, lifetime: Lifetime())))
            }
        }
        for (busy, seed, through) in [(SampleDays.Busy.medium, UInt32(2), 720), (.high, 3, 600)] {
            let day = SampleDays.make(busy, seed: seed, day: "2026-12-0\(seed)")
            out.append(summary("\(busy.rawValue) \(seed) through \(through)", day, VillageSim.fold(day: day, lifetime: Lifetime(), through: through)))
        }
        var life = Lifetime()
        for n in 0..<35 {
            let day = SampleDays.make(n % 7 >= 5 ? .weekend : .medium, seed: 900 + UInt32(n), day: "day-\(n)")
            let v = VillageSim.fold(day: day, lifetime: life)
            out.append(summary("chain \(n)", day, v))
            life = life.adding(day, village: v)
        }
        let landmarks = VillageSim.landmarkOrder.filter { life.landmarks.contains($0) }.map(\.rawValue).joined(separator: " ")
        out.append("lifetime | days \(life.days) | commits \(life.counts.commits) | landmarks \(landmarks) | project \(life.project?.rawValue ?? "-") \(st(life.fund))")
        return out.joined(separator: "\n") + "\n"
    }

    @Test func swiftFoldMatchesTheSiteFixture() throws {
        let expected = try String(contentsOf: Self.fixture, encoding: .utf8)
        let actual = Self.lines()
        for (i, (a, e)) in zip(actual.split(separator: "\n"), expected.split(separator: "\n")).enumerated() {
            #expect(a == e, "line \(i + 1)")
        }
        #expect(actual == expected)
    }
}
