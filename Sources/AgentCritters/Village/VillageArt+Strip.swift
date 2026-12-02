import Foundation

/// The village for the live strip: one transparent static image plus a few small animated parts drawn over it.
/// Coordinates are art pixels from the image's top-left; the image is `village.width` wide and the ground row is `ground`.
struct StripArt: Sendable {
    struct Part: Sendable {
        enum Kind: Hashable, Sendable {
            case sails, smoke, bell, flag
            case fire(clan: String)
            case lamp(x: Int)
        }

        var kind: Kind
        var x: Int
        var y: Int
        /// Prerendered frames, each with its own outline. A still part has one frame.
        var frames: [PixelCanvas]
        var fps: Double
        /// True when this part should animate now; otherwise show `frames[0]`.
        var active: Bool

        func frame(at clock: Double) -> Int { active && frames.count > 1 ? Int(clock * fps) % frames.count : 0 }
    }

    var image: PixelCanvas
    var ground: Int
    var parts: [Part]

    /// The static image with every part's frame for `clock` drawn on top, for exports and checks.
    func flattened(clock: Double = 0) -> PixelCanvas {
        var out = image
        for part in parts { out.draw(part.frames[part.frame(at: clock)]) }
        return out
    }
}

extension VillageArt {
    /// The strip's art: transparent, with an outline around every silhouette, a soft ground shadow and a dirt path,
    /// grass only under the village. Animated pieces come back as parts; at most the signals in `live` animate.
    static func strip(village v: Village, live: VillageLive, hour: Double, season: Season, clock: Double = 0) -> StripArt {
        let p = VillagePalette(time: TimeOfDay(hour: hour), season: season)
        let G = stripGround
        let painter = Painter(v: v, live: live, p: p, clock: clock, G: G, H: stripHeight, strip: true)
        var image = PixelCanvas(width: v.width, height: stripHeight)
        painter.world(&image)
        image.outline(outlineColour)

        var parts = [StripArt.Part]()
        func add(_ kind: StripArt.Part.Kind, _ x: Int, _ y: Int, _ w: Int, _ h: Int, count: Int, fps: Double, active: Bool,
                 state: Int = 0, draw: (inout PixelCanvas, Int) -> Void) {
            let key = FrameCache.Key(kind: kind, x: x, y: y, w: w, h: h, count: count, state: state, time: p.time, season: p.season,
                                     under: image.crop(x: x - 1, y: y - 1, width: w + 2, height: h + 2).contentHash)
            let frames = FrameCache.shared.frames(key) {
                (0..<count).map { i in
                    var f = PixelCanvas(width: w, height: h, originX: x, originY: y)
                    draw(&f, i)
                    f.outline(outlineColour) { image.isSolid(worldX: $0, worldY: $1) }
                    return f
                }
            }
            parts.append(StripArt.Part(kind: kind, x: x, y: y, frames: frames, fps: fps, active: active && count > 1))
        }

        let hasSite = { (c: Civic) in site(v, c) != nil }
        if let mill = building(v, .windmill), !hasSite(.windmill) {
            let n = live.working ? 4 : 1
            add(.sails, mill.x - 12, G - 29, 25, 25, count: n, fps: 6, active: live.working) { c, i in
                sails(&c, p, mill.x, G, angle: Double(i) * .pi / 8)
            }
        }
        if let shop = building(v, .workshop), !hasSite(.workshop) {
            if live.commandRunning {
                add(.smoke, shop.x - 10, G - 30, 9, 17, count: 4, fps: 6, active: true) { c, i in
                    workshopSmoke(&c, p, shop.x, G, Double(i) / (0.6 * 16))
                }
            }
            if let pass = live.lastTest {
                add(.flag, shop.x + 11, G - 14, 6, 5, count: 2, fps: 2, active: false, state: pass ? 1 : 0) { c, i in
                    workshopFlag(&c, p, shop.x, G, pass: pass, flutter: i)
                }
            }
        }
        if let tower = building(v, .bell), !hasSite(.bell) {
            let swings = live.blocked ? [0, 1, 0, -1] : [0]
            add(.bell, tower.x - 2, G - 16, 5, 4, count: swings.count, fps: 4, active: live.blocked) { c, i in
                bell(&c, p, tower.x, G, swing: swings[i])
            }
        }
        for d in v.districts where live.fires.contains(d.clan) {
            add(.fire(clan: d.clan), d.fireX - 4, G - 14, 9, 13, count: 4, fps: 6, active: true) { c, i in
                flames(&c, p, d.fireX, G, Double(i) * 0.13 + 0.05)
            }
        }
        if p.time.lampsLit {
            for l in v.lamps {
                add(.lamp(x: l.x), l.x - 1, G - 10, 3, 2, count: 2, fps: 3, active: false) { c, i in
                    lampHead(&c, l.x, G, i == 0 ? p.lampOn : RGBA(hex: 0xffe39a))
                }
            }
        }

        painter.glows(&image)
        return StripArt(image: image, ground: G, parts: parts)
    }
}

/// Animated frames by what they show and what's under them, so a strip re-render only draws what changed.
final class FrameCache: @unchecked Sendable {
    struct Key: Hashable {
        var kind: StripArt.Part.Kind
        var x, y, w, h, count, state: Int
        var time: TimeOfDay
        var season: Season
        var under: UInt64
    }

    static let shared = FrameCache()
    private let lock = NSLock()
    private var entries: [Key: [PixelCanvas]] = [:]

    func frames(_ key: Key, make: () -> [PixelCanvas]) -> [PixelCanvas] {
        lock.lock()
        if let hit = entries[key] { lock.unlock(); return hit }
        lock.unlock()
        let made = make()
        lock.lock()
        if entries.count > 256 { entries.removeAll() }
        entries[key] = made
        lock.unlock()
        return made
    }
}
