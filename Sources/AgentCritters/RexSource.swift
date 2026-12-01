import Foundation

/// Asks the local Rex server for every pane running a coding agent.
final class RexSource {
    // Attach first, as a client outside Rex can't list a session's panes otherwise, and skip status left by earlier programs.
    private static let probe = """
    local terminal = "com.superlogical.terminal"
    local out = {}
    local function call(m, s, b)
      local ok, r = pcall(rex.block.call, terminal, m, { session_id = s, block_id = b })
      return ok and r or nil
    end
    for _, s in ipairs(rex.call("session.list").sessions or {}) do
      pcall(rex.call, "session.attach", { session_id = s.session_id })
      local ok, listed = pcall(rex.call, "session.list_blocks", { session_id = s.session_id })
      listed = ok and listed or {}
      for _, b in ipairs(listed.blocks or {}) do
        local p = call("process", s.session_id, b.block_id)
        local fg = p and p.foreground
        if fg then
          local st = call("program_status", s.session_id, b.block_id)
          local newest, root
          for _, r in ipairs((st and st.records) or {}) do
            local mine = r.owner and r.owner.pid == fg.pid
            if mine and (not newest or (r.updated_at or "") > (newest.updated_at or "")) then newest = r end
            if mine and r.id == nil and (not root or (r.updated_at or "") > (root.updated_at or "")) then root = r end
          end
          newest = root or newest
          local t = call("title", s.session_id, b.block_id)
          out[#out + 1] = {
            id = b.block_id,
            session = s.label,
            pid = fg.pid,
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

    init(path: String? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let env = ProcessInfo.processInfo.environment["REX_BIN"]
        let candidates = [path, env].compactMap { $0 } + (env == nil && path == nil ? [
            home + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
            "/opt/homebrew/bin/rex",
            "/usr/local/bin/rex",
        ] : [])
        rexPath = candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Every pane's row, or nil when Rex isn't installed or didn't answer. Blocks, so call it off the main thread.
    func rows() -> [RexRow]? {
        rexPath.flatMap { Self.run($0) }
    }

    static func rows(_ data: Data) -> [RexRow]? {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return rows.compactMap(RexRow.init(row:))
    }

    static func parse(_ data: Data) -> [Agent]? {
        rows(data)?.compactMap(Agent.init(rex:))
    }

    private static func run(_ rex: String) -> [RexRow]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: rex)
        process.arguments = ["--autostart=false", "--timeout", "4s", "do", "-e", probe]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? rows(data) : nil
    }
}

/// One Rex pane as the probe reports it.
struct RexRow: Equatable {
    let id: String
    let pid: Int32?
    let kind: AgentKind?
    let cwd: String?
    let title: String?
    let state: String?
    let blockedKind: String?
    let session: String?

    init(id: String, pid: Int32? = nil, kind: AgentKind?, cwd: String? = nil, title: String? = nil,
         state: String? = nil, blockedKind: String? = nil, session: String? = nil) {
        self.id = id
        self.pid = pid
        self.kind = kind
        self.cwd = cwd
        self.title = title
        self.state = state
        self.blockedKind = blockedKind
        self.session = session
    }

    init?(row: [String: Any]) {
        guard let id = row["id"] as? String else { return nil }
        let kind = AgentKind.from(program: row["program"] as? String, app: row["app"] as? String)
        self.init(
            id: id,
            pid: (row["pid"] as? NSNumber)?.int32Value,
            kind: kind,
            cwd: row["cwd"] as? String,
            title: (row["title"] as? String).flatMap { Self.cleanTitle($0, kind: kind) },
            state: row["state"] as? String,
            blockedKind: row["kind"] as? String,
            session: (row["session"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    /// Drops the braille spinner agents put before a title while working, and the " | folder" Codex puts after it.
    static func cleanTitle(_ title: String, kind: AgentKind?) -> String? {
        var text = Substring(title)
        while let first = text.unicodeScalars.first, first.properties.isWhitespace || (0x2800...0x28FF).contains(first.value) {
            text = text.dropFirst()
        }
        var cleaned = String(text)
        if kind == .codex, let bar = cleaned.range(of: " | ", options: .backwards) {
            cleaned = String(cleaned[..<bar.lowerBound])
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? nil : cleaned
    }

    var folder: String {
        cwd.map { ($0 as NSString).lastPathComponent } ?? ""
    }
}
