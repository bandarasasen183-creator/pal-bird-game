/*
 * menus.js — everything reachable from the grey keys: SETTINGS, CATALOG,
 * TOOLS, VARIABLE, FUNCTION and FORMAT, plus the pickers the apps open
 * (statistics type, distribution type, vector definition).
 */
(function (root) {
  'use strict';

  var CW = root.CW || (root.CW = {});
  var UI = CW.UI;
  var List = UI.ListScreen;
  var Msg = UI.MessageScreen;
  var Expr = CW.Expr;
  var N = Expr.N;
  var Num = CW.Num;
  var Fmt = CW.Format;

  function appIdOf(m) {
    var base = m.stack[0];
    return base ? base.appId : null;
  }

  function baseScreen(m) { return m.stack[0]; }

  /* ------------------------------------------------------------------ *
   * SETTINGS
   * ------------------------------------------------------------------ */

  function choice(m, title, options, get, set) {
    var cur = get(m);
    var sel = 0;
    var items = options.map(function (o, i) {
      if (o.value === cur) sel = i;
      return {
        label: (o.value === cur ? '▸ ' : '  ') + o.label,
        action: function (mm, screen) { set(o.value, mm); mm.pop(); }
      };
    });
    return new List({ title: title, items: items, sel: sel });
  }

  function settings(m) {
    return new List({
      title: 'SETTINGS',
      items: [
        { label: 'Calc Settings', action: function (mm) { mm.push(calcSettings(mm)); } },
        { label: 'System Settings', action: function (mm) { mm.push(systemSettings(mm)); } },
        { label: 'About', action: function (mm) { mm.push(about()); } }
      ]
    });
  }

  function calcSettings(m) {
    var s = m.settings;
    var IO = {
      MathMath: 'MathI/MathO', MathDecimal: 'MathI/DecimalO',
      LineLine: 'LineI/LineO', LineDecimal: 'LineI/DecimalO'
    };
    var items = [
      {
        label: 'Input/Output', value: IO[s.inputOutput],
        action: function (mm) {
          mm.push(choice(mm, 'Input/Output', [
            { label: 'MathI/MathO', value: 'MathMath' },
            { label: 'MathI/DecimalO', value: 'MathDecimal' },
            { label: 'LineI/LineO', value: 'LineLine' },
            { label: 'LineI/DecimalO', value: 'LineDecimal' }
          ], function () { return s.inputOutput; }, function (v) { s.inputOutput = v; }));
        }
      },
      {
        label: 'Angle Unit', value: { D: 'Degree', R: 'Radian', G: 'Gradian' }[s.angle],
        action: function (mm) {
          mm.push(choice(mm, 'Angle Unit', [
            { label: 'Degree', value: 'D' },
            { label: 'Radian', value: 'R' },
            { label: 'Gradian', value: 'G' }
          ], function () { return s.angle; }, function (v) { s.angle = v; }));
        }
      },
      {
        label: 'Number Format',
        value: s.numberFormat.mode + (s.numberFormat.mode === 'Norm' ? String(s.numberFormat.value) : ' ' + s.numberFormat.value),
        action: function (mm) { mm.push(numberFormat(mm)); }
      },
      {
        label: 'Engineer Symbol', value: s.engineerSymbol ? 'On' : 'Off',
        action: function (mm) {
          mm.push(choice(mm, 'Engineer Symbol', [
            { label: 'On', value: true }, { label: 'Off', value: false }
          ], function () { return s.engineerSymbol; }, function (v) { s.engineerSymbol = v; }));
        }
      },
      {
        label: 'Fraction Result', value: s.fraction === 'mixed' ? 'Mixed' : 'Improper',
        action: function (mm) {
          mm.push(choice(mm, 'Fraction Result', [
            { label: 'Improper Fraction', value: 'improper' },
            { label: 'Mixed Fraction', value: 'mixed' }
          ], function () { return s.fraction; }, function (v) { s.fraction = v; }));
        }
      },
      {
        label: 'Complex Result', value: s.complexFormat === 'polar' ? 'r∠θ' : 'a+bi',
        action: function (mm) {
          mm.push(choice(mm, 'Complex Result', [
            { label: 'a+bi', value: 'rect' }, { label: 'r∠θ', value: 'polar' }
          ], function () { return s.complexFormat; }, function (v) { s.complexFormat = v; }));
        }
      },
      {
        label: 'Digit Separator', value: s.digitSeparator ? 'On' : 'Off',
        action: function (mm) {
          mm.push(choice(mm, 'Digit Separator', [
            { label: 'On', value: true }, { label: 'Off', value: false }
          ], function () { return s.digitSeparator; }, function (v) { s.digitSeparator = v; }));
        }
      },
      {
        label: 'Statistics', value: s.statFrequency ? 'Freq On' : 'Freq Off',
        action: function (mm) {
          mm.push(choice(mm, 'Frequency', [
            { label: 'On', value: true }, { label: 'Off', value: false }
          ], function () { return s.statFrequency; }, function (v) { s.statFrequency = v; }));
        }
      },
      {
        label: 'Table', value: s.tableType === 'fg' ? 'f(x),g(x)' : 'f(x)',
        action: function (mm) {
          mm.push(choice(mm, 'Table Type', [
            { label: 'f(x)', value: 'f' }, { label: 'f(x),g(x)', value: 'fg' }
          ], function () { return s.tableType; }, function (v) { s.tableType = v; }));
        }
      }
    ];
    return new List({ title: 'Calc Settings', items: items, pagedNumbers: true });
  }

  function numberFormat(m) {
    var s = m.settings;
    return new List({
      title: 'Number Format',
      items: [
        {
          label: 'Fix', action: function (mm) {
            mm.push(digitPicker(mm, 'Fix 0~9', 0, 9, function (v) {
              s.numberFormat = { mode: 'Fix', value: v };
            }));
          }
        },
        {
          label: 'Sci', action: function (mm) {
            mm.push(digitPicker(mm, 'Sci 1~10', 1, 10, function (v) {
              s.numberFormat = { mode: 'Sci', value: v };
            }));
          }
        },
        {
          label: 'Norm', action: function (mm) {
            mm.push(digitPicker(mm, 'Norm 1~2', 1, 2, function (v) {
              s.numberFormat = { mode: 'Norm', value: v };
            }));
          }
        }
      ]
    });
  }

  function digitPicker(m, title, lo, hi, set) {
    var items = [];
    for (var i = lo; i <= hi; i++) {
      (function (v) {
        items.push({
          label: String(v), action: function (mm) {
            set(v);
            mm.pop(); mm.pop(); mm.pop();
          }
        });
      })(i);
    }
    return new List({ title: title, items: items, perPage: 4, numbered: false });
  }

  function systemSettings(m) {
    return new List({
      title: 'System Settings',
      items: [
        { label: 'Contrast', action: function (mm) { mm.push(contrast(mm)); } },
        { label: 'Auto Power Off', value: '10 min', action: function (mm) { mm.push(new Msg(['Auto Power Off', 'is not used here.'])); } },
        {
          label: 'Reset', action: function (mm) {
            mm.push(new List({
              title: 'Reset',
              items: [
                {
                  label: 'Settings Only', action: function (m2) {
                    m2.settings = JSON.parse(JSON.stringify(Fmt.DEFAULTS));
                    m2.pop(); m2.pop(); m2.pop();
                    m2.push(new Msg(['Settings reset.']));
                  }
                },
                {
                  label: 'Initialise All', action: function (m2) {
                    try { localStorage.removeItem('fx8200'); } catch (e) { }
                    location.reload();
                  }
                }
              ]
            }));
          }
        }
      ]
    });
  }

  function contrast(m) {
    var screen = {
      title: 'Contrast',
      level: parseFloat(localStorage.getItem('fx8200-contrast') || '0.5'),
      statusName: 'Contrast',
      render: function () {
        var box = UI.el('div');
        box.appendChild(UI.el('div', 'menu-title', 'Contrast'));
        var bar = UI.el('div', 'line', 'Light ' + '─'.repeat(2) +
          '█'.repeat(Math.round(this.level * 10)) + '░'.repeat(10 - Math.round(this.level * 10)) + ' Dark');
        box.appendChild(bar);
        box.appendChild(UI.el('div', 'line dim', '◀ ▶ to adjust, AC to finish'));
        return box;
      },
      apply: function () {
        var l = this.level;
        document.documentElement.style.setProperty('--lcd-ink',
          'rgb(' + Math.round(90 - 70 * l) + ',' + Math.round(96 - 70 * l) + ',' + Math.round(90 - 70 * l) + ')');
        try { localStorage.setItem('fx8200-contrast', String(l)); } catch (e) { }
      },
      key: function (k, shifted, mm) {
        if (k === 'left') { this.level = Math.max(0, this.level - 0.1); this.apply(); return true; }
        if (k === 'right') { this.level = Math.min(1, this.level + 0.1); this.apply(); return true; }
        if (k === 'ac' || k === 'back' || k === 'exe' || k === 'ok') { mm.pop(); return true; }
        return true;
      }
    };
    return screen;
  }

  function about() {
    return new List({
      title: 'About',
      numbered: false,
      items: [
        { label: 'fx-8200 AU workalike' },
        { label: 'Runs entirely offline' },
        { label: 'No account, no cost' }
      ]
    });
  }

  /* ------------------------------------------------------------------ *
   * CATALOG
   * ------------------------------------------------------------------ */

  function ins(nodes) {
    return function (m) {
      m.pop();
      CW.Keypad.insertInto(m, nodes());
    };
  }

  function fnItem(label, name) {
    return { label: label, action: ins(function () { return [N.fn(name, [])]; }) };
  }

  function chItem(label, ch) {
    return { label: label, action: ins(function () { return [N.ch(ch)]; }) };
  }

  function catalog(m) {
    var app = appIdOf(m);
    var cats = [
      {
        label: 'Numeric Calc', items: [
          fnItem('Int(', 'Int'), fnItem('Intg(', 'Intg'), fnItem('Rnd(', 'Rnd'),
          fnItem('GCD(', 'GCD'), fnItem('LCM(', 'LCM'),
          { label: 'Abs', action: ins(function () { return [N.abs([])]; }) }
        ]
      },
      {
        label: 'Probability', items: [
          { label: 'x!', action: ins(function () { return [N.post('!')]; }) },
          chItem('nPr', 'nPr'), chItem('nCr', 'nCr'),
          fnItem('Ran#', 'Ran#'), fnItem('RanInt#(', 'RanInt')
        ]
      },
      {
        label: 'Trigonometry', items: [
          fnItem('sin(', 'sin'), fnItem('cos(', 'cos'), fnItem('tan(', 'tan'),
          fnItem('sin⁻¹(', 'sin⁻¹'), fnItem('cos⁻¹(', 'cos⁻¹'), fnItem('tan⁻¹(', 'tan⁻¹')
        ]
      },
      {
        label: 'Hyperbolic', items: [
          fnItem('sinh(', 'sinh'), fnItem('cosh(', 'cosh'), fnItem('tanh(', 'tanh'),
          fnItem('sinh⁻¹(', 'sinh⁻¹'), fnItem('cosh⁻¹(', 'cosh⁻¹'), fnItem('tanh⁻¹(', 'tanh⁻¹')
        ]
      },
      {
        label: 'Angle/Coord', items: [
          { label: '°′″', action: ins(function () { return [N.ch('°')]; }) },
          fnItem('Pol(', 'Pol'), fnItem('Rec(', 'Rec')
        ]
      },
      {
        label: 'Power/Root', items: [
          { label: 'x²', action: ins(function () { return [N.post('²')]; }) },
          { label: 'x³', action: ins(function () { return [N.post('³')]; }) },
          { label: 'x⁻¹', action: ins(function () { return [N.post('⁻¹')]; }) },
          { label: '√', action: ins(function () { return [N.sqrt([])]; }) },
          { label: '∛', action: ins(function () { return [N.root(Expr.fromText('3'), [])]; }) },
          { label: 'ˣ√', action: ins(function () { return [N.root([], [])]; }) },
          fnItem('e^(', 'e^'), fnItem('10^(', '10^')
        ]
      },
      {
        label: 'Logarithm', items: [
          fnItem('log(', 'log'), fnItem('ln(', 'ln'),
          { label: 'log□(', action: ins(function () { return [N.logb([], [])]; }) }
        ]
      },
      {
        label: 'Other', items: [
          chItem('Ans', 'Ans'), chItem('PreAns', 'PreAns'),
          chItem('π', 'π'), chItem('e', 'e'),
          { label: '%', action: ins(function () { return [N.post('%')]; }) },
          fnItem('f(', 'f'), fnItem('g(', 'g')
        ]
      }
    ];

    if (app === 'complex') {
      cats.splice(1, 0, {
        label: 'Complex', items: [
          chItem('i', 'i'), fnItem('Conjg(', 'Conjg'), fnItem('Arg(', 'Arg'),
          fnItem('ReP(', 'ReP'), fnItem('ImP(', 'ImP'),
          {
            label: '▸r∠θ', action: function (mm) {
              mm.settings.complexFormat = 'polar'; mm.pop();
            }
          },
          {
            label: '▸a+bi', action: function (mm) {
              mm.settings.complexFormat = 'rect'; mm.pop();
            }
          }
        ]
      });
    }

    if (app === 'vector') {
      cats.splice(1, 0, {
        label: 'Vector', items: [
          fnItem('VctA', 'VctA'), fnItem('VctB', 'VctB'),
          fnItem('VctC', 'VctC'), fnItem('VctD', 'VctD'),
          fnItem('DotProduct(', 'DotP'), fnItem('Angle(', 'Angle'),
          fnItem('UnitVector(', 'UnitV'),
          { label: 'Abs', action: ins(function () { return [N.abs([])]; }) }
        ]
      });
    }

    if (app === 'statistics') {
      var sv = CW.Apps.statVars(m);
      var items = Object.keys(sv).map(function (k) {
        return {
          label: k + ' = ' + (isFinite(sv[k]) ? Fmt.numberToString(sv[k], m.settings) : '—'),
          action: function (mm) { mm.pop(); }
        };
      });
      cats.splice(0, 0, { label: 'Statistics', items: items });
    }

    return new List({
      title: 'CATALOG',
      items: cats.map(function (c) {
        return {
          label: c.label,
          action: function (mm) {
            mm.push(new List({ title: c.label, items: c.items, perPage: 4 }));
          }
        };
      }),
      perPage: 4,
      pagedNumbers: true
    });
  }

  /* ------------------------------------------------------------------ *
   * TOOLS  (app specific)
   * ------------------------------------------------------------------ */

  function tools(m) {
    var app = appIdOf(m);
    var base = baseScreen(m);
    var items = [];

    if (app === 'calculate' || app === 'complex') {
      items.push({
        label: 'Verify', action: function (mm) {
          mm.pop();
          mm.push(new List({
            title: 'Verify',
            items: ['=', '≠', '>', '<', '≥', '≤'].map(function (op) {
              return { label: op, action: ins(function () { return [N.ch(op)]; }) };
            }),
            perPage: 4
          }));
        }
      });
      items.push({ label: 'Define f(x)', action: function (mm) { defineFn(mm, 'f'); } });
      items.push({ label: 'Define g(x)', action: function (mm) { defineFn(mm, 'g'); } });
    }

    if (app === 'complex') {
      items.push({
        label: 'Complex Result', action: function (mm) {
          mm.push(choice(mm, 'Complex Result', [
            { label: 'a+bi', value: 'rect' }, { label: 'r∠θ', value: 'polar' }
          ], function () { return mm.settings.complexFormat; },
            function (v) { mm.settings.complexFormat = v; }));
        }
      });
    }

    if (app === 'statistics') {
      items.push({ label: 'Select Type', action: function (mm) { mm.pop(); statType(mm, base); } });
      items.push({ label: 'Statistics Calc', action: function (mm) { mm.pop(); mm.push(statResults(mm)); } });
      items.push({
        label: 'Frequency', value: m.settings.statFrequency ? 'On' : 'Off',
        action: function (mm) {
          mm.push(choice(mm, 'Frequency', [
            { label: 'On', value: true }, { label: 'Off', value: false }
          ], function () { return mm.settings.statFrequency; },
            function (v) { mm.settings.statFrequency = v; }));
        }
      });
      items.push({
        label: 'Clear Data', action: function (mm) {
          CW.Apps.statStore.rows.length = 0;
          mm.pop();
        }
      });
    }

    if (app === 'distribution') {
      items.push({ label: 'Select Type', action: function (mm) { mm.pop(); distType(mm, base); } });
      items.push({ label: 'Enter Values', action: function (mm) { mm.pop(); base.askParams(mm); } });
    }

    if (app === 'table') {
      items.push({ label: 'Define f(x)', action: function (mm) { mm.pop(); base.defineF(mm); } });
      items.push({ label: 'Table Range', action: function (mm) { mm.pop(); base.askRange(mm); } });
      items.push({
        label: 'Table Type', value: m.settings.tableType === 'fg' ? 'f(x),g(x)' : 'f(x)',
        action: function (mm) {
          mm.push(choice(mm, 'Table Type', [
            { label: 'f(x)', value: 'f' }, { label: 'f(x),g(x)', value: 'fg' }
          ], function () { return mm.settings.tableType; },
            function (v) { mm.settings.tableType = v; }));
        }
      });
    }

    if (app === 'vector') {
      items.push({ label: 'Define Vector', action: function (mm) { mm.pop(); vectorDefine(mm, base); } });
      items.push({ label: 'Edit Vector', action: function (mm) { mm.pop(); vectorDefine(mm, base); } });
    }

    items.push({ label: 'Angle Unit', action: function (mm) {
      mm.push(choice(mm, 'Angle Unit', [
        { label: 'Degree', value: 'D' }, { label: 'Radian', value: 'R' }, { label: 'Gradian', value: 'G' }
      ], function () { return mm.settings.angle; }, function (v) { mm.settings.angle = v; }));
    } });

    return new List({ title: 'TOOLS', items: items, perPage: 4 });
  }

  function defineFn(m, which) {
    m.pop();
    m.push(new CW.Apps.ExprPrompt(which + '(x)=', m.defs[which], function (list, mm) {
      mm.defs[which] = list;
    }));
  }

  /* ------------------------------------------------------------------ *
   * statistics results
   * ------------------------------------------------------------------ */

  function statResults(m) {
    var v = CW.Apps.statVars(m);
    var items = Object.keys(v).map(function (k) {
      return {
        label: k,
        value: isFinite(v[k]) ? Fmt.numberToString(v[k], m.settings) : '—',
        action: function (mm) {
          mm.ans = Num.num(v[k]);
        }
      };
    });
    if (!items.length) items.push({ label: 'No data' });
    return new List({ title: 'Statistics Calc', items: items, perPage: 4, numbered: false });
  }

  function statType(m, base) {
    m.push(new List({
      title: 'Select Type',
      items: CW.Apps.STAT_TYPES.map(function (t) {
        return {
          label: t.label,
          action: function (mm) {
            var old = CW.Apps.statStore.type;
            CW.Apps.statStore.type = t.id;
            var oldCols = old ? colsOf(old) : 0;
            if (colsOf(t.id) !== oldCols) CW.Apps.statStore.rows.length = 0;
            mm.popTo(base);
          }
        };
      }),
      perPage: 4,
      pagedNumbers: true
    }));
  }

  function colsOf(id) {
    for (var i = 0; i < CW.Apps.STAT_TYPES.length; i++) {
      if (CW.Apps.STAT_TYPES[i].id === id) return CW.Apps.STAT_TYPES[i].cols.length;
    }
    return 1;
  }

  /* ------------------------------------------------------------------ *
   * distribution type
   * ------------------------------------------------------------------ */

  function distType(m, base) {
    m.push(new List({
      title: 'Select Type',
      items: CW.Apps.DIST_TYPES.map(function (t) {
        return {
          label: t.label,
          action: function (mm) {
            CW.Apps.distStore.type = t.id;
            CW.Apps.distStore.result = null;
            mm.popTo(base);
            base.askParams(mm);
          }
        };
      }),
      perPage: 4,
      pagedNumbers: true
    }));
  }

  /* ------------------------------------------------------------------ *
   * vectors
   * ------------------------------------------------------------------ */

  function vectorDefine(m, base) {
    m.push(new List({
      title: 'Define Vector',
      items: ['VctA', 'VctB', 'VctC', 'VctD'].map(function (name) {
        return {
          label: name.replace('Vct', 'Vct '),
          value: m.vectorDims[name] ? String(m.vectorDims[name]) + 'D' : '—',
          action: function (mm) { mm.push(vectorDim(mm, base, name)); }
        };
      })
    }));
  }

  function vectorDim(m, base, name) {
    return new List({
      title: name + ' Dimension',
      items: [2, 3].map(function (d) {
        return {
          label: String(d), action: function (mm) {
            mm.vectorDims[name] = d;
            var cur = mm.vectors[name] || [];
            var v = [];
            for (var i = 0; i < d; i++) v.push(cur[i] || 0);
            mm.vectors[name] = v;
            mm.pop();
            mm.push(vectorEditor(mm, base, name));
          }
        };
      }),
      numbered: false
    });
  }

  function vectorEditor(m, base, name) {
    var dim = m.vectorDims[name];
    var fields = [];
    for (var i = 0; i < dim; i++) {
      (function (idx) {
        fields.push({
          label: name + '[' + (idx + 1) + ']',
          get: function (mm) { return String(mm.vectors[name][idx]); },
          set: function (v, mm) { mm.vectors[name][idx] = v; }
        });
      })(i);
    }
    return new UI.ValueEditor({
      title: name,
      statusName: 'Vector',
      fields: fields,
      onDone: function (mm) { mm.popTo(base); }
    });
  }

  /* ------------------------------------------------------------------ *
   * VARIABLE
   * ------------------------------------------------------------------ */

  function variables(m) {
    var names = ['A', 'B', 'C', 'D', 'E', 'F', 'x', 'y', 'z'];
    return new List({
      title: 'VARIABLE',
      perPage: 4,
      pagedNumbers: true,
      items: names.map(function (name) {
        return {
          label: name,
          value: Fmt.numberToString(Num.reOf(m.vars[name] || Num.num(0)), m.settings),
          action: function (mm) { mm.push(variableActions(mm, name)); }
        };
      }).concat([{
        label: 'Ans',
        value: Fmt.numberToString(Num.reOf(m.ans), m.settings),
        action: function (mm) { mm.pop(); CW.Keypad.insertInto(mm, [N.ch('Ans')]); }
      }])
    });
  }

  function variableActions(m, name) {
    return new List({
      title: name,
      numbered: false,
      items: [
        {
          label: 'Store', action: function (mm) {
            mm.pop();
            mm.push(new CW.Apps.ExprPrompt(name + '=', null, function (list, m2) {
              try {
                m2.vars[name] = CW.Eval.run(list, m2.ctx());
                m2.pop();
              } catch (e) {
                m2.push(new Msg([e.msg || 'Syntax ERROR']));
              }
            }));
          }
        },
        {
          label: 'Recall', action: function (mm) {
            var v = mm.vars[name];
            mm.pop(); mm.pop();
            CW.Keypad.insertInto(mm, Expr.fromText(Fmt.numberToString(Num.reOf(v), mm.settings)));
          }
        },
        {
          label: 'Insert ' + name, action: function (mm) {
            mm.pop(); mm.pop();
            CW.Keypad.insertInto(mm, [N.ch(name)]);
          }
        }
      ]
    });
  }

  /* ------------------------------------------------------------------ *
   * FUNCTION key
   * ------------------------------------------------------------------ */

  function functionMenu(m) {
    return new List({
      title: 'FUNCTION',
      items: [
        { label: 'Define f(x)', action: function (mm) { defineFn(mm, 'f'); } },
        { label: 'Define g(x)', action: function (mm) { defineFn(mm, 'g'); } },
        { label: 'f(', action: ins(function () { return [N.fn('f', [])]; }) },
        { label: 'g(', action: ins(function () { return [N.fn('g', [])]; }) }
      ],
      footer: m.defs.f ? 'f(x)=' + Expr.toText(m.defs.f).slice(0, 14) : null
    });
  }

  /* ------------------------------------------------------------------ *
   * FORMAT
   * ------------------------------------------------------------------ */

  function toDMSNodes(v) {
    var sign = v < 0 ? '−' : '';
    var a = Math.abs(v);
    var d = Math.floor(a);
    var mfl = (a - d) * 60;
    var mi = Math.floor(mfl + 1e-9);
    var se = (mfl - mi) * 60;
    se = Math.round(se * 100) / 100;
    if (se >= 60) { se -= 60; mi += 1; }
    if (mi >= 60) { mi -= 60; d += 1; }
    return Expr.fromText(sign + d + '°' + mi + '′' + se + '″');
  }

  function formatMenu(m, screen) {
    var res = screen.result;
    if (!res) return;
    var v = res.value;
    var settings = m.settings;
    var isReal = v && v.re !== undefined && Num.isReal(v);

    function set(nodes) {
      screen.result.nodes = nodes;
      m.pop();
    }

    var items = [
      {
        label: 'Standard', action: function (mm) {
          set(Fmt.valueToNodes(v, settings, false));
        }
      },
      {
        label: 'Decimal', action: function (mm) {
          set(Fmt.valueToNodes(v, settings, true));
        }
      }
    ];

    if (isReal) {
      items.push({
        label: settings.fraction === 'mixed' ? 'Improper Fraction' : 'Mixed Fraction',
        action: function (mm) {
          var alt = Object.assign({}, settings, {
            fraction: settings.fraction === 'mixed' ? 'improper' : 'mixed'
          });
          var ex = v.re.ex || CW.Ex.rationalise(v.re.v, 99999);
          if (!ex) { mm.pop(); return; }
          set(Fmt.exactToNodes(ex, alt));
        }
      });
      items.push({
        label: 'Engineer Notation', action: function (mm) {
          var p = Fmt.engineerParts(Num.reOf(v), settings);
          var nodes = Expr.fromText(p.m + '×10');
          nodes.push(N.pow(Expr.fromText(String(p.e).replace('-', '−'))));
          set(nodes);
        }
      });
      items.push({
        label: 'Engineer Symbol', action: function (mm) {
          var alt = Object.assign({}, settings, { engineerSymbol: true });
          set(Fmt.numberToNodes(Num.reOf(v), alt));
        }
      });
      items.push({
        label: 'Sexagesimal', action: function (mm) {
          set(toDMSNodes(Num.reOf(v)));
        }
      });
    } else if (v && v.re !== undefined) {
      items.push({
        label: settings.complexFormat === 'polar' ? 'a+bi' : 'r∠θ',
        action: function (mm) {
          var alt = Object.assign({}, settings, {
            complexFormat: settings.complexFormat === 'polar' ? 'rect' : 'polar'
          });
          set(Fmt.valueToNodes(v, alt, false));
        }
      });
    }

    m.push(new List({ title: 'FORMAT', items: items, perPage: 4 }));
  }

  CW.Screens = {
    settings: settings,
    catalog: catalog,
    tools: tools,
    variables: variables,
    functionMenu: functionMenu,
    formatMenu: formatMenu,
    statType: statType,
    statResults: statResults,
    distType: distType,
    vectorDefine: vectorDefine,
    choice: choice,
    toDMSNodes: toDMSNodes
  };

})(typeof self !== 'undefined' ? self : globalThis);
