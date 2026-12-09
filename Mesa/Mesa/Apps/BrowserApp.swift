import SwiftUI
import WebKit

/// One browser window: tabs, each with its own web view (nil URL = start page).
@Observable
@MainActor
final class BrowserModel: NSObject {
    struct Tab: Identifiable, Equatable {
        let id = UUID()
        var url: URL?
        var title = "Página de inicio"
        var loading = false
        var progress: Double = 0
        var canGoBack = false
        var canGoForward = false
    }

    let windowID: UUID
    var tabs: [Tab] = [Tab()]
    var selected: UUID
    var address = ""
    @ObservationIgnored private var views: [UUID: WKWebView] = [:]
    @ObservationIgnored private var observations: [UUID: [NSKeyValueObservation]] = [:]

    init(windowID: UUID) {
        self.windowID = windowID
        let first = Tab()
        tabs = [first]
        selected = first.id
        super.init()
    }

    var current: Tab? { tabs.first { $0.id == selected } }

    func webView(for tab: UUID) -> WKWebView {
        if let v = views[tab] { return v }
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let v = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        v.allowsBackForwardNavigationGestures = false
        v.navigationDelegate = self
        v.uiDelegate = self
        // Desktop sites: the window is wide, so ask for the full page, not the phone one.
        v.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        v.isOpaque = false
        v.backgroundColor = .clear
        views[tab] = v
        // KVO fires on the main thread for web views.
        observations[tab] = [
            v.observe(\.title, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    let title = wv.title ?? ""
                    self?.update(tab) { if !title.isEmpty { $0.title = title } }
                }
            },
            v.observe(\.url, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let url = wv.url
                    self.update(tab) { $0.url = url }
                    if self.selected == tab, Desk.shared.focus != .browserAddress(self.windowID) {
                        self.address = url?.absoluteString ?? ""
                    }
                }
            },
            v.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    let p = wv.estimatedProgress, loading = wv.isLoading
                    self?.update(tab) { $0.progress = p; $0.loading = loading }
                }
            },
            v.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    let loading = wv.isLoading, b = wv.canGoBack, f = wv.canGoForward
                    self?.update(tab) { $0.loading = loading; $0.canGoBack = b; $0.canGoForward = f }
                }
            },
        ]
        return v
    }

    private func update(_ tab: UUID, _ change: (inout Tab) -> Void) {
        guard let i = tabs.firstIndex(where: { $0.id == tab }) else { return }
        change(&tabs[i])
        if tab == selected { Desk.shared.wm.rename(windowID, to: tabs[i].title) }
    }

    // MARK: Navigation

    func load(_ text: String) {
        guard let url = BrowserInput.url(for: text) else { return }
        address = url.absoluteString
        update(selected) { $0.url = url; $0.loading = true }
        webView(for: selected).load(URLRequest(url: url))
        let desk = Desk.shared
        desk.history.insert(HistoryEntry(title: BrowserInput.displayHost(url), url: url.absoluteString), at: 0)
        if desk.history.count > 300 { desk.history.removeLast(desk.history.count - 200) }
    }

    func goBack() { views[selected]?.goBack() }
    func goForward() { views[selected]?.goForward() }

    func reload() {
        if current?.loading == true { views[selected]?.stopLoading() } else { views[selected]?.reload() }
    }

    func goHome() {
        update(selected) { $0.url = nil; $0.title = "Página de inicio" }
        address = ""
        views[selected] = nil
        observations[selected] = nil
    }

    func newTab() {
        let t = Tab()
        withAnimation(.snappy) { tabs.append(t) }
        selected = t.id
        address = ""
    }

    func select(_ id: UUID) {
        selected = id
        address = current?.url?.absoluteString ?? ""
        Desk.shared.wm.rename(windowID, to: current?.title ?? "Navegador")
    }

    func closeTab(_ id: UUID) {
        guard tabs.count > 1 else { Desk.shared.close(windowID); return }
        let i = tabs.firstIndex { $0.id == id } ?? 0
        withAnimation(.snappy) { tabs.removeAll { $0.id == id } }
        views[id] = nil
        observations[id] = nil
        if selected == id { select(tabs[min(i, tabs.count - 1)].id) }
    }

    func bookmarkCurrent() {
        guard let url = current?.url else { return }
        let desk = Desk.shared
        if let i = desk.bookmarks.firstIndex(where: { $0.url == url.absoluteString }) {
            desk.bookmarks.remove(at: i)
        } else {
            desk.bookmarks.append(Bookmark(title: current?.title ?? BrowserInput.displayHost(url), url: url.absoluteString))
            desk.notify(.browser, "Favorito guardado", current?.title ?? "")
        }
    }

    var isBookmarked: Bool {
        guard let u = current?.url?.absoluteString else { return false }
        return Desk.shared.bookmarks.contains { $0.url == u }
    }

    // MARK: Pointer and keyboard inside the page

    func click(at p: CGPoint) {
        guard let v = views[selected] else { return }
        let js = """
        (function(x,y){var e=document.elementFromPoint(x,y);if(!e)return;
        var f=e.closest('input,textarea,select,[contenteditable=true]');
        if(f){f.focus();if(f.setSelectionRange&&f.value!==undefined){try{f.setSelectionRange(f.value.length,f.value.length)}catch(_){}}}
        ['pointerdown','mousedown','pointerup','mouseup'].forEach(function(t){e.dispatchEvent(new MouseEvent(t,{bubbles:true,cancelable:true,clientX:x,clientY:y,view:window}))});
        e.click();})(\(p.x),\(p.y));
        """
        v.evaluateJavaScript(js, completionHandler: nil)
    }

    func scroll(by d: CGSize) {
        guard let sv = views[selected]?.scrollView else { return }
        let maxY = max(0, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
        let maxX = max(0, sv.contentSize.width - sv.bounds.width)
        let target = CGPoint(x: min(max(0, sv.contentOffset.x + d.width), maxX), y: min(max(-sv.adjustedContentInset.top, sv.contentOffset.y + d.height), maxY))
        sv.setContentOffset(target, animated: false)
    }

    func type(_ text: String) {
        guard let v = views[selected], let data = try? JSONEncoder().encode(text), let json = String(data: data, encoding: .utf8) else { return }
        let js = """
        (function(t){var e=document.activeElement;if(!e)return;
        if(e.isContentEditable){document.execCommand('insertText',false,t);return;}
        if(e.value===undefined)return;var s=e.selectionStart??e.value.length,n=e.selectionEnd??s;
        var d=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e),'value');var v=e.value.slice(0,s)+t+e.value.slice(n);
        if(d&&d.set){d.set.call(e,v)}else{e.value=v}try{e.setSelectionRange(s+t.length,s+t.length)}catch(_){}
        e.dispatchEvent(new Event('input',{bubbles:true}));})(\(json));
        """
        v.evaluateJavaScript(js, completionHandler: nil)
    }

    func backspace() {
        let js = """
        (function(){var e=document.activeElement;if(!e)return;
        if(e.isContentEditable){document.execCommand('delete');return;}
        if(e.value===undefined)return;var s=e.selectionStart??e.value.length,n=e.selectionEnd??s;
        if(s===n&&s>0){s-=1}var d=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e),'value');var v=e.value.slice(0,s)+e.value.slice(n);
        if(d&&d.set){d.set.call(e,v)}else{e.value=v}try{e.setSelectionRange(s,s)}catch(_){}
        e.dispatchEvent(new Event('input',{bubbles:true}));})();
        """
        views[selected]?.evaluateJavaScript(js, completionHandler: nil)
    }

    func pressEnter() {
        let js = """
        (function(){var e=document.activeElement;if(!e)return;
        ['keydown','keypress','keyup'].forEach(function(t){e.dispatchEvent(new KeyboardEvent(t,{key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true}))});
        if(e.form){if(e.form.requestSubmit){e.form.requestSubmit()}else{e.form.submit()}}})();
        """
        views[selected]?.evaluateJavaScript(js, completionHandler: nil)
    }

    func tab() {
        let js = """
        (function(){var l=Array.from(document.querySelectorAll('a,button,input,textarea,select,[tabindex]')).filter(function(e){return e.offsetParent!==null});
        var i=l.indexOf(document.activeElement);var n=l[(i+1)%l.length];if(n)n.focus();})();
        """
        views[selected]?.evaluateJavaScript(js, completionHandler: nil)
    }
}

extension BrowserModel: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        navigationResponse.canShowMIMEType ? .allow : .download
    }

    /// Links to apps (whatsapp:, mailto:, tel:, maps…) open on the iPhone instead of failing silently.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else { return .allow }
        if ["http", "https", "about", "blob", "data", "file", "javascript"].contains(scheme) { return .allow }
        await UIApplication.shared.open(url)
        return .cancel
    }
}

extension BrowserModel: WKUIDelegate {
    /// Links meant for a new window or tab (target="_blank", window.open) open in a new tab of this window.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        newTab()
        load(url.absoluteString)
        return nil
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
}

extension BrowserModel: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        // Never over an existing file: «informe.pdf» becomes «informe 2.pdf».
        let folder = Desk.shared.services.filesFolder
        let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
        let base = (suggestedFilename as NSString).deletingPathExtension
        let ext = (suggestedFilename as NSString).pathExtension
        var name = suggestedFilename
        var n = 2
        while existing.contains(name) {
            name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            n += 1
        }
        return folder.appendingPathComponent(name)
    }

    func downloadDidFinish(_ download: WKDownload) {
        Desk.shared.services.loadFiles()
        Desk.shared.notify(.files, "Descarga terminada", "Guardada en Archivos.")
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        Desk.shared.notify(.browser, "Descarga fallida", error.localizedDescription)
    }
}

/// Hosts the selected tab's web view.
struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        attach(to: container)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        if webView.superview !== container { attach(to: container) }
    }

    private func attach(to container: UIView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.removeFromSuperview()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
    }
}

struct BrowserWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.browserModel(for: window.id)
        VStack(spacing: 0) {
            toolbar(m)
            if m.tabs.count > 1 { tabStrip(m) }
            ZStack(alignment: .top) {
                if let tab = m.current, tab.url != nil {
                    WebViewHost(webView: m.webView(for: tab.id))
                        .id(tab.id)
                        .allowsHitTesting(false)
                        .hit("web", click: { p in
                            desk.focus = .webPage(window.id)
                            m.click(at: p)
                        }, scroll: { d in m.scroll(by: d) })
                        .accessibilityIdentifier("browser.web")
                    if tab.loading {
                        ProgressView(value: max(0.05, tab.progress))
                            .progressViewStyle(.linear)
                            .tint(AppID.browser.tint)
                            .frame(height: 2)
                    }
                } else {
                    StartPage(model: m)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func toolbar(_ m: BrowserModel) -> some View {
        let desk = Desk.shared
        let tab = m.current
        return HStack(spacing: 6) {
            DeskButton(id: "browser.back", symbol: "chevron.left", enabled: tab?.canGoBack == true || tab?.url != nil) {
                if tab?.canGoBack == true { m.goBack() } else { m.goHome() }
            }
            DeskButton(id: "browser.forward", symbol: "chevron.right", enabled: tab?.canGoForward == true) { m.goForward() }
            DeskButton(id: "browser.reload", symbol: tab?.loading == true ? "xmark" : "arrow.clockwise", enabled: tab?.url != nil) { m.reload() }
            DeskSearchField(id: "browser.address", text: desk.focus == .browserAddress(window.id) ? m.address : (tab?.url.map { BrowserInput.displayHost($0) } ?? m.address),
                            placeholder: "Busca o escribe una dirección", target: .browserAddress(window.id),
                            symbol: tab?.url?.scheme == "https" ? "lock.fill" : "magnifyingglass")
            DeskButton(id: "browser.bookmark", symbol: m.isBookmarked ? "star.fill" : "star", tint: m.isBookmarked ? .yellow : nil, enabled: tab?.url != nil) { m.bookmarkCurrent() }
            DeskButton(id: "browser.home", symbol: "house") { m.goHome() }
            DeskButton(id: "browser.newtab", symbol: "plus") { m.newTab(); desk.focus = .browserAddress(window.id) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private func tabStrip(_ m: BrowserModel) -> some View {
        HStack(spacing: 4) {
            ForEach(m.tabs) { tab in
                let on = tab.id == m.selected
                HStack(spacing: 6) {
                    Image(systemName: tab.url == nil ? "house" : "globe").font(.system(size: 10))
                    Text(tab.title).font(.system(size: 12, weight: on ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 16, height: 16)
                        .hit("tab.close.\(tab.id.uuidString)", click: { _ in m.closeTab(tab.id) }, hover: true)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .frame(maxWidth: 220)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(on ? 0.13 : 0.04)))
                .hit("tab.\(tab.id.uuidString)", click: { _ in m.select(tab.id) }, hover: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }
}

/// Start page: favourites and recent sites, like Safari's.
private struct StartPage: View {
    let model: BrowserModel

    var body: some View {
        let desk = Desk.shared
        DeskScroll(id: "browser.start") {
            VStack(alignment: .leading, spacing: 22) {
                Text("Favoritos").font(.system(size: 20, weight: .bold))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 18), count: 6), alignment: .leading, spacing: 18) {
                    ForEach(Array(desk.bookmarks.enumerated()), id: \.element.id) { i, b in
                        VStack(spacing: 6) {
                            Text(String(b.title.prefix(1)))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: 64, height: 64)
                                .background(RoundedRectangle(cornerRadius: 16).fill(color(i).gradient))
                                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.25)))
                            Text(b.title).font(.system(size: 12)).lineLimit(1)
                        }
                        .frame(width: 96)
                        .contentShape(Rectangle())
                        .hit("bookmark.\(i)", click: { _ in model.load(b.url) }, rightClick: {
                            [MenuEntry(title: "Quitar de favoritos", symbol: "star.slash", destructive: true) { desk.bookmarks.removeAll { $0.id == b.id } }]
                        }, hover: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("bookmark.\(i)")
                    }
                }
                if !desk.history.isEmpty {
                    HStack {
                        Text("Visitado recientemente").font(.system(size: 20, weight: .bold))
                        Spacer()
                        DeskButton(id: "history.clear", title: "Borrar historial") { desk.history = [] }
                    }
                    VStack(spacing: 2) {
                        ForEach(Array(desk.history.prefix(8).enumerated()), id: \.element.id) { i, h in
                            DeskRow(id: "history.\(i)", action: { model.load(h.url) }) {
                                HStack {
                                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary)
                                    Text(h.title).font(.system(size: 13, weight: .medium))
                                    Text(h.url).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                                    Spacer()
                                    Text(DeskDate.relative(h.date)).font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                Label("Haz clic en la barra de direcciones y escribe con el teclado del iPhone.", systemImage: "keyboard")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("browser.start")
    }

    private func color(_ i: Int) -> Color {
        [Color.blue, .red, .orange, .green, .purple, .pink, .teal, .indigo][i % 8]
    }
}
