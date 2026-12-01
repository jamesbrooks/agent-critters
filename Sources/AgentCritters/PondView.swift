import AppKit

private let ground: CGFloat = 4
private let labelRow: CGFloat = 30
private let labelLevels = 3

private final class Crab {
    enum Stage { case dropping, walking, digging }

    var agent: Agent
    private(set) var personality: Personality
    private(set) var width: CGFloat = 0
    private(set) var height: CGFloat = 0
    private(set) var px: CGFloat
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
        width = CGFloat(personality.critter.width) * px
        height = CGFloat(personality.critter.height) * px
    }

    /// Changes its pixel size around its centre; false when it's already that size.
    func resize(_ px: CGFloat) -> Bool {
        guard px != self.px else { return false }
        let centre = x + width / 2
        self.px = px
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

/// An interaction in progress between one or two critters.
private final class Act {
    let kind: Interaction
    let crabs: [Crab]
    let starts: [CGFloat]
    var t = 0.0
    var lead: Int
    var distance: CGFloat = 0

    init(_ kind: Interaction, _ crabs: [Crab]) {
        self.kind = kind
        self.crabs = crabs
        starts = crabs.map(\.x)
        lead = Int.random(in: 0..<crabs.count)
        if kind == .leapfrog, crabs.count == 2 {
            if crabs[0].speed != crabs[1].speed { lead = crabs[0].speed > crabs[1].speed ? 0 : 1 }
            distance = Walker.leapDistance(jumper: crabs[lead].walker, over: crabs[1 - lead].walker)
        }
    }

    var done: Bool { t >= kind.duration }

    func beat(_ i: Int) -> Beat {
        switch kind {
        case .scuffle:
            let away: CGFloat = crabs[i].x < crabs[1 - i].x ? -1 : 1
            return Choreography.scuffle(at: t, loser: i == lead, away: away, size: crabs[i].size)
        case .wave: return Choreography.wave(at: t)
        case .leapfrog:
            let other = crabs[1 - lead]
            return i == lead ? Choreography.leap(at: t, distance: distance, peak: other.height * 1.2) : Choreography.duck(at: t)
        case .dance: return Choreography.dance(at: t, size: crabs[i].size)
        }
    }
}

private struct Particle {
    var x, y, vx, vy: CGFloat
    var life = 0.0
    let lifetime: Double
    let color: NSColor
    let size: CGFloat
}

final class PondView: NSView {
    private let scale: CGFloat
    private var settings: Settings
    private var critters: [Critter]
    private var director: Director
    private var crabs: [String: Crab] = [:]
    private var order: [String] = []
    private var acts: [Act] = []
    private var particles: [Particle] = []
    private var last = Date()
    private var timer: Timer?
    private var delay = 0.0
    private(set) var paused = false
    private let sprites = CALayer()
    private let dozes = CALayer()
    private let effects = Canvas()
    private let labelLayers = CALayer()
    private let frogLayer = CALayer()
    private var parts: [String: Parts] = [:]
    private var frog: UpdateFrog?

    override var isFlipped: Bool { false }

    /// The strip's width less the update frog's corner, capped at half the strip.
    private var walkWidth: CGFloat {
        bounds.width - min(frog?.reserved(px: scale) ?? 0, bounds.width / 2)
    }

    /// Tall enough for a drop from on high and three rows of labels over the tallest critter at double size.
    static func height(scale: CGFloat) -> CGFloat {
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

    private func cloudRect(_ act: Act) -> CGRect {
        let a = act.crabs[0], b = act.crabs[1]
        let centre = (a.x + a.width / 2 + b.x + b.width / 2) / 2
        let width = 1.3 * (a.width + b.width)
        let height = max(a.height, b.height) * 1.15
        return CGRect(x: centre - width / 2, y: ground, width: width, height: height)
    }

    // MARK: Drawing

    private var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        effects.contentsScale = backingScale
        parts.values.forEach { $0.reset() }
        frog?.reset()
        if !crabs.isEmpty || frog != nil { render() }
    }

    private func snap(_ v: CGFloat) -> CGFloat {
        (v * backingScale).rounded() / backingScale
    }

    /// Moves each critter's layers to this moment; the window server composites them, so nothing is redrawn but effects.
    private func render() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (id, part) in parts where crabs[id] == nil {
            part.remove()
            parts[id] = nil
        }
        var labelled: [(crab: Crab, pose: Pose)] = []
        for id in order {
            guard let crab = crabs[id] else { continue }
            let part = parts[id] ?? makeParts(id)
            guard crab.stageTime >= 0 else {
                part.hideAll()
                continue
            }
            let pose = self.pose(crab)
            renderCrab(crab, pose: pose, part)
            if settings.labels != .none && pose.motion.labelAlpha > 0 {
                labelled.append((crab, pose))
            } else {
                part.set(part.label, hidden: true)
                part.set(part.line, hidden: true)
            }
        }
        renderLabels(labelled)
        renderEffects()
        frog?.render(width: bounds.width, ground: ground, px: scale, backing: backingScale)
    }

    private func makeParts(_ id: String) -> Parts {
        let part = Parts()
        sprites.addSublayer(part.body)
        dozes.addSublayer(part.zzz)
        labelLayers.addSublayer(part.line)
        labelLayers.addSublayer(part.label)
        parts[id] = part
        return part
    }

    private func renderCrab(_ crab: Crab, pose: Pose, _ part: Parts) {
        let m = pose.motion
        let w = crab.width * m.squashX
        let h = crab.height * m.squashY * pose.squashY
        let alpha = (crab.agent.state == .idle ? 0.6 : 1) * m.alpha
        let body = part.body
        part.set(body, hidden: pose.hidden)
        part.set(body, frame: CGRect(x: crab.x + pose.dx + (crab.width - w) / 2, y: pose.rise, width: w, height: h), slot: 0)
        part.set(body, opacity: alpha, slot: 0)
        if part.key != pose.key || part.size != CGSize(width: w, height: h) {
            if part.key != pose.key { body.contents = Sprites.image(pose.key, personality: crab.personality) }
            var fit = CGAffineTransform(scaleX: w / CGFloat(crab.personality.critter.width),
                                        y: h / CGFloat(crab.personality.critter.height))
            body.shadowPath = Sprites.outline(pose.key, personality: crab.personality).copy(using: &fit)
            part.key = pose.key
            part.size = CGSize(width: w, height: h)
        }
        guard crab.agent.state == .idle && m.labelAlpha > 0 else {
            part.set(part.zzz, hidden: true)
            return
        }
        let z = Int(crab.clock / 0.8) % 3
        let zzz = Self.zzzImage(z + 1, scale: backingScale)
        if part.zzzCount != z + 1 {
            part.zzz.contents = zzz.image
            part.zzzCount = z + 1
        }
        let origin = CGPoint(x: snap(crab.x + crab.width - 4), y: snap(ground + crab.height - 2 + CGFloat(z) * 3 * crab.size))
        part.set(part.zzz, hidden: false)
        part.set(part.zzz, frame: CGRect(origin: origin, size: zzz.size), slot: 1)
        part.set(part.zzz, opacity: 0.7 * alpha * m.labelAlpha, slot: 1)
    }

    private static var zzzImages: [String: (image: CGImage, size: CGSize)] = [:]

    private static func zzzImage(_ count: Int, scale: CGFloat) -> (image: CGImage, size: CGSize) {
        let key = "\(count)@\(scale)"
        if let hit = zzzImages[key] { return hit }
        let text = NSAttributedString(string: String(repeating: "z", count: count), attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .bold),
            .foregroundColor: NSColor.white,
        ])
        let hit = (textImage(text, scale: scale), text.size())
        zzzImages[key] = hit
        return hit
    }

    private static func textImage(_ text: NSAttributedString, scale: CGFloat) -> CGImage {
        let size = text.size()
        let ctx = CGContext(data: nil, width: max(1, Int((size.width * scale).rounded(.up))),
                            height: max(1, Int((size.height * scale).rounded(.up))), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        text.draw(at: .zero)
        NSGraphicsContext.current = saved
        return ctx.makeImage()!
    }

    private func renderEffects() {
        var rect = CGRect.null
        for act in acts {
            let left = act.crabs.map(\.x).min() ?? 0
            let span = (act.crabs.map { $0.x + $0.width }.max() ?? 0) - left
            let tall = act.crabs.map(\.height).max() ?? 0
            rect = rect.union(CGRect(x: left - span - 24, y: 0, width: 3 * span + 48, height: ground + tall * 2 + 60))
        }
        for p in particles {
            rect = rect.union(CGRect(x: p.x - 2, y: p.y - 2, width: p.size + 4, height: p.size + 4))
        }
        rect = rect.isNull ? rect : rect.intersection(bounds).integral
        guard !rect.isNull, !rect.isEmpty else {
            if !effects.isHidden {
                effects.isHidden = true
                effects.contents = nil
            }
            return
        }
        effects.isHidden = false
        if effects.frame != rect { effects.frame = rect }
        effects.setNeedsDisplay()
    }

    private func paintEffects(_ ctx: CGContext) {
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        defer { NSGraphicsContext.current = saved }
        ctx.interpolationQuality = .none
        ctx.translateBy(x: -effects.frame.minX, y: -effects.frame.minY)
        for act in acts { drawEffects(act, in: ctx) }
        for p in particles {
            p.color.withAlphaComponent(CGFloat(1 - p.life / p.lifetime)).setFill()
            NSRect(x: p.x.rounded(), y: p.y.rounded(), width: p.size, height: p.size).fill()
        }
    }

    private struct Pose {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var lift: CGFloat = 0
        var squashY: CGFloat = 1
        var hidden = false
        var key: Sprites.Key
        var motion = Motion.Frame()

        /// Labels follow drops and digs only, so an interaction hop can't push one into the row above.
        var labelRise: CGFloat { motion.lift - motion.sink }
        var rise: CGFloat { dy + lift + labelRise }
    }

    private func pose(_ crab: Crab) -> Pose {
        let t = crab.clock
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var walk = 0
        var raised = false
        var eyesShut = false
        let s = crab.size
        let pace = Double(crab.speed / (42 * s))
        let frames = crab.personality.critter.walk.count
        switch crab.agent.state {
        case .working, .done:
            if pace > 0 {
                walk = Int(t / (0.12 / max(pace, 0.3))) % frames
            }
            if crab.agent.state == .working {
                dy = walk % 2 == 0 ? 0 : crab.px
                raised = Int(t / 0.5) % 2 == 0
            }
            if crab.personality.quirk == .hopper && crab.quirkActive {
                dy += abs(sin(t * 7)) * 8 * s
            }
            if crab.personality.quirk == .sightseer && crab.quirkActive {
                raised = Int(t / 0.4) % 2 == 0
            }
        case .idle:
            eyesShut = true
        case .blocked:
            dy = abs(sin(t * 5)) * 10 * s
            raised = Int(t / 0.25) % 2 == 0
        case .error:
            dx = sin(t * 40) * 1.5
            raised = true
        }
        var motion = Motion.Frame()
        var squashY: CGFloat = 1
        var lift: CGFloat = 0
        var hidden = false
        switch crab.stage {
        case .dropping:
            motion = settings.arrivals ? Motion.drop(at: crab.stageTime, height: crab.height) : Motion.fadeIn(at: crab.stageTime)
            dy = 0
            walk = 0
            raised = motion.clawsUp
        case .digging:
            guard settings.arrivals else {
                motion = Motion.fadeOut(at: crab.stageTime)
                break
            }
            motion = Motion.dig(at: crab.stageTime, height: crab.height)
            dy = 0
            dx = sin(t * 60) * 1.5
            walk = Int(t / 0.06) % frames
            raised = Int(t / 0.08) % 2 == 0
        case .walking:
            if let act = crab.act, let i = act.crabs.firstIndex(where: { $0 === crab }) {
                let beat = act.beat(i)
                dx = 0
                dy = 0
                lift = beat.lift
                walk = 0
                raised = beat.raised
                squashY = beat.squashY
                hidden = beat.hidden
            }
        }
        if crab.grow > 0 {
            let squash = Sizing.squash(remaining: crab.grow)
            motion.squashX *= squash.x
            motion.squashY *= squash.y
        }
        let flipped = crab.personality.critter.facesWalk && crab.dir > 0
        let key = Sprites.Key(id: crab.agent.id, critter: crab.personality.critter.id, walk: walk, raised: raised, eyesShut: eyesShut, flipped: flipped)
        return Pose(dx: dx, dy: dy, lift: lift, squashY: squashY, hidden: hidden, key: key, motion: motion)
    }

    private func drawEffects(_ act: Act, in ctx: CGContext) {
        let t = act.t
        switch act.kind {
        case .scuffle:
            if Choreography.cloud.contains(t) { drawCloud(act, in: ctx) }
            if Choreography.dizzy.contains(t) {
                let crab = act.crabs[act.lead]
                let centre = crab.x + crab.width / 2
                for i in 0..<3 {
                    let angle = t * 7 + Double(i) * 2 * .pi / 3
                    let point = CGPoint(x: centre + CGFloat(cos(angle)) * crab.width * 0.35 - 4,
                                        y: ground + crab.height + 1 + CGFloat(sin(angle)) * 3 * crab.size)
                    symbol("✦", at: point, size: 9, color: NSColor(hex: 0xFFC83D).withAlphaComponent(0.75 + 0.25 * CGFloat(sin(angle))))
                }
            }
        case .wave:
            guard let heart = Choreography.heart(at: t) else { return }
            let a = act.crabs[0], b = act.crabs[1]
            let centre = (a.x + a.width / 2 + b.x + b.width / 2) / 2
            symbol("♥", at: CGPoint(x: centre - 5, y: ground + max(a.height, b.height) * 0.7 + heart.rise * max(a.size, b.size)),
                   size: 12, color: NSColor(hex: 0xFF6FB5).withAlphaComponent(heart.alpha))
        case .dance:
            let crab = act.crabs[0]
            for note in Choreography.notes(at: t) {
                symbol("♪", at: CGPoint(x: crab.x + crab.width / 2 - 4 + note.dx * 2 * crab.size, y: ground + crab.height + note.rise * crab.size),
                       size: 12, color: NSColor.white.withAlphaComponent(0.9 * note.alpha))
            }
        case .leapfrog:
            break
        }
    }

    private func symbol(_ s: String, at point: CGPoint, size: CGFloat, color: NSColor) {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 2
        (s as NSString).draw(at: point, withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: color,
            .shadow: shadow,
        ])
    }

    /// A jittering heap of pixel puffs with stars popping off its edge.
    private func drawCloud(_ act: Act, in ctx: CGContext) {
        let rect = cloudRect(act)
        let scale = act.crabs.map(\.px).max() ?? self.scale
        var rng = SeededRandom(seed: "cloud\(Int(act.t / 0.07))")
        let count = 7
        let radius = max(3, Int(rect.height * 0.36 / scale))
        for i in 0..<count {
            let k = CGFloat(i) / CGFloat(count - 1)
            let r = radius + Int.random(in: -1...1, using: &rng)
            let size = CGFloat(r * 2 + 1) * scale
            let cx = rect.minX + size / 2 + k * (rect.width - size) + CGFloat(Int.random(in: -1...1, using: &rng)) * scale
            let cy = rect.minY + rect.height * (i % 2 == 0 ? 0.42 : 0.62) + CGFloat(Int.random(in: -1...1, using: &rng)) * scale
            ctx.draw(Self.puffImage(r), in: CGRect(x: (cx - size / 2).rounded(), y: (cy - size / 2).rounded(), width: size, height: size))
        }
        for _ in 0..<3 {
            let angle = Double.random(in: 0..<(2 * .pi), using: &rng)
            let point = CGPoint(x: rect.midX + CGFloat(cos(angle)) * rect.width * 0.5 - 4,
                                y: rect.minY + rect.height * 0.55 + CGFloat(sin(angle)) * rect.height * 0.6)
            symbol("✦", at: point, size: CGFloat.random(in: 8...12, using: &rng), color: NSColor(hex: 0xFFC83D))
        }
    }

    private static var puffs: [Int: CGImage] = [:]

    private static func puffImage(_ r: Int) -> CGImage {
        if let hit = puffs[r] { return hit }
        let n = r * 2 + 1
        let rows = (0..<n).map { y in
            String((0..<n).map { x -> Character in
                let dx = Double(x - r), dy = Double(y - r)
                let d = (dx * dx + dy * dy).squareRoot()
                guard d <= Double(r) + 0.3 else { return "." }
                return dx + dy > Double(r) * 0.7 ? "S" : "W"
            })
        }
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                ctx.setFillColor(NSColor(hex: ch == "W" ? 0xF2F2F2 : 0xC9CED6).cgColor)
                ctx.fill(CGRect(x: x, y: n - 1 - y, width: 1, height: 1))
            }
        }
        let image = ctx.makeImage()!
        puffs[r] = image
        return image
    }

    private func renderLabels(_ visible: [(crab: Crab, pose: Pose)]) {
        guard !visible.isEmpty else { return }
        let style = settings.labels
        let sorted = visible.sorted { $0.crab.x < $1.crab.x }
        let labels = sorted.map { crab, _ -> (key: String, text: NSAttributedString, size: CGSize) in
            let detail = crab.agent.detail(tokens: settings.labelTokens)
            let key = "\(style)|\(settings.labelFocus)|\(settings.labelMarks)|\(crab.agent.shortTitle)|\(crab.agent.state)|\(detail)|\(crab.agent.activity ?? "")|\(crab.personality.critter.id)"
            if let cached = crab.label, cached.key == key { return cached }
            let text = LabelPainter.text(style, agent: crab.agent, detail: detail, body: crab.body, focus: settings.labelFocus,
                                         marks: settings.labelMarks)
            let size = text.size()
            let box = CGSize(width: ceil(size.width) + style.padding.width, height: ceil(size.height) + style.padding.height)
            crab.label = (key, text, box)
            return (key, text, box)
        }
        let spans = zip(sorted, labels).map { item, label in
            (x: LabelLayout.boxX(centre: item.crab.x + item.crab.width / 2, width: label.size.width, stripWidth: walkWidth), width: label.size.width)
        }
        let tallest = visible.map(\.crab.height).max() ?? 14 * scale
        let base = ground + tallest + (style == .bubble ? 12 : 8)
        let tallestLabel = labels.map(\.size.height).max() ?? 0
        let pitch = LabelLayout.pitch(tallest: tallestLabel, row: labelRow)
        let rows = max(labelLevels, Int((bounds.height - base - tallestLabel) / pitch) + 1)
        let levels = LabelLayout.levels(for: spans, count: rows)
        let pad = LabelPainter.imagePad
        for (k, i) in sorted.indices.sorted(by: { levels[$0] > levels[$1] }).enumerated() {
            let (crab, pose) = sorted[i]
            guard let part = parts[crab.agent.id] else { continue }
            let box = CGRect(x: snap(spans[i].x), y: snap(base + CGFloat(levels[i]) * pitch + pose.labelRise),
                             width: labels[i].size.width, height: labels[i].size.height)
            let anchor = CGPoint(x: crab.x + crab.width / 2, y: ground + pose.rise + crab.height * pose.squashY)
            let tail = style == .bubble ? (LabelLayout.tailX(centre: anchor.x, box: box) - box.minX) : 0
            let imageKey = "\(labels[i].key)|\((tail * 2).rounded())|\(backingScale)"
            if part.labelKey != imageKey {
                part.label.contents = LabelPainter.image(style, text: labels[i].text, size: box.size, tailX: tail,
                                                         body: crab.body, scale: backingScale, state: crab.agent.state)
                part.labelKey = imageKey
            }
            let alpha = pose.motion.labelAlpha * (style.fadesIdle && crab.agent.state == .idle ? 0.55 : 1)
            part.set(part.label, hidden: false)
            part.set(part.label, frame: box.insetBy(dx: -pad, dy: -pad), slot: 2)
            part.set(part.label, opacity: alpha, slot: 2)
            part.label.zPosition = CGFloat(2 * k + 1)
            if let line = LabelPainter.line(style, box: box, level: levels[i], anchor: anchor) {
                if part.line.isHidden || part.lineSpec != line {
                    let path = CGMutablePath()
                    path.move(to: line.from)
                    path.addLine(to: line.to)
                    part.line.path = path
                    part.line.lineWidth = line.width
                    part.line.strokeColor = NSColor(hex: line.color).withAlphaComponent(line.alpha).cgColor
                    part.lineSpec = line
                }
                part.set(part.line, hidden: false)
                part.set(part.line, opacity: alpha, slot: 3)
                part.line.zPosition = CGFloat(2 * k)
            } else {
                part.set(part.line, hidden: true)
            }
        }
    }
}

/// Returns no animation for any change, so layers jump straight to each frame's values.
private final class Quiet: NSObject, CALayerDelegate, @unchecked Sendable {
    static let shared = Quiet()

    func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() }
}

/// A layer drawn with Core Graphics, for the short-lived effects.
private final class Canvas: CALayer {
    var paint: ((CGContext) -> Void)?

    override func draw(in ctx: CGContext) { paint?(ctx) }
}

/// One critter's layers, remembering what they show so unchanged values aren't sent to the window server again.
private final class Parts {
    let body = CALayer()
    let zzz = CALayer()
    let label = CALayer()
    let line = CAShapeLayer()
    var key: Sprites.Key?
    var size = CGSize.zero
    var zzzCount = 0
    var labelKey = ""
    var lineSpec: LabelPainter.Line?
    private var frames = [CGRect](repeating: .null, count: 4)
    private var opacities = [CGFloat](repeating: -1, count: 4)

    init() {
        for layer in [body, zzz, label, line] {
            layer.delegate = Quiet.shared
            layer.isHidden = true
        }
        body.magnificationFilter = .nearest
        body.shadowColor = NSColor.black.cgColor
        body.shadowOpacity = 0.35
        body.shadowOffset = CGSize(width: 0, height: -2)
        body.shadowRadius = 2
        line.fillColor = nil
        line.lineCap = .butt
    }

    func set(_ layer: CALayer, hidden: Bool) {
        if layer.isHidden != hidden { layer.isHidden = hidden }
    }

    func set(_ layer: CALayer, frame: CGRect, slot: Int) {
        guard frames[slot] != frame else { return }
        frames[slot] = frame
        layer.frame = frame
    }

    func set(_ layer: CALayer, opacity: CGFloat, slot: Int) {
        guard opacities[slot] != opacity else { return }
        opacities[slot] = opacity
        layer.opacity = Float(opacity)
    }

    func hideAll() {
        for layer in [body, zzz, label, line] { set(layer, hidden: true) }
    }

    /// Forgets the cached images, after the screen's scale changes.
    func reset() {
        zzzCount = 0
        labelKey = ""
    }

    func remove() {
        for layer in [body, zzz, label, line] { layer.removeFromSuperlayer() }
    }
}
