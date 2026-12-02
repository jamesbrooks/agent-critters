import Foundation

/// Raw counts for one clan in one 15-minute slot. Never derived resources, so the engine can change without migrating data.
struct Counts: Equatable, Sendable {
    var edits = 0
    var reads = 0
    var cmds = 0
    var testsPass = 0
    var testsFail = 0
    var fixes = 0
    var commits = 0
    var compactions = 0
    var subagents = 0
    var waits = 0
    var agents = 0
    var workSec = 0
    var doneSec = 0
    var idleSec = 0
    var blockedSec = 0

    static let names = [
        "edits", "reads", "cmds", "testsPass", "testsFail", "fixes", "commits", "compactions", "subagents",
        "waits", "agents", "workSec", "doneSec", "idleSec", "blockedSec",
    ]
    nonisolated(unsafe) static let keys: [WritableKeyPath<Counts, Int>] = [
        \.edits, \.reads, \.cmds, \.testsPass, \.testsFail, \.fixes, \.commits, \.compactions, \.subagents,
        \.waits, \.agents, \.workSec, \.doneSec, \.idleSec, \.blockedSec,
    ]

    var presentSec: Int { workSec + doneSec + idleSec + blockedSec }

    subscript(name: String) -> Int? {
        get { Self.names.firstIndex(of: name).map { self[keyPath: Self.keys[$0]] } }
        set { if let i = Self.names.firstIndex(of: name), let newValue { self[keyPath: Self.keys[i]] = newValue } }
    }

    static func + (a: Counts, b: Counts) -> Counts {
        var out = a
        for key in keys { out[keyPath: key] += b[keyPath: key] }
        return out
    }

    static func += (a: inout Counts, b: Counts) { a = a + b }

    var isEmpty: Bool { self == Counts() }
}

/// One row of a day file: a clan's counts for the 15 minutes starting at `minute`.
struct Bucket: Equatable, Sendable {
    /// Minutes since midnight at the start of `DayFile.day`; slots after midnight run past 1440, so "25:15" is 01:15 the next morning.
    var minute: Int
    var clan: String
    var counts: Counts

    var slot: String { String(format: "%02d:%02d", minute / 60, minute % 60) }

    static func dayPattern(_ day: String) -> Bool {
        day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }

    static func minute(slot: String) -> Int? {
        let parts = slot.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), (0..<48).contains(h), (0..<60).contains(m) else { return nil }
        return h * 60 + m
    }
}

/// A clan is one repo, known only by a salted hash and a made-up hamlet name.
struct ClanInfo: Codable, Equatable, Sendable {
    var hamlet: String
    var hue: Int
}

/// Everything stored about one village day: counts per clan per 15 minutes. The village is a pure function of these files.
struct DayFile: Equatable, Sendable {
    static let version = 1

    var day: String
    var tz: String
    var seed: UInt32
    var clans: [String: ClanInfo] = [:]
    var buckets: [Bucket] = []
    /// Work the ledger saw up to this moment is in the counts, so a restart skips transcript events at or before it.
    var through: Date?

    /// The day's buckets in a fixed order: by slot, then clan id.
    var sorted: [Bucket] {
        buckets.sorted { ($0.minute, $0.clan) < ($1.minute, $1.clan) }
    }

    var totals: Counts { buckets.reduce(Counts()) { $0 + $1.counts } }

    func totals(clan: String) -> Counts {
        buckets.filter { $0.clan == clan }.reduce(Counts()) { $0 + $1.counts }
    }
}

extension DayFile: Codable {
    private enum Keys: String, CodingKey { case v, day, tz, seed, clans, b, cols, through }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        day = try c.decode(String.self, forKey: .day)
        tz = try c.decodeIfPresent(String.self, forKey: .tz) ?? "+00:00"
        seed = try c.decodeIfPresent(UInt32.self, forKey: .seed) ?? 0
        clans = try c.decodeIfPresent([String: ClanInfo].self, forKey: .clans) ?? [:]
        through = try c.decodeIfPresent(Double.self, forKey: .through).map(Date.init(timeIntervalSince1970:))
        let cols = try c.decodeIfPresent([String].self, forKey: .cols) ?? []
        var rows = try c.nestedUnkeyedContainer(forKey: .b)
        buckets = []
        while !rows.isAtEnd {
            var row = try rows.nestedUnkeyedContainer()
            var minute: Int?
            var clan = ""
            var counts = Counts()
            for name in cols {
                if row.isAtEnd { break }
                switch name {
                case "slot": minute = Bucket.minute(slot: try row.decode(String.self))
                case "clan": clan = try row.decode(String.self)
                default:
                    let value = try row.decode(Int.self)
                    counts[name] = max(0, value)
                }
            }
            if let minute, !clan.isEmpty { buckets.append(Bucket(minute: minute, clan: clan, counts: counts)) }
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(Self.version, forKey: .v)
        try c.encode(day, forKey: .day)
        try c.encode(tz, forKey: .tz)
        try c.encode(seed, forKey: .seed)
        try c.encode(clans, forKey: .clans)
        var rows = c.nestedUnkeyedContainer(forKey: .b)
        for bucket in sorted {
            var row = rows.nestedUnkeyedContainer()
            try row.encode(bucket.slot)
            try row.encode(bucket.clan)
            for key in Counts.keys { try row.encode(bucket.counts[keyPath: key]) }
        }
        try c.encode(["slot", "clan"] + Counts.names, forKey: .cols)
        try c.encodeIfPresent(through?.timeIntervalSince1970, forKey: .through)
    }
}

/// Running totals from every earlier day, which gate permanent landmarks and home levels.
struct Lifetime: Equatable, Sendable {
    var days = 0
    var counts = Counts()
    var clans: [String: Counts] = [:]
    /// Landmarks finished on earlier days; they stay up for good.
    var landmarks: Set<Civic> = []
    /// The landmark being built across days, and the materials it has been given so far.
    var project: Civic?
    var fund = Stock()
}

enum HomeLevel: Int, Comparable, CaseIterable, Sendable {
    case none, tent, hut, cottage, house

    static func < (a: HomeLevel, b: HomeLevel) -> Bool { a.rawValue < b.rawValue }
}

/// The shared buildings, in build order.
enum Civic: String, CaseIterable, Sendable {
    case well, windmill, workshop, bell, bakery, library, bridge, dock, lighthouse

    /// Landmarks are permanent once built; everything else is rebuilt each day.
    var isLandmark: Bool { [.library, .bridge, .dock, .lighthouse].contains(self) }
}

/// What a site is building: a clan's next home level, or a civic building.
enum Blueprint: Equatable, Sendable {
    case home(clan: String, level: HomeLevel)
    case civic(Civic)
}

struct Stock: Equatable, Sendable {
    var timber = 0
    var stone = 0
    var grain = 0
}

/// One clan's district. Positions are art pixels from the left edge of the village world.
struct District: Equatable, Sendable {
    var clan: String
    var hamlet: String
    var hue: Int
    var x: Int
    var fireX: Int
    var level: HomeLevel
}

struct Building: Equatable, Sendable {
    var civic: Civic
    var x: Int
}

struct Site: Equatable, Sendable {
    var blueprint: Blueprint
    var x: Int
    /// Labour done so far over labour needed, 0 to 1.
    var progress: Double
}

struct Lamp: Equatable, Sendable {
    var x: Int
    var clan: String?
}

struct Farm: Equatable, Sendable {
    var x: Int
    /// How ripe the crop is when the fold stops, 0 to 1.
    var growth: Double
}

/// Something that happened in the village, for catch-up reveals, the morning moment and the peek log. No text from the user's work.
struct VillageEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case pitched(clan: String)
        case started(Blueprint)
        case finished(Blueprint)
        case lamp(clan: String?)
        case farm
        case harvest
        case fix(clan: String)
    }

    var minute: Int
    var kind: Kind
    var x: Int
}

/// What's next to build and what it still needs, for the peek's HUD.
struct NextBuild: Equatable, Sendable {
    var blueprint: Blueprint
    var cost: Stock
    var labour: Int
    /// Plain words for an unmet gate, such as "3 commits in this repo", or nil when it's only waiting on materials.
    var gate: String?
}

/// The village at one moment: a pure function of the day file, earlier days' totals and how far into the day to fold.
struct Village: Equatable, Sendable {
    /// Width of the village world in art pixels. Renderers place this world on the strip.
    var width: Int
    var day: String
    var districts: [District] = []
    var buildings: [Building] = []
    var sites: [Site] = []
    var lamps: [Lamp] = []
    var farms: [Farm] = []
    var stock = Stock()
    var events: [VillageEvent] = []
    var next: NextBuild?
    var totals = Counts()
    /// The landmark being built across days and the materials it has so far; `Lifetime.adding` carries them to tomorrow.
    var project: Civic?
    var fund = Stock()
    /// Left edge of the 26 px stream, if the village has one; renderers fall back to the bridge's position.
    var stream: Int?
    /// Where the sea starts, running to `width`; renderers fall back to the dock or lighthouse position.
    var sea: Int?
    /// Where the stockpile sits.
    var store: Int?
}

/// Live state that animates the village but isn't stored: it comes from the agents on screen right now.
struct VillageLive: Equatable, Sendable {
    /// Any agent working: the windmill turns.
    var working = false
    /// A command running: the workshop chimney smokes.
    var commandRunning = false
    /// Any agent blocked: the bell swings.
    var blocked = false
    /// The last test run's result, for the workshop flag.
    var lastTest: Bool?
    /// Clans with an agent working, whose windows stay lit at night.
    var litClans: Set<String> = []
    /// Clans with two or more critters resting, whose campfire burns.
    var fires: Set<String> = []
}

/// What the ledger knows about one agent right now, for the critter's extra signals in village mode. Kept in RAM only.
struct AgentSignals: Equatable, Sendable {
    var clan: String
    /// Hashes of the files it touched in the last 10 minutes, so two critters on the same file can scuffle.
    var recentFiles: Set<String> = []
    var subagents = 0
    var testsFailing = false
    var lastPassAt: Date?
    var fixedAt: Date?
    var commandRunning = false
    var blockedSince: Date?
}
