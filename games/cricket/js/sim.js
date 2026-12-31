// Fast ball-by-ball simulation used for other fixtures, skipping ahead, and AI captaincy.
import { isSpin, isPace, PITCHES } from './data.js';
import * as R from './rules.js';

const cl = (v, a, b) => v < a ? a : v > b ? b : v;
export class Ctx { // player lookup and ground conditions for one match
  constructor(teams, m, rand = Math.random) { this.teams = teams; this.m = m; this.rand = rand; this.P = {}; for (const t of teams) for (const p of t.players) this.P[p.id] = p; this.side = m.ids.map(id => teams.find(t => t.id === id)); this.conf = {}; }
  name(pid) { return this.P[pid]?.name || '?'; }
  short(pid) { const n = this.name(pid).split(' '); return n.length > 1 ? n[0][0] + ' ' + n.slice(1).join(' ') : n[0]; }
  last(pid) { return this.name(pid).split(' ').slice(-1)[0]; }
  keeper(side) { const xi = this.m.xi[side]; return xi.find(p => this.P[p].role === 'WK') || xi[0]; }
  captain(side) { const xi = this.m.xi[side]; return xi.find(p => this.P[p].cap) || xi[0]; }
}
// surface: how much help there is right now
export function surface(m) { const p = PITCHES[m.pitch]; let wear = 0; if (m.fmt.id === 'TEST') wear = cl(((m.day - 1) + m.dayBalls / (m.fmt.dayOvers * 6)) / 5, 0, 1) * p.wear; else wear = (m.inns.length > 1 ? .12 : 0) * p.wear; return { ...p, seam: p.seam * (1 - .35 * wear) + .25 * wear, turn: p.turn * (1 + 1.1 * wear), wear }; }
export function swingLeft(m) { const a = R.innings(m).ballAge / 6, k = m.fmt.id === 'TEST' ? 28 : m.fmt.id === 'ODI' ? 14 : 5; return Math.max(.12, Math.exp(-a / k)); }

// effective batting and bowling strength for this contest, skills included
export function duel(cx, bat, bowl) {
  const m = cx.m, I = R.innings(m), B = cx.P[bat], W = cx.P[bowl], s = surface(m), spin = isSpin(W.bowl); const over = R.curOver(I), left = I.maxB ? I.maxB - I.b : 1e9, tot = I.maxB || 1;
  const bs = I.bats[bat]; const set = cl((bs?.b || 0) / (B.skills.includes('Anchor') ? 18 : 32), 0, 1); let b = (spin ? B.vsSpin : B.vsPace) * .75 + B.bat * .25 - 7 + 10 * set, w = W.bw;
  const has = (p, k) => p.skills.includes(k); if (has(B, 'Spin Basher') && spin) b += 5; if (has(B, 'Pace Ace') && !spin) b += 5; if (has(B, 'Finisher') && I.maxB && left < tot * .2) b += 6; if (has(B, 'Chaser') && I.target) b += 5; if (has(B, 'Gap Finder') && m.fmt.pp.length && over <= m.fmt.pp[0][1]) b += 4;
  if (spin) w += (s.turn - 1) * 7; else w += (s.seam - 1) * 6 + (swingLeft(m) - .3) * 7; if (has(W, 'New Ball') && I.ballAge < 60) w += 5; if (has(W, 'Death Expert') && I.maxB && left < tot * .2) w += 6; if (has(W, 'Partnership Breaker') && I.ps.r >= 50) w += 5; if (has(W, 'Miser')) w += 2;
  const f = I.bowls[bowl]; if (f && m.fmt.id === 'TEST') w -= cl((f.b / 6 - 14 * W.stam / 75) * .5, 0, 9); b += s.bat * .5; return { b, w, spin, set };
}
// how hard the batting side should be going, 0 = block, 1 = all-out attack
export function intent(cx) {
  const m = cx.m, I = R.innings(m), F = m.fmt; const wl = I.maxW - I.w;
  if (F.id === 'TEST' && !I.so) { let a = .12 + (wl > 6 ? .02 : 0); if (I.target) { const left = R.testBallsLeft(m), rq = R.rr(I.target - I.r, left); if (wl > 3 && rq < 6) a = cl(rq / 6 * .5, .08, .55); else a = .03; } else { const ld = R.lead(m), left = R.testBallsLeft(m); if (m.inns.length === 3 && ld > 220) a = .42; if (I.w >= 8) a += .15; if (left < F.dayOvers * 6 && ld < 0) a = .04; } return a; }
  const left = I.maxB - I.b, p = I.b / I.maxB; let a;
  if (I.target) { const rq = R.rr(I.target - I.r, left); a = cl((rq - 2.4) / 9.2, .1, 1); if (wl <= 3) a -= .12 * (rq < 9 ? 1 : .2); a += .03; } else { a = F.intent + (p < (F.pp[0]?.[1] || 0) / F.overs ? .06 : 0) + (p > .8 ? .30 * (p - .8) / .2 + .06 : p > .6 ? .06 : 0) - (I.w > 2 && p < .5 ? .05 * (I.w - 2) : 0); if (wl <= 2) a -= .06; }
  if (I.so) a = .95; return cl(a, .05, 1);
}
export const expRate = a => 2.55 + 9.2 * a, expWkt = a => .0088 + .034 * a + .040 * a * a * a;
export function simBall(cx, aOverride) {
  const m = cx.m, I = R.innings(m), r = cx.rand; const { b, w, spin } = duel(cx, I.st, I.bowler), B = cx.P[I.st], W = cx.P[I.bowler]; const d = (b - w + 2) / 100, a = aOverride ?? intent(cx), T = m.fmt.id === 'TEST';
  const acc = W.acc / 100; if (r() < (T ? .007 : .036) * (1.6 - acc) * (T ? 1 : 1)) return { kind: 'wide', byes: r() < .04 ? 4 : 0 }; const nb = r() < .0045 * (spin ? .3 : 1);
  let pw = expWkt(a) * Math.exp(-2.35 * d) * (T ? .86 : 1); pw = Math.min(pw, .28); const rate = expRate(a) * Math.exp(.85 * d) * (T ? .92 : 1);
  if (r() < pw) return { kind: nb ? 'nb' : 'ok', wkt: wicket(cx, spin, a) };
  const e = rate / 6 / (1 - pw), pwr = (B.pow - 70) / 100; let p6 = cl((.002 + .068 * Math.pow(a, 1.7)) * (1 + 1.6 * pwr) * (T ? .5 : 1), .0005, .25), p4 = cl(.040 + .088 * a + .05 * d, .012, .2), p3 = .006, p2 = .055 + .02 * a; let p1 = e - p6 * 6 - p4 * 4 - p3 * 3 - p2 * 2; if (p1 < .10) { const k = cl((e - .10) / (p6 * 6 + p4 * 4 + p3 * 3 + p2 * 2), .15, 1); p6 *= k; p4 *= k; p3 *= k; p2 *= k; p1 = .10; } p1 = Math.min(p1, .62);
  const x = r(); let q = p6; const mk = o => ({ kind: nb ? 'nb' : 'ok', m: { ang: (r() * 2 - 1) * Math.PI, dist: 30 + r() * 40 }, ...o }); if (x < q) return mk({ bat: 6, six: true }); q += p4; if (x < q) return mk({ bat: 4, four: true }); q += p3; if (x < q) return mk({ bat: 3, ran: 3 }); q += p2; if (x < q) return mk({ bat: 2, ran: 2 }); q += p1; if (x < q) return mk({ bat: 1, ran: 1 }); const y = r(); if (y < .012) return mk({ lb: 1, ran: 1 }); if (y < .016) return mk({ byes: 1, ran: 1 }); if (y < .018) return mk({ byes: 4 }); return mk({});
}
function wicket(cx, spin, a) {
  const I = R.innings(cx.m), r = cx.rand, xi = cx.m.xi[I.bowl], kp = cx.keeper(I.bowl), x = r(); const f = () => { let p; do p = xi[Math.floor(r() * 11)]; while (p === kp); return p; };
  if (x < .17) return { how: 'bowled' }; if (x < .17 + (cx.m.fmt.id === 'TEST' ? .18 : .10)) return { how: 'lbw' }; if (x > .955 && a > .2) return { how: 'run out', who: r() < .5 ? I.st : I.ns, by: f(), end: r() < .5 ? 'st' : 'bw' }; if (spin && x > .90) return { how: 'stumped', by: kp }; return { how: 'caught', by: r() < (spin ? .12 : .30) ? kp : f() };
}
// ---------------------------------------------------------------- captaincy
export function pickBowler(cx) {
  const m = cx.m, I = R.innings(m), o = R.curOver(I), F = m.fmt; let ok = R.legalBowlers(m).filter(p => cx.P[p].bowl !== '-'); if (!ok.length) ok = R.legalBowlers(m).filter(p => p !== cx.keeper(I.bowl)); const s = surface(m), pp1 = F.pp[0]?.[1] || 0, tot = F.overs || 0;
  // limited overs: make sure enough overs remain among front-line bowlers
  let best = null, bs = -1e9; const ob = F.per ? (tot - o + 1) : 99;
  for (const p of ok) {
    const P = cx.P[p], w = I.bowls[p], used = w ? w.b / 6 : 0, spin = isSpin(P.bowl), newB = I.ballAge < (F.id === 'TEST' ? 90 : 36); let v = P.bw + cx.rand() * 7; const has = k => P.skills.includes(k);
    if (newB) v += spin ? -12 : 7 + (has('New Ball') ? 7 : 0) + (has('Swing King') ? 5 : 0); else if (spin) v += (s.turn - 1) * 9 + 4; if (spin && has('New Ball') && newB) v += 14;
    if (F.per) { const left = F.per - used, death = tot && o > tot * .8; if (death) v += has('Death Expert') ? 14 : spin ? -8 : 2; else if (has('Death Expert') && left <= Math.ceil(F.per / 2) && ob > F.per) v -= 14; if (!newB && !death && !spin && P.bw > 84 && left <= F.per / 2) v -= 7; if (w && w.b >= 6) v -= cl((R.rr(w.r, w.b) - (tot > 30 ? 5.6 : 8.4)) * 1.6, -9, 12); } else { const sp = I.overs.slice(-14).filter(x => x.by === p).length; if (sp >= 6) v -= (sp - 5) * 7 * (70 / P.stam); else if (sp > 0 && sp < 5) v += 8; v -= used * .35; if (o % 9 === 0) v += cx.rand() * 10; }
    if (P.role === 'BAT') v -= 14; if (v > bs) { bs = v; best = p; }
  } return best;
}
export function shouldDeclare(cx) { const m = cx.m, I = R.innings(m); if (m.fmt.id !== 'TEST' || I.target || I.so) return false; const left = R.testBallsLeft(m), k = m.fmt.dayOvers / 90, ld = R.lead(m); const n = m.inns.length; if (n === 1) return I.r > 580 * Math.max(.45, k) && I.b > 900 * k; if (n === 2) return ld > 330 * Math.max(.5, k) || false; if (n === 3) return ld > Math.max(280 * Math.max(.4, k), left / 6 * 3.7) && left < 250 * 6 * k; return false; }
export function enforceFollowOn(cx) { return R.testBallsLeft(cx.m) < cx.m.fmt.dayOvers * 6 * 3.2 || cx.rand() < .55; }
export function lineupSO(cx, side) { return [...cx.m.xi[side]].sort((a, b) => (cx.P[b].bat + cx.P[b].pow) - (cx.P[a].bat + cx.P[a].pow)).slice(0, 3); }

// advance one delivery, making any captaincy decision needed first. returns the events
export function step(cx, a) {
  const m = cx.m; if (m.status === 'done') return []; if (m.pending) { const p = m.pending; R.proceed(m, { enforce: p.t === 'followOn' && enforceFollowOn(cx), order: p.t.startsWith('so') ? lineupSO(cx, p.bat) : undefined }); return [{ t: 'start' }]; }
  const I = R.innings(m); if (!I.bowler) { if (shouldDeclare(cx)) return R.declare(m); if (R.newBallDue(m)) R.takeNewBall(m); R.setBowler(m, I.so ? [...m.xi[I.bowl]].sort((x, y) => cx.P[y].bw - cx.P[x].bw)[0] : pickBowler(cx)); }
  return R.applyBall(m, simBall(cx, a));
}
export function simMatch(cx, stop) { let n = 0; while (cx.m.status !== 'done' && n++ < 6000) { const ev = step(cx); if (stop && stop(ev, cx.m)) return ev; } return null; }
export { cl };
