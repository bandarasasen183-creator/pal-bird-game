//
//  DeviceView.swift
//
//  The calculator itself: brand plate, display and keyboard. Every dimension
//  is a multiple of one unit, and the unit is chosen from the screen size, so
//  the whole device scales as one piece on any iPhone.
//

import SwiftUI
import Combine
import UIKit

struct DeviceView: View {

    @StateObject private var machine = Machine()
    @State private var cursorVisible = true

    private let blink = Timer.publish(every: 0.55, on: .main, in: .common).autoconnect()

    // the design is 22 units wide and about 46 tall
    private let designWidth: CGFloat = 22
    private let designHeight: CGFloat = 46

    var body: some View {
        GeometryReader { geometry in
            let unit = min(geometry.size.width / designWidth,
                           geometry.size.height / designHeight)
            content(unit: unit)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Color(red: 0.051, green: 0.051, blue: 0.059))
        .onReceive(blink) { _ in
            cursorVisible.toggle()
            machine.cursorVisible = cursorVisible
            machine.refresh()
        }
    }

    private func content(unit: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                brand(unit: unit)
                DisplayView(machine: machine, unit: unit)
                KeyboardView(machine: machine, unit: unit)
                    .padding(.top, unit * 0.7)
            }
            .padding(.horizontal, unit * 0.85)
            .padding(.top, unit * 0.7)
            .padding(.bottom, unit * 1.0)
            .frame(width: unit * designWidth)
            .background(
                LinearGradient(colors: [Color(red: 0.227, green: 0.227, blue: 0.255),
                                        Color(red: 0.149, green: 0.149, blue: 0.169),
                                        Color(red: 0.090, green: 0.090, blue: 0.098)],
                               startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: unit * 1.4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: unit * 1.4, style: .continuous)
                    .stroke(Color.black.opacity(0.8), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.6), radius: unit, y: unit * 0.4)
            Spacer(minLength: 0)
        }
        .onAppear { machine.displayFont = unit * 0.78 }
        .onChange(of: unit) { newValue in machine.displayFont = newValue * 0.78 }
    }

    private func brand(unit: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: unit * 0.5) {
            Text("CASIO")
                .font(.system(size: unit * 1.05, weight: .black))
                .foregroundColor(Color(white: 0.95))
            Text("fx-8200 AU")
                .font(.system(size: unit * 0.6))
                .foregroundColor(Color(white: 0.66))
            Spacer(minLength: 0)
        }
        .padding(.bottom, unit * 0.45)
        .padding(.horizontal, unit * 0.2)
    }
}

// MARK: - display

struct DisplayView: View {

    @ObservedObject var machine: Machine
    let unit: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            screen
            Text("C L A S S W I Z")
                .font(.system(size: unit * 0.42, weight: .bold))
                .foregroundColor(Color(white: 0.42))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, unit * 0.12)
        }
        .padding(.horizontal, unit * 0.4)
        .padding(.top, unit * 0.35)
        .padding(.bottom, unit * 0.15)
        .background(Color(white: 0.835))
        .clipShape(RoundedRectangle(cornerRadius: unit * 0.35))
    }

    private var screen: some View {
        VStack(alignment: .leading, spacing: 0) {
            statusLine
            if machine.isOff {
                Spacer(minLength: 0)
            } else {
                machine.top?.makeView(machine)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, unit * 0.22)
        .padding(.vertical, unit * 0.12)
        .frame(height: unit * 7.4)
        .frame(maxWidth: .infinity)
        .background(LCD.background)
        .opacity(machine.isOff ? 0.35 : 1)
        .clipped()
        .overlay(Rectangle().stroke(Color(white: 0.55), lineWidth: 1))
    }

    private var statusLine: some View {
        HStack(spacing: unit * 0.3) {
            Text(machine.top?.statusName.isEmpty == false
                 ? machine.top!.statusName
                 : (machine.base?.statusName ?? ""))
                .font(LCD.font(unit * 0.42, bold: true))
            Spacer(minLength: 0)
            ForEach(Array(machine.statusBadges.enumerated()), id: \.offset) { _, badge in
                Text(badge).font(LCD.font(unit * 0.42, bold: true))
            }
        }
        .foregroundColor(LCD.ink)
        .frame(height: unit * 0.62)
        .overlay(alignment: .bottom) {
            Rectangle().fill(LCD.ink.opacity(0.2)).frame(height: 1)
        }
        .padding(.bottom, unit * 0.08)
    }
}

// MARK: - keyboard

struct KeyboardView: View {

    @ObservedObject var machine: Machine
    let unit: CGFloat

    var body: some View {
        VStack(spacing: unit * 0.34) {
            navigationRows
            ForEach(Array(Keyboard.functionRows.enumerated()), id: \.offset) { _, row in
                keyRow(row, columns: 6)
            }
            ForEach(Array(Keyboard.numberRows.enumerated()), id: \.offset) { _, row in
                keyRow(row, columns: 5)
            }
        }
    }

    private func keyRow(_ definitions: [KeyDef], columns: Int) -> some View {
        HStack(spacing: unit * 0.3) {
            ForEach(definitions) { definition in
                KeyCell(def: definition, unit: unit, machine: machine)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var navigationRows: some View {
        VStack(spacing: unit * 0.3) {
            ForEach(1...3, id: \.self) { row in
                HStack(spacing: unit * 0.3) {
                    ForEach(1...6, id: \.self) { column in
                        if let entry = Keyboard.navigation.first(where: { $0.1 == column && $0.2 == row }) {
                            KeyCell(def: entry.0, unit: unit, machine: machine)
                                .frame(maxWidth: .infinity)
                        } else if let extra = scrollKey(column: column, row: row) {
                            KeyCell(def: extra, unit: unit, machine: machine)
                                .frame(maxWidth: .infinity)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
    }

    /// The scroll pair that sits to the right of the arrow cluster.
    private func scrollKey(column: Int, row: Int) -> KeyDef? {
        guard column == 6 else { return nil }
        if row == 1 { return KeyDef(id: .pageUp, face: .symbol("chevron.up"), dark: true, captionScale: 0.7) }
        if row == 2 { return KeyDef(id: .pageDown, face: .symbol("chevron.down"), dark: true, captionScale: 0.7) }
        return nil
    }
}

struct KeyCell: View {

    let def: KeyDef
    let unit: CGFloat
    @ObservedObject var machine: Machine

    var body: some View {
        VStack(spacing: unit * 0.06) {
            label
            KeyButton(def: def, unit: unit) {
                machine.press(def.id)
            }
        }
    }

    private var label: some View {
        Group {
            if let top = def.topLabel {
                Text(top)
                    .font(.system(size: unit * 0.36))
                    .foregroundColor(Color(white: 0.9))
            } else if let template = def.shiftTemplate {
                HStack(spacing: 0) {
                    Text("a").font(.system(size: unit * 0.36))
                    KeyGlyph(template: template, unit: unit * 0.66)
                }
                .foregroundColor(Color(red: 0.35, green: 0.65, blue: 0.96))
            } else if let shift = def.shiftLabel {
                Text(shift)
                    .font(.system(size: unit * 0.38))
                    .foregroundColor(Color(red: 0.35, green: 0.65, blue: 0.96))
            } else {
                Text(" ").font(.system(size: unit * 0.36))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(height: unit * 0.5)
    }
}

struct KeyButton: View {

    let def: KeyDef
    let unit: CGFloat
    let action: () -> Void

    @State private var pressed = false

    private var background: LinearGradient {
        if def.accent {
            return LinearGradient(colors: [Color(red: 0.23, green: 0.51, blue: 0.94),
                                           Color(red: 0.11, green: 0.37, blue: 0.82),
                                           Color(red: 0.08, green: 0.27, blue: 0.61)],
                                  startPoint: .top, endPoint: .bottom)
        }
        if def.dark {
            return LinearGradient(colors: [Color(white: 0.30), Color(white: 0.23),
                                           Color(white: 0.13)],
                                  startPoint: .top, endPoint: .bottom)
        }
        return LinearGradient(colors: [Color(white: 1.0), Color(white: 0.925),
                                       Color(white: 0.81)],
                              startPoint: .top, endPoint: .bottom)
    }

    private var foreground: Color {
        (def.dark || def.accent) ? Color(white: 0.96) : Color(white: 0.11)
    }

    var body: some View {
        ZStack {
            Circle().fill(background)
            face
                .foregroundColor(foreground)
                .padding(unit * 0.1)
        }
        .frame(maxWidth: unit * 3.3)
        .aspectRatio(1, contentMode: .fit)
        .shadow(color: .black.opacity(0.55), radius: unit * 0.05, y: unit * 0.06)
        .scaleEffect(pressed ? 0.94 : 1)
        .brightness(pressed ? -0.06 : 0)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed {
                        pressed = true
                        Haptics.tap(strong: def.id == .execute || def.id == .allClear)
                        action()
                    }
                }
                .onEnded { _ in pressed = false }
        )
    }

    @ViewBuilder
    private var face: some View {
        switch def.face {
        case .text(let value):
            Text(value)
                .font(.system(size: unit * 0.86 * def.captionScale, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: unit * 0.8 * def.captionScale, weight: .semibold))
        case .template(let template):
            KeyGlyph(template: template, unit: unit)
        }
    }
}

/// The little templates printed on the fraction, power and root keys.
struct KeyGlyph: View {
    let template: KeyFace.Template
    let unit: CGFloat

    private var box: some View {
        Rectangle()
            .stroke(lineWidth: max(1, unit * 0.05))
            .frame(width: unit * 0.42, height: unit * 0.42)
    }

    var body: some View {
        switch template {
        case .fraction:
            VStack(spacing: unit * 0.05) {
                box
                Rectangle().frame(width: unit * 0.62, height: max(1, unit * 0.06))
                box
            }
        case .radical:
            HStack(spacing: 0) {
                Text("√").font(.system(size: unit * 0.9))
                box.overlay(alignment: .top) {
                    Rectangle().frame(height: max(1, unit * 0.05))
                }
            }
        case .power:
            HStack(alignment: .top, spacing: unit * 0.03) {
                box.padding(.top, unit * 0.2)
                box.scaleEffect(0.72)
            }
        case .squared:
            HStack(alignment: .top, spacing: unit * 0.03) {
                box.padding(.top, unit * 0.18)
                Text("2").font(.system(size: unit * 0.55, weight: .semibold))
            }
        case .logWithBase:
            HStack(alignment: .bottom, spacing: unit * 0.03) {
                Text("log").font(.system(size: unit * 0.68, weight: .semibold))
                box.scaleEffect(0.7).padding(.bottom, unit * 0.02)
            }
        case .timesTenToThe:
            HStack(alignment: .top, spacing: unit * 0.03) {
                Text("×10").font(.system(size: unit * 0.6, weight: .semibold))
                    .padding(.top, unit * 0.15)
                box.scaleEffect(0.66)
            }
        }
    }
}

// MARK: - haptics

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)

    static func prepare() {
        light.prepare()
        medium.prepare()
    }

    static func tap(strong: Bool) {
        let generator = strong ? medium : light
        generator.impactOccurred(intensity: strong ? 0.85 : 0.6)
        generator.prepare()
    }
}
