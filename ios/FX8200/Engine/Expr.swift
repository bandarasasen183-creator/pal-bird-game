//
//  Expr.swift
//
//  The document model behind the natural textbook display.
//
//  An expression is a list of nodes. Most are single characters; the
//  interesting ones (fractions, radicals, superscripts, function calls) own
//  child lists called slots. Both nodes and lists are reference types so the
//  cursor can hold on to a nested list and edit it in place, which is what
//  makes the left and right arrows walk into a fraction the way the hardware
//  does.
//

import Foundation

enum NodeKind: String {
    case character      // a digit, operator, variable or symbol
    case postfix        // x², x³, x⁻¹, !, %
    case fraction       // slots: numerator, denominator
    case mixed          // slots: whole, numerator, denominator
    case radical        // slots: body
    case nthRoot        // slots: index, body
    case superscript_   // slots: exponent
    case function       // slots: argument
    case logBase        // slots: base, argument
    case absolute       // slots: body
    case bracket        // slots: body

    var slotCount: Int {
        switch self {
        case .character, .postfix: return 0
        case .radical, .superscript_, .function, .absolute, .bracket: return 1
        case .fraction, .nthRoot, .logBase: return 2
        case .mixed: return 3
        }
    }

    var isStructure: Bool { slotCount > 0 }
}

/// A list of nodes, by reference, so a cursor can point into one.
final class NodeList {
    var items: [Node]

    init(_ items: [Node] = []) {
        self.items = items
    }

    var count: Int { items.count }
    var isEmpty: Bool { items.isEmpty }

    func copy() -> NodeList {
        NodeList(items.map { $0.copy() })
    }

    static func text(_ s: String) -> NodeList {
        NodeList(s.map { Node(.character, String($0)) })
    }
}

final class Node {
    let kind: NodeKind
    var text: String            // character value, postfix mark, or function name
    var slots: [NodeList]

    init(_ kind: NodeKind, _ text: String = "") {
        self.kind = kind
        self.text = text
        self.slots = (0..<kind.slotCount).map { _ in NodeList() }
    }

    init(_ kind: NodeKind, _ text: String, _ slots: [NodeList]) {
        self.kind = kind
        self.text = text
        self.slots = slots
        while self.slots.count < kind.slotCount { self.slots.append(NodeList()) }
    }

    func copy() -> Node {
        Node(kind, text, slots.map { $0.copy() })
    }

    // convenience constructors

    static func ch(_ s: String) -> Node { Node(.character, s) }
    static func post(_ s: String) -> Node { Node(.postfix, s) }
    static func fraction(_ n: NodeList = NodeList(), _ d: NodeList = NodeList()) -> Node {
        Node(.fraction, "", [n, d])
    }
    static func mixed(_ w: NodeList = NodeList(), _ n: NodeList = NodeList(),
                      _ d: NodeList = NodeList()) -> Node {
        Node(.mixed, "", [w, n, d])
    }
    static func radical(_ b: NodeList = NodeList()) -> Node { Node(.radical, "", [b]) }
    static func nthRoot(_ i: NodeList = NodeList(), _ b: NodeList = NodeList()) -> Node {
        Node(.nthRoot, "", [i, b])
    }
    static func superscript(_ e: NodeList = NodeList()) -> Node { Node(.superscript_, "", [e]) }
    static func function(_ name: String, _ a: NodeList = NodeList()) -> Node {
        Node(.function, name, [a])
    }
    static func logBase(_ b: NodeList = NodeList(), _ a: NodeList = NodeList()) -> Node {
        Node(.logBase, "", [b, a])
    }
    static func absolute(_ b: NodeList = NodeList()) -> Node { Node(.absolute, "", [b]) }
    static func bracket(_ b: NodeList = NodeList()) -> Node { Node(.bracket, "", [b]) }
}

// MARK: - linear text, for compact display and for tests

enum ExprText {
    static func render(_ list: NodeList) -> String {
        var out = ""
        for n in list.items {
            switch n.kind {
            case .character, .postfix:
                out += n.text
            case .fraction:
                out += "(" + render(n.slots[0]) + ")/(" + render(n.slots[1]) + ")"
            case .mixed:
                out += render(n.slots[0]) + "+(" + render(n.slots[1]) + ")/(" + render(n.slots[2]) + ")"
            case .radical:
                out += "√(" + render(n.slots[0]) + ")"
            case .nthRoot:
                out += "(" + render(n.slots[0]) + ")√(" + render(n.slots[1]) + ")"
            case .superscript_:
                out += "^(" + render(n.slots[0]) + ")"
            case .function:
                out += n.text + "(" + render(n.slots[0]) + ")"
            case .logBase:
                out += "log(" + render(n.slots[0]) + "," + render(n.slots[1]) + ")"
            case .absolute:
                out += "|" + render(n.slots[0]) + "|"
            case .bracket:
                out += "(" + render(n.slots[0]) + ")"
            }
        }
        return out
    }
}

// MARK: - cursor

final class Cursor {

    struct Frame {
        let list: NodeList      // the list the owning node sits in
        let index: Int          // where in that list the owning node sits
        let slot: Int           // which slot of the node we descended into
        let node: Node
    }

    var root: NodeList
    var list: NodeList
    var index: Int
    var frames: [Frame]

    init(_ root: NodeList) {
        self.root = root
        self.list = root
        self.index = root.count
        self.frames = []
    }

    func reset(_ newRoot: NodeList) {
        root = newRoot
        list = newRoot
        index = newRoot.count
        frames = []
    }

    func toStart() {
        list = root
        index = 0
        frames = []
    }

    func toEnd() {
        list = root
        index = root.count
        frames = []
    }

    func enter(_ node: Node, at nodeIndex: Int, slot: Int, atEnd: Bool) {
        frames.append(Frame(list: list, index: nodeIndex, slot: slot, node: node))
        list = node.slots[slot]
        index = atEnd ? list.count : 0
    }

    @discardableResult
    func exit(after: Bool) -> Bool {
        guard let frame = frames.popLast() else { return false }
        list = frame.list
        index = after ? frame.index + 1 : frame.index
        return true
    }

    @discardableResult
    func moveRight() -> Bool {
        if index < list.count {
            let node = list.items[index]
            if node.kind.isStructure {
                enter(node, at: index, slot: 0, atEnd: false)
            } else {
                index += 1
            }
            return true
        }
        guard let frame = frames.last else { return false }
        if frame.slot < frame.node.kind.slotCount - 1 {
            frames.removeLast()
            list = frame.list
            enter(frame.node, at: frame.index, slot: frame.slot + 1, atEnd: false)
            return true
        }
        return exit(after: true)
    }

    @discardableResult
    func moveLeft() -> Bool {
        if index > 0 {
            let node = list.items[index - 1]
            if node.kind.isStructure {
                enter(node, at: index - 1, slot: node.kind.slotCount - 1, atEnd: true)
            } else {
                index -= 1
            }
            return true
        }
        guard let frame = frames.last else { return false }
        if frame.slot > 0 {
            frames.removeLast()
            list = frame.list
            enter(frame.node, at: frame.index, slot: frame.slot - 1, atEnd: true)
            return true
        }
        return exit(after: false)
    }

    /// Up and down inside a structure: numerator to denominator and so on.
    /// `direction` is -1 for up, +1 for down.
    @discardableResult
    func moveVertical(_ direction: Int) -> Bool {
        var depth = frames.count - 1
        while depth >= 0 {
            let frame = frames[depth]
            var target: Int? = nil

            switch frame.node.kind {
            case .fraction:
                if direction < 0 && frame.slot == 1 { target = 0 }
                if direction > 0 && frame.slot == 0 { target = 1 }
            case .mixed:
                if direction < 0 && frame.slot == 2 { target = 1 }
                if direction < 0 && frame.slot == 1 { target = 0 }
                if direction > 0 && frame.slot == 0 { target = 1 }
                if direction > 0 && frame.slot == 1 { target = 2 }
            case .nthRoot:
                if direction < 0 && frame.slot == 1 { target = 0 }
                if direction > 0 && frame.slot == 0 { target = 1 }
            case .logBase:
                if direction < 0 && frame.slot == 1 { target = 0 }
                if direction > 0 && frame.slot == 0 { target = 1 }
            case .superscript_:
                if direction > 0 {
                    // dropping out of a superscript lands back on the baseline
                    frames.removeSubrange(depth..<frames.count)
                    list = frame.list
                    index = frame.index + 1
                    return true
                }
            default:
                break
            }

            if let slot = target {
                frames.removeSubrange(depth..<frames.count)
                list = frame.list
                enter(frame.node, at: frame.index, slot: slot, atEnd: false)
                return true
            }
            depth -= 1
        }

        // stepping up into a superscript that sits just to the left
        if direction < 0 && index > 0 {
            let previous = list.items[index - 1]
            if previous.kind == .superscript_ {
                enter(previous, at: index - 1, slot: 0, atEnd: true)
                return true
            }
        }
        return false
    }

    // MARK: editing

    func insert(_ node: Node, enterSlot: Int? = nil) {
        list.items.insert(node, at: index)
        if let slot = enterSlot, slot < node.kind.slotCount {
            enter(node, at: index, slot: slot, atEnd: false)
        } else {
            index += 1
        }
    }

    func insert(text: String) {
        for character in text {
            list.items.insert(Node.ch(String(character)), at: index)
            index += 1
        }
    }

    func insert(nodes: [Node]) {
        for node in nodes {
            list.items.insert(node, at: index)
            if node.kind.isStructure && node.slots[0].isEmpty {
                enter(node, at: index, slot: 0, atEnd: false)
            } else {
                index += 1
            }
        }
    }

    /// Take the token immediately to the left, so the fraction key can pull
    /// "12" up into the numerator the way the hardware does.
    func takePrecedingOperand() -> NodeList? {
        guard index > 0 else { return nil }
        let previous = list.items[index - 1]

        if previous.kind.isStructure || previous.kind == .postfix {
            var start = index - 1
            while start > 0 && list.items[start].kind == .postfix { start -= 1 }
            let taken = Array(list.items[start..<index])
            list.items.removeSubrange(start..<index)
            index = start
            return NodeList(taken)
        }

        if previous.kind == .character {
            let value = previous.text
            var start = index
            if isDigit(value) || value == "." {
                while start > 0 && list.items[start - 1].kind == .character
                        && (isDigit(list.items[start - 1].text) || list.items[start - 1].text == ".") {
                    start -= 1
                }
            } else if isOperandCharacter(value) {
                start = index - 1
            } else {
                return nil          // operators are not operands
            }
            let taken = Array(list.items[start..<index])
            list.items.removeSubrange(start..<index)
            index = start
            return NodeList(taken)
        }
        return nil
    }

    private func isDigit(_ s: String) -> Bool {
        guard s.count == 1, let c = s.first else { return false }
        return c >= "0" && c <= "9"
    }

    private func isOperandCharacter(_ s: String) -> Bool {
        if s == "Ans" || s == "PreAns" { return true }
        guard s.count == 1 else { return false }
        return "ABCDEFxyzπei".contains(s)
    }

    @discardableResult
    func backspace() -> Bool {
        if index > 0 {
            let node = list.items[index - 1]
            if node.kind.isStructure {
                // dissolve the structure but keep everything inside it
                var contents: [Node] = []
                for slot in node.slots { contents.append(contentsOf: slot.items) }
                list.items.remove(at: index - 1)
                index -= 1
                list.items.insert(contentsOf: contents, at: index)
                index += contents.count
                return true
            }
            list.items.remove(at: index - 1)
            index -= 1
            return true
        }

        // at the start of a slot: dissolve the node that owns it
        guard let frame = frames.popLast() else { return false }
        var contents: [Node] = []
        for slot in frame.node.slots { contents.append(contentsOf: slot.items) }
        list = frame.list
        list.items.remove(at: frame.index)
        index = frame.index
        list.items.insert(contentsOf: contents, at: index)
        return true
    }
}
