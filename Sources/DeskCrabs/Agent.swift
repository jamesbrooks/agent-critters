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
    let state: AgentState
    let title: String
    let detail: String

    init?(row: [String: Any]) {
        guard let id = row["id"] as? String,
              let kind = AgentKind.from(program: row["program"] as? String, app: row["app"] as? String)
        else { return nil }
        let folder = (row["cwd"] as? String).map { ($0 as NSString).lastPathComponent } ?? ""
        let title = (row["title"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        self.id = id
        self.kind = kind
        state = AgentState(state: row["state"] as? String, kind: row["kind"] as? String)
        self.title = title.isEmpty ? folder : title
        detail = [kind.displayName, folder, row["session"] as? String ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var shortTitle: String {
        title.count > 36 ? String(title.prefix(35)) + "…" : title
    }
}
