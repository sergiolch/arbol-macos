import AppKit

// WindowServer tracks unresponsive GUI applications. The query is private, so
// resolve it at runtime and distinguish an unavailable check from zero matches.
// ABI reference: https://github.com/fjh658/hung_detect/blob/main/third_party/CGSInternal/CGSMisc.h
struct Responsiveness {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Lookup = @convention(c) (PID, UnsafeMutablePointer<ProcessSerialNumber>) -> Int32
    private typealias Query = @convention(c) (Int32, UnsafePointer<ProcessSerialNumber>) -> Bool

    private let connection: Connection
    private let lookup: Lookup
    private let query: Query

    init?() {
        let symbols = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT on Darwin
        guard let connect = dlsym(symbols, "CGSMainConnectionID"),
            let serial = dlsym(symbols, "GetProcessForPID"),
            let check = dlsym(symbols, "CGSEventIsAppUnresponsive")
        else { return nil }
        connection = unsafeBitCast(connect, to: Connection.self)
        lookup = unsafeBitCast(serial, to: Lookup.self)
        query = unsafeBitCast(check, to: Query.self)
    }

    // A fresh set for each sample prevents stale flags after recovery or PID reuse.
    func scan(_ pids: [PID], in tree: Tree) -> Set<PID>? {
        let server = connection()
        guard server != 0 else { return nil }
        var checked = false
        var result = Set<PID>()
        for pid in pids {
            guard let entry = tree.byPID[pid], !entry.zombie else { continue }
            var serial = ProcessSerialNumber()
            guard lookup(pid, &serial) == 0, serial.highLongOfPSN != 0 || serial.lowLongOfPSN != 0 else {
                continue
            }
            checked = true
            if query(server, &serial), entry.id.current { result.insert(pid) }
        }
        return checked ? result : nil
    }
}
