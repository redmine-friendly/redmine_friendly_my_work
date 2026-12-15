(function () {
  'use strict';
  if (window.MyWorkTimer) return;
  var LONG = 36000;
  var state = null;

  function csrf() {
    var m = document.querySelector('meta[name="csrf-token"]');
    return m ? m.getAttribute('content') : '';
  }

  function fmt(sec) {
    sec = Math.max(0, Math.floor(sec));
    var h = Math.floor(sec / 3600);
    var m = Math.floor((sec % 3600) / 60);
    return h + ':' + (m < 10 ? '0' : '') + m;
  }

  function elapsed() {
    return state ? (Date.now() - Date.parse(state.started_at)) / 1000 : 0;
  }

  function render() {
    document.querySelectorAll('.mw-timer--bar .mw-timer-start').forEach(function (b) { b.hidden = !!state; });
    document.querySelectorAll('.mw-timer--badge').forEach(function (t) {
      t.hidden = !state;
      if (!state) return;
      var e = t.querySelector('.mw-timer-elapsed');
      if (e) e.textContent = fmt(elapsed());
      var text = t.querySelector('.mw-timer-text');
      if (text && state.label) text.textContent = state.label;
      var long = elapsed() > LONG;
      t.classList.toggle('mw-timer--long', long);
      if (long) t.title = t.dataset.longTitle || ''; else t.removeAttribute('title');
    });
    document.dispatchEvent(new CustomEvent('mw:timer-tick', { detail: { running: state, elapsed: elapsed() } }));
  }

  function set(seg) {
    state = seg || null;
    render();
  }

  function bindRedirectStop(b) {
    var stop = b.querySelector('.mw-timer-stop');
    stop.addEventListener('click', function () {
      stop.disabled = true;
      fetch(b.dataset.stopUrl, {
        method: 'POST', credentials: 'same-origin',
        headers: { 'Accept': 'application/json', 'X-CSRF-Token': csrf(), 'X-Requested-With': 'XMLHttpRequest' }
      }).then(function (r) { return r.json(); }).then(function (j) {
        var url = b.dataset.timeUrl;
        if (j && j.segment) url += '?log=' + j.segment.id;
        window.location.href = url;
      }).catch(function () { stop.disabled = false; });
    });
  }

  function init() {
    var pill = document.querySelector('.mw-timer--badge');
    if (pill && pill.dataset.mode === 'inline') {
      if (pill.dataset.running) {
        try { state = JSON.parse(pill.dataset.running); } catch (e) { state = null; }
      }
    } else if (pill) {
      if (pill.dataset.started) state = { started_at: pill.dataset.started, label: '' };
      bindRedirectStop(pill);
    }
    render();
    setInterval(render, 1000);
  }

  window.MyWorkTimer = { set: set, fmt: fmt, current: function () { return state; } };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
