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
        Script(id: "demo-1", kind: .claude, folder: "pebble-web", clan: "k1a2b", states: [(0, .working), (40, .done), (70, .working)]),
        Script(id: "demo-2", kind: .codex, folder: "pebble-web", clan: "k1a2b", states: [(0, .working), (30, .blocked("question")), (65, .done)]),
        Script(id: "demo-3", kind: .claude, folder: "moss-cli", clan: "k7c3d", states: [(0, .done), (20, .working), (70, .idle)]),
        Script(id: "demo-4", kind: .claude, folder: "field-notes", clan: "k9e4f", states: [(0, .idle), (45, .working)]),
        Script(id: "demo-5", kind: .codex, folder: "moss-cli", clan: "k7c3d", states: [(0, .working)]),
    ]

    /// A hand-made village for the pretend clans until the real one is wired in.
    static let village = Village(width: 504, day: "2026-12-02", districts: [
        District(clan: "k1a2b", hamlet: "Pebblewick", hue: 174, x: 176, fireX: 156, level: .hut),
        District(clan: "k7c3d", hamlet: "Mossbury", hue: 27, x: 330, fireX: 310, level: .tent),
        District(clan: "k9e4f", hamlet: "Fernholm", hue: 330, x: 40, fireX: 20, level: .cottage),
    ])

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
