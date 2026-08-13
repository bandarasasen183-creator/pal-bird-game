# fx-8200 AU — iPhone app

An offline scientific calculator for iPhone that behaves like the Casio
fx-8200 AU ClassWiz. No account, no subscription, no network access.

## Build and run

You need a Mac with Xcode 15 or newer.

1. Open `ios/FX8200.xcodeproj`.
2. Select the **FX8200** target → **Signing & Capabilities**.
   - Set **Team** to your Apple ID (add one under Xcode → Settings → Accounts;
     a free Apple ID is enough).
   - Change **Bundle Identifier** from `com.yourname.fx8200` to something
     unique to you, e.g. `com.jsmith.fx8200`. Xcode will not sign until this
     is unique.
3. Pick your iPhone (or a simulator) from the device menu and press **⌘R**.

On a free Apple ID the app stays installed for 7 days, then needs a re-run
from Xcode. A paid Apple Developer account ($99/yr) extends that to a year.
For the simulator neither is needed.

First launch on a physical device: iOS will ask you to trust the developer
certificate under **Settings → General → VPN & Device Management**.

## What is in here

| File | Purpose |
|---|---|
| `FX8200/FX8200App.swift` | App entry point; full-screen, portrait, dark. |
| `FX8200/CalculatorView.swift` | Hosts the calculator and bridges key presses to the Taptic engine. |
| `FX8200/Assets.xcassets` | App icon and accent colour. |
| `../calculator/app` | The calculator itself — referenced by the project as a blue folder, copied into the app bundle at build time. |

The calculator engine and interface are the shared front end in
`../calculator/app`, running inside a full-screen `WKWebView` with no browser
furniture: no address bar, no scrolling, no zooming, no network. Key presses
trigger real haptics through a native message bridge, and everything is loaded
from the app bundle with `loadFileURL`, so it works in aeroplane mode.

Why that structure: the maths engine (exact fractions and surds, the natural
textbook display, the six apps) is already written and tested — see
`calculator/test/engine.test.js` — and this keeps one implementation rather
than two that can disagree. If you would rather have the whole thing rewritten
in pure SwiftUI, that is a bigger job but perfectly doable; say the word.

## Editing the calculator

Change anything under `calculator/app/` and rebuild — the folder reference
picks up new files automatically, no need to add them to the target. Run the
engine tests with:

```
node calculator/test/engine.test.js
```

## If the screen is blank

That means the `app` folder did not make it into the bundle. In Xcode, select
the FX8200 target → **Build Phases → Copy Bundle Resources** and confirm the
blue `app` folder is listed. The app shows a message saying exactly this
rather than failing silently.
