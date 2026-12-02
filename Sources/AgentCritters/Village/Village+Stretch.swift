import Foundation

extension Village {
    /// Where an x from the sim's world lands once the world is stretched to `width`.
    static func stretch(_ x: Int, from: Int, to width: Int) -> Int {
        guard from > 0, width > from else { return x }
        return Int((Double(x) * Double(width) / Double(from)).rounded())
    }

    /// The same village laid out across a wider world: buildings keep their size and the gaps between them grow.
    func stretched(to target: Int) -> Village {
        guard target > width else { return self }
        func s(_ x: Int) -> Int { Self.stretch(x, from: width, to: target) }
        var v = self
        v.width = target
        v.districts = districts.map { var d = $0; d.x = s(d.x); d.fireX = d.x + ($0.fireX - $0.x); return d }
        v.buildings = buildings.map { var b = $0; b.x = s(b.x); return b }
        v.sites = sites.map { var x = $0; x.x = s(x.x); return x }
        v.lamps = lamps.map { var l = $0; l.x = s(l.x); return l }
        v.farms = farms.enumerated().map { i, f in
            var f = f
            f.x = s(farms[0].x) + (f.x - farms[0].x)
            return f
        }
        v.events = events.map { var e = $0; e.x = s(e.x); return e }
        v.store = store.map(s)
        v.stream = stream.map(s)
        v.sea = sea.map(s)
        return v
    }
}
