import AppKit

private let scale: CGFloat = 3
private let crabHeight = CGFloat(Sprites.maxHeight) * scale
private let ground: CGFloat = 4
private let labelRow: CGFloat = 30
private let labelLevels = 3
let pondHeight = max(crabHeight + 10 + labelRow * CGFloat(labelLevels), ground + crabHeight * (Motion.dropHeight + 1)) + 4

private final class Crab {
    enum Stage { case dropping, walking, digging }

    var agent: Agent
    let personality: Personality
    let width: CGFloat
    let height: CGFloat
    var x: CGFloat
    var dir: CGFloat = Bool.random() ? 1 : -1
    var clock = Double.random(in: 0..<10)
    var stage = Stage.dropping
    var stageTime: Double
    var landed = false
    var nextTurn: Date
    var nextQuirk = Date().addingTimeInterval(.random(in: 4...12))
    var quirkUntil = Date.distantPast

    init(agent: Agent, x: CGFloat, delay: Double) {
        self.agent = agent
        self.x = x
        stageTime = -delay
        personality = Personality(id: agent.id)
        let size = Sprites.size(of: personality.style)
        width = CGFloat(size.width) * scale
        height = CGFloat(size.height) * scale
        nextTurn = Date().addingTimeInterval(.random(in: personality.turnRange))
    }

    var quirkActive: Bool { Date() < quirkUntil }

    var speed: CGFloat {
        guard stage == .walking else { return 0 }
        let base: CGFloat
        switch agent.state {
        case .working: base = 42
        case .done: base = 12
        default: return 0
        }
        switch personality.quirk {
        case .sightseer where quirkActive: return 0
        case .zoomer where quirkActive: return base * personality.speed * 2.4
        default: return base * personality.speed
        }
    }

    func dropIn() {
        stage = .dropping
        stageTime = 0
        landed = false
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
    private var crabs: [String: Crab] = [:]
    private var order: [String] = []
    private var particles: [Particle] = []
    private var last = Date()
    private var timer: Timer?

    override var isFlipped: Bool { false }

    func update(_ agents: [Agent]) {
        let ids = Set(agents.map(\.id))
        var arrivals = 0
        for agent in agents {
            if let crab = crabs[agent.id] {
                crab.agent = agent
                if crab.stage == .digging { crab.dropIn() }
            } else {
                let crab = Crab(agent: agent, x: 0, delay: Double(arrivals) * 0.18)
                crab.x = .random(in: 0...max(bounds.width - crab.width, 1))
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

    private func start() {
        guard timer == nil else { return }
        last = Date()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.1)
        last = now
        var gone: [String] = []
        for (id, crab) in crabs {
            crab.clock += dt
            crab.stageTime += dt
            switch crab.stage {
            case .dropping:
                if crab.stageTime >= Motion.fall && !crab.landed {
                    crab.landed = true
                    puff(at: crab.x + crab.width / 2, count: 8, sand: false)
                }
                if crab.stageTime >= Motion.dropTotal { crab.stage = .walking }
            case .digging:
                if crab.stageTime > 0 && Double.random(in: 0...1) < dt * 22 {
                    puff(at: crab.x + crab.width / 2, count: 2, sand: true)
                }
                if crab.stageTime >= Motion.dig { gone.append(id) }
            case .walking:
                break
            }
            if now > crab.nextQuirk {
                crab.quirkUntil = now.addingTimeInterval(.random(in: 1.2...3.5))
                crab.nextQuirk = now.addingTimeInterval(.random(in: 6...16))
            }
            let speed = crab.speed
            guard speed > 0 else { continue }
            if now > crab.nextTurn {
                crab.dir = -crab.dir
                crab.nextTurn = now.addingTimeInterval(.random(in: crab.personality.turnRange))
            }
            crab.x += crab.dir * speed * CGFloat(dt)
            if crab.x <= 0 { crab.x = 0; crab.dir = 1 }
            let room = bounds.width - crab.width
            if crab.x >= room { crab.x = room; crab.dir = -1 }
        }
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
        if crabs.isEmpty && particles.isEmpty {
            timer?.invalidate()
            timer = nil
        }
        needsDisplay = true
    }

    private func puff(at x: CGFloat, count: Int, sand: Bool) {
        let sandColors = [NSColor(hex: 0xC9A86A), NSColor(hex: 0xB08D52), NSColor(hex: 0xDCC08A)]
        for i in 0..<count {
            let side: CGFloat = Bool.random() ? -1 : 1
            particles.append(Particle(
                x: x + side * .random(in: 0...10), y: ground + 2,
                vx: side * .random(in: 20...80), vy: .random(in: 30...(sand ? 140 : 80)),
                lifetime: .random(in: 0.4...0.9),
                color: sand ? sandColors[i % 3] : NSColor(white: 0.93, alpha: 0.8),
                size: scale * (Double.random(in: 0...1) < 0.3 ? 2 : 1)
            ))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.interpolationQuality = .none
        let visible = order.compactMap { crabs[$0] }.filter { $0.stageTime >= 0 }
        var poses: [ObjectIdentifier: Pose] = [:]
        for crab in visible {
            let pose = self.pose(crab)
            poses[ObjectIdentifier(crab)] = pose
            drawCrab(crab, pose: pose, in: ctx)
        }
        for p in particles {
            p.color.withAlphaComponent(CGFloat(1 - p.life / p.lifetime)).setFill()
            NSRect(x: p.x.rounded(), y: p.y.rounded(), width: p.size, height: p.size).fill()
        }
        let labelled = visible.filter { (poses[ObjectIdentifier($0)]?.motion.labelAlpha ?? 0) > 0 }
        for (crab, text, rect, level) in placeLabels(labelled) {
            let alpha = poses[ObjectIdentifier(crab)]?.motion.labelAlpha ?? 1
            drawLabel(crab, text: text, rect: rect, level: level, alpha: alpha, in: ctx)
        }
    }

    private struct Pose {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var key: Sprites.Key
        var motion = Motion.Frame()
    }

    private func pose(_ crab: Crab) -> Pose {
        let t = crab.clock
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var legs = 0
        var clawsUp = false
        var eyesShut = false
        let pace = Double(crab.speed / 42)
        switch crab.agent.state {
        case .working, .done:
            if pace > 0 {
                legs = Int(t / (0.12 / max(pace, 0.3))) % 2
            }
            if crab.agent.state == .working {
                dy = legs == 0 ? 0 : scale
                clawsUp = Int(t / 0.5) % 2 == 0
            }
            if crab.personality.quirk == .hopper && crab.quirkActive {
                dy += abs(sin(t * 7)) * 8
            }
            if crab.personality.quirk == .sightseer && crab.quirkActive {
                clawsUp = Int(t / 0.4) % 2 == 0
            }
        case .idle:
            eyesShut = true
        case .blocked:
            dy = abs(sin(t * 5)) * 10
            clawsUp = Int(t / 0.25) % 2 == 0
        case .error:
            dx = sin(t * 40) * 1.5
            clawsUp = true
        }
        var motion = Motion.Frame()
        switch crab.stage {
        case .dropping:
            motion = Motion.drop(at: crab.stageTime, height: crab.height)
            dy = 0
            legs = 0
            clawsUp = motion.clawsUp
        case .digging:
            motion = Motion.dig(at: crab.stageTime, height: crab.height)
            dy = 0
            dx = sin(t * 60) * 1.5
            legs = Int(t / 0.06) % 2
            clawsUp = Int(t / 0.08) % 2 == 0
        case .walking:
            break
        }
        let flipped = crab.personality.style.design.facesWalk && crab.dir > 0
        let key = Sprites.Key(id: crab.agent.id, legs: legs, clawsUp: clawsUp, eyesShut: eyesShut, flipped: flipped)
        return Pose(dx: dx, dy: dy, key: key, motion: motion)
    }

    private func drawCrab(_ crab: Crab, pose: Pose, in ctx: CGContext) {
        let m = pose.motion
        let w = crab.width * m.squashX
        let h = crab.height * m.squashY
        let x = crab.x + pose.dx + (crab.width - w) / 2
        let y = ground + pose.dy + m.lift - m.sink
        let alpha: CGFloat = crab.agent.state == .idle ? 0.6 : 1
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: ground, width: bounds.width, height: bounds.height))
        ctx.setAlpha(alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.draw(Sprites.image(pose.key, personality: crab.personality), in: CGRect(x: x, y: y, width: w, height: h))
        ctx.restoreGState()
        if crab.agent.state == .idle && m.labelAlpha > 0 {
            let z = Int(crab.clock / 0.8) % 3
            let text = String(repeating: "z", count: z + 1)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.7 * alpha * m.labelAlpha),
            ]
            (text as NSString).draw(at: NSPoint(x: crab.x + crab.width - 4, y: crab.height + 2 + CGFloat(z) * 3), withAttributes: attrs)
        }
    }

    private func badge(_ state: AgentState) -> (String, NSColor)? {
        switch state {
        case .blocked(let kind):
            switch kind {
            case "question": return ("?", NSColor(hex: 0xF5B83D))
            case "auth": return ("🔑", NSColor(hex: 0xF5B83D))
            default: return ("!", NSColor(hex: 0xF5B83D))
            }
        case .done: return ("✓", NSColor(hex: 0x7BD88F))
        case .error: return ("✗", NSColor(hex: 0xFF6B6B))
        default: return nil
        }
    }

    private func labelText(_ crab: Crab) -> NSAttributedString {
        let out = NSMutableAttributedString()
        if let (mark, color) = badge(crab.agent.state) {
            out.append(NSAttributedString(string: mark + " ", attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .heavy),
                .foregroundColor: color,
            ]))
        }
        out.append(NSAttributedString(string: crab.agent.shortTitle, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]))
        if !crab.agent.detail.isEmpty {
            out.append(NSAttributedString(string: "\n" + crab.agent.detail, attributes: [
                .font: NSFont.systemFont(ofSize: 9),
                .foregroundColor: NSColor.white.withAlphaComponent(0.65),
            ]))
        }
        return out
    }

    private func placeLabels(_ visible: [Crab]) -> [(Crab, NSAttributedString, NSRect, Int)] {
        let sorted = visible.sorted { $0.x < $1.x }
        let texts = sorted.map(labelText)
        let spans = zip(sorted, texts).map { crab, text -> (x: CGFloat, width: CGFloat) in
            let w = ceil(text.size().width) + 12
            return (min(max(crab.x + crab.width / 2 - w / 2, 2), bounds.width - w - 2), w)
        }
        let levels = LabelLayout.levels(for: spans, count: labelLevels)
        return sorted.indices.map { i in
            let h = ceil(texts[i].size().height) + 4
            let y = crabHeight + 10 + CGFloat(levels[i]) * labelRow
            return (sorted[i], texts[i], NSRect(x: spans[i].x, y: y, width: spans[i].width, height: h), levels[i])
        }
    }

    private func drawLabel(_ crab: Crab, text: NSAttributedString, rect: NSRect, level: Int, alpha: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        if level > 0 {
            let cx = crab.x + crab.width / 2
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.25).cgColor)
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: cx, y: crabHeight + 6))
            ctx.addLine(to: CGPoint(x: min(max(cx, rect.minX + 6), rect.maxX - 6), y: rect.minY))
            ctx.strokePath()
        }
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
        text.draw(at: NSPoint(x: rect.minX + 6, y: rect.minY + 2))
        ctx.restoreGState()
    }
}

enum LabelLayout {
    /// Puts each label on the lowest row where it clears the one before, or else the row that frees up first.
    static func levels(for spans: [(x: CGFloat, width: CGFloat)], count: Int, gap: CGFloat = 6) -> [Int] {
        var rowsEnd = Array(repeating: -CGFloat.infinity, count: count)
        return spans.map { span in
            let level = rowsEnd.firstIndex { $0 + gap < span.x } ?? rowsEnd.indices.min { rowsEnd[$0] < rowsEnd[$1] }!
            rowsEnd[level] = span.x + span.width
            return level
        }
    }
}
