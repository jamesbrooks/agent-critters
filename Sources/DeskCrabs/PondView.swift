import AppKit

private let scale: CGFloat = 3
private let crabWidth = CGFloat(Sprites.width) * scale
private let crabHeight = CGFloat(Sprites.height) * scale
private let labelRow: CGFloat = 30
private let labelLevels = 3
let pondHeight = crabHeight + 10 + labelRow * CGFloat(labelLevels)

private final class Crab {
    var agent: Agent
    let personality: Personality
    var x: CGFloat
    var dir: CGFloat = Bool.random() ? 1 : -1
    var phase = Double.random(in: 0..<10)
    var alpha: CGFloat = 0
    var leaving = false
    var nextTurn: Date
    var nextQuirk = Date().addingTimeInterval(.random(in: 4...12))
    var quirkUntil = Date.distantPast

    init(agent: Agent, x: CGFloat) {
        self.agent = agent
        self.x = x
        personality = Personality(id: agent.id)
        nextTurn = Date().addingTimeInterval(.random(in: personality.turnRange))
    }

    var quirkActive: Bool { Date() < quirkUntil }

    var speed: CGFloat {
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

    var targetAlpha: CGFloat {
        if leaving { return 0 }
        return agent.state == .idle ? 0.6 : 1
    }
}

final class PondView: NSView {
    private var crabs: [String: Crab] = [:]
    private var order: [String] = []
    private var last = Date()
    private var timer: Timer?

    override var isFlipped: Bool { false }

    func update(_ agents: [Agent]) {
        let ids = Set(agents.map(\.id))
        for agent in agents {
            if let crab = crabs[agent.id] {
                crab.agent = agent
                crab.leaving = false
            } else {
                let room = max(bounds.width - crabWidth, 1)
                crabs[agent.id] = Crab(agent: agent, x: .random(in: 0...room))
                order.append(agent.id)
            }
        }
        for (id, crab) in crabs where !ids.contains(id) {
            crab.leaving = true
        }
        if !crabs.isEmpty { start() }
    }

    private func start() {
        guard timer == nil else { return }
        last = Date()
        let t = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.25)
        last = now
        let room = bounds.width - crabWidth
        for crab in crabs.values {
            crab.phase += dt
            crab.alpha += (crab.targetAlpha - crab.alpha) * min(CGFloat(dt) * 3, 1)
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
            if crab.x >= room { crab.x = room; crab.dir = -1 }
        }
        for (id, crab) in crabs where crab.leaving && crab.alpha < 0.02 {
            crabs[id] = nil
            Sprites.forget(id)
            order.removeAll { $0 == id }
        }
        if crabs.isEmpty {
            timer?.invalidate()
            timer = nil
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.interpolationQuality = .none
        let visible = order.compactMap { crabs[$0] }
        for crab in visible {
            drawCrab(crab, in: ctx)
        }
        for (crab, text, rect, level) in placeLabels(visible) {
            drawLabel(crab, text: text, rect: rect, level: level, in: ctx)
        }
    }

    private func pose(_ crab: Crab) -> (CGFloat, CGFloat, Sprites.Key) {
        let t = crab.phase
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
        return (dx, dy, Sprites.Key(id: crab.agent.id, legs: legs, clawsUp: clawsUp, eyesShut: eyesShut))
    }

    private func drawCrab(_ crab: Crab, in ctx: CGContext) {
        let (dx, dy, key) = pose(crab)
        ctx.saveGState()
        ctx.setAlpha(crab.alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.draw(Sprites.image(key, personality: crab.personality), in: CGRect(x: crab.x + dx, y: 4 + dy, width: crabWidth, height: crabHeight))
        ctx.restoreGState()
        if crab.agent.state == .idle {
            let z = Int(crab.phase / 0.8) % 3
            let text = String(repeating: "z", count: z + 1)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.7 * crab.alpha),
            ]
            (text as NSString).draw(at: NSPoint(x: crab.x + crabWidth - 4, y: crabHeight + 2 + CGFloat(z) * 3), withAttributes: attrs)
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
            return (min(max(crab.x + crabWidth / 2 - w / 2, 2), bounds.width - w - 2), w)
        }
        let levels = LabelLayout.levels(for: spans, count: labelLevels)
        return sorted.indices.map { i in
            let h = ceil(texts[i].size().height) + 4
            let y = crabHeight + 10 + CGFloat(levels[i]) * labelRow
            return (sorted[i], texts[i], NSRect(x: spans[i].x, y: y, width: spans[i].width, height: h), levels[i])
        }
    }

    private func drawLabel(_ crab: Crab, text: NSAttributedString, rect: NSRect, level: Int, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(crab.alpha)
        if level > 0 {
            let cx = crab.x + crabWidth / 2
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
