# fx-8200 AU — iPhone app

A native SwiftUI scientific calculator that works like the Casio fx-8200 AU
ClassWiz. No account, no subscription, and no network code anywhere in it.

## Build and run

You need a Mac with Xcode 15 or newer.

1. Open `ios/FX8200.xcodeproj`.
2. Select the **FX8200** target → **Signing & Capabilities**:
   - set **Team** to your Apple ID (add one under Xcode → Settings → Accounts;
     a free Apple ID is enough);
   - change **Bundle Identifier** from `com.yourname.fx8200` to something
     unique to you, e.g. `com.jsmith.fx8200` — Xcode will not sign until it is.
3. Choose your iPhone (or a simulator) and press **⌘R**.

On a free Apple ID the app stays installed for 7 days and then needs another
run from Xcode. A paid Apple Developer account extends that to a year. The
simulator needs neither.

First run on a real phone: iOS will ask you to trust the certificate under
**Settings → General → VPN & Device Management**.

## Check it is behaving

The engine ships with its own test suite, so you can verify a build on the
device itself: **SETTINGS → About → Self Test**. It runs about sixty checks —
exact surds, the trigonometry table, Casio's precedence rules, number
formatting, the distributions — and shows `60/60 passed` or the first few
failures.

Please run that once after the first successful build. It was written without
access to a Swift compiler (see below), so it is the fastest way to confirm
everything landed correctly.

## How it is put together

```
FX8200App.swift          app entry point: full screen, portrait, dark

Engine/Exact.swift       exact values as sums of (n/d)·√r·π^p
Engine/Scalar.swift      real and complex numbers on top of that, and the
                         function library, including the exact trig table
Engine/Expr.swift        the editable document model and its cursor
Engine/Parser.swift      node list → syntax tree, with Casio's precedence
Engine/Evaluator.swift   tree → value
Engine/Formatter.swift   value → what the display shows
Engine/Statistics.swift  summary figures, quartiles, seven regression models
Engine/Distributions.swift  binomial, Poisson, normal, inverse normal
Engine/SelfTest.swift    the on-device test suite

UI/MathView.swift        the natural textbook display, drawn in SwiftUI
UI/Keys.swift            what is printed on each key and what it inserts
UI/DeviceView.swift      the physical calculator: body, display, keyboard

App/Machine.swift        state, screen stack, persistence
App/Screens.swift        SETTINGS, CATALOG, TOOLS, VARIABLE, FUNCTION, FORMAT
App/Apps.swift           the six apps behind the HOME menu
```

Everything is drawn with SwiftUI. `MathView` is recursive: fractions stack,
radicals and brackets stretch as overlays over their contents, superscripts
shrink and ride high on a custom `mathAxis` alignment guide. Key presses fire
on touch-down through a zero-distance drag gesture, with a Taptic tap under
each one, so it feels like a keypad rather than a set of buttons.

State persists in `UserDefaults` between launches: settings, variables,
vectors, the `f(x)` and `g(x)` definitions, statistics data and the table
range.

## One thing to know about how this was written

This app was written in an environment with **no macOS and no Swift toolchain**,
so the Swift has never been through a compiler. The algorithms are ports of an
implementation that *is* tested — the JavaScript engine under
`../calculator`, which passes 68 tests — and the code was written
conservatively to keep the surface for compile errors small: no clever
generics, small view bodies, overflow-checked integer arithmetic throughout the
exact engine.

Even so, expect the possibility of a few compile errors on the first build.
They will be ordinary ones — a wrong argument label, a missing import — and
Xcode will point straight at them. If you would rather not deal with any, the
browser version in `../calculator/app` is fully tested and installs to the home
screen as a web app.

## Known differences from the hardware

- **QR codes** (SHIFT `x`) do nothing useful. On the real calculator they hand
  a calculation to Casio's online viewer, which needs the internet; the app
  says so rather than pretending.
- **Distribution list mode** is not implemented — parameters are entered one at
  a time (the Variable mode).
- Auto power off and battery indicators do not exist here.
- Exact-form display limits approximate Casio's, which are governed by the
  physical display width. Where this falls back to a decimal so would the
  hardware, but the exact boundary may differ by a digit.
