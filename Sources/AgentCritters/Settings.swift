import Foundation

/// Everything the user can set with `defaults write net.jamesbrooks.agent-critters`; bad values fall back to the default.
struct Settings: Equatable {
    enum Displays: String { case main, portrait, all }
    enum Spread: String { case mirror, split }
    enum Mode: String { case simple, village }
    enum VillageDisplay: String { case main, widest }

    var displays = Displays.main
    var spread = Spread.mirror
    var critters = ["crabs"]
    var labels = LabelStyle.hush
    var labelMarks = LabelMarks.glyph
    var interactions = Set(Interaction.allCases)
    var interactionInterval = 20.0
    var scale = 3.0
    var size = SizeMode.context
    var sizeTokens = 200_000
    var labelTokens = true
    var speed = 1.0
    var sizeSpeed = true
    var elbowRoom = 0.3
    var pollInterval = 2.0
    var fps = 30.0
    var arrivals = true
    var activity = ActivityMode.off
    var activityModel = ActivityModel.same
    var activityInterval = 300.0
    var activityWords = 5
    var labelFocus = LabelFocus.title
    var autoUpdate = false
    var mode = Mode.simple
    var villageDayEnd = 4
    var villageKey: String? = "ctrl+opt+v"
    var villageDisplay = VillageDisplay.main
    var villageExtras = false

    init() {}

    init(_ value: (String) -> Any?) {
        func text(_ key: String) -> String? {
            switch value(key) {
            case let s as String: return s.trimmingCharacters(in: .whitespaces).lowercased()
            case let n as NSNumber: return n.stringValue
            default: return nil
            }
        }
        func list(_ key: String) -> [String]? {
            let items = text(key)?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return items?.isEmpty == false ? items : nil
        }
        func number(_ key: String, in range: ClosedRange<Double>) -> Double? {
            text(key).flatMap(Double.init).flatMap { range.contains($0) ? $0 : nil }
        }

        if let v = text("displays").flatMap(Displays.init) { displays = v }
        if let v = text("spread").flatMap(Spread.init) { spread = v }
        if let v = list("critters") { critters = v }
        if let v = text("labels").flatMap(LabelStyle.init) { labels = v }
        if let v = text("labelMarks").flatMap(LabelMarks.init) { labelMarks = v }
        if let names = list("interactions") {
            let chosen = Set(names.compactMap(Interaction.init))
            if names == ["none"] { interactions = [] } else if !chosen.isEmpty { interactions = chosen }
        }
        if let v = number("interactionInterval", in: 5...3600) { interactionInterval = v }
        if let v = number("scale", in: 2...5) { scale = v.rounded() }
        if let v = text("size").flatMap(SizeMode.init) { size = v }
        if let v = number("sizeTokens", in: 10_000...2_000_000) { sizeTokens = Int(v) }
        if let v = number("pollInterval", in: 1...30) { pollInterval = v }
        if let v = number("speed", in: 0.25...4) { speed = v }
        switch text("sizeSpeed") {
        case "false", "no", "0": sizeSpeed = false
        default: sizeSpeed = true
        }
        if let v = number("elbowRoom", in: 0...1) { elbowRoom = v }
        if let v = number("fps", in: 10...120) { fps = v.rounded() }
        switch text("labelTokens") {
        case "false", "no", "0": labelTokens = false
        default: labelTokens = true
        }
        if let v = text("activity").flatMap(ActivityMode.init) { activity = v }
        if let v = text("activityModel").flatMap(ActivityModel.init) { activityModel = v }
        if let v = number("activityInterval", in: 60...3600) { activityInterval = v }
        if let v = number("activityWords", in: 2...8) { activityWords = Int(v.rounded()) }
        if let v = text("labelFocus").flatMap(LabelFocus.init) { labelFocus = v }
        switch text("arrivals") {
        case "false", "no", "0": arrivals = false
        default: arrivals = true
        }
        if let v = text("mode").flatMap(Mode.init) { mode = v }
        if let v = number("villageDayEnd", in: 0...12) { villageDayEnd = Int(v.rounded()) }
        if let v = text("villageDisplay").flatMap(VillageDisplay.init) { villageDisplay = v }
        if let v = text("villageKey")?.replacingOccurrences(of: " ", with: "") {
            if v == "none" { villageKey = nil } else if HotKey.parse(v) != nil { villageKey = v }
        }
        switch text("villageExtras") {
        case "true", "yes", "1": villageExtras = true
        default: villageExtras = false
        }
        switch text("autoUpdate") {
        case "true", "yes", "1": autoUpdate = true
        default: autoUpdate = false
        }
    }

    static func load(_ defaults: UserDefaults = .standard) -> Settings {
        Settings { defaults.object(forKey: $0) }
    }

    /// The settings that need the windows built again.
    var layout: [String] { [displays.rawValue, spread.rawValue, "\(scale)"] }
}
