(function () {
  if (window.MyWorkFormPlan) return;
  window.MyWorkFormPlan = true;

  function byId(id) { return document.getElementById(id); }

  function rowOf(id) {
    var el = byId(id);
    return el ? el.closest('p') : null;
  }

  function syncChips() {
    var row = byId('mw-form-plan');
    var input = byId('my_work_plan_date');
    if (!row || !input) return;
    row.querySelectorAll('.mw-form-plan-chip').forEach(function (b) {
      b.setAttribute('aria-pressed', String(b.getAttribute('data-mw-plan-iso') === input.value));
    });
  }

  function place() {
    var row = byId('mw-form-plan');
    if (!row) return;
    var target = rowOf('issue_start_date') || rowOf('issue_due_date');
    if (!target || target.nextElementSibling === row) return;
    target.parentNode.insertBefore(row, target.nextSibling);
  }

  function refresh() { place(); syncChips(); }

  document.addEventListener('click', function (e) {
    var b = e.target.closest ? e.target.closest('.mw-form-plan-chip') : null;
    var input = byId('my_work_plan_date');
    if (!b || !input) return;
    e.preventDefault();
    input.value = b.getAttribute('data-mw-plan-iso');
    syncChips();
  });

  ['input', 'change'].forEach(function (type) {
    document.addEventListener(type, function (e) {
      if (e.target && e.target.id === 'my_work_plan_date') syncChips();
    });
  });

  document.addEventListener('mw:issue-plan-changed', function (e) {
    var input = byId('my_work_plan_date');
    var orig = byId('my_work_plan_orig');
    if (!input || !orig) return;
    var iso = (e.detail && e.detail.iso) || '';
    if (input.value === orig.value) input.value = iso;
    orig.value = iso;
    syncChips();
  });

  function init() {
    refresh();
    var all = byId('all_attributes');
    if (all && window.MutationObserver) new MutationObserver(refresh).observe(all, { childList: true });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
