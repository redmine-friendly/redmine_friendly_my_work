(function () {
  'use strict';
  var KEY = 'mw.calendarMove';

  function parse(s) { var p = String(s).split('-'); return new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])); }
  function shift(s, n) { var d = parse(s); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function request(method, url, data) {
    var h = { 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest' };
    if (data) h['Content-Type'] = 'application/json';
    var meta = document.querySelector('meta[name="csrf-token"]');
    if (meta) h['X-CSRF-Token'] = meta.getAttribute('content');
    return window.fetch(url, {
      method: method, credentials: 'same-origin', headers: h, body: data ? JSON.stringify(data) : undefined
    }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (j) {
        if (!r.ok) throw new Error((j && j.errors || []).join(' ') || ('HTTP ' + r.status));
        return j;
      });
    });
  }

  function remember(v) { try { window.sessionStorage.setItem(KEY, JSON.stringify(v)); } catch (e) {} }
  function recall() {
    try {
      var v = window.sessionStorage.getItem(KEY);
      window.sessionStorage.removeItem(KEY);
      return v ? JSON.parse(v) : null;
    } catch (e) { return null; }
  }

  function toast(text, isError, action) {
    var old = document.getElementById('mw-cal-toast');
    if (old) old.parentNode.removeChild(old);
    var t = el('div', 'mw-cal-toast' + (isError ? ' mw-cal-toast--error' : ''));
    t.id = 'mw-cal-toast';
    t.setAttribute('role', isError ? 'alert' : 'status');
    t.appendChild(el('span', null, text));
    if (action) {
      var b = el('button', null, action.label);
      b.type = 'button';
      b.addEventListener('click', action.run);
      t.appendChild(b);
    }
    document.body.appendChild(t);
    if (!isError) setTimeout(function () { if (t.parentNode) t.parentNode.removeChild(t); }, 10000);
    return t;
  }

  function moveRequest(cfg, it, date) {
    if (it.k === 'plan') return request('PATCH', cfg.planUrl.replace('__ID__', it.id), { planned_date: date });
    var task = {};
    task[it.f] = date;
    return request('PATCH', cfg.taskUrl.replace('__ID__', it.id), { task: task });
  }

  function toggle(cfg, cal, T) {
    var wrap = el('label', 'mw-cal-toggle');
    wrap.title = T.toggleTitle || '';
    var box = el('input');
    box.type = 'checkbox';
    box.checked = !!cfg.on;
    wrap.appendChild(box);
    wrap.appendChild(el('span', 'mw-cal-toggle-text', T.toggle));
    var err = el('span', 'mw-cal-toggle-error');
    err.setAttribute('role', 'alert');
    err.hidden = true;
    wrap.appendChild(err);
    box.addEventListener('change', function () {
      var on = box.checked;
      box.disabled = true;
      err.hidden = true;
      request('PATCH', cfg.url, { on: on ? '1' : '0' }).then(function () {
        window.location.reload();
      }, function () {
        box.checked = !on;
        box.disabled = false;
        err.textContent = T.error || 'Error';
        err.hidden = false;
      });
    });
    var head = document.querySelector('#content .rf-cal-head');
    if (head) {
      head.insertBefore(wrap, head.querySelector('button.rf-qt-btn'));
    } else {
      var bar = el('div', 'mw-cal-bar');
      bar.appendChild(wrap);
      var anchor = cal.closest('form') || cal;
      anchor.parentNode.insertBefore(bar, anchor);
    }
    return wrap;
  }

  function item(it, T) {
    var chip = it.k === 'task', personal = it.k !== 'plan';
    var cls = 'mw-cal-item ' + (chip ? 'mw-cal-task' : 'mw-cal-plan') + (personal ? ' mw-cal-personal' : '');
    if (it.done) cls += ' mw-cal-done';
    if (chip && it.over) cls += ' mw-cal-over';
    var box = el('div', cls);
    box.title = (personal ? T.task : T.plan) + ': ' + (it.p ? it.p + ' - ' : '') + it.s +
      (personal ? ' (' + (chip ? T.due : T.plan) + ')' : '');
    var a = el('a', 'mw-cal-link');
    a.href = it.u;
    if (!chip) a.appendChild(el('span', 'mw-cal-tag', T.plan));
    if (personal) a.appendChild(el('span', 'mw-cal-mark'));
    a.appendChild(el('span', 'mw-cal-subject', it.s));
    box.appendChild(a);
    if (!chip && it.due) {
      box.appendChild(el('span', 'mw-cal-due' + (it.over ? ' mw-cal-due--over' : ''), T.due + ' ' + it.dueLabel));
    }
    return box;
  }

  function openTask(cfg, it, T, opener) {
    var url = cfg.taskUrl.replace('__ID__', it.id);
    function call(method, suffix, data) {
      return request(method, url + (suffix || ''), data).then(function () { window.location.reload(); });
    }
    return window.MyWorkTaskPanel.open({
      task: { subject: it.s, note: it.n, planned: it.pd, due: it.dd, done: it.done },
      taskId: it.id,
      i18n: T,
      opener: opener,
      openUrl: it.u,
      actions: {
        save: function (task) { return call('PATCH', '', { task: task }); },
        complete: function () { return call('POST', '/complete'); },
        reopen: function () { return call('POST', '/uncomplete'); },
        remove: function () { return call('DELETE'); }
      }
    });
  }

  function init() {
    var cfg = window.MyWorkCalendar;
    var cal = document.querySelector('#content ul.cal');
    if (!cfg || !cal || !cfg.firstDay) return;
    var T = cfg.i18n || {};
    toggle(cfg, cal, T);
    if (!cfg.on) return;
    var wide = window.matchMedia ? window.matchMedia('(min-width: 900px)') : { matches: true };
    var cells = Array.prototype.slice.call(cal.querySelectorAll('li.calbody'));
    var byDay = {};
    cells.forEach(function (li, i) { byDay[shift(cfg.firstDay, i)] = li; });
    var nodes = [];
    (cfg.items || []).forEach(function (it) {
      var li = byDay[it.d];
      if (!li) return;
      var node = item(it, T);
      node.mwItem = it;
      nodes.push(node);
      li.appendChild(node);
      li.classList.add('mw-has-items');
    });
    cal.classList.add('mw-cal-on');

    function mark() {
      nodes.forEach(function (n) {
        var on = wide.matches && !n.mwItem.done;
        n.setAttribute('draggable', on ? 'true' : 'false');
        n.classList.toggle('mw-cal-draggable', on);
        n.querySelector('a').setAttribute('draggable', 'false');
      });
    }
    if (wide.addEventListener) wide.addEventListener('change', mark);
    mark();

    cal.addEventListener('click', function (e) {
      if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button !== 0) return;
      var a = e.target.closest ? e.target.closest('.mw-cal-item a.mw-cal-link') : null;
      if (!a || !cal.contains(a) || !window.MyWorkTaskPanel) return;
      var it = a.parentNode.mwItem;
      if (it.k === 'plan') { window.MyWorkTaskPanel.openIssue(it.id, e); return; }
      e.preventDefault();
      openTask(cfg, it, T, a);
    });

    var drag = null, target = null;
    function cellDate(li) { var i = cells.indexOf(li); return i < 0 ? null : shift(cfg.firstDay, i); }
    function clearTarget() { if (target) target.classList.remove('mw-cal-drop'); target = null; }
    function dropCell(e) {
      var li = e.target && e.target.closest ? e.target.closest('li.calbody') : null;
      return li && cal.contains(li) ? li : null;
    }

    cal.addEventListener('dragstart', function (e) {
      var n = e.target && e.target.closest ? e.target.closest('div.mw-cal-draggable') : null;
      if (!n || !n.mwItem) return;
      drag = { it: n.mwItem, el: n };
      n.classList.add('mw-cal-dragging');
      if (e.dataTransfer) {
        e.dataTransfer.effectAllowed = 'move';
        try { e.dataTransfer.setData('text/plain', n.mwItem.s); } catch (err) {}
      }
    });
    cal.addEventListener('dragend', function () {
      if (drag) drag.el.classList.remove('mw-cal-dragging');
      clearTarget();
      drag = null;
    });
    cal.addEventListener('dragover', function (e) {
      if (!drag) return;
      var li = dropCell(e);
      if (li !== target) clearTarget();
      var date = li && cellDate(li);
      if (!date || date === drag.it.d) return;
      e.preventDefault();
      if (e.dataTransfer) e.dataTransfer.dropEffect = 'move';
      target = li;
      li.classList.add('mw-cal-drop');
    });
    cal.addEventListener('drop', function (e) {
      if (!drag) return;
      var li = dropCell(e);
      var it = drag.it, n = drag.el, date = li && cellDate(li);
      clearTarget();
      if (!date || date === it.d) return;
      e.preventDefault();
      n.classList.add('mw-cal-saving');
      moveRequest(cfg, it, date).then(function () {
        remember({ undo: { k: it.k, id: it.id, f: it.f, d: it.d } });
        window.location.reload();
      }, function (err) {
        n.classList.remove('mw-cal-saving');
        toast((err && err.message) || T.saveError, true);
      });
    });

    var last = recall();
    if (last && last.undo) {
      toast(T.moved, false, {
        label: T.undo,
        run: function () {
          moveRequest(cfg, last.undo, last.undo.d).then(function () {
            remember({ reverted: true });
            window.location.reload();
          }, function (err) { toast((err && err.message) || T.saveError, true); });
        }
      });
    } else if (last && last.reverted) {
      toast(T.reverted, false);
    }
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init, { once: true });
  else init();
})();
