import AppKit
import SwiftUI

func byteLabel(_ bytes: UInt64) -> String {
    guard bytes > 0 else { return "—" }
    let mb = Double(bytes) / 1_048_576
    if mb >= 1024 { return String(format: "%.2f GB", mb / 1024) }
    return mb < 1 ? "\(bytes/1024) KB" : String(format: "%.1f MB", mb)
}

final class ProcessList: NSTableView {
    var menuForRow: ((Int) -> NSMenu?)?
    var arrow: ((Int, Bool) -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        if row < 0 { return nil }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return menuForRow?(row)
    }
    override func keyDown(with event: NSEvent) {
        if selectedRow >= 0 && (event.keyCode == 123 || event.keyCode == 124) {
            arrow?(selectedRow, event.keyCode == 124)
        } else {
            super.keyDown(with: event)
        }
    }
}

final class TreeCell: NSTableCellView {
    let disclosure = NSButton()
    let badge = NSImageView()
    let label = NSTextField(labelWithString: "")
    var offset = 0.0
    var itemID: Identity?
    override init(frame: NSRect) {
        super.init(frame: frame)
        disclosure.isBordered = false
        disclosure.bezelStyle = .shadowlessSquare
        disclosure.imagePosition = .imageOnly
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(disclosure)
        addSubview(badge)
        addSubview(label)
        textField = label
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let x = min(offset, max(0, bounds.width - 110))
        disclosure.frame = NSRect(x: x, y: (bounds.height - 20) / 2, width: 19, height: 20)
        badge.frame = NSRect(x: x + 21, y: (bounds.height - 17) / 2, width: 17, height: 17)
        label.frame = NSRect(
            x: x + 44, y: (bounds.height - 18) / 2, width: max(0, bounds.width - x - 46), height: 18)
    }
}

struct ProcessTable: NSViewRepresentable {
    @ObservedObject var model: Model

    func makeCoordinator() -> Coordinator { Coordinator(model) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        let table = ProcessList()
        table.style = .plain
        table.usesAlternatingRowBackgroundColors = true
        table.rowHeight = 25
        table.intercellSpacing = NSSize(width: 7, height: 1)
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.allowsMultipleSelection = false
        table.allowsColumnReordering = true
        table.allowsEmptySelection = true
        table.allowsTypeSelect = true
        table.gridStyleMask = .solidVerticalGridLineMask
        table.gridColor = .separatorColor.withAlphaComponent(0.18)
        table.autoresizingMask = [.width, .height]
        let delegate = context.coordinator
        for (field, width) in zip(SortField.allCases, [355, 100, 118, 83, 83, 150]) {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(field.rawValue))
            col.title = model.language["column." + field.rawValue]
            col.minWidth = field == .name ? 205 : 68
            col.width = CGFloat(width)
            if field != .name && field != .user { col.headerCell.alignment = .right }
            col.sortDescriptorPrototype = NSSortDescriptor(
                key: field.rawValue, ascending: field != .memory && field != .cpu)
            table.addTableColumn(col)
        }
        table.sortDescriptors = [NSSortDescriptor(key: model.order.rawValue, ascending: model.ascending)]
        table.delegate = delegate
        table.dataSource = delegate
        table.target = delegate
        table.doubleAction = #selector(Coordinator.doubleClick)
        table.menuForRow = { [weak delegate] row in delegate?.menu(row) }
        table.arrow = { [weak delegate] row, right in delegate?.arrow(row, right) }
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? ProcessList else { return }
        let coord = context.coordinator
        if coord.languageCode != model.language.code {
            for column in table.tableColumns {
                column.title = model.language["column." + column.identifier.rawValue]
            }
            coord.languageCode = model.language.code
            table.headerView?.needsDisplay = true
        }
        coord.syncing = true
        defer { coord.syncing = false }
        let previous = coord.lines
        coord.lines = model.lines
        if !previous.elementsEqual(coord.lines, by: { $0.id == $1.id }) {
            table.reloadData()
        } else {
            let range = table.rows(in: table.visibleRect)
            if range.length > 0 {
                table.reloadData(
                    forRowIndexes: IndexSet(integersIn: range.location..<NSMaxRange(range)),
                    columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns))
            }
        }
        if let key = model.selection, let idx = coord.lines.firstIndex(where: { $0.id == key }) {
            if table.selectedRow != idx {
                table.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
            }
            if key == model.scrollTo {
                table.scrollRowToVisible(idx)
                DispatchQueue.main.async { model.scrollTo = nil }
            }
        } else {
            table.deselectAll(nil)
        }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var lines: [Line] = []
        var syncing = false
        var languageCode: String?
        let model: Model
        var icons = [Identity: NSImage]()
        init(_ model: Model) { self.model = model }
        func numberOfRows(in tableView: NSTableView) -> Int { lines.count }
        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !syncing, let t = notification.object as? NSTableView else { return }
            model.pick(lines.indices.contains(t.selectedRow) ? lines[t.selectedRow].id : nil)
        }
        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard let sorted = tableView.sortDescriptors.first, let key = sorted.key,
                let field = SortField(rawValue: key)
            else { return }
            model.order = field
            model.ascending = sorted.ascending
            model.rebuild()
        }
        func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int)
            -> String?
        {
            lines[row].item.name
        }
        func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
            guard let key = column?.identifier, let field = SortField(rawValue: key.rawValue),
                lines.indices.contains(row)
            else { return nil }
            let line = lines[row]
            let e = line.item
            if field == .name {
                let cell =
                    tableView.makeView(withIdentifier: key, owner: self) as? TreeCell ?? TreeCell(frame: .zero)
                cell.identifier = key
                cell.offset = CGFloat(line.level) * 16
                cell.itemID = e.id
                let stalled = model.tree.unresponsive?.contains(e.pid) == true
                let status = stalled ? model.language["unresponsive"] : (e.zombie ? model.language["zombie"] : "")
                cell.label.stringValue = status.isEmpty ? e.name : "\(e.name) (\(status))"
                cell.label.lineBreakMode = stalled ? .byTruncatingMiddle : .byTruncatingTail
                cell.label.font = .systemFont(ofSize: 13, weight: line.match ? .bold : .regular)
                cell.label.textColor = stalled ? .systemRed : (line.match ? .controlAccentColor : .labelColor)
                cell.toolTip = "\(cell.label.stringValue) · PID \(e.pid) · \(model.language["parent"]) \(e.parent)"
                cell.disclosure.isHidden = line.count == 0
                let symbol = line.open ? "chevron.down" : "chevron.right"
                cell.disclosure.image = NSImage(
                    systemSymbolName: symbol,
                    accessibilityDescription: line.open ? model.language["collapse"] : model.language["expand"])?
                    .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
                cell.disclosure.target = self
                cell.disclosure.action = #selector(toggleButton(_:))
                if icons.count > 3000 { icons.removeAll() }
                if icons[e.id] == nil {
                    let symbol =
                        e.uid == 0
                        ? "gearshape.fill" : (line.count > 0 ? "square.stack.3d.up.fill" : "terminal.fill")
                    icons[e.id] =
                        NSRunningApplication(processIdentifier: e.pid)?.icon
                        ?? NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                }
                cell.badge.image = icons[e.id]
                cell.badge.contentTintColor = e.uid == 0 ? .secondaryLabelColor : .systemTeal
                cell.needsLayout = true
                return cell
            }
            let label =
                tableView.makeView(withIdentifier: key, owner: self) as? NSTextField
                ?? NSTextField(labelWithString: "")
            label.identifier = key
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 1
            label.font =
                field == .user ? .systemFont(ofSize: 12) : .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            label.alignment = field == .user ? .left : .right
            label.textColor = field == .parent ? .secondaryLabelColor : .labelColor
            switch field {
            case .cpu:
                label.stringValue = e.cpu.map { String(format: "%.1f %%", $0) } ?? "—"
                if (e.cpu ?? 0) > 50 { label.textColor = .systemOrange }
            case .memory: label.stringValue = byteLabel(e.bytes)
            case .pid: label.stringValue = String(e.pid)
            case .parent: label.stringValue = String(e.parent)
            case .user: label.stringValue = e.user
            case .name: break
            }
            label.toolTip = label.stringValue
            return label
        }

        @objc func toggleButton(_ button: NSButton) {
            if let id = (button.superview as? TreeCell)?.itemID { model.toggle(id) }
        }
        @objc func doubleClick(_ table: NSTableView) {
            if lines.indices.contains(table.clickedRow), lines[table.clickedRow].count > 0 {
                model.toggle(lines[table.clickedRow].id)
            }
        }
        func arrow(_ row: Int, _ right: Bool) {
            guard lines.indices.contains(row) else { return }
            let line = lines[row]
            if line.count > 0 && line.open != right {
                model.toggle(line.id)
            } else if !right {
                model.go(line.item.parent)
            } else if line.count > 0 && row + 1 < lines.count {
                model.go(lines[row + 1].item.pid)
            }
        }

        func menu(_ row: Int) -> NSMenu? {
            guard lines.indices.contains(row) else { return nil }
            let item = lines[row].item
            let menu = NSMenu()
            menu.autoenablesItems = false
            func add(_ title: String, _ action: Selector, enabled: Bool = true) {
                let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
                entry.target = self
                entry.isEnabled = enabled
                entry.representedObject = item.id
            }
            add(
                model.language["goParent"] + " · \(item.parent)", #selector(parent(_:)),
                enabled: model.tree.byPID[item.parent] != nil)
            add(model.language["copyPID"], #selector(copyPID(_:)))
            menu.addItem(.separator())
            add(model.language["endProcessMenu"], #selector(one(_:)), enabled: model.canClose)
            add(model.language["endTreeMenu"], #selector(branch(_:)), enabled: model.canClose)
            return menu
        }
        @objc func parent(_ sender: NSMenuItem) {
            if let id = sender.representedObject as? Identity, let e = model.tree.byPID[id.pid], e.id == id {
                model.go(e.parent)
            }
        }
        @objc func copyPID(_ sender: NSMenuItem) {
            if let id = sender.representedObject as? Identity {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(String(id.pid), forType: .string)
            }
        }
        @objc func one(_ sender: NSMenuItem) {
            if let id = sender.representedObject as? Identity { model.prepare(false, root: id) }
        }
        @objc func branch(_ sender: NSMenuItem) {
            if let id = sender.representedObject as? Identity { model.prepare(true, root: id) }
        }
    }
}
