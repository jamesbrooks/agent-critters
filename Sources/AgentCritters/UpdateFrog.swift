import AppKit

/// What the update critter says: the waiting release, and whether auto-update is installing it.
struct UpdateNotice: Equatable {
    let release: Release
    var updating = false
}

/// The update critter: a frog floating under a balloon in the strip's bottom-right corner, with a bubble giving the command.
final class UpdateFrog {
    static let color = NSColor(hex: 0x66D9A8)
    static let balloonColor = NSColor(hex: 0xFF6FB5)
    static let balloon = [
        "..MMMMM..", ".MHMWMMM.", "MHMWWWMMM", "MMWMWMWMM", "MMMMWMMMM",
        "MMMMWMMMM", ".MMMWMMM.", "..MMMMM..", "...MMM...", "....M....",
    ]
    static let margin: CGFloat = 16
    static let fadeIn = 0.6

    let layer = CALayer()
    var clock = 0.0
    var notice: UpdateNotice
    private let frog: Critter
    private let body = CALayer()
    private let balloonLayer = CALayer()
    private let string = CAShapeLayer()
    private let shadow = CAShapeLayer()
    private let bubble = CALayer()
    private var bodyKey = ""
    private var balloonKey = ""
    private var bubbleKey = ""
    private var bodyImages: [String: CGImage] = [:]

    init(notice: UpdateNotice) {
        self.notice = notice
        frog = Critter.all.first { $0.id == "frog" } ?? Critter.all[0]
        for sub in [shadow, string, balloonLayer, body, bubble] as [CALayer] {
            layer.addSublayer(sub)
        }
        for pixel in [body, balloonLayer] {
            pixel.magnificationFilter = .nearest
        }
        body.shadowColor = NSColor.black.cgColor
        body.shadowOpacity = 0.35
        body.shadowOffset = CGSize(width: 0, height: -2)
        body.shadowRadius = 2
        string.fillColor = nil
        string.strokeColor = NSColor(white: 0.93, alpha: 0.7).cgColor
        string.lineWidth = 1
        shadow.fillColor = NSColor.black.withAlphaComponent(0.28).cgColor
    }

    /// Height of everything over the ground at its highest, for checking it fits the strip.
    static func height(px: CGFloat) -> CGFloat {
        let frog = Critter.all.first { $0.id == "frog" } ?? Critter.all[0]
        return 16 * px / 3 + CGFloat(frog.rows.count + frog.walk[0].count) * px + 24 * px / 3 + CGFloat(balloon.count) * px
    }

    static func text(_ notice: UpdateNotice) -> NSAttributedString {
        let title = notice.updating ? "Updating to \(notice.release.tag)…" : "\(notice.release.tag) is out"
        let out = NSMutableAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor(hex: 0x1D1B22),
        ])
        if !notice.updating {
            out.append(NSAttributedString(string: "\nagent-critters update", attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor(hex: 0x5D5867),
            ]))
        }
        return out
    }

    private var bubbleSize: CGSize {
        let size = Self.text(notice).size()
        let pad = LabelStyle.bubble.padding
        return CGSize(width: ceil(size.width) + pad.width, height: ceil(size.height) + pad.height)
    }

    private func frogRows(walk: Int, eyesShut: Bool) -> [String] {
        let key = Sprites.Key(id: "update", critter: frog.id, walk: walk, raised: true, eyesShut: eyesShut)
        return Array(Sprites.rows(for: key, critter: frog, hat: .none).dropFirst(frog.topPad))
    }

    /// Width from the bubble's left edge to the strip's right edge, which other critters keep out of.
    func reserved(px: CGFloat) -> CGFloat {
        Self.margin + CGFloat(frog.width) * px + 2 + bubbleSize.width + 12
    }

    func render(width: CGFloat, ground: CGFloat, px: CGFloat, backing: CGFloat) {
        func snap(_ v: CGFloat) -> CGFloat { (v * backing).rounded() / backing }
        let t = clock
        let s = px / 3
        layer.opacity = Float(min(1, t / Self.fadeIn))

        let walk = Int(t / 0.4) % 2
        let shut = (t + 0.4).truncatingRemainder(dividingBy: 3.7) < 0.14
        let rows = frogRows(walk: walk, eyesShut: shut)
        let fw = CGFloat(rows[0].count) * px, fh = CGFloat(rows.count) * px
        let hover = (12 + CGFloat(sin(t * 1.3)) * 4) * s
        let fx = snap(width - Self.margin - fw), fy = snap(ground + hover)
        let key = "\(walk)\(shut)"
        if bodyKey != key {
            if bodyImages[key] == nil {
                bodyImages[key] = Sprites.render(rows, palette: Sprites.palette(color: Self.color, hatColor: Self.color, critter: frog))
            }
            body.contents = bodyImages[key]
            bodyKey = key
        }
        body.frame = CGRect(x: fx, y: fy, width: fw, height: fh)

        let rx = max(4, fw / 2 - hover)
        shadow.path = CGPath(ellipseIn: CGRect(x: fx + fw / 2 - rx, y: ground - 3, width: 2 * rx, height: 6), transform: nil)

        let bw = CGFloat(Self.balloon[0].count) * px, bh = CGFloat(Self.balloon.count) * px
        let bcx = fx + fw / 2 + CGFloat(sin(t * 0.9)) * 4 * s
        let knot = fy + fh + 24 * s
        if balloonKey != "\(px)" {
            let light = Self.balloonColor.blended(withFraction: 0.55, of: .white) ?? Self.balloonColor
            balloonLayer.contents = Sprites.render(Self.balloon, palette: ["M": Self.balloonColor, "H": light, "W": .white])
            balloonKey = "\(px)"
        }
        balloonLayer.frame = CGRect(x: snap(bcx - bw / 2), y: snap(knot), width: bw, height: bh)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: fx + fw / 2, y: fy + fh - 6 * s))
        path.addQuadCurve(to: CGPoint(x: bcx, y: knot), control: CGPoint(x: (fx + fw / 2 + bcx) / 2 + 4 * s, y: (fy + fh + knot) / 2))
        string.path = path

        let size = bubbleSize
        let box = CGRect(x: snap(max(2, fx - 2 - size.width)), y: snap(fy + fh * 0.55), width: size.width, height: size.height)
        let tail = size.width - 11
        let imageKey = "\(Self.text(notice).string)|\(backing)"
        if bubbleKey != imageKey {
            bubble.contents = LabelPainter.image(.bubble, text: Self.text(notice), size: size, tailX: tail, body: Self.color, scale: backing)
            bubbleKey = imageKey
        }
        bubble.frame = box.insetBy(dx: -LabelPainter.imagePad, dy: -LabelPainter.imagePad)
    }

    /// Forgets the bubble image, after the screen's scale changes.
    func reset() { bubbleKey = "" }
}
