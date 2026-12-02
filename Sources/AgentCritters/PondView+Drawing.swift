import AppKit

extension PondView {
    func snap(_ v: CGFloat) -> CGFloat {
        (v * backingScale).rounded() / backingScale
    }

    /// Moves each critter's layers to this moment; the window server composites them, so nothing is redrawn but effects.
    func render() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (id, part) in parts where avatars[id] == nil {
            part.remove()
            parts[id] = nil
        }
        var labelled: [(avatar: Avatar, pose: Pose)] = []
        for id in order {
            guard let avatar = avatars[id] else { continue }
            let part = parts[id] ?? makeParts(id)
            guard avatar.stageTime >= 0 else {
                part.hideAll()
                continue
            }
            let pose = self.pose(avatar)
            renderAvatar(avatar, pose: pose, part)
            renderExtras(avatar, pose: pose, part)
            if settings.labels != .none && pose.motion.labelAlpha > 0 {
                labelled.append((avatar, pose))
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
        extras.addSublayer(part.weather)
        extras.addSublayer(part.stick)
        part.ducks.forEach(extras.addSublayer)
        dozes.addSublayer(part.zzz)
        labelLayers.addSublayer(part.line)
        labelLayers.addSublayer(part.label)
        parts[id] = part
        return part
    }

    private func renderAvatar(_ avatar: Avatar, pose: Pose, _ part: Parts) {
        let m = pose.motion
        let w = avatar.width * m.squashX
        let h = avatar.height * m.squashY * pose.squashY
        let alpha = (avatar.agent.state == .idle ? 0.6 : 1) * m.alpha
        let body = part.body
        part.set(body, hidden: pose.hidden)
        part.set(body, frame: CGRect(x: avatar.x + pose.dx + (avatar.width - w) / 2, y: pose.rise, width: w, height: h), slot: 0)
        part.set(body, opacity: alpha, slot: 0)
        if part.key != pose.key || part.size != CGSize(width: w, height: h) {
            if part.key != pose.key { body.contents = Sprites.image(pose.key, personality: avatar.personality) }
            var fit = CGAffineTransform(scaleX: w / CGFloat(avatar.personality.critter.width),
                                        y: h / CGFloat(avatar.personality.critter.height))
            body.shadowPath = Sprites.outline(pose.key, personality: avatar.personality).copy(using: &fit)
            part.key = pose.key
            part.size = CGSize(width: w, height: h)
        }
        guard avatar.agent.state == .idle && m.labelAlpha > 0 else {
            part.set(part.zzz, hidden: true)
            return
        }
        let z = Int(avatar.clock / 0.8) % 3
        let zzz = Self.zzzImage(z + 1, scale: backingScale)
        if part.zzzCount != z + 1 {
            part.zzz.contents = zzz.image
            part.zzzCount = z + 1
        }
        let origin = CGPoint(x: snap(avatar.x + avatar.width - 4), y: snap(ground + avatar.height - 2 + CGFloat(z) * 3 * avatar.size))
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
            let left = act.avatars.map(\.x).min() ?? 0
            let span = (act.avatars.map { $0.x + $0.width }.max() ?? 0) - left
            let tall = act.avatars.map(\.height).max() ?? 0
            rect = rect.union(CGRect(x: left - span - 24, y: 0, width: 3 * span + 48, height: ground + tall * 2 + 60))
        }
        for p in particles {
            rect = rect.union(CGRect(x: p.x - 2, y: p.y - 2, width: p.size + 4, height: p.size + 4))
        }
        for flyer in flyers { rect = rect.union(flyerRect(flyer).insetBy(dx: -2, dy: -2)) }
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

    func paintEffects(_ ctx: CGContext) {
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        defer { NSGraphicsContext.current = saved }
        ctx.interpolationQuality = .none
        ctx.translateBy(x: -effects.frame.minX, y: -effects.frame.minY)
        for act in acts { drawEffects(act, in: ctx) }
        paintFlyers(ctx)
        for p in particles {
            p.color.withAlphaComponent(CGFloat(1 - p.life / p.lifetime)).setFill()
            NSRect(x: p.x.rounded(), y: p.y.rounded(), width: p.size, height: p.size).fill()
        }
    }

    struct Pose {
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

    func pose(_ avatar: Avatar) -> Pose {
        let t = avatar.clock
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var walk = 0
        var raised = false
        var eyesShut = false
        let s = avatar.size
        let pace = Double(avatar.speed / (42 * s))
        let frames = avatar.personality.critter.walk.count
        switch avatar.agent.state {
        case .working, .done:
            if pace > 0 {
                walk = Int(t / (0.12 / max(pace, 0.3))) % frames
            }
            if avatar.agent.state == .working {
                dy = walk % 2 == 0 ? 0 : avatar.dot
                raised = Int(t / 0.5) % 2 == 0
            }
            if avatar.personality.quirk == .hopper && avatar.quirkActive {
                dy += abs(sin(t * 7)) * 8 * s
            }
            if avatar.personality.quirk == .sightseer && avatar.quirkActive {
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
        if avatar.travelling { walk = Int(t / 0.12) % frames }
        var motion = Motion.Frame()
        var squashY: CGFloat = 1
        var lift: CGFloat = 0
        var hidden = false
        switch avatar.stage {
        case .dropping:
            motion = settings.arrivals ? Motion.drop(at: avatar.stageTime, height: avatar.height) : Motion.fadeIn(at: avatar.stageTime)
            dy = 0
            walk = 0
            raised = motion.clawsUp
        case .digging:
            guard settings.arrivals else {
                motion = Motion.fadeOut(at: avatar.stageTime)
                break
            }
            motion = Motion.dig(at: avatar.stageTime, height: avatar.height)
            dy = 0
            dx = sin(t * 60) * 1.5
            walk = Int(t / 0.06) % frames
            raised = Int(t / 0.08) % 2 == 0
        case .walking:
            if let act = avatar.act, let i = act.avatars.firstIndex(where: { $0 === avatar }) {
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
        if avatar.grow > 0 {
            let squash = Sizing.squash(remaining: avatar.grow)
            motion.squashX *= squash.x
            motion.squashY *= squash.y
        }
        let flipped = avatar.personality.critter.facesWalk && avatar.dir > 0
        let key = Sprites.Key(id: avatar.agent.id, critter: avatar.personality.critter.id, walk: walk, raised: raised, eyesShut: eyesShut, flipped: flipped)
        return Pose(dx: dx, dy: dy, lift: lift, squashY: squashY, hidden: hidden, key: key, motion: motion)
    }

    private func drawEffects(_ act: Act, in ctx: CGContext) {
        let t = act.t
        switch act.kind {
        case .scuffle:
            if Choreography.cloud.contains(t) { drawCloud(act, in: ctx) }
            if Choreography.dizzy.contains(t) {
                let avatar = act.avatars[act.lead]
                let centre = avatar.x + avatar.width / 2
                for i in 0..<3 {
                    let angle = t * 7 + Double(i) * 2 * .pi / 3
                    let point = CGPoint(x: centre + CGFloat(cos(angle)) * avatar.width * 0.35 - 4,
                                        y: ground + avatar.height + 1 + CGFloat(sin(angle)) * 3 * avatar.size)
                    symbol("✦", at: point, size: 9, color: NSColor(hex: 0xFFC83D).withAlphaComponent(0.75 + 0.25 * CGFloat(sin(angle))))
                }
            }
        case .wave:
            guard let heart = Choreography.heart(at: t) else { return }
            let a = act.avatars[0], b = act.avatars[1]
            let centre = (a.x + a.width / 2 + b.x + b.width / 2) / 2
            symbol("♥", at: CGPoint(x: centre - 5, y: ground + max(a.height, b.height) * 0.7 + heart.rise * max(a.size, b.size)),
                   size: 12, color: NSColor(hex: 0xFF6FB5).withAlphaComponent(heart.alpha))
        case .dance:
            let avatar = act.avatars[0]
            for note in Choreography.notes(at: t) {
                symbol("♪", at: CGPoint(x: avatar.x + avatar.width / 2 - 4 + note.dx * 2 * avatar.size, y: ground + avatar.height + note.rise * avatar.size),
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
        let scale = act.avatars.map(\.px).max() ?? self.scale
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
}

/// Returns no animation for any change, so layers jump straight to each frame's values.
final class Quiet: NSObject, CALayerDelegate, @unchecked Sendable {
    static let shared = Quiet()

    func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() }
}

/// A layer drawn with Core Graphics, for the short-lived effects.
final class Canvas: CALayer {
    var paint: ((CGContext) -> Void)?

    override func draw(in ctx: CGContext) { paint?(ctx) }
}

/// One critter's layers, remembering what they show so unchanged values aren't sent to the window server again.
final class Parts {
    let body = CALayer()
    let zzz = CALayer()
    let label = CALayer()
    let line = CAShapeLayer()
    let weather = CALayer()
    let stick = CALayer()
    var stickKey = ""
    let ducks = (0..<Extras.maxDucklings).map { _ in CALayer() }
    var weatherKey = ""
    var duckKeys = [Int](repeating: -1, count: Extras.maxDucklings)
    var duckCount = 0
    var key: Sprites.Key?
    var size = CGSize.zero
    var zzzCount = 0
    var labelKey = ""
    var lineSpec: LabelPainter.Line?
    private var frames = [CGRect](repeating: .null, count: 6 + Extras.maxDucklings)
    private var opacities = [CGFloat](repeating: -1, count: 6 + Extras.maxDucklings)

    init() {
        for layer in [body, zzz, label, line, weather, stick] + ducks {
            layer.delegate = Quiet.shared
            layer.isHidden = true
        }
        for layer in [body, weather, stick] + ducks { layer.magnificationFilter = .nearest }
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
        for layer in [body, zzz, label, line, weather, stick] + ducks { set(layer, hidden: true) }
    }

    func hideExtras() {
        for layer in [weather, stick] + ducks { set(layer, hidden: true) }
    }

    /// Forgets the cached images, after the screen's scale changes.
    func reset() {
        zzzCount = 0
        labelKey = ""
    }

    func remove() {
        for layer in [body, zzz, label, line, weather, stick] + ducks { layer.removeFromSuperlayer() }
    }
}
