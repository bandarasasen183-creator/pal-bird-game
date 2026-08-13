//
//  SelfTest.swift
//
//  The same checks the JavaScript engine is tested with, runnable on the
//  device from SETTINGS ▸ About ▸ Self Test. Useful after any change to the
//  exact arithmetic, and a quick way to confirm a build is behaving.
//

import Foundation

enum SelfTest {

    struct Result {
        var passed = 0
        var failures: [String] = []
        var total: Int { passed + failures.count }
        var summary: String { "\(passed)/\(total) passed" }
    }

    private static func text(_ s: String) -> NodeList { NodeList.text(s) }

    private static func list(_ nodes: [Node]) -> NodeList { NodeList(nodes) }

    /// Evaluate and format, the way the display would.
    private static func shown(_ nodes: [Node],
                              angle: AngleUnit = .degree,
                              complex: Bool = false,
                              settings: CalcSettings = CalcSettings(),
                              variables: [String: Scalar] = [:],
                              vectors: [String: [Double]] = [:]) -> String {
        let context = EvalContext()
        context.angle = angle
        context.complexEnabled = complex
        context.variables = variables
        context.vectors = vectors
        do {
            let value = try Evaluator.run(NodeList(nodes), context)
            return Formatter.valueToText(value, settings)
        } catch let error as CalcError {
            return error.message
        } catch {
            return "ERROR"
        }
    }

    private static func number(_ nodes: [Node],
                               angle: AngleUnit = .degree,
                               complex: Bool = false,
                               variables: [String: Scalar] = [:],
                               vectors: [String: [Double]] = [:]) -> Double? {
        let context = EvalContext()
        context.angle = angle
        context.complexEnabled = complex
        context.variables = variables
        context.vectors = vectors
        do {
            return try Evaluator.run(NodeList(nodes), context).realValue
        } catch {
            return nil
        }
    }

    static func run() -> Result {
        var result = Result()

        func check(_ label: String, _ actual: String, _ expected: String) {
            if actual == expected { result.passed += 1 }
            else { result.failures.append("\(label): got \(actual), wanted \(expected)") }
        }

        func close(_ label: String, _ actual: Double?, _ expected: Double) {
            guard let actual = actual else {
                result.failures.append("\(label): threw")
                return
            }
            if abs(actual - expected) < 1e-9 * Swift.max(1, abs(expected)) { result.passed += 1 }
            else { result.failures.append("\(label): got \(actual), wanted \(expected)") }
        }

        // arithmetic and precedence
        check("1+1", shown(text("1+1").items), "2")
        check("2+3×4", shown(text("2+3×4").items), "14")
        check("10−4−3", shown(text("10−4−3").items), "3")
        check("−2 squared", shown([Node.ch("−"), Node.ch("2"), Node.post("²")]), "−4")
        check("(−2) squared",
              shown([Node.bracket(text("−2")), Node.post("²")]), "4")

        // implied multiplication: tight in front of pi, loose in front of a bracket
        close("6÷2π", number(text("6÷2π").items), 6 / (2 * Double.pi))
        close("6÷2(1+2)", number(text("6÷2").items + [Node.bracket(text("1+2"))]), 9)

        // exact values
        check("1/3", shown([Node.fraction(text("1"), text("3"))]), "(1)/(3)")
        check("2/4 reduces", shown([Node.fraction(text("2"), text("4"))]), "(1)/(2)")
        check("1/3+1/6", shown([Node.fraction(text("1"), text("3")), Node.ch("+"),
                                Node.fraction(text("1"), text("6"))]), "(1)/(2)")
        check("√8", shown([Node.radical(text("8"))]), "2√(2)")
        check("√9", shown([Node.radical(text("9"))]), "3")
        check("√2×√3", shown([Node.radical(text("2")), Node.ch("×"),
                              Node.radical(text("3"))]), "√(6)")
        check("1/√2", shown([Node.fraction(text("1"), list([Node.radical(text("2"))]))]),
              "(√(2))/(2)")
        check("2π", shown(text("2π").items), "2π")
        check("π/3", shown([Node.fraction(list([Node.ch("π")]), text("3"))]), "(π)/(3)")
        check("0.25", shown(text("0.25").items), "(1)/(4)")

        var mixed = CalcSettings()
        mixed.fraction = .mixed
        check("mixed 7/4", shown([Node.fraction(text("7"), text("4"))], settings: mixed),
              "1+(3)/(4)")

        var decimalOut = CalcSettings()
        decimalOut.inputOutput = .mathDecimal
        check("decimal output", shown([Node.fraction(text("1"), text("4"))], settings: decimalOut),
              "0.25")

        // trigonometry
        check("sin30", shown([Node.function("sin", text("30"))]), "(1)/(2)")
        check("cos30", shown([Node.function("cos", text("30"))]), "(√(3))/(2)")
        check("tan45", shown([Node.function("tan", text("45"))]), "1")
        check("sin15", shown([Node.function("sin", text("15"))]), "(√(6)−√(2))/(4)")
        check("tan90", shown([Node.function("tan", text("90"))]), "Math ERROR")
        check("sin(π/6) radians",
              shown([Node.function("sin", list([Node.fraction(list([Node.ch("π")]), text("6"))]))],
                    angle: .radian), "(1)/(2)")
        check("asin(1/2)",
              shown([Node.function("sin⁻¹", list([Node.fraction(text("1"), text("2"))]))]), "30")
        check("atan(1) radians",
              shown([Node.function("tan⁻¹", text("1"))], angle: .radian), "(π)/(4)")
        close("sin100 gradians", number([Node.function("sin", text("100"))], angle: .gradian), 1)

        // powers, roots, logs
        close("2^10", number([Node.ch("2"), Node.superscript(text("10"))]), 1024)
        check("2⁻¹", shown([Node.ch("2"), Node.post("⁻¹")]), "(1)/(2)")
        check("cube root 27", shown([Node.nthRoot(text("3"), text("27"))]), "3")
        close("log100", number([Node.function("log", text("100"))]), 2)
        close("ln e", number([Node.function("ln", list([Node.ch("e")]))]), 1)
        close("log2 32", number([Node.logBase(text("2"), text("32"))]), 5)
        close("5!", number([Node.ch("5"), Node.post("!")]), 120)
        close("10 nCr 3", number(text("10").items + [Node.ch("nCr")] + text("3").items), 120)
        close("10 nPr 3", number(text("10").items + [Node.ch("nPr")] + text("3").items), 720)
        close("GCD", number([Node.function("GCD", text("12,18"))]), 6)
        close("LCM", number([Node.function("LCM", text("4,6"))]), 12)
        close("|−5|", number([Node.absolute(text("−5"))]), 5)
        close("50%", number([Node.ch("5"), Node.ch("0"), Node.post("%")]), 0.5)

        // errors
        check("1÷0", shown(text("1÷0").items), "Math ERROR")
        check("√−1", shown([Node.radical(text("−1"))]), "Math ERROR")
        check("1+", shown(text("1+").items), "Syntax ERROR")

        // complex
        check("(1+2i)+(3−i)",
              shown([Node.bracket(text("1+2i")), Node.ch("+"), Node.bracket(text("3−i"))],
                    complex: true), "4+i")
        check("(1+i)(1−i)",
              shown([Node.bracket(text("1+i")), Node.bracket(text("1−i"))], complex: true), "2")
        check("i²", shown([Node.ch("i"), Node.post("²")], complex: true), "−1")
        close("|3+4i|", number([Node.absolute(text("3+4i"))], complex: true), 5)
        check("conjugate", shown([Node.function("Conjg", text("3+4i"))], complex: true), "3−4i")

        // number formatting
        var norm1 = CalcSettings()
        norm1.numberFormat = NumberFormat(mode: .norm, value: 1)
        check("Norm1 tiny", Formatter.numberToString(0.0001, norm1), "1×10^-4")
        var norm2 = CalcSettings()
        norm2.numberFormat = NumberFormat(mode: .norm, value: 2)
        check("Norm2 tiny", Formatter.numberToString(0.0001, norm2), "0.0001")
        var fix2 = CalcSettings()
        fix2.numberFormat = NumberFormat(mode: .fix, value: 2)
        check("Fix 2", Formatter.numberToString(1.0 / 3.0, fix2), "0.33")
        var sci3 = CalcSettings()
        sci3.numberFormat = NumberFormat(mode: .sci, value: 3)
        check("Sci 3", Formatter.numberToString(12345, sci3), "1.23×10^4")
        check("ten digits", Formatter.numberToString(1.0 / 3.0, norm1), "0.3333333333")
        var grouped = CalcSettings()
        grouped.digitSeparator = true
        check("separator", Formatter.numberToString(1234567, grouped), "1,234,567")

        // vectors
        let vectors = ["VctA": [1.0, 2, 3], "VctB": [4.0, 5, 6]]
        check("vector sum",
              shown([Node.function("VctA"), Node.ch("+"), Node.function("VctB")],
                    vectors: vectors), "[5 7 9]")
        check("cross product",
              shown([Node.function("VctA"), Node.ch("×"), Node.function("VctB")],
                    vectors: vectors), "[−3 6 −3]")
        close("dot product",
              number([Node.function("DotP", list([Node.function("VctA"), Node.ch(","),
                                                  Node.function("VctB")]))], vectors: vectors), 32)

        // verify
        check("verify true", shown(text("1+1=2").items), "TRUE")
        check("verify false", shown(text("1+1=3").items), "FALSE")
        check("verify >", shown(text("3>2").items), "TRUE")

        // distributions
        close("binomial PD", Distributions.binomialPD(3, 10, 0.5), 0.1171875)
        close("normal CD ±1σ",
              Distributions.normalCDF(1) - Distributions.normalCDF(-1), 0.6826894921370859)
        close("inverse normal", Distributions.inverseNormalCDF(0.975), 1.9599639845400545)
        close("poisson PD", Distributions.poissonPD(2, 3), 0.22404180765538775)

        // statistics
        let rows: [[Double]] = [[1], [2], [4], [8]]
        let stats = Stats.variables(rows: rows, type: .oneVariable, useFrequency: false)
        let lookup = Dictionary(uniqueKeysWithValues: stats.map { ($0.0, $0.1) })
        close("n", lookup["n"], 4)
        close("Σx", lookup["Σx"], 15)
        close("mean", lookup["x̄"], 3.75)
        close("median", lookup["Med"], 3)

        return result
    }
}
