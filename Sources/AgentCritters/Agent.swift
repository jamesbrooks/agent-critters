import Foundation

enum AgentKind: String {
    case claude, codex, agy, pi, opencode, other

    static func from(program: String?, app: String?) -> AgentKind? {
        for name in [program, app].compactMap({ $0?.lowercased() }) {
            switch (name as NSString).lastPathComponent {
            case "claude", "claude-code": return .claude
            case "codex": return .codex
            case "agy": return .agy
            case "pi": return .pi
            case "opencode": return .opencode
            case "gemini", "aider", "goose", "amp", "cursor-agent": return .other
            default: continue
            }
        }
        return nil
    }

    var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .agy: return "agy"
        case .pi: return "Pi"
        case .opencode: return "OpenCode"
        case .other: return "Agent"
        }
    }
}

enum AgentState: Equatable {
    case working, done, idle, error
    case blocked(String?)

    init(state: String?, kind: String?) {
        switch state {
        case "working": self = .working
        case "done": self = .done
        case "blocked": self = .blocked(kind)
        case "error": self = .error
        default: self = .idle
        }
    }
}

struct Agent: Equatable {
    let id: String
    let kind: AgentKind
    var state: AgentState
    var title: String
    let folder: String
    /// The full working folder, for the village's clan. RAM only.
    var path: String?
    var session: String?
    var pid: Int32?
    var parentPid: Int32?
    var contextTokens: Int?
    var activity: String?
    var signals: AgentSignals?

    init(id: String, kind: AgentKind, state: AgentState, title: String, folder: String,
         session: String? = nil, pid: Int32? = nil, parentPid: Int32? = nil, contextTokens: Int? = nil, path: String? = nil) {
        self.id = id
        self.kind = kind
        self.state = state
        self.title = title.isEmpty ? folder : title
        self.folder = folder
        self.path = path
        self.session = session
        self.pid = pid
        self.parentPid = parentPid
        self.contextTokens = contextTokens
    }

    init?(row: [String: Any]) {
        guard let row = RexRow(row: row) else { return nil }
        self.init(rex: row)
    }

    init?(rex row: RexRow) {
        guard let kind = row.kind else { return nil }
        self.init(
            id: row.id, kind: kind, state: AgentState(state: row.state, kind: row.blockedKind),
            title: row.title ?? "", folder: row.folder, session: row.session, pid: row.pid, path: row.cwd
        )
    }

    var detail: String { detail(tokens: false) }

    /// Agent, folder and Rex session, plus the context size when `tokens` is set and it's known.
    func detail(tokens: Bool) -> String {
        [kind.displayName, folder, session ?? "", tokens ? contextTokens.map(Sizing.tokenText) ?? "" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var shortTitle: String {
        title.count > 36 ? String(title.prefix(35)) + "…" : title
    }
}
