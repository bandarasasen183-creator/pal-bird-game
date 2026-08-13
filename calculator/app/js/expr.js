/*
 * expr.js — the document model behind the natural textbook display.
 *
 * An expression is a flat list of nodes. Most nodes are single characters;
 * the interesting ones (fractions, radicals, superscripts, function calls)
 * own one or more child lists called "slots". The cursor is a position inside
 * one of those lists, together with the chain of parents that leads back to
 * the root, which is what makes left/right walk *into* a fraction the way the
 * hardware does.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});

  /* ------------------------------------------------------------------ *
   * nodes
   * ------------------------------------------------------------------ */

  var SLOTS = {
    frac: ['a', 'b'],
    mixed: ['w', 'a', 'b'],
    sqrt: ['a'],
    root: ['n', 'a'],
    pow: ['a'],
    fn: ['a'],
    logb: ['b', 'a'],
    abs: ['a'],
    par: ['a']
  };

  function slotsOf(node) { return SLOTS[node.t] || null; }
  function isStruct(node) { return !!SLOTS[node.t]; }

  var N = {
    ch: function (v) { return { t: 'c', v: v }; },
    frac: function (a, b) { return { t: 'frac', a: a || [], b: b || [] }; },
    mixed: function (w, a, b) { return { t: 'mixed', w: w || [], a: a || [], b: b || [] }; },
    sqrt: function (a) { return { t: 'sqrt', a: a || [] }; },
    root: function (n, a) { return { t: 'root', n: n || [], a: a || [] }; },
    pow: function (a) { return { t: 'pow', a: a || [] }; },
    fn: function (f, a) { return { t: 'fn', f: f, a: a || [] }; },
    logb: function (b, a) { return { t: 'logb', b: b || [], a: a || [] }; },
    abs: function (a) { return { t: 'abs', a: a || [] }; },
    par: function (a) { return { t: 'par', a: a || [] }; },
    post: function (v) { return { t: 'post', v: v }; }   // x², x³, x⁻¹, !, °, %
  };

  function clone(list) {
    return list.map(function (n) {
      var c = { t: n.t };
      if (n.v !== undefined) c.v = n.v;
      if (n.f !== undefined) c.f = n.f;
      var s = slotsOf(n);
      if (s) s.forEach(function (k) { c[k] = clone(n[k]); });
      return c;
    });
  }

  function isEmpty(list) { return !list || list.length === 0; }

  /** Linear text, used for compact display, history labels and tests. */
  function toText(list) {
    if (!list) return '';
    var out = '';
    for (var i = 0; i < list.length; i++) {
      var n = list[i];
      switch (n.t) {
        case 'c': out += n.v; break;
        case 'post': out += n.v; break;
        case 'frac': out += '(' + toText(n.a) + ')/(' + toText(n.b) + ')'; break;
        case 'mixed': out += toText(n.w) + '+(' + toText(n.a) + ')/(' + toText(n.b) + ')'; break;
        case 'sqrt': out += '√(' + toText(n.a) + ')'; break;
        case 'root': out += '(' + toText(n.n) + ')√(' + toText(n.a) + ')'; break;
        case 'pow': out += '^(' + toText(n.a) + ')'; break;
        case 'fn': out += n.f + '(' + toText(n.a) + ')'; break;
        case 'logb': out += 'log(' + toText(n.b) + ',' + toText(n.a) + ')'; break;
        case 'abs': out += '|' + toText(n.a) + '|'; break;
        case 'par': out += '(' + toText(n.a) + ')'; break;
      }
    }
    return out;
  }

  /** Build a node list from plain linear text (digits, operators, symbols). */
  function fromText(str) {
    var out = [];
    for (var i = 0; i < str.length; i++) out.push(N.ch(str[i]));
    return out;
  }

  /* ------------------------------------------------------------------ *
   * cursor
   * ------------------------------------------------------------------ */

  function Cursor(rootList) {
    this.root = rootList;
    this.list = rootList;
    this.i = 0;
    this.parents = [];      // [{list, idx, slot}]
  }

  Cursor.prototype.reset = function (rootList) {
    if (rootList) this.root = rootList;
    this.list = this.root;
    this.i = this.list.length;
    this.parents = [];
  };

  Cursor.prototype.toStart = function () {
    this.list = this.root; this.i = 0; this.parents = [];
  };

  Cursor.prototype.toEnd = function () {
    this.list = this.root; this.i = this.root.length; this.parents = [];
  };

  Cursor.prototype.enter = function (node, idx, slot, atEnd) {
    this.parents.push({ list: this.list, idx: idx, slot: slot, node: node });
    this.list = node[slot];
    this.i = atEnd ? this.list.length : 0;
  };

  Cursor.prototype.exit = function (after) {
    if (!this.parents.length) return false;
    var p = this.parents.pop();
    this.list = p.list;
    this.i = after ? p.idx + 1 : p.idx;
    return true;
  };

  Cursor.prototype.parent = function () {
    return this.parents.length ? this.parents[this.parents.length - 1] : null;
  };

  Cursor.prototype.right = function () {
    if (this.i < this.list.length) {
      var node = this.list[this.i];
      var s = slotsOf(node);
      if (s) { this.enter(node, this.i, s[0], false); return true; }
      this.i++;
      return true;
    }
    var p = this.parent();
    if (!p) return false;
    var slots = slotsOf(p.node);
    var k = slots.indexOf(p.slot);
    if (k >= 0 && k < slots.length - 1) {
      this.parents.pop();
      this.list = p.list;
      this.enter(p.node, p.idx, slots[k + 1], false);
      return true;
    }
    return this.exit(true);
  };

  Cursor.prototype.left = function () {
    if (this.i > 0) {
      var node = this.list[this.i - 1];
      var s = slotsOf(node);
      if (s) { this.enter(node, this.i - 1, s[s.length - 1], true); return true; }
      this.i--;
      return true;
    }
    var p = this.parent();
    if (!p) return false;
    var slots = slotsOf(p.node);
    var k = slots.indexOf(p.slot);
    if (k > 0) {
      this.parents.pop();
      this.list = p.list;
      this.enter(p.node, p.idx, slots[k - 1], true);
      return true;
    }
    return this.exit(false);
  };

  /** Vertical movement inside a structure (numerator <-> denominator, etc). */
  Cursor.prototype.vertical = function (dir) {
    for (var depth = this.parents.length - 1; depth >= 0; depth--) {
      var p = this.parents[depth];
      var target = null;
      if (p.node.t === 'frac') {
        if (dir < 0 && p.slot === 'b') target = 'a';
        if (dir > 0 && p.slot === 'a') target = 'b';
      } else if (p.node.t === 'mixed') {
        if (dir < 0 && p.slot === 'b') target = 'a';
        if (dir > 0 && p.slot === 'a') target = 'b';
        if (dir < 0 && p.slot === 'a') target = 'w';
        if (dir > 0 && p.slot === 'w') target = 'a';
      } else if (p.node.t === 'root') {
        if (dir < 0 && p.slot === 'a') target = 'n';
        if (dir > 0 && p.slot === 'n') target = 'a';
      } else if (p.node.t === 'logb') {
        if (dir < 0 && p.slot === 'b') target = 'a';
        if (dir > 0 && p.slot === 'a') target = 'b';
      } else if (p.node.t === 'pow' && dir > 0) {
        // leaving a superscript downwards drops back to the baseline
        this.parents.length = depth;
        this.list = p.list;
        this.i = p.idx + 1;
        return true;
      }
      if (target) {
        this.parents.length = depth;
        this.list = p.list;
        this.enter(p.node, p.idx, target, false);
        return true;
      }
    }
    // stepping up into a superscript that sits just left of the cursor
    if (dir < 0 && this.i > 0) {
      var prev = this.list[this.i - 1];
      if (prev && prev.t === 'pow') { this.enter(prev, this.i - 1, 'a', true); return true; }
    }
    return false;
  };

  /* ------------------------------------------------------------------ *
   * editing
   * ------------------------------------------------------------------ */

  function insertNode(cur, node, enterSlot) {
    cur.list.splice(cur.i, 0, node);
    if (enterSlot && node[enterSlot]) {
      cur.enter(node, cur.i, enterSlot, false);
    } else {
      cur.i++;
    }
  }

  function insertText(cur, str) {
    for (var i = 0; i < str.length; i++) {
      cur.list.splice(cur.i, 0, N.ch(str[i]));
      cur.i++;
    }
  }

  /**
   * Grab the token immediately left of the cursor so keys like a/b and x^
   * can absorb it, exactly as the hardware pulls "12" into the numerator.
   */
  function takePrecedingOperand(cur) {
    var i = cur.i;
    if (i === 0) return null;
    var list = cur.list;
    var prev = list[i - 1];

    if (prev.t === 'par' || prev.t === 'frac' || prev.t === 'sqrt' ||
        prev.t === 'root' || prev.t === 'abs' || prev.t === 'fn' ||
        prev.t === 'logb' || prev.t === 'pow' || prev.t === 'post') {
      // a whole structure, plus any postfix marks hanging off it
      var start = i - 1;
      while (start > 0 && list[start].t === 'post') start--;
      var taken = list.splice(start, i - start);
      cur.i = start;
      return taken;
    }

    if (prev.t === 'c') {
      var isDigit = function (c) { return c >= '0' && c <= '9'; };
      var j = i;
      if (isDigit(prev.v) || prev.v === '.') {
        while (j > 0 && list[j - 1].t === 'c' && (isDigit(list[j - 1].v) || list[j - 1].v === '.')) j--;
      } else if (/[A-Fxyzπe]/.test(prev.v) || prev.v === 'Ans') {
        j = i - 1;
      } else {
        return null;   // operators are not operands
      }
      var got = list.splice(j, i - j);
      cur.i = j;
      return got;
    }
    return null;
  }

  function backspace(cur) {
    if (cur.i > 0) {
      var node = cur.list[cur.i - 1];
      var s = slotsOf(node);
      if (s) {
        // dissolve the structure, keeping its contents
        var contents = [];
        s.forEach(function (k) { contents = contents.concat(node[k]); });
        cur.list.splice(cur.i - 1, 1);
        cur.i--;
        for (var k = 0; k < contents.length; k++) cur.list.splice(cur.i + k, 0, contents[k]);
        cur.i += contents.length;
        return true;
      }
      cur.list.splice(cur.i - 1, 1);
      cur.i--;
      return true;
    }
    // at the start of a slot: dissolve the owner
    var p = cur.parent();
    if (!p) return false;
    var slots = slotsOf(p.node);
    var all = [];
    slots.forEach(function (k) { all = all.concat(p.node[k]); });
    cur.parents.pop();
    cur.list = p.list;
    cur.list.splice(p.idx, 1);
    cur.i = p.idx;
    for (var m = 0; m < all.length; m++) cur.list.splice(cur.i + m, 0, all[m]);
    return true;
  }

  CW.Expr = {
    N: N,
    SLOTS: SLOTS,
    slotsOf: slotsOf,
    isStruct: isStruct,
    clone: clone,
    isEmpty: isEmpty,
    toText: toText,
    fromText: fromText,
    Cursor: Cursor,
    insertNode: insertNode,
    insertText: insertText,
    takePrecedingOperand: takePrecedingOperand,
    backspace: backspace
  };

})(typeof self !== 'undefined' ? self : globalThis);
