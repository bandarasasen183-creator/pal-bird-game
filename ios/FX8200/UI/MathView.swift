//
//  MathView.swift
//
//  Draws a node list on the display. Fractions stack, radicals stretch over
//  whatever is under them, superscripts shrink and ride high, and brackets
//  grow with their contents.
//

import SwiftUI

// The line everything hangs from. Plain glyphs sit centred on it; a
// superscript puts its lower edge on it so it rides high.
extension VerticalAlignment {
    private enum MathAxisID: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[VerticalAlignment.center]
        }
    }
    static let mathAxis = VerticalAlignment(MathAxisID.self)
}

struct MathStyle {
    var fontSize: CGFloat
    var cursorVisible: Bool = true
    var ink: Color = Color(red: 0.08, green: 0.10, blue: 0.08)

    func scaled(_ factor: CGFloat) -> MathStyle {
        var copy = self
        copy.fontSize = fontSize * factor
        return copy
    }

    var font: Font {
        .system(size: fontSize, weight: .regular, design: .monospaced)
    }

    var lineWeight: CGFloat { max(1, fontSize * 0.055) }
}

// MARK: - stretching shapes

struct RadicalShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.62))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.30, y: rect.minY + h * 0.62))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.58, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.95, y: rect.minY))
        return path
    }
}

struct BracketShape: Shape {
    let opening: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = rect.width * 0.25
        if opening {
            path.move(to: CGPoint(x: rect.maxX - inset, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - inset, y: rect.maxY),
                              control: CGPoint(x: rect.minX, y: rect.midY))
        } else {
            path.move(to: CGPoint(x: rect.minX + inset, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.minX + inset, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.midY))
        }
        return path
    }
}

// MARK: - the view

struct MathView: View {

    let list: NodeList
    var cursor: Cursor?
    var style: MathStyle
    var showsPlaceholder: Bool = true

    private struct Element: Identifiable {
        let id: Int
        let node: Node?         // nil marks the cursor position
    }

    private func cursorSits(at position: Int) -> Bool {
        guard let cursor = cursor else { return false }
        return cursor.list === list && cursor.index == position
    }

    private var elements: [Element] {
        var out: [Element] = []
        var id = 0
        for (position, node) in list.items.enumerated() {
            if cursorSits(at: position) {
                out.append(Element(id: id, node: nil))
                id += 1
            }
            out.append(Element(id: id, node: node))
            id += 1
        }
        if cursorSits(at: list.count) {
            out.append(Element(id: id, node: nil))
        }
        return out
    }

    var body: some View {
        HStack(alignment: .mathAxis, spacing: 0) {
            ForEach(elements) { element in
                if let node = element.node {
                    view(for: node)
                } else {
                    cursorBar
                }
            }
            if list.isEmpty && showsPlaceholder {
                placeholderBox
            }
        }
    }

    private var cursorBar: some View {
        Rectangle()
            .fill(style.ink)
            .frame(width: max(1, style.fontSize * 0.07))
            .frame(minHeight: style.fontSize * 1.05)
            .opacity(style.cursorVisible ? 1 : 0)
    }

    private var placeholderBox: some View {
        Rectangle()
            .stroke(style.ink.opacity(0.7), lineWidth: 1)
            .frame(width: style.fontSize * 0.5, height: style.fontSize * 0.75)
    }

    // MARK: nodes

    private static let glyphs: [String: String] = [
        "nCr": "C", "nPr": "P", "*": "×", "/": "÷", "-": "−"
    ]

    private func text(_ s: String) -> String {
        MathView.glyphs[s] ?? s
    }

    @ViewBuilder
    private func view(for node: Node) -> some View {
        switch node.kind {

        case .character:
            Text(text(node.text))
                .font(style.font)
                .foregroundColor(style.ink)
                .fixedSize()

        case .postfix:
            Text(node.text == "⁻¹" ? "−1" : node.text)
                .font(style.scaled(0.72).font)
                .foregroundColor(style.ink)
                .fixedSize()
                .alignmentGuide(.mathAxis) { $0[.bottom] * 0.9 }

        case .fraction:
            fractionView(node.slots[0], node.slots[1], scale: 1)

        case .mixed:
            HStack(alignment: .mathAxis, spacing: 0) {
                child(node.slots[0])
                fractionView(node.slots[1], node.slots[2], scale: 0.88)
            }

        case .radical:
            radicalView(node.slots[0], index: nil)

        case .nthRoot:
            radicalView(node.slots[1], index: node.slots[0])

        case .superscript_:
            child(node.slots[0], style: style.scaled(0.7))
                .alignmentGuide(.mathAxis) { $0[.bottom] * 0.9 }

        case .bracket:
            bracketed(node.slots[0], name: nil)

        case .absolute:
            child(node.slots[0])
                .padding(.horizontal, style.fontSize * 0.18)
                .overlay(alignment: .leading) {
                    Rectangle().fill(style.ink).frame(width: style.lineWeight)
                }
                .overlay(alignment: .trailing) {
                    Rectangle().fill(style.ink).frame(width: style.lineWeight)
                }

        case .function:
            bracketed(node.slots[0], name: MathView.functionLabel(node.text))

        case .logBase:
            HStack(alignment: .mathAxis, spacing: 0) {
                Text("log")
                    .font(style.font)
                    .foregroundColor(style.ink)
                    .fixedSize()
                child(node.slots[0], style: style.scaled(0.7))
                    .alignmentGuide(.mathAxis) { $0.height * 0.15 }
                bracketed(node.slots[1], name: nil)
            }
        }
    }

    private func child(_ slot: NodeList, style childStyle: MathStyle? = nil) -> some View {
        MathView(list: slot, cursor: cursor, style: childStyle ?? style)
    }

    private func fractionView(_ numerator: NodeList, _ denominator: NodeList,
                              scale: CGFloat) -> some View {
        let inner = scale == 1 ? style : style.scaled(scale)
        return VStack(spacing: 0) {
            MathView(list: numerator, cursor: cursor, style: inner)
                .padding(.horizontal, inner.fontSize * 0.12)
                .padding(.bottom, inner.fontSize * 0.04)
            Rectangle()
                .fill(inner.ink)
                .frame(height: inner.lineWeight)
            MathView(list: denominator, cursor: cursor, style: inner)
                .padding(.horizontal, inner.fontSize * 0.12)
                .padding(.top, inner.fontSize * 0.04)
        }
        .fixedSize()
        .padding(.horizontal, inner.fontSize * 0.08)
    }

    // The radical and the brackets are drawn as overlays rather than as
    // siblings: an overlay is handed the exact frame of the thing it covers,
    // so it stretches to the contents without any height negotiation.

    private func radicalView(_ body: NodeList, index: NodeList?) -> some View {
        let hookWidth = style.fontSize * 0.44
        return HStack(alignment: .bottom, spacing: 0) {
            if let index = index {
                MathView(list: index, cursor: cursor, style: style.scaled(0.62))
                    .padding(.trailing, -style.fontSize * 0.16)
                    .padding(.bottom, style.fontSize * 0.38)
            }
            MathView(list: body, cursor: cursor, style: style)
                .padding(.leading, hookWidth)
                .padding(.trailing, style.fontSize * 0.1)
                .padding(.top, style.fontSize * 0.16)
                .overlay(alignment: .leading) {
                    RadicalShape()
                        .stroke(style.ink, style: StrokeStyle(lineWidth: style.lineWeight,
                                                              lineCap: .round,
                                                              lineJoin: .round))
                        .frame(width: hookWidth)
                }
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(style.ink)
                        .frame(height: style.lineWeight)
                        .padding(.leading, hookWidth * 0.92)
                }
        }
    }

    private func bracketed(_ body: NodeList, name: String?) -> some View {
        let width = style.fontSize * 0.32
        return HStack(alignment: .mathAxis, spacing: 0) {
            if let name = name {
                Text(name)
                    .font(style.font)
                    .foregroundColor(style.ink)
                    .fixedSize()
            }
            MathView(list: body, cursor: cursor, style: style)
                .padding(.horizontal, width + style.fontSize * 0.04)
                .overlay(alignment: .leading) {
                    BracketShape(opening: true)
                        .stroke(style.ink, lineWidth: style.lineWeight)
                        .frame(width: width)
                }
                .overlay(alignment: .trailing) {
                    BracketShape(opening: false)
                        .stroke(style.ink, lineWidth: style.lineWeight)
                        .frame(width: width)
                }
        }
    }

    static func functionLabel(_ name: String) -> String {
        switch name {
        case "e^": return "e^"
        case "10^": return "10^"
        case "RanInt": return "RanInt#"
        case "DotP": return "DotProduct"
        case "UnitV": return "UnitVector"
        default: return name
        }
    }
}
