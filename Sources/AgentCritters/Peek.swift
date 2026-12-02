import AppKit

/// What the peek shows: the village drawn by the caller for each moment, lined up with the strip, plus the text the strip never shows.
struct PeekContent {
    /// The village for animation time `t`, transparent, one pixel per village art pixel.
    var scene: (Double) -> CGImage?
    var worldWidth: Int
    /// The village's left edge on the strip, in points, and its pixel size.
    var origin: CGFloat
    var dot: CGFloat
    /// Where the village image's bottom edge sits, so its ground lines up with the strip's.
    var bottom: CGFloat
    /// Hours since midnight, for the sky.
    var hour: Double
    var chips: String
    var next: String?
    var log: [String]
}

enum PeekSky {
    /// How dark the sky is at this hour, 0 by day to 0.6 at night, the prototype's curve.
    static func darkness(_ h: Double) -> Double {
        min(max((h - 16.8) / 2.4, 0), 1) * 0.6 + min(max((8.6 - h) / 0.6, 0), 1) * 0.3
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ f: Double) -> NSColor {
        func c(_ v: UInt32, _ s: UInt32) -> CGFloat { CGFloat((v >> s) & 0xFF) / 255 }
        let k = CGFloat(min(max(f, 0), 1))
        return NSColor(srgbRed: c(a, 16) + (c(b, 16) - c(a, 16)) * k, green: c(a, 8) + (c(b, 8) - c(a, 8)) * k,
                       blue: c(a, 0) + (c(b, 0) - c(a, 0)) * k, alpha: 1)
    }

    static func top(_ h: Double) -> NSColor { mix(0x2C3566, 0x141833, darkness(h) / 0.6) }
    static func bottom(_ h: Double) -> NSColor { mix(0x4A4F86, 0x24264A, darkness(h) / 0.6) }

    /// The peek's height: about a fifth of the display, at least 200 points.
    static func height(screen: CGFloat) -> CGFloat {
        max(200, (screen * 0.2).rounded())
    }
}

/// The diorama that slides up from the bottom of the screen, just above the Dock; it closes on Esc, a click outside, the mouse leaving for 1.5 s or 20 s untouched.
@MainActor
final class Peek {
    private var panel: PeekPanel?
    private var monitors: [Any] = []
    private var timer: Timer?
    private var lastTouch = Date()
    private var leftAt: Date?
    private var opened = Date()
    var content: PeekContent? {
        didSet { (panel?.contentView as? PeekView)?.content = content }
    }

    var isOpen: Bool { panel != nil }

    func toggle(on screen: NSScreen, _ content: PeekContent) {
        if isOpen { close() } else { open(on: screen, content) }
    }

    func open(on screen: NSScreen, _ content: PeekContent) {
        close()
        self.content = content
        let height = PeekSky.height(screen: screen.frame.height)
        let full = NSRect(x: screen.frame.minX, y: screen.visibleFrame.minY, width: screen.frame.width, height: height)
        let panel = PeekPanel(contentRect: NSRect(origin: full.origin, size: NSSize(width: full.width, height: 1)),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let view = PeekView(frame: NSRect(origin: .zero, size: full.size))
        view.fullHeight = height
        view.autoresizingMask = [.width, .height]
        view.content = content
        view.touched = { [weak self] in self?.lastTouch = Date(); self?.leftAt = nil }
        view.left = { [weak self] in self?.leftAt = Date() }
        panel.contentView = view
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(full, display: true)
        }
        self.panel = panel
        opened = Date()
        lastTouch = Date()
        leftAt = nil
        let key = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.close(); return nil }
            return event
        }
        let click = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { if event.keyCode == 53 { self?.close() } }
        }
        monitors = [key, click, keys].compactMap { $0 }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func close() {
        timer?.invalidate()
        timer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        panel?.orderOut(nil)
        panel = nil
    }

    private func tick() {
        let now = Date()
        if let leftAt, now.timeIntervalSince(leftAt) > 1.5 { return close() }
        if now.timeIntervalSince(lastTouch) > 20 { return close() }
        (panel?.contentView as? PeekView)?.clock = now.timeIntervalSince(opened)
    }
}

final class PeekPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class PeekView: NSView {
    var content: PeekContent? { didSet { needsDisplay = true } }
    var clock = 0.0 { didSet { needsDisplay = true } }
    var fullHeight: CGFloat = 200
    var touched: (() -> Void)?
    var left: (() -> Void)?

    override var isFlipped: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { touched?() }
    override func mouseMoved(with event: NSEvent) { touched?() }
    override func mouseExited(with event: NSEvent) { left?() }
    override func scrollWheel(with event: NSEvent) { touched?() }

    override func draw(_ dirtyRect: NSRect) {
        guard let content, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let height = fullHeight
        let sky = NSGradient(starting: PeekSky.bottom(content.hour), ending: PeekSky.top(content.hour))
        sky?.draw(in: NSRect(x: 0, y: 0, width: bounds.width, height: height), angle: 90)
        drawStars(content, in: ctx, height: height)
        drawHills(content, in: ctx)
        if let image = content.scene(clock) {
            ctx.interpolationQuality = .none
            let w = CGFloat(image.width) * content.dot, h = CGFloat(image.height) * content.dot
            ctx.draw(image, in: CGRect(x: content.origin, y: content.bottom, width: w, height: h))
        }
        drawHUD(content, height: height)
    }

    private func drawStars(_ content: PeekContent, in ctx: CGContext, height: CGFloat) {
        let night = PeekSky.darkness(content.hour) / 0.6
        guard night >= 0.25 else { return }
        var rng = SeededRandom(seed: "peek-stars")
        let dot = content.dot
        for i in 0..<Int(bounds.width / 18) {
            let x = CGFloat(rng.next() % UInt64(max(bounds.width, 1)))
            let y = height * 0.35 + CGFloat(rng.next() % UInt64(max(height * 0.6, 1)))
            guard (sin(clock * 2 + Double(i)) + 1) / 2 > 0.25 else { continue }
            ctx.setFillColor(NSColor.white.withAlphaComponent(CGFloat((night - 0.25) * 1.2)).cgColor)
            ctx.fill(CGRect(x: (x / dot).rounded() * dot, y: (y / dot).rounded() * dot, width: dot, height: dot))
        }
    }

    /// A far line of hills behind the village, the prototype's sine silhouette.
    private func drawHills(_ content: PeekContent, in ctx: CGContext) {
        let dot = content.dot
        ctx.setFillColor(PeekSky.mix(0x262B52, 0x1A1D38, PeekSky.darkness(content.hour) / 0.6).cgColor)
        var x: CGFloat = 0
        while x < bounds.width {
            let art = Double(x / dot)
            let h = CGFloat(22 + sin(art / 70) * 8 + sin(art / 23) * 3).rounded() * dot
            ctx.fill(CGRect(x: x, y: 0, width: 2 * dot, height: h + 16 * dot))
            x += 2 * dot
        }
    }

    private func drawHUD(_ content: PeekContent, height: CGFloat) {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        func attrs(_ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> [NSAttributedString.Key: Any] {
            [.font: NSFont.monospacedSystemFont(ofSize: size, weight: weight), .foregroundColor: color, .shadow: shadow]
        }
        var y = height - 24
        let x: CGFloat = 16
        (content.chips as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs(12, .bold, .white))
        if let next = content.next {
            y -= 18
            (next as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs(11, .semibold, NSColor(hex: 0xFFE08A)))
        }
        for line in content.log.prefix(3) {
            y -= 15
            (line as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs(10.5, .regular, NSColor(white: 0.9, alpha: 0.9)))
        }
    }
}
