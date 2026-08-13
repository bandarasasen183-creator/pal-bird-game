//
//  Keys.swift
//
//  What is printed on each key, and what each key does to an expression that
//  is being edited.
//

import SwiftUI

enum KeyID: String, CaseIterable {
    case on, home, settings, back
    case up, down, left, right, ok, pageUp, pageDown
    case shift, variable, function, catalog, tools

    case xvar, fraction, radical, power, square, logBase
    case ans, sine, cosine, tangent, leftParen, rightParen

    case d7, d8, d9, del, allClear
    case d4, d5, d6, multiply, divide
    case d1, d2, d3, add, subtract
    case d0, dot, exponent, format, execute

    /// The digit this key types, if it is a digit key.
    var digit: String? {
        switch self {
        case .d0: return "0"
        case .d1: return "1"
        case .d2: return "2"
        case .d3: return "3"
        case .d4: return "4"
        case .d5: return "5"
        case .d6: return "6"
        case .d7: return "7"
        case .d8: return "8"
        case .d9: return "9"
        default: return nil
        }
    }

    /// Keys that put something into the expression, used to decide when a new
    /// entry begins after an answer.
    var isInput: Bool {
        if digit != nil { return true }
        switch self {
        case .fraction, .radical, .power, .square, .logBase, .xvar, .ans,
             .sine, .cosine, .tangent, .leftParen, .rightParen, .exponent,
             .dot, .add, .subtract, .multiply, .divide:
            return true
        default:
            return false
        }
    }

    /// Operators that continue from the previous answer, so pressing + after
    /// a result gives "Ans+".
    var continuesFromAnswer: Bool {
        switch self {
        case .add, .subtract, .multiply, .divide, .power, .square, .fraction:
            return true
        default:
            return false
        }
    }
}

// MARK: - key faces

enum KeyFace {
    case text(String)
    case symbol(String)         // an SF Symbol name
    case template(Template)

    enum Template {
        case fraction           // a box over a box
        case radical            // a root sign over a box
        case power              // a box with a raised box
        case squared            // a box with a raised two
        case logWithBase        // log with a lowered box
        case timesTenToThe      // x10 with a raised box
    }
}

struct KeyDef: Identifiable {
    let id: KeyID
    let face: KeyFace
    var shiftLabel: String? = nil
    var shiftTemplate: KeyFace.Template? = nil
    var topLabel: String? = nil
    var dark = false
    var accent = false
    var captionScale: CGFloat = 1
}

enum Keyboard {

    /// The three navigation rows, laid out on a six column grid.
    /// Entries are (definition, column, row); empty cells are simply absent.
    static let navigation: [(KeyDef, Int, Int)] = [
        (KeyDef(id: .on, face: .symbol("power"), topLabel: "ON", dark: true, captionScale: 0.8), 1, 1),
        (KeyDef(id: .home, face: .symbol("house.fill"), topLabel: "HOME", dark: true), 2, 1),
        (KeyDef(id: .up, face: .symbol("chevron.up"), dark: true), 4, 1),

        (KeyDef(id: .settings, face: .symbol("slider.horizontal.3"), topLabel: "SETTINGS", dark: true), 1, 2),
        (KeyDef(id: .back, face: .symbol("arrow.turn.up.right"), dark: true), 2, 2),
        (KeyDef(id: .left, face: .symbol("chevron.left"), dark: true), 3, 2),
        (KeyDef(id: .ok, face: .text("OK"), dark: true, captionScale: 0.62), 4, 2),
        (KeyDef(id: .right, face: .symbol("chevron.right"), dark: true), 5, 2),

        (KeyDef(id: .shift, face: .symbol("arrow.up"), topLabel: "SHIFT", accent: true), 1, 3),
        (KeyDef(id: .variable, face: .text("⇄x"), topLabel: "VARIABLE", captionScale: 0.72), 2, 3),
        (KeyDef(id: .function, face: .text("f(x)"), topLabel: "FUNCTION", captionScale: 0.72), 3, 3),
        (KeyDef(id: .down, face: .symbol("chevron.down"), dark: true), 4, 3),
        (KeyDef(id: .catalog, face: .symbol("book.closed.fill"), topLabel: "CATALOG"), 5, 3),
        (KeyDef(id: .tools, face: .symbol("ellipsis"), topLabel: "TOOLS"), 6, 3)
    ]

    static let functionRows: [[KeyDef]] = [
        [
            KeyDef(id: .xvar, face: .text("x"), shiftLabel: "QR"),
            KeyDef(id: .fraction, face: .template(.fraction), shiftTemplate: .fraction),
            KeyDef(id: .radical, face: .template(.radical), shiftLabel: "∛"),
            KeyDef(id: .power, face: .template(.power), shiftLabel: "□⁻¹"),
            KeyDef(id: .square, face: .template(.squared), shiftLabel: "log"),
            KeyDef(id: .logBase, face: .template(.logWithBase), shiftLabel: "ln", captionScale: 0.8)
        ],
        [
            KeyDef(id: .ans, face: .text("Ans"), shiftLabel: "PreAns", captionScale: 0.68),
            KeyDef(id: .sine, face: .text("sin"), shiftLabel: "sin⁻¹", captionScale: 0.72),
            KeyDef(id: .cosine, face: .text("cos"), shiftLabel: "cos⁻¹", captionScale: 0.72),
            KeyDef(id: .tangent, face: .text("tan"), shiftLabel: "tan⁻¹", captionScale: 0.72),
            KeyDef(id: .leftParen, face: .text("("), shiftLabel: "="),
            KeyDef(id: .rightParen, face: .text(")"), shiftLabel: ",")
        ]
    ]

    static let numberRows: [[KeyDef]] = [
        [
            KeyDef(id: .d7, face: .text("7"), shiftLabel: "π"),
            KeyDef(id: .d8, face: .text("8"), shiftLabel: "e"),
            KeyDef(id: .d9, face: .text("9"), shiftLabel: "i"),
            KeyDef(id: .del, face: .symbol("delete.left"), shiftLabel: "INS"),
            KeyDef(id: .allClear, face: .text("AC"), shiftLabel: "OFF", captionScale: 0.8)
        ],
        [
            KeyDef(id: .d4, face: .text("4"), shiftLabel: "A"),
            KeyDef(id: .d5, face: .text("5"), shiftLabel: "B"),
            KeyDef(id: .d6, face: .text("6"), shiftLabel: "C"),
            KeyDef(id: .multiply, face: .text("×")),
            KeyDef(id: .divide, face: .text("÷"))
        ],
        [
            KeyDef(id: .d1, face: .text("1"), shiftLabel: "D"),
            KeyDef(id: .d2, face: .text("2"), shiftLabel: "E"),
            KeyDef(id: .d3, face: .text("3"), shiftLabel: "F"),
            KeyDef(id: .add, face: .text("+"), shiftLabel: "°′″"),
            KeyDef(id: .subtract, face: .text("−"), shiftLabel: "(−)")
        ],
        [
            KeyDef(id: .d0, face: .text("0"), shiftLabel: "x"),
            KeyDef(id: .dot, face: .text("."), shiftLabel: "y"),
            KeyDef(id: .exponent, face: .template(.timesTenToThe), shiftLabel: "z", captionScale: 0.6),
            KeyDef(id: .format, face: .text("FORMAT"), captionScale: 0.42),
            KeyDef(id: .execute, face: .text("EXE"), shiftLabel: "≈", captionScale: 0.72)
        ]
    ]
}

// MARK: - editing

enum Editing {

    static let shiftedVariables: [KeyID: String] = [
        .d4: "A", .d5: "B", .d6: "C",
        .d1: "D", .d2: "E", .d3: "F",
        .d0: "x", .dot: "y", .exponent: "z",
        .d7: "π", .d8: "e", .d9: "i"
    ]

    /// The shared key handler for anything that accepts maths input.
    /// Returns true when the key was consumed.
    @discardableResult
    static func apply(key: KeyID, shifted: Bool, cursor: Cursor, machine: Machine) -> Bool {

        if let digit = key.digit {
            if shifted, let name = shiftedVariables[key] {
                cursor.insert(text: name)
            } else {
                cursor.insert(text: digit)
            }
            return true
        }

        switch key {

        case .dot:
            cursor.insert(text: shifted ? "y" : ".")

        case .add:
            cursor.insert(text: shifted ? "°" : "+")

        case .subtract:
            cursor.insert(text: "−")

        case .multiply:
            cursor.insert(text: "×")

        case .divide:
            cursor.insert(text: "÷")

        case .leftParen:
            if shifted { cursor.insert(text: "=") }
            else { cursor.insert(Node.bracket(), enterSlot: 0) }

        case .rightParen:
            if shifted {
                cursor.insert(text: ",")
            } else if let frame = cursor.frames.last,
                      frame.node.kind == .bracket || frame.node.kind == .function {
                cursor.exit(after: true)
            }

        case .fraction:
            let taken = cursor.takePrecedingOperand()
            if shifted {
                let node = Node.mixed(taken ?? NodeList())
                cursor.insert(node, enterSlot: taken == nil ? 0 : 1)
            } else if let taken = taken {
                let node = Node.fraction(taken)
                cursor.list.items.insert(node, at: cursor.index)
                cursor.enter(node, at: cursor.index, slot: 1, atEnd: false)
            } else {
                cursor.insert(Node.fraction(), enterSlot: 0)
            }

        case .radical:
            if shifted {
                cursor.insert(Node.nthRoot(NodeList.text("3")), enterSlot: 1)
            } else {
                cursor.insert(Node.radical(), enterSlot: 0)
            }

        case .power:
            if shifted { cursor.insert(Node.post("⁻¹")) }
            else { cursor.insert(Node.superscript(), enterSlot: 0) }

        case .square:
            if shifted { cursor.insert(Node.function("log"), enterSlot: 0) }
            else { cursor.insert(Node.post("²")) }

        case .logBase:
            if shifted { cursor.insert(Node.function("ln"), enterSlot: 0) }
            else { cursor.insert(Node.logBase(), enterSlot: 0) }

        case .xvar:
            if shifted {
                machine.present(MessageScreen(lines: [
                    "QR Code",
                    "needs Casio's online",
                    "viewer, which this",
                    "offline app has no",
                    "use for."
                ]))
            } else {
                cursor.insert(text: "x")
            }

        case .ans:
            cursor.insert(text: shifted ? "PreAns" : "Ans")

        case .sine:
            cursor.insert(Node.function(shifted ? "sin⁻¹" : "sin"), enterSlot: 0)

        case .cosine:
            cursor.insert(Node.function(shifted ? "cos⁻¹" : "cos"), enterSlot: 0)

        case .tangent:
            cursor.insert(Node.function(shifted ? "tan⁻¹" : "tan"), enterSlot: 0)

        case .exponent:
            if shifted {
                cursor.insert(text: "z")
            } else {
                cursor.insert(text: "×10")
                cursor.insert(Node.superscript(), enterSlot: 0)
            }

        case .del:
            if !shifted { cursor.backspace() }

        case .left:
            cursor.moveLeft()

        case .right:
            cursor.moveRight()

        case .up:
            return cursor.moveVertical(-1)

        case .down:
            return cursor.moveVertical(1)

        default:
            return false
        }
        return true
    }
}
