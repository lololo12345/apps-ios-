import Foundation

/// A tiny pretend file system for the terminal (folders and text files, in memory).
struct VirtualFS: Codable, Sendable {
    /// Path → contents; folders end in "/".
    private(set) var entries: [String: String] = [:]

    static func demo() -> VirtualFS {
        var fs = VirtualFS()
        for folder in ["/", "/home/", "/home/mesa/", "/home/mesa/Documentos/", "/home/mesa/Descargas/", "/home/mesa/Proyectos/", "/etc/"] {
            fs.entries[folder] = ""
        }
        fs.entries["/home/mesa/LEEME.txt"] = "Bienvenido a Mesa.\nEscribe «help» para ver los comandos."
        fs.entries["/home/mesa/Documentos/ideas.txt"] = "- Escritorio en la tele\n- Presentar desde el móvil\n- Jugar al buscaminas en grande"
        fs.entries["/home/mesa/Proyectos/hola.swift"] = "print(\"¡Hola, Mesa!\")"
        fs.entries["/etc/motd"] = "Que tengas un buen día."
        return fs
    }

    func isFolder(_ path: String) -> Bool { entries[Self.folderKey(path)] != nil }
    func isFile(_ path: String) -> Bool { !path.hasSuffix("/") && entries[path] != nil }
    func read(_ path: String) -> String? { isFile(path) ? entries[path] : nil }

    func list(_ folder: String) -> [String] {
        let key = Self.folderKey(folder)
        return entries.keys.filter { $0 != key && $0.hasPrefix(key) }
            .map { String($0.dropFirst(key.count)) }
            .filter { name in
                let trimmed = name.hasSuffix("/") ? String(name.dropLast()) : name
                return !trimmed.isEmpty && !trimmed.contains("/")
            }
            .sorted()
    }

    mutating func makeFolder(_ path: String) { entries[Self.folderKey(path)] = "" }
    mutating func write(_ path: String, _ text: String) { entries[path] = text }

    mutating func remove(_ path: String) -> Bool {
        if isFile(path) { entries[path] = nil; return true }
        let key = Self.folderKey(path)
        guard key != "/", entries[key] != nil else { return false }
        for k in entries.keys where k.hasPrefix(key) { entries[k] = nil }
        return true
    }

    static func folderKey(_ path: String) -> String { path.hasSuffix("/") ? path : path + "/" }

    /// Resolves `.`, `..`, `~` and relative paths against the working folder.
    static func resolve(_ path: String, from cwd: String) -> String {
        var raw = path
        if raw.hasPrefix("~") { raw = "/home/mesa" + raw.dropFirst() }
        let base = raw.hasPrefix("/") ? [] : cwd.split(separator: "/").map(String.init)
        var parts = base
        for p in raw.split(separator: "/").map(String.init) {
            switch p {
            case ".", "": continue
            case "..": if !parts.isEmpty { parts.removeLast() }
            default: parts.append(p)
            }
        }
        return "/" + parts.joined(separator: "/")
    }
}

/// What a command asks the desktop to do besides printing.
enum TerminalEffect: Equatable, Sendable {
    case none, clear, open(AppID), openURL(String), action(DesktopAction), wallpaper(Int), exit
}

/// The terminal: parses a line, runs it against the pretend system and returns output lines.
struct TerminalSession: Codable, Sendable {
    var lines: [String] = ["Mesa Terminal 1.0 — escribe «help» para empezar."]
    var cwd = "/home/mesa"
    var fs = VirtualFS.demo()
    var history: [String] = []
    var historyCursor: Int?
    var input = ""

    var prompt: String {
        let short = cwd.hasPrefix("/home/mesa") ? "~" + cwd.dropFirst("/home/mesa".count) : cwd
        return "mesa@iphone \(short) %"
    }

    static let commands: [(String, String)] = [
        ("help", "esta lista"), ("ls", "lista la carpeta"), ("cd", "cambia de carpeta"), ("pwd", "carpeta actual"),
        ("cat", "muestra un archivo"), ("mkdir", "crea una carpeta"), ("touch", "crea un archivo"), ("rm", "borra"),
        ("echo", "repite el texto (con > archivo lo guarda)"), ("date", "fecha y hora"), ("cal", "calendario del mes"),
        ("whoami", "quién eres"), ("uname", "el sistema"), ("neofetch", "info con estilo"), ("calc", "calcula (calc 2^10)"),
        ("open", "abre una app (open notas) o web"), ("fortune", "una frase"), ("cowsay", "la vaca habla"),
        ("history", "comandos anteriores"), ("clear", "limpia"), ("wallpaper", "cambia el fondo (wallpaper 3)"),
        ("lock", "bloquea la pantalla"), ("exit", "cierra la terminal"),
    ]

    static let fortunes = [
        "La mejor forma de predecir el futuro es crearlo.",
        "Hoy es un buen día para cerrar pestañas.",
        "Quien tiene un escritorio ordenado, tiene ventanas libres.",
        "Ctrl+Z no funciona en la vida real. Aquí sí.",
        "Un café, una pantalla grande y nada que te pare.",
        "Lo que no se guarda, no existe.",
        "Menos notificaciones, más concentración.",
    ]

    /// Runs the current input. Returns any desktop effect the command asked for.
    mutating func submit(now: Date = .now, seed: UInt64 = 1) -> TerminalEffect {
        let line = input
        input = ""
        historyCursor = nil
        lines.append("\(prompt) \(line)")
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .none }
        history.append(trimmed)
        let (output, effect) = run(trimmed, now: now, seed: seed)
        if effect == .clear { lines = [] } else { lines.append(contentsOf: output) }
        if lines.count > 400 { lines.removeFirst(lines.count - 400) }
        return effect
    }

    /// ↑ / ↓ walk the history into the input line.
    mutating func recall(older: Bool) {
        guard !history.isEmpty else { return }
        var i = historyCursor ?? history.count
        i = older ? max(0, i - 1) : min(history.count, i + 1)
        historyCursor = i
        input = i < history.count ? history[i] : ""
    }

    /// Tab completes the last word with a matching command or file name.
    mutating func complete() {
        var words = input.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard let last = words.last, !last.isEmpty else { return }
        let options: [String] = words.count == 1 ? Self.commands.map(\.0) : fs.list(cwd)
        let matches = options.filter { $0.hasPrefix(last) }
        guard matches.count == 1 else { return }
        words[words.count - 1] = matches[0]
        input = words.joined(separator: " ")
    }

    mutating func run(_ line: String, now: Date, seed: UInt64) -> ([String], TerminalEffect) {
        // echo text > file
        if line.hasPrefix("echo "), let arrow = line.range(of: ">") {
            let text = line[line.index(line.startIndex, offsetBy: 5)..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
            let target = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !target.isEmpty else { return (["echo: falta el archivo"], .none) }
            fs.write(VirtualFS.resolve(target, from: cwd), text)
            return ([], .none)
        }
        let parts = line.split(separator: " ").map(String.init)
        let command = parts[0].lowercased()
        let args = Array(parts.dropFirst())
        let argText = args.joined(separator: " ")
        switch command {
        case "help":
            return (Self.commands.map { "  " + $0.0.padding(toLength: 10, withPad: " ", startingAt: 0) + $0.1 }, .none)
        case "ls":
            let target = args.first.map { VirtualFS.resolve($0, from: cwd) } ?? cwd
            guard fs.isFolder(target) else { return (["ls: \(args.first ?? target): no existe"], .none) }
            let items = fs.list(target)
            return (items.isEmpty ? [] : [items.joined(separator: "   ")], .none)
        case "cd":
            let target = VirtualFS.resolve(args.first ?? "~", from: cwd)
            guard fs.isFolder(target) else { return (["cd: \(args.first ?? ""): no es una carpeta"], .none) }
            cwd = target
            return ([], .none)
        case "pwd":
            return ([cwd], .none)
        case "cat":
            guard let name = args.first else { return (["cat: falta el archivo"], .none) }
            guard let text = fs.read(VirtualFS.resolve(name, from: cwd)) else { return (["cat: \(name): no existe"], .none) }
            return (text.components(separatedBy: "\n"), .none)
        case "mkdir":
            guard let name = args.first else { return (["mkdir: falta el nombre"], .none) }
            fs.makeFolder(VirtualFS.resolve(name, from: cwd))
            return ([], .none)
        case "touch":
            guard let name = args.first else { return (["touch: falta el nombre"], .none) }
            let path = VirtualFS.resolve(name, from: cwd)
            if fs.read(path) == nil { fs.write(path, "") }
            return ([], .none)
        case "rm":
            guard let name = args.first else { return (["rm: falta el nombre"], .none) }
            return (fs.remove(VirtualFS.resolve(name, from: cwd)) ? [] : ["rm: \(name): no existe"], .none)
        case "echo":
            return ([argText], .none)
        case "date":
            let f = DateFormatter()
            f.locale = Locale(identifier: "es_ES")
            f.dateFormat = "EEEE, d 'de' MMMM 'de' yyyy, HH:mm:ss"
            return ([f.string(from: now)], .none)
        case "cal":
            return (MonthGrid.text(for: now), .none)
        case "whoami":
            return (["mesa"], .none)
        case "uname":
            return ([args.contains("-a") ? "Mesa 1.0 iPhone arm64 — escritorio con Liquid Glass" : "Mesa"], .none)
        case "neofetch":
            return ([
                "   ▄▄▄▄▄▄▄     mesa@iphone",
                "  █ ▀▀▀▀▀ █    ───────────",
                "  █ ▄▄▄▄▄ █    SO: Mesa 1.0",
                "  █▄▄▄▄▄▄▄█    Shell: mesa-sh",
                "    ▀▀▀▀▀      Tema: Liquid Glass",
                "               Ventanas: ilimitadas",
            ], .none)
        case "calc":
            guard !argText.isEmpty else { return (["calc: escribe una operación, p. ej. calc 2^10"], .none) }
            do {
                let v = try ExpressionEvaluator().evaluate(argText)
                return ([CalcFormat.string(v)], .none)
            } catch {
                return (["calc: no entiendo «\(argText)»"], .none)
            }
        case "open":
            guard !argText.isEmpty else { return (["open: dime qué abrir (open notas, open apple.com)"], .none) }
            let wanted = argText.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            if let app = AppID.allCases.first(where: {
                $0.name.lowercased().folding(options: .diacriticInsensitive, locale: nil) == wanted || $0.rawValue == wanted
            }) {
                return (["Abriendo \(app.name)…"], .open(app))
            }
            if argText.contains(".") { return (["Abriendo \(argText)…"], .openURL(argText)) }
            return (["open: no hay ninguna app llamada «\(argText)»"], .none)
        case "fortune":
            var rng = SplitMix(seed: seed &+ UInt64(history.count))
            return ([Self.fortunes.randomElement(using: &rng)!], .none)
        case "cowsay":
            let text = argText.isEmpty ? "Muu." : argText
            let bar = String(repeating: "─", count: text.count + 2)
            return (["┌\(bar)┐", "│ \(text) │", "└\(bar)┘", "        \\   ^__^", "         \\  (oo)\\_______", "            (__)\\       )\\/\\", "                ||----w |", "                ||     ||"], .none)
        case "history":
            return (history.enumerated().map { "  \($0.offset + 1)  \($0.element)" }, .none)
        case "clear":
            return ([], .clear)
        case "wallpaper":
            guard let n = args.first.flatMap(Int.init), (1...Wallpaper.presets.count).contains(n) else {
                return (["wallpaper: elige del 1 al \(Wallpaper.presets.count)"], .none)
            }
            return (["Fondo: \(Wallpaper.presets[n - 1].name)"], .wallpaper(n - 1))
        case "lock":
            return ([], .action(.lock))
        case "exit":
            return ([], .exit)
        case "sudo":
            return (["Buen intento. 😉"], .none)
        default:
            return (["\(command): comando no encontrado. Prueba «help»."], .none)
        }
    }
}
