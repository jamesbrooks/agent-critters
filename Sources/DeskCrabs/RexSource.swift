import Foundation

enum AgentKind: String {
    case claude, codex, agy, pi, opencode, other

    static func from(program: String?, app: String?) -> AgentKind? {
        let names = [program, app].compactMap { $0?.lowercased() }
        for name in names {
            let base = (name as NSString).lastPathComponent
            if base == "claude" || base.hasPrefix("claude-code") { return .claude }
            if base == "codex" { return .codex }
            if base == "agy" { return .agy }
            if base == "pi" { return .pi }
            if base == "opencode" { return .opencode }
            if ["gemini", "aider", "goose", "amp", "cursor-agent"].contains(base) { return .other }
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
}

/// Asks the local Rex server for every pane running a coding agent.
final class RexSource {
    private static let probe = """
    local terminal = "com.superlogical.terminal"
    local out = {}
    local function call(m, s, b)
      local ok, r = pcall(rex.block.call, terminal, m, { session_id = s, block_id = b })
      return ok and r or nil
    end
    for _, s in ipairs(rex.call("session.list").sessions or {}) do
      local listed = rex.call("session.list_blocks", { session_id = s.session_id }) or {}
      for _, b in ipairs(listed.blocks or {}) do
        local p = call("process", s.session_id, b.block_id)
        local fg = p and p.foreground
        if fg then
          local st = call("program_status", s.session_id, b.block_id)
          local newest
          for _, r in ipairs((st and st.records) or {}) do
            if not newest or (r.updated_at or "") > (newest.updated_at or "") then newest = r end
          end
          local t = call("title", s.session_id, b.block_id)
          out[#out + 1] = {
            id = b.block_id,
            session = s.label,
            program = fg.argv0 or fg.name,
            cwd = fg.cwd,
            title = t and t.title,
            state = newest and newest.state,
            kind = newest and newest.kind,
            app = newest and (newest.effective_app or newest.app),
          }
        end
      end
    end
    return out
    """

    private let rexPath: String?
    private let queue = DispatchQueue(label: "desk-crabs.rex")

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            ProcessInfo.processInfo.environment["REX_BIN"],
            home + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
            "/opt/homebrew/bin/rex",
            "/usr/local/bin/rex",
        ].compactMap { $0 }
        rexPath = candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func poll(_ done: @escaping ([Agent]) -> Void) {
        queue.async { [rexPath] in
            let agents = rexPath.flatMap { Self.run($0) } ?? []
            DispatchQueue.main.async { done(agents) }
        }
    }

    private static func run(_ rex: String) -> [Agent]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: rex)
        process.arguments = ["--autostart=false", "--timeout", "4s", "do", "-e", probe]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return nil }
        return rows.compactMap(agent)
    }

    private static func agent(_ row: [String: Any]) -> Agent? {
        guard let id = row["id"] as? String,
              let kind = AgentKind.from(program: row["program"] as? String, app: row["app"] as? String)
        else { return nil }
        let folder = (row["cwd"] as? String).map { ($0 as NSString).lastPathComponent } ?? ""
        let title = (row["title"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return Agent(
            id: id,
            kind: kind,
            state: AgentState(state: row["state"] as? String, kind: row["kind"] as? String),
            title: title.isEmpty ? folder : title,
            detail: [kind.displayName, folder, row["session"] as? String].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        )
    }
}
