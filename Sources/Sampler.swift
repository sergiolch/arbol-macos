import Foundation

// Confined to the serial sampling queue.
final class Sampler {
    private let responsiveness = Responsiveness()
    private var previous = Tree()
    private var time: TimeInterval = 0
    private var nextArgumentRefresh: TimeInterval = 0
    private var usernames: [UInt32: String] = [:]

    private func user(_ uid: UInt32) -> String {
        if let cached = usernames[uid] { return cached }
        var data = passwd()
        var result: UnsafeMutablePointer<passwd>?
        let name = withUnsafeTemporaryAllocation(of: CChar.self, capacity: 16384) { buffer -> String in
            if getpwuid_r(uid, &data, buffer.baseAddress!, buffer.count, &result) == 0, result != nil {
                return String(cString: data.pw_name)
            }
            return String(uid)
        }
        usernames[uid] = name
        return name
    }

    // ps can report basic resource usage even when the task info call is restricted.
    private func systemMetrics() -> [PID: (Double, UInt64)] {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,pcpu=,rss="]
        process.environment = ["LC_ALL": "C"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return [:] }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        var values: [PID: (Double, UInt64)] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.count == 3, let pid = PID(parts[0]), let cpu = Double(parts[1]), let kb = UInt64(parts[2]) {
                values[pid] = (cpu, kb * 1024)
            }
        }
        return values
    }

    func sample(search: Bool, applications: [PID]) throws -> Tree {
        var tree = try Tree.read(metrics: true)
        let now = ProcessInfo.processInfo.systemUptime
        tree.unresponsive = responsiveness?.scan(applications, in: tree)
        let stats = systemMetrics()
        for (pid, var e) in tree.byPID {
            let old = previous.byPID[pid]
            let same = old?.id == e.id && old?.name == e.name && old?.uid == e.uid
            e.user = user(e.uid)
            if same, let before = old?.ticks, now > time, e.ticks >= before, e.ticks > 0 {
                e.cpu = Double(e.ticks - before) / (now - time) / 10_000_000
            } else {
                e.cpu = stats[pid]?.0
            }
            if e.bytes == 0 { e.bytes = stats[pid]?.1 ?? 0 }
            if search && same && now < nextArgumentRefresh, let old {
                e.path = old.path
                e.command = old.command
            } else if search {
                let d = Details.read(e.id, full: false)
                e.path = d.path
                e.command = d.command
            }
            tree.byPID[pid] = e
        }
        if !search {
            nextArgumentRefresh = 0
        } else if now >= nextArgumentRefresh {
            nextArgumentRefresh = now + 10
        }
        previous = tree
        time = now
        return tree
    }
}
