import CryptoKit
import Foundation

/// A clan is a repo, known by a salted hash of its root folder and a made-up hamlet name. Real paths stay in RAM.
final class Clans {
    static let saltKey = "villageSalt"
    static let firsts = [
        "Moss", "Pebble", "Fern", "Bramble", "Thistle", "Willow", "Hazel", "Clover",
        "Briar", "Ash", "Elder", "Rush", "Heather", "Linden", "Oak", "Sorrel",
    ]
    static let endings = ["bury", "wick", "ford", "holm", "combe", "stead", "dale", "mere", "wold", "ton", "by", "thorpe", "hurst"]
    /// Hues in degrees, spread so neighbouring pennants differ.
    static let hues = [8, 27, 45, 70, 100, 140, 174, 195, 215, 245, 280, 320]

    let salt: String
    private var roots: [String: String] = [:]

    init(salt: String) {
        self.salt = salt
    }

    /// The install's salt from `defaults`, made and stored the first time.
    convenience init(defaults: UserDefaults) {
        self.init(salt: Self.salt(stored: defaults.string(forKey: Self.saltKey)) { defaults.set($0, forKey: Self.saltKey) })
    }

    static func salt(stored: String?, save: (String) -> Void) -> String {
        if let stored, !stored.isEmpty { return stored }
        let salt = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        save(salt)
        return salt
    }

    static func id(root: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + root).utf8))
        return "k" + digest.prefix(2).map { String(format: "%02x", $0) }.joined()
    }

    func id(for path: String) -> String {
        Self.id(root: root(of: path), salt: salt)
    }

    /// The nearest folder at or above `path` holding `.git` (a folder or a worktree's file), else `path` itself.
    func root(of path: String) -> String {
        if let hit = roots[path] { return hit }
        var dir = (path as NSString).standardizingPath
        var found = dir
        while !dir.isEmpty {
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: dir + "/.git", isDirectory: &isFolder) {
                found = isFolder.boolValue ? dir : Self.mainCheckout(worktree: dir) ?? dir
                break
            }
            let parent = (dir as NSString).deletingLastPathComponent
            if parent == dir { break }
            dir = parent
        }
        if roots.count > 256 { roots = [:] }
        roots[path] = found
        return found
    }

    /// A linked worktree's `.git` file points into the main checkout's `.git/worktrees`, so its work counts for that repo.
    static func mainCheckout(worktree dir: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: dir + "/.git") else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 1024),
              let line = String(data: data, encoding: .utf8)?.split(separator: "\n").first,
              line.hasPrefix("gitdir:")
        else { return nil }
        var gitdir = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
        if !gitdir.hasPrefix("/") { gitdir = (dir as NSString).appendingPathComponent(gitdir) }
        guard let range = (gitdir as NSString).standardizingPath.range(of: "/.git/worktrees/") else { return nil }
        return String((gitdir as NSString).standardizingPath[..<range.lowerBound])
    }

    static func hamlet(_ id: String, avoiding taken: Set<String> = []) -> String {
        var rng = SeededRandom(seed: "hamlet:" + id)
        for _ in 0..<64 {
            let first = firsts[Int(rng.next() % UInt64(firsts.count))]
            let name = first + endings[Int(rng.next() % UInt64(endings.count))]
            if !taken.contains(name) { return name }
        }
        return firsts[0] + endings[0] + " " + id.dropFirst().uppercased()
    }

    static func hue(_ id: String, avoiding taken: Set<Int> = []) -> Int {
        var rng = SeededRandom(seed: "hue:" + id)
        let first = hues[Int(rng.next() % UInt64(hues.count))]
        guard taken.contains(first), taken.count < hues.count else { return first }
        let start = hues.firstIndex(of: first)!
        return (1..<hues.count).map { hues[(start + $0 * 5) % hues.count] }.first { !taken.contains($0) } ?? first
    }

    /// A clan's hamlet and hue, kept apart from the clans already in the day so no two share a name or, while hues last, a colour.
    static func info(_ id: String, among others: [ClanInfo] = []) -> ClanInfo {
        ClanInfo(hamlet: hamlet(id, avoiding: Set(others.map(\.hamlet))), hue: hue(id, avoiding: Set(others.map(\.hue))))
    }

    /// A file path as a short salted hash, for same-file scuffles without keeping names around.
    func fileHash(_ path: String) -> String {
        let digest = SHA256.hash(data: Data((salt + "file:" + path).utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
