import CoreGraphics

/// A gentle nudge that makes critters a little more likely to walk away from a crowd than into one.
enum Crowding {
    static let reach: CGFloat = 5
    static let earlyTurnRate = 2.0

    /// From -1 (busier behind) to 1 (busier ahead), with nearer critters counting for more.
    static func pressure(_ me: Walker, among others: [Walker]) -> Double {
        let radius = me.width * reach
        var ahead: CGFloat = 0, behind: CGFloat = 0
        for other in others {
            let offset = (other.centre - me.centre) * me.dir
            let weight = 1 - abs(offset) / radius
            guard offset != 0, weight > 0 else { continue }
            if offset > 0 { ahead += weight } else { behind += weight }
        }
        return Double((ahead - behind) / (ahead + behind + 1))
    }

    /// Chance of skipping a scheduled turn because it would head into a busier side.
    static func skipChance(pressure: Double, elbowRoom: Double) -> Double {
        max(0, -pressure) * elbowRoom
    }

    /// Chance of turning early during a step of `dt` seconds because it's walking into a crowd.
    static func earlyTurnChance(pressure: Double, elbowRoom: Double, dt: Double) -> Double {
        max(0, pressure) * elbowRoom * earlyTurnRate * dt
    }

    /// How many random landing spots a newcomer weighs up, keeping the one furthest from everyone.
    static func landingTries(elbowRoom: Double) -> Int {
        1 + Int((elbowRoom * 4).rounded())
    }

    /// The candidate x whose centre is furthest from any other critter's centre.
    static func roomiest(_ candidates: [CGFloat], width: CGFloat, others: [CGFloat]) -> CGFloat? {
        guard !others.isEmpty else { return candidates.first }
        return candidates.max { a, b in
            let gap = { (x: CGFloat) in others.map { abs($0 - (x + width / 2)) }.min()! }
            return gap(a) < gap(b)
        }
    }
}
