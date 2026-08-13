/*
 * keypad.js — the keys themselves: what is printed on them, what they insert,
 * and the shared editing routine every input screen uses.
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var Expr = CW.Expr;
  var N = Expr.N;

  /* ------------------------------------------------------------------ *
   * key faces
   * ------------------------------------------------------------------ */

  var ICONS = {
    home: '<svg class="icon-svg" viewBox="0 0 24 24"><path d="M12 3 2 12h3v9h6v-6h2v6h6v-9h3z"/></svg>',
    settings: '<svg class="icon-svg" viewBox="0 0 24 24"><path d="M3 6h11v2H3zm14 0h4v2h-4zM3 11h4v2H3zm7 0h11v2H10zM3 16h11v2H3zm14 0h4v2h-4z"/><circle cx="15.5" cy="7" r="2.4"/><circle cx="8.5" cy="12" r="2.4"/><circle cx="15.5" cy="17" r="2.4"/></svg>',
    back: '<svg class="icon-svg" viewBox="0 0 24 24"><path d="M9 5v3.6C4.9 9.4 2.5 12.3 2 17c1.9-3 4.4-4.3 7-4.3V16l7-5.5z"/></svg>',
    catalog: '<svg class="icon-svg" viewBox="0 0 24 24"><path d="M4 4h7v16H4zm9 0h7v16h-7zM6 7h3v1.4H6zm9 0h3v1.4h-3z"/></svg>',
    tools: '<svg class="icon-svg" viewBox="0 0 24 24"><circle cx="6" cy="12" r="2.2"/><circle cx="12" cy="12" r="2.2"/><circle cx="18" cy="12" r="2.2"/></svg>',
    shift: '<svg class="icon-svg" viewBox="0 0 24 24"><path d="M12 4 5 12h4v7h6v-7h4z"/></svg>',
    power: '<svg class="icon-svg" viewBox="0 0 24 24"><rect x="10.6" y="5" width="2.8" height="9" rx="1.2"/></svg>',
    up: chevron('M5 15 12 8l7 7'),
    down: chevron('M5 9l7 7 7-7'),
    prev: chevron('M15 5 8 12l7 7'),
    next: chevron('M9 5l7 7-7 7')
  };

  function chevron(d) {
    return '<svg class="icon-svg" viewBox="0 0 24 24"><path d="' + d +
      '" fill="none" stroke="currentColor" stroke-width="2.6" ' +
      'stroke-linecap="round" stroke-linejoin="round"/></svg>';
  }

  // face: text shown on the key; sub: the blue SHIFT label above it;
  // top: the white label above it; cls: extra classes.
  var NAV = [
    { id: 'on', top: 'ON', icon: 'power', cls: 'dark small', col: 1, row: 1 },
    { id: 'home', top: 'HOME', icon: 'home', cls: 'dark', col: 2, row: 1 },
    { id: 'up', icon: 'up', cls: 'dark', col: 4, row: 1 },
    { id: 'settings', top: 'SETTINGS', icon: 'settings', cls: 'dark', col: 1, row: 2 },
    { id: 'back', icon: 'back', cls: 'dark', col: 2, row: 2 },
    { id: 'left', icon: 'prev', cls: 'dark', col: 3, row: 2 },
    { id: 'ok', face: 'OK', cls: 'dark tiny', col: 4, row: 2 },
    { id: 'right', icon: 'next', cls: 'dark', col: 5, row: 2 },
    { id: 'shift', top: 'SHIFT', icon: 'shift', cls: 'shift', col: 1, row: 3 },
    { id: 'variable', top: 'VARIABLE', face: '⇄x', cls: 'small', col: 2, row: 3 },
    { id: 'function', top: 'FUNCTION', face: 'f(x)', cls: 'small', col: 3, row: 3 },
    { id: 'down', icon: 'down', cls: 'dark', col: 4, row: 3 },
    { id: 'catalog', top: 'CATALOG', icon: 'catalog', cls: '', col: 5, row: 3 },
    { id: 'tools', top: 'TOOLS', icon: 'tools', cls: '', col: 6, row: 3 }
  ];

  var FRAC_FACE = '<span class="kf-frac"><span>□</span><span>□</span></span>';

  var ROWS = [
    {
      cols: 6, keys: [
        { id: 'xvar', face: 'x', sub: 'QR' },
        { id: 'frac', html: FRAC_FACE, subHtml: 'a' + FRAC_FACE },
        { id: 'sqrt', html: '√<span style="text-decoration:overline">□</span>', sub: '∛' },
        { id: 'pow', html: '□<span class="sup2">□</span>', sub: '□⁻¹' },
        { id: 'sq', html: '□<span class="sup2">2</span>', sub: 'log' },
        { id: 'logbase', html: 'log<span class="sub2">□</span>', sub: 'ln', cls: 'small' }
      ]
    },
    {
      cols: 6, keys: [
        { id: 'ans', face: 'Ans', sub: 'PreAns', cls: 'small' },
        { id: 'sin', face: 'sin', sub: 'sin⁻¹', cls: 'small' },
        { id: 'cos', face: 'cos', sub: 'cos⁻¹', cls: 'small' },
        { id: 'tan', face: 'tan', sub: 'tan⁻¹', cls: 'small' },
        { id: 'lparen', face: '(', sub: '=' },
        { id: 'rparen', face: ')', sub: ',' }
      ]
    },
    {
      cols: 5, keys: [
        { id: '7', face: '7', sub: 'π' },
        { id: '8', face: '8', sub: 'e' },
        { id: '9', face: '9', sub: 'i' },
        { id: 'del', face: '⌫', sub: 'INS' },
        { id: 'ac', face: 'AC', sub: 'OFF', cls: 'small' }
      ]
    },
    {
      cols: 5, keys: [
        { id: '4', face: '4', sub: 'A' },
        { id: '5', face: '5', sub: 'B' },
        { id: '6', face: '6', sub: 'C' },
        { id: 'mul', face: '×' },
        { id: 'div', face: '÷' }
      ]
    },
    {
      cols: 5, keys: [
        { id: '1', face: '1', sub: 'D' },
        { id: '2', face: '2', sub: 'E' },
        { id: '3', face: '3', sub: 'F' },
        { id: 'add', face: '+', sub: '°′″' },
        { id: 'sub', face: '−', sub: '(−)' }
      ]
    },
    {
      cols: 5, keys: [
        { id: '0', face: '0', sub: 'x' },
        { id: 'dot', face: '.', sub: 'y' },
        { id: 'exp', html: '×10<span class="sup2">□</span>', sub: 'z', cls: 'tiny' },
        { id: 'format', face: 'FORMAT', cls: 'micro' },
        { id: 'exe', face: 'EXE', sub: '≈', cls: 'small' }
      ]
    }
  ];

  /* ------------------------------------------------------------------ *
   * building the DOM
   * ------------------------------------------------------------------ */

  function keyButton(def) {
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'key ' + (def.cls || '');
    b.dataset.key = def.id;
    // The face lives in its own inline box: the button itself is a flex
    // container, and vertical-align (superscripts, subscripts) does nothing
    // to flex items.
    if (def.icon) b.innerHTML = ICONS[def.icon];
    else if (def.html) b.innerHTML = '<span class="kface">' + def.html + '</span>';
    else b.innerHTML = '<span class="kface"></span>', b.firstChild.textContent = def.face || '';
    b.setAttribute('aria-label', def.top || def.face || def.id);
    return b;
  }

  function slot(def) {
    var wrap = document.createElement('div');
    wrap.className = 'kslot';
    var lab = document.createElement('div');
    if (def.top) {
      lab.className = 'klabel top';
      lab.textContent = def.top;
    } else if (def.subHtml) {
      lab.className = 'klabel';
      lab.innerHTML = def.subHtml;
    } else if (def.sub) {
      lab.className = 'klabel';
      lab.textContent = def.sub;
    } else {
      lab.className = 'klabel empty';
      lab.textContent = '·';
    }
    wrap.appendChild(lab);
    wrap.appendChild(keyButton(def));
    return wrap;
  }

  function build(container) {
    container.innerHTML = '';

    var nav = document.createElement('div');
    nav.className = 'krow nav';
    NAV.forEach(function (def) {
      var s = slot(def);
      s.style.gridColumn = String(def.col);
      s.style.gridRow = String(def.row);
      nav.appendChild(s);
    });
    var scroll = document.createElement('div');
    scroll.className = 'nav-scroll kslot';
    scroll.style.gridColumn = '6';
    scroll.style.gridRow = '1 / span 2';
    var pg = document.createElement('div');
    pg.style.display = 'flex';
    pg.style.flexDirection = 'column';
    pg.style.width = '100%';
    pg.style.height = '100%';
    pg.style.gap = '0.12em';
    [['pgup', '⌃'], ['pgdn', '⌄']].forEach(function (p) {
      var b = keyButton({ id: p[0], face: p[1], cls: 'dark wide small' });
      b.style.flex = '1';
      b.style.height = 'auto';
      pg.appendChild(b);
    });
    scroll.appendChild(pg);
    nav.appendChild(scroll);
    container.appendChild(nav);

    ROWS.forEach(function (row) {
      var r = document.createElement('div');
      r.className = 'krow ' + (row.cols === 6 ? 'six' : 'five');
      row.keys.forEach(function (def) { r.appendChild(slot(def)); });
      container.appendChild(r);
    });
  }

  /* ------------------------------------------------------------------ *
   * editing
   * ------------------------------------------------------------------ */

  var DIGIT_KEYS = { '0': 1, '1': 1, '2': 1, '3': 1, '4': 1, '5': 1, '6': 1, '7': 1, '8': 1, '9': 1 };

  var SHIFT_VARS = {
    '4': 'A', '5': 'B', '6': 'C', '1': 'D', '2': 'E', '3': 'F',
    '0': 'x', 'dot': 'y', 'exp': 'z', '7': 'π', '8': 'e', '9': 'i'
  };

  var INPUT_KEYS = {
    frac: 1, sqrt: 1, pow: 1, sq: 1, logbase: 1, xvar: 1, ans: 1,
    sin: 1, cos: 1, tan: 1, lparen: 1, rparen: 1, exp: 1, dot: 1,
    add: 1, sub: 1, mul: 1, div: 1
  };

  function isInputKey(k, shifted) {
    if (DIGIT_KEYS[k]) return true;
    return !!INPUT_KEYS[k];
  }

  /** Insert a ready-made node list into whichever editor is on top. */
  function insertInto(m, nodes) {
    var target = editorOf(m.top());
    if (!target) return false;
    nodes.forEach(function (n) {
      var slots = Expr.slotsOf(n);
      target.cursor.list.splice(target.cursor.i, 0, n);
      if (slots && n[slots[0]] && n[slots[0]].length === 0) {
        target.cursor.enter(n, target.cursor.i, slots[0], false);
      } else {
        target.cursor.i++;
      }
    });
    return true;
  }

  /** Duck-type the current screen to find its editable buffer. */
  function editorOf(screen) {
    if (!screen || !screen.cursor) return null;
    if (screen.input) return { list: screen.input, cursor: screen.cursor };
    if (screen.list) return { list: screen.list, cursor: screen.cursor };
    if (screen.buffer) return { list: screen.buffer, cursor: screen.cursor };
    return null;
  }

  /**
   * The shared key handler for anything that accepts maths input.
   * Returns true when the key was consumed.
   */
  function edit(list, cursor, k, shifted, m, screen) {
    function put(node, enterSlot) {
      Expr.insertNode(cursor, node, enterSlot);
      return true;
    }
    function text(s) {
      Expr.insertText(cursor, s);
      return true;
    }

    if (DIGIT_KEYS[k]) {
      if (shifted && SHIFT_VARS[k]) return text(SHIFT_VARS[k]);
      return text(k);
    }

    switch (k) {
      case 'dot': return shifted ? text('y') : text('.');
      case 'add': return shifted ? text('°') : text('+');
      case 'sub': return text('−');
      case 'mul': return text('×');
      case 'div': return text('÷');

      case 'lparen':
        if (shifted) return text('=');
        return put(N.par([]), 'a');
      case 'rparen':
        if (shifted) return text(',');
        // step out of the innermost bracket, or type a bare one
        if (cursor.parents.length) {
          var p = cursor.parents[cursor.parents.length - 1];
          if (p.node.t === 'par' || p.node.t === 'fn') { cursor.exit(true); return true; }
        }
        return true;

      case 'frac': {
        if (shifted) {
          var takenM = Expr.takePrecedingOperand(cursor);
          return put(N.mixed(takenM || [], [], []), takenM ? 'a' : 'w');
        }
        var taken = Expr.takePrecedingOperand(cursor);
        if (taken) {
          var f = N.frac(taken, []);
          cursor.list.splice(cursor.i, 0, f);
          cursor.enter(f, cursor.i, 'b', false);
          return true;
        }
        return put(N.frac([], []), 'a');
      }

      case 'sqrt':
        if (shifted) return put(N.root(Expr.fromText('3'), []), 'a');
        return put(N.sqrt([]), 'a');

      case 'pow':
        if (shifted) return put(N.post('⁻¹'));
        return put(N.pow([]), 'a');

      case 'sq':
        if (shifted) return put(N.fn('log', []), 'a');
        return put(N.post('²'));

      case 'logbase':
        if (shifted) return put(N.fn('ln', []), 'a');
        return put(N.logb([], []), 'b');

      case 'xvar':
        if (shifted) {
          m.push(new CW.UI.MessageScreen([
            'QR Code', 'needs Casio\'s online', 'viewer — not available', 'in this offline app.'
          ]));
          return true;
        }
        return text('x');

      case 'ans': return text(shifted ? 'PreAns' : 'Ans');

      case 'sin': return put(N.fn(shifted ? 'sin⁻¹' : 'sin', []), 'a');
      case 'cos': return put(N.fn(shifted ? 'cos⁻¹' : 'cos', []), 'a');
      case 'tan': return put(N.fn(shifted ? 'tan⁻¹' : 'tan', []), 'a');

      case 'exp':
        if (shifted) return text('z');
        Expr.insertText(cursor, '×10');
        return put(N.pow([]), 'a');

      case 'del':
        if (shifted) return true;               // INS: this editor always inserts
        Expr.backspace(cursor);
        return true;

      case 'left': cursor.left(); return true;
      case 'right': cursor.right(); return true;
      case 'up': return cursor.vertical(-1);
      case 'down': return cursor.vertical(1);
    }
    return false;
  }

  /* ------------------------------------------------------------------ *
   * wiring
   * ------------------------------------------------------------------ */

  /**
   * Key feedback. Inside the iOS app this reaches the native haptic engine
   * through the WKWebView message bridge; in a plain browser it falls back to
   * the Vibration API where that exists, and is silent where it does not.
   */
  function tap(keyId) {
    var strong = (keyId === 'exe' || keyId === 'ac' || keyId === 'ok');
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.haptic) {
        window.webkit.messageHandlers.haptic.postMessage(strong ? 'medium' : 'light');
        return;
      }
    } catch (e) { /* bridge missing: fall through */ }
    if (navigator.vibrate) {
      try { navigator.vibrate(strong ? 12 : 7); } catch (e) { }
    }
  }

  function attach(container, machine) {
    build(container);

    function fire(id) {
      machine.press(id);
    }

    container.addEventListener('pointerdown', function (e) {
      var btn = e.target.closest('.key');
      if (!btn) return;
      e.preventDefault();
      btn.classList.add('down');
      fire(btn.dataset.key);
      tap(btn.dataset.key);
    });

    ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (evt) {
      container.addEventListener(evt, function (e) {
        var btn = e.target.closest && e.target.closest('.key');
        if (btn) btn.classList.remove('down');
      });
    });

    var KEYMAP = {
      Enter: 'exe', '=': 'exe', Backspace: 'del', Delete: 'ac', Escape: 'ac',
      ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down',
      '+': 'add', '-': 'sub', '*': 'mul', '/': 'div', '.': 'dot', ',': 'dot',
      '(': 'lparen', ')': 'rparen', '^': 'pow', '!': 'sq',
      PageUp: 'pgup', PageDown: 'pgdn', Home: 'home', Tab: 'shift',
      q: 'sqrt', f: 'frac', a: 'ans', x: 'xvar', s: 'sin', c: 'cos', t: 'tan',
      l: 'logbase', v: 'variable', h: 'home', o: 'tools', g: 'catalog', m: 'format'
    };

    window.addEventListener('keydown', function (e) {
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      var id = null;
      if (/^[0-9]$/.test(e.key)) id = e.key;
      else if (KEYMAP[e.key]) id = KEYMAP[e.key];
      if (!id) return;
      e.preventDefault();
      var btn = container.querySelector('.key[data-key="' + id + '"]');
      if (btn) {
        btn.classList.add('down');
        setTimeout(function () { btn.classList.remove('down'); }, 90);
      }
      fire(id);
    });
  }

  CW.Keypad = {
    NAV: NAV,
    ROWS: ROWS,
    build: build,
    attach: attach,
    edit: edit,
    isInputKey: isInputKey,
    insertInto: insertInto,
    editorOf: editorOf
  };

})(typeof self !== 'undefined' ? self : globalThis);
