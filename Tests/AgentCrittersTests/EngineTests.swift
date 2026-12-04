import AppKit
import Testing
@testable import AgentCritters

@Suite struct SettingsTests {
    static func settings(_ values: [String: Any]) -> Settings { Settings { values[$0] } }

    @Test func defaultsWhenNothingIsSet() {
        let s = Self.settings([:])
        #expect(s == Settings())
        #expect(s.displays == .main)
        #expect(s.spread == .mirror)
        #expect(s.critters == ["crabs"])
        #expect(s.labels == .hush)
        #expect(s.labelMarks == .glyph)
        #expect(s.interactions == Set(Interaction.allCases))
        #expect(s.interactionInterval == 20)
        #expect(s.scale == 3)
        #expect(s.pollInterval == 2)
        #expect(s.arrivals)
    }

    @Test func readsGoodValuesAsStringsOrNumbers() {
        let s = Self.settings([
            "displays": "All", "spread": "split", "critters": " crabs , frog,sea ", "labels": "bubble",
            "interactions": "wave, dance", "interactionInterval": "5", "scale": NSNumber(value: 4),
            "pollInterval": "1.5", "arrivals": NSNumber(value: false),
        ])
        #expect(s.displays == .all)
        #expect(s.spread == .split)
        #expect(s.critters == ["crabs", "frog", "sea"])
        #expect(s.labels == .bubble)
        #expect(s.interactions == [.wave, .dance])
        #expect(s.interactionInterval == 5)
        #expect(s.scale == 4)
        #expect(s.pollInterval == 1.5)
        #expect(!s.arrivals)
    }

    @Test func badValuesFallBackToTheDefault() {
        let s = Self.settings([
            "displays": "left", "spread": "", "critters": " , ", "labels": "neon", "interactions": "hug",
            "interactionInterval": "2", "scale": "9", "pollInterval": "soon", "arrivals": "maybe",
        ])
        #expect(s == Settings())
    }

    @Test func interactionsCanBeSwitchedOff() {
        #expect(Self.settings(["interactions": "none"]).interactions.isEmpty)
        #expect(Self.settings(["interactions": "scuffle,hug"]).interactions == [.scuffle])
    }

    @Test func scaleIsWholePixels() {
        #expect(Self.settings(["scale": "2.6"]).scale == 3)
        #expect(Self.settings(["scale": "5"]).scale == 5)
    }

    @Test func onlyDisplaysSpreadAndScaleRebuildTheWindows() {
        var s = Settings()
        let layout = s.layout
        s.labels = .sign
        s.critters = ["all"]
        #expect(s.layout == layout)
        s.spread = .split
        #expect(s.layout != layout)
    }

    @Test func splitPutsEachAgentOnOneStableStrip() {
        let agents = (0..<30).compactMap { Agent(row: ["id": "block:\($0)", "program": "claude"]) }
        let strips = (0..<3).map { Strips.agents(agents, strip: $0, of: 3, spread: .split) }
        #expect(strips.map(\.count).reduce(0, +) == agents.count)
        #expect(strips.allSatisfy { !$0.isEmpty })
        #expect(Strips.strip(for: "block:7", of: 3) == Strips.strip(for: "block:7", of: 3))
        #expect(Strips.agents(agents, strip: 1, of: 3, spread: .mirror).count == agents.count)
        #expect(Strips.agents(agents, strip: 0, of: 1, spread: .split).count == agents.count)
    }
}

@Suite struct CritterTests {
    static let file = try! Data(contentsOf: Critter.file!)

    @Test func everyCritterInTheFileIsValid() {
        let (critters, problems) = Critter.load(Self.file)
        #expect(problems.isEmpty, "\(problems)")
        #expect(critters.count == Critter.builtIn.count)
        #expect(critters.allSatisfy { $0.source == Critter.builtInSource })
    }

    @Test(arguments: Critter.builtIn.map(\.id))
    func critterIsWellFormed(id: String) {
        let c = Critter.builtIn.first { $0.id == id }!
        let rows = c.rows + c.raised.values + c.walk.joined()
        #expect(rows.allSatisfy { $0.count == c.width })
        #expect(rows.allSatisfy { Set($0).isSubset(of: Critter.letters) })
        #expect(c.rows[c.eyeRow].contains("E"))
        #expect(c.walk.count >= 2)
        #expect(Critter.clash(c, with: Critter.builtIn) == nil)
        if c.group == "dog" {
            #expect(c.width <= 19)
            #expect(c.rows.count + c.walk[0].count <= 12)
        } else if c.group == "fantasy" {
            #expect(c.width <= 18)
            #expect(c.rows.count + c.walk[0].count <= 14)
        } else if c.group != "crab" {
            #expect(c.width <= 15)
            #expect(c.rows.count + c.walk[0].count <= 12)
        }
    }

    static let crabs = Critter.select(["crabs"], from: Critter.builtIn)

    @Test func theFiveCrabsComeFirstAndKeepTheirShapes() {
        #expect(Self.crabs.map(\.id) == ["classic", "compact", "handsUp", "pebble", "fiddler"])
        let fiddler = Critter.builtIn.first { $0.id == "fiddler" }!
        #expect(fiddler.facesWalk)
        #expect(fiddler.raised[2] == "DBBD.EP..PE.DD")
        #expect(Critter.builtIn.first { $0.id == "classic" }!.width == 18)
    }

    @Test func selectsByIdGroupOrAll() {
        func select(_ names: [String]) -> [Critter] { Critter.select(names, from: Critter.builtIn) }
        #expect(select(["all"]).count == Critter.builtIn.count)
        #expect(select(["crab"]) == Self.crabs)
        #expect(select(["crabs"]).count == 5)
        #expect(Set(select(["crabs", "frog", "sea"]).map(\.id)) == Set(Self.crabs.map(\.id) + ["frog", "octopus", "pufferfish", "jellyfish", "hermit", "turtle", "penguin"]))
        #expect(select(["HANDSUP", "nonsense"]).map(\.id) == ["handsUp"])
        #expect(select(["nonsense"]) == Self.crabs)
    }

    static func load(_ critter: String) -> (critters: [Critter], problems: [String]) {
        Critter.load(Data("[\(critter)]".utf8))
    }

    static let blob = """
    {"id": "blob", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"],
     "raised": {"1": "HBBH"}, "walk": [["L..L"], [".LL."]], "hats": false, "palette": {"B": "#3FA34D", "O": "#000000"}}
    """

    @Test func readsTheWholeFormat() throws {
        let (critters, problems) = Self.load(Self.blob)
        #expect(problems.isEmpty)
        let blob = try #require(critters.first)
        #expect(blob.name == "blob")
        #expect(blob.raised == [1: "HBBH"])
        #expect(!blob.hats)
        #expect(!blob.facesWalk)
        #expect(blob.palette == ["B": 0x3FA34D, "O": 0])
        #expect(blob.height == 4 + 2 + 1)
        let p = Personality(id: "x", critters: critters)
        let palette = Sprites.palette(p)
        #expect(palette["B"] == NSColor(hex: 0x3FA34D))
        #expect(palette["N"] == NSColor(hex: 0x8A5A2B))
        let rows = Sprites.rows(for: Sprites.Key(id: "x", walk: 3, raised: true, eyesShut: false), critter: blob, hat: .topHat)
        #expect(rows == ["....", "....", "....", "....", ".EP.", "HBBH", ".LL."])
    }

    @Test(arguments: [
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 1, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBXB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL.", "...."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"], "raised": {"5": "BBBB"}, "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BEBB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL."]], "palette": {"B": "green"}}"#,
        #"{"id": "a", "group": "Moon", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a", "group": "all", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL."]]}"#,
        #"{"id": "a,b", "group": "land", "eyeRow": 0, "rows": [".EP.", "BBBB"], "walk": [["L..L"], [".LL."]]}"#,
    ])
    func rejectsBrokenCritters(json: String) {
        let (critters, problems) = Self.load(json)
        #expect(critters.isEmpty)
        #expect(problems.count == 1)
    }

    static func critter(_ id: String, group: String = "land", width: Int = 4, height: Int = 2) -> String {
        let body = Array(repeating: "\"" + String(repeating: "B", count: width) + "\"", count: height - 1).joined(separator: ", ")
        let eyes = ".EP" + String(repeating: ".", count: width - 3)
        let legs = String(repeating: "L", count: width)
        return #"{"id": "\#(id)", "group": "\#(group)", "eyeRow": 0, "rows": ["\#(eyes)", \#(body)], "walk": [["\#(legs)"], ["\#(legs)"]]}"#
    }

    @Test func limitsTheSize() {
        #expect(Self.load(Self.critter("a", width: Critter.maxWidth)).critters.count == 1)
        #expect(Self.load(Self.critter("a", width: Critter.maxWidth + 1)).problems == ["a: wider than 64"])
        #expect(Self.load(Self.critter("a", height: Critter.maxHeight - 1)).critters.count == 1)
        #expect(Self.load(Self.critter("a", height: Critter.maxHeight)).problems == ["a: taller than 48 with its legs"])
    }

    @Test func fitsDetailedCrittersToTheUsualSize() {
        let small = Self.load(Self.critter("a", width: 32, height: 23)).critters[0]
        #expect(small.density == 1 && small.hatScale == 1 && small.topPad == 4)
        let tall = Self.load(Self.critter("a", width: 24, height: 35)).critters[0]
        #expect(tall.density == 1.5 && tall.hatScale == 2 && tall.topPad == 8)
        let wide = Self.load(Self.critter("a", width: 64, height: 10)).critters[0]
        #expect(wide.density == 2)
    }

    @Test func scalesHatsUpOnDetailedCritters() throws {
        let body = Array(repeating: "\"" + String(repeating: "B", count: 16) + "\"", count: 39).joined(separator: ", ")
        let legs = String(repeating: "L", count: 16)
        let json = #"{"id": "a", "group": "land", "eyeRow": 0, "rows": [".......EP.......", \#(body)], "walk": [["\#(legs)"], ["\#(legs)"]]}"#
        let big = try #require(Self.load(json).critters.first)
        let rows = Sprites.rows(for: Sprites.Key(id: "a", walk: 0, raised: false, eyesShut: false), critter: big, hat: .crown)
        #expect(Array(rows.prefix(8)) == [
            "................", "................", "..YY..YYYY..YY..", "..YY..YYYY..YY..",
            "..YYYYYYYYYYYY..", "..YYYYYYYYYYYY..", "..YYRRYYYYRRYY..", "..YYRRYYYYRRYY..",
        ])
    }

    @Test func leavesBuiltInsAtTheirUsualSize() {
        for critter in Critter.builtIn {
            #expect(critter.density == 1 && critter.hatScale == 1 && critter.topPad == max(0, Sprites.hatHeight - critter.eyeRow), "\(critter.id)")
        }
    }

    static func pack(_ name: String, _ critters: String...) -> (name: String, data: Data) {
        (name, Data("[\(critters.joined(separator: ","))]".utf8))
    }

    @Test func packsAddToGroupsAndReplaceById() {
        let roster = Critter.merge(Critter.builtIn, packs: [
            Self.pack("a.json", Self.critter("axolotl", group: "sea"), Self.critter("classic", group: "crab"), Self.critter("comet", group: "space")),
            Self.pack("b.json", Self.critter("Classic", group: "space", width: 6)),
        ])
        #expect(roster.problems.isEmpty, "\(roster.problems)")
        #expect(roster.packs == ["a.json", "b.json"])
        #expect(roster.critters.count == Critter.builtIn.count + 2)
        let classic = roster.critters[0]
        #expect(classic.id == "Classic" && classic.source == "b.json" && classic.width == 6 && classic.group == "space")
        #expect(roster.replaced == ["classic from a.json replaces the one from built-in", "Classic from b.json replaces the one from a.json"])
        #expect(Critter.select(["sea"], from: roster.critters).last?.id == "axolotl")
        #expect(Critter.select(["spaces"], from: roster.critters).map(\.id) == ["Classic", "comet"])
        #expect(Critter.select(["crabs"], from: roster.critters).count == 4)
    }

    @Test func packsCantMakeIdsAndGroupsAmbiguous() {
        let roster = Critter.merge(Critter.builtIn, packs: [
            Self.pack("bad.json", Self.critter("sea"), Self.critter("dogs"), Self.critter("x", group: "frog"), Self.critter("y", group: "y")),
            Self.pack("broken.json", "{\"id\": \"z\"}"),
            ("junk.json", Data("{}".utf8)),
        ])
        #expect(roster.critters == Critter.builtIn)
        #expect(roster.problems == [
            "bad.json: sea: id is also a group name",
            "bad.json: dogs: id is also a group name",
            "bad.json: x: group frog is also a critter id",
            "bad.json: y: id is also a group name",
            "broken.json: z: group must be lowercase letters, digits and hyphens, and not all",
            "junk.json is not a list of critters",
        ])
    }

    @Test func readsPackFilesInNameOrder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("critter-packs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["10-b.json", "2-a.JSON", "notes.txt", ".hidden.json"] {
            try Data("[]".utf8).write(to: folder.appendingPathComponent(name))
        }
        try Data(count: Critter.maxPackBytes + 1).write(to: folder.appendingPathComponent("3-huge.json"))
        let (packs, problems) = Critter.packs(in: folder)
        #expect(packs.map(\.name) == ["2-a.JSON", "10-b.json"])
        #expect(problems == ["3-huge.json: bigger than 1 MB"])
        #expect(Critter.packs(in: folder.appendingPathComponent("missing")).packs.isEmpty)
    }

    @Test func reportsGroupsPacksAndProblems() {
        let roster = Critter.merge(Critter.builtIn, packs: [Self.pack("mine.json", Self.critter("classic", group: "crab"), Self.critter("sea"))])
        let report = Critter.report(roster, folder: URL(fileURLWithPath: NSHomeDirectory() + "/packs"))
        #expect(report.hasPrefix("Packs folder: ~/packs\nPacks: mine.json\n\ncrab: classic (mine.json), compact,"))
        #expect(report.hasSuffix("Replaced:\n  classic from mine.json replaces the one from built-in\n\nSkipped:\n  mine.json: sea: id is also a group name"))
        #expect(Critter.report(Critter.Roster(critters: Critter.builtIn), folder: URL(fileURLWithPath: "/x")).contains("No packs yet"))
    }

    @Test func skipsDuplicatesButKeepsTheRest() {
        let (critters, problems) = Self.load(Self.blob + "," + Self.blob)
        #expect(critters.count == 1)
        #expect(problems.count == 1)
        #expect(Critter.load(Data("nope".utf8)).critters.isEmpty)
    }
}

@Suite struct InteractionTests {
    @Test func walkersHeadingTogetherAndCloseCanMeet() {
        let a = Walker(x: 0, width: 40, dir: 1, speed: 20)
        let b = Walker(x: 40, width: 40, dir: -1, speed: 12)
        #expect(Walker.canMeet(a, b))
        #expect(Walker.canMeet(b, a))
    }

    @Test func walkersTooFarApartOrNotFacingCannot() {
        let a = Walker(x: 0, width: 40, dir: 1, speed: 20)
        #expect(!Walker.canMeet(a, Walker(x: 44, width: 40, dir: -1, speed: 20)))
        #expect(Walker.canMeet(a, Walker(x: 43.9, width: 40, dir: -1, speed: 20)))
        #expect(!Walker.canMeet(a, Walker(x: 30, width: 40, dir: 1, speed: 20)))
        #expect(!Walker.canMeet(Walker(x: 0, width: 40, dir: -1, speed: 20), Walker(x: 30, width: 40, dir: 1, speed: 20)))
        #expect(!Walker.canMeet(a, Walker(x: 30, width: 40, dir: -1, speed: 0)))
    }

    @Test func leapfrogLandsJustPastTheOther() {
        let other = Walker(x: 100, width: 30, dir: -1, speed: 12)
        #expect(Walker.leapDistance(jumper: Walker(x: 80, width: 40, dir: 1, speed: 40), over: other) == 52)
        #expect(Walker.leapDistance(jumper: Walker(x: 110, width: 40, dir: -1, speed: 40), over: other) == -52)
    }

    @Test func nothingInTheFirstTenSeconds() {
        let d = Director(launch: 1000, interval: 5)
        #expect(!d.canStart(at: 1009.9))
        #expect(d.canStart(at: 1010))
    }

    @Test func oneInteractionPerInterval() {
        var d = Director(launch: 0, interval: 30)
        d.started(at: 20)
        #expect(!d.canStart(at: 49))
        #expect(d.canStart(at: 50))
    }

    @Test func danceComesAfterAQuietInterval() {
        var d = Director(launch: 0, interval: 30)
        #expect(!d.danceDue(at: 39))
        #expect(d.danceDue(at: 40))
        d.noDance(at: 40)
        #expect(!d.danceDue(at: 69))
        #expect(d.danceDue(at: 70))
        d.started(at: 75)
        #expect(!d.danceDue(at: 134))
        #expect(d.canStart(at: 105))
        #expect(d.danceDue(at: 135))
    }

    @Test func scuffleHidesBothThenKnocksTheLoserBack() {
        #expect(!Choreography.scuffle(at: 0.1, loser: true, away: -1).hidden)
        #expect(Choreography.scuffle(at: 0.5, loser: false, away: 1).hidden)
        #expect(Choreography.scuffle(at: 0.5, loser: true, away: 1).dx == 0)
        let mid = Choreography.scuffle(at: 1.575, loser: true, away: -1)
        #expect(!mid.hidden)
        #expect(abs(mid.lift - 12) < 0.01)
        let end = Choreography.scuffle(at: 2.7, loser: true, away: -1)
        #expect(end.dx == -24 && end.lift == 0)
        #expect(Choreography.scuffle(at: 2.7, loser: false, away: 1) == Beat())
    }

    @Test func waveRaisesArmsTwiceAndSendsAHeart() {
        let poses = stride(from: 0.0, to: 1.2, by: 0.05).map { Choreography.wave(at: $0).raised }
        let raises = zip(poses, poses.dropFirst()).filter { !$0 && $1 }.count + (poses.first! ? 1 : 0)
        #expect(raises == 2)
        #expect(Choreography.heart(at: 0.1) == nil)
        let late = Choreography.heart(at: 1.1)!
        #expect(late.rise > 14 && late.alpha < 0.5)
    }

    @Test func leapArcsOverAndLands() {
        let mid = Choreography.leap(at: 0.4, distance: 50, peak: 36)
        #expect(mid.dx == 25 && mid.lift == 36)
        let end = Choreography.leap(at: 0.8, distance: 50, peak: 36)
        #expect(end.dx == 50 && end.lift == 0)
        #expect(Choreography.duck(at: 0.4).squashY == 0.8)
        #expect(Choreography.duck(at: 0).squashY == 1)
    }

    @Test func danceHopsSideToSideAndEndsWhereItStarted() {
        #expect(Choreography.dance(at: 0.5).dx == -5)
        #expect(Choreography.dance(at: 1.0).dx == 5)
        #expect(Choreography.dance(at: 2.0).dx == 0)
        #expect(Choreography.dance(at: 0.25).lift == 8)
        #expect(Choreography.dance(at: 0.2).raised != Choreography.dance(at: 0.7).raised)
        #expect(Choreography.notes(at: 1.0).count == 2)
        #expect(Choreography.notes(at: 0).isEmpty)
    }
}

@Suite struct LabelStyleTests {
    @Test func tailStaysUnderTheCritterButInsideTheBubble() {
        let box = CGRect(x: 100, y: 0, width: 80, height: 30)
        #expect(LabelLayout.tailX(centre: 140, box: box) == 140)
        #expect(LabelLayout.tailX(centre: 0, box: box) == 111)
        #expect(LabelLayout.tailX(centre: 500, box: box) == 169)
    }

    @Test func labelsStayOnTheStrip() {
        #expect(LabelLayout.boxX(centre: 100, width: 60, stripWidth: 1000) == 70)
        #expect(LabelLayout.boxX(centre: 5, width: 60, stripWidth: 1000) == 2)
        #expect(LabelLayout.boxX(centre: 995, width: 60, stripWidth: 1000) == 938)
    }

    @Test func tagTextContrastsWithTheBody() {
        #expect(LabelLayout.prefersDarkText(red: 0.95, green: 0.76, blue: 0.18))
        #expect(LabelLayout.prefersDarkText(red: 1, green: 1, blue: 1))
        #expect(!LabelLayout.prefersDarkText(red: 0.36, green: 0.42, blue: 0.75))
        #expect(!LabelLayout.prefersDarkText(red: 0, green: 0, blue: 0))
    }

    @Test func onlyStylesWithRoomShowTheDetailLine() throws {
        let agent = try #require(Agent(row: ["id": "b", "program": "claude", "cwd": "/x/app", "title": "Fix", "state": "done"]))
        for style in LabelStyle.allCases {
            let text = LabelPainter.text(style, agent: agent, detail: agent.detail, body: .red).string
            #expect(text.hasPrefix(style == .pixel ? "\u{FFFC}Fix" : "✓ Fix"))
            #expect(text.contains("\n") == style.showsDetail)
        }
    }
}
