(function () {
  'use strict';

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function field(label, input) {
    var l = el('label', 'mw-panel-field');
    l.appendChild(el('span', 'mw-panel-label', label));
    l.appendChild(input);
    return l;
  }

  function dateInput(cls, value) {
    var i = el('input', cls);
    i.type = 'date';
    i.value = value || '';
    return i;
  }

  function button(cls, text, type) {
    var b = el('button', 'mw-panel-btn ' + cls, text);
    b.type = type || 'button';
    return b;
  }

  function sideMode() { return !!window.RF; }

  function openIssue(id, e) {
    var d = window.RF && window.RF.issueDrawer;
    var c = window.RedmineFriendlySupportConfig;
    if (!d || !d.open || !(c && c.drawer && c.drawer.enabled)) return false;
    if (e) e.preventDefault();
    d.open(String(id));
    return true;
  }

  function open(o) {
    var t = o.task || {}, T = o.i18n || {}, A = o.actions || {};
    var side = o.mode ? o.mode === 'side' : sideMode();
    var overlay = el('div', 'mw-panel ' + (side ? 'mw-panel--side' : 'mw-panel--popup'));
    var box = el('form', 'mw-panel-box');
    box.setAttribute('role', 'dialog');
    box.setAttribute('aria-modal', 'true');
    box.setAttribute('aria-labelledby', 'mw-panel-badge');
    box.noValidate = true;

    var head = el('div', 'mw-panel-head');
    var badge = el('span', 'mw-panel-badge', T.task);
    badge.id = 'mw-panel-badge';
    var x = button('mw-panel-close', '\u00d7');
    x.setAttribute('aria-label', T.close || T.cancel || 'Close');
    head.appendChild(badge);
    var timerBtn = null;
    if (A.timer) {
      timerBtn = button('mw-panel-timer', o.timerRunning ? T.timerStop : T.timerStart);
      head.appendChild(timerBtn);
    }
    head.appendChild(x);
    box.appendChild(head);

    var body = el('div', 'mw-panel-body');
    var subject = el('input', 'mw-panel-subject');
    subject.type = 'text';
    subject.maxLength = 255;
    subject.value = t.subject || '';
    subject.setAttribute('aria-label', T.subject || '');
    body.appendChild(subject);
    var note = el('textarea', 'mw-panel-note');
    note.rows = 4;
    note.value = t.note || '';
    body.appendChild(field(T.note, note));
    var dates = el('div', 'mw-panel-dates');
    var planned = dateInput('mw-panel-planned', t.planned);
    var due = dateInput('mw-panel-due', t.due);
    dates.appendChild(field(T.planned, planned));
    dates.appendChild(field(T.dueField, due));
    var prio = null;
    if (o.priorities) {
      prio = el('select', 'mw-panel-priority');
      o.priorities.forEach(function (label, i) {
        var opt = el('option', null, label);
        opt.value = i;
        if (i === (t.priority || 0)) opt.selected = true;
        prio.appendChild(opt);
      });
      dates.appendChild(field(T.priority, prio));
    }
    body.appendChild(dates);
    if (o.taskId && window.MyWorkChecklist && window.MyWorkTaskChecklist) {
      body.insertBefore(window.MyWorkTaskChecklist.mount(window.MyWorkChecklist, o.taskId, function (on) { box.classList.toggle('mw-panel-box--busy', on); }), dates);
    }
    var errors = el('div', 'mw-panel-error');
    errors.setAttribute('role', 'alert');
    errors.hidden = true;
    body.appendChild(errors);
    box.appendChild(body);

    var foot = el('div', 'mw-panel-foot');
    var tools = el('div', 'mw-panel-tools');
    var doneAction = t.done ? A.reopen : A.complete;
    var doneBtn = null, delBtn = null;
    if (doneAction) {
      doneBtn = button('mw-panel-done', t.done ? T.reopen : T.complete);
      tools.appendChild(doneBtn);
    }
    var convertBtn = null;
    if (A.convert) {
      convertBtn = button('mw-panel-convert', T.convertTitle);
      tools.appendChild(convertBtn);
    }
    if (A.remove) {
      delBtn = button('mw-panel-btn--danger mw-panel-delete', T.delete);
      tools.appendChild(delBtn);
    }
    if (o.openUrl) {
      var link = el('a', 'mw-panel-open', T.open);
      link.href = o.openUrl;
      tools.appendChild(link);
    }
    var main = el('div', 'mw-panel-main');
    var cancel = button('mw-panel-cancel', T.cancel);
    var save = button('mw-panel-btn--primary mw-panel-save', T.save, 'submit');
    main.appendChild(cancel);
    main.appendChild(save);
    foot.appendChild(tools);
    foot.appendChild(main);
    box.appendChild(foot);
    overlay.appendChild(box);

    var closed = false;
    function close() {
      if (closed) return;
      closed = true;
      if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
      document.documentElement.classList.remove('mw-panel-lock');
      document.removeEventListener('keydown', onKey, true);
      if (o.opener && o.opener.focus && document.contains(o.opener)) o.opener.focus();
    }
    function controls() {
      return Array.prototype.filter.call(box.querySelectorAll('a[href], button, input, textarea'), function (c) { return !c.disabled; });
    }
    function onKey(e) {
      if (e.key === 'Escape') {
        if (e.target && e.target.classList && e.target.classList.contains('mw-cl-edit')) return;
        e.preventDefault(); e.stopPropagation(); close(); return;
      }
      if (e.key !== 'Tab') return;
      var list = controls();
      if (!list.length) return;
      var first = list[0], last = list[list.length - 1], a = document.activeElement;
      if (e.shiftKey && (a === first || !box.contains(a))) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && (a === last || !box.contains(a))) { e.preventDefault(); first.focus(); }
    }
    function busy(on) {
      Array.prototype.forEach.call(box.querySelectorAll('button, input, textarea'), function (c) { c.disabled = on; });
    }
    function run(action, arg) {
      busy(true);
      errors.hidden = true;
      return Promise.resolve(action(arg)).then(function (r) {
        if (r && r.ok === false) throw r;
        close();
      }).catch(function (r) {
        if (closed) return;
        busy(false);
        errors.textContent = (r && r.errors && r.errors.length ? r.errors.join(' ') : (r && r.message)) || T.saveError || T.error || 'Error';
        errors.hidden = false;
      });
    }

    box.addEventListener('submit', function (e) {
      e.preventDefault();
      var s = subject.value.trim();
      if (!s) { subject.focus(); return; }
      var data = { subject: s, description: note.value, planned_date: planned.value || '', due_date: due.value || '' };
      if (prio) data.priority = parseInt(prio.value, 10);
      run(A.save, data);
    });
    x.addEventListener('click', close);
    cancel.addEventListener('click', close);
    if (timerBtn) timerBtn.addEventListener('click', function () {
      timerBtn.disabled = true;
      Promise.resolve(A.timer()).then(function (running) {
        timerBtn.disabled = false;
        if (running === false) close();
        else if (running) timerBtn.textContent = T.timerStop;
      });
    });
    if (convertBtn) convertBtn.addEventListener('click', function () { close(); A.convert(); });
    if (doneBtn) doneBtn.addEventListener('click', function () { run(doneAction); });
    if (delBtn) delBtn.addEventListener('click', function () {
      if (window.confirm(T.deleteConfirm)) run(A.remove);
    });
    overlay.addEventListener('mousedown', function (e) { if (e.target === overlay) close(); });
    document.addEventListener('keydown', onKey, true);
    document.body.appendChild(overlay);
    if (side) document.documentElement.classList.add('mw-panel-lock');
    void overlay.offsetWidth;
    overlay.classList.add('mw-panel--open');
    subject.focus();
    return { close: close, element: overlay };
  }

  window.MyWorkTaskPanel = { open: open, openIssue: openIssue };
})();
