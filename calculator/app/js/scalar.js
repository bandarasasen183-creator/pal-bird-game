/*
 * scalar.js — the number type the calculator actually computes with.
 *
 * A scalar carries two components (real, imaginary); each component holds an
 * optional exact form plus the double it evaluates to. Every operation keeps
 * the exact form when it can and silently drops to the double when it cannot,
 * which is precisely how the hardware behaves.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var Ex = CW.Ex;

  /* ------------------------------------------------------------------ *
   * errors
   * ------------------------------------------------------------------ */

  function CalcError(msg, detail) {
    this.name = 'CalcError';
    this.msg = msg;
    this.detail = detail || '';
    this.message = msg;
  }
  CalcError.prototype = Object.create(Error.prototype);

  function err(msg) { throw new CalcError(msg); }

  var MATH_ERR = 'Math ERROR';
  var SYNTAX_ERR = 'Syntax ERROR';
  var ARG_ERR = 'Argument ERROR';
  var RANGE_ERR = 'Range ERROR';
  var DIM_ERR = 'Dimension ERROR';
  var STACK_ERR = 'Stack ERROR';

  /* ------------------------------------------------------------------ *
   * components and scalars
   * ------------------------------------------------------------------ */

  function P(v, ex) {
    return { v: v, ex: ex === undefined ? null : ex };
  }

  function pnum(v) {
    if (!isFinite(v)) return P(v, null);
    return P(v, Ex.fromNumber(v));
  }

  var PZERO = function () { return P(0, Ex.zero()); };

  function pIsZero(p) { return p.v === 0 && (!p.ex || Ex.isZero(p.ex)); }

  function S(re, im) { return { re: re, im: im || PZERO() }; }

  function num(v) { return S(pnum(v)); }
  function exact(ex) { return S(P(Ex.value(ex), ex)); }
  function isReal(s) { return pIsZero(s.im); }
  function reOf(s) { return s.re.v; }

  function requireReal(s) { if (!isReal(s)) err(MATH_ERR); return s; }

  /* component arithmetic ------------------------------------------------ */

  function padd(a, b) {
    var ex = (a.ex && b.ex) ? Ex.add(a.ex, b.ex) : null;
    return finishP(a.v + b.v, ex);
  }
  function psub(a, b) {
    var ex = (a.ex && b.ex) ? Ex.sub(a.ex, b.ex) : null;
    return finishP(a.v - b.v, ex);
  }
  function pmul(a, b) {
    var ex = (a.ex && b.ex) ? Ex.mul(a.ex, b.ex) : null;
    return finishP(a.v * b.v, ex);
  }
  function pdiv(a, b) {
    if (b.v === 0 && (!b.ex || Ex.isZero(b.ex))) err(MATH_ERR);
    var ex = (a.ex && b.ex) ? Ex.div(a.ex, b.ex) : null;
    return finishP(a.v / b.v, ex);
  }
  function pneg(a) { return P(-a.v, a.ex ? Ex.neg(a.ex) : null); }

  /** Keep the exact form only while it agrees with the double. */
  function finishP(v, ex) {
    if (ex) {
      var ev = Ex.value(ex);
      if (!isFinite(ev)) ex = null;
      else if (isFinite(v) && Math.abs(ev - v) > 1e-9 * Math.max(1, Math.abs(v))) ex = null;
      else v = ev;
    }
    return P(v, ex);
  }

  /* scalar arithmetic --------------------------------------------------- */

  function add(a, b) { return S(padd(a.re, b.re), padd(a.im, b.im)); }
  function sub(a, b) { return S(psub(a.re, b.re), psub(a.im, b.im)); }
  function neg(a) { return S(pneg(a.re), pneg(a.im)); }

  function mul(a, b) {
    if (isReal(a) && isReal(b)) return S(pmul(a.re, b.re));
    return S(
      psub(pmul(a.re, b.re), pmul(a.im, b.im)),
      padd(pmul(a.re, b.im), pmul(a.im, b.re))
    );
  }

  function div(a, b) {
    if (isReal(b)) {
      if (pIsZero(b.re)) err(MATH_ERR);
      return S(pdiv(a.re, b.re), pdiv(a.im, b.re));
    }
    var den = padd(pmul(b.re, b.re), pmul(b.im, b.im));
    if (pIsZero(den)) err(MATH_ERR);
    return S(
      pdiv(padd(pmul(a.re, b.re), pmul(a.im, b.im)), den),
      pdiv(psub(pmul(a.im, b.re), pmul(a.re, b.im)), den)
    );
  }

  /* ------------------------------------------------------------------ *
   * angle handling
   * ------------------------------------------------------------------ */

  // unit: 'D' | 'R' | 'G'
  function toRadians(s, unit) {
    var v = reOf(s);
    if (unit === 'D') return v * Math.PI / 180;
    if (unit === 'G') return v * Math.PI / 200;
    return v;
  }

  function fromRadians(v, unit) {
    if (unit === 'D') return v * 180 / Math.PI;
    if (unit === 'G') return v * 200 / Math.PI;
    return v;
  }

  /** Exact angle expressed in degrees, when we can get one. */
  function exactDegrees(s, unit) {
    var ex = s.re.ex;
    if (!ex) return null;
    if (unit === 'D') return Ex.isRational(ex) ? ex : null;
    if (unit === 'G') return Ex.isRational(ex) ? Ex.mul(ex, Ex.rat(9, 10)) : null;
    // radians: only multiples of pi land on nice angles
    if (Ex.isZero(ex)) return Ex.zero();
    if (ex.length !== 1) return null;
    var t = ex[0];
    if (t.p !== 1 || t.r !== 1) return null;
    return Ex.rat(t.n * 180, t.d);
  }

  /** Turn exact degrees back into the display unit. */
  function degreesToUnit(deg, unit) {
    if (unit === 'D') return deg;
    if (unit === 'G') return Ex.mul(deg, Ex.rat(10, 9));
    var f = Ex.asFraction(deg);
    if (!f) return null;
    var g = CW.exactInternals.gcd(f[0], 180);
    return Ex.mul(Ex.rat(f[0] / g, f[1] * (180 / g)), Ex.pi(1));
  }

  /* exact trig tables, keyed by degrees in [0,360) ---------------------- */

  var SIN15 = {};
  (function () {
    var s = {
      0: Ex.zero(),
      15: Ex.div(Ex.sub(Ex.surd(6), Ex.surd(2)), Ex.int(4)),
      30: Ex.rat(1, 2),
      45: Ex.div(Ex.surd(2), Ex.int(2)),
      60: Ex.div(Ex.surd(3), Ex.int(2)),
      75: Ex.div(Ex.add(Ex.surd(6), Ex.surd(2)), Ex.int(4)),
      90: Ex.one()
    };
    for (var d = 0; d < 360; d += 15) {
      var base, sign;
      if (d <= 90) { base = d; sign = 1; }
      else if (d <= 180) { base = 180 - d; sign = 1; }
      else if (d <= 270) { base = d - 180; sign = -1; }
      else { base = 360 - d; sign = -1; }
      var val = s[base];
      SIN15[d] = sign === 1 ? val : Ex.neg(val);
    }
  })();

  function exactSinOfDegrees(deg) {
    var f = Ex.asFraction(deg);
    if (!f) return null;
    if (f[1] !== 1) return null;
    var d = ((f[0] % 360) + 360) % 360;
    if (d % 15 !== 0) return null;
    return SIN15[d];
  }

  function exactCosOfDegrees(deg) {
    return exactSinOfDegrees(Ex.sub(Ex.int(90), deg));
  }

  function exactTanOfDegrees(deg) {
    var f = Ex.asFraction(deg);
    if (!f || f[1] !== 1) return null;
    var d = ((f[0] % 180) + 180) % 180;
    if (d % 15 !== 0) return null;
    if (d === 90) return null;                       // tan 90 is an error, handled below
    var sn = exactSinOfDegrees(Ex.int(d));
    var cs = exactCosOfDegrees(Ex.int(d));
    if (!sn || !cs || Ex.isZero(cs)) return null;
    return Ex.div(sn, cs);
  }

  /* ------------------------------------------------------------------ *
   * elementary functions
   * ------------------------------------------------------------------ */

  function sin(s, unit) {
    requireReal(s);
    var deg = exactDegrees(s, unit);
    if (deg) {
      var e = exactSinOfDegrees(deg);
      if (e) return exact(e);
    }
    return num(cleanTrig(Math.sin(toRadians(s, unit))));
  }

  function cos(s, unit) {
    requireReal(s);
    var deg = exactDegrees(s, unit);
    if (deg) {
      var e = exactCosOfDegrees(deg);
      if (e) return exact(e);
    }
    return num(cleanTrig(Math.cos(toRadians(s, unit))));
  }

  function tan(s, unit) {
    requireReal(s);
    var deg = exactDegrees(s, unit);
    if (deg) {
      var f = Ex.asFraction(deg);
      if (f && f[1] === 1 && (((f[0] % 180) + 180) % 180) === 90) err(MATH_ERR);
      var e = exactTanOfDegrees(deg);
      if (e) return exact(e);
    }
    var r = toRadians(s, unit);
    var c = Math.cos(r);
    if (Math.abs(c) < 1e-14) err(MATH_ERR);
    return num(cleanTrig(Math.tan(r)));
  }

  /** Kill the 1e-17 dust that Math.sin leaves at multiples of pi. */
  function cleanTrig(v) {
    if (Math.abs(v) < 1e-13) return 0;
    var r = Math.round(v);
    if (Math.abs(v - r) < 1e-13 && Math.abs(r) <= 1) return r;
    return v;
  }

  function invTrig(fn, s, unit, lo, hi) {
    requireReal(s);
    var x = reOf(s);
    if (lo !== undefined && (x < lo || x > hi)) err(MATH_ERR);
    var rad = fn(x);
    var degv = rad * 180 / Math.PI;
    var rd = Math.round(degv);
    if (Math.abs(degv - rd) < 1e-9 && rd % 15 === 0) {
      var e = degreesToUnit(Ex.int(rd), unit);
      if (e) return exact(e);
    }
    return num(fromRadians(rad, unit));
  }

  /* ------------------------------------------------------------------ *
   * powers and roots
   * ------------------------------------------------------------------ */

  function sqrt(s) {
    if (isReal(s)) {
      var x = reOf(s);
      if (x < 0) err(MATH_ERR);
      if (s.re.ex) {
        var e = Ex.sqrt(s.re.ex);
        if (e) return exact(e);
        // sqrt of a rational: pull out the surd, e.g. sqrt(8) -> 2 sqrt(2)
        var fr = Ex.asFraction(s.re.ex);
        if (fr && fr[0] >= 0) {
          var g = Ex.div(CW.Ex.surd(fr[0] * fr[1]), Ex.int(fr[1]));
          if (g) return exact(g);
        }
      }
      return num(Math.sqrt(x));
    }
    // complex principal square root
    var m = Math.hypot(s.re.v, s.im.v);
    var re = Math.sqrt((m + s.re.v) / 2);
    var im = Math.sign(s.im.v || 1) * Math.sqrt((m - s.re.v) / 2);
    return S(pnum(re), pnum(im));
  }

  function cbrt(s) {
    requireReal(s);
    if (s.re.ex) {
      var e = Ex.root(s.re.ex, 3);
      if (e) return exact(e);
    }
    return num(Math.cbrt(reOf(s)));
  }

  function nroot(n, s) {
    requireReal(n); requireReal(s);
    var k = reOf(n);
    if (k === 0) err(MATH_ERR);
    var x = reOf(s);
    if (x < 0 && (Math.round(k) !== k || Math.abs(k % 2) !== 1)) err(MATH_ERR);
    if (s.re.ex && Math.round(k) === k) {
      var e = Ex.root(s.re.ex, k);
      if (e) return exact(e);
    }
    var sign = x < 0 ? -1 : 1;
    return num(sign * Math.pow(Math.abs(x), 1 / k));
  }

  function pow(a, b) {
    if (isReal(a) && isReal(b)) {
      var base = reOf(a), e = reOf(b);
      var eex = b.re.ex;
      if (a.re.ex && eex && Ex.isInteger(eex)) {
        var p = Ex.powInt(a.re.ex, Ex.asFraction(eex)[0]);
        if (p) return exact(p);
      }
      if (a.re.ex && eex && Ex.isRational(eex)) {
        var fr = Ex.asFraction(eex);
        if (fr[1] === 2) {
          var r = Ex.sqrt(a.re.ex);
          if (r) {
            var q = Ex.powInt(r, fr[0]);
            if (q) return exact(q);
          }
        }
      }
      if (base === 0 && e < 0) err(MATH_ERR);
      if (base < 0 && Math.round(e) !== e) err(MATH_ERR);
      var v = Math.pow(base, e);
      if (!isFinite(v)) err(MATH_ERR);
      return num(v);
    }
    // complex power via logs (integer exponents stay exact-ish through repeat)
    if (isReal(b) && Math.round(reOf(b)) === reOf(b) && Math.abs(reOf(b)) <= 20) {
      var k = reOf(b), acc = num(1), i;
      for (i = 0; i < Math.abs(k); i++) acc = mul(acc, a);
      return k < 0 ? div(num(1), acc) : acc;
    }
    err(MATH_ERR);
  }

  function square(s) { return mul(s, s); }

  function inverse(s) { return div(num(1), s); }

  function absS(s) {
    if (isReal(s)) {
      if (s.re.ex) {
        var v = Ex.value(s.re.ex);
        return exact(v < 0 ? Ex.neg(s.re.ex) : s.re.ex);
      }
      return num(Math.abs(reOf(s)));
    }
    return num(Math.hypot(s.re.v, s.im.v));
  }

  /* ------------------------------------------------------------------ *
   * logs and exponentials
   * ------------------------------------------------------------------ */

  function ln(s) {
    requireReal(s);
    var x = reOf(s);
    if (x <= 0) err(MATH_ERR);
    if (x === 1) return num(0);
    return num(Math.log(x));
  }

  function log10(s) {
    requireReal(s);
    var x = reOf(s);
    if (x <= 0) err(MATH_ERR);
    var v = Math.log10(x);
    var r = Math.round(v);
    if (Math.abs(v - r) < 1e-12 && Math.abs(Math.pow(10, r) - x) < 1e-9 * x) return num(r);
    return num(v);
  }

  function logBase(b, s) {
    requireReal(b); requireReal(s);
    var bb = reOf(b), x = reOf(s);
    if (bb <= 0 || bb === 1 || x <= 0) err(MATH_ERR);
    var v = Math.log(x) / Math.log(bb);
    var r = Math.round(v);
    if (Math.abs(v - r) < 1e-12 && Math.abs(Math.pow(bb, r) - x) < 1e-9 * Math.max(1, x)) return num(r);
    return num(v);
  }

  function expE(s) {
    requireReal(s);
    var v = Math.exp(reOf(s));
    if (!isFinite(v)) err(MATH_ERR);
    return num(v);
  }

  function exp10(s) {
    requireReal(s);
    if (s.re.ex && Ex.isInteger(s.re.ex)) {
      var k = Ex.asFraction(s.re.ex)[0];
      if (Math.abs(k) <= 12) {
        var e = k >= 0 ? Ex.int(Math.pow(10, k)) : Ex.rat(1, Math.pow(10, -k));
        if (e) return exact(e);
      }
    }
    var v = Math.pow(10, reOf(s));
    if (!isFinite(v)) err(MATH_ERR);
    return num(v);
  }

  /* ------------------------------------------------------------------ *
   * probability / integer helpers
   * ------------------------------------------------------------------ */

  function factorial(s) {
    requireReal(s);
    var n = reOf(s);
    if (Math.round(n) !== n || n < 0) err(MATH_ERR);
    if (n > 69) err(MATH_ERR);
    var acc = 1;
    for (var i = 2; i <= n; i++) acc *= i;
    return num(acc);
  }

  function nPr(a, b) {
    var n = reOf(requireReal(a)), r = reOf(requireReal(b));
    if (Math.round(n) !== n || Math.round(r) !== r || n < 0 || r < 0 || r > n) err(MATH_ERR);
    var acc = 1;
    for (var i = 0; i < r; i++) acc *= (n - i);
    if (!isFinite(acc)) err(MATH_ERR);
    return num(acc);
  }

  function nCr(a, b) {
    var n = reOf(requireReal(a)), r = reOf(requireReal(b));
    if (Math.round(n) !== n || Math.round(r) !== r || n < 0 || r < 0 || r > n) err(MATH_ERR);
    r = Math.min(r, n - r);
    var acc = 1;
    for (var i = 1; i <= r; i++) acc = acc * (n - r + i) / i;
    acc = Math.round(acc);
    if (!isFinite(acc)) err(MATH_ERR);
    return num(acc);
  }

  function gcdS(a, b) {
    var x = Math.abs(reOf(requireReal(a))), y = Math.abs(reOf(requireReal(b)));
    if (Math.round(x) !== x || Math.round(y) !== y) err(MATH_ERR);
    return num(CW.exactInternals.gcd(x, y));
  }

  function lcmS(a, b) {
    var x = Math.abs(reOf(requireReal(a))), y = Math.abs(reOf(requireReal(b)));
    if (Math.round(x) !== x || Math.round(y) !== y) err(MATH_ERR);
    var g = CW.exactInternals.gcd(x, y);
    return num(g === 0 ? 0 : x / g * y);
  }

  function intPart(s) { var x = reOf(requireReal(s)); return num(x < 0 ? Math.ceil(x) : Math.floor(x)); }
  function intgPart(s) { return num(Math.floor(reOf(requireReal(s)))); }

  /* ------------------------------------------------------------------ *
   * complex-only helpers
   * ------------------------------------------------------------------ */

  function conj(s) { return S(s.re, pneg(s.im)); }
  function realPart(s) { return S(s.re); }
  function imagPart(s) { return S(s.im); }

  function argS(s, unit) {
    var rad = Math.atan2(s.im.v, s.re.v);
    var degv = rad * 180 / Math.PI;
    var rd = Math.round(degv);
    if (Math.abs(degv - rd) < 1e-9 && rd % 15 === 0) {
      var e = degreesToUnit(Ex.int(rd), unit);
      if (e) return exact(e);
    }
    return num(fromRadians(rad, unit));
  }

  CW.CalcError = CalcError;
  CW.errors = {
    MATH: MATH_ERR, SYNTAX: SYNTAX_ERR, ARG: ARG_ERR,
    RANGE: RANGE_ERR, DIM: DIM_ERR, STACK: STACK_ERR
  };

  CW.Num = {
    P: P, pnum: pnum, S: S, num: num, exact: exact,
    isReal: isReal, reOf: reOf, requireReal: requireReal, pIsZero: pIsZero,
    add: add, sub: sub, mul: mul, div: div, neg: neg, pow: pow,
    sqrt: sqrt, cbrt: cbrt, nroot: nroot, square: square, inverse: inverse, abs: absS,
    sin: sin, cos: cos, tan: tan,
    asin: function (s, u) { return invTrig(Math.asin, s, u, -1, 1); },
    acos: function (s, u) { return invTrig(Math.acos, s, u, -1, 1); },
    atan: function (s, u) { return invTrig(Math.atan, s, u); },
    sinh: function (s) { return num(Math.sinh(reOf(requireReal(s)))); },
    cosh: function (s) { return num(Math.cosh(reOf(requireReal(s)))); },
    tanh: function (s) { return num(Math.tanh(reOf(requireReal(s)))); },
    asinh: function (s) { return num(Math.asinh(reOf(requireReal(s)))); },
    acosh: function (s) { var x = reOf(requireReal(s)); if (x < 1) err(MATH_ERR); return num(Math.acosh(x)); },
    atanh: function (s) { var x = reOf(requireReal(s)); if (x <= -1 || x >= 1) err(MATH_ERR); return num(Math.atanh(x)); },
    ln: ln, log10: log10, logBase: logBase, exp: expE, exp10: exp10,
    factorial: factorial, nPr: nPr, nCr: nCr, gcd: gcdS, lcm: lcmS,
    intPart: intPart, intgPart: intgPart,
    conj: conj, realPart: realPart, imagPart: imagPart, arg: argS,
    toRadians: toRadians, fromRadians: fromRadians,
    exactDegrees: exactDegrees, degreesToUnit: degreesToUnit,
    err: err
  };

})(typeof self !== 'undefined' ? self : globalThis);
