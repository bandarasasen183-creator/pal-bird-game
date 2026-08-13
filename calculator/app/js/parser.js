/*
 * parser.js — turns the editor's node list into an evaluable tree.
 *
 * The precedence table follows the one printed in the Casio manual, including
 * the detail that trips everyone up: an implied multiplication in front of pi,
 * e, a variable or a function binds *tighter* than division (6/2pi is 6/(2pi)),
 * while an implied multiplication in front of a bracket does not
 * (6/2(1+2) is 9).
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var CalcError = CW.CalcError;
  var SYNTAX = CW.errors.SYNTAX;

  function syntax() { throw new CalcError(SYNTAX); }

  var DIGITS = '0123456789';
  var VARNAMES = ['A', 'B', 'C', 'D', 'E', 'F', 'x', 'y', 'z'];
  var CONSTS = { 'π': 'pi', 'e': 'e', 'i': 'i', 'Ans': 'Ans', 'PreAns': 'PreAns' };

  /* ------------------------------------------------------------------ *
   * tokenizer
   * ------------------------------------------------------------------ */

  function tokenize(list) {
    var toks = [];
    var i = 0;
    while (i < list.length) {
      var n = list[i];
      if (n.t === 'c') {
        var v = n.v;
        if (DIGITS.indexOf(v) >= 0 || v === '.') {
          var s = '';
          while (i < list.length && list[i].t === 'c' &&
                 (DIGITS.indexOf(list[i].v) >= 0 || list[i].v === '.')) {
            s += list[i].v; i++;
          }
          toks.push({ k: 'num', s: s });
          continue;
        }
        if (CONSTS[v]) { toks.push({ k: 'const', name: CONSTS[v] }); i++; continue; }
        if (VARNAMES.indexOf(v) >= 0) { toks.push({ k: 'var', name: v }); i++; continue; }
        toks.push({ k: 'op', v: v });
        i++;
        continue;
      }
      toks.push({ k: 'node', node: n });
      i++;
    }
    return toks;
  }

  /* ------------------------------------------------------------------ *
   * parser
   * ------------------------------------------------------------------ */

  function Parser(toks) { this.t = toks; this.p = 0; }

  Parser.prototype.peek = function () { return this.t[this.p]; };
  Parser.prototype.next = function () { return this.t[this.p++]; };
  Parser.prototype.eof = function () { return this.p >= this.t.length; };

  Parser.prototype.isOp = function (v) {
    var t = this.peek();
    return t && t.k === 'op' && t.v === v;
  };

  Parser.prototype.eat = function (v) {
    if (this.isOp(v)) { this.p++; return true; }
    return false;
  };

  var REL_OPS = ['=', '≠', '>', '<', '≥', '≤'];

  Parser.prototype.parseExpr = function () {
    var left = this.parseAdd();
    var t = this.peek();
    if (t && t.k === 'op' && REL_OPS.indexOf(t.v) >= 0) {
      this.p++;
      var right = this.parseAdd();
      return { k: 'rel', op: t.v, l: left, r: right };
    }
    return left;
  };

  Parser.prototype.parseAdd = function () {
    var left = this.parseMul();
    for (;;) {
      if (this.isOp('+')) { this.p++; left = { k: 'bin', op: '+', l: left, r: this.parseMul() }; }
      else if (this.isOp('-') || this.isOp('−')) { this.p++; left = { k: 'bin', op: '-', l: left, r: this.parseMul() }; }
      else return left;
    }
  };

  Parser.prototype.parseMul = function () {
    var left = this.parsePermComb();
    for (;;) {
      if (this.isOp('×') || this.isOp('*')) { this.p++; left = { k: 'bin', op: '*', l: left, r: this.parsePermComb() }; }
      else if (this.isOp('÷') || this.isOp('/')) { this.p++; left = { k: 'bin', op: '/', l: left, r: this.parsePermComb() }; }
      else if (this.startsLowImplicit()) { left = { k: 'bin', op: '*', l: left, r: this.parsePermComb() }; }
      else return left;
    }
  };

  /** Implied multiplication that behaves like an ordinary "x": before "(". */
  Parser.prototype.startsLowImplicit = function () {
    var t = this.peek();
    if (!t) return false;
    if (t.k === 'op' && t.v === '(') return true;
    if (t.k === 'node' && t.node.t === 'par') return true;
    if (t.k === 'num') return true;                    // 2(3)4 style
    return false;
  };

  // nPr and nCr are their own glyphs on the keyboard, distinct from the
  // variables P and C, so they get their own token values.
  Parser.prototype.parsePermComb = function () {
    var left = this.parseUnary();
    for (;;) {
      if (this.isOp('nPr')) { this.p++; left = { k: 'bin', op: 'P', l: left, r: this.parseUnary() }; }
      else if (this.isOp('nCr')) { this.p++; left = { k: 'bin', op: 'C', l: left, r: this.parseUnary() }; }
      else return left;
    }
  };

  Parser.prototype.parseUnary = function () {
    if (this.isOp('-') || this.isOp('−') || this.isOp('‒')) {
      this.p++;
      return { k: 'un', op: '-', a: this.parseUnary() };
    }
    if (this.isOp('+')) { this.p++; return this.parseUnary(); }
    return this.parseImplicit();
  };

  /** High-priority implied multiplication: 2pi, 5A, 3sin(30), 2sqrt(3). */
  Parser.prototype.parseImplicit = function () {
    var left = this.parsePostfix();
    for (;;) {
      var t = this.peek();
      if (!t) return left;
      var tight =
        (t.k === 'const') ||
        (t.k === 'var') ||
        (t.k === 'node' && ['fn', 'sqrt', 'root', 'logb', 'abs', 'frac', 'mixed'].indexOf(t.node.t) >= 0);
      if (!tight) return left;
      left = { k: 'bin', op: '*', l: left, r: this.parsePostfix() };
    }
  };

  Parser.prototype.parsePostfix = function () {
    var a = this.parsePrimary();
    for (;;) {
      var t = this.peek();
      if (!t) return a;
      if (t.k === 'node' && t.node.t === 'pow') {
        this.p++;
        a = { k: 'bin', op: '^', l: a, r: parseList(t.node.a) };
        continue;
      }
      if (t.k === 'node' && t.node.t === 'post') {
        this.p++;
        a = { k: 'post', op: t.node.v, a: a };
        continue;
      }
      if (t.k === 'op' && t.v === '!') { this.p++; a = { k: 'post', op: '!', a: a }; continue; }
      if (t.k === 'op' && t.v === '%') { this.p++; a = { k: 'post', op: '%', a: a }; continue; }
      if (t.k === 'op' && t.v === '°') {
        // sexagesimal: d°m°s°
        this.p++;
        var parts = [a];
        while (this.peek() && this.peek().k === 'num') {
          parts.push(this.parsePrimary());
          if (!this.eat('°')) break;
        }
        a = { k: 'dms', parts: parts };
        continue;
      }
      return a;
    }
  };

  Parser.prototype.parsePrimary = function () {
    var t = this.next();
    if (!t) syntax();

    if (t.k === 'num') return { k: 'num', s: t.s };
    if (t.k === 'var') return { k: 'var', name: t.name };
    if (t.k === 'const') return { k: 'const', name: t.name };

    if (t.k === 'op') {
      if (t.v === '(') {
        var inner = [];
        var depth = 1;
        var sub = [];
        while (this.p < this.t.length) {
          var u = this.t[this.p];
          if (u.k === 'op' && u.v === '(') depth++;
          if (u.k === 'op' && u.v === ')') { depth--; if (depth === 0) { this.p++; break; } }
          sub.push(u);
          this.p++;
        }
        var sp = new Parser(sub);
        inner = sp.parseExpr();
        if (!sp.eof()) syntax();
        return inner;
      }
      if (t.v === '-' || t.v === '−') return { k: 'un', op: '-', a: this.parseUnary() };
      syntax();
    }

    if (t.k === 'node') {
      var n = t.node;
      switch (n.t) {
        case 'par': return parseList(n.a);
        case 'frac': return { k: 'bin', op: '/', l: parseList(n.a), r: parseList(n.b) };
        case 'mixed': return {
          k: 'bin', op: '+', l: parseList(n.w),
          r: { k: 'bin', op: '/', l: parseList(n.a), r: parseList(n.b) }, mixed: true
        };
        case 'sqrt': return { k: 'fn', f: 'sqrt', args: [parseList(n.a)] };
        case 'root': return { k: 'fn', f: 'nroot', args: [parseList(n.n), parseList(n.a)] };
        case 'abs': return { k: 'fn', f: 'Abs', args: [parseList(n.a)] };
        case 'logb': return { k: 'fn', f: 'logb', args: [parseList(n.b), parseList(n.a)] };
        case 'pow': syntax(); break;   // a superscript with nothing to raise
        case 'fn': return { k: 'fn', f: n.f, args: splitArgs(n.a) };
      }
    }
    syntax();
  };

  /** Split a function argument slot on top-level commas. */
  function splitArgs(list) {
    var groups = [[]];
    var depth = 0;
    for (var i = 0; i < list.length; i++) {
      var n = list[i];
      if (n.t === 'c') {
        if (n.v === '(') depth++;
        if (n.v === ')') depth--;
        if (n.v === ',' && depth === 0) { groups.push([]); continue; }
      }
      groups[groups.length - 1].push(n);
    }
    if (groups.length === 1 && groups[0].length === 0) return [];
    return groups.map(parseList);
  }

  function parseList(list) {
    if (!list || list.length === 0) syntax();
    var p = new Parser(tokenize(list));
    var ast = p.parseExpr();
    if (!p.eof()) {
      // a stray closing bracket is tolerated, anything else is not
      while (!p.eof() && p.isOp(')')) p.p++;
      if (!p.eof()) syntax();
    }
    return ast;
  }

  function parse(list) {
    if (!list || list.length === 0) syntax();
    return parseList(list);
  }

  CW.Parser = { parse: parse, parseList: parseList, tokenize: tokenize, splitArgs: splitArgs };

})(typeof self !== 'undefined' ? self : globalThis);
