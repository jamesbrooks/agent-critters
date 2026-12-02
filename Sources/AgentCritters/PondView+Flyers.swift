import AppKit

/// A milestone item flying in an arc from a critter to its place in the village: a lamp for a commit, stones for passing tests.
struct Flyer {
    enum Kind { case lamp, stone }

    var kind: Kind
    var from: CGPoint
    var to: CGPoint
    var t: Double
    static let duration = 1.1

    /// Where it is at time `t`: along the line, lifted by an arc that's higher for longer throws.
    func position() -> CGPoint {
        let k = CGFloat(min(max(t / Self.duration, 0), 1))
        let peak = min(60, 20 + abs(to.x - from.x) / 6)
        return CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k + 4 * peak * k * (1 - k))
    }

    var landed: Bool { t >= Self.duration }

    @MainActor private static var images: [Kind: CGImage] = [:]

    @MainActor static func image(_ kind: Kind) -> CGImage {
        if let hit = images[kind] { return hit }
        let image: CGImage
        switch kind {
        case .lamp:
            image = Sprites.render(["LLL", ".I.", ".I.", ".I.", ".I.", ".I."],
                                   palette: ["L": NSColor(hex: 0xFFD36B), "I": NSColor(hex: 0x3D3D44)])
        case .stone:
            image = Sprites.render(["SSS", "DDD"], palette: ["S": NSColor(hex: 0xA9ADB2), "D": NSColor(hex: 0x72777E)])
        }
        images[kind] = image
        return image
    }
}

extension PondView {
    /// Throws `count` items from a strip x to a village x, a beat apart.
    func fly(_ kind: Flyer.Kind, from x: CGFloat, toArt target: Int, count: Int = 1) {
        guard let village, !paused else { return }
        let to = CGPoint(x: stripX(target, in: village), y: ground)
        for i in 0..<count {
            flyers.append(Flyer(kind: kind, from: CGPoint(x: x, y: ground + 20), to: to, t: -0.15 * Double(i)))
        }
        start()
    }

    func tickFlyers(_ dt: Double) {
        guard !flyers.isEmpty else { return }
        for i in flyers.indices { flyers[i].t += dt }
        for flyer in flyers where flyer.landed {
            puff(at: flyer.to.x, count: 3, sand: false, size: villageDot)
        }
        flyers.removeAll(where: \.landed)
    }

    func flyerRect(_ flyer: Flyer) -> CGRect {
        let image = Flyer.image(flyer.kind)
        let px = villageDot * 2
        let p = flyer.position()
        return CGRect(x: p.x - CGFloat(image.width) * px / 2, y: p.y, width: CGFloat(image.width) * px, height: CGFloat(image.height) * px)
    }

    func paintFlyers(_ ctx: CGContext) {
        for flyer in flyers where flyer.t >= 0 {
            ctx.draw(Flyer.image(flyer.kind), in: flyerRect(flyer).integral)
        }
    }

    /// Yesterday's village shrinks into a postcard and slides off to the right, uncovering today's.
    func playMorning() {
        guard !paused, let picture = backRow.sublayers?.first, let image = picture.contents else { return }
        let card = CALayer()
        card.contents = image
        card.magnificationFilter = .nearest
        card.frame = picture.frame
        card.backgroundColor = NSColor(hex: 0x2C3566).cgColor
        card.borderColor = NSColor(hex: 0xF4ECD8).cgColor
        card.borderWidth = 0
        layer?.insertSublayer(card, above: backRow)
        let shrink = CABasicAnimation(keyPath: "transform")
        shrink.fromValue = CATransform3DIdentity
        shrink.toValue = CATransform3DRotate(CATransform3DMakeScale(0.4, 0.4, 1), -0.06, 0, 0, 1)
        shrink.beginTime = 0.4
        shrink.duration = 1.2
        let border = CABasicAnimation(keyPath: "borderWidth")
        border.fromValue = 0
        border.toValue = 10
        border.beginTime = 0.4
        border.duration = 1.2
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = card.position.x
        slide.toValue = bounds.width + card.frame.width * 0.3
        slide.beginTime = 2.2
        slide.duration = 1.4
        slide.timingFunction = CAMediaTimingFunction(name: .easeIn)
        let group = CAAnimationGroup()
        group.animations = [shrink, border, slide]
        group.duration = 3.6
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        card.add(group, forKey: "morning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.7) { card.removeFromSuperlayer() }
    }
}
