import Foundation

/// One critter design from critters.json.
struct Critter: Equatable {
    let id: String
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
    static let groups: Set<String> = ["crab", "sea", "land", "sky", "fantasy", "bot", "snack", "dog"]

    var width: Int { rows[0].count }
    var topPad: Int { max(0, Sprites.hatHeight - eyeRow) }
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

    private init(_ raw: Raw) throws {
        func fail(_ why: String) -> Invalid { Invalid(description: "\(raw.id ?? "critter"): \(why)") }
        guard let id = raw.id, !id.isEmpty else { throw fail("no id") }
        guard let group = raw.group, Self.groups.contains(group) else { throw fail("unknown group") }
        guard let rows = raw.rows, let width = rows.first?.count, width > 0 else { throw fail("no rows") }
        let allRows = rows + (raw.raised ?? [:]).values + (raw.walk ?? []).joined()
        guard allRows.allSatisfy({ $0.count == width }) else { throw fail("rows differ in width") }
        guard allRows.allSatisfy({ Set($0).isSubset(of: Self.letters) }) else { throw fail("unknown letter") }
        guard let walk = raw.walk, walk.count >= 2, !walk[0].isEmpty, walk.allSatisfy({ $0.count == walk[0].count })
        else { throw fail("walk needs two or more frames of the same height") }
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

    /// Reads every critter in the file, keeping the valid ones and describing the rest.
    static func load(_ data: Data) -> (critters: [Critter], problems: [String]) {
        guard let raws = try? JSONDecoder().decode([Raw].self, from: data) else { return ([], ["critters.json is not a list of critters"]) }
        var critters: [Critter] = []
        var problems: [String] = []
        for raw in raws {
            do {
                let critter = try Critter(raw)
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

    static var file: URL? { Bundle.module.url(forResource: "critters", withExtension: "json") }

    static let all: [Critter] = {
        let (critters, problems) = load(file.flatMap { try? Data(contentsOf: $0) } ?? Data())
        problems.forEach { NSLog("AgentCritters: skipping critter, \($0)") }
        precondition(!critters.isEmpty, "critters.json has no usable critters")
        return critters
    }()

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
