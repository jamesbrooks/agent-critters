import Foundation

/// Scripted pretend agents for `--demo`, so the strip and village can be looked at without real sessions. Invented names only.
enum DemoAgents {
    static let loop = 90.0

    private struct Script {
        let id: String
        let kind: AgentKind
        let folder: String
        let clan: String
        let states: [(Double, AgentState)]
    }

    private static let scripts: [Script] = [
        Script(id: "demo-1", kind: .claude, folder: "pebble-web", clan: "k3f9a", states: [(0, .working), (40, .done), (70, .working)]),
        Script(id: "demo-2", kind: .codex, folder: "pebble-web", clan: "k3f9a", states: [(0, .working), (30, .blocked("question")), (65, .done)]),
        Script(id: "demo-3", kind: .claude, folder: "moss-cli", clan: "k81c0", states: [(0, .done), (20, .working), (70, .idle)]),
        Script(id: "demo-4", kind: .claude, folder: "field-notes", clan: "k5d27", states: [(0, .idle), (45, .working)]),
        Script(id: "demo-5", kind: .codex, folder: "moss-cli", clan: "k81c0", states: [(0, .working)]),
    ]

    /// A throwaway folder, so the demo never reads or writes the real village files.
    static let store = DayStore(base: FileManager.default.temporaryDirectory.appendingPathComponent("agent-critters-demo-village"))

    /// A sample medium day, cut off at the current time so the village grows as the day goes on.
    @MainActor static func today(now: Date = Date()) -> DayFile {
        let (day, minute) = VillageClock(dayEnd: 4).slot(now)
        if sample?.day != day { sample = SampleDays.make(.medium, seed: 3, day: day) }
        var file = sample!
        file.buckets = file.buckets.filter { $0.minute <= minute }
        return file
    }

    @MainActor private static var sample: DayFile?

    static func agents(at seconds: Double, start: Date) -> [Agent] {
        let t = seconds.truncatingRemainder(dividingBy: loop)
        let loopStart = start.addingTimeInterval(seconds - t)
        return scripts.map { script in
            let state = script.states.last { $0.0 <= t }?.1 ?? .idle
            var agent = Agent(id: script.id, kind: script.kind, state: state, title: "Demo \(script.folder)", folder: script.folder,
                              contextTokens: 40_000 + Int(t * 900))
            var s = AgentSignals(clan: script.clan)
            switch script.id {
            case "demo-1", "demo-2":
                s.recentFiles = ["shared"]
                s.subagents = script.id == "demo-1" ? Int(t / 12) % 4 : 0
            case "demo-3":
                s.testsFailing = t >= 10 && t < 35
                if t >= 35 {
                    s.lastPassAt = loopStart.addingTimeInterval(35)
                    s.fixedAt = loopStart.addingTimeInterval(35)
                }
            case "demo-5":
                s.commandRunning = Int(t / 8) % 2 == 0
                s.lastPassAt = loopStart.addingTimeInterval(60)
            default:
                break
            }
            if case .blocked = state { s.blockedSince = loopStart.addingTimeInterval(30) }
            agent.signals = s
            return agent
        }
    }
}
