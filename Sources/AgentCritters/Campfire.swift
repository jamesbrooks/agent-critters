import AppKit

/// Resting critters of one clan gather round its campfire, each toasting a marshmallow that browns as the wait grows.
enum Campfire {
    /// Spots round the fire, in village pixels from its centre.
    static let spots = [-10, 10, -19, 19]

    static func isResting(_ state: AgentState) -> Bool {
        switch state {
        case .done, .blocked: return true
        default: return false
        }
    }

    /// Which critters sit at which spot: only clans with two or more resting critters light a fire.
    static func seats(_ agents: [Agent]) -> [String: Int] {
        var byClan: [String: [String]] = [:]
        for agent in agents where isResting(agent.state) {
            guard let clan = agent.signals?.clan else { continue }
            byClan[clan, default: []].append(agent.id)
        }
        var seats: [String: Int] = [:]
        for ids in byClan.values where ids.count >= 2 {
            for (i, id) in ids.sorted().prefix(spots.count).enumerated() { seats[id] = i }
        }
        return seats
    }

    static func burning(_ agents: [Agent]) -> Set<String> {
        let seated = seats(agents)
        return Set(agents.filter { seated[$0.id] != nil }.compactMap { $0.signals?.clan })
    }

    /// The marshmallow's colour after this many minutes of waiting; past 26 minutes it catches fire.
    static func toast(minutes: Double) -> UInt32 {
        switch minutes {
        case ..<4: return 0xFBF6EE
        case ..<10: return 0xF3D18A
        case ..<18: return 0xC98A3E
        case ..<26: return 0x6B3B1D
        default: return 0x2A1A12
        }
    }

    static func onFire(minutes: Double) -> Bool { minutes >= 26 }

    @MainActor private static var images: [String: CGImage] = [:]

    /// The stick held up and out towards the fire, 6 wide and 8 tall.
    @MainActor static func stick(minutes: Double, flame: Int, left: Bool) -> CGImage {
        let colour = toast(minutes: minutes)
        let burning = onFire(minutes: minutes)
        let key = "\(colour)|\(burning ? flame % 2 : -1)|\(left)"
        if let hit = images[key] { return hit }
        var g = Extras.Grid(width: 6, height: 8)
        for i in 0..<4 { g.rect(i, 7 - i, 1, 1, "N") }
        g.rect(4, 2, 2, 2, "M")
        if burning {
            g.rect(flame % 2 == 0 ? 5 : 4, 1, 1, 1, "O")
            g.rect(4, 0, 1, 1, flame % 2 == 0 ? "Y" : "O")
        }
        let image = Sprites.render(left ? g.rows.map { String($0.reversed()) } : g.rows, palette: ["N": NSColor(hex: 0x8A5A2B), "M": NSColor(hex: colour),
                                                     "O": NSColor(hex: 0xFF8A3D), "Y": NSColor(hex: 0xFFD34D)])
        images[key] = image
        return image
    }
}
