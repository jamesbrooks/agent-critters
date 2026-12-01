import Foundation

/// A release named like build-13.
struct Release: Equatable {
    let build: Int

    var tag: String { "build-\(build)" }

    init(build: Int) { self.build = build }

    init?(tag: String) {
        guard tag.hasPrefix("build-"), let n = Int(tag.dropFirst(6)), n > 0 else { return nil }
        build = n
    }

    /// The build this app was released as, or nil for a source build.
    static func installed(_ bundle: Bundle = .main) -> Int? {
        (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// The latest release when it's newer than the installed build.
    static func waiting(latest: Release?, installed: Int?) -> Release? {
        guard let latest, let installed, latest.build > installed else { return nil }
        return latest
    }
}

/// Asks GitHub for the latest release now and about every half hour, sooner after a failed check.
@MainActor
final class UpdateWatcher {
    static let every: TimeInterval = 30 * 60
    static let jitter: TimeInterval = 5 * 60
    static let retry: TimeInterval = 15 * 60

    var found: ((Release) -> Void)?
    private let repo: String
    private let override: Release?
    private var timer: Timer?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        repo = environment["AGENT_CRITTERS_REPO"] ?? "jamesbrooks/agent-critters"
        override = environment["AGENT_CRITTERS_LATEST"].flatMap(Release.init(tag:))
    }

    func start() { check() }

    private func check() {
        if let override {
            found?(override)
            return
        }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AgentCritters", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            let release = data.flatMap { try? JSONDecoder().decode(Latest.self, from: $0) }.flatMap { Release(tag: $0.tagName) }
            DispatchQueue.main.async {
                guard let self else { return }
                if let release { self.found?(release) }
                self.timer?.invalidate()
                self.timer = Timer.scheduledTimer(withTimeInterval: release == nil ? Self.retry : Self.every + .random(in: -Self.jitter...Self.jitter), repeats: false) { [weak self] _ in
                    MainActor.assumeIsolated { self?.check() }
                }
            }
        }.resume()
    }

    private struct Latest: Decodable {
        let tagName: String
        enum CodingKeys: String, CodingKey { case tagName = "tag_name" }
    }
}

/// Runs `agent-critters update` as its own launchd job, since the update stops this app's job partway through.
enum Updater {
    static let label = "net.jamesbrooks.agent-critters.update"

    static var log: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AgentCritters/update.log")
    }

    static func job(cli: String, home: String, log: String) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": ["/bin/bash", cli, "update"],
            "RunAtLoad": true,
            "StandardOutPath": log,
            "StandardErrorPath": log,
            "EnvironmentVariables": ["HOME": home, "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"],
        ]
    }

    /// Starts the update and returns whether launchd took the job. It blocks, so call it off the main thread.
    static func start(bundle: Bundle = .main) -> Bool {
        guard let cli = bundle.url(forResource: "agent-critters", withExtension: nil)?.path else { return false }
        let fm = FileManager.default
        try? fm.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        let plist = fm.temporaryDirectory.appendingPathComponent("\(label).plist")
        let spec = job(cli: cli, home: fm.homeDirectoryForCurrentUser.path, log: log.path)
        guard let data = try? PropertyListSerialization.data(fromPropertyList: spec, format: .xml, options: 0),
              (try? data.write(to: plist)) != nil
        else { return false }
        let domain = "gui/\(getuid())"
        _ = launchctl(["bootout", "\(domain)/\(label)"])
        for attempt in 0..<5 {
            if launchctl(["bootstrap", domain, plist.path]) { return true }
            if attempt < 4 { Thread.sleep(forTimeInterval: 1) }
        }
        return false
    }

    private static func launchctl(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
