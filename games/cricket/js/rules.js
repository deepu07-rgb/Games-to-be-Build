// Cricket laws and scoring for all formats. No rendering, no randomness: feed it one delivery at a time.
import { isSpin } from './data.js';

export const other = i => 1 - i;
const newBat = (pid, pos) => ({ pid, pos, r: 0, b: 0, f: 0, s: 0, out: null, in: true, at: 0 });
const newBowl = pid => ({ pid, b: 0, r: 0, w: 0, m: 0, wd: 0, nb: 0, over: 0, dots: 0, spell: 0 });

export function createMatch({ fmt, teams, venue, pitch, time = 'day', toss, first, title = '', knockout = false }) {
  // teams: two team objects with xi in batting order. first: index of the side batting first
  const m = { fmt, venue, pitch, time, title, knockout, toss, ids: teams.map(t => t.id), xi: teams.map(t => [...t.xi]), inns: [], cur: -1, status: 'live', result: null, day: 1, dayBalls: 0, totalBalls: 0, reviews: [fmt.reviews, fmt.reviews], first, pending: null, so: 0, log: [], catches: {}, runouts: {}, stumpings: {}, hat: {}, ms: [] };
  startInnings(m, first); return m;
}
export function startInnings(m, bat, o = {}) {
  const xi = m.xi[bat]; const I = { n: m.inns.length + 1, bat, bowl: other(bat), r: 0, w: 0, b: 0, x: { w: 0, nb: 0, b: 0, lb: 0, p: 0 }, bats: {}, bowls: {}, order: [], next: 2, st: null, ns: null, bowler: null, last: null, over: [], overs: [], fh: false, bn: 0, fow: [], ps: { r: 0, b: 0, w: 1 }, pss: [], target: null, maxB: o.maxB ?? (m.fmt.overs ? m.fmt.overs * 6 : 0), maxW: o.maxW ?? 10, so: !!o.so, fo: !!o.fo, dec: false, end: null, ballAge: 0, wagon: [], man: [], reviews: 0 };
  if (m.fmt.id !== 'TEST') m.reviews = [m.fmt.reviews, m.fmt.reviews]; else m.reviews = [m.fmt.reviews, m.fmt.reviews];
  m.inns.push(I); m.cur = m.inns.length - 1; const ord = o.order || xi; I.lineup = [...ord]; for (const [k, p] of [['st', ord[0]], ['ns', ord[1]]]) { I[k] = p; I.bats[p] = newBat(p, I.order.length + 1); I.order.push(p); }
  I.target = target(m); return I;
}
export const innings = m => m.inns[m.cur];
export const total = (m, side, upto = m.inns.length) => m.inns.slice(0, upto).filter(i => i.bat === side && !i.so).reduce((a, i) => a + i.r, 0);
function target(m) { // runs needed to win in the current innings, or null when setting a total
  const I = innings(m), n = m.inns.filter(i => !i.so).length; if (I.so) { const so = m.inns.filter(i => i.so); return so.length % 2 === 0 ? so[so.length - 2].r + 1 : null; }
  if (m.fmt.inns === 2) return n === 2 ? m.inns[0].r + 1 : null; if (n < 4) return null; return total(m, I.bowl) - total(m, I.bat, m.inns.length - 1) + 1;
}
export const lead = m => { const I = innings(m); return total(m, I.bat) - total(m, I.bowl); };
export const oversStr = b => Math.floor(b / 6) + (b % 6 ? '.' + b % 6 : '');
export const rr = (r, b) => b ? r * 6 / b : 0;
export const need = I => I.target ? { r: Math.max(0, I.target - I.r), b: I.maxB ? I.maxB - I.b : null } : null;
export const curOver = I => Math.floor(I.b / 6) + 1;
export function restriction(m) { const I = innings(m); if (!m.fmt.pp.length) return { out: 9, name: '' }; if (I.so) return { out: 2, name: 'Super Over' }; const o = curOver(I); for (let i = 0; i < m.fmt.pp.length; i++) { const p = m.fmt.pp[i]; if (o >= p[0] && o <= p[1]) return { out: p[2], name: i === 0 ? 'Powerplay' : m.fmt.pp.length > 2 ? 'Powerplay ' + (i + 1) : '' }; } return { out: 5, name: '' }; }
export function canBowl(m, pid) { const I = innings(m); if (pid === I.last) return false; const w = I.bowls[pid]; if (I.so) return true; if (m.fmt.per && w && w.b >= m.fmt.per * 6) return false; return true; }
export const legalBowlers = m => m.xi[innings(m).bowl].filter(p => canBowl(m, p));
export function setBowler(m, pid) { const I = innings(m); if (!canBowl(m, pid)) throw new Error('bowler not allowed'); I.bowler = pid; const w = I.bowls[pid] ||= newBowl(pid); w.over = 0; w.spell++; return w; }
export function newBallDue(m) { const I = innings(m); return m.fmt.id === 'TEST' && I.ballAge >= m.fmt.newBall * 6; }
export function takeNewBall(m) { innings(m).ballAge = 0; }

const BOWLER_W = new Set(['bowled', 'caught', 'lbw', 'stumped', 'hit wicket']);
/* ev: { kind: 'ok'|'wide'|'nb', bat, four, six, ran, byes, lb, wkt: { how, who, by, end: 'st'|'bw' }, m: {...} }
   bat  = runs credited to the batter; ran = completed runs that swap ends; end = where a run-out wicket was broken */
export function applyBall(m, ev) {
  const I = innings(m), out = [], S = I.bats[I.st], W = I.bowls[I.bowler]; if (!W) throw new Error('no bowler set'); if (I.end) throw new Error('innings over');
  const wide = ev.kind === 'wide', nb = ev.kind === 'nb', legal = !wide && !nb, br = wide ? 0 : ev.bat || 0, byes = ev.byes || 0, lb = ev.lb || 0; let w = ev.wkt || null; const wasFH = I.fh, st0 = I.st, ns0 = I.ns;
  if (w && (nb || wasFH) && w.how !== 'run out') w = null; if (w && wide && !['run out', 'stumped', 'hit wicket'].includes(w.how)) w = null;
  let tot = br + byes + lb, chg = br; if (wide) { const x = 1 + byes; tot = x; chg = x; I.x.w += x; W.wd++; } else { I.x.b += byes; I.x.lb += lb; } if (nb) { I.x.nb++; tot++; chg++; W.nb++; }
  const r0 = S.r, team0 = I.r; I.r += tot; W.r += chg; W.over += chg;
  if (!wide) { S.b++; S.r += br; if (ev.four) S.f++; if (ev.six) S.s++; } if (legal) { I.b++; W.b++; m.totalBalls++; m.dayBalls++; I.ballAge++; I.ps.b++; if (chg === 0) W.dots++; } I.ps.r += tot; (I.ps.by ||= {})[I.st] = (I.ps.by[I.st] || 0) + br;
  const code = w ? 'W' : wide ? (tot > 1 ? tot + 'wd' : 'wd') : nb ? (tot > 1 ? tot + 'nb' : 'nb') : byes ? byes + 'b' : lb ? lb + 'lb' : String(br);
  I.over.push({ c: code, r: tot, w: !!w, four: !!ev.four, six: !!ev.six }); if (!wide && ev.m?.ang !== undefined && br) I.wagon.push({ p: st0, a: ev.m.ang, d: ev.m.dist || 30, r: br });
  m.log.push({ i: m.cur, o: Math.floor((I.b - (legal ? 1 : 0)) / 6), b: (I.b - (legal ? 1 : 0)) % 6 + 1, bat: st0, bowl: I.bowler, c: code, r: tot, t: ev.text || '' }); if (m.log.length > 700) m.log.splice(0, 100);
  if (m.fmt.freeHit) I.fh = nb || (wasFH && wide); if (ev.m?.bouncer) I.bn++;
  // milestones
  for (let k = 50; k <= 1000; k += 50) if (r0 < k && S.r >= k) out.push({ t: 'bat', pid: st0, n: k, balls: S.b }); for (let k = 50; k <= 1000; k += 50) if (team0 < k && I.r >= k) out.push({ t: 'team', n: k });
  const p0 = I.ps.r - tot; for (let k = 50; k <= 600; k += 50) if (p0 < k && I.ps.r >= k) out.push({ t: 'stand', n: k, b: I.ps.b });
  // ends
  const swap = (ev.ran || 0) % 2 === 1; if (swap) [I.st, I.ns] = [I.ns, I.st];
  if (w) {
    const who = w.who || st0, B = I.bats[who]; I.w++; B.out = { how: w.how, by: w.by || null, bowler: BOWLER_W.has(w.how) ? I.bowler : null }; B.in = false; if (BOWLER_W.has(w.how)) { W.w++; }
    if (w.by) { const T = w.how === 'caught' ? m.catches : w.how === 'stumped' ? m.stumpings : w.how === 'run out' ? m.runouts : null; if (T) T[w.by] = (T[w.by] || 0) + 1; }
    I.fow.push({ w: I.w, r: I.r, b: I.b, pid: who }); I.pss.push({ ...I.ps, end: who }); I.ps = { r: 0, b: 0, w: I.w + 1 }; out.push({ t: 'wicket', pid: who, how: w.how, by: w.by, bowler: I.bowler, r: B.r, b: B.b });
    const h = m.hat[I.bowler] ||= []; if (BOWLER_W.has(w.how)) { h.push(1); if (h.length >= 3 && h.slice(-3).every(x => x)) out.push({ t: 'hattrick', pid: I.bowler }); if (W.w === 5) out.push({ t: 'five', pid: I.bowler }); const mw = m.inns.reduce((a, i) => a + (i.bowls[I.bowler]?.w || 0), 0); if (mw === 10 && W.w !== 10) out.push({ t: 'ten', pid: I.bowler }); } else if (legal) h.push(0);
    if (I.w < I.maxW && I.next < I.lineup.length) { // next batter: at the broken end for a run out, on strike otherwise
      const nx = I.lineup[I.next++]; I.bats[nx] = newBat(nx, I.order.length + 1); I.bats[nx].at = I.b; I.order.push(nx); const surv = who === st0 ? ns0 : st0;
      if (w.how === 'run out') { if (w.end === 'bw') { I.ns = nx; I.st = surv; } else { I.st = nx; I.ns = surv; } } else { I.st = nx; I.ns = surv; } out.push({ t: 'newbat', pid: nx });
    } else if (I.st === who) I.st = null; else if (I.ns === who) I.ns = null;
  } else if (legal) (m.hat[I.bowler] ||= []).push(0);
  // end of innings / over
  const allOut = I.w >= I.maxW, chased = I.target !== null && I.r >= I.target; let overEnd = false;
  if (legal && I.b % 6 === 0) { overEnd = true; if (W.over === 0) { W.m++; out.push({ t: 'maiden', pid: I.bowler }); } I.overs.push({ balls: I.over, r: I.over.reduce((a, x) => a + x.r, 0), w: I.over.filter(x => x.w).length, by: I.bowler, tot: I.r }); I.over = []; I.last = I.bowler; I.bn = 0; if (I.st !== null || I.ns !== null) [I.st, I.ns] = [I.ns, I.st]; out.push({ t: 'over' }); }
  if (allOut) endInnings(m, 'all out', out); else if (chased) endInnings(m, 'target', out); else if (I.maxB && I.b >= I.maxB) endInnings(m, 'overs', out);
  else if (overEnd) { I.bowler = null; if (m.fmt.id === 'TEST') dayCheck(m, out); }
  I.man = I.overs.map(o => o.r); return out;
}
function dayCheck(m, out) {
  if (m.status !== 'live') return; const per = m.fmt.dayOvers * 6; const s = Math.floor(m.dayBalls / (per / 3)); if (m.dayBalls >= per) { m.day++; m.dayBalls = 0; out.push({ t: 'stumps', day: m.day - 1 }); if (m.day > m.fmt.days) { innings(m).end = 'time'; finish(m, { type: 'draw' }); out.push({ t: 'match' }); } } else if (s !== (m.sess || 0) && s > 0) out.push({ t: s === 1 ? 'lunch' : 'tea' }); m.sess = m.dayBalls ? s : 0;
}
export const testBallsLeft = m => (m.fmt.days - m.day + 1) * m.fmt.dayOvers * 6 - m.dayBalls;
export function declare(m) { const I = innings(m), out = []; I.dec = true; endInnings(m, 'declared', out); return out; }
export function endInnings(m, why, out) {
  const I = innings(m); I.end = why; if (I.over.length) { I.overs.push({ balls: I.over, r: I.over.reduce((a, x) => a + x.r, 0), w: I.over.filter(x => x.w).length, by: I.bowler, tot: I.r }); I.over = []; } I.pss.push({ ...I.ps, open: true }); out.push({ t: 'innings', why });
  if (I.so) { const so = m.inns.filter(i => i.so); if (so.length % 2) { m.pending = { t: 'so2', bat: other(I.bat) }; return; } const [a, b] = so.slice(-2); if (a.r === b.r) { m.pending = { t: 'so1', bat: b.bat }; out.push({ t: 'tie' }); } else { const win = a.r > b.r ? a.bat : b.bat; finish(m, { type: 'win', win, by: 'Super Over' }); out.push({ t: 'match' }); } return; }
  const n = m.inns.filter(i => !i.so).length;
  if (m.fmt.inns === 2) {
    if (n === 1) { m.pending = { t: 'next', bat: other(I.bat) }; return; }
    if (I.r >= I.target) finish(m, { type: 'win', win: I.bat, by: I.maxW - I.w + ' wicket' + (I.maxW - I.w === 1 ? '' : 's') }); else if (I.r === I.target - 1) { out.push({ t: 'tie' }); if (m.fmt.superOver) { m.pending = { t: 'so1', bat: I.bat }; return; } finish(m, { type: 'tie' }); } else finish(m, { type: 'win', win: I.bowl, by: runs(I.target - 1 - I.r) }); out.push({ t: 'match' }); return;
  }
  m.dayBalls += 12; // ten minutes lost between innings
  if (m.dayBalls >= m.fmt.dayOvers * 6) { m.day++; m.dayBalls = 0; m.sess = 0; out.push({ t: 'stumps', day: m.day - 1 }); if (m.day > m.fmt.days && !(n === 4 || (n === 3 && total(m, I.bat) < total(m, I.bowl)))) { finish(m, { type: 'draw' }); out.push({ t: 'match' }); return; } }
  const A = total(m, I.bat), B = total(m, I.bowl);
  if (n === 1) m.pending = { t: 'next', bat: other(I.bat) };
  else if (n === 2) { const d = B - A; m.pending = d >= m.fmt.followOn ? { t: 'followOn', by: I.bowl, bat: I.bat, lead: d } : { t: 'next', bat: I.bowl }; }
  else if (n === 3) { if (A < B) { finish(m, { type: 'win', win: I.bowl, by: 'an innings and ' + runs(B - A) }); out.push({ t: 'match' }); } else m.pending = { t: 'next', bat: other(I.bat) }; }
  else { if (I.r >= I.target) finish(m, { type: 'win', win: I.bat, by: I.maxW - I.w + ' wicket' + (I.maxW - I.w === 1 ? '' : 's') }); else if (I.end === 'all out') finish(m, I.r === I.target - 1 ? { type: 'tie' } : { type: 'win', win: I.bowl, by: runs(I.target - 1 - I.r) }); else finish(m, { type: 'draw' }); out.push({ t: 'match' }); }
}
const runs = n => n + ' run' + (n === 1 ? '' : 's');
// start whatever comes after a finished innings. opt.enforce answers the follow-on question; opt.so gives the two or three super-over batters and the bowler
export function proceed(m, opt = {}) {
  const p = m.pending; if (!p) return null; m.pending = null;
  if (p.t === 'followOn') return opt.enforce ? startInnings(m, p.bat, { fo: true, order: opt.order }) : startInnings(m, p.by, { order: opt.order });
  if (p.t === 'so1' || p.t === 'so2') { if (p.t === 'so1') m.so++; const xi = m.xi[p.bat]; return startInnings(m, p.bat, { so: true, maxB: 6, maxW: 2, order: opt.order || xi.slice(0, 3) }); } return startInnings(m, p.bat, { order: opt.order });
}
function finish(m, r) { m.status = 'done'; m.result = r; m.pending = null; m.awards = awards(m); }
export function resultText(m, teams) { const r = m.result; if (!r) return ''; const n = i => teams.find(t => t.id === m.ids[i]).name; return r.type === 'win' ? `${n(r.win)} won ${r.by === 'Super Over' ? 'in the Super Over' : 'by ' + r.by}` : r.type === 'tie' ? 'Match tied' : r.type === 'draw' ? 'Match drawn' : 'No result'; }

// ---------------------------------------------------------------- awards
export function points(m, pid) { // impact score behind the man of the match award
  const side = m.xi[0].includes(pid) ? 0 : 1, T = m.fmt.id === 'TEST'; let p = 0; let par = 0, pb = 0; for (const i of m.inns) if (!i.so) { par += i.r; pb += i.b; } const rpb = pb ? par / pb : 1;
  for (const i of m.inns) {
    const b = i.bats[pid]; if (b && i.bat === side) { p += b.r + b.f * .5 + b.s * 1.2; if (!T && b.b >= 6) p += Math.max(-15, Math.min(35, (b.r - b.b * rpb) * .7)); p += Math.floor(b.r / 50) * 9; if (!b.out && i.target && i.r >= i.target) p += 10; }
    const w = i.bowls[pid]; if (w) { p += w.w * (T ? 17 : 23) + w.m * (T ? .6 : 5) + (w.w >= 5 ? 22 : w.w >= 3 ? 10 : 0); if (!T && w.b >= 6) p += Math.max(-18, Math.min(30, (w.b * rpb - w.r) * .9)); }
  } p += (m.catches[pid] || 0) * 7 + (m.stumpings[pid] || 0) * 9 + (m.runouts[pid] || 0) * 9; if (m.result?.type === 'win' && m.result.win === side) p = p > 0 ? p * 1.22 : p; return p;
}
export function awards(m) { const L = [...m.xi[0], ...m.xi[1]].map(pid => ({ pid, p: points(m, pid) })).sort((a, b) => b.p - a.p); return { mom: L[0].pid, list: L.slice(0, 5), all: Object.fromEntries(L.map(x => [x.pid, +x.p.toFixed(1)])) }; }
export function playerLine(m, pid) { const s = []; for (const i of m.inns) { if (i.so) continue; const b = i.bats[pid]; if (b && (b.b || b.out)) s.push(`${b.r}${b.out ? '' : '*'} (${b.b})`); } for (const i of m.inns) { if (i.so) continue; const w = i.bowls[pid]; if (w && w.b) s.push(`${w.w}/${w.r}`); } const c = m.catches[pid]; if (c) s.push(c + (c > 1 ? ' catches' : ' catch')); return s.join('  ·  '); }

// ---------------------------------------------------------------- career / tournament aggregates
export const blankStat = () => ({ m: 0, inn: 0, no: 0, r: 0, b: 0, hs: 0, hsn: 0, f: 0, s: 0, h: 0, fi: 0, wb: 0, wr: 0, w: 0, bw: 0, br: 999, fw: 0, c: 0, st: 0, ro: 0, pts: 0, mom: 0 });
export function addStats(book, m) {
  for (const side of [0, 1]) for (const pid of m.xi[side]) {
    const s = book[pid] ||= blankStat(); s.m++; for (const i of m.inns) {
      if (i.so) continue; const b = i.bats[pid]; if (b && i.bat === side) { s.inn++; if (!b.out) s.no++; s.r += b.r; s.b += b.b; s.f += b.f; s.s += b.s; if (b.r >= 100) s.h++; else if (b.r >= 50) s.fi++; if (b.r > s.hs || (b.r === s.hs && !b.out)) { s.hs = b.r; s.hsn = b.out ? 0 : 1; } }
      const w = i.bowls[pid]; if (w) { s.wb += w.b; s.wr += w.r; s.w += w.w; if (w.w >= 5) s.fw++; if (w.w > s.bw || (w.w === s.bw && w.r < s.br)) { s.bw = w.w; s.br = w.r; } }
    } s.c += m.catches[pid] || 0; s.st += m.stumpings[pid] || 0; s.ro += m.runouts[pid] || 0; s.pts += m.awards?.all[pid] || 0; if (m.awards?.mom === pid) s.mom++;
  }
}
export const howOut = (b, name) => { if (!b.out) return 'not out'; const { how, by, bowler } = b.out, B = bowler ? name(bowler) : ''; if (how === 'bowled') return 'b ' + B; if (how === 'lbw') return 'lbw b ' + B; if (how === 'caught') return by === bowler ? 'c & b ' + B : `c ${name(by)} b ${B}`; if (how === 'stumped') return `st ${name(by)} b ${B}`; if (how === 'run out') return `run out${by ? ` (${name(by)})` : ''}`; return `${how} b ${B}`; };
export { isSpin };
