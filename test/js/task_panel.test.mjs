import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

// Browser-side tests for task_panel.js (jsdom from the sibling theme repo, see calendar_layer.test.mjs).
// Run: node --test test/js/task_panel.test.mjs
const HERE = path.dirname(fileURLToPath(import.meta.url));
const THEME = process.env.RF_THEME_DIR || path.resolve(HERE, '../../../redmine_friendly_theme');
const require = createRequire(path.join(THEME, 'package.json'));
const { JSDOM } = require('jsdom');
const PANEL = readFileSync(path.resolve(HERE, '../../assets/javascripts/task_panel.js'), 'utf8');
const T = {
  task: 'Task', subject: 'Subject', note: 'Note', planned: 'Plan', dueField: 'Due', priority: 'Priority',
  save: 'Save', cancel: 'Cancel', complete: 'Done', delete: 'Delete', timerStart: 'Start timer',
  timerStop: 'Stop timer', convertTitle: 'Move to project'
};

function panel(opts) {
  const dom = new JSDOM('<!doctype html><body></body>', { runScripts: 'outside-only' });
  const w = dom.window;
  w.eval(PANEL);
  const calls = [];
  const actions = Object.assign({ save: (d) => { calls.push(['save', d]); return { ok: true }; } }, opts.actions || {});
  w.MyWorkTaskPanel.open(Object.assign({ task: { subject: 'Pay', priority: 2 }, i18n: T, mode: 'popup' }, opts, { actions }));
  return { w, doc: w.document, calls };
}

const tick = () => new Promise((r) => setTimeout(r, 0));

test('without extras the panel has no timer, priority or convert (calendar stays as is)', () => {
  const { doc } = panel({});
  assert.equal(doc.querySelector('.mw-panel-timer'), null);
  assert.equal(doc.querySelector('.mw-panel-priority'), null);
  assert.equal(doc.querySelector('.mw-panel-convert'), null);
});

test('priority select shows the current priority and is saved as a number', async () => {
  const { doc, calls } = panel({ priorities: ['Normal', 'High', 'Urgent'] });
  const sel = doc.querySelector('.mw-panel-priority');
  assert.equal(sel.value, '2');
  sel.value = '1';
  doc.querySelector('.mw-panel-box').dispatchEvent(new doc.defaultView.Event('submit', { cancelable: true }));
  await tick();
  assert.equal(calls[0][1].priority, 1);
});

test('timer button starts, switches label, stopping closes the panel', async () => {
  const results = [true, false];
  let n = 0;
  const { doc } = panel({ timerRunning: false, actions: { timer: () => { n++; return Promise.resolve(results.shift()); } } });
  const b = doc.querySelector('.mw-panel-timer');
  assert.equal(b.textContent, 'Start timer');
  b.click();
  await tick(); await tick();
  assert.equal(b.textContent, 'Stop timer');
  b.click();
  await tick(); await tick();
  assert.equal(n, 2);
  assert.equal(doc.querySelector('.mw-panel'), null);
});

test('running timer shows stop label', () => {
  const { doc } = panel({ timerRunning: true, actions: { timer: () => true } });
  assert.equal(doc.querySelector('.mw-panel-timer').textContent, 'Stop timer');
});

test('convert closes the panel and opens the convert dialog', () => {
  let opened = 0;
  const { doc } = panel({ actions: { convert: () => { opened++; } } });
  doc.querySelector('.mw-panel-convert').click();
  assert.equal(opened, 1);
  assert.equal(doc.querySelector('.mw-panel'), null);
});
