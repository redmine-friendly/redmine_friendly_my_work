(function () {
  'use strict';
  var C = window.MyWorkConfig;
  if (!C || !C.urls.search) return;
  var T = C.i18n, U = C.urls;

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function csrf() {
    var m = document.querySelector('meta[name="csrf-token"]');
    return m ? m.getAttribute('content') : '';
  }

  function call(method, url, body) {
    var opts = {
      method: method,
      credentials: 'same-origin',
      headers: { 'Accept': 'application/json', 'X-CSRF-Token': csrf(), 'X-Requested-With': 'XMLHttpRequest' }
    };
    if (body) {
      opts.headers['Content-Type'] = 'application/json';
      opts.body = JSON.stringify(body);
    }
    return fetch(url, opts).then(function (r) {
      return r.json().catch(function () { return { ok: r.ok }; });
    }).catch(function () { return { ok: false, errors: [T.error] }; });
  }

  function reloadOn(j) {
    if (j && j.ok) window.location.reload();
    return j;
  }

  function day(iso) {
    var d = new Date(iso + 'T00:00:00');
    return isNaN(d) ? iso : d.toLocaleDateString();
  }

  var ICONS = { timer: 'M7 4v16l13-8z', stop: 'M6 6h12v12H6z', plan: 'M3 5h18v16H3zM3 9h18M8 3v4M16 3v4' };

  function icon(name) {
    var ns = 'http://www.w3.org/2000/svg';
    var svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('width', '14');
    svg.setAttribute('height', '14');
    svg.setAttribute('aria-hidden', 'true');
    svg.setAttribute('fill', 'none');
    svg.setAttribute('stroke', 'currentColor');
    svg.setAttribute('stroke-width', '2');
    svg.setAttribute('stroke-linejoin', 'round');
    svg.setAttribute('class', 'mw-icon');
    var p = document.createElementNS(ns, 'path');
    p.setAttribute('d', ICONS[name]);
    svg.appendChild(p);
    return svg;
  }

  function actButton(name, title, run) {
    var b = el('button', 'mw-search-act mw-search-act--' + name);
    b.type = 'button';
    b.title = title;
    b.setAttribute('aria-label', title);
    b.appendChild(icon(name));
    b.addEventListener('mousedown', function (e) { e.preventDefault(); });
    b.addEventListener('click', function (e) { e.preventDefault(); e.stopPropagation(); run(b); });
    return b;
  }

  function timing(kind, id) {
    var r = window.MyWorkTimer && window.MyWorkTimer.current();
    return !!(r && r.kind === kind && String(r.target_id) === String(id));
  }

  function openTask(t, opener) {
    if (!t.done && window.MyWork && window.MyWork.editTask && window.MyWork.editTask(t.id, opener)) return;
    if (!window.MyWorkTaskPanel) return;
    var url = U.task.replace('__ID__', t.id);
    var x = !t.done && window.MyWork && window.MyWork.panelExtras ? window.MyWork.panelExtras(t.id, t.due, C.canConvert) : { actions: {} };
    window.MyWorkTaskPanel.open({
      task: { subject: t.subject, note: t.note, planned: t.planned, due: t.due, priority: t.priority, done: t.done },
      taskId: t.id,
      i18n: T,
      opener: opener,
      priorities: x.priorities,
      timerRunning: x.timerRunning,
      actions: {
        timer: x.actions.timer,
        convert: x.actions.convert,
        save: function (task) { return call('PATCH', url, { task: task }).then(reloadOn); },
        complete: function () { return call('POST', url + '/complete', {}).then(reloadOn); },
        reopen: function () { return call('POST', url + '/uncomplete', {}).then(reloadOn); },
        remove: function () { return call('DELETE', url, {}).then(reloadOn); }
      }
    });
  }

  function init(box) {
    var input = box.querySelector('.mw-search-input');
    var list = box.querySelector('.mw-search-results');
    var timer = null, seq = 0, active = -1;

    function items() { return Array.prototype.slice.call(list.querySelectorAll('.mw-search-item')); }

    function show(on) {
      list.hidden = !on;
      input.setAttribute('aria-expanded', on ? 'true' : 'false');
    }

    function mark(i) {
      var all = items();
      if (!all.length) { active = -1; return; }
      active = (i + all.length) % all.length;
      all.forEach(function (a, n) { a.classList.toggle('mw-search-item--active', n === active); });
      all[active].scrollIntoView({ block: 'nearest' });
    }

    function item(cls, text, meta, closedLabel) {
      var a = el('a', 'mw-search-item ' + cls);
      a.setAttribute('role', 'option');
      a.tabIndex = -1;
      a.appendChild(el('span', 'mw-search-title', text));
      var m = el('span', 'mw-search-meta', meta.filter(Boolean).join(' \u00b7 '));
      if (closedLabel) m.appendChild(el('span', 'mw-search-badge', closedLabel));
      a.appendChild(m);
      return a;
    }

    function withActions(a, kind, id, planned, canTime, savePlan) {
      var row = el('div', 'mw-search-row');
      row.appendChild(a);
      if (canTime && window.MyWorkTime) {
        var on = timing(kind, id);
        row.appendChild(actButton(on ? 'stop' : 'timer', on ? T.timerStop : T.timerStart, function () {
          show(false);
          window.MyWorkTime.toggle(kind, id);
        }));
      }
      if (window.MyWork && window.MyWork.dateMenu) {
        row.appendChild(actButton('plan', T.plan + (planned ? ' (' + day(planned) + ')' : ''), function (b) {
          window.MyWork.dateMenu(b, !!planned, function (iso) { savePlan(iso).then(reloadOn); });
        }));
      }
      return row;
    }

    function group(title, rows) {
      if (!rows.length) return;
      list.appendChild(el('div', 'mw-search-group', title));
      rows.forEach(function (r) { list.appendChild(r); });
    }

    function render(j) {
      list.innerHTML = '';
      active = -1;
      var issues = (j.issues || []).map(function (i) {
        var a = item('mw-search-item--issue' + (i.closed ? ' mw-search-item--closed' : ''), i.label, [i.project, i.status], i.closed ? T.searchClosed : null);
        a.href = U.issuePage.replace('__ID__', i.id);
        a.addEventListener('click', function (e) {
          if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button !== 0) return;
          if (window.MyWorkTaskPanel && window.MyWorkTaskPanel.openIssue(i.id, e)) show(false);
        });
        return withActions(a, 'issue', i.id, i.planned, i.can_time, function (iso) {
          return call('PATCH', U.issue.replace('__ID__', i.id) + '/plan', { planned_date: iso });
        });
      });
      var tasks = (j.tasks || []).map(function (t) {
        var a = item('mw-search-item--task' + (t.done ? ' mw-search-item--closed' : ''), t.subject,
          [t.planned && T.planned + ' ' + day(t.planned), t.due && T.dueField + ' ' + day(t.due)], t.done ? T.searchDone : null);
        a.href = '#';
        a.addEventListener('click', function (e) {
          e.preventDefault();
          show(false);
          openTask(t, input);
        });
        if (t.done) return a;
        return withActions(a, 'task', t.id, t.planned, true, function (iso) {
          return call('PATCH', U.task.replace('__ID__', t.id), { task: { planned_date: iso } });
        });
      });
      group(T.searchIssues, issues);
      group(T.searchTasks, tasks);
      if (!issues.length && !tasks.length) list.appendChild(el('div', 'mw-search-empty', T.searchEmpty));
      show(true);
    }

    function search() {
      var q = input.value.trim();
      var n = ++seq;
      if (!/^#?\d+$/.test(q) && q.length < 2) { show(false); list.innerHTML = ''; return; }
      call('GET', U.search + '?q=' + encodeURIComponent(q)).then(function (j) {
        if (n === seq && document.activeElement === input) render(j);
      });
    }

    input.addEventListener('input', function () { clearTimeout(timer); timer = setTimeout(search, 250); });
    input.addEventListener('focus', function () { if (list.childNodes.length && input.value.trim()) show(true); });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowDown') { e.preventDefault(); if (list.hidden) search(); else mark(active + 1); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); mark(active - 1); }
      else if (e.key === 'Enter') {
        var all = items();
        var target = all[active >= 0 ? active : 0];
        if (!list.hidden && target) { e.preventDefault(); target.click(); }
      } else if (e.key === 'Escape') {
        e.preventDefault();
        if (!list.hidden) show(false);
        else { input.value = ''; input.blur(); }
      }
    });
    document.addEventListener('mousedown', function (e) { if (!box.contains(e.target)) show(false); });
    document.addEventListener('keydown', function (e) {
      if (e.key !== '/' || e.ctrlKey || e.metaKey || e.altKey) return;
      var t = e.target;
      var emptyQuickAdd = t.classList && t.classList.contains('mw-qa-input') && !t.value;
      if ((!emptyQuickAdd && t.closest('input, textarea, select, [contenteditable]')) || document.querySelector('.mw-panel, .mw-dialog')) return;
      e.preventDefault();
      input.focus();
      input.select();
    });
  }

  function start() {
    document.querySelectorAll('#my-work .mw-search').forEach(init);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
