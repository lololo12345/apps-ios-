import Foundation

/// A small spreadsheet: cells hold what you typed ("12,5", "Café", "=SUMA(B2:B5)") and are evaluated on
/// demand. Spanish conventions: decimal comma and «;» between function arguments.
struct Sheet: Codable, Equatable, Sendable {
    static let columns = 10   // A…J
    static let rows = 60

    var cells: [String: String] = [:]

    // MARK: Addresses

    struct Address: Hashable, Comparable, Sendable {
        var column: Int   // 0 = A
        var row: Int      // 0 = 1

        var name: String { Sheet.columnName(column) + String(row + 1) }

        static func < (a: Address, b: Address) -> Bool { (a.row, a.column) < (b.row, b.column) }

        init(column: Int, row: Int) {
            self.column = column
            self.row = row
        }

        /// "B12" → column 1, row 11.
        init?(_ text: String) {
            let t = text.uppercased().trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")
            let letters = t.prefix { $0.isLetter }
            let digits = t.dropFirst(letters.count)
            guard letters.count == 1, let l = letters.first, let ascii = l.asciiValue, ascii >= 65, ascii <= 90,
                  !digits.isEmpty, digits.allSatisfy(\.isNumber), let r = Int(digits), r >= 1 else { return nil }
            column = Int(ascii - 65)
            row = r - 1
        }

        func moved(dx: Int, dy: Int) -> Address {
            Address(column: min(Sheet.columns - 1, max(0, column + dx)), row: min(Sheet.rows - 1, max(0, row + dy)))
        }
    }

    static func columnName(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + i))) }

    subscript(_ a: Address) -> String {
        get { cells[a.name] ?? "" }
        set {
            let v = newValue.trimmingCharacters(in: .whitespaces)
            cells[a.name] = v.isEmpty ? nil : newValue
        }
    }

    // MARK: Values

    enum Value: Equatable, Sendable {
        case empty
        case number(Double)
        case text(String)
        case error(String)

        var isNumber: Bool { if case .number = self { true } else { false } }
        var isError: Bool { if case .error = self { true } else { false } }

        var number: Double? {
            switch self {
            case .number(let n): n
            case .empty: 0
            default: nil
            }
        }
    }

    func value(_ a: Address) -> Value {
        var visiting: Set<Address> = []
        return evaluate(a, visiting: &visiting)
    }

    /// What the cell shows: numbers with a decimal comma, errors as «#…».
    func display(_ a: Address) -> String { Self.text(for: value(a)) }

    static func text(for value: Value) -> String {
        switch value {
        case .empty: ""
        case .number(let n): Self.format(n)
        case .text(let t): t
        case .error(let e): e
        }
    }

    static func format(_ n: Double) -> String {
        if n.isNaN || n.isInfinite { return "#NUM" }
        if n == n.rounded(), abs(n) < 1e15 { return String(Int64(n)) }
        var s = String(format: "%.6f", n)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    static func number(from text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !t.isEmpty else { return nil }
        // «1.234,5» → 1234.5 ; «12,99» → 12.99 ; «3.5» → 3.5
        let normalized: String
        if t.contains(",") {
            normalized = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            normalized = t
        }
        return Double(normalized)
    }

    private func evaluate(_ a: Address, visiting: inout Set<Address>) -> Value {
        let raw = self[a].trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { return .empty }
        guard raw.hasPrefix("=") else {
            if let n = Self.number(from: raw) { return .number(n) }
            return .text(raw)
        }
        guard !visiting.contains(a) else { return .error("#CIRC") }
        visiting.insert(a)
        defer { visiting.remove(a) }
        var parser = FormulaParser(text: String(raw.dropFirst()), sheet: self)
        do {
            let n = try parser.parse(visiting: &visiting)
            return n.isFinite ? .number(n) : .error("#DIV/0")
        } catch let e as FormulaError {
            return .error(e.code)
        } catch {
            return .error("#ERROR")
        }
    }

    fileprivate func numbers(in range: ClosedRange<Address>, visiting: inout Set<Address>) throws -> [Double] {
        let lo = range.lowerBound, hi = range.upperBound
        var out: [Double] = []
        for r in min(lo.row, hi.row)...max(lo.row, hi.row) {
            for c in min(lo.column, hi.column)...max(lo.column, hi.column) {
                switch evaluate(Address(column: c, row: r), visiting: &visiting) {
                case .number(let n): out.append(n)
                case .error(let e): throw FormulaError(code: e)
                case .empty, .text: break
                }
            }
        }
        return out
    }

    fileprivate func number(at a: Address, visiting: inout Set<Address>) throws -> Double {
        switch evaluate(a, visiting: &visiting) {
        case .number(let n): return n
        case .empty: return 0
        case .text: throw FormulaError(code: "#VALOR")
        case .error(let e): throw FormulaError(code: e)
        }
    }

    // MARK: CSV

    /// Reads «;»- or «,»-separated text (quotes allowed). Formulas are kept as typed.
    static func fromCSV(_ text: String) -> Sheet {
        var sheet = Sheet()
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        let separator: Character = (lines.first?.contains(";") ?? false) || !(lines.first?.contains(",") ?? false) ? ";" : ","
        for (r, line) in lines.enumerated() where r < rows {
            for (c, field) in splitCSV(line, separator: separator).enumerated() where c < columns {
                sheet[Address(column: c, row: r)] = field
            }
        }
        return sheet
    }

    /// «;»-separated, trailing empty cells and rows left out.
    func csv() -> String {
        let used = cells.keys.compactMap(Address.init)
        guard let lastRow = used.map(\.row).max() else { return "" }
        var lines: [String] = []
        for r in 0...lastRow {
            var fields = (0..<Self.columns).map { self[Address(column: $0, row: r)] }
            while let last = fields.last, last.isEmpty { fields.removeLast() }
            lines.append(fields.map(Self.quote).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    private static func quote(_ field: String) -> String {
        guard field.contains(";") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func splitCSV(_ line: String, separator: Character) -> [String] {
        var fields: [String] = []
        var current = ""
        var quoted = false
        var chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if quoted {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { current.append("\""); i += 1 } else { quoted = false }
                } else {
                    current.append(ch)
                }
            } else if ch == "\"" {
                quoted = true
            } else if ch == separator {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        fields.append(current)
        chars.removeAll()
        return fields
    }

    // MARK: Editing helpers

    /// «=SUMA(B2:B5)» for the numbers directly above `a` (the Σ button).
    func autoSum(at a: Address) -> String? {
        var top = a.row - 1
        guard top >= 0, case .number = value(Address(column: a.column, row: top)) else { return nil }
        while top - 1 >= 0, case .number = value(Address(column: a.column, row: top - 1)) { top -= 1 }
        let col = Self.columnName(a.column)
        return "=SUMA(\(col)\(top + 1):\(col)\(a.row))"
    }

    static let functions = ["SUMA", "PROMEDIO", "MIN", "MAX", "CONTAR", "ABS", "RAIZ", "REDONDEAR", "SI"]
}

struct FormulaError: Error {
    let code: String
}

/// Recursive-descent parser for formulas: + − * / ^, parentheses, cell references, ranges and functions.
private struct FormulaParser {
    let text: [Character]
    let sheet: Sheet
    var i = 0

    init(text: String, sheet: Sheet) {
        self.text = Array(text)
        self.sheet = sheet
    }

    mutating func parse(visiting: inout Set<Sheet.Address>) throws -> Double {
        let v = try comparison(&visiting)
        skipSpaces()
        guard i == text.count else { throw FormulaError(code: "#ERROR") }
        return v
    }

    private mutating func skipSpaces() { while i < text.count, text[i] == " " { i += 1 } }

    private mutating func peek() -> Character? {
        skipSpaces()
        return i < text.count ? text[i] : nil
    }

    /// Comparisons give 1 or 0 (used by SI).
    private mutating func comparison(_ v: inout Set<Sheet.Address>) throws -> Double {
        let left = try expression(&v)
        skipSpaces()
        let ops = [">=", "<=", "<>", ">", "<", "="]
        for op in ops where String(text[i..<min(text.count, i + op.count)]) == op {
            i += op.count
            let right = try expression(&v)
            let r: Bool
            switch op {
            case ">=": r = left >= right
            case "<=": r = left <= right
            case "<>": r = left != right
            case ">": r = left > right
            case "<": r = left < right
            default: r = left == right
            }
            return r ? 1 : 0
        }
        return left
    }

    private mutating func expression(_ v: inout Set<Sheet.Address>) throws -> Double {
        var value = try term(&v)
        while let c = peek(), c == "+" || c == "-" || c == "−" {
            i += 1
            let rhs = try term(&v)
            value = c == "+" ? value + rhs : value - rhs
        }
        return value
    }

    private mutating func term(_ v: inout Set<Sheet.Address>) throws -> Double {
        var value = try power(&v)
        while let c = peek(), c == "*" || c == "/" || c == "×" || c == "÷" {
            i += 1
            let rhs = try power(&v)
            if c == "/" || c == "÷" {
                guard rhs != 0 else { throw FormulaError(code: "#DIV/0") }
                value /= rhs
            } else {
                value *= rhs
            }
        }
        return value
    }

    private mutating func power(_ v: inout Set<Sheet.Address>) throws -> Double {
        let base = try unary(&v)
        if peek() == "^" {
            i += 1
            return pow(base, try power(&v))
        }
        return base
    }

    private mutating func unary(_ v: inout Set<Sheet.Address>) throws -> Double {
        if let c = peek(), c == "-" || c == "−" { i += 1; return -(try unary(&v)) }
        if peek() == "+" { i += 1; return try unary(&v) }
        var value = try primary(&v)
        if peek() == "%" { i += 1; value /= 100 }
        return value
    }

    private mutating func primary(_ v: inout Set<Sheet.Address>) throws -> Double {
        guard let c = peek() else { throw FormulaError(code: "#ERROR") }
        if c == "(" {
            i += 1
            let value = try comparison(&v)
            guard peek() == ")" else { throw FormulaError(code: "#ERROR") }
            i += 1
            return value
        }
        if c.isNumber || c == "," || c == "." {
            var s = ""
            while i < text.count, text[i].isNumber || text[i] == "," || text[i] == "." { s.append(text[i]); i += 1 }
            guard let n = Double(s.replacingOccurrences(of: ",", with: ".")) else { throw FormulaError(code: "#ERROR") }
            return n
        }
        if c.isLetter || c == "$" {
            var word = ""
            while i < text.count, text[i].isLetter || text[i].isNumber || text[i] == "$" { word.append(text[i]); i += 1 }
            if peek() == "(" {
                i += 1
                return try function(word.uppercased(), &v)
            }
            guard let a = Sheet.Address(word), a.column < Sheet.columns, a.row < Sheet.rows else { throw FormulaError(code: "#REF") }
            return try sheet.number(at: a, visiting: &v)
        }
        throw FormulaError(code: "#ERROR")
    }

    /// Arguments: numbers, expressions or ranges, separated by «;».
    private mutating func arguments(_ v: inout Set<Sheet.Address>) throws -> [[Double]] {
        var args: [[Double]] = []
        if peek() == ")" { i += 1; return args }
        while true {
            if let range = rangeAhead() {
                args.append(try sheet.numbers(in: range, visiting: &v))
            } else {
                args.append([try comparison(&v)])
            }
            guard let c = peek() else { throw FormulaError(code: "#ERROR") }
            i += 1
            if c == ")" { return args }
            guard c == ";" else { throw FormulaError(code: "#ERROR") }
        }
    }

    /// «A1:B3» at the cursor (consumed if found).
    private mutating func rangeAhead() -> ClosedRange<Sheet.Address>? {
        skipSpaces()
        var j = i
        var s = ""
        while j < text.count, text[j].isLetter || text[j].isNumber || text[j] == ":" || text[j] == "$" { s.append(text[j]); j += 1 }
        let parts = s.split(separator: ":")
        guard parts.count == 2, let a = Sheet.Address(String(parts[0])), let b = Sheet.Address(String(parts[1])),
              a.column < Sheet.columns, b.column < Sheet.columns, a.row < Sheet.rows, b.row < Sheet.rows else { return nil }
        i = j
        return min(a, b)...max(a, b)
    }

    private mutating func function(_ name: String, _ v: inout Set<Sheet.Address>) throws -> Double {
        if name == "SI" || name == "IF" {
            let args = try arguments(&v).map { $0.first ?? 0 }
            guard args.count >= 2 else { throw FormulaError(code: "#ERROR") }
            return args[0] != 0 ? args[1] : (args.count > 2 ? args[2] : 0)
        }
        let args = try arguments(&v)
        let all = args.flatMap { $0 }
        switch name {
        case "SUMA", "SUM": return all.reduce(0, +)
        case "PROMEDIO", "AVERAGE":
            guard !all.isEmpty else { throw FormulaError(code: "#DIV/0") }
            return all.reduce(0, +) / Double(all.count)
        case "MIN": return all.min() ?? 0
        case "MAX": return all.max() ?? 0
        case "CONTAR", "COUNT": return Double(all.count)
        case "ABS": return abs(all.first ?? 0)
        case "RAIZ", "SQRT":
            guard let x = all.first, x >= 0 else { throw FormulaError(code: "#NUM") }
            return x.squareRoot()
        case "REDONDEAR", "ROUND":
            let x = all.first ?? 0
            let places = all.count > 1 ? all[1] : 0
            let k = pow(10, places)
            return (x * k).rounded() / k
        default:
            throw FormulaError(code: "#NOMBRE")
        }
    }
}
