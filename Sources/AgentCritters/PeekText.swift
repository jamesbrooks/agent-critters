import Foundation

/// The peek's words, from the village; `name` turns a clan id into what to call it on this screen.
enum PeekText {
    static func building(_ civic: Civic) -> String {
        switch civic {
        case .well: return "Well"
        case .windmill: return "Windmill"
        case .workshop: return "Workshop"
        case .bell: return "Bell tower"
        case .bakery: return "Bakery"
        case .library: return "Library"
        case .bridge: return "Bridge"
        case .dock: return "Harbour"
        case .lighthouse: return "Lighthouse"
        }
    }

    static func home(_ level: HomeLevel) -> String {
        ["", "tent", "hut", "cottage", "house"][level.rawValue]
    }

    static func blueprint(_ b: Blueprint, name: (String) -> String) -> String {
        switch b {
        case .civic(let civic): return building(civic)
        case .home(let clan, let level): return "\(name(clan))'s \(home(level))"
        }
    }

    static func chips(_ v: Village) -> String {
        let plots = v.farms.count
        return "Timber \(v.stock.timber) · Stone \(v.stock.stone) · Grain \(v.stock.grain) · Lamps \(v.lamps.count) · Plots \(plots)"
    }

    static func next(_ v: Village, name: (String) -> String) -> String? {
        guard let next = v.next else { return nil }
        var parts = ["Next: " + blueprint(next.blueprint, name: name)]
        let cost = [(next.cost.timber, "timber"), (next.cost.stone, "stone"), (next.cost.grain, "grain")].filter { $0.0 > 0 }
        parts += cost.map { "\($0.0) \($0.1)" }
        if let gate = next.gate { parts.append("needs " + gate) }
        return parts.joined(separator: " · ")
    }

    static func line(_ e: VillageEvent, name: (String) -> String) -> String {
        let time = String(format: "%02d:%02d", (e.minute / 60) % 24, e.minute % 60)
        let text: String
        switch e.kind {
        case .pitched(let clan): text = "\(name(clan)) pitched a tent"
        case .started(let b): text = "Started building " + blueprint(b, name: name)
        case .finished(let b): text = blueprint(b, name: name) + " finished"
        case .lamp(let clan): text = clan.map { "\(name($0)) committed, so a lamp was lit" } ?? "A commit lit a lamp"
        case .farm: text = "A compaction dug a farm plot"
        case .harvest: text = "A farm plot was harvested"
        case .fix(let clan): text = "\(name(clan)) fixed the failing tests"
        }
        return "\(time)  \(text)"
    }

    /// The newest few events, newest first.
    static func log(_ v: Village, count: Int = 3, name: (String) -> String) -> [String] {
        v.events.suffix(count).reversed().map { line($0, name: name) }
    }
}
