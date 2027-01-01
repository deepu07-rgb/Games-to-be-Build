// World Cups, Champions Trophy, Test Championship and bilateral series: fixtures, tables, knockouts and awards.
import * as D from './data.js'; import * as R from './rules.js'; import * as S from './sim.js';

export const COMPS = {
  wct20: { name: 'T20 World Cup', fmt: 'T20', teams: 10, groups: 2, desc: 'Ten teams, two groups, semi-finals and a final', award: 'Player of the Tournament' },
  wcodi: { name: 'ODI World Cup', fmt: 'ODI', teams: 10, groups: 1, desc: 'Ten teams, everyone plays everyone, top four to the semi-finals', award: 'Player of the Tournament' },
  ct: { name: 'Champions Trophy', fmt: 'ODI', teams: 8, groups: 2, desc: 'The top eight sides, two groups, semi-finals and a final', award: 'Player of the Tournament' },
  wtc: { name: 'Test Championship', fmt: 'TEST', teams: 6, groups: 1, desc: 'Six Test nations, one league, top two meet in the final', award: 'Player of the Championship' },
  series: { name: 'Series', fmt: 'T20', teams: 2, groups: 0, desc: 'Two teams, one to five matches', award: 'Man of the Series' }
};
const shuffle = (a, r) => { a = [...a]; for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1));[a[i], a[j]] = [a[j], a[i]]; } return a; };
function roundRobin(ids) { const a = [...ids]; if (a.length % 2) a.push(null); const n = a.length, out = []; for (let k = 0; k < n - 1; k++) { for (let i = 0; i < n / 2; i++) { const x = a[i], y = a[n - 1 - i]; if (x && y) out.push({ round: k, a: k % 2 ? y : x, b: k % 2 ? x : y }); } a.splice(1, 0, a.pop()); } return out; }

export function create(kind, teams, { user, fmt, overs = 0, n = 3, opp, seed = Date.now() }) {
  const C = COMPS[kind], r = D.rng(seed), ranked = [...teams].sort((a, b) => a.rank - b.rank).map(t => t.id); const f = kind === 'series' ? fmt : C.fmt;
  const t = { v: 1, kind, name: kind === 'series' ? `${teams.find(x => x.id === user).name} v ${teams.find(x => x.id === opp).name}` : C.name, fmt: f, overs, user, seed, fixtures: [], groups: [], book: {}, done: false, champion: null, award: null, stage: 'group' };
  let ids; if (kind === 'series') ids = [user, opp]; else { ids = ranked.slice(0, C.teams); if (!ids.includes(user)) ids[ids.length - 1] = user; } t.teams = ids;
  if (kind === 'series') { for (let i = 0; i < n; i++) t.fixtures.push(fix(t, `${ordinal(i + 1)} ${D.FORMATS[f].name}`, i % 2 ? opp : user, i % 2 ? user : opp, r)); }
  else if (C.groups === 2) { t.groups = [[], []]; ids.forEach((id, i) => t.groups[[0, 1, 1, 0][i % 4]].push(id)); const g = t.groups.map((G, k) => roundRobin(shuffle(G, r)).map(x => ({ ...x, g: k }))); const mx = Math.max(...g.flat().map(x => x.round)); for (let k = 0; k <= mx; k++) for (const G of g) for (const x of G.filter(y => y.round === k)) t.fixtures.push(fix(t, 'Group ' + 'AB'[x.g], x.a, x.b, r, x.g)); }
  else { t.groups = [ids]; for (const x of roundRobin(shuffle(ids, r))) t.fixtures.push(fix(t, 'League', x.a, x.b, r, 0)); }
  return t;
}
const ordinal = n => n + (['th', 'st', 'nd', 'rd'][n % 100 > 10 && n % 100 < 14 ? 0 : n % 10] || 'th');
function fix(t, stage, a, b, r, g = null) { const v = D.VENUES[Math.floor(r() * D.VENUES.length)]; const time = t.fmt === 'TEST' ? 'day' : t.fmt === 'T20' ? (r() < .75 ? 'night' : 'dusk') : (r() < .55 ? 'dusk' : 'day'); return { n: t.fixtures.length + 1, stage, a, b, g, venue: v.id, pitch: v.pitch, time, res: null }; }
export const next = t => t.fixtures.find(f => !f.res) || null;
export const nextUser = t => t.fixtures.find(f => !f.res && (f.a === t.user || f.b === t.user)) || null;

export function record(t, f, m, teams) {
  f.res = { type: m.result.type, win: m.result.win !== undefined ? m.ids[m.result.win] : null, text: R.resultText(m, teams), mom: m.awards.mom, so: m.result.by === 'Super Over', sc: m.inns.filter(i => !i.so).map(i => ({ t: m.ids[i.bat], r: i.r, w: i.w, b: i.b, d: i.dec, ao: i.w >= 10 })) };
  R.addStats(t.book, m); advance(t); return f.res;
}
export function table(t, g = 0) {
  const rows = Object.fromEntries((t.groups[g] || t.teams).map(id => [id, { id, p: 0, w: 0, l: 0, d: 0, pts: 0, rf: 0, bf: 0, ra: 0, ba: 0, nrr: 0 }])), F = D.makeFormat(t.fmt, t.overs), q = F.overs * 6;
  for (const f of t.fixtures) {
    if (!f.res || (t.kind !== 'series' && f.g !== g)) continue; const A = rows[f.a], B = rows[f.b]; if (!A || !B) continue; A.p++; B.p++;
    if (f.res.win) { rows[f.res.win].w++; rows[f.res.win].pts += t.fmt === 'TEST' ? 12 : 2; rows[f.res.win === f.a ? f.b : f.a].l++; } else { for (const x of [A, B]) { x.d++; x.pts += t.fmt === 'TEST' ? (f.res.type === 'tie' ? 6 : 4) : 1; } }
    for (const s of f.res.sc) { const o = s.t === f.a ? f.b : f.a, b = s.ao && q ? q : s.b; rows[s.t].rf += s.r; rows[s.t].bf += b; rows[o].ra += s.r; rows[o].ba += b; }
  }
  const L = Object.values(rows); for (const x of L) x.nrr = (x.bf ? x.rf * 6 / x.bf : 0) - (x.ba ? x.ra * 6 / x.ba : 0); return L.sort((a, b) => b.pts - a.pts || b.w - a.w || b.nrr - a.nrr);
}
function advance(t) {
  if (t.done || next(t)) { if (t.kind === 'series') return; } const r = D.rng(t.seed + t.fixtures.length * 77);
  if (t.kind === 'series') { if (!next(t)) finish(t); return; } if (next(t)) return;
  if (t.stage === 'group') {
    if (t.kind === 'wtc') { const T = table(t); t.stage = 'final'; t.fixtures.push(fix(t, 'Final', T[0].id, T[1].id, r)); return; }
    let s; if (t.groups.length === 2) { const A = table(t, 0), B = table(t, 1); s = [[A[0].id, B[1].id], [B[0].id, A[1].id]]; } else { const T = table(t); s = [[T[0].id, T[3].id], [T[1].id, T[2].id]]; }
    t.stage = 'semi'; s.forEach((x, i) => t.fixtures.push(fix(t, 'Semi-final ' + (i + 1), x[0], x[1], r)));
  } else if (t.stage === 'semi') { const w = t.fixtures.slice(-2).map(f => f.res.win || f.a); t.stage = 'final'; t.fixtures.push(fix(t, 'Final', w[0], w[1], r)); } else finish(t);
}
function finish(t) {
  t.done = true; if (t.kind === 'series') { const w = t.fixtures.filter(f => f.res.win); const a = w.filter(f => f.res.win === t.teams[0]).length, b = w.length - a; t.champion = a > b ? t.teams[0] : b > a ? t.teams[1] : null; t.score = [a, b]; } else { const f = t.fixtures[t.fixtures.length - 1]; t.champion = f.res.win || table(t).find(x => x.id === f.a || x.id === f.b).id; }
  let best = null; for (const [pid, s] of Object.entries(t.book)) { let p = s.pts; if (t.champion && pid.startsWith(t.champion)) p *= 1.08; if (!best || p > best.p) best = { pid, p }; } t.award = best?.pid || null;
}
export const isKnockout = f => /final/i.test(f.stage);
export function matchFor(t, f, teams, toss, first) { const A = teams.find(x => x.id === f.a), B = teams.find(x => x.id === f.b); return R.createMatch({ fmt: D.makeFormat(t.fmt, t.overs), teams: [A, B], venue: f.venue, pitch: f.pitch, time: f.time, toss, first, knockout: isKnockout(f), title: t.kind === 'series' ? f.stage : `${t.name} · ${f.stage}` }); }
export function simFixture(t, f, teams, rand = Math.random) { const w = rand() < .5 ? 0 : 1, m = matchFor(t, f, teams, { win: w }, rand() < .5 ? 0 : 1); S.simMatch(new S.Ctx(teams, m, rand)); return record(t, f, m, teams); }
// play every other fixture that comes before the user's next one. returns those results
export function catchUp(t, teams, rand) { const out = []; let g = 0; while (!t.done && g++ < 200) { const f = next(t); if (!f || f.a === t.user || f.b === t.user) break; simFixture(t, f, teams, rand); out.push(f); } return out; }
export function leaders(t, key, n = 5) { const v = { runs: s => s.r, wkts: s => s.w * 1000 - s.wr / 10, sixes: s => s.s, pts: s => s.pts }[key]; return Object.entries(t.book).map(([pid, s]) => ({ pid, s, v: v(s) })).filter(x => x.v > 0).sort((a, b) => b.v - a.v).slice(0, n); }
export const seriesScore = t => t.teams.map(id => t.fixtures.filter(f => f.res?.win === id).length);
