import SwiftUI

struct Inspector: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Picker(model.language["details"], selection: $model.tab) {
                    ForEach(
                        Array(
                            [
                                model.language["info"], model.language["files"], model.language["network"],
                                model.language["threads"],
                            ].enumerated()), id: \.offset
                    ) { i, label in
                        Text(label).tag(Int32(i + 1))
                    }
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer()
                if let item = model.selected {
                    Text(item.name).fontWeight(.medium).lineLimit(1)
                    Text("PID \(String(item.pid))").foregroundStyle(.secondary).monospacedDigit()
                }
            }.padding(.horizontal, 16).padding(.vertical, 9)
            Divider()
            if let e = model.selected, let d = model.details {
                if d.restricted.contains(model.tab) || model.granted {
                    HStack {
                        if d.restricted.contains(model.tab) {
                            Label(model.language["restricted"], systemImage: "lock")
                        } else {
                            Label(model.language["authorized"], systemImage: "lock.open")
                        }
                        Spacer()
                        Button(model.granted ? model.language["reauthorize"] : model.language["authorize"]) {
                            model.inspect(admin: true)
                        }.disabled(model.busy)
                        if model.granted {
                            Button(model.language["back"]) {
                                model.granted = false
                                model.inspect()
                            }
                        }
                    }.font(.callout).padding(.horizontal, 16).padding(.vertical, 6).background(
                        Color.orange.opacity(0.09))
                }
                if model.tab == 1 { summary(e, d) } else { records(d).id("\(e.pid)-\(model.tab)") }
            } else {
                Text(model.selected == nil ? model.language["select"] : model.language["reading"])
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.background(Color(nsColor: .controlBackgroundColor))
    }

    func summary(_ e: Entry, _ d: Details) -> some View {
        ScrollView {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 9) {
                GridRow {
                    Text(model.language["parent"]).foregroundStyle(.secondary)
                    HStack(spacing: 18) {
                        if let parent = model.tree.byPID[e.parent] {
                            Button {
                                model.go(parent.pid)
                            } label: {
                                Label("\(parent.name) (\(String(parent.pid)))", systemImage: "arrow.up.turn.left")
                            }.buttonStyle(.link)
                        } else {
                            Text(model.language["noParent"])
                        }
                        Divider()
                        let children = max(0, model.tree.branch(e.pid).count - 1)
                        Text(model.language.count(children, "descendant", "descendants"))
                        Divider()
                        Text(model.language["column.user"] + "  " + e.user)
                    }
                }
                GridRow {
                    Text(model.language["executable"]).foregroundStyle(.secondary)
                    Text(d.path.isEmpty ? model.language["unavailable"] : d.path).textSelection(.enabled)
                }
                GridRow(alignment: .top) {
                    Text(model.language["command"]).foregroundStyle(.secondary)
                    Text(d.command.isEmpty ? model.language["unavailable"] : d.command)
                        .font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                GridRow {
                    Text(model.language["started"]).foregroundStyle(.secondary)
                    Text(
                        Date(timeIntervalSince1970: Double(e.id.start) / 1_000_000).formatted(
                            .dateTime.day().month(.abbreviated).year().hour().minute().second().locale(
                                model.language.locale)))
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }.id(e.id)
    }

    func records(_ d: Details) -> some View {
        let rows = d.rows.filter { $0.kind == model.tab }
        let files = model.tab == 2
        let network = model.tab == 3
        let titles =
            files
            ? ["FD", model.language["path"], "", ""]
            : network
                ? ["FD", model.language["protocol"], model.language["local"], model.language["remote"]]
                : [
                    model.language["thread"], model.language["name"], model.language["state"],
                    model.language["priority"],
                ]
        return VStack(spacing: 0) {
            record(titles).fontWeight(.semibold).foregroundStyle(.secondary)
            Divider()
            if rows.isEmpty {
                Text(
                    d.restricted.contains(model.tab)
                        ? model.language["noAccess"]
                        : files
                            ? model.language["noFiles"]
                            : network ? model.language["noNetwork"] : model.language["noThreads"]
                )
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                            record([
                                String(r.value), r.a.isEmpty ? "—" : r.a, r.kind == 4 ? model.language[r.b] : r.b,
                                r.c,
                            ])
                            .textSelection(.enabled).background(
                                i.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.035))
                        }
                    }
                }
            }
        }
    }

    func record(_ fields: [String]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(fields[0]).frame(width: model.tab == 4 ? 145 : 54, alignment: .leading)
            Text(fields[1]).frame(maxWidth: .infinity, alignment: .leading)
            if model.tab != 2 {
                Text(fields[2]).frame(maxWidth: .infinity, alignment: .leading)
                Text(fields[3]).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.font(.system(size: 12, design: .monospaced)).padding(.horizontal, 16).padding(.vertical, 5)
    }
}

struct ReviewPanel: View {
    @ObservedObject var model: Model
    let review: Review
    private var levels: [PID: Int] {
        var result: [PID: Int] = [:]
        for e in review.entries { result[e.pid] = (result[e.parent] ?? -1) + 1 }
        return result
    }
    var body: some View {
        let depth = levels
        VStack(alignment: .leading, spacing: 14) {
            Label(
                review.subtree ? model.language["reviewTree"] : model.language["reviewProcess"],
                systemImage: "stop.circle"
            )
            .font(.title2.bold())
            if review.changed {
                Label(
                    model.language["reviewChanged"],
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
            }
            HStack {
                Text(model.language.count(review.entries.count, "oneProcess", "manyProcesses"))
                if !review.hidden.isEmpty {
                    Text("· " + model.language.count(review.hidden.count, "oneHidden", "manyHidden"))
                }
            }.foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(review.entries) { e in
                        HStack {
                            Image(systemName: depth[e.pid] == 0 ? "square.stack.3d.up" : "arrow.turn.down.right")
                                .foregroundStyle(.secondary)
                            Text(e.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            if review.hidden.contains(e.pid) {
                                Text(model.language["hidden"]).foregroundStyle(.orange)
                            }
                            Text("PID \(String(e.pid))").monospacedDigit().foregroundStyle(.secondary)
                        }.padding(.leading, CGFloat(min(9, depth[e.pid] ?? 0)) * 14)
                            .padding(.horizontal, 10).frame(height: 28)
                    }
                }
            }.frame(height: min(310, CGFloat(review.entries.count) * 28 + 4))
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
            Text(model.language["forceWarning"])
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                Button(model.language["force"], role: .destructive) { model.close(review, force: true) }
                    .foregroundStyle(
                        .red)
                Spacer()
                Button(model.language["cancel"]) { model.review = nil }.keyboardShortcut(.cancelAction)
                Button(model.language["confirm"]) { model.close(review, force: false) }.buttonStyle(
                    .borderedProminent)
            }
        }.padding(24).frame(width: 540)
    }
}
