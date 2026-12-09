import SwiftUI

@Observable
@MainActor
final class NotesWindowModel {
    var selected: UUID?
    var folder: String?
}

struct NotesWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.notesModel(for: window.id)
        let list = NoteOrder.sorted(desk.notes, query: desk.noteSearch, folder: m.folder)
        let current = desk.notes.first { $0.id == (m.selected ?? list.first?.id) }
        HStack(spacing: 0) {
            DeskSidebar(width: 190, tint: AppID.notes.tint) {
                SidebarHeader(title: "Carpetas")
                DeskRow(id: "notes.folder.all", selected: m.folder == nil, tint: AppID.notes.tint, action: { m.folder = nil }) {
                    Label("Todas", systemImage: "tray.full").font(.system(size: 13))
                }
                ForEach(NoteOrder.folders(desk.notes), id: \.self) { f in
                    DeskRow(id: "notes.folder.\(f)", selected: m.folder == f, tint: AppID.notes.tint, action: { m.folder = f }) {
                        HStack {
                            Label(f, systemImage: "folder").font(.system(size: 13))
                            Spacer()
                            Text("\(desk.notes.filter { $0.folder == f }.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    DeskSearchField(id: "notes.search", text: desk.noteSearch, placeholder: "Buscar", target: .noteSearch)
                    DeskButton(id: "notes.new", symbol: "square.and.pencil") {
                        let note = Note(body: "", folder: m.folder ?? "Notas")
                        desk.notes.insert(note, at: 0)
                        m.selected = note.id
                        desk.focus = .noteBody(note.id)
                    }
                }
                .padding(8)
                DeskScroll(id: "notes.list") {
                    VStack(spacing: 2) {
                        ForEach(list) { note in
                            DeskRow(id: "note.\(note.id.uuidString)", selected: note.id == current?.id, tint: AppID.notes.tint, action: {
                                m.selected = note.id
                            }, doubleAction: { desk.focus = .noteBody(note.id) }, menu: { menu(note, m) }) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        if note.pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.orange) }
                                        Text(note.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    }
                                    HStack(spacing: 6) {
                                        Text(note.modified.formatted(.dateTime.day().month(.abbreviated).locale(DeskDate.locale)))
                                        Text(note.preview).lineLimit(1)
                                    }
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                        if list.isEmpty {
                            Text(desk.noteSearch.isEmpty ? "Sin notas" : "Nada coincide").font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 20)
                        }
                    }
                    .padding(.horizontal, 6)
                }
            }
            .frame(width: 230)
            .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 0.5) }
            .belowToolbar()
            Group {
                if let note = current {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(note.modified.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(DeskDate.locale)).sentenceCased)
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                            Spacer()
                            DeskButton(id: "notes.pin", symbol: note.pinned ? "pin.slash" : "pin") { toggle(note.id) { $0.pinned.toggle() } }
                            DeskButton(id: "notes.delete", symbol: "trash", tint: .red) { delete(note.id, m) }
                        }
                        DeskScroll(id: "notes.body") {
                            DeskField(id: "notes.editor", text: note.body, placeholder: "Empieza a escribir…", target: .noteBody(note.id), font: .system(size: 16), multiline: true)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        HStack {
                            Text("\(note.body.split { $0 == " " || $0 == "\n" }.count) palabras · \(note.body.count) caracteres")
                            Spacer()
                            Text(desk.focus == .noteBody(note.id) ? "Escribiendo desde el iPhone" : "Haz clic en el texto para escribir")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                    .padding(16)
                } else {
                    DeskEmpty(symbol: "note.text", title: "Ninguna nota", message: "Crea una con el botón de arriba o con ⌘⇧N.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .belowToolbar()
        }
        .onAppear { if m.selected == nil { m.selected = list.first?.id } }
    }

    private func toggle(_ id: UUID, _ change: (inout Note) -> Void) {
        let desk = Desk.shared
        guard let i = desk.notes.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.snappy) { change(&desk.notes[i]) }
    }

    private func delete(_ id: UUID, _ m: NotesWindowModel) {
        let desk = Desk.shared
        withAnimation(.snappy) { desk.notes.removeAll { $0.id == id } }
        if desk.focus == .noteBody(id) { desk.focus = nil }
        m.selected = nil
    }

    private func menu(_ note: Note, _ m: NotesWindowModel) -> [MenuEntry] {
        let desk = Desk.shared
        var list: [MenuEntry] = [
            MenuEntry(title: note.pinned ? "Desfijar" : "Fijar arriba", symbol: "pin") { toggle(note.id) { $0.pinned.toggle() } },
            MenuEntry(title: "Copiar texto", symbol: "doc.on.doc") { UIPasteboard.general.string = note.body },
            MenuEntry(title: "Poner en el escritorio", symbol: "menubar.dock.rectangle") {
                let spot = IconGrid.snap(DPoint(x: desk.size.width - 60, y: 80), in: desk.iconArea, taken: desk.items.map(\.position))
                desk.items.append(DesktopItem(name: note.title, kind: .note(note.id), position: spot))
            },
            .divider,
        ]
        for f in ["Notas", "Personal", "Trabajo"] where f != note.folder {
            list.append(MenuEntry(title: "Mover a \(f)", symbol: "folder") { toggle(note.id) { $0.folder = f } })
        }
        list.append(.divider)
        list.append(MenuEntry(title: "Borrar", symbol: "trash", destructive: true) { delete(note.id, m) })
        return list
    }
}

// MARK: - Reminders

struct RemindersWindow: View {
    let window: DesktopWindow
    @State private var filter = ReminderFilter.all

    var body: some View {
        let desk = Desk.shared
        let items = filter.apply(desk.reminders)
        VStack(alignment: .leading, spacing: 10) {
            DeskSegmented(id: "reminders.filter", options: ReminderFilter.allCases.map { ($0, "\($0.title) \(count($0))") }, selection: filter) { f in
                withAnimation(.snappy) { filter = f }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").font(.system(size: 18)).foregroundStyle(AppID.reminders.tint)
                DeskField(id: "reminders.new", text: desk.reminderDraft, placeholder: "Nuevo recordatorio (Intro para añadir)", target: .reminderNew)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
            DeskScroll(id: "reminders.list") {
                VStack(spacing: 2) {
                    ForEach(items) { r in
                        ReminderRow(reminder: r)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    if items.isEmpty {
                        DeskEmpty(symbol: "checkmark.circle", title: filter == .done ? "Nada hecho todavía" : "Todo al día").padding(.top, 30)
                    }
                }
            }
        }
        .padding(14)
    }

    private func count(_ f: ReminderFilter) -> Int { f.apply(Desk.shared.reminders).count }
}

private struct ReminderRow: View {
    let reminder: Reminder

    var body: some View {
        let desk = Desk.shared
        HStack(spacing: 10) {
            Image(systemName: reminder.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18))
                .foregroundStyle(reminder.done ? AppID.reminders.tint : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .hit("reminder.check.\(reminder.id.uuidString)", click: { _ in update { $0.done.toggle() } }, hover: true)
            VStack(alignment: .leading, spacing: 1) {
                Text(reminder.title).font(.system(size: 14)).strikethrough(reminder.done).foregroundStyle(reminder.done ? .secondary : .primary)
                if let due = reminder.due {
                    Text(due.formatted(.dateTime.day().month().hour().minute().locale(DeskDate.locale))).font(.system(size: 11)).foregroundStyle(due < .now && !reminder.done ? .red : .secondary)
                }
            }
            Spacer()
            Image(systemName: reminder.flagged ? "flag.fill" : "flag")
                .font(.system(size: 13))
                .foregroundStyle(reminder.flagged ? .orange : .secondary.opacity(0.5))
                .hit("reminder.flag.\(reminder.id.uuidString)", click: { _ in update { $0.flagged.toggle() } }, hover: true)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .hit("reminder.\(reminder.id.uuidString)", rightClick: {
            [
                MenuEntry(title: "Para hoy", symbol: "calendar") { update { $0.due = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now) } },
                MenuEntry(title: "Para mañana", symbol: "sunrise") { update { $0.due = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))?.addingTimeInterval(9 * 3600) } },
                MenuEntry(title: "Quitar fecha", symbol: "calendar.badge.minus") { update { $0.due = nil } },
                .divider,
                MenuEntry(title: "Borrar", symbol: "trash", destructive: true) { withAnimation(.snappy) { desk.reminders.removeAll { $0.id == reminder.id } } },
            ]
        })
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reminder.\(reminder.title)")
    }

    private func update(_ change: (inout Reminder) -> Void) {
        let desk = Desk.shared
        guard let i = desk.reminders.firstIndex(where: { $0.id == reminder.id }) else { return }
        withAnimation(.snappy) { change(&desk.reminders[i]) }
    }
}
