import Foundation

/// Sunrise and sunset for a day, in local hours, from the time zone's coordinates in zone.tab. Nothing is asked for or sent.
struct Daylight: Equatable, Sendable {
    enum Sun: Equatable, Sendable {
        case rises(sunrise: Double, sunset: Double)
        /// The sun stays up all day.
        case polarDay
        /// The sun stays down; `noon` is when it comes closest.
        case polarNight(noon: Double)
    }

    var sun: Sun

    /// The fixed hours the village always used: golden from 06:00, day 08:00 to 17:00, dusk 18:30 to 20:00.
    static let fixed = Daylight(sun: .rises(sunrise: 6.5, sunset: 18.5))

    /// Where the fixed schedule's edges fall: night ends, day starts, day ends, dusk starts, dusk ends.
    private static let fixedEdges: [Double] = [6, 8, 17, 18.5, 20]

    /// Maps a local hour onto the fixed schedule's clock, so `TimeOfDay(hour:)` and the peek's sky follow the real sun.
    func clock(_ hour: Double) -> Double {
        let h = hour.truncatingRemainder(dividingBy: 24) + (hour < 0 ? 24 : 0)
        switch sun {
        case .polarDay: return 12
        case .polarNight(let noon):
            let d = abs((h - noon + 36).truncatingRemainder(dividingBy: 24) - 12)
            return d < 1 ? 19.25 : 22
        case .rises(let r, let s):
            var edges = [r - 0.5, r + 1.5, s - 1.5, s, s + 1.5, r + 23.5]
            if edges[1] > edges[2] { edges[1] = (r + s) / 2; edges[2] = edges[1] }
            if edges[4] > edges[5] { edges[4] = (s + r + 24) / 2; edges[5] = edges[4]; edges[0] = edges[5] - 24 }
            let fixed = Self.fixedEdges + [30]
            var x = h
            while x < edges[0] { x += 24 }
            while x >= edges[5] { x -= 24 }
            for i in 0..<5 where x < edges[i + 1] {
                let span = edges[i + 1] - edges[i]
                let out = fixed[i] + (x - edges[i]) / span * (fixed[i + 1] - fixed[i])
                return out.truncatingRemainder(dividingBy: 24)
            }
            return Self.fixedEdges[0]
        }
    }

    func time(_ hour: Double) -> TimeOfDay { TimeOfDay(hour: clock(hour)) }

    /// NOAA's approximate sunrise equation for the local calendar day of `date`, with latitude and longitude in degrees (east positive).
    static func sun(latitude: Double, longitude: Double, date: Date, timeZone: TimeZone) -> Daylight {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let midnight = cal.startOfDay(for: date)
        let c = cal.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let noonUTC = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: 12))!
        let n = (noonUTC.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545).rounded()
        let rad = Double.pi / 180
        let j = n - longitude / 360
        let m = (357.5291 + 0.98560028 * j).truncatingRemainder(dividingBy: 360)
        let centre = 1.9148 * sin(m * rad) + 0.02 * sin(2 * m * rad) + 0.0003 * sin(3 * m * rad)
        let lambda = (m + centre + 180 + 102.9372).truncatingRemainder(dividingBy: 360)
        let transit = 2_451_545 + j + 0.0053 * sin(m * rad) - 0.0069 * sin(2 * lambda * rad)
        let dec = asin(sin(lambda * rad) * sin(23.44 * rad))
        let cosW = (sin(-0.833 * rad) - sin(latitude * rad) * sin(dec)) / (cos(latitude * rad) * cos(dec))
        func local(_ julian: Double) -> Double {
            Date(timeIntervalSince1970: (julian - 2_440_587.5) * 86_400).timeIntervalSince(midnight) / 3600
        }
        if cosW < -1 { return Daylight(sun: .polarDay) }
        if cosW > 1 { return Daylight(sun: .polarNight(noon: local(transit))) }
        let w = acos(cosW) / rad / 360
        return Daylight(sun: .rises(sunrise: local(transit - w), sunset: local(transit + w)))
    }

    // MARK: Where the Mac is

    /// The time zone's coordinates in degrees, or nil for a zone zone.tab doesn't list (UTC, Etc/...).
    static func coordinates(_ timeZone: TimeZone) -> (latitude: Double, longitude: Double)? {
        zoneTab[timeZone.identifier]
    }

    private static let zoneTab: [String: (latitude: Double, longitude: Double)] = {
        guard let text = try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8) else { return [:] }
        return parse(zoneTab: text)
    }()

    static func parse(zoneTab text: String) -> [String: (latitude: Double, longitude: Double)] {
        var out: [String: (latitude: Double, longitude: Double)] = [:]
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let cols = line.split(separator: "\t")
            guard cols.count >= 3, let at = parse(coordinates: String(cols[1])) else { continue }
            out[String(cols[2])] = at
        }
        return out
    }

    /// ISO 6709 as zone.tab writes it: ±DDMM±DDDMM or ±DDMMSS±DDDMMSS.
    static func parse(coordinates s: String) -> (latitude: Double, longitude: Double)? {
        guard let split = s.dropFirst().firstIndex(where: { $0 == "+" || $0 == "-" }) else { return nil }
        func angle(_ part: Substring, degreeDigits: Int) -> Double? {
            guard let sign = part.first, sign == "+" || sign == "-" else { return nil }
            let digits = Array(part.dropFirst())
            guard digits.count == degreeDigits + 2 || digits.count == degreeDigits + 4, digits.allSatisfy(\.isNumber) else { return nil }
            func num(_ a: Int, _ b: Int) -> Double { Double(String(digits[a..<b]))! }
            var v = num(0, degreeDigits) + num(degreeDigits, degreeDigits + 2) / 60
            if digits.count == degreeDigits + 4 { v += num(degreeDigits + 2, degreeDigits + 4) / 3600 }
            return sign == "-" ? -v : v
        }
        guard let lat = angle(s[..<split], degreeDigits: 2), let lon = angle(s[split...], degreeDigits: 3) else { return nil }
        return (lat, lon)
    }

    // MARK: Today, cached

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: (key: String, value: Daylight)?

    /// Today's daylight where the Mac's time zone is, worked out once a day; the fixed hours when the zone has no place.
    static func current(date: Date = Date(), timeZone: TimeZone = .current) -> Daylight {
        guard let at = coordinates(timeZone) else { return .fixed }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        let key = "\(timeZone.identifier) \(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        return lock.withLock {
            if let cached, cached.key == key { return cached.value }
            let value = sun(latitude: at.latitude, longitude: at.longitude, date: date, timeZone: timeZone)
            cached = (key, value)
            return value
        }
    }
}
