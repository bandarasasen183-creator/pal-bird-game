/*
 * render.js — draws a node list onto the LCD.
 *
 * Fractions stack, radicals stretch, superscripts shrink, brackets grow with
 * whatever they contain. Empty slots show the hollow box the hardware uses so
 * you can see where the cursor is about to type.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});

  var GLYPH = {
    'nCr': 'C', 'nPr': 'P',
    '*': '×', '/': '÷', '-': '−',
    'Ans': 'Ans', 'PreAns': 'PreAns'
  };

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }

  function svgEl(name, attrs) {
    var e = document.createElementNS('http://www.w3.org/2000/svg', name);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    return e;
  }

  function stretchy(pathD, viewBox, cls) {
    var svg = svgEl('svg', {
      'class': 'stretchy ' + (cls || ''),
      viewBox: viewBox,
      preserveAspectRatio: 'none'
    });
    svg.appendChild(svgEl('path', { d: pathD, fill: 'none', 'stroke-width': '1.6' }));
    return svg;
  }

  function openParen() { return stretchy('M7.5,1 C3,6 3,26 7.5,31', '0 0 9 32', 'paren'); }
  function closeParen() { return stretchy('M1.5,1 C6,6 6,26 1.5,31', '0 0 9 32', 'paren'); }

  function radical() {
    return stretchy('M0.5,20 L3,20 L6,31 L9.5,1', '0 0 10 32', 'radical');
  }

  /* ------------------------------------------------------------------ *
   * rendering
   * ------------------------------------------------------------------ */

  function Renderer(cursor) {
    this.cursor = cursor || null;
    this.cursorEl = null;
  }

  Renderer.prototype.cursorHere = function (list, i) {
    return this.cursor && this.cursor.list === list && this.cursor.i === i;
  };

  Renderer.prototype.makeCursor = function () {
    var c = el('span', 'cursor');
    this.cursorEl = c;
    return c;
  };

  Renderer.prototype.list = function (list, opts) {
    opts = opts || {};
    var box = el('span', 'row' + (opts.cls ? ' ' + opts.cls : ''));
    if (!list || list.length === 0) {
      if (this.cursorHere(list, 0)) box.appendChild(this.makeCursor());
      if (opts.placeholder !== false) box.appendChild(el('span', 'ph', '▯'));
      return box;
    }
    for (var i = 0; i < list.length; i++) {
      if (this.cursorHere(list, i)) box.appendChild(this.makeCursor());
      box.appendChild(this.node(list[i]));
    }
    if (this.cursorHere(list, list.length)) box.appendChild(this.makeCursor());
    return box;
  };

  Renderer.prototype.node = function (n) {
    var self = this;
    var e;
    switch (n.t) {
      case 'c':
        return el('span', 'ch', GLYPH[n.v] !== undefined ? GLYPH[n.v] : n.v);

      case 'post':
        if (n.v === '²' || n.v === '³' || n.v === '⁻¹') {
          return el('span', 'sup post', n.v === '⁻¹' ? '−1' : n.v);
        }
        return el('span', 'ch', n.v);

      case 'frac': {
        e = el('span', 'frac');
        var num = el('span', 'fr-part fr-num');
        num.appendChild(self.list(n.a));
        var den = el('span', 'fr-part fr-den');
        den.appendChild(self.list(n.b));
        e.appendChild(num);
        e.appendChild(den);
        return e;
      }

      case 'mixed': {
        e = el('span', 'mixednum');
        e.appendChild(self.list(n.w));
        var f = el('span', 'frac small');
        var mn = el('span', 'fr-part fr-num'); mn.appendChild(self.list(n.a));
        var md = el('span', 'fr-part fr-den'); md.appendChild(self.list(n.b));
        f.appendChild(mn); f.appendChild(md);
        e.appendChild(f);
        return e;
      }

      case 'sqrt': {
        e = el('span', 'sqrt');
        e.appendChild(radical());
        var body = el('span', 'radbody');
        body.appendChild(self.list(n.a));
        e.appendChild(body);
        return e;
      }

      case 'root': {
        e = el('span', 'nroot');
        var idx = el('span', 'rootidx');
        idx.appendChild(self.list(n.n));
        e.appendChild(idx);
        var sq = el('span', 'sqrt');
        sq.appendChild(radical());
        var rb = el('span', 'radbody');
        rb.appendChild(self.list(n.a));
        sq.appendChild(rb);
        e.appendChild(sq);
        return e;
      }

      case 'pow': {
        e = el('span', 'sup');
        e.appendChild(self.list(n.a));
        return e;
      }

      case 'par': {
        e = el('span', 'group');
        e.appendChild(openParen());
        var inner = el('span', 'groupbody');
        inner.appendChild(self.list(n.a));
        e.appendChild(inner);
        e.appendChild(closeParen());
        return e;
      }

      case 'abs': {
        e = el('span', 'group abs');
        e.appendChild(el('span', 'bar'));
        var ab = el('span', 'groupbody');
        ab.appendChild(self.list(n.a));
        e.appendChild(ab);
        e.appendChild(el('span', 'bar'));
        return e;
      }

      case 'fn': {
        e = el('span', 'fncall');
        e.appendChild(el('span', 'fnname', fnLabel(n.f)));
        e.appendChild(openParen());
        var fb = el('span', 'groupbody');
        fb.appendChild(self.list(n.a));
        e.appendChild(fb);
        e.appendChild(closeParen());
        return e;
      }

      case 'logb': {
        e = el('span', 'fncall');
        e.appendChild(el('span', 'fnname', 'log'));
        var sub = el('span', 'sub');
        sub.appendChild(self.list(n.b));
        e.appendChild(sub);
        e.appendChild(openParen());
        var lb = el('span', 'groupbody');
        lb.appendChild(self.list(n.a));
        e.appendChild(lb);
        e.appendChild(closeParen());
        return e;
      }
    }
    return el('span', 'ch', '?');
  };

  var FN_LABELS = {
    'sin⁻¹': 'sin⁻¹', 'cos⁻¹': 'cos⁻¹', 'tan⁻¹': 'tan⁻¹',
    'sinh⁻¹': 'sinh⁻¹', 'cosh⁻¹': 'cosh⁻¹', 'tanh⁻¹': 'tanh⁻¹',
    'e^': 'e^', '10^': '10^', 'Ran#': 'Ran#', 'RanInt': 'RanInt#',
    'DotP': 'DotProduct', 'UnitV': 'UnitVector', 'nroot': '√'
  };

  function fnLabel(f) { return FN_LABELS[f] || f; }

  /**
   * Render a node list into a fresh element. The top level shows no hollow
   * placeholder box — an empty entry line is simply a blinking cursor, the
   * way the hardware starts up.
   */
  function render(list, cursor) {
    var r = new Renderer(cursor);
    var e = r.list(list, { placeholder: false });
    e.__cursorEl = r.cursorEl;
    return e;
  }

  CW.Render = { render: render, Renderer: Renderer, el: el, fnLabel: fnLabel, GLYPH: GLYPH };

})(typeof self !== 'undefined' ? self : globalThis);
