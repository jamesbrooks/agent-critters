import Foundation

/// `AgentCritters --village <command>`: reads or deletes the village's files and exits, without starting the app.
enum VillageCLI {
    static let commands = "ledger, forget, peek, postcard, gif, render, sample, stats, sun, demo, postcard-demo"
    /// The home strip's width in village pixels when it can't be worked out: a 1728 pt MacBook at scale 3.
    static let defaultStripWidth = 576
    static let forgetNotification = Notification.Name("net.jamesbrooks.agent-critters.village-forget")
    static let peekNotification = Notification.Name("net.jamesbrooks.agent-critters.village-peek")

    static func run(_ args: [String], store: DayStore = DayStore(), dayEnd: Int = Settings.load().villageDayEnd,
                    now: Date = Date(), calendar: Calendar = .current, stripWidth: Int = defaultStripWidth) -> (status: Int32, text: String) {
        switch args.first {
        case "ledger" where args.count == 1:
            let day = VillageClock(dayEnd: dayEnd, calendar: calendar).slot(now).day
            guard let file = store.load(day) else { return (0, "No village ledger for \(day) yet.") }
            return (0, ledger(file))
        case "forget" where args.count == 1:
            if store.base == DayStore(environment: [:]).base {
                DistributedNotificationCenter.default().postNotificationName(forgetNotification, object: nil, userInfo: nil, deliverImmediately: true)
                usleep(300_000)
            }
            do {
                return (0, try store.forget() ? "Deleted the village's files in \(store.base.path)." : "There were no village files to delete.")
            } catch {
                return (1, "Couldn't delete \(store.base.path): \(error.localizedDescription)")
            }
        case "peek" where args.count == 1:
            DistributedNotificationCenter.default().postNotificationName(peekNotification, object: nil, userInfo: nil, deliverImmediately: true)
            return (0, "")
        case "postcard":
            return postcard(Array(args.dropFirst()), store: store, dayEnd: dayEnd, now: now, width: stripWidth)
        case "gif" where args.count == 2 || args.count == 3:
            return gif(Array(args.dropFirst()), store: store, width: stripWidth)
        case "render":
            return render(Array(args.dropFirst()), store: store, width: stripWidth)
        case "sun":
            return sun(Array(args.dropFirst()), now: now)
        case "sample" where args.count == 3 || args.count == 4:
            guard let busy = SampleDays.Busy(rawValue: args[1]) else { return (2, "sample takes \(profiles)") }
            let seed = args.count == 4 ? UInt32(args[3]) : 1
            guard let seed else { return (2, "the seed is a whole number") }
            let file = SampleDays.make(busy, seed: seed, day: "2026-12-02")
            guard let data = try? JSONEncoder().encode(file), (try? data.write(to: URL(fileURLWithPath: args[2]))) != nil else {
                return (1, "Couldn't write \(args[2])")
            }
            return (0, "Wrote a \(busy.rawValue) sample day to \(args[2])")
        case "stats" where args.count >= 2:
            let usage = "usage: village stats <\(profiles.replacingOccurrences(of: ", ", with: "|"))> [days, 1 to 1000] [--warm days]"
            guard let busy = SampleDays.Busy(rawValue: args[1]) else { return (2, usage) }
            var rest = Array(args.dropFirst(2)), days = 20, warm: Int?
            if let first = rest.first, first != "--warm" {
                guard let n = Int(first), (1...1000).contains(n) else { return (2, usage) }
                days = n
                rest.removeFirst()
            }
            if !rest.isEmpty {
                guard rest.count == 2, rest[0] == "--warm", let n = Int(rest[1]), (0...1000).contains(n) else { return (2, usage) }
                warm = n
            }
            return (0, VillageStats.report(busy, seeds: days, warm: warm))
        case "demo", "postcard-demo":
            return (VillageArtCLI.run(args), "")
        case nil: return (2, "Use --village with one of: \(commands)")
        default: return (2, "Unknown village command '\(args.joined(separator: " "))'. Use one of: \(commands)")
        }
    }

    static let profiles = SampleDays.Busy.allCases.map(\.rawValue).joined(separator: ", ")

    /// Today's counts per hamlet and in total, leaving out the zeros. Times are minutes.
    static func ledger(_ file: DayFile) -> String {
        var out = ["Village ledger for \(file.day)"]
        let clans = Set(file.buckets.map(\.clan)).sorted {
            (file.clans[$0]?.hamlet ?? $0, $0) < (file.clans[$1]?.hamlet ?? $1, $1)
        }
        guard !clans.isEmpty else { return out[0] + "\nNothing counted yet." }
        let names = clans.map { "\(file.clans[$0]?.hamlet ?? "Unnamed") (\($0))" }
        let width = max((names + ["Total"]).map(\.count).max() ?? 0, 5) + 2
        func row(_ name: String, _ buckets: [Bucket]) -> String {
            let counts = buckets.reduce(Counts()) { $0 + $1.counts }
            var parts: [String] = []
            for (name, key) in zip(Counts.names, Counts.keys) where !name.hasSuffix("Sec") && name != "agents" {
                if counts[keyPath: key] > 0 { parts.append("\(name) \(counts[keyPath: key])") }
            }
            let most = Dictionary(grouping: buckets, by: \.minute).values.map { $0.reduce(0) { $0 + $1.counts.agents } }.max() ?? 0
            if most > 0 { parts.append("agents \(most)") }
            for (label, key) in [("work", \Counts.workSec), ("done", \.doneSec), ("idle", \.idleSec), ("blocked", \.blockedSec)] {
                let minutes = counts[keyPath: key] / 60
                if minutes > 0 { parts.append("\(label) \(minutes)m") }
            }
            return name.padding(toLength: width, withPad: " ", startingAt: 0) + (parts.isEmpty ? "-" : parts.joined(separator: "  "))
        }
        for (clan, name) in zip(clans, names) { out.append(row(name, file.buckets.filter { $0.clan == clan })) }
        out.append(row("Total", file.buckets))
        return out.joined(separator: "\n")
    }

    /// `postcard [day] [out.png]`: a day's postcard, from the stored day files. With no out path it goes to the postcards folder.
    static func postcard(_ args: [String], store: DayStore, dayEnd: Int, now: Date, width: Int) -> (status: Int32, text: String) {
        let day = args.first ?? VillageClock(dayEnd: dayEnd).slot(now).day
        guard args.count <= 2, Bucket.dayPattern(day) else { return (2, "usage: village postcard [YYYY-MM-DD] [out.png]") }
        guard let file = store.load(day) else { return (1, "No village day file for \(day).") }
        let village = VillageSim.fold(day: file, lifetime: store.lifetime(before: day)).widened(to: width)
        let png = VillageArt.postcard(village: village, season: Season.current(date: now)).png(scale: 4)
        do {
            if args.count == 2 {
                try png.write(to: URL(fileURLWithPath: args[1]))
                return (0, "Wrote \(args[1])")
            }
            try store.savePostcard(png, day: day)
            return (0, "Wrote \(store.postcards.appendingPathComponent(day + ".png").path)")
        } catch {
            return (1, "Couldn't write the postcard: \(error.localizedDescription)")
        }
    }

    /// `sun [zone ...] [--date YYYY-MM-DD]`: sunrise, sunset and the village's dusk for this Mac's time zone or the ones named.
    static func sun(_ args: [String], now: Date) -> (status: Int32, text: String) {
        var zones: [TimeZone] = [], date = now, rest = args[...]
        while let arg = rest.popFirst() {
            if arg == "--date" {
                guard let value = rest.popFirst(), let d = ISO8601DateFormatter.day.date(from: value) else { return (2, "usage: village sun [zone ...] [--date YYYY-MM-DD]") }
                date = d.addingTimeInterval(12 * 3600)
            } else {
                guard let tz = TimeZone(identifier: arg) else { return (2, "Unknown time zone '\(arg)'") }
                zones.append(tz)
            }
        }
        func hhmm(_ h: Double) -> String {
            let m = Int(((h.truncatingRemainder(dividingBy: 24) + 24).truncatingRemainder(dividingBy: 24) * 60).rounded()) % 1440
            return String(format: "%02d:%02d", m / 60, m % 60)
        }
        let lines = (zones.isEmpty ? [TimeZone.current] : zones).map { tz -> String in
            let name = tz.identifier.padding(toLength: 24, withPad: " ", startingAt: 0)
            guard Daylight.coordinates(tz) != nil else { return "\(name) no place for this zone, fixed hours (dusk 18:30)" }
            return switch Daylight.current(date: date, timeZone: tz).sun {
            case .rises(let r, let s): "\(name) sunrise \(hhmm(r))  sunset \(hhmm(s))  dusk \(hhmm(s)) to \(hhmm(s + 1.5))"
            case .polarDay: "\(name) the sun doesn't set: day all day"
            case .polarNight(let noon): "\(name) the sun doesn't rise: dusk \(hhmm(noon - 1)) to \(hhmm(noon + 1)), night otherwise"
            }
        }
        return (0, lines.joined(separator: "\n"))
    }

    /// `render <dayfile.json> <out.png> [--hour 18.5] [--through 14:30] [--strip] [--scale 4]`: a debug render of any day file.
    static func render(_ args: [String], store: DayStore, width stripWidth: Int) -> (status: Int32, text: String) {
        let usage = "usage: village render <dayfile.json> <out.png> [--hour 18.5] [--through 14:30] [--season summer] [--strip] [--width 576] [--scale 4] [--sun]"
        guard args.count >= 2 else { return (2, usage) }
        let input = URL(fileURLWithPath: args[0]), out = URL(fileURLWithPath: args[1])
        var hour = 18.5, through: Int?, strip = false, scale = 4, season = Season.current(), width = stripWidth
        var sun = false
        var rest = Array(args.dropFirst(2))
        while let flag = rest.first {
            rest.removeFirst()
            if flag == "--strip" { strip = true; continue }
            if flag == "--sun" { sun = true; continue }
            guard let value = rest.first else { return (2, usage) }
            rest.removeFirst()
            switch flag {
            case "--hour": guard let h = Double(value), (0..<48).contains(h) else { return (2, usage) }; hour = h
            case "--through": guard let m = Bucket.minute(slot: value) else { return (2, usage) }; through = m
            case "--season": guard let s = Season(rawValue: value) else { return (2, usage) }; season = s
            case "--scale": guard let s = Int(value), (1...16).contains(s) else { return (2, usage) }; scale = s
            case "--width": guard let w = Int(value), (VillageLayout.width...4000).contains(w) else { return (2, usage) }; width = w
            default: return (2, usage)
            }
        }
        guard let data = try? Data(contentsOf: input), data.count < 4_000_000,
              let file = try? JSONDecoder().decode(DayFile.self, from: data)
        else { return (1, "Couldn't read a day file from \(args[0])") }
        let village = VillageSim.fold(day: file, lifetime: store.lifetime(before: file.day), through: through).widened(to: width)
        if sun { hour = Daylight.current().clock(hour) }
        let live = VillageLive(working: true, litClans: Set(village.districts.map(\.clan)))
        let canvas = strip ? VillageArt.strip(village: village, live: live, hour: hour, season: season).flattened()
            : VillageArt.scene(village: village, live: live, hour: hour, season: season)
        do {
            try canvas.png(scale: scale).write(to: out)
            return (0, "Wrote \(args[1])")
        } catch {
            return (1, "Couldn't write \(args[1])")
        }
    }

    /// `gif <out.gif> [days]`: the last few stored days (7 by default) as a looping GIF.
    static func gif(_ args: [String], store: DayStore, width: Int) -> (status: Int32, text: String) {
        let count = args.count == 2 ? Int(args[1]) : 7
        guard let count, (1...31).contains(count) else { return (2, "usage: village gif <out.gif> [days, 1 to 31]") }
        let names = Array(store.dayNames().suffix(count))
        guard let first = names.first else { return (1, "No village day files yet.") }
        let days = names.compactMap(store.load)
        let reel = WeekReel.frames(days, lifetime: store.lifetime(before: first), width: width) { day in
            Season.current(date: ISO8601DateFormatter.day.date(from: day.day) ?? Date())
        }
        guard let data = WeekReel.gif(reel), (try? data.write(to: URL(fileURLWithPath: args[0]))) != nil else {
            return (1, "Couldn't write \(args[0])")
        }
        return (0, "Wrote \(days.count) days to \(args[0])")
    }
}

extension ISO8601DateFormatter {
    nonisolated(unsafe) static let day: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        return f
    }()
}
