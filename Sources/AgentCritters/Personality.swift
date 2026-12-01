import AppKit

enum Hat: CaseIterable {
    case none, topHat, partyHat, crown, cap, beanie, bow
}

enum Quirk: CaseIterable {
    case steady, shy, wanderer, sightseer, hopper, zoomer
}

/// A critter's look and walk, fixed by its agent ID so it stays the same across restarts.
struct Personality {
    let color: NSColor
    let hatColor: NSColor
    let hat: Hat
    let quirk: Quirk
    let speed: CGFloat
    let critter: Critter
    /// In [0, 1), from its own seed so it doesn't move when the critter list changes.
    let randomSize: Double

    static let colors: [UInt32] = [
        0xE5533D, 0xF28C28, 0xF2C12E, 0x8BC34A, 0x26A69A, 0x42A5F5,
        0x5C6BC0, 0xAB47BC, 0xEC407A, 0xD97757, 0x66D9A8, 0xA1887F,
    ]

    init(id: String, critters: [Critter] = Critter.crabs) {
        var rng = SeededRandom(seed: id)
        let colorIndex = Int.random(in: 0..<Self.colors.count, using: &rng)
        var hatIndex = Int.random(in: 0..<Self.colors.count - 1, using: &rng)
        if hatIndex >= colorIndex { hatIndex += 1 }
        color = NSColor(hex: Self.colors[colorIndex])
        hatColor = NSColor(hex: Self.colors[hatIndex])
        hat = Hat.allCases.randomElement(using: &rng)!
        quirk = Quirk.allCases.randomElement(using: &rng)!
        speed = CGFloat.random(in: 0.7...1.4, using: &rng)
        critter = critters.randomElement(using: &rng) ?? Critter.all[0]
        var sizeRng = SeededRandom(seed: "size:" + id)
        randomSize = Double.random(in: 0..<1, using: &sizeRng)
    }

    var turnRange: ClosedRange<Double> {
        switch quirk {
        case .shy: return 1.5...5
        case .wanderer: return 15...40
        default: return 5...15
        }
    }
}

/// FNV-1a seeded SplitMix64, because Swift's own hashing changes every launch.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: String) {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in seed.utf8 {
            h = (h ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        state = h
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
