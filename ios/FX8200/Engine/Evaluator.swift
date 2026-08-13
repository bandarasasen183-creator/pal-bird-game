//
//  Evaluator.swift
//
//  Walks a parsed tree and produces a value.
//

import Foundation

enum Value {
    case scalar(Scalar)
    case vector([Scalar])
    case pair(Scalar, Scalar, String, String)       // Pol( and Rec(
    case boolean(Bool)                              // the Verify feature

    var asScalar: Scalar? {
        if case .scalar(let s) = self { return s }
        return nil
    }

    var realValue: Double {
        if case .scalar(let s) = self { return s.re.v }
        return Double.nan
    }
}

final class EvalContext {
    var angle: AngleUnit = .degree
    var variables: [String: Scalar] = [:]
    var answer: Scalar = Scalar.number(0)
    var previousAnswer: Scalar = Scalar.number(0)
    var complexEnabled: Bool = false
    var definitions: [String: NodeList] = [:]       // f and g
    var vectors: [String: [Double]] = [:]
    var statistics: [String: Double] = [:]
    var fixDigits: Int? = nil
    var depth: Int = 0

    init() {}
}

enum Evaluator {

    // MARK: literals

    static func literal(_ s: String) throws -> Scalar {
        if s.isEmpty || s == "." { throw CalcError.syntax }
        if s.filter({ $0 == "." }).count > 1 { throw CalcError.syntax }
        guard let v = Double(s), v.isFinite else { throw CalcError.syntax }

        if let dot = s.firstIndex(of: ".") {
            let decimals = s.distance(from: s.index(after: dot), to: s.endIndex)
            let digits = s.replacingOccurrences(of: ".", with: "")
            if decimals <= 12, let numerator = Int(digits.isEmpty ? "0" : digits) {
                var scale = 1
                var ok = true
                for _ in 0..<decimals {
                    if let next = exMul(scale, 10) { scale = next } else { ok = false; break }
                }
                if ok, let e = Ex.rational(numerator, scale) { return Scalar.exact(e) }
            }
        } else if let whole = Int(s), let e = Ex.int(whole) {
            return Scalar.exact(e)
        }
        return Scalar.number(v)
    }

    // MARK: vectors

    static func dotProduct(_ a: [Scalar], _ b: [Scalar]) throws -> Scalar {
        if a.count != b.count { throw CalcError.dimension }
        var acc = Scalar.number(0)
        for i in a.indices { acc = Num.add(acc, Num.multiply(a[i], b[i])) }
        return acc
    }

    static func crossProduct(_ a: [Scalar], _ b: [Scalar]) throws -> [Scalar] {
        if a.count != 3 || b.count != 3 { throw CalcError.dimension }
        return [
            Num.subtract(Num.multiply(a[1], b[2]), Num.multiply(a[2], b[1])),
            Num.subtract(Num.multiply(a[2], b[0]), Num.multiply(a[0], b[2])),
            Num.subtract(Num.multiply(a[0], b[1]), Num.multiply(a[1], b[0]))
        ]
    }

    static func vectorLength(_ a: [Scalar]) -> Double {
        var acc = 0.0
        for s in a { acc += s.re.v * s.re.v }
        return acc.squareRoot()
    }

    // MARK: evaluation

    static func run(_ list: NodeList, _ context: EvalContext) throws -> Value {
        let ast = try ExprParser.parse(list)
        return try evaluate(ast, context)
    }

    static func evaluate(_ node: AST, _ context: EvalContext) throws -> Value {
        switch node {

        case .number(let s):
            return .scalar(try literal(s))

        case .constant(let name):
            switch name {
            case "pi":
                guard let e = Ex.pi(1) else { return .scalar(Scalar.number(Double.pi)) }
                return .scalar(Scalar.exact(e))
            case "e":
                return .scalar(Scalar.number(M_E))
            case "i":
                if !context.complexEnabled { throw CalcError.syntax }
                return .scalar(Scalar.imaginaryUnit())
            case "Ans":
                return .scalar(context.answer)
            case "PreAns":
                return .scalar(context.previousAnswer)
            default:
                throw CalcError.syntax
            }

        case .variable(let name):
            return .scalar(context.variables[name] ?? Scalar.number(0))

        case .unary(_, let operand):
            let value = try evaluate(operand, context)
            if case .vector(let items) = value {
                return .vector(items.map { Num.negate($0) })
            }
            guard let s = value.asScalar else { throw CalcError.syntax }
            return .scalar(Num.negate(s))

        case .binary(let op, let lhs, let rhs):
            return try binary(op, try evaluate(lhs, context), try evaluate(rhs, context))

        case .postfix(let mark, let operand):
            let value = try evaluate(operand, context)
            if case .vector(let items) = value, mark == "²" {
                return .scalar(try dotProduct(items, items))
            }
            guard let s = value.asScalar else { throw CalcError.syntax }
            switch mark {
            case "²": return .scalar(Num.square(s))
            case "³": return .scalar(Num.multiply(Num.square(s), s))
            case "⁻¹": return .scalar(try Num.reciprocal(s))
            case "!": return .scalar(try Num.factorial(s))
            case "%": return .scalar(try Num.divide(s, Scalar.number(100)))
            default: throw CalcError.syntax
            }

        case .sexagesimal(let parts):
            var values: [Double] = []
            for part in parts {
                values.append(try evaluate(part, context).realValue)
            }
            let sign: Double = (values.first ?? 0) < 0 ? -1 : 1
            var total = abs(values.first ?? 0)
            if values.count > 1 { total += values[1] / 60 }
            if values.count > 2 { total += values[2] / 3600 }
            return .scalar(Scalar.number(sign * total))

        case .relation(let op, let lhs, let rhs):
            let a = try evaluate(lhs, context).realValue
            let b = try evaluate(rhs, context).realValue
            let equal = abs(a - b) <= 1e-10 * max(1, abs(a), abs(b))
            switch op {
            case "=": return .boolean(equal)
            case "≠": return .boolean(!equal)
            case ">": return .boolean(a > b && !equal)
            case "<": return .boolean(a < b && !equal)
            case "≥": return .boolean(a > b || equal)
            case "≤": return .boolean(a < b || equal)
            default: throw CalcError.syntax
            }

        case .call(let name, let arguments):
            return try call(name, arguments, context)
        }
    }

    // MARK: operators

    static func binary(_ op: String, _ left: Value, _ right: Value) throws -> Value {
        if case .vector(let a) = left, case .vector(let b) = right {
            switch op {
            case "+":
                if a.count != b.count { throw CalcError.dimension }
                return .vector(zip(a, b).map { Num.add($0, $1) })
            case "-":
                if a.count != b.count { throw CalcError.dimension }
                return .vector(zip(a, b).map { Num.subtract($0, $1) })
            case "*":
                return .vector(try crossProduct(a, b))
            case "·":
                return .scalar(try dotProduct(a, b))
            default:
                throw CalcError.dimension
            }
        }
        if case .vector(let a) = left, let s = right.asScalar {
            switch op {
            case "*": return .vector(a.map { Num.multiply($0, s) })
            case "/":
                var out: [Scalar] = []
                for item in a { out.append(try Num.divide(item, s)) }
                return .vector(out)
            default: throw CalcError.dimension
            }
        }
        if let s = left.asScalar, case .vector(let b) = right {
            if op == "*" { return .vector(b.map { Num.multiply(s, $0) }) }
            throw CalcError.dimension
        }

        guard let a = left.asScalar, let b = right.asScalar else { throw CalcError.syntax }
        switch op {
        case "+": return .scalar(Num.add(a, b))
        case "-": return .scalar(Num.subtract(a, b))
        case "*", "·": return .scalar(Num.multiply(a, b))
        case "/": return .scalar(try Num.divide(a, b))
        case "^": return .scalar(try Num.power(a, b))
        case "P": return .scalar(try Num.permutations(a, b))
        case "C": return .scalar(try Num.combinations(a, b))
        default: throw CalcError.syntax
        }
    }

    // MARK: functions

    static func call(_ name: String, _ arguments: [AST], _ context: EvalContext) throws -> Value {

        func argument(_ i: Int) throws -> Scalar {
            guard i < arguments.count else { throw CalcError.syntax }
            guard let s = try evaluate(arguments[i], context).asScalar else { throw CalcError.syntax }
            return s
        }

        func vectorArgument(_ i: Int) throws -> [Scalar] {
            guard i < arguments.count else { throw CalcError.syntax }
            guard case .vector(let items) = try evaluate(arguments[i], context) else {
                throw CalcError.dimension
            }
            return items
        }

        let angle = context.angle

        switch name {
        case "sin": return .scalar(try Num.sin(try argument(0), angle))
        case "cos": return .scalar(try Num.cos(try argument(0), angle))
        case "tan": return .scalar(try Num.tan(try argument(0), angle))
        case "sin⁻¹": return .scalar(try Num.asin(try argument(0), angle))
        case "cos⁻¹": return .scalar(try Num.acos(try argument(0), angle))
        case "tan⁻¹": return .scalar(try Num.atan(try argument(0), angle))
        case "sinh": return .scalar(try Num.sinh(try argument(0)))
        case "cosh": return .scalar(try Num.cosh(try argument(0)))
        case "tanh": return .scalar(try Num.tanh(try argument(0)))
        case "sinh⁻¹": return .scalar(try Num.asinh(try argument(0)))
        case "cosh⁻¹": return .scalar(try Num.acosh(try argument(0)))
        case "tanh⁻¹": return .scalar(try Num.atanh(try argument(0)))

        case "sqrt": return .scalar(try Num.squareRoot(try argument(0)))
        case "cbrt": return .scalar(try Num.cubeRoot(try argument(0)))
        case "nroot": return .scalar(try Num.nthRoot(try argument(0), try argument(1)))

        case "log":
            if arguments.count == 2 {
                return .scalar(try Num.logBase(try argument(0), try argument(1)))
            }
            return .scalar(try Num.log10(try argument(0)))
        case "logb": return .scalar(try Num.logBase(try argument(0), try argument(1)))
        case "ln": return .scalar(try Num.naturalLog(try argument(0)))
        case "e^": return .scalar(try Num.exponential(try argument(0)))
        case "10^": return .scalar(try Num.powerOfTen(try argument(0)))

        case "Abs":
            guard !arguments.isEmpty else { throw CalcError.syntax }
            let value = try evaluate(arguments[0], context)
            if case .vector(let items) = value {
                return .scalar(Scalar.number(vectorLength(items)))
            }
            guard let s = value.asScalar else { throw CalcError.syntax }
            return .scalar(Num.magnitude(s))

        case "Int": return .scalar(try Num.integerPart(try argument(0)))
        case "Intg": return .scalar(try Num.floorPart(try argument(0)))
        case "GCD": return .scalar(try Num.greatestCommonDivisor(try argument(0), try argument(1)))
        case "LCM": return .scalar(try Num.leastCommonMultiple(try argument(0), try argument(1)))

        case "Rnd":
            let x = try argument(0).re.v
            guard let digits = context.fixDigits else { return .scalar(Scalar.number(x)) }
            let scale = pow(10.0, Double(digits))
            return .scalar(Scalar.number((x * scale).rounded() / scale))

        case "Ran#":
            return .scalar(Scalar.number(Double(Int.random(in: 0..<1000)) / 1000))

        case "RanInt":
            let low = Int(try argument(0).re.v.rounded())
            let high = Int(try argument(1).re.v.rounded())
            if high < low { throw CalcError.argument }
            return .scalar(Scalar.number(Double(Int.random(in: low...high))))

        case "Pol":
            let x = try argument(0).re.v
            let y = try argument(1).re.v
            let r = hypot(x, y)
            let theta = Num.fromRadians(atan2(y, x), angle)
            context.variables["x"] = Scalar.number(r)
            context.variables["y"] = Scalar.number(theta)
            return .pair(Scalar.number(r), Scalar.number(theta), "r", "θ")

        case "Rec":
            let r = try argument(0).re.v
            let theta = Num.toRadians(try argument(1), angle)
            var x = r * cos(theta)
            var y = r * sin(theta)
            if abs(x) < 1e-12 { x = 0 }
            if abs(y) < 1e-12 { y = 0 }
            context.variables["x"] = Scalar.number(x)
            context.variables["y"] = Scalar.number(y)
            return .pair(Scalar.number(x), Scalar.number(y), "x", "y")

        case "Arg": return .scalar(Num.argument(try argument(0), angle))
        case "Conjg": return .scalar(Num.conjugate(try argument(0)))
        case "ReP": return .scalar(Num.realPart(try argument(0)))
        case "ImP": return .scalar(Num.imaginaryPart(try argument(0)))

        case "VctA", "VctB", "VctC", "VctD":
            guard let components = context.vectors[name] else { throw CalcError.dimension }
            return .vector(components.map { Scalar.number($0) })

        case "DotP":
            return .scalar(try dotProduct(try vectorArgument(0), try vectorArgument(1)))

        case "Angle":
            let u = try vectorArgument(0)
            let w = try vectorArgument(1)
            let lengths = vectorLength(u) * vectorLength(w)
            if lengths == 0 { throw CalcError.math }
            var c = try dotProduct(u, w).re.v / lengths
            c = max(-1, min(1, c))
            return .scalar(Scalar.number(Num.fromRadians(acos(c), angle)))

        case "UnitV":
            let u = try vectorArgument(0)
            let length = vectorLength(u)
            if length == 0 { throw CalcError.math }
            var out: [Scalar] = []
            for item in u { out.append(try Num.divide(item, Scalar.number(length))) }
            return .vector(out)

        case "f", "g":
            guard let definition = context.definitions[name], !definition.isEmpty else {
                throw CalcError.argument
            }
            if context.depth > 8 { throw CalcError.stack }
            let saved = context.variables["x"]
            context.variables["x"] = try argument(0)
            context.depth += 1
            defer {
                context.depth -= 1
                context.variables["x"] = saved
            }
            return try run(definition, context)

        default:
            if let statistic = context.statistics[name] {
                if !statistic.isFinite { throw CalcError.math }
                return .scalar(Scalar.number(statistic))
            }
            throw CalcError.syntax
        }
    }
}
