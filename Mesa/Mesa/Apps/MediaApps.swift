import AVKit
import Photos
import PDFKit
import SwiftUI

// MARK: - Files

@Observable
@MainActor
final class FilesWindowModel {
    var selected: URL?
    var preview: URL?
    var grid = true
}

struct FilesWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { FilesWindowModel() }
        let folderID = window.document.flatMap { $0.hasPrefix("folder:") ? UUID(uuidString: String($0.dropFirst(7))) : nil }
        HStack(spacing: 0) {
            DeskSidebar(width: 180) {
                SidebarHeader(title: "Favoritos")
                DeskRow(id: "files.side.mesa", selected: folderID == nil, tint: AppID.files.tint, action: { desk.wm.setDocument(window.id, nil); desk.wm.rename(window.id, to: "Escritorio") }) {
                    Label("Escritorio", systemImage: "menubar.dock.rectangle").font(.system(size: 13))
                }
                ForEach(desk.items.filter { $0.kind == .folder && !$0.trashed }) { f in
                    DeskRow(id: "files.side.\(f.id.uuidString)", selected: folderID == f.id, tint: AppID.files.tint, action: {
                        desk.wm.setDocument(window.id, "folder:\(f.id.uuidString)")
                        desk.wm.rename(window.id, to: f.name)
                    }) {
                        Label(f.name, systemImage: "folder").font(.system(size: 13)).lineLimit(1)
                    }
                }
                SidebarHeader(title: "Ubicaciones")
                DeskRow(id: "files.side.iphone", action: {
                    desk.services.requestPicker(.files)
                    desk.notify(.files, "Elige archivos en el iPhone", "Se abrirá el selector en la pantalla del móvil.")
                }) {
                    Label("iPhone", systemImage: "iphone").font(.system(size: 13))
                }
                DeskRow(id: "files.side.trash", action: { desk.activateOrOpen(.trash) }) {
                    Label("Papelera", systemImage: "trash").font(.system(size: 13))
                }
            }
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    DeskButton(id: "files.back", symbol: "chevron.left", enabled: folderID != nil) {
                        desk.wm.setDocument(window.id, nil)
                        desk.wm.rename(window.id, to: "Escritorio")
                    }
                    Spacer()
                    DeskSegmented(id: "files.view", options: [(true, "Iconos"), (false, "Lista")], selection: m.grid) { m.grid = $0 }.frame(width: 140)
                    if folderID == nil {
                        DeskButton(id: "files.import", symbol: "iphone.and.arrow.forward", title: "Abrir desde el iPhone", tint: AppID.files.tint, prominent: true) {
                            desk.services.requestPicker(.files)
                            desk.notify(.files, "Elige archivos en el iPhone", "Se abrirá el selector en la pantalla del móvil.")
                        }
                    }
                }
                .padding(10)
                if let id = folderID {
                    folderContents(id)
                } else {
                    fileList(m)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .belowToolbar()
            if let preview = m.preview {
                FilePreview(url: preview) { m.preview = nil }
                    .frame(width: 320)
                    .belowToolbar()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: m.preview)
        .onAppear {
            if let doc = window.document, doc.hasPrefix("file:") {
                let name = String(doc.dropFirst(5))
                m.preview = desk.services.files.first { $0.lastPathComponent == name }
            }
        }
    }

    @ViewBuilder
    private func fileList(_ m: FilesWindowModel) -> some View {
        let desk = Desk.shared
        let files = desk.services.files
        if files.isEmpty {
            DeskEmpty(symbol: "folder", title: "Carpeta vacía", message: "Pulsa «Abrir desde el iPhone» para traer documentos, fotos o vídeos.")
        } else {
            DeskScroll(id: "files.list") {
                if m.grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 14) {
                        ForEach(files, id: \.self) { url in
                            fileTile(url, m)
                        }
                    }
                    .padding(12)
                } else {
                    VStack(spacing: 1) {
                        ForEach(files, id: \.self) { url in
                            DeskRow(id: "file.\(url.lastPathComponent)", selected: m.selected == url, tint: AppID.files.tint, action: { m.selected = url },
                                    doubleAction: { open(url, m) }, menu: { fileMenu(url, m) }) {
                                HStack {
                                    Image(systemName: FileKind(name: url.lastPathComponent).symbol).foregroundStyle(AppID.files.tint).frame(width: 20)
                                    Text(DeskSettings.displayName(url.lastPathComponent, showExtension: desk.settings.showFileExtensions)).font(.system(size: 13)).lineLimit(1)
                                    Spacer()
                                    Text(FileKind(name: url.lastPathComponent).title).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
                                    Text(DeskServices.size(of: url)).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 70, alignment: .trailing)
                                }
                            }
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    private func fileTile(_ url: URL, _ m: FilesWindowModel) -> some View {
        let kind = FileKind(name: url.lastPathComponent)
        let selected = m.selected == url
        return VStack(spacing: 6) {
            ZStack {
                if kind == .image {
                    FileImage(url: url, maxPixel: 200, fill: true).frame(width: 76, height: 60).clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    DocumentIcon(name: url.lastPathComponent, size: 58)
                }
            }
            .frame(width: 84, height: 66)
            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Color.accentColor.opacity(0.22) : .clear))
            Text(DeskSettings.displayName(url.lastPathComponent, showExtension: Desk.shared.settings.showFileExtensions))
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
                .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Color.accentColor : .clear))
                .foregroundStyle(selected ? .white : .primary)
        }
        .frame(width: 104)
        .contentShape(Rectangle())
        .hit("file.\(url.lastPathComponent)", click: { _ in m.selected = url }, doubleClick: { _ in open(url, m) }, rightClick: { fileMenu(url, m) }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("file.\(url.lastPathComponent)")
    }

    /// Double-click opens the file in its app (like Finder); the space bar shows the quick look panel.
    private func open(_ url: URL, _ m: FilesWindowModel) {
        if FileKind(name: url.lastPathComponent) == .other {
            m.preview = url
        } else {
            Desk.shared.openFile(named: url.lastPathComponent)
        }
    }

    private func fileMenu(_ url: URL, _ m: FilesWindowModel) -> [MenuEntry] {
        let desk = Desk.shared
        return [
            MenuEntry(title: "Abrir", symbol: "arrow.up.forward.app") { open(url, m) },
            MenuEntry(title: "Vista rápida", symbol: "eye", shortcut: "Espacio") { m.selected = url; m.preview = url },
            MenuEntry(title: "Poner en el escritorio", symbol: "menubar.dock.rectangle") {
                let spot = IconGrid.snap(DPoint(x: desk.size.width - 60, y: 80), in: desk.iconArea, taken: desk.items.map(\.position))
                desk.items.append(DesktopItem(name: url.lastPathComponent, kind: .file(url.lastPathComponent), position: spot))
            },
            .divider,
            MenuEntry(title: "Borrar", symbol: "trash", destructive: true) {
                if m.preview == url { m.preview = nil }
                desk.services.deleteFile(url)
            },
        ]
    }

    @ViewBuilder
    private func folderContents(_ id: UUID) -> some View {
        let desk = Desk.shared
        let children = desk.items.filter { $0.parent == id && !$0.trashed }
        if children.isEmpty {
            DeskEmpty(symbol: "folder", title: "Carpeta vacía", message: "Arrastra iconos del escritorio encima de la carpeta para guardarlos aquí.")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 14) {
                ForEach(children) { item in
                    VStack(spacing: 6) {
                        Image(systemName: item.symbol).font(.system(size: 36)).foregroundStyle(AppID.files.gradient).frame(height: 50)
                        Text(item.name).font(.system(size: 11, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .frame(width: 104)
                    .contentShape(Rectangle())
                    .hit("folder.item.\(item.id.uuidString)", doubleClick: { _ in desk.openItem(item) }, rightClick: {
                        [MenuEntry(title: "Sacar al escritorio", symbol: "arrow.up.right.square") {
                            guard let i = desk.items.firstIndex(where: { $0.id == item.id }) else { return }
                            desk.items[i].parent = nil
                            desk.items[i].position = IconGrid.snap(DPoint(x: desk.size.width / 2, y: desk.size.height / 2), in: desk.iconArea, taken: desk.items.map(\.position))
                        }, MenuEntry(title: "Mover a la papelera", symbol: "trash", destructive: true) { desk.trash([item.id]) }]
                    }, hover: true)
                }
            }
            .padding(12)
            Spacer()
        }
    }
}

/// Quick Look panel: images, PDFs, text, video.
struct FilePreview: View {
    let url: URL
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(url.lastPathComponent).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Spacer()
                DeskButton(id: "preview.close", symbol: "xmark", action: close)
            }
            Group {
                switch FileKind(name: url.lastPathComponent) {
                case .image:
                    FileImage(url: url, maxPixel: 900).clipShape(RoundedRectangle(cornerRadius: 8))
                case .pdf:
                    PDFViewer(url: url).clipShape(RoundedRectangle(cornerRadius: 8)).allowsHitTesting(false)
                case .text:
                    DeskScroll(id: "preview.text") {
                        FileText(url: url, fallback: "No se puede leer el texto.")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.disabled)
                    }
                case .video, .audio:
                    DeskButton(id: "preview.play", symbol: "play.fill", title: "Reproducir", prominent: true) {
                        Desk.shared.services.playVideo(url)
                        Desk.shared.activateOrOpen(.video)
                    }
                case .other:
                    DeskEmpty(symbol: "doc", title: "Sin vista previa")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("\(FileKind(name: url.lastPathComponent).title) · \(DeskServices.size(of: url))").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color.primary.opacity(0.04))
        .overlay(alignment: .leading) { Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 0.5) }
    }
}

struct PDFViewer: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .clear
        v.document = PDFDocument(url: url)
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != url { v.document = PDFDocument(url: url) }
    }
}

// MARK: - Trash

struct TrashWindow: View {
    var body: some View {
        let desk = Desk.shared
        let trashed = desk.items.filter(\.trashed)
        VStack(spacing: 0) {
            HStack {
                Text("\(trashed.count) elemento(s)").font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer()
                DeskButton(id: "trash.empty", title: "Vaciar", tint: .red, enabled: !trashed.isEmpty) { desk.emptyTrash() }
            }
            .padding(10)
            if trashed.isEmpty {
                DeskEmpty(symbol: "trash", title: "La papelera está vacía", message: "Arrastra iconos del escritorio al cubo del Dock.")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 14) {
                    ForEach(trashed) { item in
                        VStack(spacing: 6) {
                            Image(systemName: item.symbol).font(.system(size: 34)).foregroundStyle(.secondary).frame(height: 48)
                            Text(item.name).font(.system(size: 11)).lineLimit(2)
                        }
                        .frame(width: 100)
                        .contentShape(Rectangle())
                        .hit("trash.item.\(item.id.uuidString)", doubleClick: { _ in desk.restore(item.id) }, rightClick: {
                            [MenuEntry(title: "Devolver al escritorio", symbol: "arrow.uturn.backward") { withAnimation(.spring) { desk.restore(item.id) } },
                             MenuEntry(title: "Borrar para siempre", symbol: "xmark", destructive: true) { desk.items.removeAll { $0.id == item.id } }]
                        }, hover: true)
                    }
                }
                .padding(12)
                Spacer()
            }
        }
    }
}

// MARK: - Photos

@Observable
@MainActor
final class PhotosWindowModel {
    var index: Int?
    var slideshow = false
    var count = 0

    func step(_ d: Int) {
        guard let i = index, count > 0 else { return }
        withAnimation(.smooth) { index = (i + d + count) % count }
    }
}

struct PhotosWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { PhotosWindowModel() }
        let s = desk.services
        let useSamples = s.photoAssets.isEmpty
        let count = useSamples ? SamplePhoto.all.count : s.photoAssets.count
        Group {
            if let i = m.index {
                ZStack {
                    Color.black
                    Group {
                        if useSamples { SamplePhoto.all[i % SamplePhoto.all.count].view } else { AssetImage(asset: s.photoAssets[i], size: CGSize(width: 1600, height: 1600), fill: false) }
                    }
                    .id(i)
                    .transition(.opacity)
                    HStack {
                        DeskButton(id: "photos.prev", symbol: "chevron.left") { m.step(-1) }
                        Spacer()
                        DeskButton(id: "photos.next", symbol: "chevron.right") { m.step(1) }
                    }
                    .padding(14)
                    VStack {
                        HStack {
                            DeskButton(id: "photos.back", symbol: "square.grid.2x2", title: "Todas") { withAnimation(.smooth) { m.index = nil; m.slideshow = false } }
                            Spacer()
                            Text("\(i + 1) de \(count)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5).deskGlassCapsule()
                            Spacer()
                            DeskButton(id: "photos.slideshow", symbol: m.slideshow ? "pause.fill" : "play.fill", title: "Presentación") { m.slideshow.toggle() }
                        }
                        Spacer()
                    }
                    .padding(12)
                }
                .environment(\.colorScheme, .dark)
                .task(id: m.slideshow) {
                    while m.slideshow, !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(3))
                        if m.slideshow { m.step(1) }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(useSamples ? "Fotos de ejemplo" : "Biblioteca").font(.system(size: 15, weight: .bold))
                        Text("\(count)").font(.system(size: 13)).foregroundStyle(.secondary)
                        Spacer()
                        if useSamples && !LaunchOptions.isUITesting {
                            DeskButton(id: "photos.access", symbol: "photo.badge.plus", title: "Ver mis fotos", tint: AppID.photos.tint, prominent: true) {
                                Task { await s.requestPhotos() }
                            }
                        }
                        DeskButton(id: "photos.play", symbol: "play.fill", title: "Presentación") { m.index = 0; m.slideshow = true }
                    }
                    .padding(10)
                    DeskScroll(id: "photos.grid") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 3)], spacing: 3) {
                            ForEach(0..<count, id: \.self) { i in
                                Group {
                                    if useSamples { SamplePhoto.all[i].view } else { AssetImage(asset: s.photoAssets[i], size: CGSize(width: 300, height: 300), fill: true) }
                                }
                                .frame(height: 120)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .contentShape(Rectangle())
                                .hit("photo.\(i)", click: { _ in withAnimation(.spring(duration: 0.4)) { m.index = i } }, hover: true)
                                .accessibilityIdentifier("photo.\(i)")
                            }
                        }
                    }
                }
            }
        }
        .onAppear { m.count = count }
        .onChange(of: count) { _, c in m.count = c }
    }
}

/// Generated scenery so the Photos app looks alive without permission (and in screenshots).
struct SamplePhoto {
    let colors: [Color]
    let symbol: String

    var view: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            Image(systemName: symbol).font(.system(size: 60, weight: .light)).foregroundStyle(.white.opacity(0.75))
        }
    }

    static let all: [SamplePhoto] = [
        SamplePhoto(colors: [.orange, .pink, .purple], symbol: "sun.horizon.fill"),
        SamplePhoto(colors: [.cyan, .blue], symbol: "water.waves"),
        SamplePhoto(colors: [.green, .teal], symbol: "leaf.fill"),
        SamplePhoto(colors: [.indigo, .black], symbol: "moon.stars.fill"),
        SamplePhoto(colors: [.yellow, .orange], symbol: "sun.max.fill"),
        SamplePhoto(colors: [.mint, .blue], symbol: "mountain.2.fill"),
        SamplePhoto(colors: [.pink, .red], symbol: "heart.fill"),
        SamplePhoto(colors: [.gray, .blue], symbol: "cloud.rain.fill"),
        SamplePhoto(colors: [.purple, .indigo], symbol: "sparkles"),
        SamplePhoto(colors: [.brown, .orange], symbol: "cup.and.saucer.fill"),
        SamplePhoto(colors: [.teal, .green], symbol: "tree.fill"),
        SamplePhoto(colors: [.red, .orange], symbol: "flame.fill"),
    ]
}

/// Thumbnail or full image of a library photo.
struct AssetImage: View {
    let asset: PHAsset
    let size: CGSize
    let fill: Bool
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                if fill { Image(uiImage: image).resizable().scaledToFill() } else { Image(uiImage: image).resizable().scaledToFit() }
            } else {
                Color.primary.opacity(0.06)
            }
        }
        .task(id: asset.localIdentifier) {
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = true
            let id = asset.localIdentifier
            for await img in Self.images(for: asset, size: size, options: options) {
                guard asset.localIdentifier == id else { return }
                image = img
            }
        }
    }

    private static func images(for asset: PHAsset, size: CGSize, options: PHImageRequestOptions) -> AsyncStream<UIImage> {
        AsyncStream { continuation in
            let request = PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: options) { img, info in
                if let img { continuation.yield(img) }
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !degraded { continuation.finish() }
            }
            // A photo scrolled away (or a closed window) stops loading instead of finishing in the background.
            continuation.onTermination = { _ in PHImageManager.default().cancelImageRequest(request) }
        }
    }
}

// MARK: - Video

struct VideoWindow: View {
    var body: some View {
        let s = Desk.shared.services
        ZStack {
            Color.black
            if let player = s.videoPlayer, s.videoURL != nil {
                VideoPlayer(player: player)
                    .allowsHitTesting(false)
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        DeskButton(id: "video.back", symbol: "gobackward.10") { s.seekVideo(by: -10) }
                        DeskButton(id: "video.play", symbol: "playpause.fill") { s.togglePlayback() }
                        DeskButton(id: "video.fwd", symbol: "goforward.10") { s.seekVideo(by: 10) }
                        Text(s.videoURL?.lastPathComponent ?? "").font(.system(size: 12)).foregroundStyle(.white).lineLimit(1)
                    }
                    .padding(8)
                    .deskGlassCapsule()
                    .padding(14)
                }
            } else {
                DeskEmpty(symbol: "play.rectangle", title: "Ningún vídeo", message: "Abre un vídeo desde Archivos («Abrir desde el iPhone») y se verá aquí en grande. Controla la reproducción desde la pestaña Mando del iPhone.")
                    .environment(\.colorScheme, .dark)
            }
        }
    }
}

// MARK: - Music

struct MusicWindow: View {
    var body: some View {
        let s = Desk.shared.services
        HStack(spacing: 24) {
            Group {
                if let art = s.artwork {
                    Image(uiImage: art).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [AppID.music.tint, .purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Image(systemName: "music.note").font(.system(size: 64, weight: .bold)).foregroundStyle(.white.opacity(0.9)))
                }
            }
            .frame(width: 200, height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .shadow(color: AppID.music.tint.opacity(0.5), radius: 20, y: 10)
            .scaleEffect(s.isPlaying ? 1 : 0.92)
            .animation(.spring(duration: 0.5, bounce: 0.3), value: s.isPlaying)
            VStack(alignment: .leading, spacing: 12) {
                Text(s.nowPlayingTitle).font(.system(size: 22, weight: .bold)).lineLimit(2)
                Text(s.nowPlayingArtist).font(.system(size: 15)).foregroundStyle(.secondary)
                Visualizer(playing: s.isPlaying).frame(height: 46)
                HStack(spacing: 12) {
                    DeskButton(id: "music.prev", symbol: "backward.fill") { s.previousTrack() }
                    DeskButton(id: "music.play", symbol: s.isPlaying ? "pause.fill" : "play.fill", tint: AppID.music.tint, prominent: true) { s.togglePlayback() }
                    DeskButton(id: "music.next", symbol: "forward.fill") { s.nextTrack() }
                }
                Text("Controla la música del iPhone. Elige qué suena en la app Música.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bars that dance while music plays (decorative: iOS does not share the real audio levels).
/// Drawn in one Canvas (24 bars, one gradient) instead of 24 separate views: much cheaper at 120 Hz.
struct Visualizer: View {
    let playing: Bool

    var body: some View {
        // Decorative only: at 30 Hz while saving energy (or when the iPhone is hot).
        TimelineView(.animation(minimumInterval: Desk.shared.savesPower ? 1.0 / 30 : nil, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                let count = 24, gap: CGFloat = 3
                let w = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
                var bars = Path()
                for i in 0..<count {
                    let v = playing ? 0.25 + 0.75 * abs(sin(t * (1.3 + Double(i % 5) * 0.37) + Double(i))) : 0.12
                    let h = size.height * v
                    bars.addRoundedRect(in: CGRect(x: CGFloat(i) * (w + gap), y: size.height - h, width: w, height: h),
                                        cornerSize: CGSize(width: w / 2, height: w / 2))
                }
                g.fill(bars, with: .linearGradient(Gradient(colors: [AppID.music.tint, .purple]),
                                                   startPoint: CGPoint(x: 0, y: size.height), endPoint: .zero))
            }
            .frame(width: 24 * 5 + 23 * 3, height: 46)
        }
    }
}
