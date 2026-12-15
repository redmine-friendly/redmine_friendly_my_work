(function () {
  'use strict';
  var C = window.MyWorkConfig;
  if (!C || !C.timer || !C.timer.enabled) return;
  var T = C.i18n;
  var U = C.urls;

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
      var type = r.headers.get('Content-Type') || '';
      if (type.indexOf('json') < 0) return r.text().then(function (t) { return { ok: r.ok, html: t, httpStatus: r.status }; });
      return r.json().then(function (j) { j.httpStatus = r.status; return j; });
    }).catch(function () { return { ok: false, errors: [T.error], httpStatus: 0 }; });
  }

  function q(params) {
    var s = new URLSearchParams();
    Object.keys(params).forEach(function (k) { if (params[k] != null && params[k] !== '') s.append(k, params[k]); });
    return '?' + s.toString();
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function toast(text) {
    var old = document.querySelector('.mw-toast');
    if (old) old.remove();
    var t = el('div', 'mw-toast', text);
    document.body.appendChild(t);
    setTimeout(function () { t.remove(); }, 4000);
  }

  function setQueueCount(n) {
    document.querySelectorAll('#my-work [data-mw-count="time"]').forEach(function (b) {
      b.textContent = n;
      b.hidden = !(n > 0);
    });
  }

  function setTimerTitle(row, title) {
    var b = row.querySelector('[data-mw-action="timer"]');
    if (b) b.title = title;
  }

  function markRows(running, sec) {
    document.querySelectorAll('#my-work .mw-item--timing').forEach(function (r) {
      if (!running || r.dataset.kind !== running.kind || String(r.dataset.id) !== String(running.target_id)) {
        r.classList.remove('mw-item--timing');
        var e = r.querySelector('.mw-item-elapsed');
        if (e) e.remove();
        setTimerTitle(r, T.timerStart);
      }
    });
    if (!running || !running.kind) return;
    document.querySelectorAll('#my-work .mw-item[data-kind="' + running.kind + '"][data-id="' + running.target_id + '"]').forEach(function (r) {
      r.classList.add('mw-item--timing');
      setTimerTitle(r, T.timerStop);
      var e = r.querySelector('.mw-item-elapsed');
      if (!e) { e = el('span', 'mw-item-elapsed'); r.querySelector('.mw-meta').appendChild(e); }
      e.textContent = window.MyWorkTimer.fmt(sec);
    });
  }

  document.addEventListener('mw:timer-tick', function (e) { markRows(e.detail.running, e.detail.elapsed); });

  function afterStart(j) {
    if (!j.ok) { toast((j.errors || [T.error]).join(' ')); return; }
    window.MyWorkTimer.set(j.segment);
    setQueueCount(j.queue_count);
    if (j.status_change) toast(j.status_change.ok ? j.status_change.status : j.status_change.message);
    return true;
  }

  function start(params) {
    return req('POST', U.timerStart, params).then(afterStart);
  }

  function stop() {
    return req('POST', U.timerStop, {}).then(function (j) {
      if (!j.ok) { toast((j.errors || [T.error]).join(' ')); return; }
      window.MyWorkTimer.set(null);
      setQueueCount(j.queue_count);
      if (j.segment) openLog(j.segment.id);
      return false;
    });
  }

  function toggle(kind, id) {
    var r = window.MyWorkTimer && window.MyWorkTimer.current();
    if (r && r.kind === kind && String(r.target_id) === String(id)) return stop();
    var p = {};
    p[kind === 'issue' ? 'issue_id' : 'personal_task_id'] = id;
    return start(p);
  }

  document.addEventListener('click', function (e) {
    var b = e.target.closest('#my-work .mw-timer-start');
    if (b) { start({}); return; }
    b = e.target.closest('#my-work .mw-timer-stop');
    if (b) { stop(); return; }
    b = e.target.closest('#my-work [data-mw-action="timer"]');
    if (!b) return;
    var row = b.closest('.mw-item');
    if (row.classList.contains('mw-item--timing')) { stop(); return; }
    var p = {};
    p[row.dataset.kind === 'issue' ? 'issue_id' : 'personal_task_id'] = row.dataset.id;
    start(p);
  });

  function rowData(li) {
    return {
      segment_ids: li.dataset.segmentIds.split(',').map(Number),
      issue_id: li.querySelector('.mw-trow-issue').value,
      project_id: li.querySelector('.mw-trow-project').value,
      hours: li.querySelector('.mw-trow-hours').value,
      activity_id: li.querySelector('.mw-trow-activity').value,
      spent_on: li.querySelector('.mw-trow-date').value,
      comments: li.querySelector('.mw-trow-comments').value
    };
  }

  function showRowErrors(li, errors) {
    var ul = li.querySelector('.mw-trow-errors');
    ul.innerHTML = '';
    (errors || []).forEach(function (m) { ul.appendChild(el('li', null, m)); });
    ul.hidden = !(errors && errors.length);
  }

  function removeRow(li) {
    var sec = li.closest('.mw-tsection');
    li.remove();
    if (sec && !sec.querySelector('.mw-trow')) sec.remove();
    var queue = document.getElementById('mw-time-queue');
    if (queue && !queue.querySelector('.mw-trow')) {
      var empty = document.querySelector('#my-work .mw-empty');
      if (empty) empty.hidden = false;
      var btn = document.querySelector('.mw-time-log-selected');
      if (btn) btn.hidden = true;
    }
  }

  function updateToday(j) {
    var today = document.querySelector('.mw-time-today');
    if (today && j.logged_today) today.textContent = T.loggedToday.replace('%{hours}', j.logged_today);
  }

  function idsOf(li) {
    return li.dataset.segmentIds.split(',');
  }

  function queueRowsFor(ids) {
    return Array.prototype.filter.call(document.querySelectorAll('#mw-time-queue .mw-trow'), function (r) {
      return idsOf(r).some(function (x) { return ids.indexOf(x) >= 0; });
    });
  }

  function syncQueue(ids, gone) {
    queueRowsFor(ids).forEach(function (r) {
      var rowIds = idsOf(r);
      var remaining = gone ? rowIds.filter(function (x) { return ids.indexOf(x) < 0; }) : rowIds;
      if (!remaining.length) { removeRow(r); return; }
      req('GET', U.timeRow + q({ segment_id: remaining[0] })).then(function (p) {
        if (!p.html || !r.isConnected) return;
        var t = document.createElement('template');
        t.innerHTML = p.html.trim();
        var fresh = t.content.firstElementChild;
        if (!fresh || idsOf(fresh).sort().join(',') !== remaining.slice().sort().join(',')) return;
        r.replaceWith(fresh);
      });
    });
  }

  function logRows(lis) {
    if (!lis.length) return Promise.resolve(null);
    return req('POST', U.timeLog, { entries: lis.map(rowData) }).then(function (j) {
      if (!j.results) { lis.forEach(function (li) { showRowErrors(li, j.errors || [T.error]); }); return j; }
      j.results.forEach(function (r, i) {
        if (r.ok) removeRow(lis[i]); else showRowErrors(lis[i], r.errors);
      });
      setQueueCount(j.queue_count);
      updateToday(j);
      if (j.results.some(function (r) { return r.ok; })) toast(T.timeLogged);
      return j;
    });
  }

  function loadActivities(li, projectId) {
    var sel = li.querySelector('.mw-trow-activity');
    sel.innerHTML = '';
    sel.disabled = true;
    if (!projectId) return;
    req('GET', U.timeTargets + q({ project_id: projectId })).then(function (j) {
      if (!j.activities) return;
      j.activities.forEach(function (a) {
        var o = el('option', null, a.name);
        o.value = a.id;
        if (a.id === j.activity_id) o.selected = true;
        sel.appendChild(o);
      });
      sel.disabled = false;
    });
  }

  function pickTarget(li) {
    var box = li.querySelector('.mw-trow-target');
    if (box.querySelector('.mw-trow-search')) return;
    var input = el('input', 'mw-trow-search');
    input.type = 'search';
    input.placeholder = T.targetPlaceholder;
    var list = el('ul', 'mw-trow-results');
    box.appendChild(input);
    box.appendChild(list);
    input.focus();
    var timer = null;
    function choose(kind, item) {
      li.querySelector('.mw-trow-issue').value = kind === 'issue' ? item.id : '';
      li.querySelector('.mw-trow-project').value = kind === 'project' ? item.id : '';
      li.querySelector('.mw-trow-label').textContent = kind === 'project' ? T.targetProject.replace('%{name}', item.label) : item.label;
      loadActivities(li, kind === 'project' ? item.id : item.project_id);
      input.remove();
      list.remove();
    }
    function search() {
      req('GET', U.timeTargets + q({ q: input.value })).then(function (j) {
        list.innerHTML = '';
        (j.issues || []).forEach(function (i) { add('issue', i); });
        (j.projects || []).forEach(function (p) { add('project', p); });
      });
    }
    function add(kind, item) {
      var b = el('button', 'mw-trow-result', kind === 'project' ? T.targetProject.replace('%{name}', item.label) : item.label);
      b.type = 'button';
      b.addEventListener('click', function () { choose(kind, item); });
      var x = el('li');
      x.appendChild(b);
      list.appendChild(x);
    }
    input.addEventListener('input', function () { clearTimeout(timer); timer = setTimeout(search, 250); });
    input.addEventListener('keydown', function (e) { if (e.key === 'Escape') { e.stopPropagation(); input.remove(); list.remove(); } });
    search();
  }

  function editTimes(li, btn) {
    if (li.querySelector('.mw-trow-editor')) return;
    var f = el('form', 'mw-trow-editor');
    var s = el('input'); s.type = 'datetime-local'; s.value = btn.dataset.started;
    var e = el('input'); e.type = 'datetime-local'; e.value = btn.dataset.stopped;
    var ok = el('button', 'mw-btn mw-btn--primary', T.save); ok.type = 'submit';
    var no = el('button', 'mw-btn', T.cancel); no.type = 'button';
    [s, e, ok, no].forEach(function (x) { f.appendChild(x); });
    li.querySelector('.mw-trow-main').appendChild(f);
    no.addEventListener('click', function () { f.remove(); });
    f.addEventListener('submit', function (ev) {
      ev.preventDefault();
      var id = li.dataset.segmentIds;
      req('PATCH', U.timeSegment.replace('__ID__', id), { segment: { started_at: s.value, stopped_at: e.value, comments: li.querySelector('.mw-trow-comments').value } }).then(function (j) {
        if (!j.ok) { showRowErrors(li, j.errors); return; }
        var dlg = li.closest('.mw-dialog');
        var fresh = replaceRow(li, j.html);
        if (dlg) {
          fresh.querySelector('.mw-trow-check').hidden = true;
          dlg.dispatchEvent(new CustomEvent('mw:row-replaced', { detail: idsOf(fresh) }));
        }
      });
    });
  }

  function replaceRow(li, html) {
    var t = document.createElement('template');
    t.innerHTML = html.trim();
    var fresh = t.content.firstElementChild;
    li.replaceWith(fresh);
    return fresh;
  }

  function split(li) {
    var ids = li.dataset.segmentIds.split(',');
    Promise.all(ids.map(function (id) { return req('GET', U.timeRow + q({ segment_id: id, single: 1 })); })).then(function (parts) {
      parts.forEach(function (p) {
        if (!p.html) return;
        var t = document.createElement('template');
        t.innerHTML = p.html.trim();
        var part = t.content.firstElementChild;
        if (li.closest('.mw-dialog')) part.querySelector('.mw-trow-check').hidden = true;
        li.parentNode.insertBefore(part, li);
      });
      li.remove();
    });
  }

  function discard(li) {
    if (!window.confirm(T.timeDeleteConfirm)) return;
    req('DELETE', U.timeSegments, { ids: li.dataset.segmentIds.split(',').map(Number) }).then(function (j) {
      if (!j.ok) { showRowErrors(li, j.errors || [T.error]); return; }
      setQueueCount(j.queue_count);
      var dlg = li.closest('.mw-dialog');
      if (dlg) { dlg.dispatchEvent(new CustomEvent('mw:row-discarded', { detail: { li: li, ids: idsOf(li) } })); return; }
      removeRow(li);
    });
  }

  document.addEventListener('click', function (e) {
    var li = e.target.closest('.mw-trow');
    if (!li) {
      var sel = e.target.closest('.mw-time-log-selected');
      if (sel && !sel.disabled) {
        sel.disabled = true;
        logRows(Array.prototype.slice.call(document.querySelectorAll('#mw-time-queue .mw-trow')).filter(function (x) {
          return x.querySelector('.mw-trow-check').checked;
        })).then(function () { sel.disabled = false; });
      }
      return;
    }
    if (e.target.closest('.mw-trow-change')) pickTarget(li);
    else if (e.target.closest('.mw-trow-edit')) editTimes(li, e.target.closest('.mw-trow-edit'));
    else if (e.target.closest('.mw-trow-split')) split(li);
    else if (e.target.closest('.mw-trow-delete')) discard(li);
  });

  function trap(box, e) {
    var f = Array.prototype.filter.call(box.querySelectorAll('button, input, select, textarea, a[href]'), function (x) { return !x.disabled && x.offsetParent !== null; });
    if (!f.length) return;
    var first = f[0], last = f[f.length - 1];
    if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
    else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
  }

  function openLog(segmentId) {
    req('GET', U.timeRow + q({ segment_id: segmentId })).then(function (p) {
      if (!p.html) return;
      var prev = document.activeElement;
      var dlg = el('div', 'mw-dialog');
      dlg.setAttribute('role', 'dialog');
      dlg.setAttribute('aria-modal', 'true');
      var box = el('div', 'mw-dialog-box mw-dialog-box--time');
      box.tabIndex = -1;
      var list = el('ol', 'mw-list mw-tday');
      list.innerHTML = p.html.trim();
      var li = list.firstElementChild;
      li.querySelector('.mw-trow-check').hidden = true;
      var acts = el('div', 'mw-dialog-actions');
      var ok = el('button', 'mw-btn mw-btn--primary', T.timeLog); ok.type = 'button';
      var later = el('button', 'mw-btn', T.timeLater); later.type = 'button';
      acts.appendChild(ok);
      acts.appendChild(later);
      box.appendChild(list);
      box.appendChild(acts);
      dlg.appendChild(box);
      document.body.appendChild(dlg);
      var focus = li.querySelector('.mw-trow-issue').value || li.querySelector('.mw-trow-project').value ? li.querySelector('.mw-trow-hours') : li.querySelector('.mw-trow-change');
      (focus || box).focus();
      function close() {
        dlg.remove();
        if (prev && document.contains(prev)) prev.focus();
      }
      later.addEventListener('click', close);
      dlg.addEventListener('mw:row-discarded', function (e) {
        syncQueue(e.detail.ids, true);
        e.detail.li.remove();
        if (!list.firstElementChild) close();
      });
      dlg.addEventListener('mw:row-replaced', function (e) { syncQueue(e.detail, false); });
      dlg.addEventListener('click', function (e) { if (e.target === dlg) close(); });
      dlg.addEventListener('keydown', function (e) {
        if (e.key === 'Escape' && !e.target.closest('.mw-trow-search')) { e.preventDefault(); close(); }
        if (e.key === 'Tab') trap(box, e);
      });
      ok.addEventListener('click', function () {
        var rows = Array.prototype.slice.call(list.children);
        if (!rows.length) { close(); return; }
        if (ok.disabled) return;
        ok.disabled = true;
        req('POST', U.timeLog, { entries: rows.map(rowData) }).then(function (j) {
          ok.disabled = false;
          if (!j.results) { rows.forEach(function (r) { showRowErrors(r, j.errors || [T.error]); }); return; }
          var any = false;
          j.results.forEach(function (r, i) {
            if (r.ok) { any = true; syncQueue(idsOf(rows[i]), true); rows[i].remove(); }
            else showRowErrors(rows[i], r.errors || [T.error]);
          });
          setQueueCount(j.queue_count);
          updateToday(j);
          if (any) toast(T.timeLogged);
          if (!list.firstElementChild) close();
        });
      });
    });
  }

  window.MyWorkTime = { openLog: openLog, toggle: toggle };

  function init() {
    if (C.timer.logId) openLog(C.timer.logId);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
