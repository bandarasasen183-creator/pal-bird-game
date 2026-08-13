/*
 * exact.js — exact-value arithmetic for the fx-8200 AU emulator.
 *
 * A ClassWiz does not just push floats around: 1/3 stays 1/3, sqrt(8) becomes
 * 2*sqrt(2), sin(60 deg) becomes sqrt(3)/2 and 2*pi stays 2*pi until you press
 * the approximate key. This module implements the value type that makes that
 * possible.
 *
 * An "exact" value is a sum of terms, each of the form
 *
 *     (n / d) * sqrt(r) * pi^p          n,d,r,p integers, d > 0, r square free
 *
 * Everything that cannot be represented that way falls back to a plain double,
 * exactly like the hardware falls back to a decimal display.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});

  /* ------------------------------------------------------------------ *
   * integer helpers
   * ------------------------------------------------------------------ */

  var LIM = 1e12;      // largest integer we keep inside an exact term
  var RADLIM = 1e7;    // largest radicand we are willing to factorise

  function gcd(a, b) {
    a = Math.abs(a); b = Math.abs(b);
    while (b) { var t = a % b; a = b; b = t; }
    return a;
  }

  function isInt(x) {
    return typeof x === 'number' && isFinite(x) && Math.floor(x) === x &&
      Math.abs(x) <= 9e15;
  }

  /* ------------------------------------------------------------------ *
   * terms
   * ------------------------------------------------------------------ */

  var ZERO_TERM = { n: 0, d: 1, r: 1, p: 0 };

  /** Build a normalised term, or null when it escapes our representable range. */
  function term(n, d, r, p) {
    if (!isInt(n) || !isInt(d) || !isInt(r) || !isInt(p)) return null;
    if (d === 0 || r < 0) return null;
    if (n === 0 || r === 0) return ZERO_TERM;
    if (d < 0) { n = -n; d = -d; }

    if (r > 1) {
      if (r > RADLIM) return null;
      var f = 2;
      while (f * f <= r) {
        var sq = f * f;
        while (r % sq === 0) {
          r /= sq;
          n *= f;
          if (Math.abs(n) > LIM) return null;
        }
        f += (f === 2) ? 1 : 2;
      }
    }

    var g = gcd(n, d);
    if (g > 1) { n /= g; d /= g; }
    if (Math.abs(n) > LIM || d > LIM) return null;
    return { n: n, d: d, r: r, p: p };
  }

  function termValue(t) {
    var v = t.n / t.d;
    if (t.r !== 1) v *= Math.sqrt(t.r);
    if (t.p) v *= Math.pow(Math.PI, t.p);
    return v;
  }

  function sameKind(a, b) { return a.r === b.r && a.p === b.p; }

  /* ------------------------------------------------------------------ *
   * exact sums  (an Exact is a non-empty array of terms)
   * ------------------------------------------------------------------ */

  /** Collapse like terms and drop zeros. */
  function tidy(terms) {
    if (!terms) return null;
    var out = [];
    for (var i = 0; i < terms.length; i++) {
      var t = terms[i];
      if (!t) return null;
      if (t.n === 0) continue;
      var merged = false;
      for (var j = 0; j < out.length; j++) {
        if (sameKind(out[j], t)) {
          var a = out[j];
          var nn = a.n * t.d + t.n * a.d;
          var dd = a.d * t.d;
          if (!isInt(nn) || !isInt(dd) || Math.abs(nn) > LIM * 10 || dd > LIM * 10) return null;
          var m = term(nn, dd, a.r, a.p);
          if (!m) return null;
          if (m.n === 0) out.splice(j, 1); else out[j] = m;
          merged = true;
          break;
        }
      }
      if (!merged) out.push(t);
    }
    if (!out.length) return [ZERO_TERM];
    if (out.length > 4) return null;   // beyond anything the hardware shows
    // Display order follows the hardware: positive terms first, then plain
    // rationals before surds, so sin(15) reads (sqrt6 - sqrt2)/4.
    out.sort(function (a, b) {
      var sa = a.n < 0 ? 1 : 0, sb = b.n < 0 ? 1 : 0;
      if (sa !== sb) return sa - sb;
      if (a.p !== b.p) return a.p - b.p;
      return a.r - b.r;
    });
    return out;
  }

  var Ex = {};

  Ex.zero = function () { return [ZERO_TERM]; };
  Ex.one = function () { return [{ n: 1, d: 1, r: 1, p: 0 }]; };

  Ex.int = function (k) {
    var t = term(k, 1, 1, 0);
    return t ? [t] : null;
  };

  Ex.rat = function (n, d) {
    var t = term(n, d, 1, 0);
    return t ? [t] : null;
  };

  Ex.pi = function (p) {
    var t = term(1, 1, 1, p === undefined ? 1 : p);
    return t ? [t] : null;
  };

  Ex.surd = function (r) {
    var t = term(1, 1, r, 0);
    return t ? [t] : null;
  };

  Ex.isZero = function (a) { return !!a && a.length === 1 && a[0].n === 0; };

  Ex.isRational = function (a) {
    return !!a && a.length === 1 && a[0].r === 1 && a[0].p === 0;
  };

  Ex.isInteger = function (a) {
    return Ex.isRational(a) && a[0].d === 1;
  };

  Ex.value = function (a) {
    if (!a) return NaN;
    var s = 0;
    for (var i = 0; i < a.length; i++) s += termValue(a[i]);
    return s;
  };

  Ex.neg = function (a) {
    if (!a) return null;
    return a.map(function (t) { return { n: -t.n, d: t.d, r: t.r, p: t.p }; });
  };

  Ex.add = function (a, b) {
    if (!a || !b) return null;
    return tidy(a.concat(b));
  };

  Ex.sub = function (a, b) {
    if (!a || !b) return null;
    return tidy(a.concat(Ex.neg(b)));
  };

  Ex.mul = function (a, b) {
    if (!a || !b) return null;
    var out = [];
    for (var i = 0; i < a.length; i++) {
      for (var j = 0; j < b.length; j++) {
        var x = a[i], y = b[j];
        var n = x.n * y.n, d = x.d * y.d, r = x.r * y.r, p = x.p + y.p;
        if (!isInt(n) || !isInt(d) || r > RADLIM) return null;
        var t = term(n, d, r, p);
        if (!t) return null;
        out.push(t);
      }
    }
    return tidy(out);
  };

  /** Reciprocal of a single term:  1 / ((n/d) sqrt(r) pi^p). */
  function invTerm(t) {
    if (t.n === 0) return null;
    // 1/sqrt(r) = sqrt(r)/r
    return term(t.d, t.n * t.r, t.r, -t.p);
  }

  Ex.div = function (a, b) {
    if (!a || !b) return null;
    if (Ex.isZero(b)) return null;

    if (b.length === 1) {
      var inv = invTerm(b[0]);
      if (!inv) return null;
      return Ex.mul(a, [inv]);
    }

    // Two-term denominator: rationalise with the conjugate, provided no pi is
    // involved (pi^2 would not cancel to something rational).
    if (b.length === 2 && b[0].p === 0 && b[1].p === 0) {
      var conj = [b[0], { n: -b[1].n, d: b[1].d, r: b[1].r, p: b[1].p }];
      var num = Ex.mul(a, conj);
      var den = Ex.mul(b, conj);
      if (!num || !den || den.length !== 1) return null;
      var inv2 = invTerm(den[0]);
      if (!inv2) return null;
      return Ex.mul(num, [inv2]);
    }
    return null;
  };

  Ex.powInt = function (a, k) {
    if (!a) return null;
    if (!isInt(k) || Math.abs(k) > 40) return null;
    if (k === 0) return Ex.isZero(a) ? null : Ex.one();
    var neg = k < 0;
    k = Math.abs(k);
    var acc = Ex.one();
    for (var i = 0; i < k; i++) {
      acc = Ex.mul(acc, a);
      if (!acc) return null;
    }
    return neg ? Ex.div(Ex.one(), acc) : acc;
  };

  /** Exact square root, when there is one. */
  Ex.sqrt = function (a) {
    if (!a || a.length !== 1) return null;
    var t = a[0];
    if (t.n < 0) return null;
    if (t.n === 0) return Ex.zero();
    if (t.r !== 1) return null;             // sqrt of a surd is not representable
    if (t.p % 2 !== 0) return null;         // sqrt(pi) is not representable
    // sqrt(n/d) = sqrt(n*d)/d
    var nd = t.n * t.d;
    if (!isInt(nd) || nd > RADLIM) return null;
    return tidy([term(1, t.d, nd, t.p / 2)]);
  };

  /** Exact n-th root for small integer n, only when the result is exact. */
  Ex.root = function (a, n) {
    if (!a || !isInt(n) || n < 2) return null;
    if (n === 2) return Ex.sqrt(a);
    if (a.length !== 1) return null;
    var t = a[0];
    if (t.r !== 1 || t.p !== 0) return null;
    var sn = Math.round(Math.sign(t.n) * Math.pow(Math.abs(t.n), 1 / n));
    var sd = Math.round(Math.pow(t.d, 1 / n));
    if (Math.pow(sn, n) !== t.n || Math.pow(sd, n) !== t.d) return null;
    return Ex.rat(sn, sd);
  };

  Ex.equals = function (a, b) {
    if (!a || !b) return false;
    var diff = Ex.sub(a, b);
    return !!diff && Ex.isZero(diff);
  };

  Ex.cmp = function (a, b) {
    var d = Ex.sub(a, b);
    if (d) {
      if (Ex.isZero(d)) return 0;
      return Ex.value(d) < 0 ? -1 : 1;
    }
    var x = Ex.value(a), y = Ex.value(b);
    return x === y ? 0 : (x < y ? -1 : 1);
  };

  /** Rational value as [numerator, denominator], or null. */
  Ex.asFraction = function (a) {
    if (!Ex.isRational(a)) return null;
    return [a[0].n, a[0].d];
  };

  /** Turn a double into an exact rational when it plainly is one. */
  Ex.fromNumber = function (v) {
    if (!isFinite(v)) return null;
    if (isInt(v) && Math.abs(v) <= LIM) return Ex.int(v);
    return null;
  };

  /**
   * Best rational approximation with a bounded denominator (continued
   * fractions) — this is what FORMAT uses to turn 0.75 back into 3/4.
   */
  Ex.rationalise = function (v, maxDen) {
    maxDen = maxDen || 1000000;
    if (!isFinite(v)) return null;
    var sign = v < 0 ? -1 : 1;
    var x = Math.abs(v);
    if (x > 1e10) return null;
    var h1 = 1, h0 = 0, k1 = 0, k0 = 1, b = x;
    for (var i = 0; i < 40; i++) {
      var a = Math.floor(b);
      var h2 = a * h1 + h0, k2 = a * k1 + k0;
      if (k2 > maxDen) break;
      h0 = h1; h1 = h2; k0 = k1; k1 = k2;
      var approx = h1 / k1;
      if (Math.abs(approx - x) < 1e-13 * Math.max(1, x)) {
        return Ex.rat(sign * h1, k1);
      }
      var frac = b - a;
      if (frac < 1e-13) break;
      b = 1 / frac;
    }
    return null;
  };

  CW.Ex = Ex;
  CW.exactInternals = { term: term, tidy: tidy, gcd: gcd, isInt: isInt };

})(typeof self !== 'undefined' ? self : globalThis);
