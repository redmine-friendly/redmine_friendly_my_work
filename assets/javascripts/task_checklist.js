(function () {
  'use strict';

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function request(method, url, data) {
    var meta = document.querySelector('meta[name="csrf-token"]');
    var headers = { 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'application/json' };
    if (meta) headers['X-CSRF-Token'] = meta.getAttribute('content');
    if (data) headers['Content-Type'] = 'application/json';
    return fetch(url, { method: method, headers: headers, credentials: 'same-origin', body: data ? JSON.stringify(data) : undefined })
      .then(function (r) {
        return r.json().catch(function () { return {}; }).then(function (j) {
          if (!r.ok || j.ok === false) throw j;
          return j;
        });
      });
  }

  function checklist(cfg, taskId, onBusy) {
    var T = cfg.i18n || {};
    var url = cfg.url.replace('__ID__', taskId);
    var wrap = el('div', 'mw-cl');
    var head = el('div', 'mw-cl-head');
    head.appendChild(el('span', 'mw-panel-label', T.checklist));
    var progress = el('span', 'mw-cl-progress');
    head.appendChild(progress);
    wrap.appendChild(head);
    var list = el('ul', 'mw-cl-list');
    wrap.appendChild(list);
    var add = el('textarea', 'mw-cl-add');
    add.rows = 1;
    add.placeholder = T.hint || '';
    add.setAttribute('aria-label', T.add || T.checklist || '');
    wrap.appendChild(add);
    var error = el('div', 'mw-cl-error');
    error.setAttribute('role', 'alert');
    error.hidden = true;
    wrap.appendChild(error);
    var items = [], readonly = false, dragId = null, pending = false;

    function call(method, suffix, data) {
      if (pending) return Promise.resolve();
      pending = true;
      error.hidden = true;
      onBusy(true);
      return request(method, url + suffix, data).then(function (j) {
        render(j);
        document.dispatchEvent(new CustomEvent('mywork:checklist', { detail: { id: String(taskId), progress: j.progress } }));
        return j;
      }).catch(function (j) {
        error.textContent = (j && j.errors && j.errors.length ? j.errors.join(' ') : '') || T.error || 'Error';
        error.hidden = false;
      }).then(function (j) {
        pending = false;
        onBusy(false);
        return j;
      });
    }

    function render(j) {
      items = j.items || [];
      readonly = !!j.readonly;
      var p = j.progress || { done: 0, total: 0 };
      progress.textContent = p.total ? p.done + '/' + p.total : '';
      add.hidden = readonly;
      list.textContent = '';
      items.forEach(function (it) { list.appendChild(row(it)); });
    }

    function row(it) {
      var li = el('li', 'mw-cl-item' + (it.section ? ' mw-cl-item--section' : '') + (it.done ? ' mw-cl-item--done' : ''));
      li.dataset.id = it.id;
      if (!readonly) {
        li.draggable = true;
        var handle = el('span', 'mw-cl-handle', '\u2807');
        handle.setAttribute('aria-hidden', 'true');
        li.appendChild(handle);
      }
      if (!it.section) {
        var box = el('input', 'mw-cl-check');
        box.type = 'checkbox';
        box.checked = !!it.done;
        box.disabled = readonly;
        box.setAttribute('aria-label', it.subject);
        box.addEventListener('change', function () { call('PATCH', '/' + it.id, { checklist: { done: box.checked ? '1' : '0' } }); });
        li.appendChild(box);
      }
      var text = el('span', 'mw-cl-text', it.subject);
      li.appendChild(text);
      if (!readonly) {
        text.tabIndex = 0;
        text.title = T.rename || '';
        text.addEventListener('click', function () { rename(li, text, it); });
        text.addEventListener('keydown', function (e) {
          if (e.key === 'Enter' || e.key === 'F2') { e.preventDefault(); rename(li, text, it); }
          else if (e.altKey && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) { e.preventDefault(); move(it.id, e.key === 'ArrowUp' ? -1 : 1); }
        });
        var del = el('button', 'mw-cl-del', '\u00d7');
        del.type = 'button';
        del.setAttribute('aria-label', (T.remove || 'Delete') + ': ' + it.subject);
        del.addEventListener('click', function () { call('DELETE', '/' + it.id); });
        li.appendChild(del);
        li.addEventListener('dragstart', function (e) {
          dragId = it.id;
          li.classList.add('mw-cl-item--drag');
          if (e.dataTransfer) { e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(it.id)); }
        });
        li.addEventListener('dragend', function () { dragId = null; li.classList.remove('mw-cl-item--drag'); });
        li.addEventListener('dragover', function (e) { if (dragId !== null && dragId !== it.id) e.preventDefault(); });
        li.addEventListener('drop', function (e) {
          e.preventDefault();
          if (dragId === null || dragId === it.id) return;
          var ids = items.map(function (x) { return x.id; }).filter(function (id) { return id !== dragId; });
          var rect = li.getBoundingClientRect();
          var after = e.clientY > rect.top + rect.height / 2;
          ids.splice(ids.indexOf(it.id) + (after ? 1 : 0), 0, dragId);
          reorder(ids);
        });
      }
      return li;
    }

    function rename(li, text, it) {
      if (li.querySelector('.mw-cl-edit')) return;
      var input = el('input', 'mw-cl-edit');
      input.type = 'text';
      input.maxLength = 512;
      input.value = it.subject;
      li.replaceChild(input, text);
      input.focus();
      input.select();
      var done = false;
      function finish(save) {
        if (done) return;
        done = true;
        var v = input.value.trim();
        if (save && v && v !== it.subject) { call('PATCH', '/' + it.id, { checklist: { subject: v } }); return; }
        if (input.parentNode) li.replaceChild(text, input);
        text.focus();
      }
      input.addEventListener('keydown', function (e) {
        if (e.key === 'Enter') { e.preventDefault(); finish(true); }
        else if (e.key === 'Escape') { e.preventDefault(); finish(false); }
      });
      input.addEventListener('blur', function () { finish(true); });
    }

    function move(id, delta) {
      var ids = items.map(function (x) { return x.id; });
      var i = ids.indexOf(id), j = i + delta;
      if (i < 0 || j < 0 || j >= ids.length) return;
      ids.splice(i, 1);
      ids.splice(j, 0, id);
      reorder(ids).then(function () {
        var t = list.querySelector('[data-id="' + id + '"] .mw-cl-text');
        if (t) t.focus();
      });
    }

    function reorder(ids) { return call('POST', '/reorder', { ids: ids }); }

    function grow() {
      add.style.height = 'auto';
      add.style.height = (add.scrollHeight + add.offsetHeight - add.clientHeight) + 'px';
    }
    add.addEventListener('input', grow);
    add.addEventListener('keydown', function (e) {
      if (e.key !== 'Enter' || e.shiftKey || e.isComposing) return;
      e.preventDefault();
      if (!add.value.trim()) return;
      call('POST', '', { checklist: { text: add.value } }).then(function (j) {
        if (j && j.ok) { add.value = ''; grow(); add.focus(); }
      });
    });

    call('GET', '');
    return wrap;
  }

  document.addEventListener('mywork:checklist', function (e) {
    var d = e.detail || {}, p = d.progress || {};
    document.querySelectorAll('#my-work .mw-item[data-kind="task"][data-id="' + d.id + '"] .mw-meta').forEach(function (meta) {
      var flag = meta.querySelector('.mw-flag--checklist');
      if (!p.total) { if (flag) flag.remove(); return; }
      if (!flag) { flag = el('span', 'mw-flag mw-flag--checklist'); meta.appendChild(flag); }
      flag.textContent = p.done + '/' + p.total;
      flag.classList.toggle('mw-flag--checklist-done', p.done === p.total);
    });
  });

  window.MyWorkTaskChecklist = { mount: checklist };
})();
