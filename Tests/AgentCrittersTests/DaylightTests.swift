import Foundation
import Testing
@testable import AgentCritters

@Suite struct DaylightTests {
    func noon(_ y: Int, _ m: Int, _ d: Int, _ zone: String) -> (Date, TimeZone) {
        let tz = TimeZone(identifier: zone)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return (cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!, tz)
    }

    func sun(_ lat: Double, _ lon: Double, _ y: Int, _ m: Int, _ d: Int, _ zone: String) -> Daylight.Sun {
        let (date, tz) = noon(y, m, d, zone)
        return Daylight.sun(latitude: lat, longitude: lon, date: date, timeZone: tz).sun
    }

    func hours(_ hhmm: String) -> Double {
        let p = hhmm.split(separator: ":").compactMap { Double($0) }
        return p[0] + p[1] / 60
    }

    @Test func sunriseAndSunsetMatchKnownTimes() {
        let cases: [(Double, Double, Int, Int, String, String, String)] = [
            (51.508, -0.125, 6, 21, "Europe/London", "04:43", "21:21"),
            (51.508, -0.125, 12, 21, "Europe/London", "08:04", "15:53"),
            (-33.867, 151.217, 6, 21, "Australia/Sydney", "07:00", "16:54"),
            (-33.867, 151.217, 12, 21, "Australia/Sydney", "05:41", "20:05"),
            (64.15, -21.85, 6, 21, "Atlantic/Reykjavik", "02:55", "24:03"),
            (64.15, -21.85, 12, 21, "Atlantic/Reykjavik", "11:22", "15:29"),
        ]
        for (lat, lon, m, d, zone, rise, set) in cases {
            guard case .rises(let r, let s) = sun(lat, lon, 2026, m, d, zone) else {
                Issue.record("no sunrise in \(zone) on \(m)-\(d)"); continue
            }
            #expect(abs(r - hours(rise)) < 10.0 / 60, "\(zone) \(m)-\(d) sunrise \(r)")
            #expect(abs(s - hours(set)) < 10.0 / 60, "\(zone) \(m)-\(d) sunset \(s)")
        }
    }

    @Test func polarDayAndNight() {
        #expect(sun(78.2, 15.6, 2026, 6, 21, "Arctic/Longyearbyen") == .polarDay)
        guard case .polarNight(let noon) = sun(78.2, 15.6, 2026, 12, 21, "Arctic/Longyearbyen") else {
            Issue.record("expected polar night"); return
        }
        #expect(abs(noon - 11.9) < 0.25)
        let day = Daylight(sun: .polarDay)
        #expect([0.0, 6, 12, 18, 23.9].allSatisfy { day.time($0) == .day })
        let night = Daylight(sun: .polarNight(noon: 12))
        #expect(night.time(12) == .dusk && night.time(11.5) == .dusk && night.time(12.9) == .dusk)
        #expect(night.time(10.5) == .night && night.time(14) == .night && night.time(0) == .night)
    }

    @Test func theFixedHoursAreUnchanged() {
        for step in 0..<(48 * 4) {
            let h = Double(step) / 4 + 0.01
            #expect(Daylight.fixed.time(h) == TimeOfDay(hour: h), "hour \(h)")
            #expect(abs(Daylight.fixed.clock(h) - h.truncatingRemainder(dividingBy: 24)) < 1e-9, "hour \(h)")
        }
    }

    @Test func timeOfDayFollowsTheSun() {
        let winter = Daylight(sun: .rises(sunrise: 8, sunset: 16))
        let cases: [(Double, TimeOfDay)] = [
            (7.4, .night), (7.6, .golden), (9.4, .golden), (9.6, .day), (14.4, .day), (14.6, .golden),
            (15.9, .golden), (16.1, .dusk), (17.4, .dusk), (17.6, .night), (23, .night), (2, .night),
        ]
        for (h, want) in cases { #expect(winter.time(h) == want, "hour \(h)") }
    }

    @Test func veryShortAndVeryLongDaysKeepTheirOrder() {
        let short = Daylight(sun: .rises(sunrise: 11, sunset: 13))
        #expect(short.time(10.4) == .night && short.time(10.6) == .golden && short.time(12) == .golden)
        #expect(short.time(13.1) == .dusk && short.time(14.6) == .night)
        #expect(!(0..<96).contains { short.time(Double($0) / 4) == .day })
        let long = Daylight(sun: .rises(sunrise: 2, sunset: 25))
        #expect(long.time(12) == .day && long.time(24.5) == .golden && long.time(1.2) == .dusk && long.time(1.8) == .golden)
        #expect(!(0..<96).contains { long.time(Double($0) / 4) == .night })
        var last = short.clock(0)
        for step in 1..<96 {
            let c = short.clock(Double(step) / 4)
            #expect(c >= last || last - c > 20, "at \(Double(step) / 4)")
            last = c
        }
    }

    @Test func readsZoneTab() {
        let text = "# comment\nIS\t+6409-02151\tAtlantic/Reykjavik\nGB\t+513030-0000731\tEurope/London\nAU\t-3352+15113\tAustralia/Sydney\tNSW\nXX\tbad\tNowhere/Bad\n"
        let tab = Daylight.parse(zoneTab: text)
        #expect(tab.count == 3)
        #expect(abs(tab["Atlantic/Reykjavik"]!.latitude - 64.15) < 0.001 && abs(tab["Atlantic/Reykjavik"]!.longitude + 21.85) < 0.001)
        #expect(abs(tab["Europe/London"]!.latitude - 51.5083) < 0.001 && abs(tab["Europe/London"]!.longitude + 0.1253) < 0.001)
        #expect(tab["Australia/Sydney"]!.latitude < 0)
    }

    @Test func unknownZonesKeepTheFixedHours() {
        let (date, _) = noon(2026, 12, 21, "Europe/London")
        for zone in ["UTC", "Etc/GMT+5", "GMT"] {
            #expect(Daylight.current(date: date, timeZone: TimeZone(identifier: zone)!) == .fixed, "\(zone)")
        }
    }

    @Test func theMacsZoneIsLookedUp() {
        let (date, tz) = noon(2026, 12, 21, "Europe/London")
        guard Daylight.coordinates(tz) != nil else { return }
        guard case .rises(let r, let s) = Daylight.current(date: date, timeZone: tz).sun else {
            Issue.record("London should have a sunrise"); return
        }
        #expect(abs(r - 8.07) < 0.2 && abs(s - 15.88) < 0.2)
        #expect(Daylight.current(date: date, timeZone: tz) == Daylight.current(date: date.addingTimeInterval(3600), timeZone: tz))
    }
}

@Suite struct DaylightCLITests {
    @Test func sunPrintsTimesPerZone() {
        let out = VillageCLI.run(["sun", "Europe/London", "UTC", "Arctic/Longyearbyen", "--date", "2026-12-21"])
        #expect(out.status == 0)
        #expect(out.text.contains("Europe/London") && out.text.contains("sunrise 08:0") && out.text.contains("sunset 15:5"))
        #expect(out.text.contains("fixed hours") && out.text.contains("doesn't rise"))
        #expect(VillageCLI.run(["sun", "Nowhere/Atlantis"]).status == 2)
        #expect(VillageCLI.run(["sun", "--date", "soon"]).status == 2)
    }
}
