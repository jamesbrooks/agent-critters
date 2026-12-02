import AppKit

/// One agent's critter on the strip, in whichever design its personality picked.
final class Avatar {
    enum Stage { case dropping, walking, digging }

    var agent: Agent
    private(set) var personality: Personality
    private(set) var width: CGFloat = 0
    private(set) var height: CGFloat = 0
    private(set) var px: CGFloat
    private(set) var dot: CGFloat = 0
    private var backing: CGFloat = 2
    var grow = 0.0
    var x: CGFloat = 0
    var dir: CGFloat = Bool.random() ? 1 : -1
    var clock = Double.random(in: 0..<10)
    var stage = Stage.dropping
    var stageTime: Double
    var landed = false
    var nextTurn: Date
    var nextQuirk = Date().addingTimeInterval(.random(in: 4...12))
    var quirkUntil = Date.distantPast
    var act: Act?
    /// Where it's walking to sit at its clan's campfire, in village mode.
    var target: CGFloat?
    var facing: CGFloat = 1
    var travelling = false
    var seated = false
    var stateSince = Date()
    var label: (key: String, text: NSAttributedString, size: CGSize)?

    init(agent: Agent, critters: [Critter], px: CGFloat, delay: Double) {
        self.agent = agent
        self.px = px
        stageTime = -delay
        personality = Personality(id: agent.id, critters: critters)
        nextTurn = Date().addingTimeInterval(.random(in: personality.turnRange))
        measure()
    }

    func use(_ critters: [Critter]) {
        let next = Personality(id: agent.id, critters: critters)
        guard next.critter != personality.critter else { return }
        let centre = x + width / 2
        personality = next
        measure()
        x = centre - width / 2
    }

    private func measure() {
        dot = Sizing.dot(px: px, density: personality.critter.density, backing: backing)
        width = CGFloat(personality.critter.width) * dot
        height = CGFloat(personality.critter.height) * dot
    }

    /// Changes its pixel size around its centre; false when it's already that size.
    func resize(_ px: CGFloat, backing: CGFloat) -> Bool {
        guard px != self.px || backing != self.backing else { return false }
        let centre = x + width / 2
        self.px = px
        self.backing = backing
        measure()
        x = centre - width / 2
        return true
    }

    /// 1 at the default 3pt pixels, for distances that grow with the critter.
    var size: CGFloat { px / 3 }

    var body: NSColor {
        personality.critter.palette["B"].map { NSColor(hex: $0) } ?? personality.color
    }

    var quirkActive: Bool { Date() < quirkUntil }

    /// Set by the view from the speed settings and this critter's size.
    var pace: CGFloat = 1

    var speed: CGFloat {
        guard stage == .walking, act == nil else { return 0 }
        let base: CGFloat
        switch agent.state {
        case .working: base = 42
        case .done: base = 12
        default: return 0
        }
        switch personality.quirk {
        case .sightseer where quirkActive: return 0
        case .zoomer where quirkActive: return base * personality.speed * 2.4 * pace
        default: return base * personality.speed * pace
        }
    }

    var walker: Walker { Walker(x: x, width: width, dir: dir, speed: speed) }

    func dropIn() {
        stage = .dropping
        stageTime = 0
        landed = false
    }
}
