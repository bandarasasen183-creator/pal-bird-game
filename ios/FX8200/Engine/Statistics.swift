//
//  Statistics.swift
//
//  The maths behind the Statistics app: summary figures, quartiles and the
//  seven regression models the hardware offers.
//

import Foundation

enum StatType: String, Codable, CaseIterable {
    case oneVariable
    case linear
    case quadratic
    case logarithmic
    case exponentialE
    case exponentialAB
    case power
    case inverse

    var label: String {
        switch self {
        case .oneVariable: return "1-Variable"
        case .linear: return "y=a+bx"
        case .quadratic: return "y=a+bx+cx²"
        case .logarithmic: return "y=a+b·ln(x)"
        case .exponentialE: return "y=a·e^(bx)"
        case .exponentialAB: return "y=a·b^x"
        case .power: return "y=a·x^b"
        case .inverse: return "y=a+b/x"
        }
    }

    var columnCount: Int { self == .oneVariable ? 1 : 2 }

    var columnNames: [String] {
        self == .oneVariable ? ["x"] : ["x", "y"]
    }
}

struct StatSample {
    var xs: [Double] = []
    var ys: [Double] = []
    var frequencies: [Double] = []
    var isPaired = false
}

enum Stats {

    /// Pull the editor rows apart into columns, honouring the frequency setting.
    static func sample(rows: [[Double]], type: StatType, useFrequency: Bool) -> StatSample {
        var out = StatSample()
        out.isPaired = type.columnCount > 1
        let frequencyColumn = type.columnCount
        for row in rows {
            let frequency = useFrequency
                ? (row.count > frequencyColumn ? row[frequencyColumn] : 1)
                : 1
            if frequency <= 0 { continue }
            out.xs.append(row.count > 0 ? row[0] : 0)
            if out.isPaired { out.ys.append(row.count > 1 ? row[1] : 0) }
            out.frequencies.append(frequency)
        }
        return out
    }

    static func expanded(_ s: StatSample) -> [Double] {
        var out: [Double] = []
        for i in s.xs.indices {
            let repeats = Int(s.frequencies[i].rounded())
            if repeats <= 0 || repeats > 100_000 { continue }
            for _ in 0..<repeats { out.append(s.xs[i]) }
        }
        return out.sorted()
    }

    static func median(_ sorted: [Double]) -> Double {
        if sorted.isEmpty { return Double.nan }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// Casio takes the median of each half, excluding the middle value when
    /// the count is odd.
    static func quartiles(_ sorted: [Double]) -> (q1: Double, med: Double, q3: Double) {
        if sorted.isEmpty { return (Double.nan, Double.nan, Double.nan) }
        let middle = sorted.count / 2
        let lower = Array(sorted[0..<middle])
        let upper = sorted.count % 2 == 1
            ? Array(sorted[(middle + 1)...])
            : Array(sorted[middle...])
        return (median(lower), median(sorted), median(upper))
    }

    struct Regression {
        var a = Double.nan
        var b = Double.nan
        var c: Double? = nil
        var r: Double? = nil
    }

    private static func linearFit(_ s: StatSample,
                                  _ mapX: (Double) -> Double,
                                  _ mapY: (Double) -> Double) -> Regression? {
        var n = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0
        for i in s.xs.indices {
            let x = mapX(s.xs[i])
            let y = mapY(i < s.ys.count ? s.ys[i] : 0)
            if !x.isFinite || !y.isFinite { return nil }
            let f = s.frequencies[i]
            n += f; sx += f * x; sy += f * y
            sxx += f * x * x; syy += f * y * y; sxy += f * x * y
        }
        let denominator = n * sxx - sx * sx
        if denominator == 0 { return nil }
        let b = (n * sxy - sx * sy) / denominator
        let a = (sy - b * sx) / n
        let spread = denominator * (n * syy - sy * sy)
        var result = Regression()
        result.a = a
        result.b = b
        result.r = spread > 0 ? (n * sxy - sx * sy) / spread.squareRoot() : nil
        return result
    }

    static func regression(_ s: StatSample, type: StatType) -> Regression? {
        let identity: (Double) -> Double = { $0 }
        switch type {
        case .linear:
            return linearFit(s, identity, identity)
        case .logarithmic:
            return linearFit(s, { log($0) }, identity)
        case .exponentialE:
            guard var fit = linearFit(s, identity, { log($0) }) else { return nil }
            fit.a = exp(fit.a)
            return fit
        case .exponentialAB:
            guard var fit = linearFit(s, identity, { log($0) }) else { return nil }
            fit.a = exp(fit.a)
            fit.b = exp(fit.b)
            return fit
        case .power:
            guard var fit = linearFit(s, { log($0) }, { log($0) }) else { return nil }
            fit.a = exp(fit.a)
            return fit
        case .inverse:
            return linearFit(s, { 1 / $0 }, identity)
        case .quadratic:
            return quadraticFit(s)
        case .oneVariable:
            return nil
        }
    }

    private static func quadraticFit(_ s: StatSample) -> Regression? {
        var n = 0.0
        var p = [0.0, 0.0, 0.0, 0.0, 0.0]     // sums of x^1 .. x^4 at indices 1...4
        var t = [0.0, 0.0, 0.0]               // sums of y, xy, x²y
        for i in s.xs.indices {
            let x = s.xs[i]
            let y = i < s.ys.count ? s.ys[i] : 0
            let f = s.frequencies[i]
            n += f
            var xp = 1.0
            for k in 1...4 {
                xp *= x
                p[k] += f * xp
            }
            t[0] += f * y
            t[1] += f * x * y
            t[2] += f * x * x * y
        }
        var matrix: [[Double]] = [
            [n, p[1], p[2], t[0]],
            [p[1], p[2], p[3], t[1]],
            [p[2], p[3], p[4], t[2]]
        ]
        guard let solution = solve(&matrix) else { return nil }
        var result = Regression()
        result.a = solution[0]
        result.b = solution[1]
        result.c = solution[2]
        return result
    }

    /// Gauss-Jordan on an augmented matrix.
    private static func solve(_ m: inout [[Double]]) -> [Double]? {
        let n = m.count
        for i in 0..<n {
            var pivot = i
            for r in (i + 1)..<n where abs(m[r][i]) > abs(m[pivot][i]) { pivot = r }
            if abs(m[pivot][i]) < 1e-12 { return nil }
            m.swapAt(i, pivot)
            for r in 0..<n where r != i {
                let factor = m[r][i] / m[i][i]
                for c in i...n { m[r][c] -= factor * m[i][c] }
            }
        }
        var out: [Double] = []
        for k in 0..<n { out.append(m[k][n] / m[k][k]) }
        return out
    }

    /// The named statistics variables, in the order the hardware lists them.
    static func variables(rows: [[Double]], type: StatType,
                          useFrequency: Bool) -> [(String, Double)] {
        let s = sample(rows: rows, type: type, useFrequency: useFrequency)
        var n = 0.0, sx = 0.0, sxx = 0.0, sy = 0.0, syy = 0.0, sxy = 0.0
        for i in s.xs.indices {
            let f = s.frequencies[i]
            let x = s.xs[i]
            let y = i < s.ys.count ? s.ys[i] : 0
            n += f; sx += f * x; sxx += f * x * x
            sy += f * y; syy += f * y * y; sxy += f * x * y
        }
        if n == 0 { return [] }

        let meanX = sx / n
        let populationVariance = sxx / n - meanX * meanX
        var out: [(String, Double)] = [
            ("n", n),
            ("Σx", sx),
            ("Σx²", sxx),
            ("x̄", meanX),
            ("σx", max(0, populationVariance).squareRoot()),
            ("sx", n > 1 ? (max(0, sxx - n * meanX * meanX) / (n - 1)).squareRoot() : Double.nan)
        ]

        let sorted = expanded(s)
        let q = quartiles(sorted)
        out.append(("minX", sorted.first ?? Double.nan))
        out.append(("Q1", q.q1))
        out.append(("Med", q.med))
        out.append(("Q3", q.q3))
        out.append(("maxX", sorted.last ?? Double.nan))

        if s.isPaired {
            let meanY = sy / n
            out.append(("Σy", sy))
            out.append(("Σy²", syy))
            out.append(("Σxy", sxy))
            out.append(("ȳ", meanY))
            out.append(("σy", max(0, syy / n - meanY * meanY).squareRoot()))
            out.append(("sy", n > 1 ? (max(0, syy - n * meanY * meanY) / (n - 1)).squareRoot()
                                    : Double.nan))
            if let fit = regression(s, type: type) {
                out.append(("a", fit.a))
                out.append(("b", fit.b))
                if let c = fit.c { out.append(("c", c)) }
                if let r = fit.r {
                    out.append(("r", r))
                    out.append(("r²", r * r))
                }
            }
        }
        return out
    }
}
