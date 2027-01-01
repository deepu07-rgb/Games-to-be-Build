// Sound. Real stadium recordings are cut into short reactions and layered beds, and a small director decides what the stands do from ball to ball.
// Music is original (see tools/music): a title theme, a quieter menu piece, short cues for big moments, and a bed for close finishes.
const FX = ['hit1', 'hit2', 'hit3', 'hit4', 'edge', 'tap', 'stumps', 'murmur', 'buzz', 'tense', 'claps', 'four1', 'four2', 'four3', 'six1', 'six2', 'wkt1', 'wkt2', 'wkt3', 'ooh1', 'ooh2', 'groan', 'rise', 'clapA', 'clapB', 'chant', 'dhol1', 'horn1', 'horn2', 'wave'];
const CUES = ['m_four1', 'm_four2', 'm_four3', 'm_six1', 'm_six2', 'm_six3', 'm_wkt1', 'm_wkt2', 'm_wktA', 'm_over1', 'm_over2', 'm_over3', 'm_fifty'];
const LOOP = { m_theme: 85.714, m_room: 41.739, m_wire: 19.2, m_drs: 12.8 }; // length of one pass in seconds: each file rings on past that, so passes overlap
const R = Math.random, cl = (v, a, b) => v < a ? a : v > b ? b : v, lerp = (a, b, t) => a + (b - a) * t;
export class Sound {
  constructor(base) { this.base = base; this.buf = {}; this.vol = { sfx: .9, crowd: .7, music: .6 }; this.on = true; this.voice = false; this.beds = {}; this.last = {}; this.want = null; this.amb = 4; this.heat = .2; this.log = null; }
  async start() { // must be called from a click
    if (this.ctx) { if (this.ctx.state !== 'running') try { await this.ctx.resume(); } catch { } return; } const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
    try {
      const c = this.ctx = new AC(), G = () => c.createGain(); this.master = c.createDynamicsCompressor(); this.master.threshold.value = -12; this.master.ratio.value = 4; this.master.attack.value = .004; this.master.release.value = .18; const lim = G(); lim.gain.value = .74; this.master.connect(lim); lim.connect(c.destination); this.out = lim;
      this.sfx = G(); this.cr = G(); this.mu = G(); this.far = c.createBiquadFilter(); this.far.type = 'lowpass'; this.far.frequency.value = 18000; this.sfx.connect(this.master); this.cr.connect(this.far); this.far.connect(this.master); this.mu.connect(this.master);
      this.hall = c.createConvolver(); this.hall.buffer = this.bowl(); const w = this.wet = G(); w.gain.value = .9; this.hall.connect(w); w.connect(this.master); this.echo = G(); this.echo.gain.value = .16; this.sfx.connect(this.echo); this.echo.connect(this.hall); this.pa = G(); this.pa.connect(this.hall);
      this.apply(); c.resume().catch(() => { }); await Promise.all(FX.map(n => this.load(n))); this.bed('murmur', .4); this.bed('buzz', .0); this.bed('tense', .0); this.playMusic(); await Promise.all(CUES.map(n => this.load(n)));
    } catch { this.ctx = null; }
  }
  async load(n) { if (this.buf[n]) return this.buf[n]; try { const r = await fetch(this.base + n + '.mp3'); return this.buf[n] = await this.ctx.decodeAudioData(await r.arrayBuffer()); } catch { return null; } }
  bowl() { // the echo of a big open ground: a late wash, and the far stands answering a fraction of a second later
    const c = this.ctx, sr = c.sampleRate, n = Math.floor(sr * 2.4), b = c.createBuffer(2, n, sr); for (let ch = 0; ch < 2; ch++) { const a = b.getChannelData(ch); let y = 0; for (let i = 0; i < n; i++) { const t = i / sr, k = t < .06 ? 0 : Math.exp(-t * 2.9) * .5; y += ((R() * 2 - 1) - y) * lerp(.55, .12, Math.min(1, t / 1.6)); a[i] = y * k; } for (const [t, g] of [[.145, .5], [.235, .36], [.39, .22], [.52, .12]]) { const s = Math.floor((t + ch * .011) * sr); for (let i = 0; i < 260; i++) a[s + i] += (R() * 2 - 1) * g * (1 - i / 260); } } return b;
  }
  apply() { if (!this.ctx) return; const t = this.ctx.currentTime, o = this.on ? 1 : 0; this.sfx.gain.setTargetAtTime(o * this.vol.sfx, t, .05); this.pa.gain.setTargetAtTime(o * this.vol.crowd, t, .05); this.cr.gain.setTargetAtTime(o * this.vol.crowd, t, .1); this.mu.gain.setTargetAtTime(o * (this.vol.music ?? .6) * .8, t, .1); }
  // a bed is one mono recording heard from two sides of the ground at different places in the tape
  bed(n, g) { const b = this.buf[n]; if (!b || this.beds[n]) return; const c = this.ctx, k = c.createGain(); k.gain.value = g; for (const p of [-.65, .65]) { const s = c.createBufferSource(); s.buffer = b; s.loop = true; s.loopStart = .05; s.loopEnd = b.duration - .05; s.connect(this.pan(p, k)); s.start(0, R() * b.duration * .9); } k.connect(this.cr); this.beds[n] = k; }
  pan(p, to) { const c = this.ctx; if (!c.createStereoPanner) { return to; } const q = c.createStereoPanner(); q.pan.value = cl(p, -1, 1); q.connect(to); return q; }
  play(n, { g = 1, r = 1, d = 0, bus = 'sfx', fade, pan, wide, off = 0, dur, lp, send } = {}) {
    const b = this.buf[n]; if (!b || !this.on || !this.ctx) return null; const c = this.ctx, k = c.createGain(), t = c.currentTime + d; this.log?.push([+c.currentTime.toFixed(2), n, +g.toFixed(2)]); k.gain.setValueAtTime(g, t); if (fade) k.gain.setTargetAtTime(0, t + fade, fade * .35); let out = k; if (lp) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = lp; k.connect(f); out = f; } out.connect(this[bus]); if (send) { const e = c.createGain(); e.gain.value = send; out.connect(e); e.connect(this.pa); }
    for (const [p, q, dl] of wide ? [[-.75, r, 0], [.75, r * .988, .014]] : [[pan, r, 0]]) { const s = c.createBufferSource(); s.buffer = b; s.playbackRate.value = q; s.connect(p === undefined ? k : this.pan(p, k)); if (dur) s.start(t + dl, off, dur); else s.start(t + dl, off); } k.stopAt = (a = .4) => { const u = c.currentTime; k.gain.cancelScheduledValues(u); k.gain.setTargetAtTime(0, u, a); }; return k;
  }
  pick(...L) { const k = L[0], i = this.last[k]; let j; do j = R() * L.length | 0; while (L.length > 1 && j === i); this.last[k] = j; return L[j]; } // never the same one twice running
  // ------------------------------------------------------------ music
  cue(n, o = {}) { return this.play(n, { bus: 'mu', g: .85, ...o }); }
  async song(n, o) { if (!this.ctx) return; if (await this.load(n)) { this.cue(n, o); setTimeout(() => { delete this.buf[n]; }, 2000); } }
  music(n, g = .8) { this.wantG = g; if (this.want === n) return; this.want = n; this.playMusic(); }
  async playMusic() {
    if (!this.ctx || this.cur?.n === this.want) return; const old = this.cur, n = this.want; this.cur = null; if (old) { old.k.gain.cancelScheduledValues(0); old.k.gain.setTargetAtTime(0, this.ctx.currentTime, .5); old.off = true; setTimeout(() => { for (const s of old.s) try { s.stop(); } catch { } if (this.want !== old.n) delete this.buf[old.n]; }, 2500); } if (!n) return;
    const q = this.cur = { n, s: [], k: this.ctx.createGain(), i: 0 }; q.k.gain.value = .0001; q.k.gain.setTargetAtTime(this.wantG, this.ctx.currentTime, .5); q.k.connect(this.mu); const b = await this.load(n); if (!b || q.off || this.cur !== q) return; q.b = b; q.t = this.ctx.currentTime + .05; this.turn(q);
  }
  turn(q) { const s = this.ctx.createBufferSource(); s.buffer = q.b; s.connect(q.k); s.start(q.t); q.s = q.s.slice(-1); q.s.push(s); q.t += LOOP[q.n]; q.i++; this.log?.push([+this.ctx.currentTime.toFixed(2), 'music ' + q.n, 1]); }
  // ------------------------------------------------------------ the director, once a frame
  tick(dt, app) {
    const c = this.ctx; if (!c || !this.beds.murmur) { return; } const now = c.currentTime, M = app.match, g = app.g, p = M?.play, q = this.cur;
    if (q?.b && now > q.t - .6) { if (!M && !this.hold && q.n === 'm_theme') this.music('m_room', .6); else if (!M && !this.hold && q.n === 'm_room' && q.i >= 3) this.music('m_theme', .8); else this.turn(q); }
    const set = (n, v, s = .4) => { const b = this.beds[n]; if (b && Math.abs((b.v ?? -1) - v) > .012) { b.v = v; b.gain.setTargetAtTime(v, now, s); } };
    const lpf = M?.paused ? 700 : g.rep ? 1500 : 18000; if (this.lpf !== lpf) { this.lpf = lpf; this.far.frequency.setTargetAtTime(lpf, now, .15); }
    if (!M) { set('murmur', .26); set('buzz', g.mood > .6 ? .5 : .10, .8); set('tense', 0); return; }
    const h = this.heat += ((M.heat?.() ?? .25) - this.heat) * Math.min(1, dt * .8), ph = p?.phase, mood = g.st.cheer.value; let mm = .42, bz = .10 + .38 * h, tn = 0, s = .5;
    if (ph === 'runup' && !g.rep) { const u = cl(1 - p.timeToRelease() / 2.8, 0, 1); bz += .34 * u * (.4 + h); tn = h > .6 ? .35 * u * h : 0; this.clapIn(p, u, h, now); } else this.cp = null;
    if (ph === 'flight' && !p.passed) { mm *= .5; bz *= .38; tn *= .3; s = .09; } // the hush as the ball is on its way
    if (ph === 'live' && p.ball.mode === 'hit') { const y = p.ball.y; bz += .25 + Math.min(.35, y * .03); if (y > 5) tn = Math.min(.45, y * .03); s = .25; } bz = Math.max(bz, mood * .55); if (this.lull > now) { bz *= .3; mm *= .8; s = .2; } set('murmur', mm, s); set('buzz', Math.min(.95, bz), s); set('tense', tn, .5);
    if (!M.paused && ph !== 'flight') { this.amb -= dt; if (!g.scenes && !g.rep && (ph === 'ready' || ph === 'runup' && p.timeToRelease() > 1.6 || p?.done)) this.ambient(h, M); } if (!this.hold) this.music(!g.scenes && h > .86 ? 'm_wire' : null, .42);
    if (this.band && (ph === 'flight' || M.paused)) { this.band.stopAt(.5); this.band = null; }
  }
  clapIn(p, u, h, now) { // slow handclap that quickens with the bowler
    if (!this.cp) this.cp = { go: R() < .22 + .85 * h, t: now, n: 0 }; const k = this.cp; if (!k.go || u < .08) return; if (now >= k.t - .05) { const t = Math.max(0, k.t - now), v = (.12 + .5 * h) * (.35 + .65 * u); for (let i = 0; i < 3; i++) this.play('claps', { bus: 'cr', g: v * (.6 + R() * .5), d: t + R() * .022, r: .9 + R() * .22, off: (R() * 4 | 0) * .3, dur: .26, pan: (i - 1) * .7 + R() * .2 }); k.n++; k.t = Math.max(now, k.t) + lerp(.60, .25, Math.pow(u, 1.15)); }
  }
  ambient(h, M) { // what the stands get up to between balls
    if (this.amb > 0) return; const test = M.test; this.amb = lerp(test ? 16 : 9, test ? 8 : 4, h) * (.6 + R() * .8); const p = R() * 1.6 - .8, L = test ? ['clapA', 'horn2', 'chant'] : ['dhol1', 'dhol1', 'horn1', 'horn2', 'chant', 'chant', 'clapB']; const n = this.pick(...L);
    if (n === 'dhol1' || n === 'chant') { if (this.band) return; this.band = this.play(n, { bus: 'cr', g: (n === 'dhol1' ? .30 : .34) * (.6 + h * .6), pan: p, lp: 2600, off: R() * 9, fade: 7 + R() * 5, send: .35 }); setTimeout(() => { this.band = null; }, 9000); } else this.play(n, { bus: 'cr', g: n.startsWith('clap') ? .22 : .13 + R() * .07, pan: p, lp: n.startsWith('clap') ? 9000 : 1900, r: .94 + R() * .12, send: .4, fade: n.startsWith('clap') ? 2.5 : undefined });
  }
  excite() { }
  react(n, g, o) { return this.play(n, { bus: 'cr', g, wide: true, r: .96 + R() * .08, ...o }); }
  // ------------------------------------------------------------ small synthesised sounds
  tone(f0, f1, d, g = .2, type = 'sine', dl = 0, bus = 'sfx') { if (!this.ctx || !this.on) return; const c = this.ctx, o = c.createOscillator(), k = c.createGain(), t = c.currentTime + dl; o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + d); k.gain.setValueAtTime(0, t); k.gain.linearRampToValueAtTime(g, t + .008); k.gain.exponentialRampToValueAtTime(.0008, t + d); o.connect(k); k.connect(this[bus]); o.start(t); o.stop(t + d + .02); }
  noise(d, g, f, q = 1, dl = 0, bus = 'sfx') { if (!this.ctx || !this.on) return; const c = this.ctx; if (!this.nb) { this.nb = c.createBuffer(1, c.sampleRate, c.sampleRate); const a = this.nb.getChannelData(0); for (let i = 0; i < a.length; i++) a[i] = R() * 2 - 1; } const s = c.createBufferSource(), b = c.createBiquadFilter(), k = c.createGain(), t = c.currentTime + dl; s.buffer = this.nb; b.type = 'bandpass'; b.frequency.value = f; b.Q.value = q; k.gain.setValueAtTime(g, t); k.gain.exponentialRampToValueAtTime(.0008, t + d); s.connect(b); b.connect(k); k.connect(this[bus]); s.start(t, R() * .5, d + .02); }
  step(v, near) { if (near < .04) return; const g = near * (.35 + v * .07); this.noise(.06, .16 * g, 190 + R() * 80, .9); this.noise(.03, .05 * g, 2200, .8, .004); this.tone(92, 50, .06, .14 * g); } // boots on turf, heard through the stump microphone
  // ------------------------------------------------------------ bat, ball and stumps
  hit(q, sp, def) { const g = def ? .45 : .5 + .5 * q, n = q > .72 ? ['hit1', 'hit3'] : ['hit2', 'hit4']; if (def) this.play('tap', { g: .8, r: .95 + R() * .1 }); this.play(n[R() * 2 | 0], { g, r: .94 + R() * .1 + (q > .85 ? -.04 : .04), send: q > .7 ? .3 : .1 }); if (!def && q > .8) this.tone(210, 90, .07, .16); }
  edge() { this.play('edge', { g: 1, r: 1 + R() * .1 }); this.tone(1900, 900, .05, .08, 'triangle'); }
  bounce() { this.noise(.07, .22, 320, .8); this.tone(130, 60, .07, .14); } pad() { this.noise(.09, .5, 240, 1); this.tone(150, 70, .10, .3); } glove() { this.noise(.07, .35, 700, .9); this.tone(180, 90, .06, .18); }
  stumps() { this.play('stumps', { g: 1.1, send: .4 }); this.tone(900, 420, .12, .10, 'triangle'); } swish() { this.noise(.16, .13, 900, .7); }
  tapBat() { this.play('tap', { g: .22, r: .8 + R() * .1 }); }
  // ------------------------------------------------------------ the crowd. fav: it went the way of the home side
  air(h) { this.up = this.react('rise', .35 + Math.min(.45, h * .025)); } // everyone watches it go up
  land() { this.up?.stopAt(.25); this.up = null; }
  four(fav = true) { this.land(); this.react(this.pick('four1', 'four2', 'four3'), fav ? .9 : .42); if (fav) this.cue(this.pick('m_four1', 'm_four2', 'm_four3'), { d: .25 }); else { this.react('clapB', .4, { d: .3, fade: 2 }); } }
  six(fav = true) { this.land(); this.react(this.pick('six1', 'six2'), fav ? 1 : .48, fav ? {} : { fade: 3.5 }); if (fav) { this.cue(this.pick('m_six1', 'm_six2', 'm_six3'), { d: .2 }); this.react('wkt2', .4, { d: .5, r: 1.06 }); } else this.react('groan', .5, { d: .1 }); }
  wicket(fav = true) { this.land(); if (fav) { this.react(this.pick('wkt1', 'wkt2', 'wkt3'), 1); this.cue(this.pick('m_wkt1', 'm_wkt2'), { d: .35 }); this.play('horn1', { bus: 'cr', g: .12, d: 2.2, lp: 2000, pan: .6, send: .4 }); } else { this.react('groan', 1); this.react('four3', .22, { lp: 2400, d: .2 }); this.lull = this.ctx ? this.ctx.currentTime + 4.5 : 0; this.cue('m_wktA', { d: .5, g: .7 }); } }
  ooh(k = .8) { this.land(); this.react(this.pick('ooh1', 'ooh2'), k); } groan(k = .7) { this.land(); this.react('groan', k); } gasp() { this.ooh(.7); }
  clap(k = .4, long) { this.react(this.pick('clapA', 'clapB'), k, long ? {} : { fade: 2.2 }); }
  over(busy) { this.cue(this.pick('m_over1', 'm_over2', 'm_over3'), { g: .62 }); this.clap(busy ? .4 : .26); }
  mile(ton, fav = true) { this.land(); const k = fav ? 1 : .6; this.react(ton ? 'six2' : 'four3', k); this.clap(.85 * k, true); this.react('clapA', .7 * k, { d: 4.2 }); if (ton) { this.react('wkt3', .6 * k, { d: 5 }); this.react('clapB', .8 * k, { d: 9 }); } ton ? this.song('m_ton', { d: .3 }) : this.cue('m_fifty', { d: .3 }); }
  end(win) { this.hold = true; this.music(null); this.lull = 0; if (win !== false) { this.react('wkt3', 1); this.react('six1', .8, { d: 3 }); this.react('wkt1', .7, { d: 9 }); this.play('dhol1', { bus: 'cr', g: .5, d: 6, fade: 11, send: .3 }); this.song('m_win', { d: .6 }); } else { this.react('groan', .9); this.clap(.6, true); this.react('clapA', .5, { d: 5 }); this.song('m_lose', { d: 1 }); } clearTimeout(this.ht); this.ht = setTimeout(() => { this.hold = false; if (this.menuOn) this.menu(); }, 18000); }
  big() { this.end(true); }
  walkOut() { this.song('m_walk', { g: .8 }); this.react('four3', .6, { d: 1 }); this.clap(.5, true); }
  review(on) { this.hold = on; if (on) this.music('m_drs', .8); else this.music(null); }
  menu() { this.menuOn = true; if (!this.hold && !['m_theme', 'm_room'].includes(this.want)) this.music('m_theme', .8); } play_() { this.menuOn = false; this.hold = false; clearTimeout(this.ht); this.music(null); this.heat = .2; this.lull = 0; }
  appeal() { for (let i = 0; i < 5; i++) { const f = 190 + R() * 130, d = R() * .12; this.tone(f, f * 1.5, .85, .035, 'sawtooth', d); this.tone(f * 2.4, f * 3, .7, .018, 'sawtooth', d); } this.noise(.8, .07, 1500, .8); this.react('rise', .45, { off: 4.2, fade: 1.2 }); }
  firework() { this.noise(.5, .16, 130, .6, .15, 'cr'); this.noise(.9, .06, 2600, .5, .3, 'cr'); } ui() { this.tone(620, 780, .05, .05, 'triangle'); } good() { this.tone(760, 1140, .10, .05, 'triangle'); } heart() { this.tone(62, 44, .16, .4); this.tone(58, 42, .16, .28, 'sine', .22); }
  say(t, urgent) { if (!this.voice || !this.on || !window.speechSynthesis) return; try { const S = window.speechSynthesis; if (urgent) S.cancel(); else if (S.speaking) return; const u = new SpeechSynthesisUtterance(t); const v = this.v ||= S.getVoices().find(x => /en[-_](GB|IN|AU)/i.test(x.lang)) || S.getVoices().find(x => /^en/i.test(x.lang)); if (v) u.voice = v; u.rate = urgent ? 1.18 : 1.05; u.pitch = urgent ? 1.12 : 1; u.volume = .95; S.speak(u); } catch { } }
}
