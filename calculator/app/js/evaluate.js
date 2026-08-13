/*
 * evaluate.js — walks a parsed tree and produces a value.
 *
 * Results are one of:
 *   scalar   {re, im}                       an ordinary (possibly complex) number
 *   pair     {kind:'pair', a, b, labels}    Pol( and Rec(
 *   bool     {kind:'bool', v}               the Verify feature
 *   vector   {kind:'vec', items}            the Vector app
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var Num = CW.Num;
  var Ex = CW.Ex;
  var CalcError = CW.CalcError;
  var E = CW.errors;

  function err(m) { throw new CalcError(m); }

  function isVec(v) { return v && v.kind === 'vec'; }
  function isScalar(v) { return v && v.re !== undefined; }

  function vec(items) { return { kind: 'vec', items: items }; }

  /* ------------------------------------------------------------------ *
   * numeric literals
   * ------------------------------------------------------------------ */

  function literal(s) {
    if (s === '.' || s === '') err(E.SYNTAX);
    if (s.split('.').length > 2) err(E.SYNTAX);
    var v = parseFloat(s);
    if (!isFinite(v)) err(E.SYNTAX);
    var dot = s.indexOf('.');
    var ex = null;
    if (dot < 0) {
      ex = Ex.int(v);
    } else {
      var digits = s.replace('.', '');
      var scale = s.length - dot - 1;
      if (scale <= 12) ex = Ex.rat(parseInt(digits || '0', 10), Math.pow(10, scale));
    }
    return ex ? Num.exact(ex) : Num.num(v);
  }

  /* ------------------------------------------------------------------ *
   * vector helpers
   * ------------------------------------------------------------------ */

  function vecOp(a, b, f) {
    if (a.items.length !== b.items.length) err(E.DIM);
    return vec(a.items.map(function (x, i) { return f(x, b.items[i]); }));
  }

  function dot(a, b) {
    if (a.items.length !== b.items.length) err(E.DIM);
    var acc = Num.num(0);
    for (var i = 0; i < a.items.length; i++) acc = Num.add(acc, Num.mul(a.items[i], b.items[i]));
    return acc;
  }

  function cross(a, b) {
    var u = a.items, v = b.items;
    if (u.length !== 3 || v.length !== 3) err(E.DIM);
    return vec([
      Num.sub(Num.mul(u[1], v[2]), Num.mul(u[2], v[1])),
      Num.sub(Num.mul(u[2], v[0]), Num.mul(u[0], v[2])),
      Num.sub(Num.mul(u[0], v[1]), Num.mul(u[1], v[0]))
    ]);
  }

  function vecAbs(a) {
    var acc = 0;
    a.items.forEach(function (s) { acc += Num.reOf(s) * Num.reOf(s); });
    return Num.num(Math.sqrt(acc));
  }

  /* ------------------------------------------------------------------ *
   * evaluator
   * ------------------------------------------------------------------ */

  function Ctx(opts) {
    opts = opts || {};
    this.angle = opts.angle || 'D';
    this.vars = opts.vars || {};
    this.ans = opts.ans || Num.num(0);
    this.preAns = opts.preAns || Num.num(0);
    this.complex = !!opts.complex;
    this.defs = opts.defs || {};
    this.stat = opts.stat || {};
    this.vectors = opts.vectors || {};
    this.depth = 0;
    this.fixDigits = opts.fixDigits;
  }

  function evalNode(node, ctx) {
    switch (node.k) {
      case 'num': return literal(node.s);

      case 'const':
        if (node.name === 'pi') return Num.exact(Ex.pi(1));
        if (node.name === 'e') return Num.num(Math.E);
        if (node.name === 'i') {
          if (!ctx.complex) err(E.SYNTAX);
          return Num.S(Num.P(0, Ex.zero()), Num.P(1, Ex.one()));
        }
        if (node.name === 'Ans') return ctx.ans;
        if (node.name === 'PreAns') return ctx.preAns;
        err(E.SYNTAX);
        break;

      case 'var': {
        var v = ctx.vars[node.name];
        if (v === undefined) return Num.num(0);
        return v;
      }

      case 'un': {
        var a = evalNode(node.a, ctx);
        if (isVec(a)) return vec(a.items.map(Num.neg));
        return Num.neg(a);
      }

      case 'bin': return binary(node, ctx);

      case 'post': {
        var x = evalNode(node.a, ctx);
        switch (node.op) {
          case '²': return isVec(x) ? dot(x, x) : Num.square(x);
          case '³': return Num.mul(Num.square(x), x);
          case '⁻¹': return Num.inverse(x);
          case '!': return Num.factorial(x);
          case '%': return Num.div(x, Num.num(100));
        }
        err(E.SYNTAX);
        break;
      }

      case 'dms': {
        var parts = node.parts.map(function (p) { return Num.reOf(evalNode(p, ctx)); });
        var sign = parts[0] < 0 ? -1 : 1;
        var total = Math.abs(parts[0]) + (parts[1] || 0) / 60 + (parts[2] || 0) / 3600;
        return Num.num(sign * total);
      }

      case 'rel': {
        var l = evalNode(node.l, ctx), r = evalNode(node.r, ctx);
        return { kind: 'bool', v: compare(node.op, l, r), l: l, r: r, op: node.op };
      }

      case 'fn': return callFn(node, ctx);
    }
    err(E.SYNTAX);
  }

  function compare(op, l, r) {
    var a = Num.reOf(l), b = Num.reOf(r);
    var eq = Math.abs(a - b) <= 1e-10 * Math.max(1, Math.abs(a), Math.abs(b));
    switch (op) {
      case '=': return eq;
      case '≠': return !eq;
      case '>': return a > b && !eq;
      case '<': return a < b && !eq;
      case '≥': return a > b || eq;
      case '≤': return a < b || eq;
    }
    return false;
  }

  function binary(node, ctx) {
    var l = evalNode(node.l, ctx);
    var r = evalNode(node.r, ctx);

    if (isVec(l) || isVec(r)) {
      switch (node.op) {
        case '+': if (isVec(l) && isVec(r)) return vecOp(l, r, Num.add); err(E.DIM); break;
        case '-': if (isVec(l) && isVec(r)) return vecOp(l, r, Num.sub); err(E.DIM); break;
        case '*':
          if (isVec(l) && isVec(r)) return cross(l, r);
          if (isVec(l)) return vec(l.items.map(function (s) { return Num.mul(s, r); }));
          return vec(r.items.map(function (s) { return Num.mul(l, s); }));
        case '/':
          if (isVec(l) && !isVec(r)) return vec(l.items.map(function (s) { return Num.div(s, r); }));
          err(E.DIM);
          break;
        case '·': return dot(l, r);
      }
      err(E.SYNTAX);
    }

    switch (node.op) {
      case '+': return Num.add(l, r);
      case '-': return Num.sub(l, r);
      case '*': return Num.mul(l, r);
      case '/': return Num.div(l, r);
      case '^': return Num.pow(l, r);
      case 'P': return Num.nPr(l, r);
      case 'C': return Num.nCr(l, r);
      case '·': return Num.mul(l, r);
    }
    err(E.SYNTAX);
  }

  var ONE_ARG = {
    sin: 'sin', cos: 'cos', tan: 'tan',
    'sin⁻¹': 'asin', 'cos⁻¹': 'acos', 'tan⁻¹': 'atan',
    sinh: 'sinh', cosh: 'cosh', tanh: 'tanh',
    'sinh⁻¹': 'asinh', 'cosh⁻¹': 'acosh', 'tanh⁻¹': 'atanh'
  };

  function callFn(node, ctx) {
    var f = node.f;
    var args = node.args || [];
    function arg(i) {
      if (args[i] === undefined) err(E.SYNTAX);
      return evalNode(args[i], ctx);
    }

    if (ONE_ARG[f]) {
      if (args.length !== 1) err(E.SYNTAX);
      return Num[ONE_ARG[f]](arg(0), ctx.angle);
    }

    switch (f) {
      case 'sqrt': return Num.sqrt(arg(0));
      case 'cbrt': return Num.cbrt(arg(0));
      case 'nroot': return Num.nroot(arg(0), arg(1));
      case 'log':
        if (args.length === 2) return Num.logBase(arg(0), arg(1));
        return Num.log10(arg(0));
      case 'logb': return Num.logBase(arg(0), arg(1));
      case 'ln': return Num.ln(arg(0));
      case 'e^': return Num.exp(arg(0));
      case '10^': return Num.exp10(arg(0));
      case 'Abs': {
        var a0 = arg(0);
        return isVec(a0) ? vecAbs(a0) : Num.abs(a0);
      }
      case 'Int': return Num.intPart(arg(0));
      case 'Intg': return Num.intgPart(arg(0));
      case 'GCD': return Num.gcd(arg(0), arg(1));
      case 'LCM': return Num.lcm(arg(0), arg(1));
      case 'Rnd': {
        var x = Num.reOf(arg(0));
        var d = ctx.fixDigits;
        if (d === undefined || d === null) return Num.num(x);
        var m = Math.pow(10, d);
        return Num.num(Math.round(x * m) / m);
      }
      case 'Ran#': return Num.num(Math.floor(Math.random() * 1000) / 1000);
      case 'RanInt': {
        var lo = Math.round(Num.reOf(arg(0))), hi = Math.round(Num.reOf(arg(1)));
        if (hi < lo) err(E.ARG);
        return Num.num(lo + Math.floor(Math.random() * (hi - lo + 1)));
      }
      case 'Pol': {
        var px = Num.reOf(arg(0)), py = Num.reOf(arg(1));
        var r = Math.hypot(px, py);
        var th = Num.fromRadians(Math.atan2(py, px), ctx.angle);
        ctx.vars.x = Num.num(r);
        ctx.vars.y = Num.num(th);
        return { kind: 'pair', a: Num.num(r), b: Num.num(th), labels: ['r', 'θ'] };
      }
      case 'Rec': {
        var rr = Num.reOf(arg(0));
        var tt = Num.toRadians(arg(1), ctx.angle);
        var xx = rr * Math.cos(tt), yy = rr * Math.sin(tt);
        if (Math.abs(xx) < 1e-12) xx = 0;
        if (Math.abs(yy) < 1e-12) yy = 0;
        ctx.vars.x = Num.num(xx);
        ctx.vars.y = Num.num(yy);
        return { kind: 'pair', a: Num.num(xx), b: Num.num(yy), labels: ['x', 'y'] };
      }
      case 'Arg': return Num.arg(arg(0), ctx.angle);
      case 'Conjg': return Num.conj(arg(0));
      case 'ReP': return Num.realPart(arg(0));
      case 'ImP': return Num.imagPart(arg(0));

      /* vectors ------------------------------------------------------- */
      case 'VctA': case 'VctB': case 'VctC': case 'VctD': {
        var v = ctx.vectors[f];
        if (!v) err(E.DIM);
        return vec(v.map(function (x) { return Num.num(x); }));
      }
      case 'DotP': return dot(arg(0), arg(1));
      case 'Angle': {
        var u = arg(0), w = arg(1);
        if (!isVec(u) || !isVec(w)) err(E.DIM);
        var c = Num.reOf(dot(u, w)) / (Num.reOf(vecAbs(u)) * Num.reOf(vecAbs(w)));
        c = Math.max(-1, Math.min(1, c));
        return Num.num(Num.fromRadians(Math.acos(c), ctx.angle));
      }
      case 'UnitV': {
        var q = arg(0);
        if (!isVec(q)) err(E.DIM);
        var m = Num.reOf(vecAbs(q));
        if (m === 0) err(E.MATH);
        return vec(q.items.map(function (s) { return Num.div(s, Num.num(m)); }));
      }

      /* user defined f(x) and g(x) ------------------------------------ */
      case 'f': case 'g': {
        var def = ctx.defs[f];
        if (!def || !def.length) err(E.ARG);
        if (ctx.depth > 8) err(E.STACK);
        var saved = ctx.vars.x;
        ctx.vars.x = arg(0);
        ctx.depth++;
        try {
          return evalNode(CW.Parser.parse(def), ctx);
        } finally {
          ctx.depth--;
          ctx.vars.x = saved;
        }
      }
    }

    /* statistics variables arrive as zero-argument "functions" -------- */
    if (ctx.stat && Object.prototype.hasOwnProperty.call(ctx.stat, f)) {
      var sv = ctx.stat[f];
      if (typeof sv === 'function') sv = sv();
      if (sv === null || sv === undefined || !isFinite(sv)) err(E.MATH);
      return Num.num(sv);
    }

    err(E.SYNTAX);
  }

  /** Evaluate an editor node list. */
  function run(list, ctx) {
    var ast = CW.Parser.parse(list);
    return evalNode(ast, ctx);
  }

  CW.Eval = {
    Ctx: Ctx,
    run: run,
    evalNode: evalNode,
    literal: literal,
    isVec: isVec,
    isScalar: isScalar,
    vec: vec,
    dot: dot,
    cross: cross,
    vecAbs: vecAbs
  };

})(typeof self !== 'undefined' ? self : globalThis);
