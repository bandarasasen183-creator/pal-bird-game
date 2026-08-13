/*
 * format.js — how results are shown.
 *
 * The calculator prefers an exact form (fraction, surd, multiple of pi) and
 * only falls back to a decimal when the exact form will not fit the display
 * rules. Number Format (Fix / Sci / Norm), the improper-vs-mixed fraction
 * setting and the digit separator all live here too.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var Ex = CW.Ex;
  var Num = CW.Num;
  var N = CW.Expr.N;

  var DEFAULTS = {
    inputOutput: 'MathMath',   // MathMath | MathDecimal | LineLine | LineDecimal
    angle: 'D',
    numberFormat: { mode: 'Norm', value: 1 },
    fraction: 'improper',      // improper | mixed
    complexFormat: 'rect',     // rect | polar
    digitSeparator: false,
    engineerSymbol: false,
    statFrequency: false,
    tableType: 'f'             // f | fg
  };

  function digitsOf(n) { return String(Math.abs(Math.round(n))).length; }

  /* ------------------------------------------------------------------ *
   * decimals
   * ------------------------------------------------------------------ */

  var ENG_SYMBOLS = [
    { e: -12, s: 'p' }, { e: -9, s: 'n' }, { e: -6, s: 'μ' }, { e: -3, s: 'm' },
    { e: 0, s: '' }, { e: 3, s: 'k' }, { e: 6, s: 'M' }, { e: 9, s: 'G' }, { e: 12, s: 'T' }
  ];

  /** Round to the calculator's 10 significant digits. */
  function round10(v) {
    if (!isFinite(v) || v === 0) return v;
    var r = Number(v.toPrecision(10));
    return r;
  }

  function stripZeros(s) {
    if (s.indexOf('.') < 0) return s;
    s = s.replace(/0+$/, '');
    if (s.charAt(s.length - 1) === '.') s = s.slice(0, -1);
    return s;
  }

  function groupDigits(s, on) {
    if (!on) return s;
    var neg = s.charAt(0) === '-' || s.charAt(0) === '−';
    if (neg) s = s.slice(1);
    var parts = s.split('.');
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    return (neg ? '−' : '') + parts.join('.');
  }

  /**
   * Decimal presentation of a double.
   * Returns {m: mantissaString, e: exponentOrNull, sym: engineeringSymbol}
   */
  function decimalParts(v, st) {
    st = st || DEFAULTS;
    var nf = st.numberFormat || DEFAULTS.numberFormat;
    if (!isFinite(v)) return { m: 'ERROR', e: null };
    if (v === 0) {
      if (nf.mode === 'Fix') return { m: (0).toFixed(nf.value), e: null };
      return { m: '0', e: null };
    }

    var sign = v < 0 ? '−' : '';
    var a = Math.abs(v);

    if (nf.mode === 'Fix') {
      var fixed = a.toFixed(nf.value);
      if (parseFloat(fixed) !== 0 && Math.abs(v) >= 1e10) return sci(v, 9, sign);
      return { m: sign + fixed, e: null };
    }

    if (nf.mode === 'Sci') {
      return sci(v, Math.max(0, nf.value - 1), sign);
    }

    // Norm 1 / Norm 2
    var lowCut = (nf.value === 2) ? 1e-9 : 1e-2;
    if (a >= 1e10 || (a < lowCut && a !== 0)) return sci(v, 9, sign, true);

    var s = round10(a);
    var out = String(s);
    if (out.indexOf('e') >= 0) return sci(v, 9, sign, true);
    // keep at most 10 significant digits
    if (out.replace(/[^0-9]/g, '').replace(/^0+/, '').length > 10) {
      out = stripZeros(Number(s.toPrecision(10)).toFixed(Math.max(0, 10 - digitsOf(s))));
    }
    return { m: sign + stripZeros(out), e: null };
  }

  function sci(v, decimals, sign, trim) {
    var a = Math.abs(v);
    var e = Math.floor(Math.log10(a));
    var m = a / Math.pow(10, e);
    if (m >= 10) { m /= 10; e++; }
    if (m < 1) { m *= 10; e--; }
    var ms = m.toFixed(Math.min(9, decimals));
    if (parseFloat(ms) >= 10) { ms = (parseFloat(ms) / 10).toFixed(Math.min(9, decimals)); e++; }
    if (trim) ms = stripZeros(ms);
    return { m: sign + ms, e: e };
  }

  function engineerParts(v, st) {
    if (v === 0) return { m: '0', e: 0 };
    var sign = v < 0 ? '−' : '';
    var a = Math.abs(v);
    var e3 = Math.floor(Math.log10(a) / 3) * 3;
    var m = a / Math.pow(10, e3);
    var ms = stripZeros(Number(m.toPrecision(10)).toString());
    return { m: sign + ms, e: e3 };
  }

  function partsToNodes(p, st) {
    var nodes = CW.Expr.fromText(groupDigits(p.m, st && st.digitSeparator));
    if (p.sym) {
      nodes = nodes.concat(CW.Expr.fromText(p.sym));
      return nodes;
    }
    if (p.e !== null && p.e !== undefined) {
      nodes = nodes.concat(CW.Expr.fromText('×10'));
      nodes.push(N.pow(CW.Expr.fromText(String(p.e).replace('-', '−'))));
    }
    return nodes;
  }

  function numberToNodes(v, st) {
    if (st && st.engineerSymbol) {
      var ep = engineerParts(v, st);
      for (var i = 0; i < ENG_SYMBOLS.length; i++) {
        if (ENG_SYMBOLS[i].e === ep.e) return partsToNodes({ m: ep.m, sym: ENG_SYMBOLS[i].s }, st);
      }
    }
    return partsToNodes(decimalParts(v, st), st);
  }

  function numberToString(v, st) {
    var p = decimalParts(v, st);
    return groupDigits(p.m, st && st.digitSeparator) +
      (p.e !== null && p.e !== undefined ? '×10^' + p.e : '');
  }

  /* ------------------------------------------------------------------ *
   * exact forms
   * ------------------------------------------------------------------ */

  function lcm(a, b) {
    var g = CW.exactInternals.gcd(a, b);
    return g ? a / g * b : 0;
  }

  /** Can this exact value be shown the way the hardware would show it? */
  function canShowExact(ex, st) {
    if (!ex) return false;
    if (ex.length > 2) return false;
    var den = 1, i;
    for (i = 0; i < ex.length; i++) {
      var t = ex[i];
      if (t.p < 0) return false;
      if (t.p > 2) return false;
      if (t.r > 99999) return false;
      den = lcm(den, t.d);
      if (!den || den > 99999) return false;
    }
    var totalDigits = digitsOf(den);
    for (i = 0; i < ex.length; i++) {
      totalDigits += digitsOf(ex[i].n * (den / ex[i].d));
      if (ex[i].r > 1) totalDigits += digitsOf(ex[i].r);
    }
    if (totalDigits > 12) return false;
    // a plain integer is always fine
    if (Ex.isInteger(ex)) return digitsOf(ex[0].n) <= 10;
    return true;
  }

  /** Nodes for one term's magnitude, without its sign. */
  function termBodyNodes(n, r, p) {
    var out = [];
    var showCoefficient = (Math.abs(n) !== 1) || (r === 1 && p === 0);
    if (showCoefficient) out = out.concat(CW.Expr.fromText(String(Math.abs(n))));
    if (r > 1) out.push(N.sqrt(CW.Expr.fromText(String(r))));
    if (p > 0) {
      out.push(N.ch('π'));
      if (p > 1) out.push(N.pow(CW.Expr.fromText(String(p))));
    }
    return out;
  }

  function exactToNodes(ex, st) {
    st = st || DEFAULTS;
    var den = 1, i;
    for (i = 0; i < ex.length; i++) den = lcm(den, ex[i].d);

    var numNodes = [];
    for (i = 0; i < ex.length; i++) {
      var t = ex[i];
      var n = t.n * (den / t.d);
      if (i > 0) numNodes.push(N.ch(n < 0 ? '−' : '+'));
      else if (n < 0) numNodes.push(N.ch('−'));
      numNodes = numNodes.concat(termBodyNodes(n, t.r, t.p));
    }

    if (den === 1) return numNodes;

    // mixed-number display, when the value is a plain improper fraction
    if (st.fraction === 'mixed' && ex.length === 1 && ex[0].r === 1 && ex[0].p === 0) {
      var n0 = ex[0].n, d0 = ex[0].d;
      if (Math.abs(n0) > d0) {
        var sign = n0 < 0 ? '−' : '';
        var an = Math.abs(n0);
        var whole = Math.floor(an / d0);
        var rem = an % d0;
        var pre = sign ? [N.ch('−')] : [];
        return pre.concat([N.mixed(
          CW.Expr.fromText(String(whole)),
          CW.Expr.fromText(String(rem)),
          CW.Expr.fromText(String(d0))
        )]);
      }
    }

    var leading = [];
    if (numNodes.length && numNodes[0].t === 'c' && numNodes[0].v === '−' && ex.length === 1) {
      leading.push(N.ch('−'));
      numNodes = numNodes.slice(1);
    }
    return leading.concat([N.frac(numNodes, CW.Expr.fromText(String(den)))]);
  }

  /* ------------------------------------------------------------------ *
   * values
   * ------------------------------------------------------------------ */

  function scalarToNodes(s, st, forceDecimal) {
    st = st || DEFAULTS;
    var mathOut = st.inputOutput === 'MathMath' || st.inputOutput === 'LineLine';

    if (!Num.isReal(s)) return complexToNodes(s, st, forceDecimal);

    if (!forceDecimal && mathOut && s.re.ex && canShowExact(s.re.ex, st) && !Ex.isInteger(s.re.ex)) {
      return exactToNodes(s.re.ex, st);
    }
    return numberToNodes(s.re.v, st);
  }

  function complexToNodes(s, st, forceDecimal) {
    var polar = st.complexFormat === 'polar';
    if (polar) {
      var r = Math.hypot(s.re.v, s.im.v);
      var th = Num.reOf(Num.arg(s, st.angle));
      return scalarToNodes(Num.num(r), st, forceDecimal)
        .concat([N.ch('∠')])
        .concat(scalarToNodes(Num.num(th), st, forceDecimal));
    }
    var out = [];
    var hasRe = !Num.pIsZero(s.re);
    if (hasRe) out = out.concat(scalarToNodes(Num.S(s.re), st, forceDecimal));
    var im = Num.S(s.im);
    var neg = s.im.v < 0;
    if (hasRe) out.push(N.ch(neg ? '−' : '+'));
    else if (neg) out.push(N.ch('−'));
    var mag = neg ? Num.neg(im) : im;
    var one = Math.abs(mag.re.v - 1) < 1e-15;
    if (!one) out = out.concat(scalarToNodes(mag, st, forceDecimal));
    out.push(N.ch('i'));
    return out;
  }

  function valueToNodes(value, st, forceDecimal) {
    st = st || DEFAULTS;
    if (!value) return [];
    if (value.kind === 'bool') return CW.Expr.fromText(value.v ? 'TRUE' : 'FALSE');
    if (value.kind === 'pair') {
      return scalarToNodes(value.a, st, forceDecimal)
        .concat(CW.Expr.fromText('   ' + value.labels[1] + '='))
        .concat(scalarToNodes(value.b, st, forceDecimal));
    }
    if (value.kind === 'vec') {
      var out = [N.ch('[')];
      value.items.forEach(function (s, i) {
        if (i) out.push(N.ch(' '));
        out = out.concat(scalarToNodes(s, st, forceDecimal));
      });
      out.push(N.ch(']'));
      return out;
    }
    return scalarToNodes(value, st, forceDecimal);
  }

  function valueToText(value, st, forceDecimal) {
    return CW.Expr.toText(valueToNodes(value, st, forceDecimal));
  }

  /** Is there a second form worth toggling to with FORMAT? */
  function hasAlternateForm(value, st) {
    if (!value || value.kind === 'bool') return false;
    if (value.kind === 'vec' || value.kind === 'pair') return true;
    if (!Num.isReal(value)) return true;
    if (value.re.ex && canShowExact(value.re.ex, st) && !Ex.isInteger(value.re.ex)) return true;
    return !!Ex.rationalise(value.re.v, 99999);
  }

  CW.Format = {
    DEFAULTS: DEFAULTS,
    round10: round10,
    decimalParts: decimalParts,
    numberToNodes: numberToNodes,
    numberToString: numberToString,
    exactToNodes: exactToNodes,
    canShowExact: canShowExact,
    scalarToNodes: scalarToNodes,
    valueToNodes: valueToNodes,
    valueToText: valueToText,
    hasAlternateForm: hasAlternateForm,
    engineerParts: engineerParts,
    stripZeros: stripZeros,
    groupDigits: groupDigits
  };

})(typeof self !== 'undefined' ? self : globalThis);
