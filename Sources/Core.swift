import Foundation

typealias PID = Int32

struct Identity: Hashable, Codable {
    let pid: PID
    let start: UInt64

    var current: Bool {
        var sample = Sample()
        return start > 0 && identify(pid, &sample) == 0 && start == sample.start && sample.state != SZOMB
    }
}

struct Entry: Identifiable {
    let id: Identity
    var pid: PID { id.pid }
    let parent: PID
    let uid: UInt32
    let name: String
    let ticks: UInt64
    var bytes: UInt64
    var cpu: Double?
    var user = ""
    var command = ""
    var path = ""
    var zombie = false
}

private final class Collector {
    var entries: [PID: Entry] = [:]
}

struct Tree {
    var byPID: [PID: Entry]
    // nil means the OS check is unavailable for this snapshot.
    var unresponsive: Set<PID>?
    let children: [PID: [PID]]
    let roots: [PID]

    init(_ entries: [PID: Entry] = [:]) {
        byPID = entries
        var links: [PID: [PID]] = [:]
        var top: [PID] = []
        for e in entries.values {
            if let p = entries[e.parent], p.pid != e.pid, p.id.start <= e.id.start {
                links[p.pid, default: []].append(e.pid)
            } else {
                top.append(e.pid)
            }
        }
        children = links.mapValues { $0.sorted() }
        roots = top.sorted()
    }

    static func read(metrics: Bool = false) throws -> Tree {
        let box = Collector()
        let status = snapshot(
            Unmanaged.passUnretained(box).toOpaque(),
            { ctx, s, name in
                let target = Unmanaged<Collector>.fromOpaque(ctx!).takeUnretainedValue()
                target.entries[s.pid] = Entry(
                    id: Identity(pid: s.pid, start: s.start), parent: s.parent,
                    uid: s.user, name: String(cString: name!), ticks: s.cpu, bytes: s.rss, zombie: s.state == SZOMB
                )
            }, metrics ? 1 : 0)
        guard status == 0, !box.entries.isEmpty else { throw Failure("readFailed") }
        return Tree(box.entries)
    }

    func branch(_ root: PID) -> [Entry] {
        var queue = [root]
        var seen = Set<PID>()
        var result: [Entry] = []
        while let pid = queue.popLast() {
            guard let e = byPID[pid], seen.insert(pid).inserted else { continue }
            result.append(e)
            queue.append(contentsOf: (children[pid] ?? []).reversed())
        }
        return result
    }

    func matches(_ query: String) -> Set<PID> {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return Set(byPID.keys) }
        return Set(
            byPID.values.compactMap { e in
                [e.name, String(e.pid), e.user, e.command, e.path].contains {
                    $0.localizedCaseInsensitiveContains(q)
                } ? e.pid : nil
            })
    }

    func context(_ matches: Set<PID>) -> Set<PID> {
        var visible = Set<PID>()
        var ancestors = Set<PID>()
        for pid in matches {
            if !visible.contains(pid) { visible.formUnion(branch(pid).map(\.pid)) }
            var parent = byPID[pid]?.parent
            while let p = parent, ancestors.insert(p).inserted { parent = byPID[p]?.parent }
        }
        return visible.union(ancestors.intersection(byPID.keys))
    }
}

struct DetailRow: Codable, Hashable {
    let kind: Int32
    let value: Int64
    let a: String, b: String, c: String
}

final class Details: Codable {
    var rows: [DetailRow] = []
    var restricted = Set<Int32>()
    var path: String { rows.first { $0.kind == 0 }?.a ?? "" }
    var command: String {
        rows.filter { $0.kind == 1 }.map { $0.a.contains(" ") ? "\"\($0.a)\"" : $0.a }.joined(separator: " ")
    }

    static func read(_ id: Identity, full: Bool = true) -> Details {
        let result = Details()
        let ctx = Unmanaged.passUnretained(result).toOpaque()
        let receive: Detail = { ptr, kind, number, a, b, c in
            let box = Unmanaged<Details>.fromOpaque(ptr!).takeUnretainedValue()
            box.rows.append(
                DetailRow(
                    kind: kind, value: number, a: String(cString: a!),
                    b: String(cString: b!), c: String(cString: c!)))
        }
        if arguments(id.pid, ctx, receive) != 0 { result.restricted.insert(1) }
        if full {
            if descriptors(id.pid, ctx, receive) != 0 { result.restricted.formUnion([2, 3]) }
            if threads(id.pid, ctx, receive) != 0 { result.restricted.insert(4) }
        }
        return result
    }
}

// Only the exact identities and relationships shown in the review may be targeted.
struct Target: Equatable, Codable {
    let id: Identity
    let parent: PID
    let uid: UInt32
    init(_ e: Entry) {
        id = e.id
        parent = e.parent
        uid = e.uid
    }
}

struct Request: Codable {
    enum Action: String, Codable { case inspect, terminate, force }
    let action: Action
    let subtree: Bool
    let targets: [Target]
    let requester: PID

    init(_ action: Action, _ subtree: Bool, _ entries: [Entry]) {
        self.action = action
        self.subtree = subtree
        targets = entries.map(Target.init)
        requester = getpid()
    }
}

struct Reply: Codable {
    var changed = false
    var failure: Failure?
    var failures: [PID: Message] = [:]
    var details: Details?
}

enum Operations {
    static func protected(_ tree: Tree, _ pid: PID) -> Set<PID> {
        var blocked: Set<PID> = [0, 1]
        var current = pid
        while current > 1 && blocked.insert(current).inserted {
            current = tree.byPID[current]?.parent ?? 0
        }
        return blocked
    }

    static func validate(_ r: Request, in tree: Tree) throws -> Bool {
        guard let root = r.targets.first, let e = tree.byPID[root.id.pid], e.id == root.id else {
            throw Failure("identityChanged")
        }
        if r.action == .inspect { return true }
        let entries = r.subtree ? tree.branch(e.pid) : [e]
        let blocked = protected(tree, r.requester).union(protected(tree, getpid()))
        for item in entries {
            if blocked.contains(item.pid) || item.id.start == 0 || item.pid <= 1 {
                throw Failure(
                    "protected", item.name, String(item.pid)
                )
            }
        }
        return entries.map(Target.init) == r.targets
    }

    static func execute(
        _ r: Request, read: () throws -> Tree = { try Tree.read() },
        exists: (Identity) -> Bool = { $0.current },
        signal: (PID, Int32) -> Int32 = { kill($0, $1) == 0 ? 0 : errno },
        authorize: ((Request) throws -> Reply)? = nil
    ) throws -> Reply {
        guard try validate(r, in: read()), let first = r.targets.first else { return Reply(changed: true) }
        if r.action == .inspect {
            guard exists(first.id) else { throw Failure("ended") }
            let info = Details.read(first.id)
            guard exists(first.id) else { throw Failure("inspectChanged") }
            return Reply(details: info)
        }
        // Signal zero checks permissions without asking any process to terminate.
        var needsAuthorization = false
        for item in r.targets {
            let error = signal(item.id.pid, 0)
            if error == EPERM { needsAuthorization = true } else if error != 0 { return Reply(changed: true) }
        }
        if needsAuthorization {
            guard let authorize else {
                throw Failure("denied")
            }
            return try authorize(r)
        }
        guard try validate(r, in: read()) else { return Reply(changed: true) }
        var reply = Reply()
        for item in r.targets.reversed() {
            guard exists(item.id) else { continue }
            let status = signal(item.id.pid, r.action == .force ? SIGKILL : SIGTERM)
            if status != 0 && status != ESRCH {
                reply.failures[item.id.pid] = Message("signalError", arguments: [String(status)])
            }
        }
        return reply
    }
}
