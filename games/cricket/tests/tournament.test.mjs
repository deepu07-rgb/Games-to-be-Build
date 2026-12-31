import assert from 'node:assert/strict'; import * as D from '../js/data.js'; import * as T from '../js/tournament.js';
const teams = D.buildTeams(); const games = { wct20: 23, wcodi: 48, ct: 15, wtc: 16 };
for (const k of Object.keys(games)) for (const user of ['IND', 'AFG']) {
  const rand = D.rng(5), t = T.create(k, teams, { user, seed: 11, overs: k === 'wtc' ? 30 : 0 }); let mine = 0; while (!t.done) { T.catchUp(t, teams, rand); const f = T.next(t); if (!f) break; assert.ok(f.a === user || f.b === user); T.simFixture(t, f, teams, rand); mine++; }
  assert.equal(t.fixtures.length, games[k], k); assert.ok(t.done && t.champion && t.award); assert.ok(teams.some(x => x.id === t.champion)); const tb = T.table(t); assert.ok(tb.every((r, i) => !i || tb[i - 1].pts >= r.pts)); const saved = JSON.stringify(t); assert.deepEqual(JSON.parse(saved).champion, t.champion);
  console.log('ok ', k, user, 'champion', t.champion, 'award', t.award, 'user games', mine, 'top runs', T.leaders(t, 'runs')[0].s.r, 'top wkts', T.leaders(t, 'wkts')[0].s.w, 'save', (saved.length / 1024 | 0) + 'KB');
}
for (const n of [1, 3, 5]) { const t = T.create('series', teams, { user: 'PAK', opp: 'IND', fmt: 'TEST', overs: 45, n, seed: 3 }); while (!t.done) T.simFixture(t, T.next(t), teams, D.rng(n)); assert.equal(t.fixtures.length, n); assert.ok(t.award); console.log('ok  series', n, t.score, t.champion, t.award); }
console.log('tournament tests passed');
