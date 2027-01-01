// What each difficulty level feels like: a T20 innings batted by a player with human timing errors against the computer, and the computer batting against a player's bowling.
// node tests/levels.mjs [innings] [timing error in ms]
import * as D from '../js/data.js'; import * as R from '../js/rules.js'; import * as S from '../js/sim.js'; import * as T from '../js/tactics.js'; import { Play, DIFF, TC } from '../js/play.js';
const N = +(process.argv[2] || 12), SD = +(process.argv[3] || 45) / 1000, only = process.argv[4]; const g = r => { let u = 0; for (let i = 0; i < 6; i++) u += r(); return (u - 3) / .707; };
for (const diff of Object.keys(DIFF).filter(d => !only || d === only)) for (const side of ['bat', 'bowl']) {
  const teams = D.buildTeams(), r = D.rng(7), A = { b: 0, r: 0, w: 0, f: 0, s: 0, pc: 0, n: 0, inn: 0, k: {} };
  for (let i = 0; i < N; i++) {
    const a = Math.floor(r() * 10), b = (a + 1 + Math.floor(r() * 9)) % 10, v = D.VENUES[Math.floor(r() * 7)], m = R.createMatch({ fmt: D.makeFormat('T20', 20), teams: [teams[a], teams[b]], venue: v.id, pitch: v.pitch, toss: { win: 0 }, first: 0 }), cx = new S.Ctx(teams, m, r); A.inn++; let guard = 0;
    while (m.cur === 0 && !m.pending && m.status !== 'done' && guard++ < 200) {
      const I = R.innings(m); if (!I.bowler) R.setBowler(m, S.pickBowler(cx)); const h = T.hs(cx.P[I.st]), f = T.autoField(cx), W = cx.P[I.bowler], spin = D.isSpin(W.bowl); let spec;
      const d = DIFF[diff]; if (side === 'bowl') { const a2 = Math.abs(g(r) * .045) / .17 / d.rel, er = 1.55 - W.acc / 100 * 1.15, k = (a2 < .25 ? .22 : a2 < .7 ? .62 : a2 < 1.6 ? 1.15 : 1.9) / d.acc, dl = T.deliveries(W); spec = { d: dl[Math.floor(r() * dl.length)], L: Math.max(.2, (spin ? 4.3 : I.b > 96 ? 1.2 : 6.6) + g(r) * er * k * 1.05), x: .16 * h + g(r) * (.05 + er * .13) * k, lx: 0, round: false, nb: false, effort: a2 < .25 ? 1.015 : 1, amt: 1 }; }
      const p = new Play(cx, { field: T.fieldFor(f.L, h, v.size), R: v.size, userBat: side === 'bat', userBowl: side === 'bowl', diff, style: 'classic', autoRun: true, spec }); p.start(); let plan = null, n = 0;
      while (!p.done && n++ < 4000) { if (side === 'bat' && p.phase === 'flight' && !p.sw && !p.passed) { if (!plan && p.ft > .05) { const md = r() < (I.b > 84 ? .45 : .22) ? 'loft' : 'ground', aim = p.natural(md); const q = p.arrival(md, aim); plan = q ? { md, aim, t: p.t - p.ft / p.fk + q.t - TC + g(r) * SD } : { md: 'block', aim: 0, t: 9e9 }; } if (plan && p.t >= plan.t) { const s = p.swing({ mode: plan.md, aim: plan.aim }); if (s) { const ae = Math.abs(s.e); A.pc += 100 * Math.exp(-ae * ae / 3) * (.4 + .6 * Math.min(1, s.fit / .9)); A.n++; A.k[s.k] = (A.k[s.k] || 0) + 1; } plan = { t: 9e9 }; } } p.update(1 / 60); }
      const e = p.res; if (!e) break; A.b += e.kind === 'ok'; A.f += !!e.four; A.s += !!e.six; R.applyBall(m, e);
    } const I = m.inns[0]; A.r += I.r; A.w += I.w;
  }
  console.log(`${diff.padEnd(7)} ${side === 'bat' ? 'you bat ' : 'you bowl'}  ${(A.r / A.inn).toFixed(0)}/${(A.w / A.inn).toFixed(1)}  rate ${(A.r * 6 / A.b).toFixed(1)}  4s ${(100 * A.f / A.b).toFixed(0)}% 6s ${(100 * A.s / A.b).toFixed(0)}%${A.n ? `  shot score ${(A.pc / A.n).toFixed(0)}` : ''}`); if (process.env.V) console.log(A.k);
}
