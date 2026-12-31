import { Game } from './game.js'; import { Sound } from './audio.js'; import { App } from './app.js'; import { store } from './ui.js';
const root = document.getElementById('ui'), cv = document.getElementById('view'), load = document.getElementById('load'), bar = load.querySelector('i'), msg = load.querySelector('p');
const fail = t => { msg.textContent = t; load.classList.add('bad'); };
(async () => {
  let g; try { g = new Game(cv); } catch { fail('This device could not start 3D graphics. Try another browser, or turn on hardware acceleration.'); return; }
  try { await Promise.all([document.fonts?.load('800 40px "Barlow Condensed"').catch(() => { }), g.load('assets/', p => { bar.style.width = 8 + p * 84 + '%'; })]); } catch (e) { console.error(e); fail('The game files did not load. Check your connection and reload the page.'); return; }
  const snd = new Sound('assets/snd/'), app = new App(g, snd, root); window.PE = app; g.resize(); let rt; addEventListener('resize', () => { clearTimeout(rt); rt = setTimeout(() => { g.resize(); if (app.match?.paused) g.step(0); }, 80); }); addEventListener('pointerdown', () => snd.start(), { once: true });
  app.home(); msg.textContent = 'Opening the gates…'; bar.style.width = '94%'; await Promise.race([g.st.ready, new Promise(r => setTimeout(r, 15000))]); bar.style.width = '100%'; let last = performance.now(), er = 0; const loop = t => { requestAnimationFrame(loop); const ms = t - last; last = t; if (document.hidden) return; try { app.frame(Math.min(.05, Math.max(0, ms / 1000))); snd.excite(g.st.cheer.value); g.governor(ms); er = 0; } catch (e) { if (er++ < 3) console.error(e); } }; requestAnimationFrame(loop); setTimeout(() => load.remove(), 350); addEventListener('pagehide', () => store.flush());
  cv.addEventListener('webglcontextlost', e => { e.preventDefault(); store.flush(); }); cv.addEventListener('webglcontextrestored', () => location.reload());
})();
