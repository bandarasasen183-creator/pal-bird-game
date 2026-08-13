//
//  Distributions.swift
//
//  Probability distributions for the Distribution app. The normal functions
//  go through the regularised incomplete gamma function so they hold full
//  double precision, rather than the 1e-7 rational approximations that would
//  show up in the tenth digit the calculator displays.
//

import Foundation

enum DistributionType: String, Codable, CaseIterable {
    case binomialPD, binomialCD
    case poissonPD, poissonCD
    case normalPD, normalCD, inverseNormal

    var label: String {
        switch self {
        case .binomialPD: return "Binomial PD"
        case .binomialCD: return "Binomial CD"
        case .poissonPD: return "Poisson PD"
        case .poissonCD: return "Poisson CD"
        case .normalPD: return "Normal PD"
        case .normalCD: return "Normal CD"
        case .inverseNormal: return "Inverse Normal"
        }
    }

    var fields: [String] {
        switch self {
        case .binomialPD, .binomialCD: return ["x", "N", "p"]
        case .poissonPD, .poissonCD: return ["x", "λ"]
        case .normalPD: return ["x", "σ", "μ"]
        case .normalCD: return ["Lower", "Upper", "σ", "μ"]
        case .inverseNormal: return ["Area", "σ", "μ"]
        }
    }

    var resultLabel: String {
        self == .inverseNormal ? "x" : "p"
    }

    var defaults: [String: Double] {
        switch self {
        case .normalPD, .normalCD: return ["σ": 1, "μ": 0]
        case .inverseNormal: return ["σ": 1, "μ": 0]
        default: return [:]
        }
    }
}

enum Distributions {

    // MARK: gamma

    private static let lanczos: [Double] = [
        76.18009172947146, -86.50532032941677, 24.01409824083091,
        -1.231739572450155, 0.1208650973866179e-2, -0.5395239384953e-5
    ]

    static func logGamma(_ x: Double) -> Double {
        var y = x
        var tmp = x + 5.5
        tmp -= (x + 0.5) * log(tmp)
        var series = 1.000000000190015
        for value in lanczos {
            y += 1
            series += value / y
        }
        return -tmp + log(2.5066282746310005 * series / x)
    }

    /// Regularised lower incomplete gamma P(a, x).
    static func lowerGamma(_ a: Double, _ x: Double) -> Double {
        if x < 0 || a <= 0 { return Double.nan }
        if x == 0 { return 0 }

        if x < a + 1 {
            var ap = a
            var sum = 1 / a
            var delta = sum
            for _ in 0..<500 {
                ap += 1
                delta *= x / ap
                sum += delta
                if abs(delta) < abs(sum) * 1e-16 { break }
            }
            return sum * exp(-x + a * log(x) - logGamma(a))
        }

        var b = x + 1 - a
        var c = 1e300
        var d = 1 / b
        var h = d
        for i in 1..<500 {
            let an = -Double(i) * (Double(i) - a)
            b += 2
            d = an * d + b
            if abs(d) < 1e-300 { d = 1e-300 }
            c = b + an / c
            if abs(c) < 1e-300 { c = 1e-300 }
            d = 1 / d
            let step = d * c
            h *= step
            if abs(step - 1) < 1e-16 { break }
        }
        return 1 - exp(-x + a * log(x) - logGamma(a)) * h
    }

    static func erf(_ x: Double) -> Double {
        x < 0 ? -lowerGamma(0.5, x * x) : lowerGamma(0.5, x * x)
    }

    // MARK: normal

    static func normalCDF(_ z: Double) -> Double {
        0.5 * (1 + erf(z / 2.0.squareRoot()))
    }

    static func normalPDF(_ x: Double, mean: Double, deviation: Double) -> Double {
        let z = (x - mean) / deviation
        return exp(-0.5 * z * z) / (deviation * (2 * Double.pi).squareRoot())
    }

    /// Inverse standard normal (Acklam), refined with one Halley step.
    static func inverseNormalCDF(_ p: Double) -> Double {
        if p <= 0 || p >= 1 { return Double.nan }
        let a: [Double] = [-3.969683028665376e+01, 2.209460984245205e+02,
                           -2.759285104469687e+02, 1.383577518672690e+02,
                           -3.066479806614716e+01, 2.506628277459239e+00]
        let b: [Double] = [-5.447609879822406e+01, 1.615858368580409e+02,
                           -1.556989798598866e+02, 6.680131188771972e+01,
                           -1.328068155288572e+01]
        let c: [Double] = [-7.784894002430293e-03, -3.223964580411365e-01,
                           -2.400758277161838e+00, -2.549732539343734e+00,
                           4.374664141464968e+00, 2.938163982698783e+00]
        let d: [Double] = [7.784695709041462e-03, 3.224671290700398e-01,
                           2.445134137142996e+00, 3.754408661907416e+00]

        let low = 0.02425
        var x = 0.0
        if p < low {
            let q = (-2 * log(p)).squareRoot()
            x = (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5])
                / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        } else if p <= 1 - low {
            let q = p - 0.5
            let r = q * q
            x = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q
                / (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1)
        } else {
            let q = (-2 * log(1 - p)).squareRoot()
            x = -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5])
                / ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1)
        }

        let error = normalCDF(x) - p
        let u = error * (2 * Double.pi).squareRoot() * exp(x * x / 2)
        return x - u / (1 + x * u / 2)
    }

    // MARK: discrete

    static func binomialPD(_ x: Double, _ n: Double, _ p: Double) -> Double {
        if x < 0 || x > n || x != x.rounded() { return 0 }
        if p < 0 || p > 1 { return Double.nan }
        if p == 0 { return x == 0 ? 1 : 0 }
        if p == 1 { return x == n ? 1 : 0 }
        let coefficient = logGamma(n + 1) - logGamma(x + 1) - logGamma(n - x + 1)
        return exp(coefficient + x * log(p) + (n - x) * log(1 - p))
    }

    static func binomialCD(_ x: Double, _ n: Double, _ p: Double) -> Double {
        if x < 0 { return 0 }
        let top = min(x.rounded(.down), n)
        if top > 1_000_000 { return Double.nan }
        var sum = 0.0
        var k = 0.0
        while k <= top {
            sum += binomialPD(k, n, p)
            k += 1
        }
        return min(1, sum)
    }

    static func poissonPD(_ x: Double, _ lambda: Double) -> Double {
        if x < 0 || x != x.rounded() { return 0 }
        if lambda <= 0 { return Double.nan }
        return exp(-lambda + x * log(lambda) - logGamma(x + 1))
    }

    static func poissonCD(_ x: Double, _ lambda: Double) -> Double {
        if x < 0 { return 0 }
        let top = x.rounded(.down)
        if top > 1_000_000 { return Double.nan }
        var sum = 0.0
        var k = 0.0
        while k <= top {
            sum += poissonPD(k, lambda)
            k += 1
        }
        return min(1, sum)
    }

    // MARK: dispatch

    static func evaluate(_ type: DistributionType, _ values: [String: Double]) throws -> Double {
        func field(_ name: String) throws -> Double {
            guard let v = values[name], v.isFinite else { throw CalcError.argument }
            return v
        }

        var result = Double.nan
        switch type {
        case .binomialPD:
            result = binomialPD(try field("x"), try field("N"), try field("p"))
        case .binomialCD:
            result = binomialCD(try field("x"), try field("N"), try field("p"))
        case .poissonPD:
            result = poissonPD(try field("x"), try field("λ"))
        case .poissonCD:
            result = poissonCD(try field("x"), try field("λ"))
        case .normalPD:
            let deviation = try field("σ")
            if deviation <= 0 { throw CalcError.math }
            result = normalPDF(try field("x"), mean: try field("μ"), deviation: deviation)
        case .normalCD:
            let deviation = try field("σ")
            if deviation <= 0 { throw CalcError.math }
            let mean = try field("μ")
            let upper = (try field("Upper") - mean) / deviation
            let lower = (try field("Lower") - mean) / deviation
            result = normalCDF(upper) - normalCDF(lower)
        case .inverseNormal:
            let area = try field("Area")
            if area <= 0 || area >= 1 { throw CalcError.math }
            let deviation = try field("σ")
            if deviation <= 0 { throw CalcError.math }
            result = inverseNormalCDF(area) * deviation + (try field("μ"))
        }

        if !result.isFinite { throw CalcError.math }
        return result
    }
}
