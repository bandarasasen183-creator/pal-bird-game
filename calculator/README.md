# fx-8200 AU workalike

A scientific calculator that behaves like the Casio fx-8200 AU ClassWiz —
the physical calculator, not the subscription app. It runs offline, stores
nothing off the device and costs nothing.

- `app/` — the calculator (open `app/index.html` in any browser, or install it
  to a home screen; it works offline once loaded).
- `test/engine.test.js` — engine tests: `node calculator/test/engine.test.js`
- `../ios/` — a separate, native SwiftUI iPhone app built from the same design.

## What it does

**Exact answers.** The point of a ClassWiz is that it does not immediately
throw away exactness:

| You type | It shows |
|---|---|
| `1/3 + 1/6` | `1/2` |
| `√8 + √18` | `5√2` |
| `sin 15` | `(√6 − √2)/4` |
| `1/√2` | `√2/2` |
| `2π` | `2π`, not `6.283185307` |
| `0.25` then FORMAT | `1/4` |

Press **≈** (SHIFT EXE) or **FORMAT → Decimal** for the decimal at any point.

**Natural textbook display.** Fractions stack, radicals stretch over their
contents, superscripts shrink, brackets grow. The cursor walks into and out of
each of those the way the hardware does — so after `1 ▭/▭ 3` the cursor is in
the denominator, and you press ▶ to leave it before typing `+`.

**Casio's precedence rules**, including the one that catches people out:
implied multiplication in front of π, e, a variable or a function binds tighter
than division, so `6÷2π` is `6÷(2π)`, while `6÷2(1+2)` is `9`.

**The six apps**, from the HOME menu:

- **Calculate** — the main calculator, with Verify (`=`, `≠`, `>`, `<`, `≥`, `≤`)
  under TOOLS, and user-defined `f(x)` and `g(x)`.
- **Statistics** — 1-variable and 2-variable with all seven regression models
  (`y=a+bx`, `y=a+bx+cx²`, `y=a+b·ln x`, `y=a·e^(bx)`, `y=a·b^x`, `y=a·x^b`,
  `y=a+b/x`), optional frequency column, and the full results list: `n`, `Σx`,
  `Σx²`, `x̄`, `σx`, `sx`, `minX`, `Q1`, `Med`, `Q3`, `maxX`, plus the
  two-variable and regression figures.
- **Distribution** — Binomial PD/CD, Poisson PD/CD, Normal PD/CD and Inverse
  Normal.
- **Table** — `f(x)` alone or `f(x)` and `g(x)`, with Start / End / Step.
- **Complex** — `a+bi` or `r∠θ`, with `Conjg`, `Arg`, `ReP`, `ImP`.
- **Vector** — VctA–VctD in 2 or 3 dimensions, dot product, cross product,
  angle between, unit vector, magnitude.

**Settings** (SETTINGS key) — Input/Output (MathI/MathO, MathI/DecimalO,
LineI/LineO, LineI/DecimalO), Angle Unit, Number Format (Fix, Sci, Norm 1/2),
Engineer Symbol, Fraction Result, Complex Result, Digit Separator, contrast,
and reset. Everything persists between sessions.

**Keyboard shortcuts** on a computer: digits, `+ - * /`, `Enter`, `Backspace`,
`Esc`, arrows, `(` `)`, `^`, and `q` √, `f` fraction, `a` Ans, `x` x,
`s`/`c`/`t` sin/cos/tan, `v` VARIABLE, `g` CATALOG, `o` TOOLS, `m` FORMAT,
`Tab` SHIFT.

## Known differences from the hardware

- **QR codes** (SHIFT `x`) do nothing useful — they exist on the real
  calculator to hand a calculation to Casio's online viewer, which needs the
  internet. The app says so instead of pretending.
- **Distribution list mode** is not implemented; parameters are entered one at
  a time (the Variable mode). The list mode would show a column of results for
  a column of x values.
- Auto power off, battery and contrast exist as settings but the first two do
  nothing here.
- Exact-form display limits are approximations of Casio's, which are governed
  by the physical display width. Where this calculator falls back to a decimal,
  so would the hardware, but the exact boundary may differ by a digit.

## How it is put together

```
app/js/exact.js     exact values: sums of (n/d)·√r·π^p
app/js/scalar.js    real and complex numbers on top of that, plus the functions
app/js/expr.js      the editable document model (fractions, radicals, powers)
app/js/parser.js    node list → syntax tree, with Casio's precedence table
app/js/evaluate.js  tree → value
app/js/format.js    value → what the display shows
app/js/render.js    node list → DOM, typeset
app/js/ui.js        state, screen stack, status line, generic menus
app/js/apps.js      the six apps, statistics and distribution maths
app/js/menus.js     SETTINGS, CATALOG, TOOLS, VARIABLE, FUNCTION, FORMAT
app/js/keypad.js    the keys and the shared editing routine
```
