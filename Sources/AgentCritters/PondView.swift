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
    var avatars: [String: Avatar] = [:]
    var order: [String] = []
    var acts: [Act] = []
    var particles: [Particle] = []
    private var last = Date()
    private var timer: Timer?
    private var delay = 0.0
    private(set) var paused = false
    let backRow = CALayer()
    var backRowParts: [(part: BackRowPart, layer: CALayer, frame: Int)] = []
    var backRowKey: UInt64 = 0
    var seatedAt = -Double.infinity
    var flyers: [Flyer] = []
    let sprites = CALayer()
    let extras = CALayer()
    let dozes = CALayer()
    let effects = Canvas()
    let labelLayers = CALayer()
    private let frogLayer = CALayer()
    var parts: [String: Parts] = [:]
    var frog: UpdateFrog?
    /// Today's village in village mode, placed on the strip behind the critters.
    var village: Village?

    override var isFlipped: Bool { false }

    /// The strip's width less the update frog's corner, capped at half the strip.
    var walkWidth: CGFloat {
        bounds.width - min(frog?.reserved(px: scale) ?? 0, bounds.width / 2)
    }

    /// Tall enough for a drop from on high and three rows of labels over the tallest critter at double size.
    nonisolated static func height(scale: CGFloat, critters: [Critter] = Critter.all) -> CGFloat {
        let tallest = CGFloat(critters.map { Double($0.height) / $0.density }.max() ?? 16) * scale * 2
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
        for holder in [backRow, extras, dozes, frogLayer, labelLayers] { holder.frame = bounds }
        for holder in [backRow, sprites, extras, dozes, frogLayer, effects, labelLayers] {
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
            for avatar in avatars.values {
                avatar.use(critters)
                avatar.x = min(max(avatar.x, 0), max(walkWidth - avatar.width, 0))
            }
        }
        if settings.labels != self.settings.labels {
            avatars.values.forEach { $0.label = nil }
        }
        self.settings = settings
        director.interval = settings.interactionInterval
        let ids = Set(agents.map(\.id))
        var arrivals = 0
        for agent in agents {
            if let avatar = avatars[agent.id] {
                if avatar.agent.state != agent.state { avatar.stateSince = Date() }
                avatar.agent = agent
                if avatar.stage == .digging { avatar.dropIn() }
            } else {
                let avatar = Avatar(agent: agent, critters: critters, px: scale, delay: Double(arrivals) * 0.18)
                _ = avatar.resize(pixelSize(avatar), backing: backingScale)
                let room = max(walkWidth - avatar.width, 1)
                let spots = (0..<Crowding.landingTries(elbowRoom: settings.elbowRoom)).map { _ in CGFloat.random(in: 0...room) }
                let others = avatars.values.filter { $0.stage != .digging }.map { $0.x + $0.width / 2 }
                avatar.x = Crowding.roomiest(spots, width: avatar.width, others: others) ?? spots[0]
                avatars[agent.id] = avatar
                order.append(agent.id)
                arrivals += 1
            }
        }
        for (id, avatar) in avatars where !ids.contains(id) && avatar.stage != .digging {
            avatar.stage = .digging
            avatar.stageTime = 0
        }
        if !avatars.isEmpty { start() }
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
            for avatar in avatars.values { avatar.x = min(avatar.x, max(walkWidth - avatar.width, 0)) }
        }
        start()
    }

    private func pixelSize(_ avatar: Avatar) -> CGFloat {
        Sizing.pixelSize(scale: scale, settings.size, tokens: avatar.agent.contextTokens,
                         sizeTokens: settings.sizeTokens, random: avatar.personality.randomSize, village: settings.mode == .village)
    }

    /// Stops all animation while the strip can't be seen, and picks up where it left off after.
    func setPaused(_ paused: Bool) {
        guard paused != self.paused else { return }
        self.paused = paused
        if paused {
            timer?.invalidate()
            timer = nil
        } else if !avatars.isEmpty || !particles.isEmpty || frog != nil {
            start()
        }
    }

    func start() {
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

    private func moving(_ avatar: Avatar) -> Bool {
        avatar.stageTime < 0 || avatar.stage != .walking || avatar.act != nil || avatar.grow > 0 || avatar.agent.state != .idle || avatar.travelling
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), Pacing.maxStep(after: delay))
        last = now
        let dropTime = settings.arrivals ? Motion.dropTotal : Motion.fade
        let digTime = settings.arrivals ? Motion.dig : Motion.fade
        frog?.clock += dt
        var gone: [String] = []
        seat()
        let neighbours = avatars.values.filter { $0.stage != .digging }
        for (id, avatar) in avatars {
            avatar.clock += dt
            avatar.stageTime += dt
            avatar.grow = max(0, avatar.grow - dt)
            let centre = avatar.x + avatar.width / 2
            if avatar.resize(pixelSize(avatar), backing: backingScale) {
                avatar.x = min(max(avatar.x, 0), max(walkWidth - avatar.width, 0))
                if avatar.stage == .walking {
                    avatar.grow = Sizing.squash
                    puff(at: centre, count: 4, sand: false, size: avatar.px)
                }
            }
            switch avatar.stage {
            case .dropping:
                if settings.arrivals && avatar.stageTime >= Motion.fall && !avatar.landed {
                    avatar.landed = true
                    puff(at: avatar.x + avatar.width / 2, count: 8, sand: false, size: avatar.px)
                }
                if avatar.stageTime >= dropTime { avatar.stage = .walking }
            case .digging:
                if settings.arrivals && avatar.stageTime > 0 && Double.random(in: 0...1) < dt * 22 {
                    puff(at: avatar.x + avatar.width / 2, count: 2, sand: true, size: avatar.px)
                }
                if avatar.stageTime >= digTime { gone.append(id) }
            case .walking:
                break
            }
            if now > avatar.nextQuirk {
                avatar.quirkUntil = now.addingTimeInterval(.random(in: 1.2...3.5))
                avatar.nextQuirk = now.addingTimeInterval(.random(in: 6...16))
            }
            avatar.pace = Pace.factor(px: avatar.px, scale: CGFloat(settings.scale), speed: CGFloat(settings.speed), sizeSpeed: settings.sizeSpeed)
            if walkToSeat(avatar, dt: dt) { continue }
            let speed = avatar.speed
            guard speed > 0 else { continue }
            let pressure = Crowding.pressure(avatar.walker, among: neighbours.filter { $0 !== avatar }.map(\.walker))
            let early = Double.random(in: 0..<1) < Crowding.earlyTurnChance(pressure: pressure, elbowRoom: settings.elbowRoom, dt: dt)
            if now > avatar.nextTurn || early {
                if early || Double.random(in: 0..<1) >= Crowding.skipChance(pressure: pressure, elbowRoom: settings.elbowRoom) {
                    avatar.dir = -avatar.dir
                }
                avatar.nextTurn = now.addingTimeInterval(.random(in: avatar.personality.turnRange))
            }
            avatar.x += avatar.dir * speed * CGFloat(dt)
            keepInside(avatar)
        }
        tickActs(dt, now: now)
        for id in gone {
            avatars[id] = nil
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
        tickFlyers(dt)
        render()
        animateBackRow()
        let busy = !particles.isEmpty || !flyers.isEmpty || !acts.isEmpty || avatars.values.contains(where: moving)
        let dozing = avatars.values.filter { $0.agent.state == .idle }.map(\.clock)
        let weather = settings.mode == .village && avatars.values.contains { Extras.weather($0.agent.signals, now: now) != nil }
        if let next = Pacing.delay(moving: busy, dozing: dozing, floating: frog != nil || weather, frame: frameTime) {
            if next != delay || !(timer?.isValid ?? false) { schedule(next) }
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private func keepInside(_ avatar: Avatar) {
        let room = max(walkWidth - avatar.width, 0)
        if avatar.x <= 0 { avatar.x = 0; avatar.dir = 1 }
        if avatar.x >= room { avatar.x = room; avatar.dir = -1 }
    }

    private func tickActs(_ dt: Double, now: Date) {
        for act in acts {
            act.t += dt
            let broken = act.avatars.contains { $0.stage != .walking }
            for (i, avatar) in act.avatars.enumerated() where !broken {
                avatar.x = act.starts[i] + act.beat(i).dx
                avatar.x = min(max(avatar.x, 0), max(walkWidth - avatar.width, 0))
            }
            if act.kind == .scuffle && Choreography.cloud.contains(act.t) && Double.random(in: 0...1) < dt * 14 {
                burst(act)
            }
            guard act.done || broken else { continue }
            if act.kind == .scuffle && !broken {
                let (left, right) = act.avatars[0].x < act.avatars[1].x ? (act.avatars[0], act.avatars[1]) : (act.avatars[1], act.avatars[0])
                left.dir = -1
                right.dir = 1
                for avatar in act.avatars {
                    avatar.nextTurn = now.addingTimeInterval(.random(in: avatar.personality.turnRange))
                }
            }
            act.avatars.forEach { $0.act = nil }
        }
        acts.removeAll { $0.avatars.allSatisfy { $0.act == nil } }

        let time = now.timeIntervalSinceReferenceDate
        guard director.canStart(at: time) else { return }
        let walking = order.compactMap { avatars[$0] }.filter { $0.speed > 0 && $0.target == nil }
        let kinds = Interaction.pairs.filter(settings.interactions.contains)
        if settings.mode == .village {
            for (i, a) in walking.enumerated() {
                if let b = walking[(i + 1)...].first(where: { Walker.canMeet(a.walker, $0.walker) }),
                   let kind = Extras.pairKind(kinds, sameFile: Extras.shareFile(a.agent, b.agent), pick: { $0.randomElement() }) {
                    begin(kind, [a, b])
                    director.started(at: time)
                    return
                }
            }
        } else if let kind = kinds.randomElement() {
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

    private func begin(_ kind: Interaction, _ party: [Avatar]) {
        let act = Act(kind, party)
        party.forEach { $0.act = act }
        acts.append(act)
    }

    func puff(at x: CGFloat, count: Int, sand: Bool, size: CGFloat) {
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
        let avatar = act.avatars.randomElement()!
        for _ in 0..<3 {
            particles.append(Particle(
                x: cloud.midX + side * cloud.width / 2 * .random(in: 0.6...0.9),
                y: cloud.minY + cloud.height * .random(in: 0.3...0.8),
                vx: side * .random(in: 50...130), vy: .random(in: 40...150),
                lifetime: .random(in: 0.3...0.6), color: avatar.body, size: avatar.px
            ))
        }
    }

    func cloudRect(_ act: Act) -> CGRect {
        let a = act.avatars[0], b = act.avatars[1]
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
        if !avatars.isEmpty || frog != nil { render() }
    }
}
