//
//  Formatter.swift
//
//  How results are shown. The calculator prefers an exact form — a fraction,
//  a surd, a multiple of pi — and falls back to a decimal only when the exact
//  form will not fit the display rules. Fix / Sci / Norm, the improper versus
//  mixed fraction setting and the digit separator all live here.
//

import Foundation

enum IOFormat: String, Codable, CaseIterable {
    case mathMath, mathDecimal, lineLine, lineDecimal

    var label: String {
        switch self {
        case .mathMath: return "MathI/MathO"
        case .mathDecimal: return "MathI/DecimalO"
        case .lineLine: return "LineI/LineO"
        case .lineDecimal: return "LineI/DecimalO"
        }
    }

    var showsExactOutput: Bool { self == .mathMath || self == .lineLine }
    var naturalInput: Bool { self == .mathMath || self == .mathDecimal }
}

enum NumberMode: String, Codable {
    case fix, sci, norm
}

struct NumberFormat: Codable, Equatable {
    var mode: NumberMode = .norm
    var value: Int = 1

    var label: String {
        switch mode {
        case .fix: return "Fix \(value)"
        case .sci: return "Sci \(value)"
        case .norm: return "Norm\(value)"
        }
    }

    var badge: String? {
        switch mode {
        case .fix: return "FIX\(value)"
        case .sci: return "SCI\(value)"
        case .norm: return nil
        }
    }
}

enum FractionStyle: String, Codable { case improper, mixed }
enum ComplexStyle: String, Codable { case rectangular, polar }
enum TableStyle: String, Codable { case single, both }

struct CalcSettings: Codable, Equatable {
    var inputOutput: IOFormat = .mathMath
    var angleRaw: String = AngleUnit.degree.rawValue
    var numberFormat = NumberFormat()
    var fraction: FractionStyle = .improper
    var complexStyle: ComplexStyle = .rectangular
    var digitSeparator = false
    var engineerSymbol = false
    var statisticsFrequency = false
    var tableStyle: TableStyle = .single

    var angle: AngleUnit {
        get { AngleUnit(rawValue: angleRaw) ?? .degree }
        set { angleRaw = newValue.rawValue }
    }
}

enum Formatter {

    // MARK: plain decimals

    struct DecimalParts {
        var mantissa: String
        var exponent: Int?
        var symbol: String?
    }

    static func stripTrailingZeros(_ s: String) -> String {
        guard s.contains(".") else { return s }
        var out = s
        while out.hasSuffix("0") { out.removeLast() }
        if out.hasSuffix(".") { out.removeLast() }
        return out
    }

    static func groupDigits(_ s: String, enabled: Bool) -> String {
        guard enabled else { return s }
        var body = s
        var sign = ""
        if body.hasPrefix("−") || body.hasPrefix("-") {
            sign = "−"
            body.removeFirst()
        }
        let pieces = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var whole = String(pieces.first ?? "")
        let rest = pieces.count > 1 ? "." + String(pieces[1]) : ""
        var grouped = ""
        var count = 0
        while let last = whole.last {
            grouped.insert(last, at: grouped.startIndex)
            whole.removeLast()
            count += 1
            if count % 3 == 0 && !whole.isEmpty { grouped.insert(",", at: grouped.startIndex) }
        }
        return sign + grouped + rest
    }

    /// Ten significant digits, the way the display rounds.
    private static func plainString(_ v: Double) -> String {
        if v == v.rounded() && abs(v) < 1e15 {
            return String(Int(v))
        }
        let s = String(format: "%.10g", v)
        if s.contains("e") || s.contains("E") { return s }
        return stripTrailingZeros(s)
    }

    private static func scientific(_ v: Double, decimals: Int, trim: Bool) -> DecimalParts {
        let sign = v < 0 ? "−" : ""
        let a = abs(v)
        var exponent = Int(log10(a).rounded(.down))
        var mantissa = a / pow(10, Double(exponent))
        if mantissa >= 10 { mantissa /= 10; exponent += 1 }
        if mantissa < 1 { mantissa *= 10; exponent -= 1 }
        var text = String(format: "%.\(min(9, max(0, decimals)))f", mantissa)
        if let parsed = Double(text), parsed >= 10 {
            text = String(format: "%.\(min(9, max(0, decimals)))f", parsed / 10)
            exponent += 1
        }
        if trim { text = stripTrailingZeros(text) }
        return DecimalParts(mantissa: sign + text, exponent: exponent, symbol: nil)
    }

    static func decimalParts(_ v: Double, _ settings: CalcSettings) -> DecimalParts {
        if !v.isFinite { return DecimalParts(mantissa: "ERROR", exponent: nil, symbol: nil) }

        let format = settings.numberFormat
        if v == 0 {
            if format.mode == .fix {
                return DecimalParts(mantissa: String(format: "%.\(format.value)f", 0.0),
                                    exponent: nil, symbol: nil)
            }
            return DecimalParts(mantissa: "0", exponent: nil, symbol: nil)
        }

        let sign = v < 0 ? "−" : ""
        let a = abs(v)

        switch format.mode {
        case .fix:
            if a >= 1e10 { return scientific(v, decimals: 9, trim: true) }
            return DecimalParts(mantissa: sign + String(format: "%.\(format.value)f", a),
                                exponent: nil, symbol: nil)
        case .sci:
            return scientific(v, decimals: max(0, format.value - 1), trim: false)
        case .norm:
            let lowCut = format.value == 2 ? 1e-9 : 1e-2
            if a >= 1e10 || a < lowCut {
                return scientific(v, decimals: 9, trim: true)
            }
            return DecimalParts(mantissa: sign + plainString(a), exponent: nil, symbol: nil)
        }
    }

    static let engineeringSymbols: [(Int, String)] = [
        (-12, "p"), (-9, "n"), (-6, "μ"), (-3, "m"),
        (0, ""), (3, "k"), (6, "M"), (9, "G"), (12, "T")
    ]

    static func engineeringParts(_ v: Double) -> DecimalParts {
        if v == 0 { return DecimalParts(mantissa: "0", exponent: 0, symbol: nil) }
        let sign = v < 0 ? "−" : ""
        let a = abs(v)
        let exponent = Int((log10(a) / 3).rounded(.down)) * 3
        let mantissa = a / pow(10, Double(exponent))
        return DecimalParts(mantissa: sign + plainString(mantissa), exponent: exponent, symbol: nil)
    }

    static func numberToString(_ v: Double, _ settings: CalcSettings) -> String {
        let parts = decimalParts(v, settings)
        let mantissa = groupDigits(parts.mantissa, enabled: settings.digitSeparator)
        if let exponent = parts.exponent {
            return mantissa + "×10^" + String(exponent)
        }
        return mantissa
    }

    // MARK: nodes

    private static func nodes(from parts: DecimalParts, _ settings: CalcSettings) -> [Node] {
        var out = NodeList.text(groupDigits(parts.mantissa, enabled: settings.digitSeparator)).items
        if let symbol = parts.symbol {
            out.append(contentsOf: NodeList.text(symbol).items)
            return out
        }
        if let exponent = parts.exponent {
            out.append(contentsOf: NodeList.text("×10").items)
            let text = String(exponent).replacingOccurrences(of: "-", with: "−")
            out.append(Node.superscript(NodeList.text(text)))
        }
        return out
    }

    static func numberToNodes(_ v: Double, _ settings: CalcSettings) -> [Node] {
        if settings.engineerSymbol {
            let parts = engineeringParts(v)
            for entry in engineeringSymbols where entry.0 == (parts.exponent ?? 0) {
                return nodes(from: DecimalParts(mantissa: parts.mantissa,
                                                exponent: nil, symbol: entry.1), settings)
            }
        }
        return nodes(from: decimalParts(v, settings), settings)
    }

    // MARK: exact forms

    private static func digitCount(_ n: Int) -> Int {
        String(abs(n)).count
    }

    /// Would the hardware be able to print this exact form?
    static func canShowExact(_ exact: Exact?, _ settings: CalcSettings) -> Bool {
        guard let exact = exact, exact.count <= 2 else { return false }
        var denominator = 1
        for term in exact {
            if term.p < 0 || term.p > 2 { return false }
            if term.r > 99_999 { return false }
            guard let l = exLcm(denominator, term.d), l > 0, l <= 99_999 else { return false }
            denominator = l
        }
        var digits = digitCount(denominator)
        for term in exact {
            guard let scaled = exMul(term.n, denominator / term.d) else { return false }
            digits += digitCount(scaled)
            if term.r > 1 { digits += digitCount(term.r) }
        }
        if digits > 12 { return false }
        if Ex.isInteger(exact) { return digitCount(exact[0].n) <= 10 }
        return true
    }

    private static func termBody(_ n: Int, _ r: Int, _ p: Int) -> [Node] {
        var out: [Node] = []
        let showCoefficient = (abs(n) != 1) || (r == 1 && p == 0)
        if showCoefficient { out.append(contentsOf: NodeList.text(String(abs(n))).items) }
        if r > 1 { out.append(Node.radical(NodeList.text(String(r)))) }
        if p > 0 {
            out.append(Node.ch("π"))
            if p > 1 { out.append(Node.superscript(NodeList.text(String(p)))) }
        }
        return out
    }

    static func exactToNodes(_ exact: Exact, _ settings: CalcSettings) -> [Node] {
        var denominator = 1
        for term in exact {
            guard let l = exLcm(denominator, term.d), l > 0 else { return [] }
            denominator = l
        }

        var numerator: [Node] = []
        for (offset, term) in exact.enumerated() {
            guard let scaled = exMul(term.n, denominator / term.d) else { return [] }
            if offset > 0 {
                numerator.append(Node.ch(scaled < 0 ? "−" : "+"))
            } else if scaled < 0 {
                numerator.append(Node.ch("−"))
            }
            numerator.append(contentsOf: termBody(scaled, term.r, term.p))
        }

        if denominator == 1 { return numerator }

        // a mixed number, when the value is a plain improper fraction
        if settings.fraction == .mixed, exact.count == 1, exact[0].r == 1, exact[0].p == 0 {
            let n = exact[0].n
            let d = exact[0].d
            if abs(n) > d {
                let magnitude = abs(n)
                let whole = magnitude / d
                let remainder = magnitude % d
                var out: [Node] = []
                if n < 0 { out.append(Node.ch("−")) }
                out.append(Node.mixed(NodeList.text(String(whole)),
                                      NodeList.text(String(remainder)),
                                      NodeList.text(String(d))))
                return out
            }
        }

        var leading: [Node] = []
        if exact.count == 1, let first = numerator.first,
           first.kind == .character, first.text == "−" {
            leading.append(Node.ch("−"))
            numerator.removeFirst()
        }
        leading.append(Node.fraction(NodeList(numerator), NodeList.text(String(denominator))))
        return leading
    }

    // MARK: values

    static func scalarToNodes(_ s: Scalar, _ settings: CalcSettings,
                              forceDecimal: Bool = false) -> [Node] {
        if !s.isReal { return complexToNodes(s, settings, forceDecimal: forceDecimal) }
        if !forceDecimal, settings.inputOutput.showsExactOutput,
           let exact = s.re.ex, canShowExact(exact, settings), !Ex.isInteger(exact) {
            return exactToNodes(exact, settings)
        }
        return numberToNodes(s.re.v, settings)
    }

    static func complexToNodes(_ s: Scalar, _ settings: CalcSettings,
                               forceDecimal: Bool) -> [Node] {
        if settings.complexStyle == .polar {
            let r = hypot(s.re.v, s.im.v)
            let theta = Num.argument(s, settings.angle).re.v
            var out = scalarToNodes(Scalar.number(r), settings, forceDecimal: forceDecimal)
            out.append(Node.ch("∠"))
            out.append(contentsOf: scalarToNodes(Scalar.number(theta), settings,
                                                 forceDecimal: forceDecimal))
            return out
        }
        var out: [Node] = []
        let hasReal = !s.re.isZero
        if hasReal {
            out.append(contentsOf: scalarToNodes(Scalar(s.re), settings, forceDecimal: forceDecimal))
        }
        let negative = s.im.v < 0
        if hasReal {
            out.append(Node.ch(negative ? "−" : "+"))
        } else if negative {
            out.append(Node.ch("−"))
        }
        let imaginary = Scalar(s.im)
        let magnitude = negative ? Num.negate(imaginary) : imaginary
        if abs(magnitude.re.v - 1) > 1e-15 {
            out.append(contentsOf: scalarToNodes(magnitude, settings, forceDecimal: forceDecimal))
        }
        out.append(Node.ch("i"))
        return out
    }

    static func valueToNodes(_ value: Value, _ settings: CalcSettings,
                             forceDecimal: Bool = false) -> [Node] {
        switch value {
        case .boolean(let flag):
            return NodeList.text(flag ? "TRUE" : "FALSE").items
        case .pair(let a, let b, _, let secondLabel):
            var out = scalarToNodes(a, settings, forceDecimal: forceDecimal)
            out.append(contentsOf: NodeList.text("  " + secondLabel + "=").items)
            out.append(contentsOf: scalarToNodes(b, settings, forceDecimal: forceDecimal))
            return out
        case .vector(let items):
            var out: [Node] = [Node.ch("[")]
            for (offset, item) in items.enumerated() {
                if offset > 0 { out.append(Node.ch(" ")) }
                out.append(contentsOf: scalarToNodes(item, settings, forceDecimal: forceDecimal))
            }
            out.append(Node.ch("]"))
            return out
        case .scalar(let s):
            return scalarToNodes(s, settings, forceDecimal: forceDecimal)
        }
    }

    static func valueToText(_ value: Value, _ settings: CalcSettings,
                            forceDecimal: Bool = false) -> String {
        ExprText.render(NodeList(valueToNodes(value, settings, forceDecimal: forceDecimal)))
    }

    /// Degrees, minutes and seconds, for the FORMAT menu.
    static func sexagesimalNodes(_ v: Double) -> [Node] {
        let sign = v < 0 ? "−" : ""
        let a = abs(v)
        var degrees = Int(a)
        let minutesFloat = (a - Double(degrees)) * 60
        var minutes = Int(minutesFloat + 1e-9)
        var seconds = ((minutesFloat - Double(minutes)) * 60 * 100).rounded() / 100
        if seconds >= 60 { seconds -= 60; minutes += 1 }
        if minutes >= 60 { minutes -= 60; degrees += 1 }
        let text = sign + String(degrees) + "°" + String(minutes) + "′"
            + stripTrailingZeros(String(format: "%.2f", seconds)) + "″"
        return NodeList.text(text).items
    }
}
