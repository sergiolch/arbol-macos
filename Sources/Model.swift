import SwiftUI

struct Line: Identifiable {
    let item: Entry
    var id: Identity { item.id }
    let level: Int
    let count: Int
    let open: Bool
    let match: Bool
}

struct Review: Identifiable {
    let id = UUID()
    let entries: [Entry]
    let hidden: Set<PID>
    let subtree: Bool
    let changed: Bool
}

enum SortField: String, CaseIterable {
    case name, cpu, memory, pid, parent, user
    func less(_ a: Entry, _ b: Entry) -> Bool {
        switch self {
        case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
        case .cpu: return (a.cpu ?? -1) < (b.cpu ?? -1)
        case .memory: return a.bytes < b.bytes
        case .pid: return a.pid < b.pid
        case .parent: return a.parent < b.parent
        case .user: return a.user < b.user
        }
    }
}

final class Model: ObservableObject {
    @Published var tree = Tree()
    @Published var lines: [Line] = []
    @Published var unresponsiveOnly = false {
        didSet { if oldValue != unresponsiveOnly { rebuild() } }
    }
    @Published var query = "" {
        didSet {
            guard oldValue != query else { return }
            filteredFold.removeAll()
            rebuild()
            if oldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filtering { refresh() }
        }
    }
    @Published var selection: Identity?
    @Published var details: Details?
    @Published var granted = false
    @Published var tab: Int32 = 1
    @Published var cpu: [Double] = []
    @Published var ram: [Double] = []
    @Published var paused = false
    @Published var busy = false
    @Published var notice: [Message] = []
    @Published var languageChoice = LanguageChoice.saved() {
        didSet {
            languageChoice.save()
            language = Language(languageChoice)
        }
    }
    private(set) var language = Language(.saved())
    @Published var review: Review?
    @Published var scrollTo: Identity?
    @Published var order: SortField = .memory
    @Published var ascending = false
    @Published var matches = Set<PID>()
    private var folded = Set<Identity>()
    private var filteredFold = Set<Identity>()
    private let sampler = Sampler()
    private let queue = DispatchQueue(label: "arbol.samples", qos: .userInitiated)
    private let inspector = DispatchQueue(label: "arbol.details", qos: .userInitiated)
    private var timer: Timer?
    private var sampling = false
    private var refreshing = false
    private var first = true
    private var detailVersion = 0
    private var detailReading = false

    var selected: Entry? {
        guard let id = selection, let e = tree.byPID[id.pid], e.id == id else { return nil }
        return e
    }
    var filtering: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var canClose: Bool {
        guard let e = selected else { return false }
        return !busy && !e.zombie && !Operations.protected(tree, getpid()).contains(e.pid)
    }

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, !self.paused else { return }
            self.refresh()
        }
        timer?.tolerance = 0.15
    }

    func refresh() {
        guard !sampling else {
            refreshing = true
            return
        }
        sampling = true
        let search = filtering
        let apps = NSWorkspace.shared.runningApplications.map(\.processIdentifier)
        queue.async { [self] in
            let result = Result { try sampler.sample(search: search, applications: apps) }
            let load = cpu_load()
            let memory = memory_load()
            DispatchQueue.main.async { [self] in
                sampling = false
                switch result {
                case .failure(let error): notice = [Failure(error).message]
                case .success(let fresh):
                    let old = tree
                    tree = fresh
                    if load >= 0 { cpu = Array((cpu + [load]).suffix(60)) }
                    if memory >= 0 { ram = Array((ram + [memory]).suffix(60)) }
                    folded = folded.filter { fresh.byPID[$0.pid]?.id == $0 }
                    for pid in fresh.children.keys where pid != 1 && old.byPID[pid]?.id != fresh.byPID[pid]?.id {
                        if let node = fresh.byPID[pid],
                            fresh.children[pid, default: []].count > 5 || node.uid != getuid() || node.parent != 1
                        {
                            folded.insert(node.id)
                        }
                    }
                    rebuild()
                    if first {
                        first = false
                        pick(lines.first(where: { $0.item.uid == getuid() && $0.item.pid > 1 })?.id)
                    } else if selection != nil && selected == nil {
                        pick(nil)
                    } else if !granted && !busy && !detailReading {
                        inspect()
                    }
                }
                if refreshing {
                    refreshing = false
                    refresh()
                }
            }
        }
    }

    func rebuild() {
        let filtered = filtering
        let candidates = tree.unresponsive ?? []
        var hits = filtered ? tree.matches(query) : []
        if unresponsiveOnly { hits = filtered ? hits.intersection(candidates) : candidates }
        matches = hits
        let shown = unresponsiveOnly ? hits : (filtered ? tree.context(hits) : [])
        let closed = filtered ? filteredFold : folded
        var output: [Line] = []
        var visited = Set<PID>()
        func walk(_ ids: [PID], _ level: Int) {
            let nodes = ids.compactMap { tree.byPID[$0] }.filter { !filtered || shown.contains($0.pid) }
            for e in nodes.sorted(by: { a, b in
                if order.less(a, b) { return ascending }
                if order.less(b, a) { return !ascending }
                return a.pid < b.pid
            }) {
                guard visited.insert(e.pid).inserted else { continue }
                let kids =
                    unresponsiveOnly ? [] : (tree.children[e.pid] ?? []).filter { !filtered || shown.contains($0) }
                let expanded = !closed.contains(e.id)
                output.append(
                    Line(item: e, level: level, count: kids.count, open: expanded, match: hits.contains(e.pid)))
                if expanded && !kids.isEmpty { walk(kids, level + 1) }
            }
        }
        // Show each affected app exactly once, even inside a collapsed branch.
        // The full tree remains available for inspection and termination review.
        walk(unresponsiveOnly ? Array(hits) : tree.roots, 0)
        lines = output
        if let selection, !output.contains(where: { $0.id == selection }) { pick(nil) }
    }

    func toggle(_ id: Identity) {
        if filtering {
            if !filteredFold.insert(id).inserted { filteredFold.remove(id) }
        } else if !folded.insert(id).inserted {
            folded.remove(id)
        }
        rebuild()
    }

    func expand(_ all: Bool) {
        let ids: Set<Identity> = all ? [] : Set(tree.byPID.values.filter { $0.pid != 1 }.map(\.id))
        if filtering { filteredFold = ids } else { folded = ids }
        rebuild()
    }

    func go(_ pid: PID) {
        guard let item = tree.byPID[pid] else { return }
        if unresponsiveOnly { unresponsiveOnly = false }
        if filtering && !tree.context(matches).contains(pid) { query = "" }
        var parent = item.parent
        var seen = Set<PID>()
        while let ancestor = tree.byPID[parent], seen.insert(parent).inserted {
            if filtering { filteredFold.remove(ancestor.id) } else { folded.remove(ancestor.id) }
            parent = ancestor.parent
        }
        rebuild()
        pick(item.id)
        scrollTo = item.id
    }

    func pick(_ id: Identity?) {
        if selection == id { return }
        selection = id
        details = nil
        granted = false
        inspect()
    }

    func inspect(admin: Bool = false) {
        detailVersion += 1
        detailReading = false
        guard let item = selected else { return }
        let version = detailVersion
        detailReading = true
        if admin { busy = true }
        inspector.async { [self, language] in
            let result = Result { () throws -> Details in
                if admin {
                    let reply = try Authorization.run(Request(.inspect, false, [item]), language: language)
                    guard let info = reply.details else { throw Failure("noData") }
                    return info
                }
                let info = Details.read(item.id)
                guard item.id.current else { throw Failure("inactive") }
                return info
            }
            DispatchQueue.main.async { [self] in
                if admin { busy = false }
                guard version == detailVersion, selected?.id == item.id else { return }
                detailReading = false
                switch result {
                case .success(let info):
                    details = info
                    granted = admin
                case .failure(let error):
                    if admin { notice = [Failure(error).message] } else { pick(nil) }
                }
            }
        }
    }

    func prepare(_ subtree: Bool, root: Identity? = nil, changed: Bool = false) {
        guard let key = root ?? selection, !busy else { return }
        do {
            let now = try Tree.read(metrics: true)
            guard let item = now.byPID[key.pid], item.id == key else {
                throw Failure("ended")
            }
            let entries = subtree ? now.branch(item.pid) : [item]
            _ = try Operations.validate(Request(.terminate, subtree, entries), in: now)
            let visible = Set(lines.map(\.id))
            review = Review(
                entries: entries, hidden: Set(entries.filter { !visible.contains($0.id) }.map(\.pid)),
                subtree: subtree, changed: changed)
        } catch { notice = [Failure(error).message] }
    }

    func close(_ plan: Review, force: Bool) {
        guard !busy, let root = plan.entries.first else { return }
        review = nil
        busy = true
        let request = Request(force ? .force : .terminate, plan.subtree, plan.entries)
        DispatchQueue.global(qos: .userInitiated).async { [self, language] in
            let result = Result { () throws -> Reply in
                var reply = try Operations.execute(
                    request, authorize: { try Authorization.run($0, language: language) })
                if !reply.changed {
                    Thread.sleep(forTimeInterval: force ? 0.4 : 1.3)
                    for target in request.targets where target.id.current && reply.failures[target.id.pid] == nil {
                        reply.failures[target.id.pid] = Message("running")
                    }
                }
                return reply
            }
            DispatchQueue.main.async { [self] in
                busy = false
                refresh()
                switch result {
                case .failure(let error): notice = [Failure(error).message]
                case .success(let reply):
                    if reply.changed {
                        prepare(plan.subtree, root: root.id, changed: true)
                    } else if reply.failures.isEmpty {
                        notice = [
                            request.targets.count == 1
                                ? Message("closed", arguments: [root.name])
                                : Message("closedMany", arguments: [String(request.targets.count)])
                        ]
                    } else {
                        notice = plan.entries.compactMap { e in
                            guard var message = reply.failures[e.pid] else { return nil }
                            message.prefix = "\(e.name) (\(e.pid)) · "
                            return message
                        }
                    }
                }
            }
        }
    }
}
