// Added to every game page by tools/build.mjs, before the game's own scripts. Games never need to know about it.
//  1. Keeps each game's IndexedDB saves apart. Every Godot game uses a database called "/userfs", and two
//     open at once would otherwise delete each other's files.
//  2. Lets the arcade close the game: hold Esc, the arcade's own button, or the game's Quit button.
//  3. Lets a cabinet show the game live, silently.
(() => {
  const id = document.currentScript.dataset.game;
  const q = new URLSearchParams(location.search);
  const live = q.has('live');
  let host = null;
  try { if (parent !== window && parent.arcadeHost) host = parent.arcadeHost; } catch {}

  // 1. saves
  const proto = IDBFactory.prototype, open = proto.open, del = proto.deleteDatabase;
  const name = (n) => `game:${id}${live ? ':live' : ''}:${n}`;
  proto.open = function (n, ...v) { return open.call(this, name(n), ...v); };
  proto.deleteDatabase = function (n) { return del.call(this, name(n)); };

  // 3. sound and live frames
  const contexts = [];
  for (const k of ['AudioContext', 'webkitAudioContext']) {
    const Real = window[k]; if (!Real) continue;
    window[k] = class extends Real { constructor(...a) { super(...a); contexts.push(this); if (live) this.suspend(); } resume() { return live ? Promise.resolve() : super.resume(); } };
  }
  if ((live || q.has('frames')) && host?.frame) {
    const raf = window.requestAnimationFrame.bind(window);
    // Copy the picture in the same task that drew it: a WebGL canvas is blank again afterwards.
    window.requestAnimationFrame = (cb) => raf((t) => { cb(t); const c = document.querySelector('canvas'); if (c && c.width) host.frame(id, c); });
  }

  // 2. leaving
  let left = false;
  const exit = () => {
    if (left) return; left = true;
    if (document.pointerLockElement) document.exitPointerLock();
    if (host?.exit) host.exit(id); else location.href = new URL(sessionStorage.getItem('arcade:from') === 'room' ? '../../room/' : '../../list/', location.href).href;
  };
  window.arcadeBridge = { id, exit, contexts };
  // A preview must never take the keyboard away from the room.
  if (live) { HTMLElement.prototype.focus = () => {}; window.focus = () => {}; return; }
  let timer = 0;
  const HOLD = 900;
  const up = () => { clearTimeout(timer); timer = 0; pill?.classList.remove('hold'); };
  window.addEventListener('keydown', (e) => {
    if (e.code !== 'Escape' || timer) return;
    timer = setTimeout(exit, HOLD); pill?.classList.add('hold');
  }, true);
  window.addEventListener('keyup', (e) => { if (e.code === 'Escape') up(); }, true);
  window.addEventListener('blur', up);

  // Opened as its own page (from the plain menu or a shared link): a small way back.
  let pill = null;
  if (!host) addEventListener('DOMContentLoaded', () => {
    const s = document.createElement('style');
    s.textContent = `#arcade-back{position:fixed;z-index:2147483647;top:0;left:50%;transform:translateX(-50%);font:600 13px system-ui,sans-serif;color:#fff;background:#160b2ecc;border:0;border-radius:0 0 10px 10px;padding:7px 14px;cursor:pointer;opacity:.35;transition:opacity .3s}
#arcade-back:hover,#arcade-back:focus-visible,#arcade-back.new,#arcade-back.hold{opacity:1}#arcade-back.hold{box-shadow:inset 220px 0 0 #ff4fd8;transition:box-shadow ${HOLD}ms linear}`;
    pill = document.createElement('button'); pill.id = 'arcade-back'; pill.className = 'new'; pill.tabIndex = -1;
    pill.textContent = matchMedia('(pointer:coarse)').matches ? '‹ Arcade' : '‹ Arcade (hold Esc)'; pill.onclick = exit;
    document.head.append(s); document.body.append(pill); setTimeout(() => pill.classList.remove('new'), 5000);
  });
})();
