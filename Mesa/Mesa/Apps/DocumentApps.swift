import PDFKit
import SwiftUI

// MARK: - Editor de texto

/// One text document per window: loads a file from Archivos (or starts untitled) and saves itself a
/// moment after you stop typing.
@Observable
@MainActor
final class TextDocModel {
    let windowID: UUID
    var url: URL?
    var text = ""
    var fontSize: Double = 16
    var monospaced = false
    var dirty = false
    var lastSaved: Date?

    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(windowID: UUID) { self.windowID = windowID }

    func load(document: String?, files: [URL]) {
        guard !loaded else { return }
        loaded = true
        guard let doc = document, doc.hasPrefix("file:") else { return }
        let name = String(doc.dropFirst(5))
        url = files.first { $0.lastPathComponent == name }
        if let url { text = (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
    }

    /// Called after every keystroke: saves 0,7 s after the last one.
    func changed() {
        dirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        let desk = Desk.shared
        if url == nil {
            guard !text.isEmpty else { return }
            let name = DocumentNames.untitled(existing: Set(desk.services.files.map(\.lastPathComponent)))
            url = desk.services.filesFolder.appendingPathComponent(name)
            desk.wm.rename(windowID, to: name)
            desk.wm.setDocument(windowID, "file:\(name)")
        }
        guard let url else { return }
        try? text.write(to: url, atomically: true, encoding: .utf8)
        dirty = false
        lastSaved = Date()
        desk.services.loadFiles()
    }

    func bigger() { withAnimation(.snappy) { fontSize = min(40, fontSize + 2) } }
    func smaller() { withAnimation(.snappy) { fontSize = max(10, fontSize - 2) } }
}

struct TextEditWindow: View {
    let window: DesktopWindow
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let desk = Desk.shared
        let m = desk.textDocModel(for: window.id)
        let typing = desk.focus == .textDoc(window.id)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                DeskButton(id: "textedit.new", symbol: "square.and.pencil") { _ = desk.open(.textEdit) }
                Divider().frame(height: 18).padding(.horizontal, 2)
                DeskButton(id: "textedit.smaller", symbol: "textformat.size.smaller") { m.smaller() }
                Text("\(Int(m.fontSize)) pt")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .frame(width: 40)
                DeskButton(id: "textedit.bigger", symbol: "textformat.size.larger") { m.bigger() }
                DeskButton(id: "textedit.mono", symbol: "chevron.left.forwardslash.chevron.right", tint: m.monospaced ? .accentColor : nil) {
                    withAnimation(.smooth) { m.monospaced.toggle() }
                }
                Spacer(minLength: 8)
                SaveBadge(url: m.url, dirty: m.dirty)
                DeskButton(id: "textedit.files", symbol: "folder") { desk.activateOrOpen(.files) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            // The page: a sheet of paper floating on the window, like a word processor.
            DeskScroll(id: "textedit.scroll") {
                DeskField(id: "textedit.body", text: m.text, placeholder: "Haz clic aquí y escribe con el teclado del iPhone.",
                          target: .textDoc(window.id),
                          font: .system(size: m.fontSize, design: m.monospaced ? .monospaced : .default),
                          multiline: true)
                    .lineSpacing(m.fontSize * 0.3)
                    .padding(.horizontal, 34)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(scheme == .dark ? Color(hex32: 0x2A2A2D) : .white)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.1), radius: 8, y: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(typing ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: typing ? 1.5 : 0.5)
            )
            .animation(.smooth(duration: 0.25), value: typing)
            .padding(.horizontal, 12)

            HStack(spacing: 10) {
                Text(TextStats.summary(m.text))
                Text("·")
                Text("\(TextStats.lines(m.text)) líneas")
                Spacer()
                Label(typing ? "Escribiendo desde el iPhone" : "Haz clic en la hoja para escribir",
                      systemImage: typing ? "keyboard.fill" : "cursorarrow.click")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .contentTransition(.numericText())
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .onAppear { m.load(document: window.document, files: desk.services.files) }
    }
}

private struct SaveBadge: View {
    let url: URL?
    let dirty: Bool

    var body: some View {
        let (text, symbol, color): (String, String, Color) =
            url == nil ? ("Sin guardar", "doc", .secondary)
            : dirty ? ("Guardando…", "arrow.triangle.2.circlepath", .orange)
            : ("Guardado en Archivos", "checkmark.circle.fill", .green)
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.12)))
            .contentTransition(.symbolEffect(.replace))
            .animation(.smooth, value: dirty)
            .animation(.smooth, value: url)
    }
}

// MARK: - Vista previa

/// Photo and PDF viewer: zoom, pan, rotate, flip through the folder and use a photo as wallpaper.
@Observable
@MainActor
final class ViewerModel {
    let windowID: UUID
    var url: URL?
    var zoom: Double = 1
    var rotation: Double = 0
    var offset: CGSize = .zero
    var pageCount = 0

    @ObservationIgnored private var loaded = false
    @ObservationIgnored private(set) var pdf: PDFDocument?

    init(windowID: UUID) { self.windowID = windowID }

    func load(document: String?, files: [URL]) {
        guard !loaded else { return }
        loaded = true
        if let doc = document, doc.hasPrefix("file:") {
            let name = String(doc.dropFirst(5))
            if let found = files.first(where: { $0.lastPathComponent == name }) { show(found) }
        }
    }

    func show(_ new: URL) {
        url = new
        zoom = 1
        rotation = 0
        offset = .zero
        if FileKind(name: new.lastPathComponent) == .pdf {
            pdf = PDFDocument(url: new)
            pageCount = pdf?.pageCount ?? 0
        } else {
            pdf = nil
            pageCount = 0
        }
        let desk = Desk.shared
        desk.wm.rename(windowID, to: new.lastPathComponent)
        desk.wm.setDocument(windowID, "file:\(new.lastPathComponent)")
    }

    static func viewable(_ files: [URL]) -> [URL] {
        files.filter { [.image, .pdf].contains(FileKind(name: $0.lastPathComponent)) }
    }

    func step(_ by: Int) {
        guard let next = Cycle.step(Self.viewable(Desk.shared.services.files), from: url, by: by), next != url else { return }
        withAnimation(.smooth(duration: 0.3)) { show(next) }
    }

    func zoomIn() { withAnimation(.spring(duration: 0.3)) { zoom = ViewerZoom.zoomIn(zoom) } }
    func zoomOut() {
        withAnimation(.spring(duration: 0.3)) {
            zoom = ViewerZoom.zoomOut(zoom)
            if zoom <= 1 { offset = .zero }
        }
    }
    func actualSize() { withAnimation(.spring(duration: 0.3)) { zoom = 1; offset = .zero } }
    func rotate() { withAnimation(.spring(duration: 0.4)) { rotation -= 90 } }
}

struct PreviewWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.viewerModel(for: window.id)
        let viewable = ViewerModel.viewable(desk.services.files)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                DeskButton(id: "viewer.prev", symbol: "chevron.left", enabled: viewable.count > 1 && m.url != nil) { m.step(-1) }
                DeskButton(id: "viewer.next", symbol: "chevron.right", enabled: viewable.count > 1 && m.url != nil) { m.step(1) }
                Divider().frame(height: 18).padding(.horizontal, 2)
                DeskButton(id: "viewer.zoomOut", symbol: "minus.magnifyingglass", enabled: m.url != nil) { m.zoomOut() }
                Text(ViewerZoom.label(m.zoom))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .frame(width: 52)
                    .onDeskClick("viewer.actual") { m.actualSize() }
                DeskButton(id: "viewer.zoomIn", symbol: "plus.magnifyingglass", enabled: m.url != nil) { m.zoomIn() }
                DeskButton(id: "viewer.rotate", symbol: "rotate.left", enabled: m.url != nil && m.pdf == nil) { m.rotate() }
                Spacer(minLength: 8)
                if let url = m.url, m.pdf == nil {
                    DeskButton(id: "viewer.wallpaper", symbol: "photo.on.rectangle", title: "Usar como fondo") {
                        withAnimation(.smooth(duration: 0.8)) { desk.settings.wallpaperFile = url.lastPathComponent }
                        desk.notify(.preview, "Fondo de escritorio cambiado", url.lastPathComponent)
                    }
                } else if m.pdf != nil {
                    Text("\(m.pageCount) \(m.pageCount == 1 ? "página" : "páginas")").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Group {
                if let url = m.url {
                    if let pdf = m.pdf {
                        PDFPages(document: pdf, zoom: m.zoom)
                    } else {
                        ImageStage(url: url, model: m)
                    }
                } else {
                    ViewerPicker(files: viewable) { m.show($0) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.18))
        }
        .onAppear { m.load(document: window.document, files: desk.services.files) }
    }
}

/// The photo on a dark stage: scroll to zoom, drag to pan when zoomed, double-click to fit / zoom.
private struct ImageStage: View {
    let url: URL
    let model: ViewerModel

    var body: some View {
        GeometryReader { geo in
            FileImage(url: url, maxPixel: 2600)
                .padding(16)
                .rotationEffect(.degrees(model.rotation))
                .scaleEffect(model.zoom)
                .offset(model.offset)
                .frame(width: geo.size.width, height: geo.size.height)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .id(url)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
        }
        .clipped()
        .contentShape(Rectangle())
        .hit("viewer.stage", doubleClick: { _ in
            withAnimation(.spring(duration: 0.35)) {
                if model.zoom > 1 { model.zoom = 1; model.offset = .zero } else { model.zoom = 2 }
            }
        }, drag: { phase in
            if case .changed(_, let d) = phase, model.zoom > 1 {
                model.offset.width += d.width
                model.offset.height += d.height
            }
        }, scroll: { delta in
            model.zoom = ViewerZoom.scrolled(model.zoom, by: delta.height)
            if model.zoom <= 1 { model.offset = .zero }
        })
    }
}

/// PDF pages rendered as images (so the desktop pointer can scroll them).
private struct PDFPages: View {
    let document: PDFDocument
    let zoom: Double

    var body: some View {
        GeometryReader { geo in
            let width = max(200, (geo.size.width - 48) * min(zoom, 1.6))
            DeskScroll(id: "viewer.pdf") {
                LazyVStack(spacing: 16) {
                    ForEach(0..<document.pageCount, id: \.self) { i in
                        PDFPageImage(document: document, index: i, width: width)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct PDFPageImage: View {
    let document: PDFDocument
    let index: Int
    let width: CGFloat
    @State private var image: UIImage?

    var body: some View {
        let page = document.page(at: index)
        let bounds = page?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        let height = width * bounds.height / max(1, bounds.width)
        ZStack {
            Color.white
            if let image { Image(uiImage: image).resizable().scaledToFit() }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        .overlay(alignment: .bottom) {
            Text("\(index + 1)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).offset(y: 14)
        }
        .task(id: width) {
            // Render at the scale it is shown (sharp on 2× screens), then cache in state.
            let size = CGSize(width: width * 2, height: height * 2)
            image = page?.thumbnail(of: size, for: .mediaBox)
        }
    }
}

/// Empty viewer: the photos and PDFs in Archivos to pick from.
private struct ViewerPicker: View {
    let files: [URL]
    let pick: (URL) -> Void

    var body: some View {
        if files.isEmpty {
            VStack(spacing: 14) {
                DeskEmpty(symbol: "photo.on.rectangle.angled", title: "Nada que mostrar",
                          message: "Trae fotos o PDF del iPhone y ábrelos aquí con doble clic.")
                    .frame(height: 200)
                DeskButton(id: "viewer.import", symbol: "iphone", title: "Abrir desde el iPhone", prominent: true) {
                    Desk.shared.services.pickerRequested = true
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            DeskScroll(id: "viewer.picker") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Fotos y PDF de Archivos").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 14)], spacing: 14) {
                        ForEach(files, id: \.self) { url in
                            VStack(spacing: 6) {
                                Group {
                                    if FileKind(name: url.lastPathComponent) == .image {
                                        FileImage(url: url, maxPixel: 300, fill: true)
                                    } else {
                                        ZStack {
                                            Color.white
                                            Image(systemName: "doc.richtext.fill").font(.system(size: 34)).foregroundStyle(.red.gradient)
                                        }
                                    }
                                }
                                .frame(width: 130, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                                Text(url.lastPathComponent).font(.system(size: 11, weight: .medium)).lineLimit(1)
                            }
                            .contentShape(Rectangle())
                            .onDeskClick("viewer.pick.\(url.lastPathComponent)") { withAnimation(.smooth) { pick(url) } }
                        }
                    }
                }
                .padding(16)
            }
        }
    }
}
