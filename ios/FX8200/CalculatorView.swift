//
//  CalculatorView.swift
//
//  Hosts the calculator. The keypad, the dot matrix display and the maths
//  engine are drawn by the bundled front end; this layer gives it a native
//  home: no browser furniture, no scrolling or zooming, and real haptics
//  under every key press.
//

import SwiftUI
import WebKit
import UIKit

struct CalculatorView: UIViewRepresentable {

    /// Matches the page background so there is no flash while loading.
    private static let shell = UIColor(red: 0.051, green: 0.051, blue: 0.059, alpha: 1)

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "haptic")

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.suppressesIncrementalRendering = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = Self.shell
        web.scrollView.backgroundColor = Self.shell
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        web.navigationDelegate = context.coordinator

        #if DEBUG
        if #available(iOS 16.4, *) { web.isInspectable = true }
        #endif

        load(into: web)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) { }

    private func load(into web: WKWebView) {
        guard let folder = Bundle.main.url(forResource: "app", withExtension: nil),
              FileManager.default.fileExists(atPath: folder.appendingPathComponent("index.html").path)
        else {
            web.loadHTMLString(Self.missingBundleMessage, baseURL: nil)
            return
        }
        let index = folder.appendingPathComponent("index.html")
        web.loadFileURL(index, allowingReadAccessTo: folder)
    }

    /// Shown only if the web resources were not copied into the bundle, which
    /// means the "app" folder reference is missing from the target.
    private static let missingBundleMessage = """
    <html><body style="background:#0d0d0f;color:#ddd;font:16px -apple-system;padding:2rem">
    <h3>Calculator files missing</h3>
    <p>The <code>app</code> folder is not in the app bundle. In Xcode, select the
    FX8200 target, open <b>Build Phases &rsaquo; Copy Bundle Resources</b> and make
    sure the blue <code>app</code> folder reference is listed.</p>
    </body></html>
    """

    // MARK: -

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

        private let light = UIImpactFeedbackGenerator(style: .light)
        private let medium = UIImpactFeedbackGenerator(style: .medium)

        override init() {
            super.init()
            light.prepare()
            medium.prepare()
        }

        func userContentController(_ controller: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == "haptic" else { return }
            let strong = (message.body as? String) == "medium"
            let generator = strong ? medium : light
            generator.impactOccurred(intensity: strong ? 0.85 : 0.6)
            generator.prepare()
        }

        /// Keep everything inside the app: nothing here should ever navigate
        /// away, and there is nothing to navigate to.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
