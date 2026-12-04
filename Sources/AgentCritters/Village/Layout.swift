import Foundation

/// Where everything stands in the village world, in art pixels from its left edge. Shared by the sim, the renderer and the orchestrator.
enum VillageLayout {
    /// A thing on the ground: `x` is its centre, `w` and `h` its size.
    struct Box: Equatable, Sendable {
        var x: Int
        var w: Int
        var h: Int

        var left: Int { x - w / 2 }
        var right: Int { left + w - 1 }

        func overlaps(_ other: Box) -> Bool { left <= other.right && other.left <= right }
    }

    static let width = 504

    /// District home spots, handed out in the order clans first appear so homes never move during a day. Each day shuffles them.
    static let homeSpots = [176, 330, 40, 262]
    static var maxDistricts: Int { homeSpots.count }
    static let fireOffset = -20
    static let fireWidth = 3

    static func home(_ level: HomeLevel, x: Int) -> Box {
        switch level {
        case .none: Box(x: x, w: 0, h: 0)
        case .tent: Box(x: x, w: 13, h: 10)
        case .hut: Box(x: x, w: 15, h: 15)
        case .cottage: Box(x: x, w: 19, h: 19)
        case .house: Box(x: x, w: 21, h: 25)
        }
    }

    static func fire(home x: Int) -> Box { Box(x: x + fireOffset, w: fireWidth, h: 4) }

    static func civic(_ civic: Civic) -> Box {
        switch civic {
        case .well: Box(x: 150, w: 7, h: 10)
        case .windmill: Box(x: 66, w: 22, h: 28)
        case .workshop: Box(x: 214, w: 21, h: 15)
        case .bell: Box(x: 292, w: 9, h: 24)
        case .bakery: Box(x: 362, w: 17, h: 17)
        case .library: Box(x: 232, w: 15, h: 18)
        case .bridge: Box(x: 411, w: 32, h: 8)
        case .dock: Box(x: 462, w: 18, h: 10)
        case .lighthouse: Box(x: 490, w: 11, h: 34)
        }
    }

    /// The one other spot each daily civic building may take; the day's seed picks which.
    static let alternatives: [Civic: Int] = [.windmill: 440, .workshop: 382, .bell: 198, .bakery: 9]

    /// One day's arrangement: which home spot each district gets, in order of arrival, and which spot each civic building takes.
    struct Plan: Equatable, Sendable {
        var homeSpots: [Int]
        var moved: Set<Civic>

        func civicX(_ civic: Civic) -> Int {
            moved.contains(civic) ? alternatives[civic] ?? VillageLayout.civic(civic).x : VillageLayout.civic(civic).x
        }
    }

    /// The day's arrangement from its seed. Seed 0, from day files older than this, gives the fixed layout.
    static func plan(seed: UInt32) -> Plan {
        var r = seed
        r ^= r >> 16; r = r &* 0x7feb_352d
        r ^= r >> 15; r = r &* 0x846c_a68b
        r ^= r >> 16
        var pool = homeSpots, spots: [Int] = []
        var k = Int(r % 24)
        while !pool.isEmpty {
            spots.append(pool.remove(at: k % pool.count))
            k /= pool.count + 1
        }
        let bits = Int(r / 24)
        let moved = [Civic.windmill, .workshop, .bell, .bakery].enumerated().filter { bits >> $0.offset & 1 == 1 }.map(\.element)
        return Plan(homeSpots: spots, moved: Set(moved))
    }

    /// Lamp posts around a home, as offsets from its centre, in the order they're lit.
    static let districtLamps = [-14, 13, -17]
    static var lampsPerDistrict: Int { districtLamps.count }
    /// Lamp posts along the main road, in the order they're lit.
    static let roadLamps = [192, 348, 78, 282, 302]
    static let maxLamps = 8
    static let lampWidth = 3

    /// Farm plots, left edges, in the order they're dug.
    static let farmSpots = [80, 90, 100, 110]
    static let farmWidth = 9
    static var maxFarms: Int { farmSpots.count }

    /// The store pile's anchor; it's drawn from 6 px left of here to about 20 px right.
    static let storeX = 126
    /// The stream's left and right banks; the bridge spans it.
    static let stream = 398...424
    /// Open sea starts here and runs to the right edge.
    static let seaX = 468
}
