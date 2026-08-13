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
            DeviceView()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(.dark)
                .ignoresSafeArea(.keyboard)
        }
    }
}
