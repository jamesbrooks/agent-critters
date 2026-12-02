import Foundation

extension VillageArt {
    static let outskirtsWidth = 120
    /// On the sea side, open water from the edge nearest home, then a strip of sand before the road.
    static let outskirtsSea = 34
    static let outskirtsSand = 6

    /// Another display's strip: a dirt road the whole way across, the village's farm fields and a signpost on the side nearest home,
    /// and trees. A display right of home (`homeIsLeft`) faces the sea, so the water carries on there before the land starts.
    static func outskirts(village v: Village, homeIsLeft: Bool, hour: Double, season: Season, width: Int = outskirtsWidth) -> PixelCanvas {
        let p = VillagePalette(time: TimeOfDay(hour: hour), season: season)
        let shore = homeIsLeft ? outskirtsSea + outskirtsSand : 0
        let W = max(width, outskirtsWidth + shore), G = stripGround
        var c = PixelCanvas(width: W, height: stripHeight)
        func x(_ at: Int, _ w: Int = 1) -> Int { homeIsLeft ? shore + at : W - at - w }
        c.rect(shore, G, W - shore, 1, p.grass)
        c.rect(shore, G + 1, W - shore, 2, p.grassD)
        c.rect(shore, G + 1, W - shore, 1, p.dirt)
        c.rect(shore, G + 2, W - shore, 1, p.dirtD)
        c.rect(0, G + 3, W, 1, shadowColour)
        if homeIsLeft {
            c.clip = (0, G, outskirtsSea, G + 3)
            c.rect(0, G, outskirtsSea, 3, p.waterD)
            stream(&c, p, -6, outskirtsSea + 1, G, 0)
            c.clip = nil
            c.rect(outskirtsSea, G, outskirtsSand, 3, p.sand)
            c.rect(outskirtsSea - 1, G, 1, 1, p.sand)
        }
        for i in 0..<min(v.farms.count, 4) {
            farm(&c, p, x(36 + i * 11, 9), G, growth: v.farms[i].growth)
        }
        let post = x(92)
        c.rect(post, G - 9, 1, 9, p.woodD)
        let board = homeIsLeft ? post - 4 : post - 1
        c.rect(board, G - 9, 6, 3, p.wood)
        c.rect(board, G - 9, 6, 1, p.woodL)
        c.rect(homeIsLeft ? board - 1 : board + 6, G - 8, 1, 1, p.wood)
        tree(&c, p, x(100), G)
        var rng = Mulberry(seed: UInt32(truncatingIfNeeded: W))
        var at = 150
        while at < W - shore - 6 {
            tree(&c, p, x(at), G)
            at += 50 + Int(rng.next() * 70)
        }
        c.outline(outlineColour)
        return c
    }
}
