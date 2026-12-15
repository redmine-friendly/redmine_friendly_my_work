(function () {
  'use strict';
  var C = window.MyWorkIssueActions;
  if (!C) return;
  var T = C.i18n, U = C.urls, D = C.dates;
  var openMenu = null, menuAnchor = null;

  function csrf() {
    var m = document.querySelector('meta[name="csrf-token"]');
    return m ? m.getAttribute('content') : '';
  }

  function req(method, url, body) {
    var opts = {
      method: method, credentials: 'same-origin',
      headers: { 'Accept': 'application/json', 'X-CSRF-Token': csrf(), 'X-Requested-With': 'XMLHttpRequest' }
    };
    if (body) { opts.headers['Content-Type'] = 'application/json'; opts.body = JSON.stringify(body); }
    return fetch(url, opts).then(function (r) {
      return r.json().catch(function () { return { ok: false, errors: [T.error] }; });
    }).catch(function () { return { ok: false, errors: [T.error] }; });
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function toast(text) {
    var old = document.querySelector('.mw-ia-toast');
    if (old) old.remove();
    var t = el('div', 'mw-ia-toast', text);
    t.setAttribute('role', 'status');
    document.body.appendChild(t);
    setTimeout(function () { t.remove(); }, 4000);
  }

  function fail(j) {
    toast((j && j.errors || [T.error]).join(' '));
  }

  function validIso(v) {
    return /^\d{4}-\d{2}-\d{2}$/.test(v) && parseInt(v.slice(0, 4), 10) >= 1900;
  }

  function closeMenu(refocus) {
    if (!openMenu) return;
    openMenu.remove();
    openMenu = null;
    if (refocus && menuAnchor) menuAnchor.focus();
    menuAnchor = null;
  }

  function dateMenu(anchor, hasValue, done) {
    closeMenu();
    var m = el('div', 'mw-ia-menu');
    m.setAttribute('role', 'menu');
    function add(label, hint, run) {
      var b = el('button', 'mw-ia-menu-item');
      b.type = 'button';
      b.setAttribute('role', 'menuitem');
      b.appendChild(el('span', null, label));
      if (hint) b.appendChild(el('span', 'mw-ia-hint', hint));
      b.addEventListener('click', function () { run(b); });
      m.appendChild(b);
    }
    add(T.today, D.today.day, function () { closeMenu(true); done(D.today.iso); });
    add(T.tomorrow, D.tomorrow.day, function () { closeMenu(true); done(D.tomorrow.iso); });
    add(T.nextWeek, D.nextWeek.day, function () { closeMenu(true); done(D.nextWeek.iso); });
    add(T.pick, null, function (btn) {
      var input = el('input', 'mw-ia-date');
      input.type = 'date';
      var cancelled = false;
      btn.replaceWith(input);
      function commit() {
        if (cancelled || !validIso(input.value)) return;
        var v = input.value;
        closeMenu(true);
        done(v);
      }
      input.addEventListener('blur', commit);
      input.addEventListener('keydown', function (e) {
        if (e.key === 'Enter') { e.preventDefault(); commit(); }
        if (e.key === 'Escape') { cancelled = true; closeMenu(true); }
      });
      input.focus();
      if (input.showPicker) { try { input.showPicker(); } catch (err) {} }
    });
    if (hasValue) add(T.unplan, null, function () { closeMenu(true); done(''); });
    document.body.appendChild(m);
    var r = anchor.getBoundingClientRect();
    m.style.top = (window.scrollY + r.bottom + 4) + 'px';
    m.style.left = Math.max(8, Math.min(window.scrollX + r.left, window.scrollX + document.documentElement.clientWidth - m.offsetWidth - 8)) + 'px';
    openMenu = m;
    menuAnchor = anchor;
    m.querySelector('.mw-ia-menu-item').focus();
  }

  function pickDialog(done) {
    var old = document.querySelector('.mw-ia-dialog');
    if (old) old.remove();
    var back = el('div', 'mw-ia-dialog');
    var box = el('div', 'mw-ia-dialog-box');
    box.setAttribute('role', 'dialog');
    box.setAttribute('aria-modal', 'true');
    box.setAttribute('aria-label', T.plan);
    var input = el('input', 'mw-ia-date');
    input.type = 'date';
    input.value = D.today.iso;
    var row = el('div', 'mw-ia-dialog-actions');
    var save = el('button', 'mw-ia-btn mw-ia-btn--primary', T.save);
    var cancel = el('button', 'mw-ia-btn', T.cancel);
    save.type = cancel.type = 'button';
    function close() { back.remove(); }
    function commit() {
      if (!validIso(input.value)) { input.focus(); return; }
      close();
      done(input.value);
    }
    save.addEventListener('click', commit);
    cancel.addEventListener('click', close);
    back.addEventListener('mousedown', function (e) { if (e.target === back) close(); });
    box.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { e.preventDefault(); close(); }
      if (e.key === 'Enter' && e.target === input) { e.preventDefault(); commit(); }
    });
    box.appendChild(el('div', 'mw-ia-dialog-title', T.plan));
    box.appendChild(input);
    row.appendChild(cancel);
    row.appendChild(save);
    box.appendChild(row);
    back.appendChild(box);
    document.body.appendChild(back);
    input.focus();
  }

  function startTimer(issueId) {
    return req('POST', U.timerStart, { issue_id: issueId }).then(function (j) {
      if (!j.ok) { fail(j); return null; }
      if (window.MyWorkTimer) window.MyWorkTimer.set(j.segment);
      if (j.status_change && j.status_change.ok) { window.location.reload(); return null; }
      if (j.status_change) toast(j.status_change.message);
      else if (j.stopped_segment_id) toast(T.switched);
      return j;
    });
  }

  function stopTimer() {
    return req('POST', U.timerStop, {}).then(function (j) {
      if (!j.ok) { fail(j); return; }
      window.location.href = U.time + (j.segment ? '?log=' + j.segment.id : '');
    });
  }

  function timerButton(box, timing) {
    var b = el('a', 'mw-ia-timer' + (timing ? ' mw-ia-timer--on' : ''));
    b.appendChild(el('span', 'mw-ia-timer-icon', timing ? '\u25A0' : '\u25B6'));
    b.appendChild(document.createTextNode(' ' + (timing ? T.timerStop : T.timerStart)));
    b.href = '#';
    b.setAttribute('role', 'button');
    if (!timing && box.dataset.mine !== 'true') b.title = T.notAssigned;
    b.addEventListener('click', function (e) {
      e.preventDefault();
      if (b.classList.contains('mw-ia-busy')) return;
      b.classList.add('mw-ia-busy');
      var p = b.classList.contains('mw-ia-timer--on') ? stopTimer() : startTimer(box.dataset.issueId).then(function (j) {
        if (j) refreshTimerButtons(box, true);
      });
      p.then(function () { b.classList.remove('mw-ia-busy'); });
    });
    return b;
  }

  function refreshTimerButtons(box, timing) {
    box.dataset.timing = timing ? 'true' : 'false';
    document.querySelectorAll('.mw-ia-timer').forEach(function (b) { b.remove(); });
    if (box.dataset.canTime !== 'true') return;
    document.querySelectorAll('#content > .contextual').forEach(function (c) {
      if (c.classList.contains('next-prev-links')) return;
      c.insertBefore(timerButton(box, timing), c.firstChild);
    });
  }

  function initDetail() {
    var box = document.querySelector('.mw-issue-plan');
    if (!box) return;
    refreshTimerButtons(box, box.dataset.timing === 'true');
    var btn = box.querySelector('[data-mw-action="plan-menu"]');
    btn.addEventListener('click', function () {
      if (openMenu && menuAnchor === btn) { closeMenu(true); return; }
      dateMenu(btn, !!box.dataset.planned, function (iso) {
        req('PATCH', U.plan.replace('__ID__', box.dataset.issueId), { planned_date: iso, compact: 1 }).then(function (j) {
          if (!j.ok) { fail(j); return; }
          box.dataset.planned = j.planned_date || '';
          btn.querySelector('.mw-ia-plan-text').textContent = j.label;
          document.dispatchEvent(new CustomEvent('mw:issue-plan-changed', { detail: { iso: j.planned_date || '' } }));
          toast(T.saved);
        });
      });
    });
    document.addEventListener('mw:timer-tick', function (e) {
      var r = e.detail.running;
      var on = !!(r && r.kind === 'issue' && String(r.target_id) === box.dataset.issueId);
      if (on !== (box.dataset.timing === 'true') && r && r.kind) refreshTimerButtons(box, on);
    });
  }

  function bulkPlan(ids, iso) {
    req('PATCH', U.bulkPlan, { issue_ids: ids.split(','), planned_date: iso }).then(function (j) {
      if (!j.ok) { fail(j); return; }
      toast(j.message);
    });
  }

  document.addEventListener('click', function (e) {
    var a = e.target.closest('#context-menu a[data-mw-action]');
    if (!a) return;
    e.preventDefault();
    var act = a.dataset.mwAction;
    if (act === 'timer') startTimer(a.dataset.issueId);
    else if (act === 'plan') bulkPlan(a.dataset.ids, a.dataset.date);
    else if (act === 'plan-pick') { var ids = a.dataset.ids; pickDialog(function (iso) { bulkPlan(ids, iso); }); }
  });

  document.addEventListener('mousedown', function (e) {
    if (openMenu && !openMenu.contains(e.target) && e.target !== menuAnchor && !(menuAnchor && menuAnchor.contains(e.target))) closeMenu();
  });
  document.addEventListener('keydown', function (e) {
    if (!openMenu) return;
    if (e.key === 'Escape') { e.preventDefault(); closeMenu(true); return; }
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    var items = Array.prototype.slice.call(openMenu.querySelectorAll('.mw-ia-menu-item'));
    var i = items.indexOf(document.activeElement);
    if (i < 0) return;
    e.preventDefault();
    items[(i + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length].focus();
  });

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', initDetail);
  else initDetail();
})();
