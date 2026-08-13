/*
 * apps.js — the six calculator apps: Calculate, Statistics, Distribution,
 * Table, Complex and Vector, plus the HOME icon menu that picks between them.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var UI = CW.UI;
  var el = UI.el;
  var Expr = CW.Expr;
  var N = Expr.N;
  var Num = CW.Num;
  var Fmt = CW.Format;
  var Render = CW.Render;

  function msg(m, lines) { m.push(new UI.MessageScreen(lines)); }

  function safeEval(m, list, extra) {
    return CW.Eval.run(list, m.ctx(extra));
  }

  /* ================================================================== *
   * HOME
   * ================================================================== */

  var APP_LIST = [
    { id: 'calculate', name: 'Calculate', art: ['×÷', '+−'] },
    { id: 'statistics', name: 'Statistics', art: ['▁▄█▆'] },
    { id: 'distribution', name: 'Distribution', art: ['⌢'] },
    { id: 'table', name: 'Table', art: ['▤▤'] },
    { id: 'complex', name: 'Complex', art: ['i ∠'] },
    { id: 'vector', name: 'Vector', art: ['↗'] }
  ];

  function HomeScreen(sel) {
    this.sel = sel || 0;
    this.statusName = '';
  }

  HomeScreen.prototype.render = function () {
    var box = el('div');
    var grid = el('div', 'icons');
    APP_LIST.forEach(function (a, i) {
      var cell = el('div', 'icon' + (i === this.sel ? ' sel' : ''));
      var art = el('div', 'icon-art');
      a.art.forEach(function (line) { art.appendChild(el('div', '', line)); });
      cell.appendChild(art);
      cell.appendChild(el('div', 'icon-label', a.name));
      grid.appendChild(cell);
    }, this);
    box.appendChild(grid);
    return box;
  };

  HomeScreen.prototype.key = function (k, shifted, m) {
    var n = APP_LIST.length;
    switch (k) {
      case 'left': this.sel = (this.sel + n - 1) % n; return true;
      case 'right': this.sel = (this.sel + 1) % n; return true;
      case 'up': this.sel = (this.sel + n - 3) % n; return true;
      case 'down': this.sel = (this.sel + 3) % n; return true;
      case 'ok': case 'exe': openApp(m, APP_LIST[this.sel].id); return true;
      case 'ac': return true;
    }
    if (/^[1-6]$/.test(k)) { openApp(m, APP_LIST[parseInt(k, 10) - 1].id); return true; }
    return false;
  };

  function openHome(m) {
    var cur = m.stack[0];
    var idx = 0;
    APP_LIST.forEach(function (a, i) { if (cur && cur.appId === a.id) idx = i; });
    m.setApp(new HomeScreen(idx));
  }

  function openApp(m, id) {
    switch (id) {
      case 'calculate': m.setApp(new CalcScreen(false)); break;
      case 'complex': m.setApp(new CalcScreen(true)); break;
      case 'table': m.setApp(new TableScreen()); break;
      case 'statistics': m.setApp(new StatScreen()); break;
      case 'distribution': m.setApp(new DistScreen()); break;
      case 'vector': m.setApp(new VectorScreen()); break;
    }
  }

  /* ================================================================== *
   * Calculate / Complex
   * ================================================================== */

  function CalcScreen(complex) {
    this.appId = complex ? 'complex' : 'calculate';
    this.statusName = complex ? 'Complex' : 'Calculate';
    this.complexMode = !!complex;
    this.input = [];
    this.cursor = new Expr.Cursor(this.input);
    this.history = [];
    this.result = null;         // {value, nodes, decimal}
    this.entered = false;
    this.scroll = 0;
    this.error = null;
  }

  CalcScreen.prototype.statusExtra = function () {
    return this.complexMode ? ['i'] : [];
  };

  CalcScreen.prototype.reset = function () {
    this.input = [];
    this.cursor = new Expr.Cursor(this.input);
    this.result = null;
    this.entered = false;
    this.error = null;
  };

  CalcScreen.prototype.render = function (m) {
    var box = el('div');
    // While the answer for the current entry is on screen, that entry is
    // drawn below — don't also draw it in the history above.
    var end = this.history.length - ((this.entered && this.result) ? 1 : 0);
    var start = Math.max(0, end - 2);
    for (var i = start; i < end; i++) {
      var h = this.history[i];
      var ln = el('div', 'line entry dim');
      ln.appendChild(Render.render(h.input, null));
      box.appendChild(ln);
      var rl = el('div', 'line right dim');
      rl.appendChild(Render.render(h.nodes, null));
      box.appendChild(rl);
    }
    if (end > start && end > 0) box.appendChild(el('div', 'hr'));

    var inLine = el('div', 'line');
    inLine.appendChild(Render.render(this.input, this.entered ? null : this.cursor));
    box.appendChild(inLine);

    if (this.error) {
      box.appendChild(el('div', 'line right', this.error));
    } else if (this.result) {
      var out = el('div', 'line right');
      out.appendChild(Render.render(this.result.nodes, null));
      box.appendChild(out);
    }
    return box;
  };

  CalcScreen.prototype.evaluate = function (m, forceDecimal) {
    if (Expr.isEmpty(this.input)) return true;
    try {
      var v = safeEval(m, this.input);
      this.error = null;
      this.result = {
        value: v,
        nodes: Fmt.valueToNodes(v, m.settings, forceDecimal),
        decimal: !!forceDecimal,
        formatIndex: 0
      };
      if (v && v.re !== undefined) {
        m.preAns = m.ans;
        m.ans = v;
      }
      this.history.push({
        input: Expr.clone(this.input),
        nodes: this.result.nodes,
        value: v
      });
      if (this.history.length > 30) this.history.shift();
      this.entered = true;
    } catch (e) {
      this.error = e.msg || 'Syntax ERROR';
      this.result = null;
      this.entered = true;
    }
    return true;
  };

  CalcScreen.prototype.startFresh = function () {
    if (!this.entered) return;
    this.input = [];
    this.cursor = new Expr.Cursor(this.input);
    this.result = null;
    this.error = null;
    this.entered = false;
  };

  CalcScreen.prototype.key = function (k, shifted, m) {
    if (k === 'exe' && !shifted) return this.evaluate(m, false);
    if (k === 'exe' && shifted) return this.evaluate(m, true);       // the approx key
    if (k === 'ok') return this.evaluate(m, false);

    if (k === 'ac') { this.reset(); return true; }

    if (k === 'format') {
      if (this.result) { CW.Screens.formatMenu(m, this); return true; }
      return true;
    }

    if (k === 'up') {
      if (!this.entered && this.cursor && this.cursor.vertical(-1)) return true;
      if (this.history.length) {
        var last = this.history[this.history.length - 1];
        this.input = Expr.clone(last.input);
        this.cursor = new Expr.Cursor(this.input);
        this.cursor.toEnd();
        this.entered = false;
        this.result = null;
        this.error = null;
      }
      return true;
    }
    if (k === 'down') {
      if (!this.entered && this.cursor && this.cursor.vertical(1)) return true;
      return true;
    }

    if (k === 'left' || k === 'right') {
      // going back into the expression after EXE: the answer moves up into
      // the history and the cursor returns to the entry line
      if (this.entered) { this.entered = false; this.result = null; this.error = null; }
      return CW.Keypad.edit(this.input, this.cursor, k, shifted, m);
    }

    // Typing an operator straight after an answer continues from it, which is
    // how the hardware turns "5" into "Ans+..." without you asking.
    if (this.entered && this.result && CONTINUE_KEYS[k] && !shifted) {
      this.input = [N.ch('Ans')];
      this.cursor = new Expr.Cursor(this.input);
      this.cursor.toEnd();
      this.entered = false;
      this.result = null;
      return CW.Keypad.edit(this.input, this.cursor, k, shifted, m, this);
    }

    if (CW.Keypad.isInputKey(k, shifted)) this.startFresh();
    return CW.Keypad.edit(this.input, this.cursor, k, shifted, m, this);
  };

  var CONTINUE_KEYS = { add: 1, sub: 1, mul: 1, div: 1, pow: 1, sq: 1, frac: 1 };

  /* ================================================================== *
   * Table
   * ================================================================== */

  var tableRange = { start: 1, end: 5, step: 1 };

  function TableScreen() {
    this.appId = 'table';
    this.statusName = 'Table';
    this.rows = null;
    this.sel = { r: 0, c: 0 };
    this.stage = 'define';
  }

  TableScreen.prototype.onEnter = function (m) {
    if (!this.rows) this.defineF(m);
  };

  TableScreen.prototype.onReturn = function (m) {
    if (this.pending) { var p = this.pending; this.pending = null; p(m); }
  };

  TableScreen.prototype.defineF = function (m) {
    var self = this;
    m.push(new ExprPrompt('f(x)=', m.defs.f, function (list, mm) {
      m.defs.f = list;
      if (m.settings.tableType === 'fg') {
        mm.push(new ExprPrompt('g(x)=', m.defs.g, function (l2, m2) {
          m.defs.g = l2;
          self.askRange(m2);
        }));
      } else {
        self.askRange(mm);
      }
    }));
  };

  TableScreen.prototype.askRange = function (m) {
    var self = this;
    m.popTo(self);
    m.push(new UI.ValueEditor({
      title: 'Table Range',
      statusName: 'Table',
      fields: [
        { label: 'Start', get: function () { return String(tableRange.start); }, set: function (v) { tableRange.start = v; } },
        { label: 'End', get: function () { return String(tableRange.end); }, set: function (v) { tableRange.end = v; } },
        { label: 'Step', get: function () { return String(tableRange.step); }, set: function (v) { tableRange.step = v; } }
      ],
      onDone: function (mm) {
        mm.popTo(self);
        self.build(mm);
      }
    }));
  };

  TableScreen.prototype.build = function (m) {
    var rows = [];
    var a = tableRange.start, b = tableRange.end, s = tableRange.step;
    if (s === 0 || (b - a) / s < 0) { msg(m, ['Range ERROR']); return; }
    var count = Math.floor((b - a) / s + 1e-9) + 1;
    if (count > 45) { count = 45; }
    for (var i = 0; i < count; i++) {
      var x = a + i * s;
      rows.push({ x: x, f: this.calc(m, 'f', x), g: m.settings.tableType === 'fg' ? this.calc(m, 'g', x) : null });
    }
    this.rows = rows;
    this.sel = { r: 0, c: 0 };
  };

  TableScreen.prototype.calc = function (m, which, x) {
    var def = m.defs[which];
    if (!def || !def.length) return null;
    try {
      var ctx = m.ctx();
      ctx.vars = Object.assign({}, m.vars);
      ctx.vars.x = Num.num(x);
      return CW.Eval.run(def, ctx);
    } catch (e) {
      return { error: e.msg || 'ERROR' };
    }
  };

  TableScreen.prototype.render = function (m) {
    var box = el('div');
    if (!this.rows) {
      box.appendChild(el('div', 'line dim', 'Define f(x) to build a table'));
      return box;
    }
    var cols = ['x', 'f(x)'];
    if (m.settings.tableType === 'fg') cols.push('g(x)');
    var table = el('div', 'grid-table');
    var head = el('div', 'grid-row');
    cols.forEach(function (c) { head.appendChild(el('div', 'grid-cell head', c)); });
    table.appendChild(head);

    var perPage = 3;
    var start = Math.max(0, Math.min(this.sel.r - 1, this.rows.length - perPage));
    if (start < 0) start = 0;
    for (var i = start; i < Math.min(this.rows.length, start + perPage); i++) {
      var r = this.rows[i];
      var tr = el('div', 'grid-row');
      tr.appendChild(cell(String(i + 1) + ':' + short(r.x, m), i === this.sel.r && this.sel.c === 0));
      tr.appendChild(cell(valText(r.f, m), i === this.sel.r && this.sel.c === 1));
      if (cols.length === 3) tr.appendChild(cell(valText(r.g, m), i === this.sel.r && this.sel.c === 2));
      table.appendChild(tr);
    }
    box.appendChild(table);
    return box;
  };

  function cell(text, sel) {
    return el('div', 'grid-cell' + (sel ? ' sel' : ''), text);
  }

  function short(v, m) {
    return Fmt.numberToString(v, m.settings).slice(0, 9);
  }

  function valText(v, m) {
    if (!v) return '';
    if (v.error) return v.error;
    return Expr.toText(Fmt.valueToNodes(v, m.settings)).slice(0, 10);
  }

  TableScreen.prototype.key = function (k, shifted, m) {
    if (!this.rows) {
      if (k === 'ac') { this.defineF(m); return true; }
      return true;
    }
    var cols = m.settings.tableType === 'fg' ? 3 : 2;
    switch (k) {
      case 'up': this.sel.r = Math.max(0, this.sel.r - 1); return true;
      case 'down': this.sel.r = Math.min(this.rows.length - 1, this.sel.r + 1); return true;
      case 'left': this.sel.c = Math.max(0, this.sel.c - 1); return true;
      case 'right': this.sel.c = Math.min(cols - 1, this.sel.c + 1); return true;
      case 'pgup': this.sel.r = Math.max(0, this.sel.r - 3); return true;
      case 'pgdn': this.sel.r = Math.min(this.rows.length - 1, this.sel.r + 3); return true;
      case 'ac': this.rows = null; this.defineF(m); return true;
    }
    return false;
  };

  /** A full-width expression editor used for "f(x)=" style prompts. */
  function ExprPrompt(label, seed, onDone) {
    this.label = label;
    this.list = seed ? Expr.clone(seed) : [];
    this.cursor = new Expr.Cursor(this.list);
    this.cursor.toEnd();
    this.onDone = onDone;
    this.statusName = label;
  }

  ExprPrompt.prototype.render = function () {
    var box = el('div');
    var line = el('div', 'line');
    line.appendChild(el('span', '', this.label));
    line.appendChild(Render.render(this.list, this.cursor));
    box.appendChild(line);
    return box;
  };

  ExprPrompt.prototype.key = function (k, shifted, m) {
    if (k === 'exe' || k === 'ok') {
      if (Expr.isEmpty(this.list)) return true;
      var saved = this.onDone;
      m.pop();
      saved(Expr.clone(this.list), m);
      return true;
    }
    if (k === 'ac') { this.list.length = 0; this.cursor = new Expr.Cursor(this.list); return true; }
    return CW.Keypad.edit(this.list, this.cursor, k, shifted, m);
  };

  /* ================================================================== *
   * Statistics
   * ================================================================== */

  var STAT_TYPES = [
    { id: '1var', label: '1-Variable', cols: ['x'] },
    { id: 'linear', label: 'y=a+bx', cols: ['x', 'y'] },
    { id: 'quad', label: 'y=a+bx+cx²', cols: ['x', 'y'] },
    { id: 'log', label: 'y=a+b·ln(x)', cols: ['x', 'y'] },
    { id: 'eexp', label: 'y=a·e^(bx)', cols: ['x', 'y'] },
    { id: 'abexp', label: 'y=a·b^x', cols: ['x', 'y'] },
    { id: 'power', label: 'y=a·x^b', cols: ['x', 'y'] },
    { id: 'inverse', label: 'y=a+b/x', cols: ['x', 'y'] }
  ];

  var statStore = { type: '1var', rows: [] };

  function StatScreen() {
    this.appId = 'statistics';
    this.statusName = 'Statistics';
    this.sel = { r: 0, c: 0 };
    this.editing = null;
    this.buffer = null;
    this.cursor = null;
  }

  StatScreen.prototype.onEnter = function (m) {
    if (!statStore.rows.length && !this.picked) {
      this.picked = true;
      CW.Screens.statType(m, this);
    }
  };

  StatScreen.prototype.columns = function (m) {
    var t = typeById(statStore.type);
    var cols = t.cols.slice();
    if (m.settings.statFrequency) cols.push('Freq');
    return cols;
  };

  function typeById(id) {
    for (var i = 0; i < STAT_TYPES.length; i++) if (STAT_TYPES[i].id === id) return STAT_TYPES[i];
    return STAT_TYPES[0];
  }

  StatScreen.prototype.render = function (m) {
    var cols = this.columns(m);
    var box = el('div');
    var table = el('div', 'grid-table');
    var head = el('div', 'grid-row');
    head.appendChild(el('div', 'grid-cell head', ''));
    cols.forEach(function (c) { head.appendChild(el('div', 'grid-cell head', c)); });
    table.appendChild(head);

    var rows = statStore.rows;
    var perPage = 3;
    var start = Math.max(0, Math.min(this.sel.r - 1, rows.length - perPage + 1));
    if (start < 0) start = 0;
    for (var i = start; i < Math.min(rows.length + 1, start + perPage); i++) {
      var tr = el('div', 'grid-row');
      tr.appendChild(el('div', 'grid-cell head', String(i + 1)));
      for (var c = 0; c < cols.length; c++) {
        var isSel = (i === this.sel.r && c === this.sel.c);
        var text = '';
        if (this.editing && isSel) {
          var cellEl = el('div', 'grid-cell sel');
          cellEl.appendChild(Render.render(this.buffer, this.cursor));
          tr.appendChild(cellEl);
          continue;
        }
        var row = rows[i];
        if (row) {
          var v = row[c];
          text = (v === undefined || v === null) ? '' : Fmt.numberToString(v, m.settings);
        }
        tr.appendChild(cell(text, isSel));
      }
      table.appendChild(tr);
    }
    box.appendChild(table);
    box.appendChild(el('div', 'line dim', typeById(statStore.type).label + '   TOOLS for results'));
    return box;
  };

  StatScreen.prototype.setCell = function (m, value) {
    var cols = this.columns(m).length;
    while (statStore.rows.length <= this.sel.r) {
      var blank = [];
      for (var i = 0; i < cols; i++) blank.push(i === cols - 1 && m.settings.statFrequency ? 1 : 0);
      statStore.rows.push(blank);
    }
    statStore.rows[this.sel.r][this.sel.c] = value;
  };

  StatScreen.prototype.key = function (k, shifted, m) {
    var cols = this.columns(m).length;
    if (this.editing) {
      if (k === 'exe' || k === 'ok' || k === 'down') {
        try {
          var v = Expr.isEmpty(this.buffer) ? 0 : Num.reOf(safeEval(m, this.buffer));
          this.setCell(m, v);
          this.editing = null;
          this.sel.r++;
        } catch (e) { msg(m, [e.msg || 'Syntax ERROR']); }
        return true;
      }
      if (k === 'ac') { this.editing = null; return true; }
      return CW.Keypad.edit(this.buffer, this.cursor, k, shifted, m);
    }

    switch (k) {
      case 'up': this.sel.r = Math.max(0, this.sel.r - 1); return true;
      case 'down': this.sel.r = Math.min(statStore.rows.length, this.sel.r + 1); return true;
      case 'left': this.sel.c = Math.max(0, this.sel.c - 1); return true;
      case 'right': this.sel.c = Math.min(cols - 1, this.sel.c + 1); return true;
      case 'del':
        if (statStore.rows[this.sel.r]) {
          statStore.rows.splice(this.sel.r, 1);
          this.sel.r = Math.min(this.sel.r, statStore.rows.length);
        }
        return true;
      case 'ac': return true;
      case 'exe': case 'ok':
        this.editing = true;
        this.buffer = [];
        this.cursor = new Expr.Cursor(this.buffer);
        return true;
    }
    if (CW.Keypad.isInputKey(k, shifted)) {
      this.editing = true;
      this.buffer = [];
      this.cursor = new Expr.Cursor(this.buffer);
      return CW.Keypad.edit(this.buffer, this.cursor, k, shifted, m);
    }
    return false;
  };

  /* statistics maths ------------------------------------------------ */

  function statData(m) {
    var freq = m && m.settings.statFrequency;
    var t = typeById(statStore.type);
    var xs = [], ys = [], fs = [];
    statStore.rows.forEach(function (r) {
      if (!r) return;
      var f = freq ? (r[t.cols.length] === undefined ? 1 : r[t.cols.length]) : 1;
      if (f <= 0) return;
      xs.push(r[0] || 0);
      if (t.cols.length > 1) ys.push(r[1] || 0);
      fs.push(f);
    });
    return { xs: xs, ys: ys, fs: fs, twoVar: t.cols.length > 1 };
  }

  function sums(d) {
    var n = 0, sx = 0, sxx = 0, sy = 0, syy = 0, sxy = 0, sxxx = 0, sxxxx = 0, sxxy = 0;
    for (var i = 0; i < d.xs.length; i++) {
      var f = d.fs[i], x = d.xs[i], y = d.ys[i] || 0;
      n += f; sx += f * x; sxx += f * x * x;
      sxxx += f * x * x * x; sxxxx += f * x * x * x * x;
      sy += f * y; syy += f * y * y; sxy += f * x * y; sxxy += f * x * x * y;
    }
    return { n: n, sx: sx, sxx: sxx, sy: sy, syy: syy, sxy: sxy, sxxx: sxxx, sxxxx: sxxxx, sxxy: sxxy };
  }

  function expand(d) {
    var out = [];
    for (var i = 0; i < d.xs.length; i++) {
      for (var k = 0; k < Math.round(d.fs[i]); k++) out.push(d.xs[i]);
    }
    return out.sort(function (a, b) { return a - b; });
  }

  function medianOf(a) {
    if (!a.length) return NaN;
    var mid = Math.floor(a.length / 2);
    return a.length % 2 ? a[mid] : (a[mid - 1] + a[mid]) / 2;
  }

  function quartiles(sorted) {
    var n = sorted.length;
    if (!n) return { q1: NaN, med: NaN, q3: NaN };
    var mid = Math.floor(n / 2);
    var lower = sorted.slice(0, mid);
    var upper = n % 2 ? sorted.slice(mid + 1) : sorted.slice(mid);
    return { q1: medianOf(lower), med: medianOf(sorted), q3: medianOf(upper) };
  }

  function regression(d) {
    var type = statStore.type;
    var pts = [];
    for (var i = 0; i < d.xs.length; i++) {
      pts.push({ x: d.xs[i], y: d.ys[i], f: d.fs[i] });
    }
    function fit(mapX, mapY) {
      var n = 0, sx = 0, sy = 0, sxx = 0, syy = 0, sxy = 0;
      for (var i = 0; i < pts.length; i++) {
        var X = mapX(pts[i].x), Y = mapY(pts[i].y), f = pts[i].f;
        if (!isFinite(X) || !isFinite(Y)) return null;
        n += f; sx += f * X; sy += f * Y; sxx += f * X * X; syy += f * Y * Y; sxy += f * X * Y;
      }
      var den = n * sxx - sx * sx;
      if (!den) return null;
      var b = (n * sxy - sx * sy) / den;
      var a = (sy - b * sx) / n;
      var r = (n * sxy - sx * sy) / Math.sqrt(den * (n * syy - sy * sy));
      return { a: a, b: b, r: r };
    }
    var id = function (v) { return v; };
    switch (type) {
      case 'linear': return fit(id, id);
      case 'log': return fit(Math.log, id);
      case 'eexp': {
        var f1 = fit(id, Math.log);
        return f1 ? { a: Math.exp(f1.a), b: f1.b, r: f1.r } : null;
      }
      case 'abexp': {
        var f2 = fit(id, Math.log);
        return f2 ? { a: Math.exp(f2.a), b: Math.exp(f2.b), r: f2.r } : null;
      }
      case 'power': {
        var f3 = fit(Math.log, Math.log);
        return f3 ? { a: Math.exp(f3.a), b: f3.b, r: f3.r } : null;
      }
      case 'inverse': return fit(function (x) { return 1 / x; }, id);
      case 'quad': return quadFit(pts);
    }
    return null;
  }

  function quadFit(pts) {
    var n = 0, s = [0, 0, 0, 0, 0], t = [0, 0, 0];
    for (var i = 0; i < pts.length; i++) {
      var x = pts[i].x, y = pts[i].y, f = pts[i].f;
      n += f;
      for (var p = 1; p <= 4; p++) s[p] += f * Math.pow(x, p);
      t[0] += f * y; t[1] += f * x * y; t[2] += f * x * x * y;
    }
    var A = [
      [n, s[1], s[2], t[0]],
      [s[1], s[2], s[3], t[1]],
      [s[2], s[3], s[4], t[2]]
    ];
    var sol = gauss(A);
    if (!sol) return null;
    return { a: sol[0], b: sol[1], c: sol[2] };
  }

  function gauss(A) {
    var n = A.length;
    for (var i = 0; i < n; i++) {
      var p = i;
      for (var r = i + 1; r < n; r++) if (Math.abs(A[r][i]) > Math.abs(A[p][i])) p = r;
      if (Math.abs(A[p][i]) < 1e-12) return null;
      var tmp = A[i]; A[i] = A[p]; A[p] = tmp;
      for (var r2 = 0; r2 < n; r2++) {
        if (r2 === i) continue;
        var f = A[r2][i] / A[i][i];
        for (var c = i; c <= n; c++) A[r2][c] -= f * A[i][c];
      }
    }
    var out = [];
    for (var k = 0; k < n; k++) out.push(A[k][n] / A[k][k]);
    return out;
  }

  /** The named statistics variables, as the CATALOG exposes them. */
  function statVars(m) {
    var d = statData(m);
    var S = sums(d);
    var n = S.n;
    var xbar = S.sx / n;
    var varp = S.sxx / n - xbar * xbar;
    var vars = {
      'n': n,
      'Σx': S.sx,
      'Σx²': S.sxx,
      'x̄': xbar,
      'σx': Math.sqrt(Math.max(0, varp)),
      'sx': n > 1 ? Math.sqrt(Math.max(0, (S.sxx - n * xbar * xbar) / (n - 1))) : NaN
    };
    var sorted = expand(d);
    var q = quartiles(sorted);
    vars['minX'] = sorted.length ? sorted[0] : NaN;
    vars['maxX'] = sorted.length ? sorted[sorted.length - 1] : NaN;
    vars['Q1'] = q.q1; vars['Med'] = q.med; vars['Q3'] = q.q3;

    if (d.twoVar) {
      var ybar = S.sy / n;
      vars['Σy'] = S.sy; vars['Σy²'] = S.syy; vars['Σxy'] = S.sxy;
      vars['ȳ'] = ybar;
      vars['σy'] = Math.sqrt(Math.max(0, S.syy / n - ybar * ybar));
      vars['sy'] = n > 1 ? Math.sqrt(Math.max(0, (S.syy - n * ybar * ybar) / (n - 1))) : NaN;
      var reg = regression(d);
      if (reg) {
        vars['a'] = reg.a; vars['b'] = reg.b;
        if (reg.c !== undefined) vars['c'] = reg.c;
        if (reg.r !== undefined) { vars['r'] = reg.r; vars['r²'] = reg.r * reg.r; }
      }
    }
    return vars;
  }

  /* ================================================================== *
   * Distribution
   * ================================================================== */

  /** Regularised lower incomplete gamma, good to full double precision. */
  function gammp(a, x) {
    if (x < 0 || a <= 0) return NaN;
    if (x < a + 1) {
      var ap = a, sum = 1 / a, del = sum;
      for (var i = 1; i < 500; i++) {
        ap++; del *= x / ap; sum += del;
        if (Math.abs(del) < Math.abs(sum) * 1e-16) break;
      }
      return sum * Math.exp(-x + a * Math.log(x) - lgamma(a));
    }
    var b = x + 1 - a, c = 1e300, d = 1 / b, h = d;
    for (var j = 1; j < 500; j++) {
      var an = -j * (j - a);
      b += 2; d = an * d + b; if (Math.abs(d) < 1e-300) d = 1e-300;
      c = b + an / c; if (Math.abs(c) < 1e-300) c = 1e-300;
      d = 1 / d;
      var dl = d * c; h *= dl;
      if (Math.abs(dl - 1) < 1e-16) break;
    }
    return 1 - Math.exp(-x + a * Math.log(x) - lgamma(a)) * h;
  }

  var LG = [76.18009172947146, -86.50532032941677, 24.01409824083091,
    -1.231739572450155, 0.1208650973866179e-2, -0.5395239384953e-5];

  function lgamma(x) {
    var y = x, tmp = x + 5.5;
    tmp -= (x + 0.5) * Math.log(tmp);
    var ser = 1.000000000190015;
    for (var j = 0; j < 6; j++) ser += LG[j] / ++y;
    return -tmp + Math.log(2.5066282746310005 * ser / x);
  }

  function erf(x) {
    return x < 0 ? -gammp(0.5, x * x) : gammp(0.5, x * x);
  }

  function normalCdf(z) { return 0.5 * (1 + erf(z / Math.SQRT2)); }

  function normalPdf(x, mu, sd) {
    var z = (x - mu) / sd;
    return Math.exp(-0.5 * z * z) / (sd * Math.sqrt(2 * Math.PI));
  }

  /** Inverse standard normal (Acklam) refined with one Halley step. */
  function invNorm(p) {
    if (p <= 0 || p >= 1) return NaN;
    var a = [-3.969683028665376e+01, 2.209460984245205e+02, -2.759285104469687e+02,
      1.383577518672690e+02, -3.066479806614716e+01, 2.506628277459239e+00];
    var b = [-5.447609879822406e+01, 1.615858368580409e+02, -1.556989798598866e+02,
      6.680131188771972e+01, -1.328068155288572e+01];
    var c = [-7.784894002430293e-03, -3.223964580411365e-01, -2.400758277161838e+00,
      -2.549732539343734e+00, 4.374664141464968e+00, 2.938163982698783e+00];
    var d = [7.784695709041462e-03, 3.224671290700398e-01, 2.445134137142996e+00,
      3.754408661907416e+00];
    var plow = 0.02425, q, r, x;
    if (p < plow) {
      q = Math.sqrt(-2 * Math.log(p));
      x = (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
        ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
    } else if (p <= 1 - plow) {
      q = p - 0.5; r = q * q;
      x = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q /
        (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1);
    } else {
      q = Math.sqrt(-2 * Math.log(1 - p));
      x = -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
        ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
    }
    var e = normalCdf(x) - p;
    var u = e * Math.sqrt(2 * Math.PI) * Math.exp(x * x / 2);
    return x - u / (1 + x * u / 2);
  }

  function binomPd(x, n, p) {
    if (x < 0 || x > n || Math.round(x) !== x) return 0;
    var lc = lgamma(n + 1) - lgamma(x + 1) - lgamma(n - x + 1);
    if (p === 0) return x === 0 ? 1 : 0;
    if (p === 1) return x === n ? 1 : 0;
    return Math.exp(lc + x * Math.log(p) + (n - x) * Math.log(1 - p));
  }

  function binomCd(x, n, p) {
    var s = 0;
    for (var k = 0; k <= Math.floor(x); k++) s += binomPd(k, n, p);
    return Math.min(1, s);
  }

  function poissonPd(x, lam) {
    if (x < 0 || Math.round(x) !== x) return 0;
    return Math.exp(-lam + x * Math.log(lam) - lgamma(x + 1));
  }

  function poissonCd(x, lam) {
    var s = 0;
    for (var k = 0; k <= Math.floor(x); k++) s += poissonPd(k, lam);
    return Math.min(1, s);
  }

  var DIST_TYPES = [
    { id: 'binomPd', label: 'Binomial PD', fields: ['x', 'N', 'p'], listVar: 'x' },
    { id: 'binomCd', label: 'Binomial CD', fields: ['x', 'N', 'p'], listVar: 'x' },
    { id: 'poissonPd', label: 'Poisson PD', fields: ['x', 'λ'], listVar: 'x' },
    { id: 'poissonCd', label: 'Poisson CD', fields: ['x', 'λ'], listVar: 'x' },
    { id: 'normalPd', label: 'Normal PD', fields: ['x', 'σ', 'μ'], listVar: 'x' },
    { id: 'normalCd', label: 'Normal CD', fields: ['Lower', 'Upper', 'σ', 'μ'], listVar: null },
    { id: 'invNorm', label: 'Inverse Normal', fields: ['Area', 'σ', 'μ'], listVar: null }
  ];

  var distStore = { type: null, values: {}, result: null };

  function DistScreen() {
    this.appId = 'distribution';
    this.statusName = 'Distribution';
  }

  DistScreen.prototype.onEnter = function (m) {
    if (!distStore.type) CW.Screens.distType(m, this);
    else if (!distStore.result) this.askParams(m);
  };

  DistScreen.prototype.def = function () {
    for (var i = 0; i < DIST_TYPES.length; i++) if (DIST_TYPES[i].id === distStore.type) return DIST_TYPES[i];
    return DIST_TYPES[0];
  };

  DistScreen.prototype.askParams = function (m) {
    var self = this;
    var def = this.def();
    var fields = def.fields.map(function (f) {
      return {
        label: f,
        get: function () {
          var v = distStore.values[def.id + ':' + f];
          return v === undefined ? '' : String(v);
        },
        set: function (v) { distStore.values[def.id + ':' + f] = v; }
      };
    });
    m.push(new UI.ValueEditor({
      title: def.label,
      statusName: 'Distribution',
      fields: fields,
      onDone: function (mm) {
        mm.popTo(self);
        self.compute(mm);
      }
    }));
  };

  DistScreen.prototype.compute = function (m) {
    var def = this.def();
    var g = function (name) {
      var v = distStore.values[def.id + ':' + name];
      return v === undefined ? NaN : v;
    };
    var out;
    try {
      switch (def.id) {
        case 'binomPd': out = binomPd(g('x'), g('N'), g('p')); break;
        case 'binomCd': out = binomCd(g('x'), g('N'), g('p')); break;
        case 'poissonPd': out = poissonPd(g('x'), g('λ')); break;
        case 'poissonCd': out = poissonCd(g('x'), g('λ')); break;
        case 'normalPd': out = normalPdf(g('x'), g('μ'), g('σ')); break;
        case 'normalCd': {
          var sd = g('σ'), mu = g('μ');
          if (sd <= 0) throw new CW.CalcError('Math ERROR');
          out = normalCdf((g('Upper') - mu) / sd) - normalCdf((g('Lower') - mu) / sd);
          break;
        }
        case 'invNorm': {
          var a = g('Area');
          if (a <= 0 || a >= 1) throw new CW.CalcError('Math ERROR');
          out = invNorm(a) * g('σ') + g('μ');
          break;
        }
      }
    } catch (e) {
      msg(m, [e.msg || 'Math ERROR']);
      return;
    }
    if (!isFinite(out)) { msg(m, ['Math ERROR']); return; }
    distStore.result = out;
    m.ans = Num.num(out);
  };

  DistScreen.prototype.render = function (m) {
    var box = el('div');
    var def = this.def();
    box.appendChild(el('div', 'menu-title', def.label));
    if (distStore.result === null || distStore.result === undefined) {
      box.appendChild(el('div', 'line dim', 'Press = to enter values'));
      return box;
    }
    def.fields.forEach(function (f) {
      var v = distStore.values[def.id + ':' + f];
      box.appendChild(el('div', 'line dim', f + '=' + (v === undefined ? '' : v)));
    });
    var res = el('div', 'line right');
    res.appendChild(el('span', '', (def.id === 'invNorm' ? 'x=' : 'p=') +
      Fmt.numberToString(distStore.result, m.settings)));
    box.appendChild(res);
    return box;
  };

  DistScreen.prototype.key = function (k, shifted, m) {
    if (k === 'exe' || k === 'ok' || k === 'ac') { this.askParams(m); return true; }
    return false;
  };

  /* ================================================================== *
   * Vector
   * ================================================================== */

  function VectorScreen() {
    this.appId = 'vector';
    this.statusName = 'Vector';
    this.input = [];
    this.cursor = new Expr.Cursor(this.input);
    this.result = null;
    this.error = null;
    this.entered = false;
  }

  VectorScreen.prototype.onEnter = function (m) {
    if (!this.started) {
      this.started = true;
      CW.Screens.vectorDefine(m, this);
    }
  };

  VectorScreen.prototype.render = function (m) {
    var box = el('div');
    var names = ['VctA', 'VctB', 'VctC', 'VctD'];
    var defined = names.filter(function (n) { return m.vectorDims[n]; });
    box.appendChild(el('div', 'line dim', defined.map(function (n) {
      return n.slice(3) + '(' + m.vectorDims[n] + ')';
    }).join(' ')));

    var line = el('div', 'line');
    line.appendChild(Render.render(this.input, this.entered ? null : this.cursor));
    box.appendChild(line);
    if (this.error) box.appendChild(el('div', 'line right', this.error));
    else if (this.result) {
      var r = el('div', 'line right');
      r.appendChild(Render.render(this.result, null));
      box.appendChild(r);
    }
    return box;
  };

  VectorScreen.prototype.key = function (k, shifted, m) {
    if (k === 'exe' || k === 'ok') {
      if (Expr.isEmpty(this.input)) return true;
      try {
        var v = safeEval(m, this.input);
        this.result = Fmt.valueToNodes(v, m.settings);
        this.error = null;
        if (v && v.re !== undefined) { m.preAns = m.ans; m.ans = v; }
        this.entered = true;
      } catch (e) {
        this.error = e.msg || 'Syntax ERROR';
        this.result = null;
        this.entered = true;
      }
      return true;
    }
    if (k === 'ac') {
      this.input = [];
      this.cursor = new Expr.Cursor(this.input);
      this.result = null; this.error = null; this.entered = false;
      return true;
    }
    if (CW.Keypad.isInputKey(k, shifted) && this.entered) {
      this.input = [];
      this.cursor = new Expr.Cursor(this.input);
      this.result = null; this.error = null; this.entered = false;
    }
    return CW.Keypad.edit(this.input, this.cursor, k, shifted, m);
  };

  /* ================================================================== */

  CW.Apps = {
    openHome: openHome,
    openApp: openApp,
    HomeScreen: HomeScreen,
    CalcScreen: CalcScreen,
    TableScreen: TableScreen,
    StatScreen: StatScreen,
    DistScreen: DistScreen,
    VectorScreen: VectorScreen,
    ExprPrompt: ExprPrompt,
    STAT_TYPES: STAT_TYPES,
    DIST_TYPES: DIST_TYPES,
    statStore: statStore,
    distStore: distStore,
    tableRange: tableRange,
    statVars: statVars,
    statData: function () { return statStore; },
    tableState: function () { return tableRange; },
    dist: {
      normalCdf: normalCdf, normalPdf: normalPdf, invNorm: invNorm,
      binomPd: binomPd, binomCd: binomCd, poissonPd: poissonPd, poissonCd: poissonCd,
      erf: erf, lgamma: lgamma
    }
  };

})(typeof self !== 'undefined' ? self : globalThis);
