import Foundation

/// Which village day and 15-minute slot a moment falls in. A day runs until `dayEnd` o'clock the next morning.
struct VillageClock {
    var dayEnd: Int
    var calendar = Calendar.current

    func slot(_ date: Date) -> (day: String, minute: Int) {
        let shifted = calendar.date(byAdding: .hour, value: -dayEnd, to: date) ?? date
        let day = calendar.dateComponents([.year, .month, .day], from: shifted)
        let now = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let sameDay = now.year == day.year && now.month == day.month && now.day == day.day
        let minute = (now.hour ?? 0) * 60 + (now.minute ?? 0) + (sameDay ? 0 : 1440)
        let text = String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
        return (text, minute - minute % 15)
    }

    /// The offset from UTC at `date`, such as "+10:30".
    func zone(_ date: Date) -> String {
        let seconds = calendar.timeZone.secondsFromGMT(for: date)
        let sign = seconds < 0 ? "-" : "+"
        return String(format: "%@%02d:%02d", sign, abs(seconds) / 3600, abs(seconds) % 3600 / 60)
    }
}

/// Day files on disk: `<base>/days/YYYY-MM-DD.json`, folders 0700 and files 0600, written atomically.
struct DayStore {
    static let envKey = "AGENT_CRITTERS_VILLAGE_DIR"

    let base: URL

    init(base: URL? = nil, environment: [String: String] = ProcessInfo.processInfo.environment) {
        if let base {
            self.base = base
        } else if let dir = environment[Self.envKey], !dir.isEmpty {
            self.base = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath)
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            self.base = support.appendingPathComponent("AgentCritters/village")
        }
    }

    var days: URL { base.appendingPathComponent("days") }

    func url(_ day: String) -> URL { days.appendingPathComponent(day + ".json") }

    func load(_ day: String) -> DayFile? {
        guard let data = try? Data(contentsOf: url(day)) else { return nil }
        return try? JSONDecoder().decode(DayFile.self, from: data)
    }

    func save(_ file: DayFile) throws {
        let fm = FileManager.default
        let private0700: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        try fm.createDirectory(at: days, withIntermediateDirectories: true, attributes: private0700)
        try fm.setAttributes(private0700, ofItemAtPath: base.path)
        try fm.setAttributes(private0700, ofItemAtPath: days.path)
        let data = try JSONEncoder().encode(file)
        let target = url(file.day)
        let temp = days.appendingPathComponent(".\(file.day).\(getpid()).tmp")
        guard fm.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        guard rename(temp.path, target.path) == 0 else {
            try? fm.removeItem(at: temp)
            throw CocoaError(.fileWriteUnknown)
        }
    }

    /// Deletes the whole village folder. False when there was nothing to delete.
    func forget() throws -> Bool {
        guard FileManager.default.fileExists(atPath: base.path) else { return false }
        try FileManager.default.removeItem(at: base)
        return true
    }
}
