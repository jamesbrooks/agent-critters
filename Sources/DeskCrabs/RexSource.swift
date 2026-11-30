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
          local newest
          for _, r in ipairs((st and st.records) or {}) do
            local mine = r.owner and r.owner.pid == fg.pid
            if mine and (not newest or (r.updated_at or "") > (newest.updated_at or "")) then newest = r end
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

    static func parse(_ data: Data) -> [Agent]? {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return rows.compactMap(Agent.init(row:))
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
        return process.terminationStatus == 0 ? parse(data) : nil
    }
}
