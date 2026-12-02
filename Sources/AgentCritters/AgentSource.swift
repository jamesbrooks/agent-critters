import Foundation

/// Finds agents from their own session files and processes, and adds what Rex knows when it's running.
final class AgentSource: @unchecked Sendable {
    private let claude: ClaudeSessions
    private let codex: CodexThreads
    private let rex: RexSource
    private let activity: ActivityTracker
    private let ledger: VillageLedger?
    private let queue = DispatchQueue(label: "agent-critters.agents")
    private var rexRetryAt = Date.distantPast
    private var rexPacing = ProbePacing()
    private var rexRows: [RexRow] = []

    init(claude: ClaudeSessions = ClaudeSessions(), codex: CodexThreads = CodexThreads(), rex: RexSource = RexSource(),
         activity: ActivityTracker = ActivityTracker(), ledger: VillageLedger? = nil) {
        self.claude = claude
        self.codex = codex
        self.rex = rex
        self.activity = activity
        self.ledger = ledger
    }

    func poll(settings: Settings, _ done: @escaping @MainActor ([Agent]) -> Void) {
        queue.async { [self] in
            let agents = current(settings: settings)
            DispatchQueue.main.async { done(agents) }
        }
    }

    func current(now: Date = Date(), settings: Settings = Settings()) -> [Agent] {
        let village = settings.mode == .village && ledger != nil
        let local = claude.agents(now: now, work: village) + codex.agents(now: now, work: village)
        if now >= rexRetryAt && rexPacing.due(at: now, every: settings.pollInterval, local: local) {
            if let found = rex.rows() {
                rexRows = found
                rexPacing.probed(at: now, local: local)
            } else {
                // Rex is missing or stopped, so give it a rest rather than spawning a failing probe every poll.
                rexRetryAt = now.addingTimeInterval(30)
                rexRows = []
            }
        }
        let logs = claude.logs.merging(codex.logs) { a, _ in a }
        let merged = Self.merge(local, rex: rexRows, trust: rexPacing.trustsRex)
        let agents = activity.apply(merged, logs: logs, settings: settings, now: now)
        guard village, let ledger else { return agents }
        return ledger.feed(agents, logs: logs, pollInterval: settings.pollInterval, dayEnd: settings.villageDayEnd, now: now)
    }

    /// Rex's generic pane titles say nothing a session's own title doesn't.
    static func isGenericTitle(_ title: String) -> Bool {
        ["claude code", "claude", "codex", "openai codex"].contains(title.lowercased())
    }

    /// One list with each agent once: Rex rows matching a found process fill in its title, state and Rex session.
    static func merge(_ local: [Agent], rex rows: [RexRow], trust: (Agent) -> Bool = { _ in true }) -> [Agent] {
        var out = local
        var index: [Int32: Int] = [:]
        for (i, agent) in local.enumerated() {
            if let pid = agent.parentPid, index[pid] == nil { index[pid] = i }
        }
        for (i, agent) in local.enumerated() {
            if let pid = agent.pid { index[pid] = i }
        }
        var rexOnly: [Agent] = []
        var used = Set<Int>()
        for row in rows {
            if let pid = row.pid, let i = index[pid], used.insert(i).inserted {
                if let title = row.title, !isGenericTitle(title) { out[i].title = title }
                if let state = row.state, trust(local[i]) { out[i].state = AgentState(state: state, kind: row.blockedKind) }
                out[i].session = row.session
            } else if let agent = Agent(rex: row) {
                rexOnly.append(agent)
            }
        }
        return out + rexOnly
    }
}

/// Probes Rex every few seconds, and at once when an agent comes, goes or gets blocked, as each probe spawns a process.
struct ProbePacing {
    static let interval = 6.0
    private(set) var last = Date.distantPast
    private(set) var seen: [String: AgentState] = [:]

    func due(at now: Date, every poll: Double, local: [Agent]) -> Bool {
        if Set(local.map(\.id)) != Set(seen.keys) { return true }
        let newlyBlocked = local.contains { agent in
            if case .blocked = agent.state { return seen[agent.id] != agent.state }
            return false
        }
        // Half a poll of slack, so a probe due just after a poll doesn't wait for the next one.
        return newlyBlocked || now.timeIntervalSince(last) >= max(Self.interval, poll) - poll / 2
    }

    mutating func probed(at now: Date, local: [Agent]) {
        last = now
        seen = Dictionary(local.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
    }

    /// Rex's state for an agent holds only until the agent's own files say it has moved on.
    func trustsRex(_ agent: Agent) -> Bool {
        seen[agent.id] == agent.state
    }
}
