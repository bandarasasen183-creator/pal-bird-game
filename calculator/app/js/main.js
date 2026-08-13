/*
 * main.js — boot: size the device to the window, wire the keypad, restore the
 * last session and register the offline worker.
 */
(function () {
  'use strict';

  var CW = window.CW;

  function fit() {
    var calc = document.getElementById('calc');
    var stage = document.getElementById('stage');
    calc.style.fontSize = '16px';
    // two passes: measure at a known size, then scale to fit
    for (var i = 0; i < 2; i++) {
      var w = calc.offsetWidth, h = calc.offsetHeight;
      if (!w || !h) return;
      var availW = stage.clientWidth - 8;
      var availH = stage.clientHeight - 8;
      var current = parseFloat(calc.style.fontSize);
      var scale = Math.min(availW / w, availH / h);
      var next = Math.max(7, Math.min(34, current * scale));
      calc.style.fontSize = next + 'px';
    }
  }

  function restoreContrast() {
    var l = parseFloat(localStorage.getItem('fx8200-contrast') || 'NaN');
    if (isFinite(l)) {
      document.documentElement.style.setProperty('--lcd-ink',
        'rgb(' + Math.round(90 - 70 * l) + ',' + Math.round(96 - 70 * l) + ',' + Math.round(90 - 70 * l) + ')');
    }
  }

  function boot() {
    var m = CW.UI.Machine;
    m.init(document.getElementById('lcd'), document.getElementById('status'));

    // bring back whatever was on screen last time
    var restored = m.restored;
    if (restored && restored.stat && restored.stat.rows) {
      CW.Apps.statStore.type = restored.stat.type || '1var';
      CW.Apps.statStore.rows = restored.stat.rows || [];
    }
    if (restored && restored.table) {
      CW.Apps.tableRange.start = restored.table.start;
      CW.Apps.tableRange.end = restored.table.end;
      CW.Apps.tableRange.step = restored.table.step;
    }

    CW.Keypad.attach(document.getElementById('keys'), m);
    m.setApp(new CW.Apps.CalcScreen(false));

    restoreContrast();
    fit();
    window.addEventListener('resize', fit);
    window.addEventListener('orientationchange', function () { setTimeout(fit, 120); });

    var hint = document.getElementById('hint');
    document.getElementById('hintToggle').addEventListener('click', function () {
      hint.classList.toggle('open');
    });
    document.addEventListener('click', function (e) {
      if (!hint.contains(e.target)) hint.classList.remove('open');
    });

    if ('serviceWorker' in navigator && location.protocol.indexOf('http') === 0) {
      navigator.serviceWorker.register('sw.js').catch(function () { });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
