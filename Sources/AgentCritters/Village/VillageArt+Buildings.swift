import Foundation

/// Swift ports of the prototype's drawing functions (design/village/prototype-v2). `b` is the ground row; shapes sit on `b - 1`.
extension VillageArt {
    typealias C = PixelCanvas
    typealias P = VillagePalette

    /// Snow on a roof's top row, with drips on the row below.
    static func snowCap(_ c: inout C, _ p: P, _ x: Int, _ y: Int, _ w: Int) {
        guard p.snowy else { return }
        c.rect(x, y, w, 1, p.snow)
        for i in stride(from: x + 1, to: x + w - 1, by: 2) { c.rect(i, y + 1, 1, 1, p.snowD) }
    }

    static func flag(_ c: inout C, _ x: Int, _ y: Int, _ colour: RGBA) {
        c.rect(x, y, 3, 1, colour); c.rect(x, y + 1, 2, 1, colour)
    }

    static func tent(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, flag colour: RGBA) {
        for i in 0..<7 { c.rect(cx - i, b - 7 + i, 2 * i + 1, 1, p.canvas); c.rect(cx + 1, b - 7 + i, i, 1, p.canvasD) }
        c.rect(cx - 1, b - 3, 3, 3, p.door); c.rect(cx, b - 4, 1, 1, p.door)
        if p.snowy { c.rect(cx, b - 7, 1, 1, p.snow); c.rect(cx - 1, b - 6, 2, 1, p.snow) }
        c.rect(cx, b - 10, 1, 3, p.woodD); flag(&c, cx + 1, b - 10, colour)
    }

    static func hut(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, flag colour: RGBA, lit: Bool) {
        c.rect(cx - 6, b - 6, 13, 6, p.wood)
        for y in stride(from: b - 5, to: b, by: 2) { c.rect(cx - 6, y, 13, 1, p.woodD) }
        c.rect(cx - 2, b - 4, 3, 4, p.door)
        c.rect(cx + 2, b - 4, 3, 2, lit ? p.lit : p.glass)
        for i in 0..<6 {
            let w = 5 + i * 2 + (i == 5 ? 2 : 0)
            c.rect(cx - w / 2, b - 12 + i, w, 1, i == 5 ? p.thatchD : p.thatch)
        }
        snowCap(&c, p, cx - 2, b - 12, 5)
        c.rect(cx, b - 15, 1, 3, p.woodD); flag(&c, cx + 1, b - 15, colour)
    }

    static func cottage(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, flag colour: RGBA, lit: Bool) {
        c.rect(cx - 8, b - 8, 17, 8, p.stone)
        for y in stride(from: b - 7, to: b, by: 2) {
            for x in stride(from: cx - 8 + ((y - b) & 2 != 0 ? 0 : 2), to: cx + 9, by: 4) { c.rect(x, y, 1, 1, p.stoneD) }
        }
        c.rect(cx - 1, b - 5, 3, 5, p.door)
        c.rect(cx - 6, b - 6, 3, 3, lit ? p.lit : p.glass); c.rect(cx + 4, b - 6, 3, 3, lit ? p.lit : p.glass)
        c.rect(cx + 4, b - 18, 2, 6, p.stoneD)
        for i in 0..<7 {
            let w = 7 + i * 2 + (i == 6 ? 2 : 0)
            c.rect(cx - w / 2, b - 15 + i, w, 1, i == 6 ? p.roofD : p.roof)
        }
        snowCap(&c, p, cx - 3, b - 15, 7)
        c.rect(cx - 1, b - 19, 1, 4, p.woodD); flag(&c, cx, b - 19, colour)
    }

    static func house(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, flag colour: RGBA, lit: Bool) {
        c.rect(cx - 9, b - 15, 19, 15, p.plaster)
        c.rect(cx - 9, b - 8, 19, 1, p.woodD)
        for px in [cx - 9, cx + 9] { c.rect(px, b - 15, 1, 15, p.woodD) }
        c.rect(cx - 1, b - 6, 3, 6, p.door)
        for wx in [cx - 7, cx + 4] {
            c.rect(wx, b - 6, 3, 3, lit ? p.lit : p.glass); c.rect(wx, b - 13, 3, 3, lit ? p.lit : p.glass)
        }
        for i in 0..<6 {
            let w = 9 + i * 2 + (i == 5 ? 2 : 0)
            c.rect(cx - w / 2, b - 21 + i, w, 1, i == 5 ? p.roofD : p.roof)
        }
        snowCap(&c, p, cx - 4, b - 21, 9)
        c.rect(cx + 5, b - 24, 2, 5, p.stoneD)
        c.rect(cx - 1, b - 25, 1, 4, p.woodD); flag(&c, cx, b - 25, colour)
        for x in stride(from: cx - 13, to: cx - 9, by: 2) { c.rect(x, b - 3, 1, 3, p.woodL) }
        c.rect(cx - 13, b - 2, 4, 1, p.woodL)
    }

    /// Chimney smoke for lit cottages and houses (`dx` is the chimney's offset), and the bakery when it's busy.
    static func chimneySmoke(_ c: inout C, _ p: P, _ x: Int, _ top: Int, _ t: Double, rise: Double = 10, light: UInt32 = 0xcfcfd6, dark: UInt32 = 0x8a8f9c) {
        for k in 0..<3 {
            let q = (t * 0.5 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
            c.disc(Double(x) + sin(q * 6) * 1.2, Double(top) - q * rise, q < 0.6 ? 1 : 0, p.tint(RGBA(hex: light).mix(RGBA(hex: dark), q)))
        }
    }

    static func home(_ c: inout C, _ p: P, _ level: HomeLevel, _ cx: Int, _ b: Int, flag: RGBA, lit: Bool, smoke t: Double?) {
        switch level {
        case .none: break
        case .tent: tent(&c, p, cx, b, flag: flag)
        case .hut: hut(&c, p, cx, b, flag: flag, lit: lit)
        case .cottage:
            cottage(&c, p, cx, b, flag: flag, lit: lit)
            if lit, let t { chimneySmoke(&c, p, cx + 5, b - 19, t) }
        case .house:
            house(&c, p, cx, b, flag: flag, lit: lit)
            if lit, let t { chimneySmoke(&c, p, cx + 6, b - 25, t) }
        }
    }

    static let homeHeight: [HomeLevel: Int] = [.none: 0, .tent: 10, .hut: 15, .cottage: 19, .house: 25]
    static let homeScaffold: [HomeLevel: Int] = [.none: 0, .tent: 13, .hut: 15, .cottage: 19, .house: 21]

    static func windmill(_ c: inout C, _ p: P, _ cx: Int, _ b: Int) {
        for r in 0..<17 {
            let half = 4 - r / 6
            c.rect(cx - half, b - 1 - r, 2 * half + 1, 1, p.plaster); c.rect(cx + half - 1, b - 1 - r, 2, 1, p.plasterD)
        }
        c.rect(cx - 1, b - 4, 3, 4, p.door)
        c.rect(cx - 1, b - 10, 2, 2, p.glass)
        for i in 0..<3 { c.rect(cx - 3 + i, b - 20 + i, 7 - 2 * i, 1, p.roof) }
        c.rect(cx - 3, b - 18, 7, 1, p.roofD)
        snowCap(&c, p, cx - 3, b - 20, 7)
    }

    static func sails(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, angle: Double) {
        let hy = b - 17
        for k in 0..<4 {
            let a = angle + Double(k) * .pi / 2, ca = cos(a), sa = sin(a)
            for d in 1...11 { c.rect(cx + jsRound(ca * Double(d)), hy + jsRound(sa * Double(d)), 1, 1, p.woodD) }
            for d in 4...11 {
                for s in 1...2 {
                    c.rect(cx + jsRound(ca * Double(d) - sa * Double(s)), hy + jsRound(sa * Double(d) + ca * Double(s)), 1, 1, p.canvas)
                }
            }
        }
        c.rect(cx, hy, 1, 1, p.iron)
    }

    static func workshop(_ c: inout C, _ p: P, _ cx: Int, _ b: Int) {
        c.rect(cx - 9, b - 8, 19, 8, p.wood)
        for y in stride(from: b - 7, to: b, by: 2) { c.rect(cx - 9, y, 19, 1, p.woodD) }
        for i in 0..<3 { c.rect(cx - 10 + i, b - 11 + i, 21 - i * 2, 1, i == 2 ? p.roofD : p.iron) }
        c.rect(cx - 10, b - 9, 21, 1, p.iron)
        snowCap(&c, p, cx - 10, b - 11, 21)
        c.rect(cx - 3, b - 6, 7, 6, p.door); c.rect(cx - 3, b - 6, 7, 1, p.woodD)
        c.rect(cx + 6, b - 5, 2, 2, p.lit)
        c.rect(cx - 7, b - 15, 3, 5, p.stoneD)
        c.rect(cx + 11, b - 13, 1, 13, p.woodD)
    }

    static func workshopSmoke(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, _ t: Double) {
        for k in 0..<4 {
            let q = (t * 0.6 + Double(k) / 4).truncatingRemainder(dividingBy: 1)
            c.disc(Double(cx - 6) + sin(q * 5) * 1.5, Double(b - 16) - q * 12, q < 0.5 ? 1 : 0, p.smoke.mix(p.tint(0x8a8f9c), q))
        }
    }

    /// The test flag on the workshop's pole; `flutter` 1 is the second frame.
    static func workshopFlag(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, pass: Bool, flutter: Int = 0) {
        let colour = p.tint(pass ? 0x4caf50 : 0xe5533d)
        let rows = flutter == 0 ? [4, 3, 2] : [3, 4, 2]
        for (i, w) in rows.enumerated() { c.rect(cx + 12, b - 13 + i, w, 1, colour) }
    }

    static func bellTower(_ c: inout C, _ p: P, _ cx: Int, _ b: Int) {
        c.rect(cx - 3, b - 18, 7, 18, p.stone)
        for y in stride(from: b - 16, to: b, by: 3) { c.rect(cx - 3 + ((y / 3) & 1 != 0 ? 0 : 3), y, 1, 1, p.stoneD) }
        c.rect(cx - 1, b - 4, 3, 4, p.door)
        c.rect(cx - 2, b - 17, 5, 5, p.tint(0x2c2a33))
        for i in 0..<5 { c.rect(cx - i, b - 24 + i + 1, 2 * i + 1, 1, p.roof) }
        c.rect(cx - 4, b - 19, 9, 1, p.roofD)
        if p.snowy { c.rect(cx, b - 23, 1, 1, p.snow); c.rect(cx - 1, b - 22, 3, 1, p.snow) }
    }

    static func bell(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, swing: Int) {
        let gold = p.tint(0xe8c547), dark = p.tint(0xb8932f)
        c.rect(cx - 1 + swing, b - 16, 3, 2, gold); c.rect(cx - 1 + swing, b - 14, 3, 1, dark); c.rect(cx + swing, b - 13, 1, 1, dark)
    }

    static func lamp(_ c: inout C, _ p: P, _ x: Int, _ b: Int, lit: Bool) {
        c.rect(x, b - 8, 1, 8, p.iron)
        lampHead(&c, x, b, lit ? p.lampOn : p.tint(0x5b5b66))
        c.rect(x - 1, b - 11, 3, 1, p.iron)
    }

    static func lampHead(_ c: inout C, _ x: Int, _ b: Int, _ colour: RGBA) { c.rect(x - 1, b - 10, 3, 2, colour) }

    static func farm(_ c: inout C, _ p: P, _ x: Int, _ b: Int, growth: Double) {
        c.rect(x, b - 1, 9, 1, p.dirt); c.rect(x, b, 9, 1, p.dirtD)
        let g = min(1, growth), h = g < 0.25 ? 1 : g < 0.6 ? 2 : 3
        for i in 0..<4 {
            let px = x + 1 + i * 2
            c.rect(px, b - 1 - h, 1, h, p.leaf)
            if g >= 0.6 { c.rect(px, b - 2 - h, 1, 1, g >= 0.85 ? p.crop : p.tint(0xb8d45a)) }
        }
    }

    static func store(_ c: inout C, _ p: P, _ x: Int, _ b: Int, _ s: Stock) {
        let logs = min(15, (s.timber + 1) / 2)
        var n = 0
        rows: for row in 0..<5 {
            for i in 0..<(5 - row) {
                guard n < logs else { break rows }
                c.rect(x + row + i * 2, b - 1 - row, 2, 1, p.woodL); c.rect(x + row + i * 2 + 1, b - 1 - row, 1, 1, p.woodD)
                n += 1
            }
        }
        let stones = min(12, (s.stone + 1) / 2)
        for i in 0..<stones {
            let row = i / 4, col = i % 4
            c.rect(x + 12 + col * 2 + (row & 1), b - 1 - row, 2, 1, (i + row) % 2 != 0 ? p.stone : p.stoneD)
        }
        c.rect(x - 6, b - 3, 5, 3, p.wood); c.rect(x - 6, b - 3, 5, 1, p.woodL)
        let food = min(5, (s.grain + 3) / 4)
        for i in 0..<food { c.rect(x - 6 + i, b - 4 - (i & 1), 1, 1, p.tint(i % 2 != 0 ? 0xe5533d : 0xff9a3d)) }
    }

    static func fireLogs(_ c: inout C, _ p: P, _ cx: Int, _ b: Int) {
        c.rect(cx - 3, b - 1, 7, 1, p.woodD); c.rect(cx - 2, b - 2, 5, 1, p.wood)
    }

    static func flames(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, _ t: Double, power: Double = 1) {
        guard power > 0.05 else { return }
        let h = max(1, jsRound((3 + sin(t * 13) * 0.8 + sin(t * 7.3)) * power))
        for i in 0..<h {
            let w = max(1, 3 - i / 2), off = jsRound(sin(t * 11 + Double(i)) * 0.6)
            c.rect(cx - w / 2 + off, b - 3 - i, w, 1, i < 1 ? p.fireR : i < 3 ? p.fireO : p.fireY)
        }
        if power > 0.6 {
            c.rect(Double(cx) + Double(jsRound(sin(t * 3) * 2)), Double(b - 5 - h) - (t * 4).truncatingRemainder(dividingBy: 3), 1, 1, p.fireY)
        }
    }

    static func scaffold(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, _ w: Int, _ h: Int, _ t: Double) {
        let x0 = jsRound(Double(cx) - Double(w) / 2), x1 = x0 + w - 1
        c.rect(x0, b - h, 1, h, p.woodL); c.rect(x1, b - h, 1, h, p.woodL)
        for y in stride(from: b - 3, to: b - h, by: -4) { c.rect(x0, y, w, 1, p.woodL) }
        if sin(t * 9) > 0.6 { c.rect(cx + jsRound(sin(t * 3) * Double(w) / 3), b - h - 1, 1, 1, p.tint(0xfff6b0)) }
    }

    static func projectSite(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, _ w: Int, _ h: Int, _ k: Double, _ t: Double) {
        scaffold(&c, p, cx, b, w, h, t)
        let x = Double(cx) - Double(w) / 2
        c.rect(x, Double(b - h - 4), w, 2, p.tint(0x2a2d45))
        c.rect(x, Double(b - h - 4), max(1, jsRound(Double(w) * k)), 2, p.lit)
    }

    static func well(_ c: inout C, _ p: P, _ cx: Int, _ b: Int) {
        c.rect(cx - 3, b - 4, 7, 4, p.stone); c.rect(cx - 3, b - 4, 7, 1, p.stoneD); c.rect(cx - 2, b - 3, 5, 1, p.waterD)
        c.rect(cx - 3, b - 10, 1, 6, p.woodD); c.rect(cx + 3, b - 10, 1, 6, p.woodD)
        for i in 0..<3 { c.rect(cx - 4 + i, b - 12 + i, 9 - i * 2, 1, p.roof) }
        snowCap(&c, p, cx - 4, b - 12, 9)
        c.rect(cx, b - 9, 1, 3, p.tint(0xd8d8e0)); c.rect(cx - 1, b - 6, 3, 2, p.wood)
    }

    static func tree(_ c: inout C, _ p: P, _ x: Int, _ b: Int) {
        c.rect(x, b - 5, 1, 5, p.woodD); c.disc(Double(x), Double(b - 8), 3, p.leaf)
        c.rect(x - 2, b - 9, 1, 1, p.leaf.mix(RGBA(hex: 0xffffff), 0.3))
        if p.snowy { c.rect(x - 1, b - 11, 3, 1, p.snow) }
    }

    static func bush(_ c: inout C, _ p: P, _ x: Int, _ b: Int) {
        c.rect(x - 2, b - 2, 5, 2, p.leaf); c.rect(x - 1, b - 3, 3, 1, p.leaf)
        c.rect(x - 2, b - 1, 5, 1, p.leaf.mix(RGBA(hex: 0x000000), 0.25)); c.rect(x - 1, b - 3, 1, 1, p.leaf.mix(RGBA(hex: 0xffffff), 0.3))
        if p.snowy { c.rect(x - 1, b - 4, 3, 1, p.snow) }
    }

    static func pennant(_ c: inout C, _ p: P, _ x: Int, _ b: Int, _ colour: RGBA) {
        c.rect(x, b - 9, 1, 9, p.woodD); c.rect(x + 1, b - 9, 3, 1, colour); c.rect(x + 1, b - 8, 2, 1, colour)
    }

    static func stream(_ c: inout C, _ p: P, _ x0: Int, _ x1: Int, _ b: Int, _ t: Double) {
        c.rect(x0, b, x1 - x0, 1, p.water); c.rect(x0 + 1, b + 1, x1 - x0 - 2, 3, p.waterD)
        let span = Double(x1 - x0 - 6)
        guard span > 0 else { return }
        for i in 0..<3 {
            let q = (t * 6 + Double(i * 11)).truncatingRemainder(dividingBy: span)
            c.rect(Double(x0 + 3) + q, Double(b + 1 + i % 2), 2, 1, p.waterL)
        }
    }

    static func bridge(_ c: inout C, _ p: P, _ x0: Int, _ x1: Int, _ b: Int) {
        let n = x1 - x0
        func arc(_ i: Int) -> Int { b - 3 - jsRound(sin(Double(i) / Double(n) * .pi) * 4) }
        for i in 0...n {
            c.rect(x0 + i, arc(i), 1, 2, i % 4 == 0 ? p.woodD : p.plank); c.rect(x0 + i, arc(i) - 4, 1, 1, p.wood)
        }
        for i in stride(from: 0, through: n, by: 6) { c.rect(x0 + i, arc(i) - 4, 1, 4, p.woodD) }
        c.rect(x0, b - 2, 2, 3, p.stoneD); c.rect(x1 - 1, b - 2, 2, 3, p.stoneD)
    }

    static func bakery(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, lit: Bool) {
        c.rect(cx - 8, b - 9, 17, 9, p.brick)
        for y in stride(from: b - 8, to: b, by: 2) {
            for x in stride(from: cx - 8 + ((y - b) & 2 != 0 ? 1 : 3), to: cx + 9, by: 4) { c.rect(x, y, 2, 1, p.brickD) }
        }
        let cream = p.tint(0xf2e6c8)
        c.rect(cx - 9, b - 10, 19, 1, cream); c.rect(cx - 9, b - 11, 19, 1, p.tint(0xe5533d))
        for x in stride(from: cx - 9, to: cx + 10, by: 4) { c.rect(x, b - 11, 2, 1, cream) }
        for i in 0..<5 { c.rect(cx - 7 + i, b - 16 + i, 15 - i * 2, 1, p.roof) }
        snowCap(&c, p, cx - 7, b - 16, 15)
        c.rect(cx - 1, b - 5, 3, 5, p.door)
        c.rect(cx - 6, b - 6, 4, 3, lit ? p.lit : p.glass); c.rect(cx + 3, b - 6, 4, 3, lit ? p.lit : p.glass)
        c.rect(cx + 4, b - 19, 2, 5, p.stoneD)
        c.rect(cx - 6, b - 3, 2, 1, p.tint(0xe8b25a)); c.rect(cx + 4, b - 3, 3, 1, p.tint(0xd49a4a))
    }

    static func library(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, lit: Bool, books: Int) {
        c.rect(cx - 8, b - 12, 16, 12, p.plaster)
        c.rect(cx - 9, b - 13, 18, 1, p.stoneD)
        for i in 0..<4 { c.rect(cx - 9 + i, b - 17 + i, 18 - i * 2, 1, i == 3 ? p.roofD : p.tint(0x4f6fa8)) }
        snowCap(&c, p, cx - 9, b - 17, 18)
        for px in [cx - 7, cx - 3, cx + 2, cx + 6] { c.rect(px, b - 11, 1, 11, p.plasterD) }
        c.rect(cx - 1, b - 5, 3, 5, p.door)
        let colours = [p.book1, p.book2, p.book3, p.tint(0xe8c547)]
        for i in 0..<min(10, max(0, books)) {
            c.rect(cx - 6 + i % 5 + (i >= 5 ? 7 : 0), b - 9 + i % 2, 1, 3, colours[i % 4])
        }
        if lit {
            let glow = p.lit.alpha(0.55)
            c.rect(cx - 6, b - 9, 4, 3, glow); c.rect(cx + 2, b - 9, 4, 3, glow)
        }
    }

    static func dock(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, _ t: Double, boat: Bool) {
        c.rect(cx - 9, b - 2, 18, 1, p.plank); c.rect(cx - 9, b - 1, 18, 1, p.woodD)
        for x in stride(from: cx - 8, to: cx + 9, by: 5) { c.rect(x, b - 1, 1, 4, p.woodD) }
        guard boat else { return }
        let bob = jsRound(sin(t * 2) * 0.6)
        c.rect(cx - 4, b + bob, 9, 1, p.wood); c.rect(cx - 3, b + 1 + bob, 7, 1, p.woodD)
        c.rect(cx, b - 7 + bob, 1, 7, p.woodD)
        for i in 0..<5 { c.rect(cx + 1, b - 7 + i + bob, 4 - Int(Double(i) * 0.7), 1, p.tint(0xf2efe6)) }
    }

    static func lighthouse(_ c: inout C, _ p: P, _ cx: Int, _ b: Int, lit: Bool) {
        let red = p.tint(0xe5533d), white = p.tint(0xf4efe6)
        for r in 0..<26 {
            let half = 4 - r / 9
            c.rect(cx - half, b - 1 - r, 2 * half + 1, 1, (r / 5) % 2 != 0 ? red : white)
        }
        c.rect(cx - 4, b - 27, 9, 1, p.iron)
        c.rect(cx - 2, b - 31, 5, 4, lit ? p.lampOn : p.tint(0x3a4160))
        c.rect(cx - 2, b - 31, 1, 4, p.iron); c.rect(cx + 2, b - 31, 1, 4, p.iron)
        for i in 0..<3 { c.rect(cx - 2 + i, b - 34 + i, 5 - i * 2, 1, p.roofD) }
        if p.snowy { c.rect(cx - 1, b - 33, 3, 1, p.snow) }
        c.rect(cx - 1, b - 4, 3, 4, p.door)
    }

    static func rock(_ c: inout C, _ p: P, _ x: Int, _ b: Int) {
        c.rect(x, b - 3, 14, 3, p.stoneD); c.rect(x + 1, b - 4, 12, 1, p.stone)
    }

    /// The lighthouse beam at time `t`, added as light.
    static func beam(_ c: inout C, _ cx: Int, _ b: Int, _ t: Double) {
        let s = sin(t * 1.2), length = 70 * abs(s), dir: Double = s < 0 ? -1 : 1, spread = 1 + 4 * abs(s)
        let colour = RGBA(hex: 0xfff0b4), y0 = Double(b - 29)
        let steps = Int(length.rounded(.down))
        if steps > 0 {
            for i in 0...steps {
                let k = Double(i) / length, half = spread * k
                let x = Int((Double(cx) + dir * Double(i)).rounded(.down))
                for y in Int((y0 - half).rounded(.down))...Int((y0 + half).rounded(.up)) where abs(Double(y) + 0.5 - y0) <= half + 0.5 {
                    c.light(x, y, colour, 0.28)
                }
            }
        }
        c.glow(Double(cx) + 0.5, y0, 8, colour, 0.5)
    }

    static func stars(_ c: inout C, width: Int, height: Int, darkness: Double, _ t: Double, seed: UInt32 = 3) {
        guard darkness >= 0.25 else { return }
        var rng = Mulberry(seed: seed)
        let colour = RGBA(hex: 0xffffff).alpha((darkness - 0.25) * 1.2)
        for i in 0..<40 {
            let x = Int(rng.next() * Double(width)), y = Int(rng.next() * Double(height) * 0.5)
            if (sin(t * 2 + Double(i)) + 1) / 2 > 0.25 { c.rect(c.originX + x, c.originY + y, 1, 1, colour) }
        }
    }

    static func fallingSnow(_ c: inout C, width: Int, height: Int, _ t: Double) {
        let white = RGBA(hex: 0xffffff)
        for i in 0..<40 {
            let x = (Double(i * 53) + t * Double(4 + i % 3)).truncatingRemainder(dividingBy: Double(width))
            let y = (Double(i * 29) + t * Double(6 + i % 4)).truncatingRemainder(dividingBy: Double(height))
            c.rect(Double(c.originX) + x, Double(c.originY) + y, 1, 1, white)
        }
    }
}

/// The prototype's mulberry32 generator, so star fields match.
struct Mulberry {
    private var a: UInt32
    init(seed: UInt32) { a = seed }

    mutating func next() -> Double {
        a = a &+ 0x6d2b_79f5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
}
