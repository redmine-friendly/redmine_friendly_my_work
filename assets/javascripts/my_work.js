(function () {
  'use strict';
  var C = window.MyWorkConfig;
  if (!C) return;
  var T = C.i18n;

  function csrf() {
    var m = document.querySelector('meta[name="csrf-token"]');
    return m ? m.getAttribute('content') : '';
  }

  function api(method, url, body) {
    var payload = Object.assign({ view: C.view, start: C.start }, body || {});
    var opts = {
      method: method,
      credentials: 'same-origin',
      headers: { 'Accept': 'application/json', 'X-CSRF-Token': csrf(), 'X-Requested-With': 'XMLHttpRequest' }
    };
    if (method === 'GET') {
      var q = new URLSearchParams();
      Object.keys(payload).forEach(function (k) { if (payload[k] != null) q.append(k, payload[k]); });
      url += (url.indexOf('?') < 0 ? '?' : '&') + q.toString();
    } else {
      opts.headers['Content-Type'] = 'application/json';
      opts.body = JSON.stringify(payload);
    }
    return fetch(url, opts).then(function (r) {
      return r.json().catch(function () { return { ok: false, errors: [T.error] }; }).then(function (j) {
        j.httpStatus = r.status;
        if (j.ok) applyCounts(j.counts);
        return j;
      });
    }).catch(function () { return { ok: false, errors: [T.error], httpStatus: 0 }; });
  }

  function applyCounts(counts) {
    if (!counts) return;
    document.querySelectorAll('#my-work [data-mw-count]').forEach(function (b) {
      var n = counts[b.dataset.mwCount];
      if (n == null) return;
      b.textContent = n;
      b.hidden = !(n > 0);
    });
  }

  function trapFocus(container, e) {
    var list = Array.prototype.filter.call(
      container.querySelectorAll('a[href], button:not([disabled]), select, input, textarea'),
      function (x) { return !x.closest('[hidden]'); });
    if (!list.length) { e.preventDefault(); return; }
    var first = list[0], last = list[list.length - 1], a = document.activeElement;
    if (!container.contains(a) || a === container) { e.preventDefault(); (e.shiftKey ? last : first).focus(); }
    else if (e.shiftKey && a === first) { e.preventDefault(); last.focus(); }
    else if (!e.shiftKey && a === last) { e.preventDefault(); first.focus(); }
  }

  function taskUrl(id, suffix) { return C.urls.task.replace('__ID__', id) + (suffix || ''); }
  function issueUrl(id, suffix) { return C.urls.issue.replace('__ID__', id) + (suffix || ''); }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  var toastTimer;
  function toast(text, actionLabel, action) {
    var old = document.querySelector('.mw-toast');
    if (old) old.remove();
    var t = el('div', 'mw-toast', text);
    if (actionLabel) {
      var b = el('button', 'mw-toast-action', actionLabel);
      b.type = 'button';
      b.addEventListener('click', function () { t.remove(); action(); });
      t.appendChild(b);
    }
    document.body.appendChild(t);
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.remove(); }, 6000);
  }

  function showErrors(j) {
    toast((j.errors && j.errors.length ? j.errors.join(' ') : T.error));
  }

  function fromHtml(html) {
    var tpl = document.createElement('template');
    tpl.innerHTML = html.trim();
    return tpl.content.firstElementChild;
  }

  var MORE_LIMIT = 20;

  function updateMore(section, n) {
    var btn = section.querySelector('.mw-section-more');
    if (!btn) return;
    var rest = section.classList.contains('mw-section--limited') ? n - MORE_LIMIT : 0;
    btn.hidden = rest <= 0;
    btn.textContent = T.showMore.replace('%{n}', rest);
  }

  function updateCount(section) {
    if (!section) return;
    var c = section.querySelector('.mw-section-count');
    var n = section.querySelectorAll('.mw-list > .mw-item').length;
    if (c) c.textContent = n;
    section.classList.toggle('mw-section--empty', n === 0);
    updateMore(section, n);
    var mwRoot = document.getElementById('my-work');
    var empty = mwRoot && mwRoot.querySelector('.mw-empty');
    if (empty) empty.hidden = !!mwRoot.querySelector('.mw-item');
  }

  function rowsOf(dom) {
    return Array.prototype.slice.call(document.querySelectorAll('#my-work .mw-item[data-dom="' + dom + '"]'));
  }

  function removeRows(dom) {
    rowsOf(dom).forEach(function (r) {
      var s = r.closest('.mw-section');
      r.remove();
      updateCount(s);
    });
  }

  function spotsOf(dom) {
    var spots = {};
    rowsOf(dom).forEach(function (r) {
      spots[r.closest('.mw-section').dataset.mwSection] = { before: r.nextElementSibling };
    });
    return spots;
  }

  function insertRow(list, fresh, spot) {
    if (spot) {
      if (spot.before && spot.before.parentNode === list) list.insertBefore(fresh, spot.before);
      else list.appendChild(fresh);
    } else if (list.closest('.mw-section').classList.contains('mw-section--manual')) list.appendChild(fresh);
    else list.insertBefore(fresh, list.firstChild);
  }

  function serverSpot(list, p) {
    if (!('before' in p)) return null;
    if (!p.before) return { before: null };
    var b = list.querySelector('.mw-item[data-dom="' + p.before + '"]');
    return b ? { before: b } : null;
  }

  function place(row, j, override) {
    var spots = {};
    if (row) {
      spots = spotsOf(row.dataset.dom);
      removeRows(row.dataset.dom);
    }
    override = override || {};
    if (!j.placements) j.placements = [];
    var primary = null;
    var missing = false;
    j.placements.forEach(function (p) {
      var list = document.querySelector('#my-work .mw-section[data-mw-section="' + p.section + '"] .mw-list');
      if (!list) { missing = true; return; }
      var fresh = fromHtml(p.html);
      insertRow(list, fresh, override[p.section] || serverSpot(list, p) || spots[p.section]);
      updateCount(list.closest('.mw-section'));
      if (p.section === j.placement) primary = fresh;
    });
    if (!primary && missing) window.location.reload();
    return primary;
  }

  var openMenu, menuAnchor;
  function closeMenu(refocus) {
    if (!openMenu) return;
    openMenu.remove();
    openMenu = null;
    if (refocus && menuAnchor && document.contains(menuAnchor)) menuAnchor.focus();
    menuAnchor = null;
  }

  function menuKeys(m, e) {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeMenu(true); return; }
    if (e.key === 'Tab') { closeMenu(true); return; }
    if ((e.key !== 'ArrowDown' && e.key !== 'ArrowUp') || e.target.tagName === 'INPUT') return;
    e.preventDefault();
    var items = Array.prototype.slice.call(m.querySelectorAll('.mw-menu-item'));
    if (!items.length) return;
    var i = items.indexOf(document.activeElement);
    var n = items.length;
    items[e.key === 'ArrowDown' ? (i + 1) % n : (i - 1 + n) % n].focus();
  }
  document.addEventListener('click', function (e) {
    if (openMenu && !openMenu.contains(e.target)) closeMenu();
  }, true);

  function menuAt(anchor, items) {
    if (!anchor.offsetParent) {
      var card = anchor.closest('.mw-item');
      var more = card && card.querySelector('.mw-more');
      if (more) anchor = more;
    }
    closeMenu();
    var m = el('div', 'mw-menu');
    m.setAttribute('role', 'menu');
    m.addEventListener('keydown', function (e) { menuKeys(m, e); });
    items.forEach(function (it) {
      if (it === '-') { m.appendChild(el('hr')); return; }
      var b = el('button', 'mw-menu-item');
      b.type = 'button';
      b.setAttribute('role', 'menuitem');
      b.appendChild(el('span', 'mw-menu-label', it.label));
      if (it.hint) b.appendChild(el('span', 'mw-menu-hint', it.hint));
      b.addEventListener('click', function (e) {
        e.stopPropagation();
        if (!it.keepOpen) closeMenu(e.detail === 0);
        it.run(b);
      });
      m.appendChild(b);
    });
    document.body.appendChild(m);
    var r = anchor.getBoundingClientRect();
    m.style.top = (window.scrollY + r.bottom + 4) + 'px';
    m.style.left = Math.max(8, Math.min(window.scrollX + r.left, window.scrollX + document.documentElement.clientWidth - m.offsetWidth - 8)) + 'px';
    openMenu = m;
    menuAnchor = anchor;
    var first = m.querySelector('.mw-menu-item');
    if (first) first.focus();
    return m;
  }

  function dateMenu(anchor, hasValue, done) {
    var d = C.dates;
    var items = [
      { label: T.today, hint: d.today.day, run: function () { done(d.today.iso); } },
      { label: T.tomorrow, hint: d.tomorrow.day, run: function () { done(d.tomorrow.iso); } },
      { label: T.nextWeek, hint: d.nextWeek.day, run: function () { done(d.nextWeek.iso); } },
      '-',
      { label: T.pick, keepOpen: true, run: function (btn) {
        var input = el('input', 'mw-date-input');
        input.type = 'date';
        var cancelled = false;
        btn.replaceWith(input);
        function commit() {
          if (cancelled) return;
          var v = input.value;
          if (!/^\d{4}-\d{2}-\d{2}$/.test(v)) return;
          if (parseInt(v.slice(0, 4), 10) < 1900) return;
          closeMenu();
          done(v);
        }
        input.addEventListener('blur', commit);
        input.addEventListener('keydown', function (e) {
          if (e.key === 'Enter') { e.preventDefault(); commit(); }
          if (e.key === 'Escape') cancelled = true;
        });
        input.focus();
        if (input.showPicker) { try { input.showPicker(); } catch (err) {} }
      } }
    ];
    if (hasValue) items.push({ label: T.remove, run: function () { done(''); } });
    menuAt(anchor, items);
  }

  function priorityMenu(anchor, done) {
    menuAt(anchor, T.priorities.map(function (label, i) {
      return { label: label, run: function () { done(i); } };
    }));
  }

  function labelFor(iso) {
    var d = C.dates;
    if (iso === d.today.iso) return T.today;
    if (iso === d.tomorrow.iso) return T.tomorrow;
    return iso.split('-').reverse().slice(0, 2).map(function (x) { return String(parseInt(x, 10)); }).join('. ') + '.';
  }

  function addedElsewhereText(item) {
    var iso = item && (item.planned_date || item.due_date);
    return T.addedElsewhere.replace('%{when}', iso ? labelFor(iso) : '');
  }

  function initQuickAdd(form) {
    var input = form.querySelector('.mw-qa-input');
    var bar = form.querySelector('.mw-qa-bar');
    var chips = form.querySelector('.mw-qa-chips');
    var note = form.querySelector('.mw-qa-note');
    var submit = form.querySelector('.mw-qa-submit');
    var state = {};

    function reset() {
      state = {};
      if (form.dataset.mwDate) state.planned_date = form.dataset.mwDate;
      note.value = '';
      note.hidden = true;
      render();
    }

    function render() {
      chips.textContent = '';
      [['planned_date', T.plan], ['due_date', T.due]].forEach(function (p) {
        if (!state[p[0]]) return;
        addChip(p[1] + ' ' + labelFor(state[p[0]]), function () { delete state[p[0]]; render(); });
      });
      if (state.priority) addChip(T.priorities[state.priority], function () { delete state.priority; render(); });
    }

    function addChip(text, remove) {
      var c = el('span', 'mw-chip', text);
      var x = el('button', 'mw-chip-x', 'x');
      x.type = 'button';
      x.addEventListener('click', remove);
      c.appendChild(x);
      chips.appendChild(c);
    }

    input.addEventListener('focus', function () { bar.hidden = false; });
    input.addEventListener('input', function () { submit.disabled = !input.value.trim(); });
    form.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { bar.hidden = true; note.hidden = true; input.blur(); }
    });
    bar.addEventListener('click', function (e) {
      var b = e.target.closest('[data-mw-qa]');
      if (!b) return;
      var key = b.dataset.mwQa;
      if (key === 'description') { note.hidden = !note.hidden; if (!note.hidden) note.focus(); return; }
      if (key === 'priority') { priorityMenu(b, function (i) { state.priority = i; render(); }); return; }
      dateMenu(b, !!state[key], function (iso) { if (iso) state[key] = iso; else delete state[key]; render(); });
    });
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var subject = input.value.trim();
      if (!subject) return;
      var task = Object.assign({ subject: subject }, state);
      if (note.value.trim()) task.description = note.value.trim();
      submit.disabled = true;
      api('POST', C.urls.tasks, { task: task }).then(function (j) {
        if (!j.ok) { showErrors(j); submit.disabled = false; return; }
        var inserted = place(null, j);
        if (!inserted) toast(addedElsewhereText(j.item));
        input.value = '';
        submit.disabled = true;
        reset();
        input.focus();
      });
    });
    reset();
  }

  function rowOf(btn) { return btn.closest('.mw-item'); }

  function afterWrite(row) {
    return function (j) {
      if (!j.ok) { showErrors(j); return null; }
      return place(row, j);
    };
  }

  function planRow(row, iso) {
    var issue = row.dataset.kind === 'issue';
    var url = issue ? issueUrl(row.dataset.id, '/plan') : taskUrl(row.dataset.id);
    var body = issue ? { planned_date: iso } : { task: { planned_date: iso } };
    return api('PATCH', url, body).then(afterWrite(row));
  }

  var dragRow;
  function domId(row) { return row.dataset.dom; }
  function clearDropTargets() {
    document.querySelectorAll('#my-work .mw-drop-target').forEach(function (s) { s.classList.remove('mw-drop-target'); });
    var line = document.querySelector('#my-work .mw-drop-line');
    if (line) line.remove();
  }
  function dropSection(e) {
    if (!dragRow || !e.target.closest) return null;
    var s = e.target.closest('#my-work .mw-section');
    if (!s) return null;
    if (s.dataset.mwAccept && s.dataset.mwAccept !== dragRow.dataset.kind) return null;
    if (s.dataset.mwDrop) return s;
    return s.dataset.mwBucket && dragRow.closest('.mw-section') === s ? s : null;
  }
  function listRows(list) {
    return Array.prototype.filter.call(list.children, function (r) { return r.classList.contains('mw-item') && r.dataset.dom !== dragRow.dataset.dom; });
  }
  function dropIndex(list, y) {
    var rows = listRows(list);
    for (var i = 0; i < rows.length; i++) {
      var b = rows[i].getBoundingClientRect();
      if (b.height && y < b.top + b.height / 2) return { index: i, before: rows[i] };
    }
    return { index: rows.length, before: null };
  }
  function ensureAutoButton(section) {
    section.classList.add('mw-section--manual');
    var h = section.querySelector('.mw-section-title');
    if (!h || h.querySelector('.mw-section-auto')) return;
    var b = el('button', 'mw-section-auto', T.sortAuto);
    b.type = 'button';
    b.title = T.sortAuto;
    h.appendChild(b);
  }
  function saveOrder(section, ids, move, row, before) {
    var body = { section: section.dataset.mwSection, items: ids };
    if (move) body.move = move;
    return api('PATCH', C.urls.order, body).then(function (j) {
      if (!j.ok) { showErrors(j); setTimeout(function () { window.location.reload(); }, 1500); return; }
      if (!move) { ensureAutoButton(section); return; }
      var drop = {};
      drop[section.dataset.mwSection] = { before: before };
      place(row, j, drop);
      if (section.querySelector('.mw-list .mw-item')) ensureAutoButton(section);
    });
  }
  document.addEventListener('dragstart', function (e) {
    var row = e.target.closest ? e.target.closest('#my-work .mw-item[draggable="true"]') : null;
    if (!row) return;
    dragRow = row;
    row.classList.add('mw-dragging');
    e.dataTransfer.effectAllowed = 'move';
    try { e.dataTransfer.setData('text/plain', row.id); } catch (err) {}
  });
  document.addEventListener('dragover', function (e) {
    if (!dragRow) return;
    var s = dropSection(e);
    if (!s) { clearDropTargets(); return; }
    e.preventDefault();
    e.dataTransfer.dropEffect = 'move';
    if (!s.classList.contains('mw-drop-target')) { clearDropTargets(); s.classList.add('mw-drop-target'); }
    if (!s.dataset.mwBucket) return;
    var list = s.querySelector('.mw-list');
    var at = dropIndex(list, e.clientY);
    var line = document.querySelector('#my-work .mw-drop-line') || el('li', 'mw-drop-line');
    if (line.parentNode !== list || line.nextSibling !== at.before) list.insertBefore(line, at.before);
  });
  document.addEventListener('drop', function (e) {
    var s = dropSection(e);
    if (!s) return;
    e.preventDefault();
    var row = dragRow;
    var list = s.querySelector('.mw-list');
    var at = dropIndex(list, e.clientY);
    clearDropTargets();
    var same = row.closest('.mw-section') === s;
    var before = listRows(list).map(domId);
    var ids = before.slice();
    ids.splice(at.index, 0, domId(row));
    var unchanged = same && Array.prototype.filter.call(list.children, function (r) {
      return r.classList.contains('mw-item');
    }).map(domId).join() === ids.join();
    if (same && unchanged) return;
    if (same) {
      list.insertBefore(row, at.before);
      saveOrder(s, ids, null, row, at.before);
    } else {
      saveOrder(s, ids, { item: domId(row), planned_date: s.dataset.mwDate || null }, row, at.before);
    }
  });
  document.addEventListener('dragend', function () {
    if (dragRow) dragRow.classList.remove('mw-dragging');
    dragRow = null;
    clearDropTargets();
  });
  document.addEventListener('click', function (e) {
    var b = e.target.closest ? e.target.closest('#my-work .mw-section-auto') : null;
    if (!b) return;
    var s = b.closest('.mw-section');
    api('DELETE', C.urls.order, { section: s.dataset.mwSection }).then(function (j) {
      if (!j.ok) { showErrors(j); return; }
      window.location.reload();
    });
  });

  function completeTask(row) {
    if (row.dataset.busy) return Promise.resolve({ ok: false });
    row.dataset.busy = '1';
    var id = row.dataset.id;
    return api('POST', taskUrl(id, '/complete')).then(function (j) {
      delete row.dataset.busy;
      if (!j.ok) { showErrors(j); return j; }
      var spots = spotsOf(row.dataset.dom);
      removeRows(row.dataset.dom);
      if (j.stopped_segment_id) { window.MyWorkTimer && window.MyWorkTimer.set(null); window.MyWorkTime && window.MyWorkTime.openLog(j.stopped_segment_id); }
      toast(T.done, T.undo, function () {
        api('POST', taskUrl(id, '/uncomplete')).then(function (u) {
          if (!u.ok) { showErrors(u); return; }
          place(null, u, spots);
        });
      });
      return j;
    });
  }

  function completeIssue(row) {
    if (row.dataset.busy) return;
    row.dataset.busy = '1';
    api('POST', issueUrl(row.dataset.id, '/complete')).then(function (j) {
      delete row.dataset.busy;
      if (!j.ok) { showErrors(j); return; }
      removeRows(row.dataset.dom);
      if (j.stopped_segment_id) { window.MyWorkTimer && window.MyWorkTimer.set(null); window.MyWorkTime && window.MyWorkTime.openLog(j.stopped_segment_id); }
      toast(T.done + ': ' + j.status);
    });
  }

  function deleteTask(row) {
    return api('DELETE', taskUrl(row.dataset.id)).then(function (j) {
      if (j.ok) removeRows(row.dataset.dom);
      return j;
    });
  }

  function panelExtras(id, due, canConvert) {
    var o = { priorities: T.priorities, actions: {} };
    if (window.MyWorkTime && window.MyWorkTime.toggle) {
      var r = window.MyWorkTimer && window.MyWorkTimer.current();
      o.timerRunning = !!(r && r.kind === 'task' && String(r.target_id) === String(id));
      o.actions.timer = function () { return window.MyWorkTime.toggle('task', id); };
    }
    if (canConvert) o.actions.convert = function () { convertTask(null, null, { id: id, due: due }); };
    return o;
  }

  function editTask(row, opener) {
    if (!window.MyWorkTaskPanel) return;
    var title = row.querySelector('.mw-title');
    var x = panelExtras(row.dataset.id, row.dataset.due, !!row.querySelector('[data-mw-action="convert"]'));
    window.MyWorkTaskPanel.open({
      task: {
        subject: title ? title.textContent.trim() : '', note: row.dataset.description || '',
        planned: row.dataset.planned, due: row.dataset.due, priority: parseInt(row.dataset.priority, 10) || 0, done: false
      },
      taskId: row.dataset.id,
      i18n: T,
      opener: opener,
      priorities: x.priorities,
      timerRunning: x.timerRunning,
      actions: {
        timer: x.actions.timer,
        convert: x.actions.convert,
        save: function (task) {
          return api('PATCH', taskUrl(row.dataset.id), { task: task }).then(function (j) {
            if (j.ok) place(row, j);
            return j;
          });
        },
        complete: function () { return completeTask(row); },
        remove: function () { return deleteTask(row); }
      }
    });
  }

  function convertTask(row, anchor, task) {
    task = task || { id: row.dataset.id, due: row.dataset.due };
    var id = task.id;
    var dlg = el('div', 'mw-dialog');
    dlg.setAttribute('role', 'dialog');
    dlg.setAttribute('aria-modal', 'true');
    var box = el('form', 'mw-dialog-box');
    box.tabIndex = -1;
    dlg.appendChild(box);
    document.body.appendChild(dlg);
    box.focus();
    function s2(fn) { var $ = window.jQuery; return $ && $.fn && $.fn.select2 ? fn($) : null; }
    function unS2() { s2(function ($) { $(box).find('select').each(function () { if ($(this).data('select2')) $(this).select2('destroy'); }); }); }
    function close() {
      unS2();
      dlg.remove();
      if (row && anchor && !anchor.offsetParent) {
        var mw = row.querySelector('.mw-more');
        if (mw) anchor = mw;
      }
      if (anchor && document.contains(anchor)) { anchor.focus(); return; }
      var h = document.querySelector('#my-work h2');
      if (h) { h.tabIndex = -1; h.focus(); }
    }
    dlg.addEventListener('click', function (e) { if (e.target === dlg) close(); });
    dlg.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { e.preventDefault(); close(); return; }
      if (e.key === 'Tab') trapFocus(box, e);
    });

    function field(label, control) {
      var p = el('label', 'mw-field');
      p.appendChild(el('span', 'mw-field-label', label));
      p.appendChild(control);
      return p;
    }
    function select(options, value, blankLabel) {
      var s = el('select');
      if (blankLabel) { var o = el('option', null, blankLabel); o.value = ''; s.appendChild(o); }
      options.forEach(function (x) {
        var o = el('option', null, x.name);
        o.value = x.id;
        if (String(x.id) === String(value)) o.selected = true;
        s.appendChild(o);
      });
      return s;
    }

    function load(projectId) {
      api('GET', taskUrl(id, '/convert'), projectId ? { project_id: projectId } : {}).then(function (o) {
        if (o.httpStatus !== 200) { close(); showErrors(o); return; }
        unS2();
        box.textContent = '';
        box.appendChild(el('h3', null, T.convertTitle));
        var project = select(o.projects, o.project_id);
        var pick = function () { if (String(project.value) !== String(o.project_id)) load(project.value); };
        project.addEventListener('change', pick);
        box.appendChild(field(T.project, project));
        var tracker = select(o.trackers, o.tracker_id);
        var trackerField = field(T.tracker, tracker);
        if (o.tracker_hidden) trackerField.hidden = true;
        box.appendChild(trackerField);
        var assignee = select(o.assignees, o.assigned_to_id, T.nobody);
        box.appendChild(field(T.assignee, assignee));
        var due = el('input');
        due.type = 'date';
        due.value = task.due || '';
        box.appendChild(field(T.dueDate, due));
        var selectedProject = o.projects.filter(function (p) { return String(p.id) === String(o.project_id); })[0];
        var visibleToText = T.visibleTo.replace('%{project}', selectedProject ? selectedProject.name : '');
        box.appendChild(el('p', 'mw-dialog-info', visibleToText));
        var errors = el('div', 'mw-dialog-errors');
        box.appendChild(errors);
        var actions = el('div', 'mw-dialog-actions');
        var cancel = el('button', 'mw-btn', T.cancel);
        cancel.type = 'button';
        cancel.addEventListener('click', close);
        var ok = el('button', 'mw-btn mw-btn--primary', T.convert);
        ok.type = 'submit';
        actions.appendChild(cancel);
        actions.appendChild(ok);
        box.appendChild(actions);
        box.onsubmit = function (e) {
          e.preventDefault();
          ok.disabled = true;
          api('POST', taskUrl(id, '/convert'), {
            project_id: project.value, tracker_id: tracker.value,
            assigned_to_id: assignee.value, due_date: due.value
          }).then(function (j) {
            ok.disabled = false;
            if (j.ok) {
              removeRows('task-' + id);
              close();
              toast(j.checklist_skipped ? T.convertedChecklistStays : T.converted, '#' + j.issue_id, function () { window.location.href = j.issue_url; });
              return;
            }
            if (j.httpStatus === 409 && j.issue_url) { window.location.href = j.issue_url; return; }
            errors.textContent = (j.errors || [T.error]).join(' ');
            if (j.full_form_url) {
              var a = el('a', 'mw-full-form', T.fullForm);
              a.href = j.full_form_url;
              errors.appendChild(el('br'));
              errors.appendChild(a);
              errors.appendChild(el('div', 'mw-dialog-info', T.descriptionStays));
            }
          });
        };
        var wide = s2(function ($) {
          [project, tracker, assignee].forEach(function (x) { $(x).select2({ width: '100%' }); });
          $(project).on('select2:select', pick);
          return $(project).next('.select2').find('.select2-selection')[0];
        });
        (wide || project).focus();
      });
    }
    load(null);
  }

  document.addEventListener('click', function (e) {
    if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey || e.button !== 0 || !window.MyWorkTaskPanel) return;
    var a = e.target.closest ? e.target.closest('#my-work .mw-item--issue a.mw-title, #my-work .mw-item--issue a.mw-issue-id') : null;
    if (a) window.MyWorkTaskPanel.openIssue(a.closest('.mw-item').dataset.id, e);
  });

  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-mw-action]');
    if (!btn || !btn.closest('#my-work')) return;
    var row = rowOf(btn);
    if (!row) return;
    var id = row.dataset.id;
    switch (btn.dataset.mwAction) {
      case 'complete': completeTask(row); break;
      case 'issue-complete': completeIssue(row); break;
      case 'plan':
      case 'issue-plan':
        dateMenu(btn, !!row.dataset.planned, function (iso) { planRow(row, iso); });
        break;
      case 'priority':
        priorityMenu(btn, function (i) {
          api('PATCH', taskUrl(id), { task: { priority: i } }).then(afterWrite(row));
        });
        break;
      case 'uncomplete':
        api('POST', taskUrl(id, '/uncomplete')).then(function (j) {
          if (!j.ok) { showErrors(j); return; }
          place(row, j);
          toast(T.restored);
        });
        break;
      case 'edit': editTask(row, btn); break;
      case 'delete':
        if (!window.confirm(T.deleteConfirm)) return;
        deleteTask(row).then(function (j) { if (!j.ok) showErrors(j); });
        break;
      case 'convert': convertTask(row, btn); break;
    }
  });

  function readOpen(s) {
    var d = s.dataset.mwOpen === '1';
    try { var v = window.localStorage.getItem(s.dataset.mwCollapse); return v === null ? d : v === '1'; } catch (e) { return d; }
  }

  function writeOpen(s, open) {
    try { window.localStorage.setItem(s.dataset.mwCollapse, open ? '1' : '0'); } catch (e) {}
  }

  function setCollapsed(section, collapsed) {
    section.classList.toggle('mw-section--collapsed', collapsed);
    var btn = section.querySelector('.mw-section-toggle');
    if (btn) btn.setAttribute('aria-expanded', collapsed ? 'false' : 'true');
  }

  function initCollapsible() {
    document.querySelectorAll('#my-work .mw-section[data-mw-collapse]').forEach(function (section) {
      setCollapsed(section, !readOpen(section));
      var more = section.querySelector('.mw-section-more');
      if (more) {
        section.classList.add('mw-section--limited');
        updateMore(section, section.querySelectorAll('.mw-list > .mw-item').length);
        more.addEventListener('click', function () {
          section.classList.remove('mw-section--limited');
          more.hidden = true;
        });
      }
      var btn = section.querySelector('.mw-section-toggle');
      if (!btn) return;
      btn.addEventListener('click', function () {
        var collapsed = !section.classList.contains('mw-section--collapsed');
        setCollapsed(section, collapsed);
        writeOpen(section, !collapsed);
      });
    });
  }

  function editTaskById(id, opener) {
    var row = document.querySelector('#my-work .mw-item--task[data-id="' + id + '"]');
    if (!row) return false;
    editTask(row, opener);
    return true;
  }

  window.MyWork = { menuAt: menuAt, dateMenu: dateMenu, editTask: editTaskById, panelExtras: panelExtras };

  function init() {
    document.querySelectorAll('#my-work .mw-quick-add').forEach(initQuickAdd);
    initCollapsible();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
