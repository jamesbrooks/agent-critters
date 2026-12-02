import Foundation

/// `AgentCritters --village <command>`: reads or deletes the village's files and exits, without starting the app.
enum VillageCLI {
    static let commands = "ledger, forget, demo, postcard-demo"

    static func run(_ args: [String], store: DayStore = DayStore(), dayEnd: Int = Settings.load().villageDayEnd,
                    now: Date = Date()) -> (status: Int32, text: String) {
        switch args.first {
        case "ledger" where args.count == 1:
            let day = VillageClock(dayEnd: dayEnd).slot(now).day
            guard let file = store.load(day) else { return (0, "No village ledger for \(day) yet.") }
            return (0, ledger(file))
        case "forget" where args.count == 1:
            do {
                return (0, try store.forget() ? "Deleted the village's files in \(store.base.path)." : "There were no village files to delete.")
            } catch {
                return (1, "Couldn't delete \(store.base.path): \(error.localizedDescription)")
            }
        case "demo", "postcard-demo":
            return (VillageArtCLI.run(args), "")
        case nil: return (2, "Use --village with one of: \(commands)")
        default: return (2, "Unknown village command '\(args.joined(separator: " "))'. Use one of: \(commands)")
        }
    }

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
}
