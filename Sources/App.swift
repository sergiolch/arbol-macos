import SwiftUI

struct Meter: View {
    let title: String
    let values: [Double]
    let color: Color

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(values.last.map { String(format: "%.1f %%", $0) } ?? "—")
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
            }.frame(width: 83, alignment: .leading)
            Canvas { context, size in
                let step = size.width / 59
                for f in [0.0, 0.5, 1.0] {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: f * size.height))
                    line.addLine(to: CGPoint(x: size.width, y: f * size.height))
                    context.stroke(line, with: .color(.secondary.opacity(0.18)), lineWidth: 1)
                }
                var path = Path()
                let start = CGFloat(60 - values.count) * step
                for (i, v) in values.enumerated() {
                    let point = CGPoint(
                        x: start + CGFloat(i) * step, y: (1 - min(100, max(v, 0)) / 100) * size.height)
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                if let last = path.currentPoint {
                    context.stroke(path, with: .color(color), lineWidth: 1.7)
                    context.fill(
                        Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)),
                        with: .color(color))
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.addLine(to: CGPoint(x: start, y: size.height))
                    path.closeSubpath()
                    context.fill(
                        path,
                        with: .linearGradient(
                            Gradient(colors: [color.opacity(0.38), color.opacity(0.04)]),
                            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                }
            }.frame(height: 33)
        }.padding(.horizontal, 20)
    }
}

struct MainView: View {
    @StateObject private var model = Model()
    @FocusState private var find: Bool

    var body: some View {
        VStack(spacing: 0) {
            dashboard
            Divider()
            toolbar
            Divider()
            if !model.notice.isEmpty {
                let text = model.notice.map { $0.localized(model.language) }.joined(separator: "\n")
                HStack {
                    Image(systemName: "info.circle")
                    ScrollView {
                        Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: text.contains("\n") ? 70 : 32)
                    Button {
                        model.notice = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                }.padding(.horizontal, 16).padding(.vertical, 6).background(Color.accentColor.opacity(0.09))
            }
            VSplitView {
                ProcessTable(model: model)
                    .overlay {
                        if model.lines.isEmpty {
                            Text(emptyMessage).foregroundStyle(.secondary)
                        }
                    }.frame(minHeight: 208, idealHeight: 430, maxHeight: .infinity).layoutPriority(1)
                Inspector(model: model).frame(minHeight: 150, idealHeight: 207, maxHeight: 340)
            }
            Divider()
            HStack {
                Circle().fill(model.paused ? Color.orange : .green).frame(width: 7, height: 7)
                Text(model.paused ? model.language["paused"] : model.language["live"])
                if model.filtering {
                    Text("·  " + model.language.count(model.matches.count, "match", "matches"))
                }
                Spacer()
                if model.busy {
                    ProgressView().controlSize(.small)
                    Text(model.language["busy"])
                }
                Text(model.language.count(model.lines.count, "row", "rows"))
            }.font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 16).frame(height: 26)
        }
        .frame(minWidth: 890, minHeight: 590)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(model.language["window"])
        .onAppear { model.start() }
        .sheet(item: $model.review) { review in ReviewPanel(model: model, review: review) }
        .environment(\.locale, model.language.locale)
    }

    private var emptyMessage: String {
        if model.unresponsiveOnly {
            if model.tree.unresponsive == nil { return model.language["checkUnavailable"] }
            if !model.filtering { return model.language["allResponsive"] }
        }
        return model.filtering ? model.language["noMatches"] : model.language["loading"]
    }

    private var responseFilter: some View {
        let count = model.tree.unresponsive?.count
        let active = model.unresponsiveOnly
        let unavailable = count == nil && !active
        let tint = (count ?? 0) > 0 ? Color.red : (active ? Color.accentColor : .secondary)
        return Button {
            let selected = model.selection
            model.unresponsiveOnly.toggle()
            if !model.unresponsiveOnly, let selected { model.go(selected.pid) }
        } label: {
            HStack(spacing: 8) {
                Image(
                    systemName: active
                        ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                Text(model.language["unresponsive"]).font(.callout.weight(.medium))
                Text(count.map(String.init) ?? "—").monospacedDigit().bold()
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 10).frame(height: 32)
            .background(tint.opacity(active ? 0.15 : 0.06), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(active ? 0.7 : 0.22)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(unavailable)
        .help(model.language[unavailable ? "checkUnavailable" : active ? "showTree" : "unresponsiveOnly"])
        .accessibilityAddTraits(active ? .isSelected : [])
        .padding(.horizontal, 16)
    }

    private var dashboard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.language["processes"]).font(.system(size: 11, weight: .medium)).foregroundStyle(
                    .secondary)
                Text(String(model.tree.byPID.count)).font(.system(size: 20, weight: .semibold, design: .rounded))
            }.frame(width: 116)
            Divider().frame(height: 32)
            Meter(title: "CPU", values: model.cpu, color: .teal).help(
                model.language["cpuHelp"])
            Divider().frame(height: 32)
            Meter(title: model.language["column.memory"], values: model.ram, color: .blue)
                .help(model.language["memoryHelp"])
            Divider().frame(height: 32)
            responseFilter
        }.frame(height: 65).background(Color(nsColor: .controlBackgroundColor))
    }

    private var languageMenu: some View {
        Menu {
            Picker(model.language["language"], selection: $model.languageChoice) {
                Text(model.language["system"]).tag(LanguageChoice.system)
                Text(verbatim: "English").tag(LanguageChoice.en)
                Text(verbatim: "Español").tag(LanguageChoice.es)
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                Text(model.language.code.uppercased())
            }
        }
        .fixedSize()
        .help(model.language["language"])
        .accessibilityLabel(model.language["language"])
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button {
                model.paused.toggle()
                if !model.paused { model.refresh() }
            } label: {
                Image(systemName: model.paused ? "play.fill" : "pause.fill")
            }.help(model.paused ? model.language["resume"] : model.language["pause"])
            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help(model.language["refresh"]).keyboardShortcut("r")
            Divider().frame(height: 18)
            Button {
                model.expand(true)
            } label: {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
            }.help(model.language["expandAll"]).disabled(model.unresponsiveOnly)
            Button {
                model.expand(false)
            } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
            }.help(model.language["collapseAll"]).disabled(model.unresponsiveOnly)
            Divider().frame(height: 18)
            Button {
                model.prepare(false)
            } label: {
                Label(model.language["end"], systemImage: "stop.circle")
            }
            .disabled(!model.canClose)
            Button {
                model.prepare(true)
            } label: {
                Label(model.language["endTree"], systemImage: "point.3.connected.trianglepath.dotted")
            }
            .disabled(!model.canClose)
            Spacer()
            languageMenu
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(model.language["searchHint"], text: $model.query)
                    .textFieldStyle(.plain).focused($find).onExitCommand {
                        model.query = ""
                        find = false
                    }
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 9).frame(
                minWidth: 190, idealWidth: 268, maxWidth: 268, minHeight: 28, maxHeight: 28
            )
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8).stroke(
                    find ? Color.accentColor : Color.secondary.opacity(0.22))
            )
            .background(Button(model.language["search"]) { find = true }.keyboardShortcut("f").hidden())
        }.padding(.horizontal, 14).frame(height: 46)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.activate(ignoringOtherApps: true) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main struct ArbolApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("Árbol", id: "arbol") { MainView() }.defaultSize(width: 1130, height: 795)
    }
}
