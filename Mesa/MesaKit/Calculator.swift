import Foundation

/// Evaluates calculator expressions: + − × ÷ ^ %, brackets, functions (sin, cos, tan, asin, acos, atan,
/// ln, log, √/sqrt, abs, exp), factorial (!), constants π and e. Angles in degrees or radians.
struct ExpressionEvaluator: Sendable {
    var degrees = true

    enum Failure: Error, Equatable {
        case syntax, divisionByZero, domain
    }

    func evaluate(_ text: String) throws -> Double {
        var parser = Parser(tokens: try Self.tokenize(text), degrees: degrees)
        let value = try parser.expression()
        guard parser.atEnd else { throw Failure.syntax }
        guard value.isFinite else { throw Failure.domain }
        return value
    }

    /// Value or nil, for live previews and the search bar.
    func tryEvaluate(_ text: String) -> Double? { try? evaluate(text) }

    /// True when the text looks like a sum someone wants solved (used by the search bar).
    static func looksLikeMath(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2, t.contains(where: \.isNumber) else { return false }
        let allowed = CharacterSet(charactersIn: "0123456789.,+-−*/×÷^%()! πe√sincotaglqrbxp")
        return t.unicodeScalars.allSatisfy { allowed.contains($0) } && t.contains(where: { "+-−*/×÷^%!√".contains($0) || $0.isLetter })
    }

    enum Token: Equatable {
        case number(Double), op(Character), lparen, rparen, function(String), bang
    }

    static func tokenize(_ text: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(text.replacingOccurrences(of: ",", with: "."))
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " { i += 1; continue }
            if c.isNumber || c == "." {
                var j = i
                while j < chars.count, chars[j].isNumber || chars[j] == "." { j += 1 }
                guard let v = Double(String(chars[i..<j])) else { throw Failure.syntax }
                tokens.append(.number(v))
                i = j
                continue
            }
            if c.isLetter && c != "π" {
                var j = i
                while j < chars.count, chars[j].isLetter, chars[j] != "π" { j += 1 }
                let word = String(chars[i..<j]).lowercased()
                i = j
                switch word {
                case "e": tokens.append(.number(M_E))
                case "pi": tokens.append(.number(Double.pi))
                case "x": tokens.append(.op("×"))
                case "sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "sqrt", "abs", "exp":
                    tokens.append(.function(word))
                default: throw Failure.syntax
                }
                continue
            }
            switch c {
            case "π": tokens.append(.number(Double.pi))
            case "+": tokens.append(.op("+"))
            case "-", "−": tokens.append(.op("-"))
            case "*", "×", "·": tokens.append(.op("×"))
            case "/", "÷": tokens.append(.op("÷"))
            case "^": tokens.append(.op("^"))
            case "%": tokens.append(.op("%"))
            case "(": tokens.append(.lparen)
            case ")": tokens.append(.rparen)
            case "!": tokens.append(.bang)
            case "√": tokens.append(.function("sqrt"))
            default: throw Failure.syntax
            }
            i += 1
        }
        return tokens
    }

    /// Recursive descent: expression → term (+|− term)*, term → power ((×|÷) power)*,
    /// power → unary (^ power)?, unary → (−|+) unary | postfix, postfix → primary (! | %)*.
    private struct Parser {
        let tokens: [Token]
        let degrees: Bool
        var position = 0

        init(tokens: [Token], degrees: Bool) {
            self.tokens = tokens
            self.degrees = degrees
        }

        var atEnd: Bool { position >= tokens.count }

        func peek() -> Token? { atEnd ? nil : tokens[position] }

        mutating func expression() throws -> Double {
            var value = try term()
            while case .op(let o)? = peek(), o == "+" || o == "-" {
                position += 1
                let rhs = try term()
                value = o == "+" ? value + rhs : value - rhs
            }
            return value
        }

        mutating func term() throws -> Double {
            var value = try power()
            while true {
                if case .op(let o)? = peek(), o == "×" || o == "÷" {
                    position += 1
                    let rhs = try power()
                    if o == "÷" {
                        guard rhs != 0 else { throw Failure.divisionByZero }
                        value /= rhs
                    } else {
                        value *= rhs
                    }
                } else if let next = peek(), Self.startsImplicitProduct(next) {
                    // 2π, 3(4+1), 2sin(30)
                    value *= try power()
                } else {
                    return value
                }
            }
        }

        static func startsImplicitProduct(_ t: Token) -> Bool {
            switch t {
            case .lparen, .function, .number: true
            default: false
            }
        }

        mutating func power() throws -> Double {
            let base = try unary()
            if case .op("^")? = peek() {
                position += 1
                let exponent = try power()
                return pow(base, exponent)
            }
            return base
        }

        mutating func unary() throws -> Double {
            if case .op(let o)? = peek(), o == "-" || o == "+" {
                position += 1
                let v = try unary()
                return o == "-" ? -v : v
            }
            return try postfix()
        }

        mutating func postfix() throws -> Double {
            var v = try primary()
            while let t = peek() {
                if t == .bang {
                    position += 1
                    v = try Self.factorial(v)
                } else if t == .op("%") {
                    position += 1
                    v /= 100
                } else {
                    break
                }
            }
            return v
        }

        mutating func primary() throws -> Double {
            guard let t = peek() else { throw Failure.syntax }
            position += 1
            switch t {
            case .number(let v):
                return v
            case .lparen:
                let v = try expression()
                guard peek() == .rparen else { throw Failure.syntax }
                position += 1
                return v
            case .function(let name):
                let arg = try unary()
                return try apply(name, arg)
            default:
                throw Failure.syntax
            }
        }

        func apply(_ name: String, _ x: Double) throws -> Double {
            let toRad = degrees ? Double.pi / 180 : 1
            switch name {
            case "sin": return Self.tidy(sin(x * toRad))
            case "cos": return Self.tidy(cos(x * toRad))
            case "tan":
                let c = cos(x * toRad)
                guard abs(c) > 1e-12 else { throw Failure.domain }
                return Self.tidy(sin(x * toRad) / c)
            case "asin":
                guard abs(x) <= 1 else { throw Failure.domain }
                return asin(x) / toRad
            case "acos":
                guard abs(x) <= 1 else { throw Failure.domain }
                return acos(x) / toRad
            case "atan": return atan(x) / toRad
            case "ln":
                guard x > 0 else { throw Failure.domain }
                return Foundation.log(x)
            case "log":
                guard x > 0 else { throw Failure.domain }
                return log10(x)
            case "sqrt":
                guard x >= 0 else { throw Failure.domain }
                return x.squareRoot()
            case "abs": return abs(x)
            case "exp": return Foundation.exp(x)
            default: throw Failure.syntax
            }
        }

        /// sin(180°) should print 0, not 1.2e-16.
        static func tidy(_ v: Double) -> Double { (v * 1e12).rounded() / 1e12 }

        static func factorial(_ v: Double) throws -> Double {
            guard v >= 0, v == v.rounded(), v <= 170 else { throw Failure.domain }
            var r = 1.0
            var n = 2.0
            while n <= v { r *= n; n += 1 }
            return r
        }
    }
}

/// Number formatting for the calculator display: Spanish decimal comma, no trailing zeros, scientific when huge.
enum CalcFormat {
    static func string(_ v: Double) -> String {
        guard v.isFinite else { return "Error" }
        if v == v.rounded(), abs(v) < 1e15 {
            return grouped(Int64(v))
        }
        if abs(v) >= 1e15 || abs(v) < 1e-9 {
            return String(format: "%.6g", v).replacingOccurrences(of: ".", with: ",")
        }
        // 12 significant digits hide binary noise (0,1 + 0,2 = 0,3, not 0,30000000000000004).
        let digits = max(0, 11 - Int(floor(log10(abs(v)))))
        var s = String(format: "%.\(min(digits, 12))f", v)
        while s.contains("."), s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        let parts = s.split(separator: ".", maxSplits: 1)
        let whole = Int64(parts[0]) ?? 0
        let sign = v < 0 && whole == 0 ? "-" : ""
        return sign + grouped(whole) + (parts.count > 1 ? "," + parts[1] : "")
    }

    static func grouped(_ n: Int64) -> String {
        let digits = String(abs(n))
        var out = ""
        for (i, c) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(".") }
            out.append(c)
        }
        return (n < 0 ? "-" : "") + out
    }
}

/// The calculator window's state: what is typed, the live result and a history tape.
struct CalculatorState: Codable, Sendable {
    var input = ""
    var history: [Entry] = []
    var degrees = true
    var justEvaluated = false

    struct Entry: Codable, Hashable, Identifiable, Sendable {
        var id = UUID()
        let expression: String
        let result: String
    }

    var preview: String? {
        guard !input.isEmpty, !justEvaluated else { return nil }
        return ExpressionEvaluator(degrees: degrees).tryEvaluate(input).map(CalcFormat.string)
    }

    mutating func press(_ key: String) {
        switch key {
        case "C", "AC":
            input = ""
            justEvaluated = false
        case "⌫":
            if justEvaluated { input = ""; justEvaluated = false } else if !input.isEmpty { input.removeLast() }
        case "=":
            evaluate()
        case "±":
            if input.hasPrefix("-(") && input.hasSuffix(")") {
                input = String(input.dropFirst(2).dropLast())
            } else if !input.isEmpty {
                input = "-(\(input))"
            }
            justEvaluated = false
        default:
            let isOperator = ["+", "−", "×", "÷", "^", "%", "!"].contains(key)
            if justEvaluated && !isOperator { input = "" }
            justEvaluated = false
            let functions = ["sin", "cos", "tan", "ln", "log", "√", "abs"]
            input += functions.contains(key) ? key + "(" : key
        }
    }

    mutating func evaluate() {
        guard !input.isEmpty else { return }
        var text = input
        // Close any bracket left open: "sin(30" means sin(30).
        let open = text.filter { $0 == "(" }.count - text.filter { $0 == ")" }.count
        if open > 0 { text += String(repeating: ")", count: open) }
        do {
            let v = try ExpressionEvaluator(degrees: degrees).evaluate(text)
            let result = CalcFormat.string(v)
            history.insert(Entry(expression: text, result: result), at: 0)
            if history.count > 50 { history.removeLast() }
            input = result.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            justEvaluated = true
        } catch {
            history.insert(Entry(expression: text, result: "Error"), at: 0)
            input = ""
            justEvaluated = false
        }
    }
}
