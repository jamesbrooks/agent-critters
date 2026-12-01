import Darwin
import Foundation

/// Reads other processes' details through libproc and sysctl, without spawning anything.
enum Proc {
    struct Info: Equatable {
        let pid: Int32
        let ppid: Int32
        let name: String
        let started: TimeInterval
    }

    static func info(_ pid: Int32) -> Info? {
        var bsd = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, size) == size else { return nil }
        let name = withUnsafeBytes(of: bsd.pbi_name) { cString($0) }
        let comm = withUnsafeBytes(of: bsd.pbi_comm) { cString($0) }
        let started = TimeInterval(bsd.pbi_start_tvsec) + TimeInterval(bsd.pbi_start_tvusec) / 1_000_000
        return Info(pid: pid, ppid: Int32(bsd.pbi_ppid), name: name.isEmpty ? comm : name, started: started)
    }

    static func cwd(_ pid: Int32) -> String? {
        var vnode = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnode, size) == size else { return nil }
        let path = withUnsafeBytes(of: vnode.pvi_cdir.vip_path) { cString($0) }
        return path.isEmpty ? nil : path
    }

    static func args(_ pid: Int32) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return nil }
        let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        // Layout: argc, exec path, padding NULs, then argc NUL-terminated arguments.
        var i = 4
        while i < size, buffer[i] != 0 { i += 1 }
        while i < size, buffer[i] == 0 { i += 1 }
        var out: [String] = []
        while out.count < argc, i < size {
            let start = i
            while i < size, buffer[i] != 0 { i += 1 }
            out.append(String(decoding: buffer[start..<i], as: UTF8.self))
            i += 1
        }
        return out
    }

    static func all() -> [Int32] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return Array(pids.prefix(Int(max(0, filled)))).filter { $0 > 0 }
    }

    private static func cString(_ raw: UnsafeRawBufferPointer) -> String {
        let bytes = raw.prefix { $0 != 0 }
        return String(decoding: bytes, as: UTF8.self)
    }
}
