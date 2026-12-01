import Foundation

/// Finds agents from their own session files and processes, and adds what Rex knows when it's running.
final class AgentSource {
    private let claude: ClaudeSessions
    private let codex: CodexThreads
    private let rex: RexSource
    private let queue = DispatchQueue(label: "agent-critters.agents")
    private var rexRetryAt = Date.distantPast

    init(claude: ClaudeSessions = ClaudeSessions(), codex: CodexThreads = CodexThreads(), rex: RexSource = RexSource()) {
        self.claude = claude
        self.codex = codex
        self.rex = rex
    }

    func poll(_ done: @escaping ([Agent]) -> Void) {
        queue.async { [self] in
            let agents = current()
            DispatchQueue.main.async { done(agents) }
        }
    }

    func current(now: Date = Date()) -> [Agent] {
        let local = claude.agents(now: now) + codex.agents(now: now)
        var rows: [RexRow] = []
        if now >= rexRetryAt {
            if let found = rex.rows() {
                rows = found
            } else {
                // Rex is missing or stopped, so give it a rest rather than spawning a failing probe every poll.
                rexRetryAt = now.addingTimeInterval(30)
            }
        }
        return Self.merge(local, rex: rows)
    }

    /// Rex's generic pane titles say nothing a session's own title doesn't.
    static func isGenericTitle(_ title: String) -> Bool {
        ["claude code", "claude", "codex", "openai codex"].contains(title.lowercased())
    }

    /// One list with each agent once: Rex rows matching a found process fill in its title, state and Rex session.
    static func merge(_ local: [Agent], rex rows: [RexRow]) -> [Agent] {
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
                if let state = row.state { out[i].state = AgentState(state: state, kind: row.blockedKind) }
                out[i].session = row.session
            } else if let agent = Agent(rex: row) {
                rexOnly.append(agent)
            }
        }
        return out + rexOnly
    }
}
