import Foundation

/// Draws a `Village` in the prototype's pixel style, for the live strip, the peek diorama and postcards. No AppKit.
enum VillageArt {
    /// Full scenes (peek, debug, postcards) are 64 art px tall with the ground row at 60, like the prototype's world.
    static let sceneHeight = 64
    static let sceneGround = 60
    /// The strip: 40 rows above the ground row, then grass, two rows of path or earth, and two rows of shadow.
    static let stripGround = 40
    static let stripHeight = 45

    static let outlineColour = RGBA(hex: 0x000000, alpha: 0.35)
    static let shadowColour = RGBA(hex: 0x000000, alpha: 0.2)
    static let lampGlow = RGBA(255, 210, 120)
    static let fireGlow = RGBA(255, 140, 60)

    static func size(_ civic: Civic) -> (w: Int, h: Int) {
        switch civic {
        case .well: (7, 10)
        case .windmill: (22, 28)
        case .workshop: (21, 15)
        case .bell: (9, 24)
        case .bakery: (17, 17)
        case .library: (15, 18)
        case .bridge: (32, 8)
        case .dock: (18, 10)
        case .lighthouse: (11, 34)
        }
    }

    /// How far a civic building's pixels reach left and right of its x.
    static func span(_ civic: Civic) -> (left: Int, right: Int) {
        switch civic {
        case .well: (-4, 4)
        case .windmill: (-12, 12)
        case .workshop: (-10, 15)
        case .bell: (-4, 4)
        case .bakery, .library: (-9, 9)
        case .bridge: (-16, 16)
        case .dock: (-9, 8)
        case .lighthouse: (-8, 6)
        }
    }

    // MARK: Layout

    static func building(_ v: Village, _ civic: Civic) -> Building? { v.buildings.first { $0.civic == civic } }
    static func site(_ v: Village, _ civic: Civic) -> Site? { v.sites.first { $0.blueprint == .civic(civic) } }

    static func homeSite(_ v: Village, clan: String) -> Site? {
        v.sites.first { if case .home(clan, _) = $0.blueprint { true } else { false } }
    }

    static func streamX(_ v: Village) -> Int? {
        v.stream ?? (building(v, .bridge)?.x ?? site(v, .bridge)?.x).map { $0 - 13 }
    }

    /// Columns of open water the shore always has at the world's right edge, before the harbour.
    static let shoreWidth = 18

    /// The harbour's sea edge once the dock or lighthouse stands or is being built, else nil.
    static func harbourX(_ v: Village) -> Int? {
        if let sea = v.sea { return sea }
        if let dock = building(v, .dock)?.x ?? site(v, .dock)?.x { return dock + 6 }
        return (building(v, .lighthouse)?.x ?? site(v, .lighthouse)?.x).map { $0 - 22 }
    }

    /// Where the sea starts: the harbour's edge, or a narrow shore at the right edge from day one.
    static func seaX(_ v: Village) -> Int { harbourX(v) ?? max(0, v.width - shoreWidth) }

    /// The leftmost and rightmost art columns anything in the village covers, before trees.
    static func core(_ v: Village) -> (lo: Int, hi: Int)? {
        var lo = Int.max, hi = Int.min
        func take(_ a: Int, _ b: Int) { lo = min(lo, a); hi = max(hi, b) }
        for d in v.districts {
            if d.level != .none || homeSite(v, clan: d.clan) != nil { take(d.x - 14, d.x + 14) } else { take(d.x, d.x + 3) }
            take(d.fireX - 3, d.fireX + 3)
        }
        for b in v.buildings { let s = span(b.civic); take(b.x + s.left, b.x + s.right) }
        for s in v.sites {
            switch s.blueprint {
            case .civic(let c): let sp = span(c); take(s.x + sp.left, s.x + sp.right)
            case .home: take(s.x - 14, s.x + 14)
            }
        }
        for l in v.lamps { take(l.x - 1, l.x + 1) }
        for f in v.farms { take(f.x, f.x + 8) }
        if let s = v.store { take(s - 6, s + 21) }
        if let s = streamX(v) { take(s, s + 25) }
        let s = seaX(v)
        take(s, max(s, v.width - 1))
        return lo <= hi ? (lo, hi) : nil
    }

    /// The treeline at the frontier's far left edge, the village's inland edge.
    static let treeline = [4, 10, 15]

    /// Trees on the inland edge: the treeline once there's frontier enough for it, else two just left of the village.
    /// The sea is always on the right.
    static func trees(_ v: Village) -> [Int] {
        if v.frontier >= treeline.last! + 1 { return treeline }
        guard let c = core(v), c.lo < seaX(v) else { return [] }
        return [c.lo - 9, c.lo - 4].filter { $0 >= 3 && $0 <= v.width - 4 }
    }

    /// Wild trees (true) and bushes (false) scattered over the frontier between the treeline and the core, one every 25 to
    /// 45 px, the same for the same frontier width.
    static func wild(_ v: Village) -> [(x: Int, tree: Bool)] {
        let start = (treeline.last ?? 0) + 4, end = v.frontier - 4
        guard v.frontier > treeline.last! + 1, end > start + 20 else { return [] }
        var rng = Mulberry(seed: UInt32(truncatingIfNeeded: v.frontier) &* 2_654_435_761)
        var out: [(x: Int, tree: Bool)] = []
        var at = start + 4 + Int(rng.next() * 20)
        while at + 3 < end {
            out.append((at, rng.next() < 0.65))
            at += 25 + Int(rng.next() * 21)
        }
        return out
    }

    /// The village's full extent, trees included.
    static func extent(_ v: Village) -> (lo: Int, hi: Int)? {
        guard let c = core(v) else { return nil }
        let t = trees(v)
        guard let first = t.min(), let last = t.max() else { return c }
        return (min(c.lo, first - 3), max(c.hi, last + 3))
    }

    // MARK: Full scene

    /// One moment of the village with an optional sky, for the peek diorama and debug renders.
    /// `x` and `width` pick a window of the world; by default the whole village.
    static func scene(village v: Village, live: VillageLive = VillageLive(), hour: Double, season: Season,
                      clock: Double = 0, sky: Bool = true, x: Int = 0, width: Int? = nil, postcard: Bool = false) -> PixelCanvas {
        let p = VillagePalette(time: TimeOfDay(hour: hour), season: season)
        var c = PixelCanvas(width: width ?? v.width, height: sceneHeight, originX: x)
        if sky { paintSky(&c, p.time, clock) }
        let painter = Painter(v: v, live: live, p: p, clock: clock, G: sceneGround, H: sceneHeight, strip: false, postcard: postcard)
        painter.world(&c)
        if season == .winter { fallingSnow(&c, width: c.width, height: sceneGround, clock) }
        painter.glows(&c)
        return c
    }

    static func paintSky(_ c: inout PixelCanvas, _ time: TimeOfDay, _ clock: Double) {
        let n = time.darkness
        let top = RGBA(hex: 0x2c3566).mix(RGBA(hex: 0x141833), n)
        var bottom = RGBA(hex: 0x4a4f86).mix(RGBA(hex: 0x24264a), n)
        if time == .golden { bottom = bottom.mix(RGBA(hex: 0xff9a3d), 0.25) }
        for y in 0..<c.height {
            c.rect(c.originX, c.originY + y, c.width, 1, top.mix(bottom, (Double(y) + 0.5) / Double(c.height)))
        }
        stars(&c, width: c.width, height: c.height, darkness: n, clock)
    }

    // MARK: Postcard

    static let postcardSky = 64
    static let captionHeight = 12

    static let postcardMaxWidth = 640

    /// The day's postcard at art scale: the village's box plus 24 px of margin (320 to 640 wide), at dusk under its own sky,
    /// with a caption band. A wider village is cropped from the shore inwards, so the far frontier falls off first. Export it at 4x.
    static func postcard(village v: Village, season: Season) -> PixelCanvas {
        let e = extent(v) ?? (0, max(0, v.width - 1))
        let span = e.hi - e.lo + 1 + 48, w = min(max(320, span), postcardMaxWidth)
        let x0 = span > w ? e.hi + 24 - w + 1 : e.lo - 24 - (w - span) / 2
        let scene = scene(village: v, hour: 19, season: season, x: x0, width: w, postcard: true)
        var card = PixelCanvas(width: w, height: postcardSky + captionHeight, originX: x0)
        card.draw(scene)
        card.rect(x0, postcardSky, w, captionHeight, RGBA(hex: 0xf4ecd8))
        let text = caption(v)
        let tw = PixelFont.width(text)
        PixelFont.draw(text, into: &card, x: x0 + (w - tw) / 2, y: postcardSky + 3, colour: RGBA(hex: 0x2a2440))
        return card
    }

    /// "Tue 2 Dec · 9 commits · 31 tests passed · 4 lamps lit". Counts only: no names from the user's work.
    static func caption(_ v: Village) -> String {
        func n(_ count: Int, _ one: String, _ many: String) -> String { "\(count) \(count == 1 ? one : many)" }
        var parts = [String]()
        if let date = dateLabel(v.day) { parts.append(date) }
        parts.append(n(v.totals.commits, "commit", "commits"))
        parts.append(n(v.totals.testsPass, "test passed", "tests passed"))
        parts.append(n(v.lamps.count, "lamp lit", "lamps lit"))
        return parts.joined(separator: " · ")
    }

    static func dateLabel(_ day: String) -> String? {
        let bits = day.split(separator: "-").compactMap { Int($0) }
        guard bits.count == 3, (1...12).contains(bits[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: bits[0], month: bits[1], day: bits[2])) else { return nil }
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(weekdays[calendar.component(.weekday, from: date) - 1]) \(bits[2]) \(months[bits[1] - 1])"
    }
}

/// One pass of drawing the village world into a canvas, shared by scenes and the strip.
struct Painter {
    let v: Village
    let live: VillageLive
    let p: VillagePalette
    let clock: Double
    let G: Int
    let H: Int
    /// Strip mode: animated pieces are left out (they become parts) and the ground only runs under the village.
    let strip: Bool
    /// Postcards have no live signals, so every lit lamp gets a faint halo instead.
    var postcard = false

    typealias A = VillageArt

    var time: TimeOfDay { p.time }
    var civicLit: Bool { time == .dusk || (time == .night && !live.litClans.isEmpty) }
    func homeLit(_ clan: String) -> Bool { time == .dusk || (time == .night && live.litClans.contains(clan)) }
    func burning(_ clan: String) -> Bool { live.fires.contains(clan) }
    /// A hamlet's lamps glow while that repo has a working agent; road lamps while any agent works.
    func haloed(_ l: Lamp) -> Bool { l.clan.map(live.litClans.contains) ?? (live.working || !live.litClans.isEmpty) }

    func world(_ c: inout PixelCanvas) {
        ground(&c)
        water(&c)
        for l in v.lamps { A.lamp(&c, p, l.x, G, lit: time.lampsLit) }
        for f in v.farms { A.farm(&c, p, f.x, G, growth: f.growth) }
        if let s = v.store { A.store(&c, p, s, G, v.stock) }
        for x in A.trees(v) { A.tree(&c, p, x, G) }
        for w in A.wild(v) { if w.tree { A.tree(&c, p, w.x, G) } else { A.bush(&c, p, w.x, G) } }
        civics(&c)
        homes(&c)
    }

    private func ground(_ c: inout PixelCanvas) {
        guard strip else {
            c.rect(c.originX, G, c.width, 1, p.grass)
            c.rect(c.originX, G + 1, c.width, H - G - 1, p.grassD)
            return
        }
        guard A.extent(v) != nil else { return }
        let n = v.width
        c.rect(0, G, n, 1, p.grass)
        c.rect(0, G + 1, n, 2, p.grassD)
        c.rect(0, G + 1, n, 1, p.dirt)
        c.rect(0, G + 2, n, 1, p.dirtD)
        c.rect(0, G + 3, n, 1, A.shadowColour)
        c.rect(0, G + 4, n, 1, A.shadowColour.alpha(0.1))
    }

    private func water(_ c: inout PixelCanvas) {
        let saved = c.clip
        if strip { c.clip = (Int.min / 2, Int.min / 2, Int.max / 2, G + 3) }
        defer { c.clip = saved }
        if let s = A.streamX(v) {
            c.rect(s, G, 26, H - G, p.waterD)
            A.stream(&c, p, s, s + 26, G, clock)
            if A.building(v, .bridge) == nil { for k in [4, 11, 18] { c.rect(s + k, G, 3, 1, p.stone) } }
        }
        let s = A.seaX(v)
        let end = strip ? v.width : max(v.width, c.originX + c.width)
        c.rect(s, G, end - s, H - G, p.waterD)
        A.stream(&c, p, s, end + 6, G, clock * 0.7)
        c.clip = saved
        if A.harbourX(v) != nil {
            A.rock(&c, p, (A.building(v, .lighthouse)?.x).map { $0 - 8 } ?? s + 14, G)
        } else {
            c.rect(s - 4, G, 4, 1, p.sand)
            c.rect(s - 2, G + 1, 2, 1, p.sand)
        }
    }

    private func civics(_ c: inout PixelCanvas) {
        let library = A.building(v, .library)
        for kind in Civic.allCases {
            let built = A.building(v, kind), site = A.site(v, kind)
            if kind == .well, let w = built, let library, library.x == w.x { continue }
            if let site {
                let (w, h) = A.size(kind), k = max(0, min(1, site.progress))
                if k > 0 {
                    let saved = c.clip
                    c.clip = (site.x - 20, G - jsRound(Double(h) * k) - (k >= 1 ? 40 : 0), site.x + 20, Int.max / 2)
                    civic(&c, kind, site.x, animated: true, lit: false)
                    c.clip = saved
                }
                A.projectSite(&c, p, site.x, G, max(9, w), h, k, clock)
            } else if let built {
                civic(&c, kind, built.x, animated: !strip, lit: civicLit)
            }
        }
    }

    /// One civic building. `animated` false leaves out the pieces the strip shows as parts.
    func civic(_ c: inout PixelCanvas, _ kind: Civic, _ x: Int, animated: Bool, lit: Bool) {
        let p = A.look(p, kind, day: v.day)
        switch kind {
        case .well: A.well(&c, p, x, G)
        case .windmill:
            A.windmill(&c, p, x, G)
            if animated { A.sails(&c, p, x, G, angle: live.working && !strip ? clock * 2.4 : 0) }
        case .workshop:
            A.workshop(&c, p, x, G)
            if animated, !strip {
                if live.commandRunning { A.workshopSmoke(&c, p, x, G, clock) }
                if let pass = live.lastTest { A.workshopFlag(&c, p, x, G, pass: pass) }
            }
        case .bell:
            A.bellTower(&c, p, x, G)
            if animated { A.bell(&c, p, x, G, swing: live.blocked && !strip ? jsRound(sin(clock * 7) * 1.4) : 0) }
        case .bakery:
            A.bakery(&c, p, x, G, lit: lit)
            if live.working, !strip { A.chimneySmoke(&c, p, x + 5, G - 20, clock, rise: 9, light: 0xfff4e0, dark: 0x9a8f80) }
        case .library: A.library(&c, p, x, G, lit: lit, books: v.totals.commits)
        case .bridge:
            let s = A.streamX(v) ?? x - 13
            A.bridge(&c, p, s - 3, s + 29, G)
        case .dock: A.dock(&c, p, x, G, clock, boat: true)
        case .lighthouse: A.lighthouse(&c, p, x, G, lit: time.lampsLit)
        }
    }

    private func homes(_ c: inout PixelCanvas) {
        for d in v.districts {
            let colour = p.clan(d.hue), site = A.homeSite(v, clan: d.clan)
            let k = site.map { max(0, min(1, $0.progress)) } ?? 0
            if d.level != .none, !(site != nil && k > 0.5) {
                A.home(&c, A.look(p, d.level, clan: d.clan, day: v.day), d.level, d.x, G, flag: colour,
                       lit: homeLit(d.clan) && d.level >= .hut, smoke: strip ? nil : clock)
            }
            if d.level == .none, site == nil { A.pennant(&c, p, d.x, G, colour) }
            if let site, case .home(_, let level) = site.blueprint {
                let hh = A.homeHeight[level] ?? 0
                let saved = c.clip
                c.clip = (d.x - 14, G - jsRound(Double(hh) * k), d.x + 14, G + 4)
                A.home(&c, A.look(p, level, clan: d.clan, day: v.day), level, d.x, G, flag: colour, lit: false, smoke: nil)
                c.clip = saved
                A.projectSite(&c, p, d.x, G, A.homeScaffold[level] ?? 13, hh, k, clock)
            }
            A.fireLogs(&c, p, d.fireX, G)
            if burning(d.clan), !strip { A.flames(&c, p, d.fireX, G, clock) }
        }
    }

    func glows(_ c: inout PixelCanvas) {
        let dark = time.darkness * 0.6
        if time.lampsLit {
            for l in v.lamps where postcard || haloed(l) {
                c.glow(Double(l.x) + 0.5, Double(G - 9), postcard ? 4 : 6, A.lampGlow, postcard ? 0.15 : 0.3)
            }
        }
        for d in v.districts {
            if burning(d.clan), time != .day {
                c.glow(Double(d.fireX) + 0.5, Double(G - 3), 12 + (strip ? 0 : sin(clock * 9)), A.fireGlow, 0.25 + dark * 0.5)
            }
            if homeLit(d.clan), d.level >= .hut, !(A.homeSite(v, clan: d.clan).map { $0.progress > 0.5 } ?? false) {
                c.glow(Double(d.x + 4), Double(G - 5), 6, A.lampGlow, 0.35)
            }
        }
        if time.lampsLit, let lh = A.building(v, .lighthouse), A.site(v, .lighthouse) == nil {
            if time == .night, !strip { A.beam(&c, lh.x, G, clock) } else { c.glow(Double(lh.x) + 0.5, Double(G - 29), 8, RGBA(hex: 0xfff0b4), 0.5) }
        }
    }
}
