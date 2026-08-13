//
//  FX8200App.swift
//  A scientific calculator for iPhone that behaves like the Casio fx-8200 AU.
//
//  The calculator engine (exact fractions and surds, the natural textbook
//  display, and the six apps) lives in the bundled `app` folder and runs
//  inside a full screen WKWebView with no browser chrome. Everything is local:
//  the app makes no network requests and works in aeroplane mode.
//

import SwiftUI

@main
struct FX8200App: App {
    var body: some Scene {
        WindowGroup {
            CalculatorView()
                .ignoresSafeArea()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(.dark)
        }
    }
}
