import Foundation

/// A running Claude Code session, as it describes itself in `sessions/<pid>.json`.
struct ClaudeSession: Equatable {
    let pid: Int32
    let sessionId: String
    let cwd: String
    let name: String?
    let nameSource: String?
    let status: String?
    let statusUpdatedAt: Date?
    let startedAt: Date?
    let procStart: Date?

    /// How long an idle session counts as just finished, before its critter dozes.
    static let doneWindow: TimeInterval = 10 * 60

    static func parse(_ data: Data) -> ClaudeSession? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pid = (json["pid"] as? NSNumber)?.int32Value,
              let sessionId = json["sessionId"] as? String, !sessionId.isEmpty,
              let cwd = json["cwd"] as? String
        else { return nil }
        func millis(_ key: String) -> Date? {
            (json[key] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        }
        return ClaudeSession(
            pid: pid, sessionId: sessionId, cwd: cwd,
            name: json["name"] as? String, nameSource: json["nameSource"] as? String,
            status: json["status"] as? String,
            statusUpdatedAt: millis("statusUpdatedAt") ?? millis("updatedAt"),
            startedAt: millis("startedAt"),
            procStart: (json["procStart"] as? String).flatMap(parseProcStart)
        )
    }

    /// `procStart` is the process start time in UTC, as "Tue Dec  1 00:06:06 2026".
    static func parseProcStart(_ text: String) -> Date? {
        let squeezed = text.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return procStartFormat.date(from: squeezed)
    }

    private static let procStartFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter
    }()

    /// busy and shell are working, waiting is blocked, idle is done for a while and then idle.
    static func state(status: String?, updatedAt: Date?, now: Date) -> AgentState {
        switch status {
        case "busy", "shell": return .working
        case "waiting": return .blocked(nil)
        case "idle":
            guard let updatedAt else { return .idle }
            return now.timeIntervalSince(updatedAt) < doneWindow ? .done : .idle
        default: return .idle
        }
    }

    /// True when the process holding this PID is the one that wrote the file, not a later one that reused the PID.
    func isOwned(by process: Proc.Info) -> Bool {
        if let procStart { return abs(process.started - procStart.timeIntervalSince1970) < 2 }
        if let startedAt { return process.started <= startedAt.timeIntervalSince1970 + 2 }
        return false
    }

    /// A name the user gave it; the derived ones are only the folder plus a few hex digits.
    var givenName: String? {
        guard let name, !name.isEmpty, nameSource != "derived" else { return nil }
        return name
    }

    var folder: String { (cwd as NSString).lastPathComponent }
}

/// Finds Claude Code sessions on disk, with the titles and context sizes in their transcripts.
final class ClaudeSessions {
    private let configDirs: [String]
    private let transcripts = TranscriptReader()
    private var transcriptPaths: [String: (path: String?, checked: Date)] = [:]
    /// What each agent from the last `agents` call is doing, by agent ID.
    private(set) var logs: [String: ActivityLog] = [:]

    init(configDirs: [String]? = nil) {
        if let configDirs {
            self.configDirs = configDirs
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let custom = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].flatMap { $0.isEmpty ? nil : $0 }
            var dirs = [custom, home + "/.claude"].compactMap { $0 }
            dirs = dirs.enumerated().filter { i, d in !dirs[..<i].contains(d) }.map(\.element)
            self.configDirs = dirs
        }
    }

    /// With `work`, the transcripts' logs also carry what the village ledger counts.
    func agents(now: Date = Date(), info: (Int32) -> Proc.Info? = Proc.info, selfPid: Int32 = getpid(), work: Bool = false) -> [Agent] {
        var seen = Set<String>()
        var read: Set<String> = []
        var out: [Agent] = []
        logs = [:]
        for dir in configDirs {
            let sessions = dir + "/sessions"
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: sessions) else { continue }
            for name in names where name.hasSuffix(".json") {
                guard let data = FileManager.default.contents(atPath: sessions + "/" + name),
                      let session = ClaudeSession.parse(data),
                      let process = info(session.pid), session.isOwned(by: process),
                      process.ppid != selfPid,
                      seen.insert(session.sessionId).inserted
                else { continue }
                let path = transcript(for: session, in: dir, now: now)
                if let path { read.insert(path) }
                let transcript = path.flatMap { transcripts.read($0, work: work) }
                logs["claude:" + session.sessionId] = transcript?.log
                out.append(Agent(
                    id: "claude:" + session.sessionId, kind: .claude,
                    state: ClaudeSession.state(status: session.status, updatedAt: session.statusUpdatedAt, now: now),
                    title: session.givenName ?? transcript?.title ?? "", folder: session.folder, pid: session.pid,
                    contextTokens: transcript?.contextTokens, path: session.cwd
                ))
            }
        }
        transcripts.keep(read)
        transcriptPaths = transcriptPaths.filter { seen.contains($0.key) }
        return out
    }

    /// Claude Code names a project folder after the path with every other character turned into "-".
    static func projectDir(for cwd: String) -> String {
        String(cwd.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
    }

    private func transcript(for session: ClaudeSession, in dir: String, now: Date) -> String? {
        let projects = dir + "/projects"
        let direct = "\(projects)/\(Self.projectDir(for: session.cwd))/\(session.sessionId).jsonl"
        if FileManager.default.fileExists(atPath: direct) { return direct }
        if let hit = transcriptPaths[session.sessionId], hit.path != nil || now.timeIntervalSince(hit.checked) < 30 {
            return hit.path
        }
        // Long or moved folders get other names, so look in every project once in a while.
        let file = session.sessionId + ".jsonl"
        let found = (try? FileManager.default.contentsOfDirectory(atPath: projects))?
            .map { "\(projects)/\($0)/\(file)" }
            .first { FileManager.default.fileExists(atPath: $0) }
        transcriptPaths[session.sessionId] = (found, now)
        return found
    }
}

/// What a Claude Code transcript says about its session.
struct Transcript: Equatable {
    var title: String?
    var contextTokens: Int?
    var log = ActivityLog()
}

/// Reads titles and context sizes from Claude Code transcripts, reading only what was appended since the last look.
final class TranscriptReader {
    private struct Entry {
        var offset: UInt64 = 0
        var custom: String?
        var agent: String?
        var ai: String?
        var tokens: Int?
        var tokensAt: Date?
        var log = ActivityLog()
    }

    /// Context shrinking by more than this between reads counts as a compaction, when the transcript has no compact_boundary line.
    static let compactionDrop = 0.4

    nonisolated(unsafe) private static let markers: [(marker: Data, key: String, slot: WritableKeyPath<Entry, String?>)] = [
        (Data(#""type":"custom-title""#.utf8), "customTitle", \.custom),
        (Data(#""type":"agent-name""#.utf8), "agentName", \.agent),
        (Data(#""type":"ai-title""#.utf8), "aiTitle", \.ai),
    ]
    private static let assistant = Data(#""type":"assistant""#.utf8)

    private var entries: [String: Entry] = [:]

    /// Forgets transcripts of sessions that have ended.
    func keep(_ paths: Set<String>) {
        entries = entries.filter { paths.contains($0.key) }
    }

    func read(_ path: String, work: Bool = false) -> Transcript? {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? UInt64 else {
            entries[path] = nil
            return nil
        }
        var entry = entries[path] ?? Entry()
        if size < entry.offset { entry = Entry() }
        entry.log.events = []
        let before = entry.tokens
        if size > entry.offset, let handle = FileHandle(forReadingAtPath: path) {
            defer { try? handle.close() }
            try? handle.seek(toOffset: entry.offset)
            if let data = try? handle.read(upToCount: Int(size - entry.offset)),
               let end = data.lastIndex(of: UInt8(ascii: "\n")) {
                Self.scan(data[data.startIndex...end], into: &entry)
                ActivityParser.claude(data[data.startIndex...end], into: &entry.log, work: work)
                entry.offset += UInt64(end - data.startIndex + 1)
            }
        }
        if work, !entry.log.sawCompactBoundary, let before, let after = entry.tokens,
           Double(after) < Double(before) * (1 - Self.compactionDrop) {
            entry.log.work(.compaction, at: entry.tokensAt)
        }
        entries[path] = entry
        return Transcript(title: entry.custom ?? entry.agent ?? entry.ai, contextTokens: entry.tokens, log: entry.log)
    }

    /// Looks only at the last line of each kind in the chunk, as later ones replace earlier ones.
    private static func scan(_ chunk: Data, into entry: inout Entry) {
        for (marker, key, slot) in markers {
            guard let hit = chunk.range(of: marker, options: .backwards),
                  let json = line(around: hit, in: chunk),
                  let value = (json[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty
            else { continue }
            entry[keyPath: slot] = value
        }
        var before = chunk.endIndex
        while let hit = chunk.range(of: assistant, options: .backwards, in: chunk.startIndex..<before) {
            before = chunk[..<hit.lowerBound].lastIndex(of: UInt8(ascii: "\n")) ?? chunk.startIndex
            if let json = line(around: hit, in: chunk), let tokens = contextTokens(json) {
                entry.tokens = tokens
                entry.tokensAt = ActivityParser.date(json["timestamp"])
                return
            }
            if before == chunk.startIndex { return }
        }
    }

    private static func line(around hit: Range<Data.Index>, in chunk: Data) -> [String: Any]? {
        let start = chunk[..<hit.lowerBound].lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? chunk.startIndex
        let end = chunk[hit.upperBound...].firstIndex(of: UInt8(ascii: "\n")) ?? chunk.endIndex
        return try? JSONSerialization.jsonObject(with: chunk[start..<end]) as? [String: Any]
    }

    /// Everything the model read on a main-thread assistant message: fresh input plus cache reads and writes.
    static func contextTokens(_ json: [String: Any]) -> Int? {
        guard json["type"] as? String == "assistant", json["isSidechain"] as? Bool != true,
              let message = json["message"] as? [String: Any], message["model"] as? String != "<synthetic>",
              let usage = message["usage"] as? [String: Any]
        else { return nil }
        let keys = ["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
        let total = keys.compactMap { (usage[$0] as? NSNumber)?.intValue }.reduce(0, +)
        return total > 0 ? total : nil
    }
}
