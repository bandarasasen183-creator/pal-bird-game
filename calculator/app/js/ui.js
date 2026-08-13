/*
 * ui.js — the shell: state, the screen stack, the status line and the generic
 * menu screens that SETTINGS, CATALOG, TOOLS, VARIABLE and FORMAT are built
 * from.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var Render = CW.Render;
  var el = Render.el;
  var Expr = CW.Expr;
  var Num = CW.Num;

  /* ------------------------------------------------------------------ *
   * machine state
   * ------------------------------------------------------------------ */

  var Machine = {
    settings: null,
    vars: {},
    vectors: { VctA: [0, 0, 0], VctB: [0, 0, 0], VctC: [0, 0, 0], VctD: [0, 0, 0] },
    vectorDims: { VctA: 3, VctB: 3, VctC: 3, VctD: 3 },
    defs: { f: null, g: null },
    ans: null,
    preAns: null,
    shift: false,
    stack: [],
    lcdEl: null,
    statusEl: null,
    off: false,

    init: function (lcd, status) {
      this.lcdEl = lcd;
      this.statusEl = status;
      this.settings = JSON.parse(JSON.stringify(CW.Format.DEFAULTS));
      this.load();
      'ABCDEF'.split('').concat(['x', 'y', 'z']).forEach(function (k) {
        if (!Machine.vars[k]) Machine.vars[k] = Num.num(0);
      });
      this.ans = this.ans || Num.num(0);
      this.preAns = this.preAns || Num.num(0);
    },

    /* persistence -------------------------------------------------- */

    save: function () {
      try {
        var vars = {};
        for (var k in this.vars) vars[k] = Num.reOf(this.vars[k]);
        localStorage.setItem('fx8200', JSON.stringify({
          settings: this.settings,
          vars: vars,
          vectors: this.vectors,
          vectorDims: this.vectorDims,
          defs: {
            f: this.defs.f ? Expr.toText(this.defs.f) : null,
            g: this.defs.g ? Expr.toText(this.defs.g) : null
          },
          defsRaw: { f: this.defs.f, g: this.defs.g },
          stat: CW.Apps && CW.Apps.statData ? CW.Apps.statData() : null,
          table: CW.Apps && CW.Apps.tableState ? CW.Apps.tableState() : null
        }));
      } catch (e) { /* private mode: just keep going */ }
    },

    load: function () {
      try {
        var raw = localStorage.getItem('fx8200');
        if (!raw) return;
        var d = JSON.parse(raw);
        if (d.settings) this.settings = Object.assign(this.settings, d.settings);
        if (d.vars) for (var k in d.vars) this.vars[k] = Num.num(d.vars[k]);
        if (d.vectors) this.vectors = d.vectors;
        if (d.vectorDims) this.vectorDims = d.vectorDims;
        if (d.defsRaw) this.defs = { f: d.defsRaw.f, g: d.defsRaw.g };
        this.restored = d;
      } catch (e) { /* ignore corrupt storage */ }
    },

    /* screen stack -------------------------------------------------- */

    top: function () { return this.stack[this.stack.length - 1]; },

    push: function (screen) {
      this.stack.push(screen);
      if (screen.onEnter) screen.onEnter(this);
      this.paint();
    },

    pop: function () {
      if (this.stack.length <= 1) return false;
      var s = this.stack.pop();
      if (s.onExit) s.onExit(this);
      var t = this.top();
      if (t && t.onReturn) t.onReturn(this);
      this.paint();
      return true;
    },

    popTo: function (screen) {
      while (this.stack.length > 1 && this.top() !== screen) this.stack.pop();
      this.paint();
    },

    setApp: function (screen) {
      this.stack = [screen];
      if (screen.onEnter) screen.onEnter(this);
      this.paint();
    },

    /* evaluation context ------------------------------------------- */

    ctx: function (extra) {
      var nf = this.settings.numberFormat;
      return new CW.Eval.Ctx(Object.assign({
        angle: this.settings.angle,
        vars: this.vars,
        ans: this.ans,
        preAns: this.preAns,
        complex: !!(this.top() && this.top().complexMode),
        defs: this.defs,
        vectors: this.vectors,
        fixDigits: nf.mode === 'Fix' ? nf.value : null
      }, extra || {}));
    },

    /* painting ------------------------------------------------------ */

    paint: function () {
      if (!this.lcdEl) return;
      var screen = this.top();
      this.lcdEl.innerHTML = '';
      this.statusEl.innerHTML = '';

      if (this.off) {
        this.lcdEl.parentElement.style.opacity = '0.35';
        return;
      }
      this.lcdEl.parentElement.style.opacity = '1';

      var plane = el('div', 'lcd-plane');
      var content = screen && screen.render ? screen.render(this) : el('div');
      plane.appendChild(content);
      this.lcdEl.appendChild(plane);

      this.paintStatus(screen);

      // keep the cursor (or the selected row) inside the visible area
      var focus = plane.querySelector('.cursor') || plane.querySelector('.sel');
      if (focus) {
        var pr = this.lcdEl.getBoundingClientRect();
        var fr = focus.getBoundingClientRect();
        var dy = 0, dx = 0;
        if (fr.bottom > pr.bottom) dy = pr.bottom - fr.bottom - 1;
        else if (fr.top < pr.top) dy = pr.top - fr.top + 1;
        if (fr.right > pr.right) dx = pr.right - fr.right - 2;
        else if (fr.left < pr.left) dx = Math.min(0, pr.left - fr.left + 2);
        if (dy || dx) plane.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
      }
    },

    paintStatus: function (screen) {
      var s = this.settings;
      var bits = [];
      var appName = (screen && screen.statusName) || (this.stack[0] && this.stack[0].statusName) || '';
      var name = el('span', 'st-app', appName);
      this.statusEl.appendChild(name);
      this.statusEl.appendChild(el('span', 'spacer'));

      if (this.shift) bits.push(['⇧', true]);
      if (this.settings.inputOutput.indexOf('Math') === 0) bits.push(['Math', true]);
      bits.push([{ D: 'D', R: 'R', G: 'G' }[s.angle], true]);
      var nf = s.numberFormat;
      if (nf.mode === 'Fix') bits.push(['FIX' + nf.value, true]);
      if (nf.mode === 'Sci') bits.push(['SCI' + nf.value, true]);
      if (s.engineerSymbol) bits.push(['ENG', true]);
      if (screen && screen.statusExtra) {
        [].concat(screen.statusExtra(this)).forEach(function (b) { bits.push([b, true]); });
      }
      bits.forEach(function (b) {
        Machine.statusEl.appendChild(el('span', b[1] ? 'on' : '', b[0]));
      });
    },

    /* keys ---------------------------------------------------------- */

    press: function (key) {
      var shifted = this.shift;
      if (key !== 'shift') this.shift = false;

      if (this.off) {
        if (key === 'on') { this.off = false; this.paint(); }
        return;
      }

      if (key === 'shift') { this.shift = !shifted; this.paint(); return; }
      if (key === 'ac' && shifted) { this.off = true; this.paint(); return; }
      if (key === 'on') { this.paint(); return; }

      var screen = this.top();
      if (screen && screen.key && screen.key(key, shifted, this)) { this.save(); this.paint(); return; }

      if (this.globalKey(key, shifted)) { this.save(); this.paint(); return; }
      this.paint();
    },

    globalKey: function (key, shifted) {
      switch (key) {
        case 'home': CW.Apps.openHome(this); return true;
        case 'settings': this.push(CW.Screens.settings(this)); return true;
        case 'back': return this.pop();
        case 'catalog': this.push(CW.Screens.catalog(this)); return true;
        case 'tools': this.push(CW.Screens.tools(this)); return true;
        case 'variable': this.push(CW.Screens.variables(this)); return true;
        case 'function': this.push(CW.Screens.functionMenu(this)); return true;
      }
      return false;
    }
  };

  /* ------------------------------------------------------------------ *
   * generic screens
   * ------------------------------------------------------------------ */

  /**
   * A scrolling numbered list, the shape of every menu on the device.
   * items: [{label, value, action, disabled}]
   */
  function ListScreen(opts) {
    this.title = opts.title || '';
    this.items = opts.items || [];
    this.sel = opts.sel || 0;
    this.onSelect = opts.onSelect;
    this.statusName = opts.statusName;
    this.perPage = opts.perPage || 4;
    this.numbered = opts.numbered !== false;
    this.footer = opts.footer;
  }

  ListScreen.prototype.render = function (m) {
    var box = el('div');
    if (this.title) {
      var t = el('div', 'menu-title');
      t.appendChild(el('span', '', this.title));
      if (this.items.length > this.perPage) {
        t.appendChild(el('span', 'mt-page',
          (Math.floor(this.sel / this.perPage) + 1) + '/' +
          Math.ceil(this.items.length / this.perPage)));
      }
      box.appendChild(t);
    }
    var start = Math.floor(this.sel / this.perPage) * this.perPage;
    for (var i = start; i < Math.min(this.items.length, start + this.perPage); i++) {
      var it = this.items[i];
      var row = el('div', 'menu-item' + (i === this.sel ? ' sel' : ''));
      if (this.numbered) row.appendChild(el('span', 'menu-num', String(i + 1) + ':'));
      row.appendChild(el('span', '', it.label));
      if (it.value !== undefined && it.value !== null) {
        row.appendChild(el('span', 'mi-value', it.value));
      }
      box.appendChild(row);
    }
    if (this.footer) box.appendChild(el('div', 'line dim', this.footer));
    return box;
  };

  ListScreen.prototype.choose = function (i, m) {
    if (i < 0 || i >= this.items.length) return true;
    this.sel = i;
    var it = this.items[i];
    if (it.disabled) return true;
    if (it.action) it.action(m, this);
    else if (this.onSelect) this.onSelect(i, it, m, this);
    return true;
  };

  ListScreen.prototype.key = function (k, shifted, m) {
    switch (k) {
      case 'up': this.sel = (this.sel - 1 + this.items.length) % this.items.length; return true;
      case 'down': this.sel = (this.sel + 1) % this.items.length; return true;
      case 'pgup': this.sel = Math.max(0, this.sel - this.perPage); return true;
      case 'pgdn': this.sel = Math.min(this.items.length - 1, this.sel + this.perPage); return true;
      case 'left': this.sel = Math.max(0, this.sel - this.perPage); return true;
      case 'right': this.sel = Math.min(this.items.length - 1, this.sel + this.perPage); return true;
      case 'ok': case 'exe': return this.choose(this.sel, m);
      case 'ac': case 'back': m.pop(); return true;
    }
    if (this.numbered && /^[1-9]$/.test(k)) {
      var idx = parseInt(k, 10) - 1;
      var start = Math.floor(this.sel / this.perPage) * this.perPage;
      if (this.items.length <= 9 && !this.pagedNumbers) return this.choose(idx, m);
      return this.choose(start + idx, m);
    }
    return false;
  };

  /** A one-off message with an OK/AC dismiss. */
  function MessageScreen(lines, opts) {
    opts = opts || {};
    this.lines = [].concat(lines);
    this.statusName = opts.statusName;
    this.onDismiss = opts.onDismiss;
  }

  MessageScreen.prototype.render = function () {
    var box = el('div');
    this.lines.forEach(function (l) { box.appendChild(el('div', 'line', l)); });
    return box;
  };

  MessageScreen.prototype.key = function (k, shifted, m) {
    if (k === 'ac' || k === 'back' || k === 'ok' || k === 'exe') {
      m.pop();
      if (this.onDismiss) this.onDismiss(m);
      return true;
    }
    return true;   // swallow everything else, like a modal
  };

  /**
   * A single-value editor used for table ranges, distribution parameters,
   * variable stores and vector components.
   */
  function ValueEditor(opts) {
    this.title = opts.title;
    this.fields = opts.fields;         // [{label, get, set}]
    this.sel = 0;
    this.onDone = opts.onDone;
    this.statusName = opts.statusName;
    this.editing = null;
    this.cursor = null;
    this.buffer = null;
    this.footer = opts.footer;
  }

  ValueEditor.prototype.startEdit = function (seed) {
    this.buffer = seed ? Expr.fromText(seed) : [];
    this.cursor = new Expr.Cursor(this.buffer);
    this.cursor.toEnd();
    this.editing = this.sel;
  };

  ValueEditor.prototype.render = function (m) {
    var box = el('div');
    if (this.title) {
      var t = el('div', 'menu-title');
      t.appendChild(el('span', '', this.title));
      box.appendChild(t);
    }
    for (var i = 0; i < this.fields.length; i++) {
      var f = this.fields[i];
      var row = el('div', 'menu-item' + (i === this.sel && this.editing === null ? ' sel' : ''));
      row.appendChild(el('span', '', f.label + ':'));
      var val = el('span', 'mi-value');
      if (this.editing === i) {
        val.appendChild(CW.Render.render(this.buffer, this.cursor));
      } else {
        val.appendChild(document.createTextNode(f.get(m)));
      }
      row.appendChild(val);
      box.appendChild(row);
    }
    if (this.footer) box.appendChild(el('div', 'line dim', this.footer));
    return box;
  };

  ValueEditor.prototype.commit = function (m) {
    if (this.editing === null) return true;
    var f = this.fields[this.editing];
    try {
      var v = Expr.isEmpty(this.buffer) ? null : CW.Eval.run(this.buffer, m.ctx());
      if (v !== null) f.set(Num.reOf(v), m);
    } catch (e) {
      m.push(new MessageScreen([e.msg || 'Syntax ERROR']));
      return true;
    }
    this.editing = null;
    this.buffer = null;
    this.cursor = null;
    if (this.sel < this.fields.length - 1) this.sel++;
    else if (this.onDone) this.onDone(m, this);
    return true;
  };

  ValueEditor.prototype.key = function (k, shifted, m) {
    if (this.editing !== null) {
      if (k === 'exe' || k === 'ok') return this.commit(m);
      if (k === 'ac') { this.editing = null; this.buffer = null; return true; }
      return CW.Keypad.edit(this.buffer, this.cursor, k, shifted, m);
    }
    switch (k) {
      case 'up': this.sel = (this.sel - 1 + this.fields.length) % this.fields.length; return true;
      case 'down': this.sel = (this.sel + 1) % this.fields.length; return true;
      case 'ok': case 'exe':
        // seed with what is already there, so EXE alone keeps the value
        this.startEdit(this.fields[this.sel].get(m));
        return true;
      case 'ac': case 'back': m.pop(); return true;
    }
    // typing a digit starts an edit straight away
    if (/^[0-9]$/.test(k) || k === 'dot' || k === 'sub') {
      this.startEdit('');
      return CW.Keypad.edit(this.buffer, this.cursor, k, shifted, m);
    }
    return false;
  };

  CW.UI = {
    Machine: Machine,
    ListScreen: ListScreen,
    MessageScreen: MessageScreen,
    ValueEditor: ValueEditor,
    el: el
  };

})(typeof self !== 'undefined' ? self : globalThis);
