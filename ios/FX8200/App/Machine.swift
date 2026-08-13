//
//  Machine.swift
//
//  The calculator's state and its screen stack. Screens are reference types
//  that own their own editing state; the machine bumps a revision counter
//  after every key so SwiftUI redraws.
//

import SwiftUI

// MARK: - screens

protocol Screen: AnyObject {
    var statusName: String { get }
    var statusExtras: [String] { get }
    var appIdentity: AppIdentity? { get }

    /// The list and cursor the CATALOG should insert into, if any.
    var editorCursor: Cursor? { get }

    func onEnter(_ machine: Machine)
    func onReturn(_ machine: Machine)
    func handle(_ key: KeyID, shifted: Bool, machine: Machine) -> Bool
    func makeView(_ machine: Machine) -> AnyView
}

extension Screen {
    var statusExtras: [String] { [] }
    var appIdentity: AppIdentity? { nil }
    var editorCursor: Cursor? { nil }
    func onEnter(_ machine: Machine) {}
    func onReturn(_ machine: Machine) {}
}

enum AppIdentity: String {
    case calculate, statistics, distribution, table, complex, vector
}

// MARK: - persistence

private struct Snapshot: Codable {
    var settings = CalcSettings()
    var variables: [String: Double] = [:]
    var vectors: [String: [Double]] = [:]
    var vectorDimensions: [String: Int] = [:]
    var definitions: [String: NodeList] = [:]
    var statisticsRows: [[Double]] = []
    var statisticsType: String = StatType.oneVariable.rawValue
    var tableStart: Double = 1
    var tableEnd: Double = 5
    var tableStep: Double = 1
    var contrast: Double = 0.5
}

// MARK: - machine

final class Machine: ObservableObject {

    @Published private(set) var revision: Int = 0

    var settings = CalcSettings()
    var variables: [String: Scalar] = [:]
    var vectors: [String: [Double]] = ["VctA": [0, 0, 0], "VctB": [0, 0, 0],
                                       "VctC": [0, 0, 0], "VctD": [0, 0, 0]]
    var vectorDimensions: [String: Int] = ["VctA": 3, "VctB": 3, "VctC": 3, "VctD": 3]
    var definitions: [String: NodeList] = [:]
    var answer = Scalar.number(0)
    var previousAnswer = Scalar.number(0)
    var contrast: Double = 0.5

    var shiftActive = false
    var isOff = false

    /// Set by the view layer once the device has been sized to the screen.
    var displayFont: CGFloat = 14
    var cursorVisible = true

    private(set) var stack: [Screen] = []

    // statistics and table state live here so they survive app switches
    var statisticsRows: [[Double]] = []
    var statisticsType: StatType = .oneVariable
    var tableStart: Double = 1
    var tableEnd: Double = 5
    var tableStep: Double = 1
    var distributionType: DistributionType = .binomialPD
    var distributionValues: [String: Double] = [:]
    var distributionResult: Double? = nil

    init() {
        for name in ["A", "B", "C", "D", "E", "F", "x", "y", "z"] {
            variables[name] = Scalar.number(0)
        }
        load()
        stack = [CalculateScreen(complex: false)]
        stack[0].onEnter(self)
    }

    // MARK: stack

    var top: Screen? { stack.last }
    var base: Screen? { stack.first }

    func present(_ screen: Screen) {
        stack.append(screen)
        screen.onEnter(self)
        refresh()
    }

    @discardableResult
    func dismiss() -> Bool {
        guard stack.count > 1 else { return false }
        stack.removeLast()
        stack.last?.onReturn(self)
        refresh()
        return true
    }

    func dismissTo(_ screen: Screen) {
        while stack.count > 1 && stack.last !== screen {
            stack.removeLast()
        }
        refresh()
    }

    func setApp(_ screen: Screen) {
        stack = [screen]
        screen.onEnter(self)
        refresh()
    }

    func refresh() {
        revision &+= 1
    }

    // MARK: evaluation

    func context() -> EvalContext {
        let context = EvalContext()
        context.angle = settings.angle
        context.variables = variables
        context.answer = answer
        context.previousAnswer = previousAnswer
        context.complexEnabled = (base?.appIdentity == .complex)
        context.definitions = definitions
        context.vectors = vectors
        if settings.numberFormat.mode == .fix {
            context.fixDigits = settings.numberFormat.value
        }
        if base?.appIdentity == .statistics {
            var stats: [String: Double] = [:]
            for entry in Stats.variables(rows: statisticsRows, type: statisticsType,
                                         useFrequency: settings.statisticsFrequency) {
                stats[entry.0] = entry.1
            }
            context.statistics = stats
        }
        return context
    }

    /// Evaluate, then copy back anything the expression stored (Pol and Rec
    /// write into x and y).
    func evaluate(_ list: NodeList) throws -> Value {
        let context = self.context()
        let value = try Evaluator.run(list, context)
        variables = context.variables
        return value
    }

    func recordAnswer(_ value: Value) {
        if case .scalar(let s) = value {
            previousAnswer = answer
            answer = s
        }
    }

    // MARK: keys

    func press(_ key: KeyID) {
        let shifted = shiftActive
        if key != .shift { shiftActive = false }

        if isOff {
            if key == .on { isOff = false }
            refresh()
            return
        }

        switch key {
        case .shift:
            shiftActive = !shifted
            refresh()
            return
        case .allClear where shifted:
            isOff = true
            save()
            refresh()
            return
        case .on:
            refresh()
            return
        default:
            break
        }

        if let screen = top, screen.handle(key, shifted: shifted, machine: self) {
            save()
            refresh()
            return
        }

        switch key {
        case .home:
            setApp(HomeScreen(selection: HomeScreen.index(of: base?.appIdentity)))
        case .settings:
            present(Menus.settings(self))
        case .back:
            _ = dismiss()
        case .catalog:
            present(Menus.catalog(self))
        case .tools:
            present(Menus.tools(self))
        case .variable:
            present(Menus.variables(self))
        case .function:
            present(Menus.functionMenu(self))
        default:
            break
        }
        save()
        refresh()
    }

    /// Insert nodes into whichever screen below the menus is being edited.
    func insertIntoEditor(_ nodes: [Node]) {
        for screen in stack.reversed() {
            if let cursor = screen.editorCursor {
                cursor.insert(nodes: nodes)
                return
            }
        }
    }

    // MARK: persistence

    private let storageKey = "fx8200.snapshot"

    func save() {
        var snapshot = Snapshot()
        snapshot.settings = settings
        for (name, value) in variables { snapshot.variables[name] = value.re.v }
        snapshot.vectors = vectors
        snapshot.vectorDimensions = vectorDimensions
        snapshot.definitions = definitions
        snapshot.statisticsRows = statisticsRows
        snapshot.statisticsType = statisticsType.rawValue
        snapshot.tableStart = tableStart
        snapshot.tableEnd = tableEnd
        snapshot.tableStep = tableStep
        snapshot.contrast = contrast
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        settings = snapshot.settings
        for (name, value) in snapshot.variables { variables[name] = Scalar.number(value) }
        if !snapshot.vectors.isEmpty { vectors = snapshot.vectors }
        if !snapshot.vectorDimensions.isEmpty { vectorDimensions = snapshot.vectorDimensions }
        definitions = snapshot.definitions
        statisticsRows = snapshot.statisticsRows
        statisticsType = StatType(rawValue: snapshot.statisticsType) ?? .oneVariable
        tableStart = snapshot.tableStart
        tableEnd = snapshot.tableEnd
        tableStep = snapshot.tableStep
        contrast = snapshot.contrast
    }

    func resetEverything() {
        UserDefaults.standard.removeObject(forKey: storageKey)
        settings = CalcSettings()
        for name in ["A", "B", "C", "D", "E", "F", "x", "y", "z"] {
            variables[name] = Scalar.number(0)
        }
        definitions = [:]
        statisticsRows = []
        answer = Scalar.number(0)
        previousAnswer = Scalar.number(0)
        distributionResult = nil
        setApp(CalculateScreen(complex: false))
    }

    // MARK: status line

    var statusBadges: [String] {
        var badges: [String] = []
        if shiftActive { badges.append("⇧") }
        if settings.inputOutput.naturalInput { badges.append("Math") }
        badges.append(settings.angle.rawValue)
        if let badge = settings.numberFormat.badge { badges.append(badge) }
        if settings.engineerSymbol { badges.append("ENG") }
        badges.append(contentsOf: top?.statusExtras ?? [])
        return badges
    }
}

// MARK: - Codable support for stored expressions

extension NodeList: Codable {
    convenience init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(try container.decode([Node].self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(items)
    }
}

extension Node: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, text, slots
    }

    convenience init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .kind)
        let kind = NodeKind(rawValue: raw) ?? .character
        let text = try container.decode(String.self, forKey: .text)
        let slots = try container.decodeIfPresent([NodeList].self, forKey: .slots) ?? []
        self.init(kind, text, slots)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind.rawValue, forKey: .kind)
        try container.encode(text, forKey: .text)
        try container.encode(slots, forKey: .slots)
    }
}
