// Phones and tablets: full screen, sideways picture, and a hint to turn the phone.
import { h, btn } from './ui.js';
export const touchy = () => matchMedia('(pointer:coarse)').matches || navigator.maxTouchPoints > 1 && !matchMedia('(pointer:fine)').matches;
const el = document.documentElement, rq = el.requestFullscreen || el.webkitRequestFullscreen;
export const canFull = () => !!rq && (document.fullscreenEnabled || document.webkitFullscreenEnabled) !== false, inFull = () => !!(document.fullscreenElement || document.webkitFullscreenElement) || matchMedia('(display-mode:fullscreen),(display-mode:standalone)').matches;
// must be called from a tap. Browsers that refuse (an iPhone, or a page inside another page) simply carry on as they are
export async function goFull(toggle) { try { if (inFull()) { if (toggle && document.exitFullscreen) await document.exitFullscreen(); return; } if (rq) await rq.call(el, { navigationUI: 'hide' }); } catch { /* not allowed here */ } if (touchy()) try { await screen.orientation?.lock?.('landscape'); } catch { /* not supported */ } }
export function turnHint() { // shown on an upright phone until it is turned or dismissed
  let off = false; const w = h('div.turn', { role: 'status' }, h('div', h('i', { 'aria-hidden': 'true' }), h('b', 'Turn your phone sideways'), h('p', 'The picture is bigger and the buttons sit under your thumbs.'), h('div.inl', canFull() ? btn('Turn it for me', () => goFull(), 'main') : null, btn('Play upright', () => { off = true; chk(); }))));
  const mq = matchMedia('(orientation:portrait) and (pointer:coarse) and (max-width:700px)'), chk = () => { const on = mq.matches && !off; if (on && !w.isConnected) document.body.append(w); else if (!on) w.remove(); }; mq.addEventListener?.('change', chk); chk();
  for (const t of ['gesturestart', 'gesturechange']) document.addEventListener(t, e => e.preventDefault(), { passive: false }); // no pinch zoom over the controls on iOS
  document.addEventListener('dblclick', e => { if (touchy()) e.preventDefault(); });
}
