import SwiftUI

/// One spreadsheet per window, saved as a «;»-separated CSV in Archivos (formulas kept as typed).
@Observable
@MainActor
final class SheetModel {
    let windowID: UUID
    var sheet = Sheet() {
        didSet { values.removeAll(keepingCapacity: true) }
    }
    var url: URL?
    var selected = Sheet.Address(column: 0, row: 0)
    /// Text being typed into the selected cell (shown in the formula bar and in the cell).
    var draft = ""
    var dirty = false

    @ObservationIgnored private var loaded = false
    /// Evaluated cells, kept until the sheet changes: typing or moving the selection redraws the grid, and
    /// formulas over ranges (=SUMA(B2:B60)) would otherwise be worked out again, cell by cell, every time.
    @ObservationIgnored private var values: [Sheet.Address: Sheet.Value] = [:]

    func value(_ a: Sheet.Address) -> Sheet.Value {
        if let v = values[a] { return v }
        let v = sheet.value(a)
        values[a] = v
        return v
    }
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(windowID: UUID) { self.windowID = windowID }

    func load(document: String?, files: [URL]) {
        guard !loaded else { return }
        loaded = true
        guard let doc = document, doc.hasPrefix("file:") else { return }
        let name = String(doc.dropFirst(5))
        url = files.first { $0.lastPathComponent == name }
        if let url, let text = try? String(contentsOf: url, encoding: .utf8) { sheet = Sheet.fromCSV(text) }
    }

    func select(_ a: Sheet.Address) {
        withAnimation(.snappy(duration: 0.15)) { selected = a }
    }

    func move(dx: Int, dy: Int) { select(selected.moved(dx: dx, dy: dy)) }

    /// Starts typing into the selected cell; `replacing` begins from scratch (like typing over a cell).
    func beginEditing(with text: String? = nil) {
        draft = text ?? sheet[selected]
        Desk.shared.focus = .sheetCell(windowID)
    }

    func commit(thenMove dx: Int = 0, _ dy: Int = 1) {
        if sheet[selected] != draft {
            sheet[selected] = draft
            changed()
        }
        draft = ""
        Desk.shared.focus = nil
        move(dx: dx, dy: dy)
    }

    func clearSelected() {
        guard !sheet[selected].isEmpty else { return }
        sheet[selected] = ""
        changed()
    }

    func autoSum() {
        guard let formula = sheet.autoSum(at: selected) else {
            Desk.shared.notify(.sheet, "Nada que sumar", "Pon números encima de la celda y vuelve a pulsar Σ.")
            return
        }
        sheet[selected] = formula
        changed()
    }

    func changed() {
        dirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        let desk = Desk.shared
        if url == nil {
            guard !sheet.cells.isEmpty else { return }
            let name = DocumentNames.untitled(existing: Set(desk.services.files.map(\.lastPathComponent)), ext: "csv")
            url = desk.services.filesFolder.appendingPathComponent(name)
            desk.wm.rename(windowID, to: name)
            desk.wm.setDocument(windowID, "file:\(name)")
        }
        guard let url else { return }
        try? sheet.csv().write(to: url, atomically: true, encoding: .utf8)
        dirty = false
        desk.services.loadFiles()
    }
}

struct SheetWindow: View {
    let window: DesktopWindow
    @Environment(\.colorScheme) private var scheme

    static let headerWidth: CGFloat = 40
    static let rowHeight: CGFloat = 26

    var body: some View {
        let desk = Desk.shared
        let m = desk.sheetModel(for: window.id)
        let editing = desk.focus == .sheetCell(window.id)
        VStack(spacing: 0) {
            // Formula bar: cell name, fx and the cell's contents (what you type goes here).
            HStack(spacing: 8) {
                Text(m.selected.name)
                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                    .frame(width: 46, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.08)))
                Image(systemName: "function").font(.system(size: 13, weight: .semibold)).foregroundStyle(AppID.sheet.tint)
                HStack(spacing: 0) {
                    let content = editing ? m.draft : m.sheet[m.selected]
                    Text(content.isEmpty && !editing ? "Escribe un número, un texto o una fórmula: =SUMA(B2:B5)" : content)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(content.isEmpty && !editing ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.head)
                    if editing { Caret(height: 15) }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(editing ? 0.1 : 0.05)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(editing ? AppID.sheet.tint.opacity(0.7) : .clear, lineWidth: 1.2))
                .contentShape(Rectangle())
                .onDeskClick("sheet.formula") { if !editing { m.beginEditing() } }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sheet.formula")
                DeskButton(id: "sheet.sum", symbol: "sum", title: "Suma") { m.autoSum() }
                DeskButton(id: "sheet.clear", symbol: "delete.left") { m.clearSelected() }
                DeskButton(id: "sheet.new", symbol: "plus.rectangle.on.rectangle") { _ = desk.open(.sheet) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            GeometryReader { geo in
                let cellWidth = max(68, (geo.size.width - Self.headerWidth) / CGFloat(Sheet.columns))
                // Anchored to the left: in a narrow window the first columns and the row numbers stay
                // visible and the last columns are the ones that run off (as in any spreadsheet).
                VStack(alignment: .leading, spacing: 0) {
                    columnHeader(m, cellWidth: cellWidth)
                    DeskScroll(id: "sheet.grid") {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(0..<Sheet.rows, id: \.self) { r in
                                row(r, m, cellWidth: cellWidth, editing: editing)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
            }
            .background(scheme == .dark ? Color(hex32: 0x1C1C1E) : .white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 10)

            HStack(spacing: 12) {
                summary(m)
                Spacer()
                Label(m.url == nil ? "Sin guardar" : m.dirty ? "Guardando…" : "Guardado en Archivos",
                      systemImage: m.url == nil ? "doc" : m.dirty ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill")
                    .foregroundStyle(m.url == nil ? Color.secondary : m.dirty ? Color.orange : Color.green)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .onAppear { m.load(document: window.document, files: desk.services.files) }
    }

    private func columnHeader(_ m: SheetModel, cellWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: Self.headerWidth, height: 24)
            ForEach(0..<Sheet.columns, id: \.self) { c in
                Text(Sheet.columnName(c))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(c == m.selected.column ? AppID.sheet.tint : .secondary)
                    .frame(width: cellWidth, height: 24)
                    .background(c == m.selected.column ? AppID.sheet.tint.opacity(0.14) : Color.primary.opacity(0.04))
                    .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 0.5) }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5) }
    }

    private func row(_ r: Int, _ m: SheetModel, cellWidth: CGFloat, editing: Bool) -> some View {
        HStack(spacing: 0) {
            Text("\(r + 1)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(r == m.selected.row ? AppID.sheet.tint : .secondary)
                .frame(width: Self.headerWidth, height: Self.rowHeight)
                .background(r == m.selected.row ? AppID.sheet.tint.opacity(0.14) : Color.primary.opacity(0.04))
            ForEach(0..<Sheet.columns, id: \.self) { c in
                let a = Sheet.Address(column: c, row: r)
                let value = m.value(a)
                let isEditing = editing && a == m.selected
                SheetCell(text: isEditing ? m.draft : Sheet.text(for: value),
                          numeric: value.isNumber, error: value.isError,
                          header: r == 0 && !m.sheet[a].isEmpty,
                          selected: a == m.selected, editing: isEditing, width: cellWidth)
                    .accessibilityIdentifier("sheet.cell.\(a.name)")
            }
        }
        // One clickable area per row (the column comes from where you click): ten times fewer things
        // for the pointer to track while scrolling.
        .contentShape(Rectangle())
        .hit("sheet.row.\(r)", click: { p in
            guard let a = cell(at: p, row: r, cellWidth: cellWidth) else { return }
            if editing { m.commit(thenMove: 0, 0) }
            m.select(a)
        }, doubleClick: { p in
            guard let a = cell(at: p, row: r, cellWidth: cellWidth) else { return }
            m.select(a)
            m.beginEditing()
        })
    }

    private func cell(at p: CGPoint, row r: Int, cellWidth: CGFloat) -> Sheet.Address? {
        let c = Int(((p.x - Self.headerWidth) / cellWidth).rounded(.down))
        guard c >= 0, c < Sheet.columns else { return nil }
        return Sheet.Address(column: c, row: r)
    }

    /// Sum and average of the selected column, like the status bar of a spreadsheet.
    private func summary(_ m: SheetModel) -> some View {
        let col = m.selected.column
        let values = (0..<Sheet.rows).compactMap { r -> Double? in
            if case .number(let n) = m.value(Sheet.Address(column: col, row: r)) { return n }
            return nil
        }
        return HStack(spacing: 12) {
            Text("Columna \(Sheet.columnName(col))")
            if !values.isEmpty {
                Text("Suma: \(Sheet.format(values.reduce(0, +)))")
                Text("Promedio: \(Sheet.format(values.reduce(0, +) / Double(values.count)))")
                Text("Recuento: \(values.count)")
            }
        }
    }
}

private struct SheetCell: View {
    let text: String
    let numeric: Bool
    let error: Bool
    let header: Bool
    let selected: Bool
    let editing: Bool
    let width: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            if numeric && !editing { Spacer(minLength: 0) }
            Text(text)
                .font(.system(size: 12, weight: header ? .semibold : .regular, design: editing ? .monospaced : .default))
                .foregroundStyle(error ? Color.red : Color.primary)
                .lineLimit(1)
            if editing { Caret(height: 14) }
            if !numeric || editing { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 6)
        .frame(width: width, height: SheetWindow.rowHeight)
        .background(selected ? AppID.sheet.tint.opacity(0.08) : .clear)
        .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 0.5) }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 2).strokeBorder(AppID.sheet.tint, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
    }
}
