import AppKit

let ground: CGFloat = 4
let labelRow: CGFloat = 30
let labelLevels = 3

struct Particle {
    var x, y, vx, vy: CGFloat
    var life = 0.0
    let lifetime: Double
    let color: NSColor
    let size: CGFloat
}

final class PondView: NSView {
    let scale: CGFloat
    var settings: Settings
    private var critters: [Critter]
    private var director: Director
    var crabs: [String: Crab] = [:]
    var order: [String] = []
    var acts: [Act] = []
    var particles: [Particle] = []
    private var last = Date()
    private var timer: Timer?
    private var delay = 0.0
    private(set) var paused = false
    let sprites = CALayer()
    let dozes = CALayer()
    let effects = Canvas()
    let labelLayers = CALayer()
    private let frogLayer = CALayer()
    var parts: [String: Parts] = [:]
    var frog: UpdateFrog?

    override var isFlipped: Bool { false }

    /// The strip's width less the update frog's corner, capped at half the strip.
    var walkWidth: CGFloat {
        bounds.width - min(frog?.reserved(px: scale) ?? 0, bounds.width / 2)
    }

    /// Tall enough for a drop from on high and three rows of labels over the tallest critter at double size.
    nonisolated static func height(scale: CGFloat) -> CGFloat {
        let tallest = CGFloat(Critter.all.map(\.height).max() ?? 16) * scale * 2
        return max(tallest + 14 + labelRow * CGFloat(labelLevels) + 12, ground + tallest * (Motion.dropHeight + 1)) + 4
    }

    init(frame: NSRect, settings: Settings, launch: Date) {
        scale = settings.scale
        self.settings = settings
        critters = Critter.select(settings.critters)
        director = Director(launch: launch.timeIntervalSinceReferenceDate, interval: settings.interactionInterval)
        super.init(frame: frame)
        let root = CALayer()
        root.delegate = Quiet.shared
        layer = root
        wantsLayer = true
        sprites.frame = CGRect(x: 0, y: ground, width: frame.width, height: frame.height - ground)
        sprites.masksToBounds = true
        for holder in [dozes, frogLayer, labelLayers] { holder.frame = bounds }
        for holder in [sprites, dozes, frogLayer, effects, labelLayers] {
            holder.delegate = Quiet.shared
            root.addSublayer(holder)
        }
        effects.isHidden = true
        effects.paint = { [weak self] ctx in self?.paintEffects(ctx) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ agents: [Agent], settings: Settings) {
        if settings.critters != self.settings.critters {
            critters = Critter.select(settings.critters)
            for crab in crabs.values {
                crab.use(critters)
                crab.x = min(max(crab.x, 0), max(walkWidth - crab.width, 0))
            }
        }
        if settings.labels != self.settings.labels {
            crabs.values.forEach { $0.label = nil }
        }
        self.settings = settings
        director.interval = settings.interactionInterval
        let ids = Set(agents.map(\.id))
        var arrivals = 0
        for agent in agents {
            if let crab = crabs[agent.id] {
                crab.agent = agent
                if crab.stage == .digging { crab.dropIn() }
            } else {
                let crab = Crab(agent: agent, critters: critters, px: scale, delay: Double(arrivals) * 0.18)
                _ = crab.resize(pixelSize(crab))
                let room = max(walkWidth - crab.width, 1)
                let spots = (0..<Crowding.landingTries(elbowRoom: settings.elbowRoom)).map { _ in CGFloat.random(in: 0...room) }
                let others = crabs.values.filter { $0.stage != .digging }.map { $0.x + $0.width / 2 }
                crab.x = Crowding.roomiest(spots, width: crab.width, others: others) ?? spots[0]
                crabs[agent.id] = crab
                order.append(agent.id)
                arrivals += 1
            }
        }
        for (id, crab) in crabs where !ids.contains(id) && crab.stage != .digging {
            crab.stage = .digging
            crab.stageTime = 0
        }
        if !crabs.isEmpty { start() }
    }

    /// Shows the update frog with this message, or takes it away for nil.
    func show(_ notice: UpdateNotice?) {
        guard let notice else {
            frog?.layer.removeFromSuperlayer()
            frog = nil
            return
        }
        if let frog {
            frog.notice = notice
        } else {
            let frog = UpdateFrog(notice: notice)
            frog.layer.frame = bounds
            frog.layer.opacity = 0
            frogLayer.addSublayer(frog.layer)
            self.frog = frog
            for crab in crabs.values { crab.x = min(crab.x, max(walkWidth - crab.width, 0)) }
        }
        start()
    }

    private func pixelSize(_ crab: Crab) -> CGFloat {
        Sizing.pixelSize(scale: scale, settings.size, tokens: crab.agent.contextTokens,
                         sizeTokens: settings.sizeTokens, random: crab.personality.randomSize)
    }

    /// Stops all animation while the strip can't be seen, and picks up where it left off after.
    func setPaused(_ paused: Bool) {
        guard paused != self.paused else { return }
        self.paused = paused
        if paused {
            timer?.invalidate()
            timer = nil
        } else if !crabs.isEmpty || !particles.isEmpty || frog != nil {
            start()
        }
    }

    private func start() {
        guard !paused, timer == nil || delay != frameTime else { return }
        if timer == nil { last = Date() }
        schedule(frameTime)
    }

    private func schedule(_ delay: Double) {
        timer?.invalidate()
        self.delay = delay
        let t = Timer(timeInterval: delay, repeats: delay == frameTime) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        if delay > frameTime { t.tolerance = 0.02 }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private var frameTime: Double { 1 / settings.fps }

    private func moving(_ crab: Crab) -> Bool {
        crab.stageTime < 0 || crab.stage != .walking || crab.act != nil || crab.grow > 0 || crab.agent.state != .idle
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), Pacing.maxStep(after: delay))
        last = now
        let dropTime = settings.arrivals ? Motion.dropTotal : Motion.fade
        let digTime = settings.arrivals ? Motion.dig : Motion.fade
        frog?.clock += dt
        var gone: [String] = []
        let neighbours = crabs.values.filter { $0.stage != .digging }
        for (id, crab) in crabs {
            crab.clock += dt
            crab.stageTime += dt
            crab.grow = max(0, crab.grow - dt)
            let centre = crab.x + crab.width / 2
            if crab.resize(pixelSize(crab)) {
                crab.x = min(max(crab.x, 0), max(walkWidth - crab.width, 0))
                if crab.stage == .walking {
                    crab.grow = Sizing.squash
                    puff(at: centre, count: 4, sand: false, size: crab.px)
                }
            }
            switch crab.stage {
            case .dropping:
                if settings.arrivals && crab.stageTime >= Motion.fall && !crab.landed {
                    crab.landed = true
                    puff(at: crab.x + crab.width / 2, count: 8, sand: false, size: crab.px)
                }
                if crab.stageTime >= dropTime { crab.stage = .walking }
            case .digging:
                if settings.arrivals && crab.stageTime > 0 && Double.random(in: 0...1) < dt * 22 {
                    puff(at: crab.x + crab.width / 2, count: 2, sand: true, size: crab.px)
                }
                if crab.stageTime >= digTime { gone.append(id) }
            case .walking:
                break
            }
            if now > crab.nextQuirk {
                crab.quirkUntil = now.addingTimeInterval(.random(in: 1.2...3.5))
                crab.nextQuirk = now.addingTimeInterval(.random(in: 6...16))
            }
            crab.pace = Pace.factor(px: crab.px, scale: CGFloat(settings.scale), speed: CGFloat(settings.speed), sizeSpeed: settings.sizeSpeed)
            let speed = crab.speed
            guard speed > 0 else { continue }
            let pressure = Crowding.pressure(crab.walker, among: neighbours.filter { $0 !== crab }.map(\.walker))
            let early = Double.random(in: 0..<1) < Crowding.earlyTurnChance(pressure: pressure, elbowRoom: settings.elbowRoom, dt: dt)
            if now > crab.nextTurn || early {
                if early || Double.random(in: 0..<1) >= Crowding.skipChance(pressure: pressure, elbowRoom: settings.elbowRoom) {
                    crab.dir = -crab.dir
                }
                crab.nextTurn = now.addingTimeInterval(.random(in: crab.personality.turnRange))
            }
            crab.x += crab.dir * speed * CGFloat(dt)
            keepInside(crab)
        }
        tickActs(dt, now: now)
        for id in gone {
            crabs[id] = nil
            Sprites.forget(id)
            order.removeAll { $0 == id }
        }
        particles = particles.compactMap { p in
            var p = p
            p.life += dt
            guard p.life < p.lifetime else { return nil }
            p.vy -= 380 * CGFloat(dt)
            p.x += p.vx * CGFloat(dt)
            p.y += p.vy * CGFloat(dt)
            return p
        }
        render()
        let busy = !particles.isEmpty || !acts.isEmpty || crabs.values.contains(where: moving)
        let dozing = crabs.values.filter { $0.agent.state == .idle }.map(\.clock)
        if let next = Pacing.delay(moving: busy, dozing: dozing, floating: frog != nil, frame: frameTime) {
            if next != delay || !(timer?.isValid ?? false) { schedule(next) }
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private func keepInside(_ crab: Crab) {
        let room = max(walkWidth - crab.width, 0)
        if crab.x <= 0 { crab.x = 0; crab.dir = 1 }
        if crab.x >= room { crab.x = room; crab.dir = -1 }
    }

    private func tickActs(_ dt: Double, now: Date) {
        for act in acts {
            act.t += dt
            let broken = act.crabs.contains { $0.stage != .walking }
            for (i, crab) in act.crabs.enumerated() where !broken {
                crab.x = act.starts[i] + act.beat(i).dx
                crab.x = min(max(crab.x, 0), max(walkWidth - crab.width, 0))
            }
            if act.kind == .scuffle && Choreography.cloud.contains(act.t) && Double.random(in: 0...1) < dt * 14 {
                burst(act)
            }
            guard act.done || broken else { continue }
            if act.kind == .scuffle && !broken {
                let (left, right) = act.crabs[0].x < act.crabs[1].x ? (act.crabs[0], act.crabs[1]) : (act.crabs[1], act.crabs[0])
                left.dir = -1
                right.dir = 1
                for crab in act.crabs {
                    crab.nextTurn = now.addingTimeInterval(.random(in: crab.personality.turnRange))
                }
            }
            act.crabs.forEach { $0.act = nil }
        }
        acts.removeAll { $0.crabs.allSatisfy { $0.act == nil } }

        let time = now.timeIntervalSinceReferenceDate
        guard director.canStart(at: time) else { return }
        let walking = order.compactMap { crabs[$0] }.filter { $0.speed > 0 }
        let kinds = Interaction.pairs.filter(settings.interactions.contains)
        if let kind = kinds.randomElement() {
            for (i, a) in walking.enumerated() {
                if let b = walking[(i + 1)...].first(where: { Walker.canMeet(a.walker, $0.walker) }) {
                    begin(kind, [a, b])
                    director.started(at: time)
                    return
                }
            }
        }
        guard director.danceDue(at: time) else { return }
        if settings.interactions.contains(.dance), let dancer = walking.filter({ $0.agent.state == .done }).randomElement() {
            begin(.dance, [dancer])
            director.started(at: time)
        } else {
            director.noDance(at: time)
        }
    }

    private func begin(_ kind: Interaction, _ party: [Crab]) {
        let act = Act(kind, party)
        party.forEach { $0.act = act }
        acts.append(act)
    }

    private func puff(at x: CGFloat, count: Int, sand: Bool, size: CGFloat) {
        let sandColors = [NSColor(hex: 0xC9A86A), NSColor(hex: 0xB08D52), NSColor(hex: 0xDCC08A)]
        for i in 0..<count {
            let side: CGFloat = Bool.random() ? -1 : 1
            particles.append(Particle(
                x: x + side * .random(in: 0...10), y: ground + 2,
                vx: side * .random(in: 20...80), vy: .random(in: 30...(sand ? 140 : 80)),
                lifetime: .random(in: 0.4...0.9),
                color: sand ? sandColors[i % 3] : NSColor(white: 0.93, alpha: 0.8),
                size: size * (Double.random(in: 0...1) < 0.3 ? 2 : 1)
            ))
        }
    }

    /// Bits of the two critters' colours flying out of the fight cloud.
    private func burst(_ act: Act) {
        let cloud = cloudRect(act)
        let side: CGFloat = Bool.random() ? -1 : 1
        let crab = act.crabs.randomElement()!
        for _ in 0..<3 {
            particles.append(Particle(
                x: cloud.midX + side * cloud.width / 2 * .random(in: 0.6...0.9),
                y: cloud.minY + cloud.height * .random(in: 0.3...0.8),
                vx: side * .random(in: 50...130), vy: .random(in: 40...150),
                lifetime: .random(in: 0.3...0.6), color: crab.body, size: crab.px
            ))
        }
    }

    func cloudRect(_ act: Act) -> CGRect {
        let a = act.crabs[0], b = act.crabs[1]
        let centre = (a.x + a.width / 2 + b.x + b.width / 2) / 2
        let width = 1.3 * (a.width + b.width)
        let height = max(a.height, b.height) * 1.15
        return CGRect(x: centre - width / 2, y: ground, width: width, height: height)
    }

    var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        effects.contentsScale = backingScale
        parts.values.forEach { $0.reset() }
        frog?.reset()
        if !crabs.isEmpty || frog != nil { render() }
    }
}
