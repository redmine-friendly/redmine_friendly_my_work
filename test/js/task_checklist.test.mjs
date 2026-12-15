import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const THEME = process.env.RF_THEME_DIR || path.resolve(HERE, '../../../redmine_friendly_theme');
const require = createRequire(path.join(THEME, 'package.json'));
const { JSDOM } = require('jsdom');
const PANEL = readFileSync(path.resolve(HERE, '../../assets/javascripts/task_panel.js'), 'utf8');
const CHECKLIST = readFileSync(path.resolve(HERE, '../../assets/javascripts/task_checklist.js'), 'utf8');
const T = { task: 'Task', subject: 'Subject', note: 'Note', planned: 'Plan', dueField: 'Due', save: 'Save', cancel: 'Cancel' };
const CL = { url: '/my-work/tasks/__ID__/checklist', i18n: { checklist: 'Checklist', hint: 'Add', error: 'Err', remove: 'Delete' } };
const tick = () => new Promise((r) => setTimeout(r, 0));
const ticks = async (n = 6) => { for (let i = 0; i < n; i++) await tick(); };
const res = (status, body) => ({ ok: status < 300, status, json: () => Promise.resolve(body) });
const payload = (items, extra = {}) => ({
  ok: true, items,
  progress: { done: items.filter((i) => !i.section && i.done).length, total: items.filter((i) => !i.section).length },
  ...extra
});
const ITEMS = [{ id: 1, subject: 'Prep', section: true, done: false }, { id: 2, subject: 'A', section: false, done: false },
  { id: 3, subject: 'B', section: false, done: true }];

function panel(handler, opts = {}) {
  const dom = new JSDOM('<!doctype html><head><meta name="csrf-token" content="tok"></head><body></body>', { url: 'http://localhost/', runScripts: 'outside-only' });
  const w = dom.window;
  const calls = [];
  w.fetch = (url, o) => { calls.push({ url, method: o.method, body: o.body ? JSON.parse(o.body) : null, headers: o.headers }); return Promise.resolve(handler({ url, method: o.method }, calls.length)); };
  if (opts.config !== false) w.MyWorkChecklist = CL;
  const events = [];
  w.document.addEventListener('mywork:checklist', (e) => events.push(e.detail));
  w.eval(PANEL);
  w.eval(CHECKLIST);
  w.MyWorkTaskPanel.open({ task: { subject: 'Trip' }, i18n: T, mode: 'popup', taskId: 'taskId' in opts ? opts.taskId : 7,
    actions: { save: () => ({ ok: true }) } });
  return { w, d: w.document, calls, events };
}
const subjects = (d) => [...d.querySelectorAll('.mw-cl-item .mw-cl-text')].map((e) => e.textContent);

test('no checklist without config or task id', async () => {
  let p = panel(() => res(200, payload(ITEMS)), { config: false });
  assert.equal(p.d.querySelector('.mw-cl'), null);
  p = panel(() => res(200, payload(ITEMS)), { taskId: null });
  assert.equal(p.d.querySelector('.mw-cl'), null);
  assert.equal(p.calls.length, 0);
});

test('loads items, renders sections, done state and progress', async () => {
  const { d, calls } = panel(() => res(200, payload(ITEMS)));
  await ticks();
  assert.equal(calls[0].url, '/my-work/tasks/7/checklist');
  assert.equal(calls[0].method, 'GET');
  assert.deepEqual(subjects(d), ['Prep', 'A', 'B']);
  assert.ok(d.querySelector('.mw-cl-item').classList.contains('mw-cl-item--section'));
  assert.equal(d.querySelectorAll('.mw-cl-check').length, 2);
  assert.equal(d.querySelector('.mw-cl-progress').textContent, '1/2');
});

test('ticking an item patches it and announces progress', async () => {
  const { w, d, calls, events } = panel(({ method }) => res(200, payload(method === 'PATCH'
    ? ITEMS.map((i) => (i.id === 2 ? { ...i, done: true } : i)) : ITEMS)));
  await ticks();
  const box = d.querySelectorAll('.mw-cl-check')[0];
  box.checked = true;
  box.dispatchEvent(new w.Event('change'));
  await ticks();
  assert.equal(calls[1].url, '/my-work/tasks/7/checklist/2');
  assert.deepEqual(calls[1].body, { checklist: { done: '1' } });
  assert.equal(calls[1].headers['X-CSRF-Token'], 'tok');
  assert.equal(d.querySelector('.mw-cl-progress').textContent, '2/2');
  assert.deepEqual(JSON.parse(JSON.stringify(events.at(-1))), { id: '7', progress: { done: 2, total: 2 } });
});

test('Enter in the add box posts the text and clears it, Shift+Enter does not', async () => {
  const { w, d, calls } = panel(({ method }) => res(200, payload(method === 'POST'
    ? [...ITEMS, { id: 4, subject: 'C', section: false, done: false }] : ITEMS)));
  await ticks();
  const add = d.querySelector('.mw-cl-add');
  add.value = 'C';
  add.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Enter', shiftKey: true, bubbles: true }));
  await ticks();
  assert.equal(calls.length, 1);
  add.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  await ticks();
  assert.deepEqual(calls[1].body, { checklist: { text: 'C' } });
  assert.equal(add.value, '');
  assert.deepEqual(subjects(d), ['Prep', 'A', 'B', 'C']);
  assert.ok(d.querySelector('.mw-panel'), 'panel stays open');
});

test('rename via click + Enter, Escape cancels without closing the panel', async () => {
  const { w, d, calls } = panel(({ method }) => res(200, payload(method === 'PATCH'
    ? ITEMS.map((i) => (i.id === 2 ? { ...i, subject: 'Alpha' } : i)) : ITEMS)));
  await ticks();
  d.querySelectorAll('.mw-cl-text')[1].dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
  let input = d.querySelector('.mw-cl-edit');
  input.value = 'zzz';
  input.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
  await ticks();
  assert.ok(d.querySelector('.mw-panel'), 'Escape in rename keeps the panel');
  assert.equal(d.querySelector('.mw-cl-edit'), null);
  assert.equal(calls.length, 1);

  d.querySelectorAll('.mw-cl-text')[1].dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
  input = d.querySelector('.mw-cl-edit');
  input.value = ' Alpha ';
  input.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  await ticks();
  assert.deepEqual(calls[1].body, { checklist: { subject: 'Alpha' } });
  assert.deepEqual(subjects(d), ['Prep', 'Alpha', 'B']);
});

test('Alt+ArrowUp moves an item and sends the new order', async () => {
  const { w, d, calls } = panel(({ method }) => res(200, payload(method === 'POST'
    ? [ITEMS[0], ITEMS[2], ITEMS[1]] : ITEMS)));
  await ticks();
  d.querySelectorAll('.mw-cl-text')[2].dispatchEvent(new w.KeyboardEvent('keydown', { key: 'ArrowUp', altKey: true, bubbles: true, cancelable: true }));
  await ticks();
  assert.equal(calls[1].url, '/my-work/tasks/7/checklist/reorder');
  assert.deepEqual(calls[1].body, { ids: [1, 3, 2] });
  assert.deepEqual(subjects(d), ['Prep', 'B', 'A']);
});

test('delete button removes the item', async () => {
  const { w, d, calls } = panel(({ method }) => res(200, payload(method === 'DELETE' ? ITEMS.slice(0, 2) : ITEMS)));
  await ticks();
  d.querySelectorAll('.mw-cl-del')[2].dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
  await ticks();
  assert.equal(calls[1].method, 'DELETE');
  assert.equal(calls[1].url, '/my-work/tasks/7/checklist/3');
  assert.deepEqual(subjects(d), ['Prep', 'A']);
});

test('server errors show in the checklist error slot', async () => {
  const { w, d } = panel(({ method }) => (method === 'POST' ? res(422, { ok: false, errors: ['Too many'] }) : res(200, payload(ITEMS))));
  await ticks();
  const add = d.querySelector('.mw-cl-add');
  add.value = 'x';
  add.dispatchEvent(new w.KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  await ticks();
  const err = d.querySelector('.mw-cl-error');
  assert.equal(err.hidden, false);
  assert.equal(err.textContent, 'Too many');
  assert.equal(add.value, 'x');
});

test('readonly checklist has no editing controls', async () => {
  const { d } = panel(() => res(200, payload(ITEMS, { readonly: true })));
  await ticks();
  assert.equal(d.querySelector('.mw-cl-add').hidden, true);
  assert.equal(d.querySelector('.mw-cl-del'), null);
  assert.equal(d.querySelector('.mw-cl-handle'), null);
  assert.ok([...d.querySelectorAll('.mw-cl-check')].every((c) => c.disabled));
});

test('progress event updates the task row badge in My Work', async () => {
  const { w, d } = panel(() => res(200, payload([])));
  d.body.insertAdjacentHTML('beforeend', '<div id="my-work"><li class="mw-item" data-kind="task" data-id="7"><div class="mw-meta"></div></li></div>');
  d.dispatchEvent(new w.CustomEvent('mywork:checklist', { detail: { id: '7', progress: { done: 1, total: 3 } } }));
  const flag = d.querySelector('#my-work .mw-flag--checklist');
  assert.equal(flag.textContent, '1/3');
  d.dispatchEvent(new w.CustomEvent('mywork:checklist', { detail: { id: '7', progress: { done: 3, total: 3 } } }));
  assert.ok(flag.classList.contains('mw-flag--checklist-done'));
  d.dispatchEvent(new w.CustomEvent('mywork:checklist', { detail: { id: '7', progress: { done: 0, total: 0 } } }));
  assert.equal(d.querySelector('#my-work .mw-flag--checklist'), null);
});

test('checklist sits between the note and the dates', async () => {
  const { d } = panel(() => res(200, payload(ITEMS)));
  const kids = [...d.querySelector('.mw-panel-body').children];
  const cl = kids.indexOf(d.querySelector('.mw-cl'));
  assert.ok(cl > kids.indexOf(d.querySelector('.mw-panel-note').closest('.mw-panel-field')));
  assert.equal(kids[cl + 1], d.querySelector('.mw-panel-dates'));
});
