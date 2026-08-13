//
//  Screens.swift
//
//  The generic screens every menu is built from, and the menus themselves:
//  SETTINGS, CATALOG, TOOLS, VARIABLE, FUNCTION and FORMAT.
//

import SwiftUI

// MARK: - display furniture

enum LCD {
    static let ink = Color(red: 0.08, green: 0.10, blue: 0.08)
    static let dim = Color(red: 0.29, green: 0.33, blue: 0.29)
    static let background = Color(red: 0.784, green: 0.831, blue: 0.753)

    static func font(_ size: CGFloat, bold: Bool = false) -> Font {
        .system(size: size, weight: bold ? .bold : .regular, design: .monospaced)
    }
}

struct MenuRow: View {
    let index: Int?
    let label: String
    var value: String? = nil
    var selected: Bool = false
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.25) {
            if let index = index {
                Text("\(index):").font(LCD.font(size))
            }
            Text(label).font(LCD.font(size)).lineLimit(1)
            Spacer(minLength: 0)
            if let value = value {
                Text(value).font(LCD.font(size)).lineLimit(1)
            }
        }
        .padding(.horizontal, size * 0.2)
        .foregroundColor(selected ? LCD.background : LCD.ink)
        .background(selected ? LCD.ink : Color.clear)
    }
}

struct MenuTitle: View {
    let text: String
    var page: String? = nil
    let size: CGFloat

    var body: some View {
        HStack {
            Text(text).font(LCD.font(size, bold: true))
            Spacer(minLength: 0)
            if let page = page {
                Text(page).font(LCD.font(size * 0.9))
            }
        }
        .foregroundColor(LCD.ink)
        .overlay(alignment: .bottom) {
            Rectangle().fill(LCD.ink).frame(height: 1)
        }
        .padding(.bottom, 2)
    }
}

// MARK: - list screen

final class ListScreen: Screen {

    struct Item {
        var label: String
        var value: String? = nil
        var action: ((Machine) -> Void)? = nil
    }

    let title: String
    var items: [Item]
    var selection: Int
    var numbered: Bool
    var perPage: Int
    var footer: String?
    var statusName: String

    init(title: String, items: [Item], selection: Int = 0, numbered: Bool = true,
         perPage: Int = 4, footer: String? = nil, statusName: String = "") {
        self.title = title
        self.items = items
        self.selection = min(max(0, selection), max(0, items.count - 1))
        self.numbered = numbered
        self.perPage = perPage
        self.footer = footer
        self.statusName = statusName
    }

    private var pageStart: Int {
        guard perPage > 0 else { return 0 }
        return (selection / perPage) * perPage
    }

    func choose(_ index: Int, _ machine: Machine) {
        guard index >= 0, index < items.count else { return }
        selection = index
        items[index].action?(machine)
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        guard !items.isEmpty else {
            if key == .allClear || key == .back { _ = machine.dismiss() }
            return true
        }
        switch key {
        case .up:
            selection = (selection - 1 + items.count) % items.count
        case .down:
            selection = (selection + 1) % items.count
        case .left, .pageUp:
            selection = max(0, selection - perPage)
        case .right, .pageDown:
            selection = min(items.count - 1, selection + perPage)
        case .ok, .execute:
            choose(selection, machine)
        case .allClear, .back:
            _ = machine.dismiss()
        default:
            if numbered, let digit = key.digit, let offset = Int(digit), offset >= 1, offset <= 9 {
                choose(pageStart + offset - 1, machine)
                return true
            }
            return false
        }
        return true
    }

    func makeView(_ machine: Machine) -> AnyView {
        // Everything the ForEach body needs is copied into locals first: its
        // closure escapes, and this is a class, so touching a property inside
        // it would otherwise need an explicit self and capture the screen.
        let size = machine.displayFont
        let start = pageStart
        let end = min(items.count, start + perPage)
        let pages = perPage > 0 ? Int(ceil(Double(items.count) / Double(perPage))) : 1
        let rows = items
        let chosen = selection
        let showsNumbers = numbered
        let heading = title
        let note = footer

        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                if !heading.isEmpty {
                    MenuTitle(text: heading,
                              page: pages > 1 ? "\(chosen / max(1, perPage) + 1)/\(pages)" : nil,
                              size: size)
                }
                ForEach(start..<max(start, end), id: \.self) { index in
                    MenuRow(index: showsNumbers ? index + 1 : nil,
                            label: rows[index].label,
                            value: rows[index].value,
                            selected: index == chosen,
                            size: size)
                }
                if let note = note {
                    Text(note).font(LCD.font(size * 0.9)).foregroundColor(LCD.dim)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - message

final class MessageScreen: Screen {
    let lines: [String]
    var statusName: String = ""
    var onDismiss: ((Machine) -> Void)?

    init(lines: [String], onDismiss: ((Machine) -> Void)? = nil) {
        self.lines = lines
        self.onDismiss = onDismiss
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        if key == .allClear || key == .back || key == .ok || key == .execute {
            _ = machine.dismiss()
            onDismiss?(machine)
        }
        return true      // a message swallows everything
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(LCD.font(size)).foregroundColor(LCD.ink)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - value editor

final class ValueEditorScreen: Screen {

    struct Field {
        var label: String
        var get: (Machine) -> Double
        var set: (Double, Machine) -> Void
    }

    let title: String
    var fields: [Field]
    var selection = 0
    var statusName: String
    var onFinish: ((Machine) -> Void)?

    private var buffer: NodeList?
    private var cursor: Cursor?
    private var editingIndex: Int?

    init(title: String, fields: [Field], statusName: String = "",
         onFinish: ((Machine) -> Void)? = nil) {
        self.title = title
        self.fields = fields
        self.statusName = statusName
        self.onFinish = onFinish
    }

    var editorCursor: Cursor? { cursor }

    private func beginEditing(seed: String, machine: Machine) {
        let list = NodeList.text(seed)
        buffer = list
        let c = Cursor(list)
        c.toEnd()
        cursor = c
        editingIndex = selection
    }

    private func commit(_ machine: Machine) {
        guard let index = editingIndex, let buffer = buffer else { return }
        if !buffer.isEmpty {
            do {
                let value = try machine.evaluate(buffer)
                fields[index].set(value.realValue, machine)
            } catch let error as CalcError {
                machine.present(MessageScreen(lines: [error.message]))
                return
            } catch {
                machine.present(MessageScreen(lines: [CalcError.syntax.message]))
                return
            }
        }
        editingIndex = nil
        self.buffer = nil
        cursor = nil
        if selection < fields.count - 1 {
            selection += 1
        } else {
            onFinish?(machine)
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        if let cursor = cursor {
            switch key {
            case .execute, .ok:
                commit(machine)
            case .allClear:
                editingIndex = nil
                buffer = nil
                self.cursor = nil
            case .down:
                commit(machine)
            default:
                return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
            }
            return true
        }

        switch key {
        case .up:
            selection = (selection - 1 + fields.count) % fields.count
        case .down:
            selection = (selection + 1) % fields.count
        case .ok, .execute:
            beginEditing(seed: Formatter.numberToString(fields[selection].get(machine),
                                                        machine.settings), machine: machine)
        case .allClear, .back:
            _ = machine.dismiss()
        default:
            if key.digit != nil || key == .dot || key == .subtract {
                beginEditing(seed: "", machine: machine)
                if let cursor = cursor {
                    return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
                }
                return true
            }
            return false
        }
        return true
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let style = MathStyle(fontSize: size, cursorVisible: machine.cursorVisible)
        let heading = title
        let rows = fields
        let chosen = selection
        let editing = editingIndex
        let editBuffer = buffer
        let editCursor = cursor

        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                if !heading.isEmpty { MenuTitle(text: heading, size: size) }
                ForEach(Array(rows.enumerated()), id: \.offset) { index, field in
                    HStack(spacing: 2) {
                        Text(field.label + ":")
                            .font(LCD.font(size))
                            .foregroundColor(LCD.ink)
                        Spacer(minLength: 0)
                        if editing == index, let editBuffer = editBuffer {
                            MathView(list: editBuffer, cursor: editCursor, style: style)
                        } else {
                            Text(Formatter.numberToString(field.get(machine), machine.settings))
                                .font(LCD.font(size))
                                .foregroundColor(LCD.ink)
                        }
                    }
                    .padding(.horizontal, size * 0.2)
                    .background(index == chosen && editing == nil ? LCD.ink.opacity(0.16)
                                                                  : Color.clear)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - expression prompt

final class ExpressionPromptScreen: Screen {

    let label: String
    let list: NodeList
    let cursor: Cursor
    var statusName: String
    let onDone: (NodeList, Machine) -> Void

    init(label: String, seed: NodeList?, statusName: String = "",
         onDone: @escaping (NodeList, Machine) -> Void) {
        self.label = label
        let copy = seed?.copy() ?? NodeList()
        self.list = copy
        let c = Cursor(copy)
        c.toEnd()
        self.cursor = c
        self.statusName = statusName
        self.onDone = onDone
    }

    var editorCursor: Cursor? { cursor }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        switch key {
        case .execute, .ok:
            if list.isEmpty { return true }
            let result = list.copy()
            _ = machine.dismiss()
            onDone(result, machine)
            return true
        case .allClear:
            list.items.removeAll()
            cursor.reset(list)
            return true
        case .back:
            _ = machine.dismiss()
            return true
        default:
            return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
        }
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let style = MathStyle(fontSize: size, cursorVisible: machine.cursorVisible)
        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .mathAxis, spacing: 0) {
                    Text(label).font(LCD.font(size)).foregroundColor(LCD.ink)
                    MathView(list: list, cursor: cursor, style: style)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - menus

enum Menus {

    static func choice<T: Equatable>(title: String,
                                     options: [(String, T)],
                                     current: T,
                                     apply: @escaping (T, Machine) -> Void) -> ListScreen {
        var selection = 0
        var items: [ListScreen.Item] = []
        for (offset, option) in options.enumerated() {
            if option.1 == current { selection = offset }
            let marker = option.1 == current ? "▸ " : "  "
            items.append(ListScreen.Item(label: marker + option.0, action: { machine in
                apply(option.1, machine)
                _ = machine.dismiss()
            }))
        }
        return ListScreen(title: title, items: items, selection: selection)
    }

    // MARK: settings

    static func settings(_ machine: Machine) -> ListScreen {
        ListScreen(title: "SETTINGS", items: [
            ListScreen.Item(label: "Calc Settings", action: { $0.present(calcSettings($0)) }),
            ListScreen.Item(label: "System Settings", action: { $0.present(systemSettings($0)) }),
            ListScreen.Item(label: "About", action: { $0.present(about()) })
        ])
    }

    static func calcSettings(_ machine: Machine) -> ListScreen {
        let s = machine.settings
        var items: [ListScreen.Item] = []

        items.append(ListScreen.Item(label: "Input/Output", value: s.inputOutput.label,
                                     action: { m in
            m.present(choice(title: "Input/Output",
                             options: IOFormat.allCases.map { ($0.label, $0) },
                             current: m.settings.inputOutput,
                             apply: { value, machine in machine.settings.inputOutput = value }))
        }))

        items.append(ListScreen.Item(label: "Angle Unit", value: angleLabel(s.angle), action: { m in
            m.present(choice(title: "Angle Unit",
                             options: [("Degree", AngleUnit.degree), ("Radian", AngleUnit.radian),
                                       ("Gradian", AngleUnit.gradian)],
                             current: m.settings.angle,
                             apply: { value, machine in machine.settings.angle = value }))
        }))

        items.append(ListScreen.Item(label: "Number Format", value: s.numberFormat.label,
                                     action: { m in m.present(numberFormat(m)) }))

        items.append(ListScreen.Item(label: "Engineer Symbol", value: s.engineerSymbol ? "On" : "Off",
                                     action: { m in
            m.present(choice(title: "Engineer Symbol", options: [("On", true), ("Off", false)],
                             current: m.settings.engineerSymbol,
                             apply: { value, machine in machine.settings.engineerSymbol = value }))
        }))

        items.append(ListScreen.Item(label: "Fraction Result",
                                     value: s.fraction == .mixed ? "Mixed" : "Improper",
                                     action: { m in
            m.present(choice(title: "Fraction Result",
                             options: [("Improper Fraction", FractionStyle.improper),
                                       ("Mixed Fraction", FractionStyle.mixed)],
                             current: m.settings.fraction,
                             apply: { value, machine in machine.settings.fraction = value }))
        }))

        items.append(ListScreen.Item(label: "Complex Result",
                                     value: s.complexStyle == .polar ? "r∠θ" : "a+bi",
                                     action: { m in
            m.present(choice(title: "Complex Result",
                             options: [("a+bi", ComplexStyle.rectangular),
                                       ("r∠θ", ComplexStyle.polar)],
                             current: m.settings.complexStyle,
                             apply: { value, machine in machine.settings.complexStyle = value }))
        }))

        items.append(ListScreen.Item(label: "Digit Separator", value: s.digitSeparator ? "On" : "Off",
                                     action: { m in
            m.present(choice(title: "Digit Separator", options: [("On", true), ("Off", false)],
                             current: m.settings.digitSeparator,
                             apply: { value, machine in machine.settings.digitSeparator = value }))
        }))

        items.append(ListScreen.Item(label: "Statistics",
                                     value: s.statisticsFrequency ? "Freq On" : "Freq Off",
                                     action: { m in
            m.present(choice(title: "Frequency", options: [("On", true), ("Off", false)],
                             current: m.settings.statisticsFrequency,
                             apply: { value, machine in machine.settings.statisticsFrequency = value }))
        }))

        items.append(ListScreen.Item(label: "Table",
                                     value: s.tableStyle == .both ? "f(x),g(x)" : "f(x)",
                                     action: { m in
            m.present(choice(title: "Table Type",
                             options: [("f(x)", TableStyle.single), ("f(x),g(x)", TableStyle.both)],
                             current: m.settings.tableStyle,
                             apply: { value, machine in machine.settings.tableStyle = value }))
        }))

        return ListScreen(title: "Calc Settings", items: items)
    }

    static func angleLabel(_ unit: AngleUnit) -> String {
        switch unit {
        case .degree: return "Degree"
        case .radian: return "Radian"
        case .gradian: return "Gradian"
        }
    }

    static func numberFormat(_ machine: Machine) -> ListScreen {
        ListScreen(title: "Number Format", items: [
            ListScreen.Item(label: "Fix", action: { m in
                m.present(digitPicker(title: "Fix 0~9", range: Array(0...9)) { value, machine in
                    machine.settings.numberFormat = NumberFormat(mode: .fix, value: value)
                })
            }),
            ListScreen.Item(label: "Sci", action: { m in
                m.present(digitPicker(title: "Sci 1~10", range: Array(1...10)) { value, machine in
                    machine.settings.numberFormat = NumberFormat(mode: .sci, value: value)
                })
            }),
            ListScreen.Item(label: "Norm", action: { m in
                m.present(digitPicker(title: "Norm 1~2", range: [1, 2]) { value, machine in
                    machine.settings.numberFormat = NumberFormat(mode: .norm, value: value)
                })
            })
        ])
    }

    static func digitPicker(title: String, range: [Int],
                            apply: @escaping (Int, Machine) -> Void) -> ListScreen {
        let items = range.map { value in
            ListScreen.Item(label: String(value), action: { machine in
                apply(value, machine)
                _ = machine.dismiss()
                _ = machine.dismiss()
                _ = machine.dismiss()
            })
        }
        return ListScreen(title: title, items: items, numbered: false)
    }

    static func systemSettings(_ machine: Machine) -> ListScreen {
        ListScreen(title: "System Settings", items: [
            ListScreen.Item(label: "Contrast", action: { m in m.present(ContrastScreen()) }),
            ListScreen.Item(label: "Reset", action: { m in
                m.present(ListScreen(title: "Reset", items: [
                    ListScreen.Item(label: "Settings Only", action: { machine in
                        machine.settings = CalcSettings()
                        _ = machine.dismiss()
                        _ = machine.dismiss()
                        machine.present(MessageScreen(lines: ["Settings reset."]))
                    }),
                    ListScreen.Item(label: "Initialise All", action: { machine in
                        machine.resetEverything()
                    })
                ]))
            })
        ])
    }

    static func about() -> ListScreen {
        ListScreen(title: "About", items: [
            ListScreen.Item(label: "fx-8200 AU workalike"),
            ListScreen.Item(label: "Runs entirely offline"),
            ListScreen.Item(label: "No account, no cost"),
            ListScreen.Item(label: "Self Test", action: { machine in
                let result = SelfTest.run()
                var lines = [result.summary]
                lines.append(contentsOf: result.failures.prefix(4))
                if result.failures.count > 4 {
                    lines.append("+\(result.failures.count - 4) more")
                }
                machine.present(MessageScreen(lines: lines))
            })
        ], numbered: false)
    }

    // MARK: catalog

    private static func insertItem(_ label: String, _ build: @escaping () -> [Node]) -> ListScreen.Item {
        ListScreen.Item(label: label, action: { machine in
            _ = machine.dismiss()
            machine.insertIntoEditor(build())
        })
    }

    private static func functionItem(_ label: String, _ name: String) -> ListScreen.Item {
        insertItem(label) { [Node.function(name)] }
    }

    private static func characterItem(_ label: String, _ text: String) -> ListScreen.Item {
        insertItem(label) { [Node.ch(text)] }
    }

    static func catalog(_ machine: Machine) -> ListScreen {
        var categories: [(String, [ListScreen.Item])] = []

        if machine.base?.appIdentity == .statistics {
            let variables = Stats.variables(rows: machine.statisticsRows,
                                            type: machine.statisticsType,
                                            useFrequency: machine.settings.statisticsFrequency)
            let items = variables.map { entry in
                ListScreen.Item(label: entry.0,
                                value: entry.1.isFinite
                                    ? Formatter.numberToString(entry.1, machine.settings) : "—",
                                action: { m in _ = m.dismiss() })
            }
            categories.append(("Statistics", items))
        }

        if machine.base?.appIdentity == .complex {
            categories.append(("Complex", [
                characterItem("i", "i"),
                functionItem("Conjg(", "Conjg"),
                functionItem("Arg(", "Arg"),
                functionItem("ReP(", "ReP"),
                functionItem("ImP(", "ImP"),
                ListScreen.Item(label: "▸r∠θ", action: { m in
                    m.settings.complexStyle = .polar
                    _ = m.dismiss()
                }),
                ListScreen.Item(label: "▸a+bi", action: { m in
                    m.settings.complexStyle = .rectangular
                    _ = m.dismiss()
                })
            ]))
        }

        if machine.base?.appIdentity == .vector {
            categories.append(("Vector", [
                functionItem("VctA", "VctA"),
                functionItem("VctB", "VctB"),
                functionItem("VctC", "VctC"),
                functionItem("VctD", "VctD"),
                functionItem("DotProduct(", "DotP"),
                functionItem("Angle(", "Angle"),
                functionItem("UnitVector(", "UnitV"),
                insertItem("Abs") { [Node.absolute()] }
            ]))
        }

        categories.append(("Numeric Calc", [
            functionItem("Int(", "Int"),
            functionItem("Intg(", "Intg"),
            functionItem("Rnd(", "Rnd"),
            functionItem("GCD(", "GCD"),
            functionItem("LCM(", "LCM"),
            insertItem("Abs") { [Node.absolute()] }
        ]))

        categories.append(("Probability", [
            insertItem("x!") { [Node.post("!")] },
            characterItem("nPr", "nPr"),
            characterItem("nCr", "nCr"),
            functionItem("Ran#", "Ran#"),
            functionItem("RanInt#(", "RanInt")
        ]))

        categories.append(("Trigonometry", [
            functionItem("sin(", "sin"), functionItem("cos(", "cos"), functionItem("tan(", "tan"),
            functionItem("sin⁻¹(", "sin⁻¹"), functionItem("cos⁻¹(", "cos⁻¹"),
            functionItem("tan⁻¹(", "tan⁻¹")
        ]))

        categories.append(("Hyperbolic", [
            functionItem("sinh(", "sinh"), functionItem("cosh(", "cosh"),
            functionItem("tanh(", "tanh"), functionItem("sinh⁻¹(", "sinh⁻¹"),
            functionItem("cosh⁻¹(", "cosh⁻¹"), functionItem("tanh⁻¹(", "tanh⁻¹")
        ]))

        categories.append(("Angle/Coord", [
            insertItem("°′″") { [Node.ch("°")] },
            functionItem("Pol(", "Pol"),
            functionItem("Rec(", "Rec")
        ]))

        categories.append(("Power/Root", [
            insertItem("x²") { [Node.post("²")] },
            insertItem("x³") { [Node.post("³")] },
            insertItem("x⁻¹") { [Node.post("⁻¹")] },
            insertItem("√") { [Node.radical()] },
            insertItem("∛") { [Node.nthRoot(NodeList.text("3"))] },
            insertItem("ˣ√") { [Node.nthRoot()] },
            functionItem("e^(", "e^"),
            functionItem("10^(", "10^")
        ]))

        categories.append(("Logarithm", [
            functionItem("log(", "log"),
            functionItem("ln(", "ln"),
            insertItem("log□(") { [Node.logBase()] }
        ]))

        categories.append(("Other", [
            characterItem("Ans", "Ans"),
            characterItem("PreAns", "PreAns"),
            characterItem("π", "π"),
            characterItem("e", "e"),
            insertItem("%") { [Node.post("%")] },
            functionItem("f(", "f"),
            functionItem("g(", "g")
        ]))

        let items = categories.map { entry in
            ListScreen.Item(label: entry.0, action: { machine in
                machine.present(ListScreen(title: entry.0, items: entry.1))
            })
        }
        return ListScreen(title: "CATALOG", items: items)
    }

    // MARK: tools

    static func tools(_ machine: Machine) -> ListScreen {
        var items: [ListScreen.Item] = []
        let identity = machine.base?.appIdentity

        if identity == .calculate || identity == .complex {
            items.append(ListScreen.Item(label: "Verify", action: { m in
                _ = m.dismiss()
                let operators = ["=", "≠", ">", "<", "≥", "≤"]
                m.present(ListScreen(title: "Verify",
                                     items: operators.map { symbol in
                                        insertItem(symbol) { [Node.ch(symbol)] }
                                     }))
            }))
            items.append(defineItem("f"))
            items.append(defineItem("g"))
        }

        if identity == .complex {
            items.append(ListScreen.Item(label: "Complex Result",
                                         value: machine.settings.complexStyle == .polar ? "r∠θ" : "a+bi",
                                         action: { m in
                m.present(choice(title: "Complex Result",
                                 options: [("a+bi", ComplexStyle.rectangular),
                                           ("r∠θ", ComplexStyle.polar)],
                                 current: m.settings.complexStyle,
                                 apply: { value, machine in machine.settings.complexStyle = value }))
            }))
        }

        if identity == .statistics {
            items.append(ListScreen.Item(label: "Select Type", action: { m in
                _ = m.dismiss()
                m.present(statisticsTypes())
            }))
            items.append(ListScreen.Item(label: "Statistics Calc", action: { m in
                _ = m.dismiss()
                m.present(statisticsResults(m))
            }))
            items.append(ListScreen.Item(label: "Frequency",
                                         value: machine.settings.statisticsFrequency ? "On" : "Off",
                                         action: { m in
                m.present(choice(title: "Frequency", options: [("On", true), ("Off", false)],
                                 current: m.settings.statisticsFrequency,
                                 apply: { value, machine in
                                    machine.settings.statisticsFrequency = value
                                 }))
            }))
            items.append(ListScreen.Item(label: "Clear Data", action: { m in
                m.statisticsRows.removeAll()
                _ = m.dismiss()
            }))
        }

        if identity == .distribution {
            items.append(ListScreen.Item(label: "Select Type", action: { m in
                _ = m.dismiss()
                m.present(distributionTypes(m))
            }))
            items.append(ListScreen.Item(label: "Enter Values", action: { m in
                _ = m.dismiss()
                (m.base as? DistributionScreen)?.askParameters(m)
            }))
        }

        if identity == .table {
            items.append(ListScreen.Item(label: "Define f(x)", action: { m in
                _ = m.dismiss()
                (m.base as? TableScreen)?.defineFunctions(m)
            }))
            items.append(ListScreen.Item(label: "Table Range", action: { m in
                _ = m.dismiss()
                (m.base as? TableScreen)?.askRange(m)
            }))
            items.append(ListScreen.Item(label: "Table Type",
                                         value: machine.settings.tableStyle == .both ? "f(x),g(x)" : "f(x)",
                                         action: { m in
                m.present(choice(title: "Table Type",
                                 options: [("f(x)", TableStyle.single), ("f(x),g(x)", TableStyle.both)],
                                 current: m.settings.tableStyle,
                                 apply: { value, machine in machine.settings.tableStyle = value }))
            }))
        }

        if identity == .vector {
            items.append(ListScreen.Item(label: "Define Vector", action: { m in
                _ = m.dismiss()
                m.present(vectorDefinition(m))
            }))
        }

        items.append(ListScreen.Item(label: "Angle Unit", value: angleLabel(machine.settings.angle),
                                     action: { m in
            m.present(choice(title: "Angle Unit",
                             options: [("Degree", AngleUnit.degree), ("Radian", AngleUnit.radian),
                                       ("Gradian", AngleUnit.gradian)],
                             current: m.settings.angle,
                             apply: { value, machine in machine.settings.angle = value }))
        }))

        return ListScreen(title: "TOOLS", items: items)
    }

    private static func defineItem(_ name: String) -> ListScreen.Item {
        ListScreen.Item(label: "Define \(name)(x)", action: { machine in
            _ = machine.dismiss()
            machine.present(ExpressionPromptScreen(label: "\(name)(x)=",
                                                   seed: machine.definitions[name]) { list, m in
                m.definitions[name] = list
            })
        })
    }

    // MARK: statistics helpers

    static func statisticsTypes() -> ListScreen {
        ListScreen(title: "Select Type", items: StatType.allCases.map { type in
            ListScreen.Item(label: type.label, action: { machine in
                let previous = machine.statisticsType
                machine.statisticsType = type
                if previous.columnCount != type.columnCount { machine.statisticsRows.removeAll() }
                if let base = machine.base { machine.dismissTo(base) }
            })
        })
    }

    static func statisticsResults(_ machine: Machine) -> ListScreen {
        let entries = Stats.variables(rows: machine.statisticsRows,
                                      type: machine.statisticsType,
                                      useFrequency: machine.settings.statisticsFrequency)
        if entries.isEmpty {
            return ListScreen(title: "Statistics Calc",
                              items: [ListScreen.Item(label: "No data")], numbered: false)
        }
        let items = entries.map { entry in
            ListScreen.Item(label: entry.0,
                            value: entry.1.isFinite
                                ? Formatter.numberToString(entry.1, machine.settings) : "—",
                            action: { m in
                                if entry.1.isFinite { m.answer = Scalar.number(entry.1) }
                            })
        }
        return ListScreen(title: "Statistics Calc", items: items, numbered: false)
    }

    // MARK: distribution helpers

    static func distributionTypes(_ machine: Machine) -> ListScreen {
        ListScreen(title: "Select Type", items: DistributionType.allCases.map { type in
            ListScreen.Item(label: type.label, action: { m in
                m.distributionType = type
                m.distributionResult = nil
                for (key, value) in type.defaults where m.distributionValues[type.rawValue + ":" + key] == nil {
                    m.distributionValues[type.rawValue + ":" + key] = value
                }
                if let base = m.base as? DistributionScreen {
                    m.dismissTo(base)
                    base.askParameters(m)
                }
            })
        })
    }

    // MARK: vectors

    static func vectorDefinition(_ machine: Machine) -> ListScreen {
        let names = ["VctA", "VctB", "VctC", "VctD"]
        return ListScreen(title: "Define Vector", items: names.map { name in
            ListScreen.Item(label: name.replacingOccurrences(of: "Vct", with: "Vct "),
                            value: "\(machine.vectorDimensions[name] ?? 3)D",
                            action: { m in m.present(vectorDimension(name)) })
        })
    }

    static func vectorDimension(_ name: String) -> ListScreen {
        ListScreen(title: "\(name) Dimension", items: [2, 3].map { dimension in
            ListScreen.Item(label: String(dimension), action: { machine in
                machine.vectorDimensions[name] = dimension
                var components = machine.vectors[name] ?? []
                while components.count < dimension { components.append(0) }
                machine.vectors[name] = Array(components.prefix(dimension))
                _ = machine.dismiss()
                machine.present(vectorEditor(name, dimension))
            })
        }, numbered: false)
    }

    static func vectorEditor(_ name: String, _ dimension: Int) -> ValueEditorScreen {
        var fields: [ValueEditorScreen.Field] = []
        for index in 0..<dimension {
            fields.append(ValueEditorScreen.Field(
                label: "\(name)[\(index + 1)]",
                get: { machine in
                    let components = machine.vectors[name] ?? []
                    return index < components.count ? components[index] : 0
                },
                set: { value, machine in
                    var components = machine.vectors[name] ?? []
                    while components.count <= index { components.append(0) }
                    components[index] = value
                    machine.vectors[name] = components
                }))
        }
        return ValueEditorScreen(title: name, fields: fields, statusName: "Vector",
                                 onFinish: { machine in
            if let base = machine.base { machine.dismissTo(base) }
        })
    }

    // MARK: variables

    static func variables(_ machine: Machine) -> ListScreen {
        let names = ["A", "B", "C", "D", "E", "F", "x", "y", "z"]
        var items = names.map { name in
            ListScreen.Item(label: name,
                            value: Formatter.numberToString(machine.variables[name]?.re.v ?? 0,
                                                            machine.settings),
                            action: { m in m.present(variableActions(name)) })
        }
        items.append(ListScreen.Item(label: "Ans",
                                     value: Formatter.numberToString(machine.answer.re.v,
                                                                     machine.settings),
                                     action: { m in
            _ = m.dismiss()
            m.insertIntoEditor([Node.ch("Ans")])
        }))
        return ListScreen(title: "VARIABLE", items: items)
    }

    static func variableActions(_ name: String) -> ListScreen {
        ListScreen(title: name, items: [
            ListScreen.Item(label: "Store", action: { machine in
                _ = machine.dismiss()
                machine.present(ExpressionPromptScreen(label: "\(name)=", seed: nil) { list, m in
                    do {
                        let value = try m.evaluate(list)
                        if case .scalar(let s) = value { m.variables[name] = s }
                        _ = m.dismiss()
                    } catch let error as CalcError {
                        m.present(MessageScreen(lines: [error.message]))
                    } catch {
                        m.present(MessageScreen(lines: [CalcError.syntax.message]))
                    }
                })
            }),
            ListScreen.Item(label: "Recall", action: { machine in
                let value = machine.variables[name]?.re.v ?? 0
                _ = machine.dismiss()
                _ = machine.dismiss()
                machine.insertIntoEditor(
                    NodeList.text(Formatter.numberToString(value, machine.settings)).items)
            }),
            ListScreen.Item(label: "Insert \(name)", action: { machine in
                _ = machine.dismiss()
                _ = machine.dismiss()
                machine.insertIntoEditor([Node.ch(name)])
            })
        ], numbered: false)
    }

    // MARK: function key

    static func functionMenu(_ machine: Machine) -> ListScreen {
        ListScreen(title: "FUNCTION", items: [
            defineItem("f"),
            defineItem("g"),
            functionItem("f(", "f"),
            functionItem("g(", "g")
        ], footer: machine.definitions["f"].map { "f(x)=" + ExprText.render($0) })
    }

    // MARK: format

    static func format(_ machine: Machine, value: Value, apply: @escaping ([Node]) -> Void) -> ListScreen {
        let settings = machine.settings
        var items: [ListScreen.Item] = [
            ListScreen.Item(label: "Standard", action: { m in
                apply(Formatter.valueToNodes(value, settings, forceDecimal: false))
                _ = m.dismiss()
            }),
            ListScreen.Item(label: "Decimal", action: { m in
                apply(Formatter.valueToNodes(value, settings, forceDecimal: true))
                _ = m.dismiss()
            })
        ]

        if case .scalar(let s) = value {
            if s.isReal {
                items.append(ListScreen.Item(
                    label: settings.fraction == .mixed ? "Improper Fraction" : "Mixed Fraction",
                    action: { m in
                        var alternative = settings
                        alternative.fraction = settings.fraction == .mixed ? .improper : .mixed
                        if let exact = s.re.ex ?? Ex.rationalise(s.re.v, maxDenominator: 99_999) {
                            apply(Formatter.exactToNodes(exact, alternative))
                        }
                        _ = m.dismiss()
                    }))
                items.append(ListScreen.Item(label: "Engineer Notation", action: { m in
                    let parts = Formatter.engineeringParts(s.re.v)
                    var nodes = NodeList.text(parts.mantissa + "×10").items
                    let exponent = String(parts.exponent ?? 0).replacingOccurrences(of: "-", with: "−")
                    nodes.append(Node.superscript(NodeList.text(exponent)))
                    apply(nodes)
                    _ = m.dismiss()
                }))
                items.append(ListScreen.Item(label: "Engineer Symbol", action: { m in
                    var alternative = settings
                    alternative.engineerSymbol = true
                    apply(Formatter.numberToNodes(s.re.v, alternative))
                    _ = m.dismiss()
                }))
                items.append(ListScreen.Item(label: "Sexagesimal", action: { m in
                    apply(Formatter.sexagesimalNodes(s.re.v))
                    _ = m.dismiss()
                }))
            } else {
                items.append(ListScreen.Item(
                    label: settings.complexStyle == .polar ? "a+bi" : "r∠θ",
                    action: { m in
                        var alternative = settings
                        alternative.complexStyle = settings.complexStyle == .polar
                            ? .rectangular : .polar
                        apply(Formatter.valueToNodes(value, alternative))
                        _ = m.dismiss()
                    }))
            }
        }

        return ListScreen(title: "FORMAT", items: items)
    }
}

// MARK: - contrast

final class ContrastScreen: Screen {
    var statusName: String = "Contrast"

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        switch key {
        case .left:
            machine.contrast = max(0, machine.contrast - 0.1)
        case .right:
            machine.contrast = min(1, machine.contrast + 0.1)
        case .allClear, .back, .ok, .execute:
            _ = machine.dismiss()
        default:
            break
        }
        return true
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let filled = Int((machine.contrast * 10).rounded())
        let bar = String(repeating: "█", count: max(0, filled))
            + String(repeating: "░", count: max(0, 10 - filled))
        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                MenuTitle(text: "Contrast", size: size)
                Text("Light " + bar + " Dark").font(LCD.font(size)).foregroundColor(LCD.ink)
                Text("◀ ▶ to adjust, AC to finish")
                    .font(LCD.font(size * 0.85)).foregroundColor(LCD.dim)
                Spacer(minLength: 0)
            }
        )
    }
}
