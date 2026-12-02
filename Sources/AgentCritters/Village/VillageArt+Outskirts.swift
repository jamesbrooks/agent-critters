import Foundation

extension VillageArt {
    static let outskirtsWidth = 120

    /// The edge of another display's strip: a dirt road from the side nearest the village, its farm fields and a signpost pointing home.
    static func outskirts(village v: Village, homeIsLeft: Bool, hour: Double, season: Season) -> PixelCanvas {
        let p = VillagePalette(time: TimeOfDay(hour: hour), season: season)
        let W = outskirtsWidth, G = stripGround
        var c = PixelCanvas(width: W, height: stripHeight)
        func x(_ at: Int, _ w: Int = 1) -> Int { homeIsLeft ? at : W - at - w }
        c.rect(x(0, 104), G, 104, 1, p.grass)
        c.rect(x(0, 104), G + 1, 104, 2, p.grassD)
        c.rect(x(0, 96), G + 1, 96, 1, p.dirt)
        c.rect(x(0, 96), G + 2, 96, 1, p.dirtD)
        c.rect(x(0, 104), G + 3, 104, 1, shadowColour)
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
        c.outline(outlineColour)
        return c
    }
}
