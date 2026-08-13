//
//  Exact.swift
//
//  Exact value arithmetic. A ClassWiz does not immediately reduce everything
//  to a double: 1/3 stays 1/3, sqrt(8) becomes 2*sqrt(2), sin(60 degrees)
//  becomes sqrt(3)/2 and 2*pi stays 2*pi until you ask for a decimal.
//
//  An exact value is a sum of terms, each of the form
//
//      (n / d) * sqrt(r) * pi^p        d > 0, r square free
//
//  Anything that cannot be written that way is represented as nil, and the
//  caller falls back to the double it has been carrying alongside.
//

import Foundation

// MARK: - overflow safe integer helpers
//
// Swift traps on integer overflow, so every multiplication inside the exact
// engine goes through these. A nil result means "too big to stay exact",
// which is a normal outcome here, not an error.

@inline(__always) func exMul(_ a: Int, _ b: Int) -> Int? {
    let (v, overflow) = a.multipliedReportingOverflow(by: b)
    return overflow ? nil : v
}

@inline(__always) func exAdd(_ a: Int, _ b: Int) -> Int? {
    let (v, overflow) = a.addingReportingOverflow(b)
    return overflow ? nil : v
}

func exGcd(_ a: Int, _ b: Int) -> Int {
    var x = a.magnitude
    var y = b.magnitude
    while y != 0 {
        let t = x % y
        x = y
        y = t
    }
    return Int(x)
}

func exLcm(_ a: Int, _ b: Int) -> Int? {
    let g = exGcd(a, b)
    if g == 0 { return 0 }
    return exMul(a / g, b)
}

// MARK: - terms

struct Term: Equatable {
    var n: Int      // numerator
    var d: Int      // denominator, always positive
    var r: Int      // radicand, square free, at least 1
    var p: Int      // power of pi

    var value: Double {
        var v = Double(n) / Double(d)
        if r != 1 { v *= Double(r).squareRoot() }
        if p != 0 { v *= pow(Double.pi, Double(p)) }
        return v
    }
}

typealias Exact = [Term]

enum Ex {

    static let limit = 1_000_000_000_000        // biggest integer we keep
    static let radicandLimit = 10_000_000       // biggest radicand we factorise

    static let zeroTerm = Term(n: 0, d: 1, r: 1, p: 0)

    /// Build a normalised term, or nil if it escapes the representable range.
    static func term(_ n0: Int, _ d0: Int, _ r0: Int, _ p: Int) -> Term? {
        var n = n0, d = d0, r = r0
        if d == 0 || r < 0 { return nil }
        if n == 0 || r == 0 { return zeroTerm }
        if d < 0 {
            if n == Int.min || d == Int.min { return nil }
            n = -n
            d = -d
        }

        if r > 1 {
            if r > radicandLimit { return nil }
            var f = 2
            while f * f <= r {
                let sq = f * f
                while r % sq == 0 {
                    r /= sq
                    guard let scaled = exMul(n, f) else { return nil }
                    n = scaled
                    if abs(n) > limit { return nil }
                }
                f += (f == 2) ? 1 : 2
            }
        }

        let g = exGcd(n, d)
        if g > 1 {
            n /= g
            d /= g
        }
        if abs(n) > limit || d > limit { return nil }
        return Term(n: n, d: d, r: r, p: p)
    }

    // MARK: sums

    /// Combine like terms, drop zeros and put them in display order.
    static func tidy(_ terms: [Term]) -> Exact? {
        var out: [Term] = []
        for t in terms {
            if t.n == 0 { continue }
            var merged = false
            for j in out.indices where out[j].r == t.r && out[j].p == t.p {
                let a = out[j]
                guard let l = exMul(a.n, t.d), let rr = exMul(t.n, a.d),
                      let sum = exAdd(l, rr), let den = exMul(a.d, t.d),
                      let m = term(sum, den, a.r, a.p) else { return nil }
                if m.n == 0 { out.remove(at: j) } else { out[j] = m }
                merged = true
                break
            }
            if !merged { out.append(t) }
        }
        if out.isEmpty { return [zeroTerm] }
        if out.count > 4 { return nil }

        // Positive terms first, then plain rationals before surds, so that
        // sin(15) reads (sqrt6 - sqrt2)/4 the way the hardware prints it.
        out.sort { a, b in
            let sa = a.n < 0 ? 1 : 0
            let sb = b.n < 0 ? 1 : 0
            if sa != sb { return sa < sb }
            if a.p != b.p { return a.p < b.p }
            return a.r < b.r
        }
        return out
    }

    // MARK: constructors

    static func zero() -> Exact { [zeroTerm] }
    static func one() -> Exact { [Term(n: 1, d: 1, r: 1, p: 0)] }

    static func int(_ k: Int) -> Exact? {
        guard let t = term(k, 1, 1, 0) else { return nil }
        return [t]
    }

    static func rational(_ n: Int, _ d: Int) -> Exact? {
        guard let t = term(n, d, 1, 0) else { return nil }
        return [t]
    }

    static func pi(_ p: Int = 1) -> Exact? {
        guard let t = term(1, 1, 1, p) else { return nil }
        return [t]
    }

    static func surd(_ r: Int) -> Exact? {
        guard let t = term(1, 1, r, 0) else { return nil }
        return [t]
    }

    /// A double becomes exact only when it is plainly a whole number.
    static func fromDouble(_ v: Double) -> Exact? {
        guard v.isFinite, v == v.rounded(), abs(v) <= Double(limit) else { return nil }
        return int(Int(v))
    }

    // MARK: predicates

    static func isZero(_ a: Exact?) -> Bool {
        guard let a = a else { return false }
        return a.count == 1 && a[0].n == 0
    }

    static func isRational(_ a: Exact?) -> Bool {
        guard let a = a else { return false }
        return a.count == 1 && a[0].r == 1 && a[0].p == 0
    }

    static func isInteger(_ a: Exact?) -> Bool {
        guard isRational(a), let a = a else { return false }
        return a[0].d == 1
    }

    static func asFraction(_ a: Exact?) -> (Int, Int)? {
        guard isRational(a), let a = a else { return nil }
        return (a[0].n, a[0].d)
    }

    static func value(_ a: Exact?) -> Double {
        guard let a = a else { return Double.nan }
        var s = 0.0
        for t in a { s += t.value }
        return s
    }

    // MARK: arithmetic

    static func negate(_ a: Exact?) -> Exact? {
        guard let a = a else { return nil }
        var out: [Term] = []
        out.reserveCapacity(a.count)
        for t in a {
            if t.n == Int.min { return nil }
            out.append(Term(n: -t.n, d: t.d, r: t.r, p: t.p))
        }
        return out
    }

    static func add(_ a: Exact?, _ b: Exact?) -> Exact? {
        guard let a = a, let b = b else { return nil }
        return tidy(a + b)
    }

    static func subtract(_ a: Exact?, _ b: Exact?) -> Exact? {
        guard let a = a, let nb = negate(b) else { return nil }
        return tidy(a + nb)
    }

    static func multiply(_ a: Exact?, _ b: Exact?) -> Exact? {
        guard let a = a, let b = b else { return nil }
        var out: [Term] = []
        for x in a {
            for y in b {
                guard let n = exMul(x.n, y.n), let d = exMul(x.d, y.d),
                      let r = exMul(x.r, y.r), let p = exAdd(x.p, y.p),
                      r <= radicandLimit, let t = term(n, d, r, p) else { return nil }
                out.append(t)
            }
        }
        return tidy(out)
    }

    /// Reciprocal of one term: 1 / ((n/d) sqrt(r) pi^p), using 1/sqrt(r) = sqrt(r)/r.
    private static func inverse(of t: Term) -> Term? {
        if t.n == 0 { return nil }
        guard let den = exMul(t.n, t.r) else { return nil }
        return term(t.d, den, t.r, -t.p)
    }

    static func divide(_ a: Exact?, _ b: Exact?) -> Exact? {
        guard let a = a, let b = b, !isZero(b) else { return nil }

        if b.count == 1 {
            guard let inv = inverse(of: b[0]) else { return nil }
            return multiply(a, [inv])
        }

        // Two term denominator: multiply through by the conjugate. Only valid
        // with no pi about, since pi squared would not cancel to a rational.
        if b.count == 2 && b[0].p == 0 && b[1].p == 0 {
            if b[1].n == Int.min { return nil }
            let conj = [b[0], Term(n: -b[1].n, d: b[1].d, r: b[1].r, p: b[1].p)]
            guard let num = multiply(a, conj), let den = multiply(b, conj),
                  den.count == 1, let inv = inverse(of: den[0]) else { return nil }
            return multiply(num, [inv])
        }
        return nil
    }

    static func power(_ a: Exact?, _ k: Int) -> Exact? {
        guard let a = a, abs(k) <= 40 else { return nil }
        if k == 0 { return isZero(a) ? nil : one() }
        var acc: Exact? = one()
        for _ in 0..<abs(k) {
            acc = multiply(acc, a)
            if acc == nil { return nil }
        }
        return k < 0 ? divide(one(), acc) : acc
    }

    /// Exact square root, where one exists.
    static func squareRoot(_ a: Exact?) -> Exact? {
        guard let a = a, a.count == 1 else { return nil }
        let t = a[0]
        if t.n < 0 { return nil }
        if t.n == 0 { return zero() }
        if t.r != 1 { return nil }              // sqrt of a surd is not representable
        if t.p % 2 != 0 { return nil }          // nor is sqrt of pi
        guard let nd = exMul(t.n, t.d), nd <= radicandLimit,
              let built = term(1, t.d, nd, t.p / 2) else { return nil }
        return tidy([built])
    }

    /// Exact n-th root, only when the result really is exact.
    static func root(_ a: Exact?, _ n: Int) -> Exact? {
        guard let a = a, n >= 2 else { return nil }
        if n == 2 { return squareRoot(a) }
        guard a.count == 1 else { return nil }
        let t = a[0]
        guard t.r == 1, t.p == 0 else { return nil }
        let sign: Double = t.n < 0 ? -1 : 1
        let rn = (sign * pow(Double(abs(t.n)), 1.0 / Double(n))).rounded()
        let rd = pow(Double(t.d), 1.0 / Double(n)).rounded()
        guard abs(rn) < 1e9, rd < 1e9 else { return nil }
        let in_ = Int(rn), id = Int(rd)
        guard let checkN = intPow(in_, n), let checkD = intPow(id, n),
              checkN == t.n, checkD == t.d else { return nil }
        return rational(in_, id)
    }

    private static func intPow(_ base: Int, _ exponent: Int) -> Int? {
        var acc = 1
        for _ in 0..<exponent {
            guard let next = exMul(acc, base) else { return nil }
            acc = next
        }
        return acc
    }

    static func equals(_ a: Exact?, _ b: Exact?) -> Bool {
        isZero(subtract(a, b))
    }

    /// Best rational approximation with a bounded denominator, which is what
    /// FORMAT uses to turn 0.75 back into 3/4.
    static func rationalise(_ v: Double, maxDenominator: Int = 1_000_000) -> Exact? {
        guard v.isFinite else { return nil }
        let sign = v < 0 ? -1 : 1
        let x = abs(v)
        if x > 1e10 { return nil }
        var h1 = 1, h0 = 0, k1 = 0, k0 = 1
        var b = x
        for _ in 0..<40 {
            let a = b.rounded(.down)
            guard abs(a) < 1e12 else { return nil }
            let ai = Int(a)
            guard let t1 = exMul(ai, h1), let h2 = exAdd(t1, h0),
                  let t2 = exMul(ai, k1), let k2 = exAdd(t2, k0) else { return nil }
            if k2 > maxDenominator { break }
            h0 = h1; h1 = h2
            k0 = k1; k1 = k2
            let approx = Double(h1) / Double(k1)
            if abs(approx - x) < 1e-13 * max(1, x) {
                return rational(sign * h1, k1)
            }
            let frac = b - a
            if frac < 1e-13 { break }
            b = 1 / frac
        }
        return nil
    }
}
