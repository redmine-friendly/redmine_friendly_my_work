(function () {
  'use strict';
  var C = window.MyWorkConfig;
  if (!C || !C.board) return;

  function setLayout(v) {
    document.cookie = 'mw_week_layout=' + v + '; path=' + C.board.cookiePath + '; max-age=31536000; SameSite=Lax';
    window.location.reload();
  }

  function readSide() {
    try { return window.localStorage.getItem(C.board.sideKey) !== '0'; } catch (e) { return true; }
  }

  function writeSide(open) {
    try { window.localStorage.setItem(C.board.sideKey, open ? '1' : '0'); } catch (e) {}
  }

  function setSide(board, open) {
    board.classList.toggle('mw-board--side-collapsed', !open);
    var b = board.querySelector('.mw-board-side-toggle');
    if (b) b.setAttribute('aria-expanded', open ? 'true' : 'false');
  }

  function syncMore() {
    if (document.querySelector('.mw-menu')) return;
    Array.prototype.forEach.call(document.querySelectorAll('.mw-more[aria-expanded="true"]'), function (b) {
      b.setAttribute('aria-expanded', 'false');
    });
  }
  ['click', 'keydown'].forEach(function (t) {
    document.addEventListener(t, function () { setTimeout(syncMore, 0); }, true);
  });

  function openMore(btn) {
    if (!window.MyWork) return;
    var row = btn.closest('.mw-item');
    var acts = row.querySelectorAll('.mw-actions [data-mw-action], .mw-actions a');
    btn.setAttribute('aria-expanded', 'true');
    window.MyWork.menuAt(btn, Array.prototype.map.call(acts, function (a) {
      return { label: a.title, run: function () { a.click(); } };
    }));
  }

  document.addEventListener('click', function (e) {
    if (!e.target.closest) return;
    var layout = e.target.closest('#my-work [data-mw-layout]');
    if (layout) {
      if (layout.getAttribute('aria-pressed') !== 'true') setLayout(layout.dataset.mwLayout);
      return;
    }
    var more = e.target.closest('#my-work .mw-more');
    if (more) { e.preventDefault(); openMore(more); return; }
    var side = e.target.closest('#my-work .mw-board-side-toggle');
    if (!side) return;
    var board = side.closest('.mw-board');
    var open = board.classList.contains('mw-board--side-collapsed');
    setSide(board, open);
    writeSide(open);
  });

  function init() {
    var board = document.querySelector('#my-work .mw-board');
    if (board) setSide(board, readSide());
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
