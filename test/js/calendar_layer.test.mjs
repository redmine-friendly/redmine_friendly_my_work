import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

// Browser-side tests for calendar_layer.js. The plugin has no JS toolchain of
// its own: jsdom and the vanilla Redmine 6.0.6 calendar fixture come from the
// sibling theme repo (override with RF_THEME_DIR).
// Run: node --test test/js/calendar_layer.test.mjs
const HERE = path.dirname(fileURLToPath(import.meta.url));
const THEME = process.env.RF_THEME_DIR || path.resolve(HERE, '../../../redmine_friendly_theme');
const require = createRequire(path.join(THEME, 'package.json'));
const { JSDOM } = require('jsdom');
const FIX = readFileSync(path.join(THEME, 'test/fixtures/issues_calendar.html'), 'utf8');
const JS = readFileSync(path.resolve(HERE, '../../assets/javascripts/calendar_layer.js'), 'utf8');
const PANEL = readFileSync(path.resolve(HERE, '../../assets/javascripts/task_panel.js'), 'utf8');
const I18N = {
  toggle: 'My work', toggleTitle: 'Show', task: 'Personal task', plan: 'planned', due: 'due', error: 'Not saved',
  saveError: 'Save failed', moved: 'Moved', reverted: 'Reverted', undo: 'Undo', subject: 'Subject', note: 'Note',
  planned: 'Plan', dueField: 'Due', save: 'Save', cancel: 'Cancel', complete: 'Done', reopen: 'Not done',
  delete: 'Delete', deleteConfirm: 'Delete?', open: 'Open in My work'
};
const ITEMS = [
  { k: 'tplan', id: 1, d: '2026-08-31', s: 'First grid day', done: false, u: '/my-work/week?start=2026-08-31', due: null, n: 'Note 1', pd: '2026-08-31', dd: null, f: 'planned_date' },
  { k: 'task', id: 2, d: '2026-09-15', s: '<b>x</b>', done: true, u: '/my-work/done', due: '2026-09-15', over: false, n: '', pd: null, dd: '2026-09-15', f: 'due_date' },
  { k: 'plan', id: 578, d: '2026-10-04', s: '#578 Plan', p: 'IT', done: false, u: '/issues/578', due: '2026-09-04', dueLabel: '04.09.2026', over: true, f: 'planned_date' },
  { k: 'task', id: 4, d: '2026-09-22', s: 'Due only', done: false, u: '/x4', due: '2026-09-22', over: false, n: '', pd: null, dd: '2026-09-22', f: 'due_date' },
  { k: 'tplan', id: 5, d: '2026-09-24', s: 'Both', done: false, u: '/x5', due: '2026-09-25', dueLabel: '25.09.2026', over: false, n: '', pd: '2026-09-24', dd: '2026-09-25', f: 'planned_date' },
  { k: 'task', id: 5, d: '2026-09-25', s: 'Both', done: false, u: '/x5', due: '2026-09-25', over: true, n: '', pd: '2026-09-24', dd: '2026-09-25', f: 'due_date' },
  { k: 'task', id: 3, d: '2026-12-01', s: 'Outside grid', done: false, u: '/x', due: null }
];

function load({ on = true, items = ITEMS, head = false, fetchOk = true, wide = true, store = {}, confirm = true, drawer = null } = {}) {
  let html = FIX.replace('<head>', '<head><meta name="csrf-token" content="tok">');
  if (head) html = html.replace('<h2>', '<div class="rf-cal-head"><div class="rf-cal-title">T</div><button class="rf-qt-btn">F</button></div><h2>');
  const dom = new JSDOM(html, { url: 'http://localhost/issues/calendar', runScripts: 'outside-only' });
  const w = dom.window;
  const calls = [];
  for (const [k, v] of Object.entries(store)) w.sessionStorage.setItem(k, v);
  w.matchMedia = () => ({ matches: wide, addEventListener() {} });
  w.confirm = () => confirm;
  w.fetch = (url, opts) => { calls.push({ url, opts, body: opts.body ? JSON.parse(opts.body) : null }); return Promise.resolve({ ok: fetchOk, status: fetchOk ? 200 : 422, json: () => Promise.resolve(fetchOk ? { ok: true } : { errors: ['Bad'] }) }); };
  let reloaded = 0;
  w.__reload = () => { reloaded++; };
  w.MyWorkCalendar = { firstDay: '2026-08-31', on, url: '/my-work/calendar-layer', taskUrl: '/my-work/tasks/__ID__',
    planUrl: '/my-work/issues/__ID__/plan', items, i18n: I18N };
  if (drawer) {
    w.RF = { issueDrawer: drawer };
    w.RedmineFriendlySupportConfig = { drawer: { enabled: true } };
  }
  w.eval(PANEL);
  w.eval(JS.replace(/window\.location\.reload\(\)/g, 'window.__reload()'));
  w.document.dispatchEvent(new w.Event('DOMContentLoaded'));
  return { w, d: w.document, calls, reloaded: () => reloaded };
}
const cells = (d) => [...d.querySelectorAll('ul.cal li.calbody')];
const cell = (d, iso) => cells(d)[(Date.parse(iso + 'T00:00:00Z') - Date.UTC(2026, 7, 31)) / 864e5];
const tick = () => new Promise((r) => setTimeout(r, 0));
const node = (d, iso, i = 0) => cell(d, iso).querySelectorAll('.mw-cal-item')[i];
function fire(w, el, type) { const e = new w.Event(type, { bubbles: true, cancelable: true }); e.dataTransfer = { setData() {}, effectAllowed: '', dropEffect: '' }; el.dispatchEvent(e); return e; }
function dnd(w, src, dst) { fire(w, src, 'dragstart'); const over = fire(w, dst, 'dragover'); const drop = fire(w, dst, 'drop'); fire(w, src, 'dragend'); return { over, drop }; }
function click(w, el, opts = {}) { const e = new w.MouseEvent('click', { bubbles: true, cancelable: true, button: 0, ...opts }); el.dispatchEvent(e); return e; }

test('items land in the cell of their day, across month boundaries', () => {
  const { d } = load();
  assert.equal(cell(d, '2026-08-31').querySelector('.mw-cal-item .mw-cal-subject').textContent, 'First grid day');
  assert.equal(cell(d, '2026-08-31').querySelector('p.day-num').textContent.trim().split(/\s/)[0], '31');
  assert.equal(cell(d, '2026-10-04').querySelector('.mw-cal-plan .mw-cal-subject').textContent, '#578 Plan');
  assert.equal(cell(d, '2026-10-04').querySelector('p.day-num').textContent.trim().split(/\s/)[0], '4');
  assert.equal(d.querySelectorAll('.mw-cal-item').length, 6, 'item outside the grid is skipped');
  assert.ok(cell(d, '2026-09-15').classList.contains('mw-has-items'));
  assert.ok(!cell(d, '2026-09-16').classList.contains('mw-has-items'));
});

test('items never use core or theme event classes', () => {
  const { d } = load();
  for (const e of d.querySelectorAll('.mw-cal-item')) {
    for (const c of ['issue', 'starting', 'ending', 'rf-cal-ev']) assert.ok(!e.classList.contains(c), c);
    assert.equal(e.querySelector('a.issue'), null);
  }
});

test('text is inserted as text, not HTML', () => {
  const { d } = load();
  const s = cell(d, '2026-09-15').querySelector('.mw-cal-subject');
  assert.equal(s.textContent, '<b>x</b>');
  assert.equal(s.querySelector('b'), null);
});

test('due chip vs planned label, like an issue and its plan', () => {
  const { d } = load();
  const done = node(d, '2026-09-15');
  assert.ok(done.classList.contains('mw-cal-task') && done.classList.contains('mw-cal-done'));
  assert.equal(done.querySelector('a').getAttribute('href'), '/my-work/done');
  assert.equal(done.querySelector('.mw-cal-tag'), null, 'due chip has no planned tag');
  assert.equal(done.querySelector('.mw-cal-due'), null, 'due chip is the due date itself');
  const chip = node(d, '2026-09-25');
  assert.ok(chip.classList.contains('mw-cal-over'));
  assert.equal(chip.getAttribute('title'), 'Personal task: Both (due)');
  const tplan = node(d, '2026-09-24');
  assert.ok(tplan.classList.contains('mw-cal-plan') && tplan.classList.contains('mw-cal-personal'));
  assert.equal(tplan.querySelector('.mw-cal-tag').textContent, 'planned');
  assert.ok(tplan.querySelector('.mw-cal-mark'));
  assert.equal(tplan.querySelector('.mw-cal-due').textContent, 'due 25.09.2026');
  assert.equal(tplan.getAttribute('title'), 'Personal task: Both (planned)');
  const plan = node(d, '2026-10-04');
  assert.ok(!plan.classList.contains('mw-cal-personal'));
  assert.equal(plan.querySelector('.mw-cal-mark'), null);
  assert.equal(plan.getAttribute('title'), 'planned: IT - #578 Plan');
  const due = plan.querySelector('.mw-cal-due');
  assert.equal(due.textContent, 'due 04.09.2026');
  assert.ok(due.classList.contains('mw-cal-due--over'));
});

test('layer off: switch is shown unchecked, no items', () => {
  const { d } = load({ on: false });
  const box = d.querySelector('.mw-cal-toggle input');
  assert.equal(box.checked, false);
  assert.equal(d.querySelectorAll('.mw-cal-item').length, 0);
  assert.equal(d.querySelector('.mw-cal-on'), null);
});

test('switch goes above the calendar form without the theme header', () => {
  const { d } = load();
  const bar = d.querySelector('.mw-cal-bar');
  assert.ok(bar);
  assert.equal(bar.nextElementSibling, d.querySelector('ul.cal').closest('form'));
  assert.equal(bar.querySelector('.mw-cal-toggle-text').textContent, 'My work');
});

test('switch goes into the theme header before the filter button', () => {
  const { d } = load({ head: true });
  const head = d.querySelector('.rf-cal-head');
  const t = head.querySelector('.mw-cal-toggle');
  assert.ok(t);
  assert.equal(t.nextElementSibling, head.querySelector('button.rf-qt-btn'));
  assert.equal(d.querySelector('.mw-cal-bar'), null);
});

test('toggling saves the preference and reloads', async () => {
  const { w, d, calls, reloaded } = load({ on: false });
  const box = d.querySelector('.mw-cal-toggle input');
  box.checked = true;
  box.dispatchEvent(new w.Event('change', { bubbles: true }));
  await tick(); await tick();
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, '/my-work/calendar-layer');
  assert.equal(calls[0].opts.method, 'PATCH');
  assert.deepEqual(calls[0].body, { on: '1' });
  assert.equal(calls[0].opts.headers['X-CSRF-Token'], 'tok');
  assert.equal(reloaded(), 1);
});

test('failed save reverts the switch and shows an error', async () => {
  const { w, d, reloaded } = load({ on: true, fetchOk: false });
  const box = d.querySelector('.mw-cal-toggle input');
  box.checked = false;
  box.dispatchEvent(new w.Event('change', { bubbles: true }));
  await tick(); await tick();
  assert.equal(box.checked, true);
  assert.equal(box.disabled, false);
  const err = d.querySelector('.mw-cal-toggle-error');
  assert.equal(err.hidden, false);
  assert.equal(err.textContent, 'Not saved');
  assert.equal(reloaded(), 0);
});

test('open items are draggable on desktop, done items and narrow screens are not', () => {
  const { d } = load();
  assert.equal(node(d, '2026-08-31').getAttribute('draggable'), 'true');
  assert.equal(node(d, '2026-10-04').getAttribute('draggable'), 'true');
  assert.equal(node(d, '2026-09-15').getAttribute('draggable'), 'false');
  assert.equal(node(d, '2026-08-31').querySelector('a').getAttribute('draggable'), 'false');
  const narrow = load({ wide: false });
  assert.equal(node(narrow.d, '2026-08-31').getAttribute('draggable'), 'false');
});

test('dragging a personal planned label moves the planned date and offers undo after reload', async () => {
  const { w, d, calls, reloaded } = load();
  const { over } = dnd(w, node(d, '2026-08-31'), cell(d, '2026-09-03'));
  assert.ok(over.defaultPrevented);
  await tick(); await tick();
  assert.equal(calls[0].url, '/my-work/tasks/1');
  assert.equal(calls[0].opts.method, 'PATCH');
  assert.equal(calls[0].opts.headers['X-CSRF-Token'], 'tok');
  assert.deepEqual(calls[0].body, { task: { planned_date: '2026-09-03' } });
  assert.equal(reloaded(), 1);
  assert.deepEqual(JSON.parse(w.sessionStorage.getItem('mw.calendarMove')), { undo: { k: 'tplan', id: 1, f: 'planned_date', d: '2026-08-31' } });
});

test('dragging a personal due chip moves the due date', async () => {
  const { w, d, calls } = load();
  dnd(w, node(d, '2026-09-22'), cell(d, '2026-10-01'));
  await tick();
  assert.deepEqual(calls[0].body, { task: { due_date: '2026-10-01' } });
});

test('dragging a plan moves the plan date', async () => {
  const { w, d, calls } = load();
  dnd(w, node(d, '2026-10-04'), cell(d, '2026-09-30'));
  await tick();
  assert.equal(calls[0].url, '/my-work/issues/578/plan');
  assert.deepEqual(calls[0].body, { planned_date: '2026-09-30' });
});

test('drop on the same day is refused, failed move shows an error toast', async () => {
  const { w, d, calls } = load();
  const same = dnd(w, node(d, '2026-08-31'), cell(d, '2026-08-31'));
  assert.ok(!same.over.defaultPrevented);
  assert.equal(calls.length, 0);
  const bad = load({ fetchOk: false });
  dnd(bad.w, node(bad.d, '2026-08-31'), cell(bad.d, '2026-09-01'));
  await tick(); await tick();
  const t = bad.d.getElementById('mw-cal-toast');
  assert.equal(t.getAttribute('role'), 'alert');
  assert.equal(t.textContent, 'Bad');
  assert.equal(bad.reloaded(), 0);
});

test('undo toast restores the previous date', async () => {
  const store = { 'mw.calendarMove': JSON.stringify({ undo: { k: 'plan', id: 578, f: 'planned_date', d: '2026-10-04' } }) };
  const { w, d, calls, reloaded } = load({ store });
  const t = d.getElementById('mw-cal-toast');
  assert.equal(t.querySelector('span').textContent, 'Moved');
  t.querySelector('button').click();
  await tick(); await tick();
  assert.equal(calls[0].url, '/my-work/issues/578/plan');
  assert.deepEqual(calls[0].body, { planned_date: '2026-10-04' });
  assert.equal(reloaded(), 1);
  assert.deepEqual(JSON.parse(w.sessionStorage.getItem('mw.calendarMove')), { reverted: true });
});

test('click on a personal item opens the task panel (popup without the theme)', () => {
  const { w, d } = load();
  const e = click(w, node(d, '2026-08-31').querySelector('a'));
  assert.ok(e.defaultPrevented);
  const panel = d.querySelector('.mw-panel');
  assert.ok(panel.classList.contains('mw-panel--popup'));
  assert.ok(panel.querySelector('[role="dialog"]'));
  assert.equal(d.querySelector('.mw-panel-subject').value, 'First grid day');
  assert.equal(d.querySelector('.mw-panel-note').value, 'Note 1');
  assert.equal(d.querySelector('.mw-panel-planned').value, '2026-08-31');
  assert.equal(d.querySelector('.mw-panel-due').value, '');
  assert.equal(d.querySelector('.mw-panel-open').getAttribute('href'), '/my-work/week?start=2026-08-31');
  assert.equal(d.activeElement, d.querySelector('.mw-panel-subject'));
  d.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  assert.equal(d.querySelector('.mw-panel'), null);
  click(w, node(d, '2026-09-25').querySelector('a'));
  assert.equal(d.querySelector('.mw-panel-due').value, '2026-09-25', 'due chip opens the same panel');
  d.querySelector('.mw-panel-close').click();
  assert.equal(d.querySelector('.mw-panel'), null);
  assert.ok(!click(w, node(d, '2026-08-31').querySelector('a'), { ctrlKey: true }).defaultPrevented);
  assert.ok(!click(w, node(d, '2026-10-04').querySelector('a')).defaultPrevented, 'plan link without drawer');
  assert.equal(d.querySelector('.mw-panel'), null);
});

test('with the theme the panel slides in from the side and plans open in the issue drawer', () => {
  const opened = [];
  const { w, d } = load({ drawer: { open: (id) => opened.push(id) } });
  click(w, node(d, '2026-08-31').querySelector('a'));
  assert.ok(d.querySelector('.mw-panel').classList.contains('mw-panel--side'));
  d.querySelector('.mw-panel-cancel').click();
  assert.ok(click(w, node(d, '2026-10-04').querySelector('a')).defaultPrevented);
  assert.deepEqual(opened, ['578']);
});

test('panel saves subject, note and dates', async () => {
  const { w, d, calls, reloaded } = load();
  click(w, node(d, '2026-08-31').querySelector('a'));
  d.querySelector('.mw-panel-subject').value = '  New name ';
  d.querySelector('.mw-panel-note').value = 'More';
  d.querySelector('.mw-panel-planned').value = '';
  d.querySelector('.mw-panel-due').value = '2026-09-10';
  d.querySelector('form.mw-panel-box').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await tick(); await tick();
  assert.equal(calls[0].url, '/my-work/tasks/1');
  assert.equal(calls[0].opts.method, 'PATCH');
  assert.deepEqual(calls[0].body, { task: { subject: 'New name', description: 'More', planned_date: '', due_date: '2026-09-10' } });
  assert.equal(reloaded(), 1);
});

test('panel completes, reopens and deletes', async () => {
  const a = load();
  click(a.w, node(a.d, '2026-08-31').querySelector('a'));
  a.d.querySelector('.mw-panel-done').click();
  await tick(); await tick();
  assert.equal(a.calls[0].url, '/my-work/tasks/1/complete');
  assert.equal(a.calls[0].opts.method, 'POST');

  const b = load();
  click(b.w, node(b.d, '2026-09-15').querySelector('a'));
  assert.equal(b.d.querySelector('.mw-panel-done').textContent, 'Not done');
  b.d.querySelector('.mw-panel-done').click();
  await tick();
  assert.equal(b.calls[0].url, '/my-work/tasks/2/uncomplete');

  const c = load({ confirm: false });
  click(c.w, node(c.d, '2026-08-31').querySelector('a'));
  c.d.querySelector('.mw-panel-delete').click();
  assert.equal(c.calls.length, 0, 'cancelled confirm sends nothing');
  const e = load();
  click(e.w, node(e.d, '2026-08-31').querySelector('a'));
  e.d.querySelector('.mw-panel-delete').click();
  await tick();
  assert.equal(e.calls[0].url, '/my-work/tasks/1');
  assert.equal(e.calls[0].opts.method, 'DELETE');
});

test('panel shows server errors and stays open', async () => {
  const { w, d, reloaded } = load({ fetchOk: false });
  click(w, node(d, '2026-08-31').querySelector('a'));
  d.querySelector('form.mw-panel-box').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await tick(); await tick(); await tick();
  const err = d.querySelector('.mw-panel-error');
  assert.equal(err.hidden, false);
  assert.equal(err.textContent, 'Bad');
  assert.equal(d.querySelector('.mw-panel-save').disabled, false);
  assert.equal(reloaded(), 0);
});
