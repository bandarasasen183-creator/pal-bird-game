//
//  Parser.swift
//
//  Turns the editor's node list into a tree that can be evaluated.
//
//  The precedence follows the table printed in the Casio manual, including
//  the detail that catches everyone out: an implied multiplication in front
//  of pi, e, a variable or a function binds tighter than division, so 6/2pi
//  is 6/(2pi) — while an implied multiplication in front of a bracket does
//  not, so 6/2(1+2) is 9.
//

import Foundation

indirect enum AST {
    case number(String)
    case variable(String)
    case constant(String)
    case unary(String, AST)
    case binary(String, AST, AST)
    case postfix(String, AST)
    case sexagesimal([AST])
    case relation(String, AST, AST)
    case call(String, [AST])
}

enum Token {
    case number(String)
    case variable(String)
    case constant(String)
    case op(String)
    case structure(Node)
}

enum ExprParser {

    static let variableNames: Set<String> = ["A", "B", "C", "D", "E", "F", "x", "y", "z"]
    static let constantNames: [String: String] = [
        "π": "pi", "e": "e", "i": "i", "Ans": "Ans", "PreAns": "PreAns"
    ]
    static let relations: Set<String> = ["=", "≠", ">", "<", "≥", "≤"]

    // MARK: tokenizer

    static func tokenize(_ list: NodeList) -> [Token] {
        var tokens: [Token] = []
        var i = 0
        let items = list.items
        while i < items.count {
            let node = items[i]
            if node.kind == .character {
                let value = node.text
                if isDigit(value) || value == "." {
                    var s = ""
                    while i < items.count && items[i].kind == .character
                            && (isDigit(items[i].text) || items[i].text == ".") {
                        s += items[i].text
                        i += 1
                    }
                    tokens.append(.number(s))
                    continue
                }
                if let name = constantNames[value] {
                    tokens.append(.constant(name))
                    i += 1
                    continue
                }
                if variableNames.contains(value) {
                    tokens.append(.variable(value))
                    i += 1
                    continue
                }
                tokens.append(.op(value))
                i += 1
                continue
            }
            tokens.append(.structure(node))
            i += 1
        }
        return tokens
    }

    private static func isDigit(_ s: String) -> Bool {
        guard s.count == 1, let c = s.first else { return false }
        return c >= "0" && c <= "9"
    }

    // MARK: entry points

    static func parse(_ list: NodeList) throws -> AST {
        if list.isEmpty { throw CalcError.syntax }
        let parser = Parser(tokenize(list))
        let ast = try parser.parseExpression()
        if !parser.isAtEnd {
            while !parser.isAtEnd && parser.matches(")") { parser.advance() }
            if !parser.isAtEnd { throw CalcError.syntax }
        }
        return ast
    }

    /// Split a function argument slot on top level commas.
    static func splitArguments(_ list: NodeList) throws -> [AST] {
        var groups: [[Node]] = [[]]
        var depth = 0
        for node in list.items {
            if node.kind == .character {
                if node.text == "(" { depth += 1 }
                if node.text == ")" { depth -= 1 }
                if node.text == "," && depth == 0 {
                    groups.append([])
                    continue
                }
            }
            groups[groups.count - 1].append(node)
        }
        if groups.count == 1 && groups[0].isEmpty { return [] }
        var out: [AST] = []
        for group in groups {
            out.append(try parse(NodeList(group)))
        }
        return out
    }

    // MARK: recursive descent

    final class Parser {
        private let tokens: [Token]
        private var position = 0

        init(_ tokens: [Token]) {
            self.tokens = tokens
        }

        var isAtEnd: Bool { position >= tokens.count }

        func peek() -> Token? {
            position < tokens.count ? tokens[position] : nil
        }

        func advance() {
            position += 1
        }

        func matches(_ symbol: String) -> Bool {
            if case .op(let v)? = peek(), v == symbol { return true }
            return false
        }

        func consume(_ symbol: String) -> Bool {
            if matches(symbol) {
                position += 1
                return true
            }
            return false
        }

        func parseExpression() throws -> AST {
            let left = try parseAdditive()
            if case .op(let v)? = peek(), ExprParser.relations.contains(v) {
                position += 1
                let right = try parseAdditive()
                return .relation(v, left, right)
            }
            return left
        }

        func parseAdditive() throws -> AST {
            var left = try parseMultiplicative()
            while true {
                if consume("+") {
                    left = .binary("+", left, try parseMultiplicative())
                } else if matches("-") || matches("−") {
                    position += 1
                    left = .binary("-", left, try parseMultiplicative())
                } else {
                    return left
                }
            }
        }

        func parseMultiplicative() throws -> AST {
            var left = try parsePermutation()
            while true {
                if matches("×") || matches("*") {
                    position += 1
                    left = .binary("*", left, try parsePermutation())
                } else if matches("÷") || matches("/") {
                    position += 1
                    left = .binary("/", left, try parsePermutation())
                } else if startsLooseImplicitProduct() {
                    left = .binary("*", left, try parsePermutation())
                } else {
                    return left
                }
            }
        }

        /// Implied multiplication that behaves like an ordinary times sign:
        /// the one in front of a bracket.
        private func startsLooseImplicitProduct() -> Bool {
            switch peek() {
            case .op(let v)?:
                return v == "("
            case .structure(let node)?:
                return node.kind == .bracket
            case .number?:
                return true
            default:
                return false
            }
        }

        func parsePermutation() throws -> AST {
            var left = try parseUnary()
            while true {
                if consume("nPr") {
                    left = .binary("P", left, try parseUnary())
                } else if consume("nCr") {
                    left = .binary("C", left, try parseUnary())
                } else {
                    return left
                }
            }
        }

        func parseUnary() throws -> AST {
            if matches("-") || matches("−") {
                position += 1
                return .unary("-", try parseUnary())
            }
            if consume("+") {
                return try parseUnary()
            }
            return try parseImplicit()
        }

        /// High priority implied multiplication: 2pi, 5A, 3sin(30), 2sqrt(3).
        func parseImplicit() throws -> AST {
            var left = try parsePostfix()
            while true {
                var tight = false
                switch peek() {
                case .constant?, .variable?:
                    tight = true
                case .structure(let node)?:
                    switch node.kind {
                    case .function, .radical, .nthRoot, .logBase, .absolute, .fraction, .mixed:
                        tight = true
                    default:
                        tight = false
                    }
                default:
                    tight = false
                }
                if !tight { return left }
                left = .binary("*", left, try parsePostfix())
            }
        }

        func parsePostfix() throws -> AST {
            var node = try parsePrimary()
            while true {
                switch peek() {
                case .structure(let s)? where s.kind == .superscript_:
                    position += 1
                    node = .binary("^", node, try ExprParser.parse(s.slots[0]))
                case .structure(let s)? where s.kind == .postfix:
                    position += 1
                    node = .postfix(s.text, node)
                case .op("!")?:
                    position += 1
                    node = .postfix("!", node)
                case .op("%")?:
                    position += 1
                    node = .postfix("%", node)
                case .op("°")?:
                    position += 1
                    var parts: [AST] = [node]
                    while true {
                        guard case .number? = peek() else { break }
                        parts.append(try parsePrimary())
                        if !consume("°") { break }
                    }
                    node = .sexagesimal(parts)
                default:
                    return node
                }
            }
        }

        func parsePrimary() throws -> AST {
            guard let token = peek() else { throw CalcError.syntax }
            position += 1

            switch token {
            case .number(let s):
                return .number(s)
            case .variable(let name):
                return .variable(name)
            case .constant(let name):
                return .constant(name)

            case .op(let symbol):
                if symbol == "(" {
                    var depth = 1
                    var inner: [Token] = []
                    while position < tokens.count {
                        let next = tokens[position]
                        if case .op(let v) = next {
                            if v == "(" { depth += 1 }
                            if v == ")" {
                                depth -= 1
                                if depth == 0 {
                                    position += 1
                                    break
                                }
                            }
                        }
                        inner.append(next)
                        position += 1
                    }
                    let sub = Parser(inner)
                    let ast = try sub.parseExpression()
                    if !sub.isAtEnd { throw CalcError.syntax }
                    return ast
                }
                if symbol == "-" || symbol == "−" {
                    return .unary("-", try parseUnary())
                }
                throw CalcError.syntax

            case .structure(let node):
                switch node.kind {
                case .bracket:
                    return try ExprParser.parse(node.slots[0])
                case .fraction:
                    return .binary("/", try ExprParser.parse(node.slots[0]),
                                   try ExprParser.parse(node.slots[1]))
                case .mixed:
                    let fraction = AST.binary("/", try ExprParser.parse(node.slots[1]),
                                              try ExprParser.parse(node.slots[2]))
                    return .binary("+", try ExprParser.parse(node.slots[0]), fraction)
                case .radical:
                    return .call("sqrt", [try ExprParser.parse(node.slots[0])])
                case .nthRoot:
                    return .call("nroot", [try ExprParser.parse(node.slots[0]),
                                           try ExprParser.parse(node.slots[1])])
                case .absolute:
                    return .call("Abs", [try ExprParser.parse(node.slots[0])])
                case .logBase:
                    // an empty base means the common logarithm
                    if node.slots[0].isEmpty {
                        return .call("log", [try ExprParser.parse(node.slots[1])])
                    }
                    return .call("logb", [try ExprParser.parse(node.slots[0]),
                                          try ExprParser.parse(node.slots[1])])
                case .function:
                    return .call(node.text, try ExprParser.splitArguments(node.slots[0]))
                default:
                    throw CalcError.syntax
                }
            }
        }
    }
}
