//
//  FX8200App.swift
//
//  A scientific calculator for iPhone that works like the Casio fx-8200 AU
//  ClassWiz: exact fractions and surds, the natural textbook display, and the
//  six apps from the HOME menu.
//
//  Everything runs on the device. There is no network code in this app at all.
//

import SwiftUI

@main
struct FX8200App: App {
    var body: some Scene {
        WindowGroup {
            // The status bar and the home indicator stay visible on purpose.
            // Hiding them looks tidier, but if the app ever stops responding
            // there is then no visible way out of it, and the phone appears
            // broken rather than the app. Never worth it.
            DeviceView()
                .preferredColorScheme(.dark)
                .ignoresSafeArea(.keyboard)
        }
    }
}
