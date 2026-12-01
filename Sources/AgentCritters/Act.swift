import AppKit

/// An interaction in progress between one or two critters.
final class Act {
    let kind: Interaction
    let avatars: [Avatar]
    let starts: [CGFloat]
    var t = 0.0
    var lead: Int
    var distance: CGFloat = 0

    init(_ kind: Interaction, _ avatars: [Avatar]) {
        self.kind = kind
        self.avatars = avatars
        starts = avatars.map(\.x)
        lead = Int.random(in: 0..<avatars.count)
        if kind == .leapfrog, avatars.count == 2 {
            if avatars[0].speed != avatars[1].speed { lead = avatars[0].speed > avatars[1].speed ? 0 : 1 }
            distance = Walker.leapDistance(jumper: avatars[lead].walker, over: avatars[1 - lead].walker)
        }
    }

    var done: Bool { t >= kind.duration }

    func beat(_ i: Int) -> Beat {
        switch kind {
        case .scuffle:
            let away: CGFloat = avatars[i].x < avatars[1 - i].x ? -1 : 1
            return Choreography.scuffle(at: t, loser: i == lead, away: away, size: avatars[i].size)
        case .wave: return Choreography.wave(at: t)
        case .leapfrog:
            let other = avatars[1 - lead]
            return i == lead ? Choreography.leap(at: t, distance: distance, peak: other.height * 1.2) : Choreography.duck(at: t)
        case .dance: return Choreography.dance(at: t, size: avatars[i].size)
        }
    }
}
