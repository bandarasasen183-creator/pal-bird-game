//
//  Apps.swift
//
//  The six apps behind the HOME menu: Calculate, Statistics, Distribution,
//  Table, Complex and Vector.
//

import SwiftUI

// MARK: - HOME

final class HomeScreen: Screen {

    struct Entry {
        let identity: AppIdentity
        let name: String
        let art: [String]
    }

    static let entries: [Entry] = [
        Entry(identity: .calculate, name: "Calculate", art: ["×÷", "+−"]),
        Entry(identity: .statistics, name: "Statistics", art: ["▁▄█▆"]),
        Entry(identity: .distribution, name: "Distribution", art: ["⌢"]),
        Entry(identity: .table, name: "Table", art: ["▤▤"]),
        Entry(identity: .complex, name: "Complex", art: ["i ∠"]),
        Entry(identity: .vector, name: "Vector", art: ["↗"])
    ]

    var selection: Int
    var statusName: String = ""

    init(selection: Int = 0) {
        self.selection = selection
    }

    static func index(of identity: AppIdentity?) -> Int {
        guard let identity = identity else { return 0 }
        return entries.firstIndex { $0.identity == identity } ?? 0
    }

    static func open(_ identity: AppIdentity, _ machine: Machine) {
        switch identity {
        case .calculate: machine.setApp(CalculateScreen(complex: false))
        case .complex: machine.setApp(CalculateScreen(complex: true))
        case .table: machine.setApp(TableScreen())
        case .statistics: machine.setApp(StatisticsScreen())
        case .distribution: machine.setApp(DistributionScreen())
        case .vector: machine.setApp(VectorScreen())
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        let count = HomeScreen.entries.count
        switch key {
        case .left: selection = (selection + count - 1) % count
        case .right: selection = (selection + 1) % count
        case .up: selection = (selection + count - 3) % count
        case .down: selection = (selection + 3) % count
        case .ok, .execute: HomeScreen.open(HomeScreen.entries[selection].identity, machine)
        case .allClear: break
        default:
            if let digit = key.digit, let index = Int(digit), index >= 1, index <= count {
                HomeScreen.open(HomeScreen.entries[index - 1].identity, machine)
                return true
            }
            return false
        }
        return true
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let chosen = selection
        let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        return AnyView(
            LazyVGrid(columns: columns, spacing: size * 0.25) {
                ForEach(Array(HomeScreen.entries.enumerated()), id: \.offset) { index, entry in
                    VStack(spacing: 1) {
                        VStack(spacing: 0) {
                            ForEach(Array(entry.art.enumerated()), id: \.offset) { _, line in
                                Text(line).font(LCD.font(size * 0.72))
                            }
                        }
                        .frame(width: size * 2.1, height: size * 1.5)
                        .foregroundColor(index == chosen ? LCD.background : LCD.ink)
                        .background(index == chosen ? LCD.ink : Color.clear)
                        .overlay(Rectangle().stroke(LCD.ink, lineWidth: 1))

                        Text(entry.name)
                            .font(LCD.font(size * 0.8, bold: index == chosen))
                            .foregroundColor(LCD.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
            }
            .padding(.top, 2)
        )
    }
}

// MARK: - Calculate and Complex

final class CalculateScreen: Screen {

    struct HistoryEntry {
        let input: NodeList
        let output: [Node]
    }

    let complexMode: Bool
    let list = NodeList()
    let cursor: Cursor

    var history: [HistoryEntry] = []
    var resultNodes: [Node]? = nil
    var resultValue: Value? = nil
    var errorText: String? = nil
    var entered = false

    init(complex: Bool) {
        self.complexMode = complex
        self.cursor = Cursor(list)
    }

    var appIdentity: AppIdentity? { complexMode ? .complex : .calculate }
    var statusName: String { complexMode ? "Complex" : "Calculate" }
    var statusExtras: [String] { complexMode ? ["i"] : [] }
    var editorCursor: Cursor? { cursor }

    private func clearEntry() {
        list.items.removeAll()
        cursor.reset(list)
        resultNodes = nil
        resultValue = nil
        errorText = nil
        entered = false
    }

    private func beginFreshEntry() {
        guard entered else { return }
        clearEntry()
    }

    private func evaluate(_ machine: Machine, forceDecimal: Bool) {
        guard !list.isEmpty else { return }
        do {
            let value = try machine.evaluate(list)
            let nodes = Formatter.valueToNodes(value, machine.settings, forceDecimal: forceDecimal)
            errorText = nil
            resultValue = value
            resultNodes = nodes
            machine.recordAnswer(value)
            history.append(HistoryEntry(input: list.copy(), output: nodes))
            if history.count > 30 { history.removeFirst() }
            entered = true
        } catch let error as CalcError {
            errorText = error.message
            resultNodes = nil
            resultValue = nil
            entered = true
        } catch {
            errorText = CalcError.syntax.message
            resultNodes = nil
            resultValue = nil
            entered = true
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        switch key {
        case .execute:
            evaluate(machine, forceDecimal: shifted)
            return true
        case .ok:
            evaluate(machine, forceDecimal: false)
            return true
        case .allClear:
            clearEntry()
            return true

        case .format:
            if let value = resultValue {
                machine.present(Menus.format(machine, value: value) { [weak self] nodes in
                    self?.resultNodes = nodes
                })
            }
            return true

        case .up:
            if !entered && cursor.moveVertical(-1) { return true }
            if let last = history.last {
                list.items = last.input.copy().items
                cursor.reset(list)
                cursor.toEnd()
                resultNodes = nil
                resultValue = nil
                errorText = nil
                entered = false
            }
            return true

        case .down:
            if !entered { _ = cursor.moveVertical(1) }
            return true

        case .left, .right:
            if entered {
                entered = false
                resultNodes = nil
                errorText = nil
            }
            return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)

        default:
            break
        }

        // An operator straight after an answer continues from it, so pressing
        // + turns the next entry into "Ans+".
        if entered, resultValue != nil, key.continuesFromAnswer, !shifted {
            clearEntry()
            cursor.insert(text: "Ans")
            return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
        }

        if key.isInput { beginFreshEntry() }
        return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let style = MathStyle(fontSize: size, cursorVisible: machine.cursorVisible)

        // while the answer for this entry is on screen it is drawn below, so
        // it should not also appear in the history above
        let end = history.count - ((entered && resultNodes != nil) ? 1 : 0)
        let start = max(0, end - 2)
        let visible = end > start ? Array(history[start..<end]) : []

        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, entry in
                    MathView(list: entry.input, cursor: nil, style: style, showsPlaceholder: false)
                        .opacity(0.65)
                    HStack {
                        Spacer(minLength: 0)
                        MathView(list: NodeList(entry.output), cursor: nil, style: style,
                                 showsPlaceholder: false)
                            .opacity(0.65)
                    }
                }

                MathView(list: list, cursor: entered ? nil : cursor, style: style,
                         showsPlaceholder: false)

                if let errorText = errorText {
                    HStack {
                        Spacer(minLength: 0)
                        Text(errorText).font(LCD.font(size)).foregroundColor(LCD.ink)
                    }
                } else if let nodes = resultNodes {
                    HStack {
                        Spacer(minLength: 0)
                        MathView(list: NodeList(nodes), cursor: nil, style: style,
                                 showsPlaceholder: false)
                    }
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - Table

final class TableScreen: Screen {

    struct Row {
        var x: Double
        var f: String
        var g: String
    }

    var rows: [Row] = []
    var selectedRow = 0
    var statusName: String = "Table"
    var appIdentity: AppIdentity? { .table }

    func onEnter(_ machine: Machine) {
        if rows.isEmpty { defineFunctions(machine) }
    }

    func defineFunctions(_ machine: Machine) {
        machine.present(ExpressionPromptScreen(label: "f(x)=", seed: machine.definitions["f"],
                                               statusName: "Table") { [weak self] list, m in
            m.definitions["f"] = list
            guard let self = self else { return }
            if m.settings.tableStyle == .both {
                m.present(ExpressionPromptScreen(label: "g(x)=", seed: m.definitions["g"],
                                                 statusName: "Table") { second, machine in
                    machine.definitions["g"] = second
                    self.askRange(machine)
                })
            } else {
                self.askRange(m)
            }
        })
    }

    func askRange(_ machine: Machine) {
        machine.dismissTo(self)
        machine.present(ValueEditorScreen(title: "Table Range", fields: [
            ValueEditorScreen.Field(label: "Start", get: { $0.tableStart },
                                    set: { value, m in m.tableStart = value }),
            ValueEditorScreen.Field(label: "End", get: { $0.tableEnd },
                                    set: { value, m in m.tableEnd = value }),
            ValueEditorScreen.Field(label: "Step", get: { $0.tableStep },
                                    set: { value, m in m.tableStep = value })
        ], statusName: "Table", onFinish: { [weak self] m in
            guard let self = self else { return }
            m.dismissTo(self)
            self.build(m)
        }))
    }

    func build(_ machine: Machine) {
        let start = machine.tableStart
        let end = machine.tableEnd
        let step = machine.tableStep
        guard step != 0, (end - start) / step >= 0 else {
            machine.present(MessageScreen(lines: [CalcError.range.message]))
            return
        }
        var count = Int(((end - start) / step + 1e-9).rounded(.down)) + 1
        count = max(0, min(count, 45))

        var built: [Row] = []
        for index in 0..<count {
            let x = start + Double(index) * step
            built.append(Row(x: x,
                             f: evaluateDefinition("f", x: x, machine: machine),
                             g: machine.settings.tableStyle == .both
                                ? evaluateDefinition("g", x: x, machine: machine) : ""))
        }
        rows = built
        selectedRow = 0
    }

    private func evaluateDefinition(_ name: String, x: Double, machine: Machine) -> String {
        guard let definition = machine.definitions[name], !definition.isEmpty else { return "" }
        let context = machine.context()
        context.variables["x"] = Scalar.number(x)
        do {
            let value = try Evaluator.run(definition, context)
            return Formatter.valueToText(value, machine.settings)
        } catch let error as CalcError {
            return error.message
        } catch {
            return "ERROR"
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        guard !rows.isEmpty else {
            if key == .allClear { defineFunctions(machine) }
            return true
        }
        switch key {
        case .up: selectedRow = max(0, selectedRow - 1)
        case .down: selectedRow = min(rows.count - 1, selectedRow + 1)
        case .pageUp: selectedRow = max(0, selectedRow - 3)
        case .pageDown: selectedRow = min(rows.count - 1, selectedRow + 3)
        case .allClear:
            rows.removeAll()
            defineFunctions(machine)
        default:
            return false
        }
        return true
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        if rows.isEmpty {
            return AnyView(Text("Define f(x) to build a table")
                .font(LCD.font(size)).foregroundColor(LCD.dim))
        }
        let showsG = machine.settings.tableStyle == .both
        let perPage = 3
        let data = rows
        let chosen = selectedRow
        let settings = machine.settings
        let start = max(0, min(chosen - 1, data.count - perPage))
        let end = min(data.count, start + perPage)

        return AnyView(
            VStack(spacing: 0) {
                TableRowView(cells: showsG ? ["x", "f(x)", "g(x)"] : ["x", "f(x)"],
                             header: true, selected: false, size: size)
                ForEach(start..<max(start, end), id: \.self) { index in
                    let row = data[index]
                    let label = "\(index + 1):" + Formatter.numberToString(row.x, settings)
                    TableRowView(cells: showsG ? [label, row.f, row.g] : [label, row.f],
                                 header: false,
                                 selected: index == chosen,
                                 size: size)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

struct TableRowView: View {
    let cells: [String]
    let header: Bool
    let selected: Bool
    let size: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                Text(cell)
                    .font(LCD.font(size * 0.9, bold: header))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: header ? .center : .trailing)
                    .padding(.horizontal, 2)
                    .overlay(Rectangle().stroke(LCD.ink.opacity(0.45), lineWidth: 0.6))
            }
        }
        .foregroundColor(selected ? LCD.background : LCD.ink)
        .background(selected ? LCD.ink : (header ? LCD.ink.opacity(0.12) : Color.clear))
    }
}

// MARK: - Statistics

final class StatisticsScreen: Screen {

    var selectedRow = 0
    var selectedColumn = 0
    var statusName: String = "Statistics"
    var appIdentity: AppIdentity? { .statistics }

    private var buffer: NodeList?
    private var cursor: Cursor?
    private var didChooseType = false

    var editorCursor: Cursor? { cursor }

    func onEnter(_ machine: Machine) {
        if machine.statisticsRows.isEmpty && !didChooseType {
            didChooseType = true
            machine.present(Menus.statisticsTypes())
        }
    }

    private func columns(_ machine: Machine) -> [String] {
        var names = machine.statisticsType.columnNames
        if machine.settings.statisticsFrequency { names.append("Freq") }
        return names
    }

    private func setCell(_ machine: Machine, value: Double) {
        let width = columns(machine).count
        while machine.statisticsRows.count <= selectedRow {
            var blank = Array(repeating: 0.0, count: width)
            if machine.settings.statisticsFrequency { blank[width - 1] = 1 }
            machine.statisticsRows.append(blank)
        }
        var row = machine.statisticsRows[selectedRow]
        while row.count < width { row.append(machine.settings.statisticsFrequency ? 1 : 0) }
        if selectedColumn < row.count { row[selectedColumn] = value }
        machine.statisticsRows[selectedRow] = row
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        let width = columns(machine).count

        if let cursor = cursor, let buffer = buffer {
            switch key {
            case .execute, .ok, .down:
                do {
                    let value = buffer.isEmpty ? 0 : try machine.evaluate(buffer).realValue
                    setCell(machine, value: value)
                    self.cursor = nil
                    self.buffer = nil
                    selectedRow += 1
                } catch let error as CalcError {
                    machine.present(MessageScreen(lines: [error.message]))
                } catch {
                    machine.present(MessageScreen(lines: [CalcError.syntax.message]))
                }
            case .allClear:
                self.cursor = nil
                self.buffer = nil
            default:
                return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
            }
            return true
        }

        switch key {
        case .up: selectedRow = max(0, selectedRow - 1)
        case .down: selectedRow = min(machine.statisticsRows.count, selectedRow + 1)
        case .left: selectedColumn = max(0, selectedColumn - 1)
        case .right: selectedColumn = min(width - 1, selectedColumn + 1)
        case .del:
            if selectedRow < machine.statisticsRows.count {
                machine.statisticsRows.remove(at: selectedRow)
                selectedRow = min(selectedRow, machine.statisticsRows.count)
            }
        case .allClear:
            break
        case .execute, .ok:
            startEditing()
        default:
            if key.isInput {
                startEditing()
                if let cursor = cursor {
                    return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
                }
                return true
            }
            return false
        }
        return true
    }

    private func startEditing() {
        let list = NodeList()
        buffer = list
        cursor = Cursor(list)
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let names = columns(machine)
        let data = machine.statisticsRows
        let settings = machine.settings
        let perPage = 3
        let chosenRow = selectedRow
        let chosenColumn = selectedColumn
        let editBuffer = buffer
        let editCursor = cursor
        let start = max(0, min(chosenRow - 1, max(0, data.count + 1 - perPage)))
        let end = min(data.count + 1, start + perPage)
        let style = MathStyle(fontSize: size * 0.9, cursorVisible: machine.cursorVisible)
        let caption = machine.statisticsType.label + "   TOOLS for results"

        return AnyView(
            VStack(spacing: 0) {
                TableRowView(cells: [""] + names, header: true, selected: false, size: size)
                ForEach(start..<max(start, end), id: \.self) { index in
                    HStack(spacing: 0) {
                        Text("\(index + 1)")
                            .font(LCD.font(size * 0.9, bold: true))
                            .frame(maxWidth: .infinity)
                            .overlay(Rectangle().stroke(LCD.ink.opacity(0.45), lineWidth: 0.6))
                            .foregroundColor(LCD.ink)
                        ForEach(0..<names.count, id: \.self) { column in
                            StatCellView(
                                text: StatisticsScreen.cellText(rows: data, row: index,
                                                                column: column, settings: settings),
                                selected: index == chosenRow && column == chosenColumn,
                                buffer: (index == chosenRow && column == chosenColumn)
                                    ? editBuffer : nil,
                                cursor: editCursor,
                                size: size,
                                style: style)
                        }
                    }
                }
                Text(caption)
                    .font(LCD.font(size * 0.8))
                    .foregroundColor(LCD.dim)
                Spacer(minLength: 0)
            }
        )
    }

    static func cellText(rows: [[Double]], row: Int, column: Int,
                         settings: CalcSettings) -> String {
        guard row < rows.count else { return "" }
        let values = rows[row]
        guard column < values.count else { return "" }
        return Formatter.numberToString(values[column], settings)
    }
}

struct StatCellView: View {
    let text: String
    let selected: Bool
    let buffer: NodeList?
    let cursor: Cursor?
    let size: CGFloat
    let style: MathStyle

    private var editing: Bool { buffer != nil }

    var body: some View {
        Group {
            if let buffer = buffer {
                MathView(list: buffer, cursor: cursor, style: style, showsPlaceholder: false)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text(text)
                    .font(LCD.font(size * 0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 2)
        .foregroundColor(selected && !editing ? LCD.background : LCD.ink)
        .background(selected && !editing ? LCD.ink : Color.clear)
        .overlay(Rectangle().stroke(LCD.ink.opacity(0.45), lineWidth: 0.6))
    }
}

// MARK: - Distribution

final class DistributionScreen: Screen {

    var statusName: String = "Distribution"
    var appIdentity: AppIdentity? { .distribution }
    private var didChooseType = false

    func onEnter(_ machine: Machine) {
        if !didChooseType && machine.distributionResult == nil {
            didChooseType = true
            machine.present(Menus.distributionTypes(machine))
        }
    }

    func askParameters(_ machine: Machine) {
        let type = machine.distributionType
        let fields = type.fields.map { name -> ValueEditorScreen.Field in
            let storageKey = type.rawValue + ":" + name
            return ValueEditorScreen.Field(
                label: name,
                get: { m in m.distributionValues[storageKey] ?? (type.defaults[name] ?? 0) },
                set: { value, m in m.distributionValues[storageKey] = value })
        }
        machine.present(ValueEditorScreen(title: type.label, fields: fields,
                                          statusName: "Distribution",
                                          onFinish: { [weak self] m in
            guard let self = self else { return }
            m.dismissTo(self)
            self.compute(m)
        }))
    }

    func compute(_ machine: Machine) {
        let type = machine.distributionType
        var values: [String: Double] = [:]
        for name in type.fields {
            values[name] = machine.distributionValues[type.rawValue + ":" + name]
                ?? type.defaults[name]
        }
        do {
            let result = try Distributions.evaluate(type, values)
            machine.distributionResult = result
            machine.answer = Scalar.number(result)
        } catch let error as CalcError {
            machine.distributionResult = nil
            machine.present(MessageScreen(lines: [error.message]))
        } catch {
            machine.distributionResult = nil
            machine.present(MessageScreen(lines: [CalcError.math.message]))
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        if key == .execute || key == .ok || key == .allClear {
            askParameters(machine)
            return true
        }
        return false
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let type = machine.distributionType
        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                MenuTitle(text: type.label, size: size)
                if let result = machine.distributionResult {
                    ForEach(type.fields, id: \.self) { name in
                        let value = machine.distributionValues[type.rawValue + ":" + name]
                            ?? type.defaults[name] ?? 0
                        Text(name + "=" + Formatter.numberToString(value, machine.settings))
                            .font(LCD.font(size * 0.9))
                            .foregroundColor(LCD.dim)
                    }
                    HStack {
                        Spacer(minLength: 0)
                        Text(type.resultLabel + "=" +
                             Formatter.numberToString(result, machine.settings))
                            .font(LCD.font(size))
                            .foregroundColor(LCD.ink)
                    }
                } else {
                    Text("Press = to enter values")
                        .font(LCD.font(size)).foregroundColor(LCD.dim)
                }
                Spacer(minLength: 0)
            }
        )
    }
}

// MARK: - Vector

final class VectorScreen: Screen {

    let list = NodeList()
    let cursor: Cursor
    var resultNodes: [Node]? = nil
    var errorText: String? = nil
    var entered = false
    var statusName: String = "Vector"
    var appIdentity: AppIdentity? { .vector }
    private var didDefine = false

    init() {
        cursor = Cursor(list)
    }

    var editorCursor: Cursor? { cursor }

    func onEnter(_ machine: Machine) {
        if !didDefine {
            didDefine = true
            machine.present(Menus.vectorDefinition(machine))
        }
    }

    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool {
        switch key {
        case .execute, .ok:
            guard !list.isEmpty else { return true }
            do {
                let value = try machine.evaluate(list)
                resultNodes = Formatter.valueToNodes(value, machine.settings)
                errorText = nil
                machine.recordAnswer(value)
                entered = true
            } catch let error as CalcError {
                errorText = error.message
                resultNodes = nil
                entered = true
            } catch {
                errorText = CalcError.syntax.message
                resultNodes = nil
                entered = true
            }
            return true

        case .allClear:
            list.items.removeAll()
            cursor.reset(list)
            resultNodes = nil
            errorText = nil
            entered = false
            return true

        default:
            if key.isInput && entered {
                list.items.removeAll()
                cursor.reset(list)
                resultNodes = nil
                errorText = nil
                entered = false
            }
            return Editing.apply(key: key, shifted: shifted, cursor: cursor, machine: machine)
        }
    }

    func makeView(_ machine: Machine) -> AnyView {
        let size = machine.displayFont
        let style = MathStyle(fontSize: size, cursorVisible: machine.cursorVisible)
        let summary = ["VctA", "VctB", "VctC", "VctD"].map { name in
            String(name.suffix(1)) + "(\(machine.vectorDimensions[name] ?? 3))"
        }.joined(separator: " ")

        return AnyView(
            VStack(alignment: .leading, spacing: 1) {
                Text(summary).font(LCD.font(size * 0.8)).foregroundColor(LCD.dim)
                MathView(list: list, cursor: entered ? nil : cursor, style: style,
                         showsPlaceholder: false)
                if let errorText = errorText {
                    HStack {
                        Spacer(minLength: 0)
                        Text(errorText).font(LCD.font(size)).foregroundColor(LCD.ink)
                    }
                } else if let nodes = resultNodes {
                    HStack {
                        Spacer(minLength: 0)
                        MathView(list: NodeList(nodes), cursor: nil, style: style,
                                 showsPlaceholder: false)
                    }
                }
                Spacer(minLength: 0)
            }
        )
    }
}
