import AppKit

/// An interaction in progress between one or two critters.
final class Act {
    let kind: Interaction
    let crabs: [Crab]
    let starts: [CGFloat]
    var t = 0.0
    var lead: Int
    var distance: CGFloat = 0

    init(_ kind: Interaction, _ crabs: [Crab]) {
        self.kind = kind
        self.crabs = crabs
        starts = crabs.map(\.x)
        lead = Int.random(in: 0..<crabs.count)
        if kind == .leapfrog, crabs.count == 2 {
            if crabs[0].speed != crabs[1].speed { lead = crabs[0].speed > crabs[1].speed ? 0 : 1 }
            distance = Walker.leapDistance(jumper: crabs[lead].walker, over: crabs[1 - lead].walker)
        }
    }

    var done: Bool { t >= kind.duration }

    func beat(_ i: Int) -> Beat {
        switch kind {
        case .scuffle:
            let away: CGFloat = crabs[i].x < crabs[1 - i].x ? -1 : 1
            return Choreography.scuffle(at: t, loser: i == lead, away: away, size: crabs[i].size)
        case .wave: return Choreography.wave(at: t)
        case .leapfrog:
            let other = crabs[1 - lead]
            return i == lead ? Choreography.leap(at: t, distance: distance, peak: other.height * 1.2) : Choreography.duck(at: t)
        case .dance: return Choreography.dance(at: t, size: crabs[i].size)
        }
    }
}
