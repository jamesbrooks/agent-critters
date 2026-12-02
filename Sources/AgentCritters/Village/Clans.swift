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
            if FileManager.default.fileExists(atPath: dir + "/.git") {
                found = dir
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

    static func hamlet(_ id: String) -> String {
        var rng = SeededRandom(seed: "hamlet:" + id)
        let first = firsts[Int(rng.next() % UInt64(firsts.count))]
        return first + endings[Int(rng.next() % UInt64(endings.count))]
    }

    static func hue(_ id: String) -> Int {
        var rng = SeededRandom(seed: "hue:" + id)
        return hues[Int(rng.next() % UInt64(hues.count))]
    }

    static func info(_ id: String) -> ClanInfo {
        ClanInfo(hamlet: hamlet(id), hue: hue(id))
    }

    /// A file path as a short salted hash, for same-file scuffles without keeping names around.
    func fileHash(_ path: String) -> String {
        let digest = SHA256.hash(data: Data((salt + "file:" + path).utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
