import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

// Browser-side tests for issue_form_plan.js (jsdom from the sibling theme repo, see calendar_layer.test.mjs).
// Run: node --test test/js/issue_form_plan.test.mjs
const HERE = path.dirname(fileURLToPath(import.meta.url));
const THEME = process.env.RF_THEME_DIR || path.resolve(HERE, '../../../redmine_friendly_theme');
const require = createRequire(path.join(THEME, 'package.json'));
const { JSDOM } = require('jsdom');
const JS = readFileSync(path.resolve(HERE, '../../assets/javascripts/issue_form_plan.js'), 'utf8');

const ROW = (date, orig) =>
  '<p class="mw-form-plan" id="mw-form-plan"><label for="my_work_plan_date">My plan</label>' +
  '<input type="date" id="my_work_plan_date" value="' + date + '">' +
  '<input type="hidden" id="my_work_plan_orig" value="' + orig + '">' +
  '<span class="mw-form-plan-chips">' +
  '<button type="button" class="mw-form-plan-chip" data-mw-plan-iso="2026-10-14" aria-pressed="false">Today</button>' +
  '<button type="button" class="mw-form-plan-chip" data-mw-plan-iso="2026-10-15" aria-pressed="false">Tomorrow</button>' +
  '</span></p>';
const START = '<p id="start_date_area"><label>Start</label><input type="date" id="issue_start_date"></p>';
const DUE = '<p id="due_date_area"><label>Due</label><input type="date" id="issue_due_date"></p>';
const ATTRS = (fields) => '<div id="attributes"><div class="splitcontentright">' + fields + '</div></div>';

function page(fields, date = '', orig = '') {
  const html = '<!doctype html><body><form id="issue-form"><div id="all_attributes">' +
    ATTRS(fields) + ROW(date, orig) + '</div></form></body>';
  const dom = new JSDOM(html, { runScripts: 'outside-only' });
  dom.window.eval(JS);
  return { w: dom.window, doc: dom.window.document };
}

const tick = () => new Promise((r) => setTimeout(r, 0));
const row = (doc) => doc.getElementById('mw-form-plan');
const pressed = (doc) => Array.from(doc.querySelectorAll('.mw-form-plan-chip')).map((b) => b.getAttribute('aria-pressed'));

test('row moves right after the start date row', async () => {
  const { doc } = page(START + DUE);
  await tick();
  assert.equal(doc.getElementById('start_date_area').nextElementSibling, row(doc));
});

test('falls back to after due date, then stays at the end', async () => {
  let { doc } = page(DUE);
  await tick();
  assert.equal(doc.getElementById('due_date_area').nextElementSibling, row(doc));
  ({ doc } = page(''));
  await tick();
  assert.equal(row(doc).parentNode.id, 'all_attributes');
});

test('chip sets the date and pressed state; typing recomputes it', async () => {
  const { w, doc } = page(START + DUE);
  await tick();
  doc.querySelector('[data-mw-plan-iso="2026-10-15"]').click();
  assert.equal(doc.getElementById('my_work_plan_date').value, '2026-10-15');
  assert.deepEqual(pressed(doc), ['false', 'true']);
  const input = doc.getElementById('my_work_plan_date');
  input.value = '2026-10-14';
  input.dispatchEvent(new w.Event('input', { bubbles: true }));
  assert.deepEqual(pressed(doc), ['true', 'false']);
});

test('initial pressed state reflects the rendered value', async () => {
  const { doc } = page(START + DUE, '2026-10-14', '2026-10-14');
  await tick();
  assert.deepEqual(pressed(doc), ['true', 'false']);
});

test('row is placed again after core replaces #all_attributes', async () => {
  const { doc } = page(START + DUE);
  await tick();
  const all = doc.getElementById('all_attributes');
  all.innerHTML = '';
  all.insertAdjacentHTML('afterbegin', ATTRS(START + DUE) + ROW('2026-10-20', ''));
  await tick();
  assert.equal(doc.getElementById('start_date_area').nextElementSibling, row(doc));
  assert.equal(doc.getElementById('my_work_plan_date').value, '2026-10-20');
});

test('placement is idempotent: an unrelated mutation does not move the row again', async () => {
  const { w, doc } = page(START + DUE);
  await tick();
  const all = doc.getElementById('all_attributes');
  const seen = [];
  new w.MutationObserver((list) => list.forEach((m) => seen.push(m))).observe(all, { childList: true, subtree: true });
  all.appendChild(doc.createElement('span'));
  await tick(); await tick();
  assert.equal(seen.length, 1);
  assert.equal(doc.getElementById('start_date_area').nextElementSibling, row(doc));
});

test('plan change from the detail row syncs a clean field', async () => {
  const { w, doc } = page(START + DUE, '2026-10-14', '2026-10-14');
  await tick();
  doc.dispatchEvent(new w.CustomEvent('mw:issue-plan-changed', { detail: { iso: '2026-10-15' } }));
  assert.equal(doc.getElementById('my_work_plan_date').value, '2026-10-15');
  assert.equal(doc.getElementById('my_work_plan_orig').value, '2026-10-15');
  assert.deepEqual(pressed(doc), ['false', 'true']);
});

test('plan change from the detail row keeps an edited field, updates orig only', async () => {
  const { w, doc } = page(START + DUE, '2026-10-20', '2026-10-14');
  await tick();
  doc.dispatchEvent(new w.CustomEvent('mw:issue-plan-changed', { detail: { iso: '' } }));
  assert.equal(doc.getElementById('my_work_plan_date').value, '2026-10-20');
  assert.equal(doc.getElementById('my_work_plan_orig').value, '');
});
