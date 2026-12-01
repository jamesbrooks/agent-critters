import CoreGraphics

enum Interaction: String, CaseIterable {
    case scuffle, wave, leapfrog, dance

    var duration: Double {
        switch self {
        case .scuffle: return 2.8
        case .wave: return 1.2
        case .leapfrog: return 0.8
        case .dance: return 2.0
        }
    }

    static let pairs: [Interaction] = [.scuffle, .wave, .leapfrog]
}

/// Where a critter is along the strip and how it's walking.
struct Walker {
    var x: CGFloat
    var width: CGFloat
    var dir: CGFloat
    var speed: CGFloat

    var centre: CGFloat { x + width / 2 }

    /// Two walkers heading for each other whose centres are within half their widths plus 4pt.
    static func canMeet(_ a: Walker, _ b: Walker) -> Bool {
        guard a.speed > 0, b.speed > 0 else { return false }
        let (left, right) = a.centre <= b.centre ? (a, b) : (b, a)
        return left.dir > 0 && right.dir < 0 && right.centre - left.centre < (a.width + b.width) / 2 + 4
    }

    /// How far a jumper must travel to land just past the other critter, in its own direction.
    static func leapDistance(jumper: Walker, over other: Walker) -> CGFloat {
        let target = jumper.dir > 0 ? other.x + other.width + 2 : other.x - jumper.width - 2
        return target - jumper.x
    }
}

/// Lets one interaction start per strip per interval, none in the first 10s, and a dance after a quiet interval.
struct Director {
    static let warmUp = 10.0
    let launch: Double
    var interval: Double
    private(set) var last = -Double.infinity
    private(set) var nextDance: Double

    init(launch: Double, interval: Double) {
        self.launch = launch
        self.interval = interval
        nextDance = launch + Self.warmUp + interval
    }

    func canStart(at now: Double) -> Bool {
        now - launch >= Self.warmUp && now - last >= interval
    }

    func danceDue(at now: Double) -> Bool {
        canStart(at: now) && now >= nextDance
    }

    mutating func started(at now: Double) {
        last = now
        nextDance = now + 2 * interval
    }

    mutating func noDance(at now: Double) {
        nextDance = now + interval
    }
}

/// One critter's offsets at a moment in an interaction. `dx` moves it along the strip from where it started.
struct Beat: Equatable {
    var dx: CGFloat = 0
    var lift: CGFloat = 0
    var squashY: CGFloat = 1
    var raised = false
    var hidden = false
}

enum Choreography {
    static let cloud = 0.2..<1.4
    static let knock = 1.4..<1.75
    static let dizzy = 1.6..<2.8
    static let knockDistance: CGFloat = 24
    static let knockHeight: CGFloat = 12

    /// The loser is pushed away by `away` (+1 or -1) once the cloud clears.
    static func scuffle(at t: Double, loser: Bool, away: CGFloat, size: CGFloat = 1) -> Beat {
        var beat = Beat(hidden: cloud.contains(t))
        guard loser, t >= knock.lowerBound else { return beat }
        let k = CGFloat(min((t - knock.lowerBound) / (knock.upperBound - knock.lowerBound), 1))
        beat.dx = away * knockDistance * size * k
        beat.lift = 4 * knockHeight * size * k * (1 - k)
        beat.raised = k < 1
        return beat
    }

    static func wave(at t: Double) -> Beat {
        Beat(raised: t >= 0.15 && t < 0.75 && Int((t - 0.15) / 0.15) % 2 == 0)
    }

    /// The heart's rise and alpha, or nil when it isn't showing.
    static func heart(at t: Double) -> (rise: CGFloat, alpha: CGFloat)? {
        guard t >= 0.2 && t < 1.2 else { return nil }
        let k = CGFloat(t - 0.2)
        return (16 * k, min(1, 2 * (1 - k)))
    }

    /// An arc `peak` high covering `distance` over the whole leapfrog.
    static func leap(at t: Double, distance: CGFloat, peak: CGFloat) -> Beat {
        let k = CGFloat(min(max(t / Interaction.leapfrog.duration, 0), 1))
        return Beat(dx: distance * k, lift: 4 * peak * k * (1 - k), raised: k < 1)
    }

    static func duck(at t: Double) -> Beat {
        let k = min(max(t / Interaction.leapfrog.duration, 0), 1)
        return Beat(squashY: 1 - 0.2 * CGFloat(min(1, sin(.pi * k) * 1.6)))
    }

    private static let danceSpots: [CGFloat] = [0, -5, 5, -5, 0]

    /// Four hops side to side, flipping its arms each hop; `size` scales the hops.
    static func dance(at t: Double, size: CGFloat = 1) -> Beat {
        let hop = 0.5
        let i = min(Int(max(t, 0) / hop), 3)
        let k = CGFloat(min(max((t - Double(i) * hop) / hop, 0), 1))
        let dx = danceSpots[i] + (danceSpots[i + 1] - danceSpots[i]) * k
        return Beat(dx: dx * size, lift: sin(.pi * k) * 8 * size, raised: i % 2 == 0)
    }

    /// The two floating notes: sideways drift, rise and alpha.
    static func notes(at t: Double) -> [(dx: CGFloat, rise: CGFloat, alpha: CGFloat)] {
        [0.2, 0.9].enumerated().compactMap { i, start in
            let k = CGFloat((t - start) / 1.1)
            guard k >= 0 && k < 1 else { return nil }
            return ((i == 0 ? -1 : 1) * (4 + 6 * k), 20 * k, 1 - k * k)
        }
    }
}
