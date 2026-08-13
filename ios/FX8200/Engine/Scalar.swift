//
//  Scalar.swift
//
//  The number the calculator actually computes with: a real and an imaginary
//  component, each carrying an optional exact form beside the double it
//  evaluates to. Every operation keeps the exact form when it can and quietly
//  drops to the double when it cannot, which is what the hardware does.
//

import Foundation

// The names below collide with members of `Num`, so the C library versions are
// wrapped once here at file scope where the plain names are unambiguous.
private func realSin(_ x: Double) -> Double { sin(x) }
private func realCos(_ x: Double) -> Double { cos(x) }
private func realTan(_ x: Double) -> Double { tan(x) }
private func realAsin(_ x: Double) -> Double { asin(x) }
private func realAcos(_ x: Double) -> Double { acos(x) }
private func realAtan(_ x: Double) -> Double { atan(x) }
private func realSinh(_ x: Double) -> Double { sinh(x) }
private func realCosh(_ x: Double) -> Double { cosh(x) }
private func realTanh(_ x: Double) -> Double { tanh(x) }
private func realAsinh(_ x: Double) -> Double { asinh(x) }
private func realAcosh(_ x: Double) -> Double { acosh(x) }
private func realAtanh(_ x: Double) -> Double { atanh(x) }
private func realLog10(_ x: Double) -> Double { log10(x) }


// MARK: - errors

enum CalcError: Error {
    case math
    case syntax
    case argument
    case range
    case dimension
    case stack

    var message: String {
        switch self {
        case .math: return "Math ERROR"
        case .syntax: return "Syntax ERROR"
        case .argument: return "Argument ERROR"
        case .range: return "Range ERROR"
        case .dimension: return "Dimension ERROR"
        case .stack: return "Stack ERROR"
        }
    }
}

enum AngleUnit: String, Equatable {
    case degree = "D"
    case radian = "R"
    case gradian = "G"
}

// MARK: - components

struct Part {
    var v: Double
    var ex: Exact?

    init(_ v: Double, _ ex: Exact? = nil) {
        self.v = v
        self.ex = ex
    }

    var isZero: Bool { v == 0 && (ex == nil || Ex.isZero(ex)) }

    static func number(_ v: Double) -> Part {
        v.isFinite ? Part(v, Ex.fromDouble(v)) : Part(v, nil)
    }

    static func zero() -> Part { Part(0, Ex.zero()) }

    /// Keep an exact form only while it still agrees with the double.
    static func settle(_ v: Double, _ ex: Exact?) -> Part {
        guard let candidate = ex else { return Part(v, nil) }
        let ev = Ex.value(candidate)
        if !ev.isFinite { return Part(v, nil) }
        if v.isFinite && abs(ev - v) > 1e-9 * max(1, abs(v)) { return Part(v, nil) }
        return Part(ev, candidate)
    }
}

struct Scalar {
    var re: Part
    var im: Part

    init(_ re: Part, _ im: Part = Part.zero()) {
        self.re = re
        self.im = im
    }

    static func number(_ v: Double) -> Scalar { Scalar(Part.number(v)) }
    static func exact(_ e: Exact) -> Scalar { Scalar(Part(Ex.value(e), e)) }
    static func imaginaryUnit() -> Scalar { Scalar(Part.zero(), Part(1, Ex.one())) }

    var isReal: Bool { im.isZero }
    var real: Double { re.v }
}

// MARK: - the function library

enum Num {

    // MARK: component arithmetic

    static func padd(_ a: Part, _ b: Part) -> Part {
        Part.settle(a.v + b.v, Ex.add(a.ex, b.ex))
    }

    static func psub(_ a: Part, _ b: Part) -> Part {
        Part.settle(a.v - b.v, Ex.subtract(a.ex, b.ex))
    }

    static func pmul(_ a: Part, _ b: Part) -> Part {
        Part.settle(a.v * b.v, Ex.multiply(a.ex, b.ex))
    }

    static func pdiv(_ a: Part, _ b: Part) throws -> Part {
        if b.isZero { throw CalcError.math }
        return Part.settle(a.v / b.v, Ex.divide(a.ex, b.ex))
    }

    static func pneg(_ a: Part) -> Part {
        Part(-a.v, Ex.negate(a.ex))
    }

    // MARK: scalar arithmetic

    static func add(_ a: Scalar, _ b: Scalar) -> Scalar {
        Scalar(padd(a.re, b.re), padd(a.im, b.im))
    }

    static func subtract(_ a: Scalar, _ b: Scalar) -> Scalar {
        Scalar(psub(a.re, b.re), psub(a.im, b.im))
    }

    static func negate(_ a: Scalar) -> Scalar {
        Scalar(pneg(a.re), pneg(a.im))
    }

    static func multiply(_ a: Scalar, _ b: Scalar) -> Scalar {
        if a.isReal && b.isReal { return Scalar(pmul(a.re, b.re)) }
        return Scalar(psub(pmul(a.re, b.re), pmul(a.im, b.im)),
                      padd(pmul(a.re, b.im), pmul(a.im, b.re)))
    }

    static func divide(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        if b.isReal {
            if b.re.isZero { throw CalcError.math }
            return Scalar(try pdiv(a.re, b.re), try pdiv(a.im, b.re))
        }
        let den = padd(pmul(b.re, b.re), pmul(b.im, b.im))
        if den.isZero { throw CalcError.math }
        let realTop = padd(pmul(a.re, b.re), pmul(a.im, b.im))
        let imagTop = psub(pmul(a.im, b.re), pmul(a.re, b.im))
        return Scalar(try pdiv(realTop, den), try pdiv(imagTop, den))
    }

    static func requireReal(_ s: Scalar) throws -> Double {
        if !s.isReal { throw CalcError.math }
        return s.re.v
    }

    // MARK: angles

    static func toRadians(_ s: Scalar, _ unit: AngleUnit) -> Double {
        switch unit {
        case .degree: return s.re.v * Double.pi / 180
        case .gradian: return s.re.v * Double.pi / 200
        case .radian: return s.re.v
        }
    }

    static func fromRadians(_ v: Double, _ unit: AngleUnit) -> Double {
        switch unit {
        case .degree: return v * 180 / Double.pi
        case .gradian: return v * 200 / Double.pi
        case .radian: return v
        }
    }

    /// The angle in exact degrees, when there is one to be had.
    static func exactDegrees(_ s: Scalar, _ unit: AngleUnit) -> Exact? {
        guard let ex = s.re.ex else { return nil }
        switch unit {
        case .degree:
            return Ex.isRational(ex) ? ex : nil
        case .gradian:
            guard Ex.isRational(ex) else { return nil }
            return Ex.multiply(ex, Ex.rational(9, 10))
        case .radian:
            if Ex.isZero(ex) { return Ex.zero() }
            guard ex.count == 1 else { return nil }
            let t = ex[0]
            guard t.p == 1, t.r == 1, let scaled = exMul(t.n, 180) else { return nil }
            return Ex.rational(scaled, t.d)
        }
    }

    /// Exact degrees back into whatever unit is on display.
    static func degreesToUnit(_ deg: Exact, _ unit: AngleUnit) -> Exact? {
        switch unit {
        case .degree:
            return deg
        case .gradian:
            return Ex.multiply(deg, Ex.rational(10, 9))
        case .radian:
            guard let f = Ex.asFraction(deg) else { return nil }
            let g = exGcd(f.0, 180)
            if g == 0 { return Ex.zero() }
            guard let den = exMul(f.1, 180 / g) else { return nil }
            return Ex.multiply(Ex.rational(f.0 / g, den), Ex.pi(1))
        }
    }

    // MARK: exact trigonometry

    private static let sinTable: [Int: Exact] = buildSinTable()

    private static func buildSinTable() -> [Int: Exact] {
        var base: [Int: Exact] = [:]
        base[0] = Ex.zero()
        base[90] = Ex.one()
        if let v = Ex.divide(Ex.subtract(Ex.surd(6), Ex.surd(2)), Ex.int(4)) { base[15] = v }
        if let v = Ex.rational(1, 2) { base[30] = v }
        if let v = Ex.divide(Ex.surd(2), Ex.int(2)) { base[45] = v }
        if let v = Ex.divide(Ex.surd(3), Ex.int(2)) { base[60] = v }
        if let v = Ex.divide(Ex.add(Ex.surd(6), Ex.surd(2)), Ex.int(4)) { base[75] = v }

        var table: [Int: Exact] = [:]
        var d = 0
        while d < 360 {
            var reference = d
            var sign = 1
            if d <= 90 { reference = d; sign = 1 }
            else if d <= 180 { reference = 180 - d; sign = 1 }
            else if d <= 270 { reference = d - 180; sign = -1 }
            else { reference = 360 - d; sign = -1 }

            if let v = base[reference] {
                if sign == 1 {
                    table[d] = v
                } else if let nv = Ex.negate(v) {
                    table[d] = nv
                }
            }
            d += 15
        }
        return table
    }

    private static func exactSin(ofDegrees deg: Exact) -> Exact? {
        guard let f = Ex.asFraction(deg), f.1 == 1 else { return nil }
        var d = f.0 % 360
        if d < 0 { d += 360 }
        guard d % 15 == 0 else { return nil }
        return sinTable[d]
    }

    private static func exactCos(ofDegrees deg: Exact) -> Exact? {
        guard let shifted = Ex.subtract(Ex.int(90), deg) else { return nil }
        return exactSin(ofDegrees: shifted)
    }

    private static func exactTan(ofDegrees deg: Exact) -> Exact? {
        guard let f = Ex.asFraction(deg), f.1 == 1 else { return nil }
        var d = f.0 % 180
        if d < 0 { d += 180 }
        guard d % 15 == 0, d != 90 else { return nil }
        guard let e = Ex.int(d),
              let s = exactSin(ofDegrees: e),
              let c = exactCos(ofDegrees: e), !Ex.isZero(c) else { return nil }
        return Ex.divide(s, c)
    }

    /// Clears the 1e-17 dust that sin leaves behind at multiples of pi.
    private static func cleanTrig(_ v: Double) -> Double {
        if abs(v) < 1e-13 { return 0 }
        let r = v.rounded()
        if abs(v - r) < 1e-13 && abs(r) <= 1 { return r }
        return v
    }

    static func sin(_ s: Scalar, _ unit: AngleUnit) throws -> Scalar {
        _ = try requireReal(s)
        if let deg = exactDegrees(s, unit), let e = exactSin(ofDegrees: deg) {
            return Scalar.exact(e)
        }
        return Scalar.number(cleanTrig(realSin(toRadians(s, unit))))
    }

    static func cos(_ s: Scalar, _ unit: AngleUnit) throws -> Scalar {
        _ = try requireReal(s)
        if let deg = exactDegrees(s, unit), let e = exactCos(ofDegrees: deg) {
            return Scalar.exact(e)
        }
        return Scalar.number(cleanTrig(realCos(toRadians(s, unit))))
    }

    static func tan(_ s: Scalar, _ unit: AngleUnit) throws -> Scalar {
        _ = try requireReal(s)
        if let deg = exactDegrees(s, unit) {
            if let f = Ex.asFraction(deg), f.1 == 1 {
                var d = f.0 % 180
                if d < 0 { d += 180 }
                if d == 90 { throw CalcError.math }
            }
            if let e = exactTan(ofDegrees: deg) { return Scalar.exact(e) }
        }
        let rad = toRadians(s, unit)
        if abs(realCos(rad)) < 1e-14 { throw CalcError.math }
        return Scalar.number(cleanTrig(realTan(rad)))
    }

    private static func inverseTrig(_ f: (Double) -> Double, _ s: Scalar,
                                    _ unit: AngleUnit,
                                    bounded: Bool) throws -> Scalar {
        let x = try requireReal(s)
        if bounded && (x < -1 || x > 1) { throw CalcError.math }
        let rad = f(x)
        let degrees = rad * 180 / Double.pi
        let rounded = degrees.rounded()
        if abs(degrees - rounded) < 1e-9, abs(rounded) < 1e9,
           Int(rounded) % 15 == 0,
           let base = Ex.int(Int(rounded)),
           let e = degreesToUnit(base, unit) {
            return Scalar.exact(e)
        }
        return Scalar.number(fromRadians(rad, unit))
    }

    static func asin(_ s: Scalar, _ u: AngleUnit) throws -> Scalar {
        try inverseTrig({ realAsin($0) }, s, u, bounded: true)
    }

    static func acos(_ s: Scalar, _ u: AngleUnit) throws -> Scalar {
        try inverseTrig({ realAcos($0) }, s, u, bounded: true)
    }

    static func atan(_ s: Scalar, _ u: AngleUnit) throws -> Scalar {
        try inverseTrig({ realAtan($0) }, s, u, bounded: false)
    }

    static func sinh(_ s: Scalar) throws -> Scalar {
        Scalar.number(realSinh(try requireReal(s)))
    }

    static func cosh(_ s: Scalar) throws -> Scalar {
        Scalar.number(realCosh(try requireReal(s)))
    }

    static func tanh(_ s: Scalar) throws -> Scalar {
        Scalar.number(realTanh(try requireReal(s)))
    }

    static func asinh(_ s: Scalar) throws -> Scalar {
        Scalar.number(realAsinh(try requireReal(s)))
    }

    static func acosh(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if x < 1 { throw CalcError.math }
        return Scalar.number(realAcosh(x))
    }

    static func atanh(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if x <= -1 || x >= 1 { throw CalcError.math }
        return Scalar.number(realAtanh(x))
    }

    // MARK: powers and roots

    static func squareRoot(_ s: Scalar) throws -> Scalar {
        if s.isReal {
            let x = s.re.v
            if x < 0 { throw CalcError.math }
            if let ex = s.re.ex {
                if let e = Ex.squareRoot(ex) { return Scalar.exact(e) }
                if let f = Ex.asFraction(ex), f.0 >= 0, let nd = exMul(f.0, f.1),
                   let g = Ex.divide(Ex.surd(nd), Ex.int(f.1)) {
                    return Scalar.exact(g)
                }
            }
            return Scalar.number(x.squareRoot())
        }
        let m = hypot(s.re.v, s.im.v)
        let re = ((m + s.re.v) / 2).squareRoot()
        let sign: Double = s.im.v < 0 ? -1 : 1
        let im = sign * ((m - s.re.v) / 2).squareRoot()
        return Scalar(Part.number(re), Part.number(im))
    }

    static func cubeRoot(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if let ex = s.re.ex, let e = Ex.root(ex, 3) { return Scalar.exact(e) }
        return Scalar.number(cbrt(x))
    }

    static func nthRoot(_ n: Scalar, _ s: Scalar) throws -> Scalar {
        let k = try requireReal(n)
        let x = try requireReal(s)
        if k == 0 { throw CalcError.math }
        let wholeK = (k == k.rounded())
        if x < 0 && !(wholeK && abs(k.truncatingRemainder(dividingBy: 2)) == 1) {
            throw CalcError.math
        }
        if let ex = s.re.ex, wholeK, abs(k) < 100, let e = Ex.root(ex, Int(k)) {
            return Scalar.exact(e)
        }
        let sign: Double = x < 0 ? -1 : 1
        return Scalar.number(sign * pow(abs(x), 1 / k))
    }

    static func power(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        if a.isReal && b.isReal {
            let base = a.re.v
            let e = b.re.v
            if let aex = a.re.ex, let bex = b.re.ex, Ex.isInteger(bex),
               let f = Ex.asFraction(bex), let p = Ex.power(aex, f.0) {
                return Scalar.exact(p)
            }
            if let aex = a.re.ex, let bex = b.re.ex, Ex.isRational(bex),
               let f = Ex.asFraction(bex), f.1 == 2,
               let r = Ex.squareRoot(aex), let q = Ex.power(r, f.0) {
                return Scalar.exact(q)
            }
            if base == 0 && e < 0 { throw CalcError.math }
            if base < 0 && e != e.rounded() { throw CalcError.math }
            let v = pow(base, e)
            if !v.isFinite { throw CalcError.math }
            return Scalar.number(v)
        }
        if b.isReal && b.re.v == b.re.v.rounded() && abs(b.re.v) <= 20 {
            let k = Int(b.re.v)
            var acc = Scalar.number(1)
            for _ in 0..<abs(k) { acc = multiply(acc, a) }
            return k < 0 ? try divide(Scalar.number(1), acc) : acc
        }
        throw CalcError.math
    }

    static func square(_ s: Scalar) -> Scalar { multiply(s, s) }

    static func reciprocal(_ s: Scalar) throws -> Scalar {
        try divide(Scalar.number(1), s)
    }

    static func magnitude(_ s: Scalar) -> Scalar {
        if s.isReal {
            if let ex = s.re.ex {
                if Ex.value(ex) < 0, let n = Ex.negate(ex) { return Scalar.exact(n) }
                return Scalar.exact(ex)
            }
            return Scalar.number(abs(s.re.v))
        }
        return Scalar.number(hypot(s.re.v, s.im.v))
    }

    // MARK: logarithms

    static func naturalLog(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if x <= 0 { throw CalcError.math }
        if x == 1 { return Scalar.number(0) }
        return Scalar.number(log(x))
    }

    static func log10(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if x <= 0 { throw CalcError.math }
        let v = realLog10(x)
        let r = v.rounded()
        if abs(v - r) < 1e-12 && abs(pow(10, r) - x) < 1e-9 * x {
            return Scalar.number(r)
        }
        return Scalar.number(v)
    }

    static func logBase(_ b: Scalar, _ s: Scalar) throws -> Scalar {
        let base = try requireReal(b)
        let x = try requireReal(s)
        if base <= 0 || base == 1 || x <= 0 { throw CalcError.math }
        let v = log(x) / log(base)
        let r = v.rounded()
        if abs(v - r) < 1e-12 && abs(pow(base, r) - x) < 1e-9 * max(1, x) {
            return Scalar.number(r)
        }
        return Scalar.number(v)
    }

    static func exponential(_ s: Scalar) throws -> Scalar {
        let v = exp(try requireReal(s))
        if !v.isFinite { throw CalcError.math }
        return Scalar.number(v)
    }

    static func powerOfTen(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        if let ex = s.re.ex, Ex.isInteger(ex), let f = Ex.asFraction(ex), abs(f.0) <= 12 {
            if f.0 >= 0 {
                if let e = Ex.int(Int(pow(10.0, Double(f.0)))) { return Scalar.exact(e) }
            } else {
                if let e = Ex.rational(1, Int(pow(10.0, Double(-f.0)))) { return Scalar.exact(e) }
            }
        }
        let v = pow(10, x)
        if !v.isFinite { throw CalcError.math }
        return Scalar.number(v)
    }

    // MARK: integers and probability

    static func factorial(_ s: Scalar) throws -> Scalar {
        let n = try requireReal(s)
        if n != n.rounded() || n < 0 || n > 69 { throw CalcError.math }
        var acc = 1.0
        var i = 2.0
        while i <= n {
            acc *= i
            i += 1
        }
        return Scalar.number(acc)
    }

    static func permutations(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        let n = try requireReal(a)
        let r = try requireReal(b)
        if n != n.rounded() || r != r.rounded() || n < 0 || r < 0 || r > n { throw CalcError.math }
        var acc = 1.0
        var i = 0.0
        while i < r {
            acc *= (n - i)
            i += 1
        }
        if !acc.isFinite { throw CalcError.math }
        return Scalar.number(acc)
    }

    static func combinations(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        let n = try requireReal(a)
        var r = try requireReal(b)
        if n != n.rounded() || r != r.rounded() || n < 0 || r < 0 || r > n { throw CalcError.math }
        r = min(r, n - r)
        var acc = 1.0
        var i = 1.0
        while i <= r {
            acc = acc * (n - r + i) / i
            i += 1
        }
        acc = acc.rounded()
        if !acc.isFinite { throw CalcError.math }
        return Scalar.number(acc)
    }

    static func greatestCommonDivisor(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        let x = abs(try requireReal(a))
        let y = abs(try requireReal(b))
        if x != x.rounded() || y != y.rounded() || x > 1e15 || y > 1e15 { throw CalcError.math }
        return Scalar.number(Double(exGcd(Int(x), Int(y))))
    }

    static func leastCommonMultiple(_ a: Scalar, _ b: Scalar) throws -> Scalar {
        let x = abs(try requireReal(a))
        let y = abs(try requireReal(b))
        if x != x.rounded() || y != y.rounded() || x > 1e15 || y > 1e15 { throw CalcError.math }
        let g = exGcd(Int(x), Int(y))
        if g == 0 { return Scalar.number(0) }
        return Scalar.number(x / Double(g) * y)
    }

    static func integerPart(_ s: Scalar) throws -> Scalar {
        let x = try requireReal(s)
        return Scalar.number(x < 0 ? x.rounded(.up) : x.rounded(.down))
    }

    static func floorPart(_ s: Scalar) throws -> Scalar {
        Scalar.number((try requireReal(s)).rounded(.down))
    }

    // MARK: complex helpers

    static func conjugate(_ s: Scalar) -> Scalar { Scalar(s.re, pneg(s.im)) }
    static func realPart(_ s: Scalar) -> Scalar { Scalar(s.re) }
    static func imaginaryPart(_ s: Scalar) -> Scalar { Scalar(s.im) }

    static func argument(_ s: Scalar, _ unit: AngleUnit) -> Scalar {
        let rad = atan2(s.im.v, s.re.v)
        let degrees = rad * 180 / Double.pi
        let rounded = degrees.rounded()
        if abs(degrees - rounded) < 1e-9, abs(rounded) < 1e9,
           Int(rounded) % 15 == 0,
           let base = Ex.int(Int(rounded)),
           let e = degreesToUnit(base, unit) {
            return Scalar.exact(e)
        }
        return Scalar.number(fromRadians(rad, unit))
    }
}
