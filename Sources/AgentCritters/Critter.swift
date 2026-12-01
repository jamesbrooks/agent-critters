import Foundation

/// One critter design, from the built-in critters.json or a pack.
struct Critter: Equatable {
    let id: String
    let source: String
    let name: String
    let group: String
    let eyeRow: Int
    let rows: [String]
    let raised: [Int: String]
    let walk: [[String]]
    let facesWalk: Bool
    let hats: Bool
    let palette: [Character: UInt32]

    static let letters = Set(".BHDLCEPKWRYMOGUNS")
    static let builtInSource = "built-in"
    static let maxWidth = 64
    static let maxHeight = 48
    static let fitWidth = 32
    static let fitHeight = 24

    var width: Int { rows[0].count }
    /// How many of its pixels fit in one normal pixel, so a big critter shows at the usual size.
    var density: Double {
        max(1, Double(rows.count + walk[0].count) / Double(Self.fitHeight), Double(width) / Double(Self.fitWidth))
    }
    var hatScale: Int { max(1, Int(density.rounded())) }
    var topPad: Int { max(0, Sprites.hatHeight * hatScale - eyeRow) }
    var height: Int { topPad + rows.count + walk[0].count }

    private struct Raw: Decodable {
        var id: String?
        var name: String?
        var group: String?
        var eyeRow: Int?
        var rows: [String]?
        var raised: [String: String]?
        var walk: [[String]]?
        var facesWalk: Bool?
        var hats: Bool?
        var palette: [String: String]?
    }

    struct Invalid: Error, CustomStringConvertible {
        let description: String
    }

    private static func isName(_ s: String) -> Bool {
        !s.isEmpty && s.lowercased() != "all" && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    private init(_ raw: Raw, source: String) throws {
        func fail(_ why: String) -> Invalid { Invalid(description: "\(raw.id ?? "critter"): \(why)") }
        guard let id = raw.id, Self.isName(id) else { throw fail("id must be letters, digits and hyphens, and not all") }
        guard let group = raw.group, Self.isName(group), group == group.lowercased()
        else { throw fail("group must be lowercase letters, digits and hyphens, and not all") }
        guard let rows = raw.rows, let width = rows.first?.count, width > 0 else { throw fail("no rows") }
        guard width <= Self.maxWidth else { throw fail("wider than \(Self.maxWidth)") }
        let allRows = rows + (raw.raised ?? [:]).values + (raw.walk ?? []).joined()
        guard allRows.allSatisfy({ $0.count == width }) else { throw fail("rows differ in width") }
        guard allRows.allSatisfy({ Set($0).isSubset(of: Self.letters) }) else { throw fail("unknown letter") }
        guard let walk = raw.walk, walk.count >= 2, !walk[0].isEmpty, walk.allSatisfy({ $0.count == walk[0].count })
        else { throw fail("walk needs two or more frames of the same height") }
        guard rows.count + walk[0].count <= Self.maxHeight else { throw fail("taller than \(Self.maxHeight) with its legs") }
        var raised: [Int: String] = [:]
        for (key, row) in raw.raised ?? [:] {
            guard let i = Int(key), rows.indices.contains(i) else { throw fail("raised row \(key) is out of range") }
            raised[i] = row
        }
        guard let eyeRow = raw.eyeRow, rows.indices.contains(eyeRow), rows[eyeRow].contains("E")
        else { throw fail("eyeRow has no eyes") }
        let others = rows.indices.filter { $0 != eyeRow }
        let eyeless = others.map { rows[$0] } + others.compactMap { raised[$0] } + walk.joined()
        guard !eyeless.contains(where: { $0.contains("E") || $0.contains("P") }),
              raised[eyeRow]?.contains("E") ?? true
        else { throw fail("eyes outside eyeRow") }
        var palette: [Character: UInt32] = [:]
        for (key, hex) in raw.palette ?? [:] {
            guard key.count == 1, let letter = key.first, letter != ".", Self.letters.contains(letter),
                  hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16)
            else { throw fail("bad palette entry \(key)") }
            palette[letter] = value
        }
        self.id = id
        self.source = source
        self.name = raw.name ?? id
        self.group = group
        self.eyeRow = eyeRow
        self.rows = rows
        self.raised = raised
        self.walk = walk
        self.facesWalk = raw.facesWalk ?? false
        self.hats = raw.hats ?? true
        self.palette = palette
    }

    /// Reads every critter in one file, keeping the valid ones and describing the rest.
    static func load(_ data: Data, source: String = builtInSource) -> (critters: [Critter], problems: [String]) {
        let file = source == builtInSource ? "critters.json" : source
        guard let raws = try? JSONDecoder().decode([Raw].self, from: data) else { return ([], ["\(file) is not a list of critters"]) }
        var critters: [Critter] = []
        var problems: [String] = []
        for raw in raws {
            do {
                let critter = try Critter(raw, source: source)
                if critters.contains(where: { $0.id.lowercased() == critter.id.lowercased() }) {
                    problems.append("\(critter.id): duplicate id")
                } else {
                    critters.append(critter)
                }
            } catch {
                problems.append("\(error)")
            }
        }
        return (critters, problems)
    }

    struct Roster {
        var critters: [Critter]
        var packs: [String] = []
        var replaced: [String] = []
        var problems: [String] = []
    }

    /// The built-in critters plus each pack in order; a pack critter with a known id replaces that one, and anything else joins its group.
    static func merge(_ builtIn: [Critter], packs: [(name: String, data: Data)]) -> Roster {
        var roster = Roster(critters: builtIn)
        for pack in packs {
            roster.packs.append(pack.name)
            let (critters, problems) = load(pack.data, source: pack.name)
            roster.problems += problems.map { $0.hasPrefix(pack.name) ? $0 : "\(pack.name): \($0)" }
            for critter in critters {
                if let why = clash(critter, with: roster.critters) {
                    roster.problems.append("\(pack.name): \(critter.id): \(why)")
                } else if let i = roster.critters.firstIndex(where: { $0.id.lowercased() == critter.id.lowercased() }) {
                    roster.replaced.append("\(critter.id) from \(pack.name) replaces the one from \(roster.critters[i].source)")
                    roster.critters[i] = critter
                } else {
                    roster.critters.append(critter)
                }
            }
        }
        return roster
    }

    /// Why the critters setting would confuse this critter's id or group with another group or id, or nil if it wouldn't.
    static func clash(_ critter: Critter, with critters: [Critter]) -> String? {
        let id = critter.id.lowercased()
        let others = critters.filter { $0.id.lowercased() != id }
        let groups = Set(others.map(\.group) + [critter.group])
        if groups.contains(where: { id == $0 || id == $0 + "s" }) { return "id is also a group name" }
        if others.contains(where: { [critter.group, critter.group + "s"].contains($0.id.lowercased()) }) {
            return "group \(critter.group) is also a critter id"
        }
        return nil
    }

    static let maxPacks = 100
    static let maxPackBytes = 1_000_000

    static var packsFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/net.jamesbrooks.agent-critters/critters")
    }

    /// Every .json file in the folder, in Finder's name order so 2-x.json comes before 10-x.json.
    static func packs(in folder: URL) -> (packs: [(name: String, data: Data)], problems: [String]) {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey], options: .skipsHiddenFiles)) ?? []
        let files = urls.filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var packs: [(name: String, data: Data)] = []
        var problems: [String] = []
        for (i, url) in files.enumerated() {
            let name = url.lastPathComponent
            if i >= maxPacks { problems.append("\(name): more than \(maxPacks) packs"); continue }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > maxPackBytes { problems.append("\(name): bigger than 1 MB"); continue }
            guard let data = try? Data(contentsOf: url) else { problems.append("\(name): can't be read"); continue }
            packs.append((name, data))
        }
        return (packs, problems)
    }

    static var file: URL? { Bundle.module.url(forResource: "critters", withExtension: "json") }

    static let builtIn: [Critter] = {
        let (critters, problems) = load(file.flatMap { try? Data(contentsOf: $0) } ?? Data())
        problems.forEach { NSLog("AgentCritters: skipping critter, \($0)") }
        precondition(!critters.isEmpty, "critters.json has no usable critters")
        return critters
    }()

    static func loadRoster() -> Roster {
        let (found, unread) = packs(in: packsFolder)
        var roster = merge(builtIn, packs: found)
        roster.problems = unread + roster.problems
        return roster
    }

    static let roster: Roster = {
        let roster = loadRoster()
        roster.replaced.forEach { NSLog("AgentCritters: \($0)") }
        roster.problems.forEach { NSLog("AgentCritters: skipping critter, \($0)") }
        return roster
    }()

    static var all: [Critter] { roster.critters }

    /// What `agent-critters critters` prints: the packs folder, every critter by group, and what was replaced or skipped.
    static func report(_ roster: Roster, folder: URL) -> String {
        var lines = ["Packs folder: \((folder.path as NSString).abbreviatingWithTildeInPath)"]
        lines.append(roster.packs.isEmpty ? "No packs yet. Put .json files of critters in that folder and restart." : "Packs: \(roster.packs.joined(separator: ", "))")
        lines.append("")
        var groups: [String] = []
        for critter in roster.critters where !groups.contains(critter.group) { groups.append(critter.group) }
        for group in groups {
            let names = roster.critters.filter { $0.group == group }
                .map { $0.source == builtInSource ? $0.id : "\($0.id) (\($0.source))" }
            lines.append("\(group): \(names.joined(separator: ", "))")
        }
        if !roster.replaced.isEmpty { lines += ["", "Replaced:"] + roster.replaced.map { "  " + $0 } }
        if !roster.problems.isEmpty { lines += ["", "Skipped:"] + roster.problems.map { "  " + $0 } }
        return lines.joined(separator: "\n")
    }

    static let crabs = select(["crabs"])

    /// Picks critters by id or group ("crab" or "crabs"), or "all"; nothing recognised means the crabs.
    static func select(_ names: [String], from critters: [Critter] = all) -> [Critter] {
        let names = Set(names.map { $0.lowercased() })
        if names.contains("all") { return critters }
        let chosen = critters.filter {
            names.contains($0.id.lowercased()) || names.contains($0.group) || names.contains($0.group + "s")
        }
        if !chosen.isEmpty { return chosen }
        let crabs = critters.filter { $0.group == "crab" }
        return crabs.isEmpty ? critters : crabs
    }
}
