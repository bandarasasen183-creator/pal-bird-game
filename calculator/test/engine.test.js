/*
 * Engine tests — run with:  node calculator/test/engine.test.js
 * No dependencies; the source files attach themselves to globalThis.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

const JS = path.join(__dirname, '..', 'app', 'js');
['exact.js', 'scalar.js', 'expr.js', 'parser.js', 'evaluate.js', 'format.js'].forEach(f => {
  vm.runInThisContext(fs.readFileSync(path.join(JS, f), 'utf8'), { filename: f });
});

const { Expr, Eval, Format, Num, Ex } = globalThis.CW;
const N = Expr.N;
const T = Expr.fromText;

let pass = 0, fail = 0;
const failures = [];

function calc(nodes, opts) {
  const ctx = new Eval.Ctx(Object.assign({ angle: 'D' }, opts));
  return Eval.run(nodes, ctx);
}

function shown(nodes, opts, settings) {
  const v = calc(nodes, opts);
  const st = Object.assign({}, Format.DEFAULTS, settings);
  return Expr.toText(Format.valueToNodes(v, st));
}

function check(label, actual, expected) {
  const ok = String(actual) === String(expected);
  if (ok) pass++;
  else { fail++; failures.push(`${label}\n    expected: ${expected}\n    actual:   ${actual}`); }
}

function display(label, nodes, expected, opts, settings) {
  let actual;
  try { actual = shown(nodes, opts, settings); }
  catch (e) { actual = e && e.msg ? e.msg : String(e); }
  check(label, actual, expected);
}

function value(label, nodes, expected, opts) {
  let actual;
  try { actual = Num.reOf(calc(nodes, opts)); }
  catch (e) { actual = e && e.msg ? e.msg : String(e); }
  if (typeof actual === 'number' && typeof expected === 'number') {
    const ok = Math.abs(actual - expected) < 1e-9 * Math.max(1, Math.abs(expected));
    if (ok) { pass++; return; }
  }
  check(label, actual, expected);
}

/* ---------------------------------------------------------------- *
 * arithmetic and precedence
 * ---------------------------------------------------------------- */

value('1+1', T('1+1'), 2);
value('2+3×4', T('2+3×4'), 14);
value('(2+3)×4', T('(2+3)×4'), 20);
value('10−4−3', T('10−4−3'), 3);
value('100÷5÷2', T('100÷5÷2'), 10);
value('unary minus', T('−3+5'), 2);
value('−2 squared is −4', [N.ch('−'), N.ch('2'), N.post('²')], -4);
value('(−2) squared is 4', [N.par(T('−2')), N.post('²')], 4);

// The famous one: implied multiplication before pi binds tighter than division,
// but implied multiplication before a bracket does not.
value('6÷2π', T('6÷2π'), 6 / (2 * Math.PI));
value('6÷2(1+2)', [...T('6÷2'), N.par(T('1+2'))], 9);
value('1÷2A with A=5', [...T('1÷2A')], 0.1, { vars: { A: Num.num(5) } });

/* ---------------------------------------------------------------- *
 * exact values
 * ---------------------------------------------------------------- */

display('1/3 stays exact', [N.frac(T('1'), T('3'))], '(1)/(3)');
display('2/4 reduces', [N.frac(T('2'), T('4'))], '(1)/(2)');
display('1/3+1/6', [N.frac(T('1'), T('3')), N.ch('+'), N.frac(T('1'), T('6'))], '(1)/(2)');
display('√8 simplifies', [N.sqrt(T('8'))], '2√(2)');
display('√9 is exact', [N.sqrt(T('9'))], '3');
display('√2×√3', [N.sqrt(T('2')), N.ch('×'), N.sqrt(T('3'))], '√(6)');
display('1/√2 rationalises', [N.frac(T('1'), [N.sqrt(T('2'))])], '(√(2))/(2)');
display('2π stays symbolic', T('2π'), '2π');
display('π/3', [N.frac([N.ch('π')], T('3'))], '(π)/(3)');
display('0.25 becomes a quarter', T('0.25'), '(1)/(4)');
display('mixed number setting', [N.frac(T('7'), T('4'))], '1+(3)/(4)', null, { fraction: 'mixed' });
display('decimal output setting', [N.frac(T('1'), T('4'))], '0.25', null, { inputOutput: 'MathDecimal' });

/* ---------------------------------------------------------------- *
 * trigonometry
 * ---------------------------------------------------------------- */

display('sin30 = 1/2', [N.fn('sin', T('30'))], '(1)/(2)');
display('cos30 = √3/2', [N.fn('cos', T('30'))], '(√(3))/(2)');
display('tan45 = 1', [N.fn('tan', T('45'))], '1');
display('sin15 exact', [N.fn('sin', T('15'))], '(√(6)−√(2))/(4)');
value('tan90 errors', [N.fn('tan', T('90'))], 'Math ERROR');
display('sin(π/6) in radians', [N.fn('sin', [N.frac([N.ch('π')], T('6'))])], '(1)/(2)', { angle: 'R' });
display('cos0', [N.fn('cos', T('0'))], '1');
display('asin(1/2) gives 30', [N.fn('sin⁻¹', [N.frac(T('1'), T('2'))])], '30');
display('atan(1) in radians', [N.fn('tan⁻¹', T('1'))], '(π)/(4)', { angle: 'R' });
value('sin100 gradians', [N.fn('sin', T('100'))], 1, { angle: 'G' });

/* ---------------------------------------------------------------- *
 * powers, roots, logs
 * ---------------------------------------------------------------- */

value('2^10', [N.ch('2'), N.pow(T('10'))], 1024);
display('2^(-1)', [N.ch('2'), N.post('⁻¹')], '(1)/(2)');
display('cube root of 27', [N.root(T('3'), T('27'))], '3');
value('log100', [N.fn('log', T('100'))], 2);
value('ln e', [N.fn('ln', [N.ch('e')])], 1);
value('log base 2 of 32', [N.logb(T('2'), T('32'))], 5);
value('5!', [N.ch('5'), N.post('!')], 120);
value('10 nCr 3', [...T('10'), N.ch('nCr'), ...T('3')], 120);
value('10 nPr 3', [...T('10'), N.ch('nPr'), ...T('3')], 720);
value('GCD', [N.fn('GCD', T('12,18'))], 6);
value('LCM', [N.fn('LCM', T('4,6'))], 12);
value('|−5|', [N.abs(T('−5'))], 5);
value('50%', [N.ch('5'), N.ch('0'), N.post('%')], 0.5);

/* ---------------------------------------------------------------- *
 * errors
 * ---------------------------------------------------------------- */

value('divide by zero', T('1÷0'), 'Math ERROR');
value('√−1 is an error in real mode', [N.sqrt(T('−1'))], 'Math ERROR');
value('empty is a syntax error', T('1+'), 'Syntax ERROR');

/* ---------------------------------------------------------------- *
 * complex numbers
 * ---------------------------------------------------------------- */

display('(1+2i)+(3−i)', [N.par(T('1+2i')), N.ch('+'), N.par(T('3−i'))], '4+i', { complex: true });
display('(1+i)(1−i)', [N.par(T('1+i')), N.par(T('1−i'))], '2', { complex: true });
display('i squared', [N.ch('i'), N.post('²')], '−1', { complex: true });
value('|3+4i|', [N.abs(T('3+4i'))], 5, { complex: true });
display('conjugate', [N.fn('Conjg', T('3+4i'))], '3−4i', { complex: true });

/* ---------------------------------------------------------------- *
 * number formatting
 * ---------------------------------------------------------------- */

check('Norm1 small numbers use ×10',
  Format.numberToString(0.0001, { numberFormat: { mode: 'Norm', value: 1 } }), '1×10^-4');
check('Norm2 keeps 0.0001',
  Format.numberToString(0.0001, { numberFormat: { mode: 'Norm', value: 2 } }), '0.0001');
check('Fix 2', Format.numberToString(1 / 3, { numberFormat: { mode: 'Fix', value: 2 } }), '0.33');
check('Sci 3', Format.numberToString(12345, { numberFormat: { mode: 'Sci', value: 3 } }), '1.23×10^4');
check('ten significant digits',
  Format.numberToString(1 / 3, { numberFormat: { mode: 'Norm', value: 1 } }), '0.3333333333');
check('digit separator',
  Format.numberToString(1234567, { numberFormat: { mode: 'Norm', value: 1 }, digitSeparator: true }),
  '1,234,567');

/* ---------------------------------------------------------------- *
 * vectors
 * ---------------------------------------------------------------- */

const vctx = { vectors: { VctA: [1, 2, 3], VctB: [4, 5, 6] } };
display('vector sum', [N.fn('VctA', []), N.ch('+'), N.fn('VctB', [])], '[5 7 9]', vctx);
display('cross product', [N.fn('VctA', []), N.ch('×'), N.fn('VctB', [])], '[−3 6 −3]', vctx);
value('dot product',
  [N.fn('DotP', [N.fn('VctA', []), N.ch(','), N.fn('VctB', [])])], 32, vctx);
value('vector magnitude', [N.abs([N.fn('VctA', [])])], Math.sqrt(14), vctx);
value('angle between vectors',
  [N.fn('Angle', [N.fn('VctA', []), N.ch(','), N.fn('VctB', [])])],
  Math.acos(32 / (Math.sqrt(14) * Math.sqrt(77))) * 180 / Math.PI, vctx);

/* ---------------------------------------------------------------- *
 * verify
 * ---------------------------------------------------------------- */

display('verify true', T('1+1=2'), 'TRUE');
display('verify false', T('1+1=3'), 'FALSE');
display('verify inequality', T('3>2'), 'TRUE');

/* ---------------------------------------------------------------- */

console.log(`\n  ${pass} passed, ${fail} failed\n`);
failures.forEach(f => console.log('  FAIL ' + f + '\n'));
process.exit(fail ? 1 : 0);
