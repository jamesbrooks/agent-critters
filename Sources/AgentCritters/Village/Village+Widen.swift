import Foundation

extension Village {
    /// How far the sim's world sits from the left edge once widened: the frontier's width. Zero at the sim's own width.
    var frontier: Int { max(0, width - VillageLayout.width) }

    /// Where an x from the sim's world lands once the world is widened to `width`.
    static func widen(_ x: Int, from: Int = VillageLayout.width, to width: Int) -> Int { x + max(0, width - from) }

    /// The same village on a wider world: the sim's world keeps its spacing against the shore on the right, and the
    /// ground to its left is frontier.
    func widened(to target: Int) -> Village {
        guard target > width else { return self }
        let d = target - width
        var v = self
        v.width = target
        v.districts = districts.map { var x = $0; x.x += d; x.fireX += d; return x }
        v.buildings = buildings.map { var b = $0; b.x += d; return b }
        v.sites = sites.map { var s = $0; s.x += d; return s }
        v.lamps = lamps.map { var l = $0; l.x += d; return l }
        v.farms = farms.map { var f = $0; f.x += d; return f }
        v.events = events.map { var e = $0; e.x += d; return e }
        v.store = store.map { $0 + d }
        v.stream = stream.map { $0 + d }
        v.sea = sea.map { $0 + d }
        return v
    }
}
