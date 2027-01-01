// Strokes, deliveries, field settings and the computer's plans for batting and bowling.
import { STZ, CRZ, atZ } from './physics.js';
import { isSpin, isPace } from './data.js';
import * as R from './rules.js'; import * as S from './sim.js';

export const cl = (v, a, b) => v < a ? a : v > b ? b : v, lerp = (a, b, t) => a + (b - a) * t, D2R = Math.PI / 180;
export const gauss = r => Math.sqrt(-2 * Math.log(1 - r() + 1e-9)) * Math.cos(2 * Math.PI * r());
export const wrap = a => { while (a > 180) a -= 360; while (a < -180) a += 360; return a; };
export const hs = p => p.hand === 'L' ? -1 : 1; // +1: off side is +x

// ================================================================= strokes
// C: where bat meets ball in the batter's own space (matches the animation). lo..hi: natural direction range, 0 = back past the bowler, + = off side, 180 = behind
export const GUARD = .22, BATZ = 8.95;
const ST = (C, lo, hi, o = {}) => ({ C, lo, hi, pow: 1, ...o });
export const STROKES = {
  coverDrive: ST([-.46, .34, .84], 14, 80), straightDrive: ST([-.28, .36, .88], -13, 20), onDrive: ST([-.12, .36, .86], -50, -8), flick: ST([-.08, .46, .56], -142, -36, { pow: .92, name: 'Flick' }),
  squareCut: ST([-.80, .92, .10], 62, 128), lateCut: ST([-.62, .52, -.32], 116, 162, { pow: .72, risk: .10 }), pull: ST([-.22, 1.10, .62], -138, -50, { pow: 1.04, risk: .03 }), backPunch: ST([-.42, .86, .26], -12, 82, { pow: .86 }),
  sweep: ST([-.22, .30, .92], -146, -62, { spin: 1, pow: .88, risk: .06 }), reverseSweep: ST([-.55, .32, .72], 84, 155, { spin: 1, pow: .80, risk: .12, trick: 1 }),
  loftStraight: ST([-.26, .50, .90], -24, 26, { loft: 1 }), loftOff: ST([-.46, .52, .84], 22, 86, { loft: 1 }), slog: ST([-.20, .55, .84], -125, -18, { loft: 1, pow: 1.05, risk: .05 }), pullUp: ST([-.22, 1.10, .62], -138, -52, { loft: 1, clip: 'pull', pow: 1.03, risk: .04 }), hook: ST([-.10, 1.55, .50], -170, -72, { loft: 1, risk: .08 }),
  upperCut: ST([-.52, 1.52, .16], 92, 174, { loft: 1, pow: .86, risk: .05 }), slash: ST([-.80, .92, .10], 64, 130, { loft: 1, clip: 'squareCut', risk: .04 }), slogSweep: ST([-.22, .30, .92], -135, -52, { loft: 1, clip: 'sweep', spin: 1, risk: .06 }), ramp: ST([-.16, .92, .66], 148, 212, { loft: 1, pow: .74, risk: .14, trick: 1 }),
  squareDrive: ST([-.62, .40, .66], 56, 104, { pow: .94, risk: .01 }), glance: ST([-.10, .84, .36], -174, -116, { pow: .70 }), steer: ST([-.56, .86, -.12], 130, 170, { pow: .68, risk: .06 }), paddle: ST([-.14, .28, .82], -179, -136, { spin: 1, pow: .68, risk: .05 }),
  loftOn: ST([-.14, .52, .88], -60, -14, { loft: 1, risk: .01 }), pickUp: ST([-.06, .64, .56], -132, -62, { loft: 1, pow: .97, risk: .04 }), helicopter: ST([-.16, .24, .64], -76, 14, { loft: 1, pow: 1.05, risk: .05, sig: 1 }), scoop: ST([-.08, .62, .68], -180, -138, { loft: 1, pow: .76, risk: .13, trick: 1 }), switchHit: ST([-.50, .42, .86], 48, 128, { loft: 1, pow: .97, risk: .11, spin: 1, trick: 1 }),
  defend: ST([-.22, .46, .64], -30, 40, { def: 1 }), backDefend: ST([-.22, .84, .20], -40, 60, { def: 1 }), dig: ST([-.18, .16, .52], -38, 40, { def: 1, pow: .62 })
};
export const STROKE_NAME = { coverDrive: 'Cover drive', straightDrive: 'Straight drive', onDrive: 'On drive', flick: 'Flick', squareCut: 'Square cut', lateCut: 'Late cut', pull: 'Pull', backPunch: 'Back-foot punch', sweep: 'Sweep', reverseSweep: 'Reverse sweep', loftStraight: 'Lofted drive', loftOff: 'Inside-out drive', slog: 'Slog', pullUp: 'Pull', hook: 'Hook', upperCut: 'Upper cut', slash: 'Slash', slogSweep: 'Slog sweep', ramp: 'Ramp', squareDrive: 'Square drive', glance: 'Leg glance', steer: 'Steer', paddle: 'Paddle sweep', loftOn: 'Lofted on drive', pickUp: 'Pick-up shot', helicopter: 'Helicopter shot', scoop: 'Scoop', switchHit: 'Switch hit', defend: 'Forward defence', backDefend: 'Back-foot defence', dig: 'Dug out' };
export const BACK = new Set(['squareCut', 'lateCut', 'pull', 'backPunch', 'pullUp', 'hook', 'upperCut', 'slash', 'backDefend', 'glance', 'steer']); // played off the back foot
// families a batter can ask for by name. "auto" lets the aim and the ball decide
export const FAMILY = {
  auto: ['Auto', null], drive: ['Drive', 'coverDrive straightDrive onDrive squareDrive backPunch loftStraight loftOff loftOn'], cut: ['Cut', 'squareCut lateCut steer slash upperCut'], pull: ['Pull', 'pull pullUp hook slog'], flick: ['Flick', 'flick glance pickUp helicopter'], sweep: ['Sweep', 'sweep paddle slogSweep'], reverse: ['Reverse', 'reverseSweep switchHit'], scoop: ['Scoop', 'ramp scoop upperCut']
}; for (const k in FAMILY) FAMILY[k][1] = FAMILY[k][1] && new Set(FAMILY[k][1].split(' '));
// batting styles: how hard the batter swings and what they are willing to try
export const STYLES = {
  classic: { n: 'Classic', note: 'Straight bat and soft hands: fewer edges, a little less power', pow: .96, edge: .74, like: s => s.risk > .03 || s.trick ? .8 : 1.06 },
  power: { n: 'Power', note: 'Full swing: the ball goes further, mistakes cost more', pow: 1.07, edge: 1.25, like: s => s.pow > 1 || s.sig ? 1.18 : 1 },
  inventive: { n: 'Inventive', note: 'Scoops, reverse sweeps and switch hits come naturally', pow: 1, edge: 1.06, like: s => s.trick || s.sig ? 1.45 : 1, trick: .35 }
};
const inRange = (s, a) => { let lo = s.lo, hi = s.hi; let x = a; if (hi > 180 && x < lo - 90) x += 360; return x < lo ? lo - x : x > hi ? x - hi : 0; };
const fit = (s, a) => { let x = a; if (s.hi > 180 && x < s.lo - 90) x += 360; return wrap(cl(x, s.lo, s.hi)); };
export function strokeFit(s, path, h, spin, adv = 0) { // how well a stroke suits this ball: 0..1, plus where and when contact happens
  const p = atZ(path, BATZ - adv - s.C[2]); if (!p) return null; const lx = p.x * h, nx = -GUARD - s.C[0], dx = lx - nx, dy = p.y - s.C[1];
  const ex = Math.max(0, Math.abs(dx) - .24), ey = Math.max(0, Math.abs(dy) - .16); let q = Math.exp(-(ex * ex) / .06) * Math.exp(-(ey * ey) / (dy > 0 ? .06 : .10)); if (s.spin && !spin) q *= .62; if (p.n === 0 && p.y < .9) q = Math.min(1, q * 1.15); return { q, p, dx, dy, lx };
}
export function chooseStroke({ path, h, spin, mode, aim, adv = 0, fam, style }) { // mode: ground | loft | block. fam: a family from FAMILY, style: one from STYLES
  const only = mode !== 'block' && FAMILY[fam]?.[1], like = STYLES[style]?.like; if (only && ![...only].some(k => !!STROKES[k].loft === (mode === 'loft'))) mode = mode === 'loft' ? 'ground' : 'loft';
  let best = null; for (const k in STROKES) {
    const s = STROKES[k]; if (only && !only.has(k)) continue; if (mode === 'block' ? !s.def : s.def && !(k === 'dig' && mode === 'ground') || !!s.loft !== (mode === 'loft')) continue; const f = strokeFit(s, path, h, spin, adv); if (!f) continue; const off = mode === 'block' ? 0 : inRange(s, aim);
    let v = (f.q + .04) * Math.exp(-off * off / 900); if (k === 'dig') v *= f.p.y < .24 ? .95 : .12; if (s.trick && mode === 'loft') v *= .9; if (k === 'helicopter') v *= f.p.y < .42 ? 1.05 : .5; if (like) v *= like(s); if (!best || v > best.v) best = { k, s, v, f, dir: mode === 'block' ? 0 : fit(s, aim) };
  } return best;
}

// ================================================================= deliveries
// side: +1 moves away from a right-hander (towards +x). keyed by bowler type
const spinSet = (stock, sgn, o) => [{ id: 'stock', name: stock, dev: sgn, dip: 1.4, sw: -.6 * sgn }, ...o, { id: 'top', name: 'Top spinner', dev: 0, dip: 3.0, e: .68 }, { id: 'back', name: 'Slider', dev: sgn * .12, dip: -1.0, e: .52, mu: .9, pace: 1.06 }, { id: 'slow', name: 'Flighted', dev: sgn * 1.12, dip: 2.2, sw: -1.0 * sgn, pace: .88 }];
export function deliveries(b) {
  if (isPace(b.bowl)) return [{ id: 'away', name: 'Outswing', sw: 1, rel: 1 }, { id: 'in', name: 'Inswing', sw: -1, rel: 1 }, { id: 'seam', name: 'Seam up', seam: 1 }, { id: 'offc', name: 'Off cutter', dev: b.throwArm === 'L' ? .75 : -.75, pace: .92 }, { id: 'legc', name: 'Leg cutter', dev: b.throwArm === 'L' ? -.75 : .75, pace: .92 }, { id: 'slow', name: 'Slower ball', pace: .78, dip: 1.6 }, { id: 'knuck', name: 'Knuckle ball', pace: .82, dip: .9, seam: .5, wob: 1 }, { id: 'wob', name: 'Wobble seam', seam: 1, wob: 1.5 }];
  if (b.bowl === 'OB') return spinSet('Off break', -1, [{ id: 'arm', name: 'Arm ball', dev: 0, sw: 1.8, pace: 1.06 }, ...(b.skills.includes('Mystery') ? [{ id: 'other', name: 'Doosra', dev: .85, dip: 1.2 }] : [])]);
  if (b.bowl === 'SLA') return spinSet('Orthodox', 1, [{ id: 'arm', name: 'Arm ball', dev: 0, sw: -2.0, pace: 1.07 }, ...(b.skills.includes('Mystery') ? [{ id: 'other', name: 'Carrom ball', dev: -.85, dip: 1 }] : [])]);
  if (b.bowl === 'LB') return spinSet('Leg break', 1.12, [{ id: 'other', name: 'Googly', dev: -1, dip: 1.4 }, { id: 'arm', name: 'Flipper', dev: .05, dip: -.8, e: .44, mu: .92, pace: 1.12 }]);
  if (b.bowl === 'LWS') return spinSet('Wrist spin', -1.12, [{ id: 'other', name: 'Wrong ’un', dev: 1, dip: 1.4 }, { id: 'arm', name: 'Flipper', dev: -.05, dip: -.8, e: .44, mu: .92, pace: 1.12 }]);
  return [{ id: 'stock', name: 'Straight ball' }];
}
export const LENGTHS = p => p ? [['Yorker', .3, 2.1], ['Full', 2.1, 5.2], ['Good length', 5.2, 8.0], ['Short of a length', 8.0, 9.9], ['Bouncer', 9.9, 14]] : [['Yorker', .3, 1.7], ['Full', 1.7, 3.3], ['Good length', 3.3, 5.6], ['Short', 5.6, 14]];
export const lengthName = (z, pace) => { const L = STZ - z; if (L < .3) return 'Full toss'; for (const [n, a, b] of LENGTHS(pace)) if (L < b) return n; return 'Short'; };
export function bowlerSide(b, round) { const l = b.throwArm === 'L' ? -1 : 1; return round ? -l * .95 : l * .70; } // body position either side of the stumps
export const ACTIONS = { auto: 'Natural', bowlFast: 'High arm', bowlTall: 'Front-on, very high', bowlSling: 'Slinging', bowlRound: 'Round arm', bowlMed: 'Smooth and side-on' };
const clipOf = b => isPace(b.bowl) && BCLIP[b.look?.act] ? b.look.act : b.bowl === 'OB' ? 'bowlOff' : isSpin(b.bowl) ? (b.bowl === 'SLA' ? 'bowlOff' : 'bowlLeg') : /^[RL]M$/.test(b.bowl) ? 'bowlMed' : b.skills.includes('Mystery') || b.num % 7 === 3 ? 'bowlSling' : /RFM|LFM/.test(b.bowl) && b.num % 2 ? 'bowlMed' : 'bowlFast';
export const BCLIP = { bowlFast: { k: 1, S: 1.42, rel: [-.30, 2.06], run: 5.3, len: 17 }, bowlSling: { k: 1, S: 1.40, rel: [-.52, 1.86], run: 5.2, len: 16 }, bowlTall: { k: 1, S: 1.38, rel: [-.20, 2.08], run: 5.3, len: 17 }, bowlRound: { k: 1, S: 1.38, rel: [-.66, 1.72], run: 5.2, len: 16 }, bowlMed: { k: 1.12, S: 1.25, rel: [-.33, 2.03], run: 4.7, len: 13 }, bowlOff: { k: 1.32, S: 1.02, rel: [-.30, 1.98], run: 3.4, len: 5.5 }, bowlLeg: { k: 1.36, S: 1.00, rel: [-.42, 1.92], run: 3.3, len: 5.5 } };
export const bowlClip = clipOf;

// ================================================================= field settings. a: angle from straight (+ off side), d: metres from the striker, deep: on the rope
const P = (n, a, d) => ({ n, a, d }), DP = (n, a) => ({ n, a, deep: 1 });
export const POS = {
  slip1: P('First slip', 171, 14), slip2: P('Second slip', 164.5, 13.7), slip3: P('Third slip', 158, 13.3), gully: P('Gully', 143, 12.5), slip: P('Slip', 158, 3.7), shortThird: P('Short third', 146, 25), third: DP('Third', 151), backPoint: P('Backward point', 104, 25), point: P('Point', 88, 26), dPoint: DP('Deep point', 92), coverPt: P('Cover point', 72, 27), cover: P('Cover', 56, 27), xCover: P('Extra cover', 40, 28), sweeper: DP('Sweeper cover', 66), dxCover: DP('Deep extra cover', 44), midOff: P('Mid-off', 17, 31), longOff: DP('Long-off', 19),
  midOn: P('Mid-on', -17, 31), longOn: DP('Long-on', -19), midWkt: P('Midwicket', -48, 27), dMidWkt: DP('Deep midwicket', -57), cowCorner: DP('Cow corner', -38), squareLeg: P('Square leg', -84, 25), dSquare: DP('Deep square leg', -90), bSquare: DP('Deep backward square', -116), shortFine: P('Short fine leg', -140, 24), fineLeg: DP('Fine leg', -147), shortLeg: P('Short leg', -62, 2.5), sillyPoint: P('Silly point', 62, 2.5), legSlip: P('Leg slip', -160, 4.2), sillyMidOff: P('Silly mid-off', 24, 6), shortMidWkt: P('Short midwicket', -42, 15), shortCover: P('Short cover', 50, 15)
};
export const FIELDS = {
  pace: { attack: ['Attack', 'slip1 slip2 slip3 gully point cover midOff midOn midWkt'], new: ['New ball', 'slip1 slip2 backPoint cover midOff midOn midWkt third fineLeg'], ring: ['Ring', 'slip1 backPoint cover xCover midOff midOn midWkt squareLeg shortFine'], normal: ['Balanced', 'slip1 backPoint cover midOff midOn midWkt squareLeg third fineLeg'], spread: ['Spread', 'backPoint cover midOff midOn midWkt third sweeper dSquare fineLeg'], deep: ['Boundary riders', 'backPoint cover midWkt shortFine third dxCover longOff longOn dMidWkt'], yorker: ['Yorkers', 'backPoint shortThird midWkt squareLeg dPoint longOff longOn dMidWkt fineLeg'], bouncer: ['Short ball', 'backPoint cover midOff midOn third dPoint dMidWkt dSquare fineLeg'], cordon: ['Slip cordon', 'slip1 slip2 slip3 gully backPoint shortLeg midOff midOn fineLeg'], off: ['Off-side trap', 'slip1 slip2 gully backPoint coverPt xCover midOff midOn fineLeg'], leg: ['Leg-side trap', 'slip1 shortLeg legSlip point midOff midOn midWkt squareLeg fineLeg'], straight: ['Straight hitters', 'backPoint cover midOff midWkt shortFine longOff longOn dMidWkt third'] },
  spin: { attack: ['Attack', 'slip sillyPoint shortLeg cover midOff midOn midWkt squareLeg point'], new: ['Tight ring', 'slip shortThird backPoint cover midOff midOn midWkt squareLeg shortFine'], ring: ['Ring', 'slip backPoint cover xCover midOff midOn midWkt squareLeg shortFine'], normal: ['Balanced', 'slip backPoint cover midOff midOn midWkt shortFine longOn dSquare'], spread: ['Spread', 'shortThird backPoint cover midWkt midOff longOn dMidWkt dSquare sweeper'], deep: ['Boundary riders', 'shortThird backPoint cover shortFine longOff longOn dMidWkt dSquare sweeper'], yorker: ['Straight', 'shortThird point xCover squareLeg longOff longOn cowCorner dMidWkt dxCover'], bouncer: ['Leg side', 'backPoint cover midOff shortFine longOn dMidWkt dSquare bSquare sweeper'], cordon: ['Close catchers', 'slip sillyPoint shortLeg legSlip cover midOff midOn midWkt backPoint'], off: ['Off-side trap', 'slip sillyPoint shortThird point coverPt xCover midOff midOn midWkt'], leg: ['Leg-side trap', 'slip shortLeg legSlip point cover midOff midOn midWkt squareLeg'], straight: ['Straight hitters', 'slip backPoint cover midOff midWkt shortFine longOff longOn dMidWkt'] }
};
export function resolvePos(p, h, R0) { // world position of a named or custom position
  if (p.x !== undefined) return { x: p.x * h, z: p.z, n: p.n || 'Custom' }; const q = typeof p === 'string' ? POS[p] : p, a = q.a * D2R; const ux = Math.sin(a), uz = -Math.cos(a); let d = q.d; if (q.deep) { const r = R0 - 4.5, b = uz * CRZ; d = -b + Math.sqrt(b * b - CRZ * CRZ + r * r); } return { x: ux * d * h, z: CRZ + uz * d, n: q.n, k: typeof p === 'string' ? p : null };
}
export const outside = (x, z) => { const zz = Math.abs(z) < STZ ? 0 : Math.abs(z) - STZ; return Math.hypot(x, zz) > 27.43; };
export function fieldLegal(pts, h, m) { // pts: nine world positions. returns a list of problems
  const out = pts.filter(p => outside(p.x, p.z)).length, lim = R.restriction(m).out, bad = []; if (out > lim) bad.push(`${out} fielders outside the circle, ${lim} allowed`); const bs = pts.filter(p => p.x * h < 0 && p.z > CRZ).length; if (bs > 2) bad.push('More than two behind square on the leg side'); if (m.fmt.id !== 'TEST' && pts.filter(p => p.x * h < 0).length > 5) bad.push('More than five on the leg side'); if (pts.some(p => Math.abs(p.x) < 1.6 && Math.abs(p.z) < 11)) bad.push('A fielder is on the pitch'); return bad;
}
export function fieldFor(list, h, R0) { return list.map(k => resolvePos(k, h, R0)); }
export function autoField(cx) { // the computer captain's field
  const m = cx.m, I = R.innings(m), b = cx.P[I.bowler], spin = isSpin(b.bowl), F = FIELDS[spin ? 'spin' : 'pace'], lim = R.restriction(m).out, a = S.intent(cx); let k;
  const rec = I.overs.slice(-3), hot = rec.length ? rec.reduce((q, o) => q + o.r, 0) / rec.length : 0; if (m.fmt.id === 'TEST' && hot > 6.5) return { k: hot > 9 ? 'deep' : 'spread', L: F[hot > 9 ? 'deep' : 'spread'][1].split(' ') };
  if (m.fmt.id === 'TEST') { const set = I.bats[I.st]?.b > 60, col = I.w > 7; k = I.ballAge < 90 || col ? 'attack' : a > .4 ? 'spread' : set ? 'normal' : I.ps.r > 80 ? 'normal' : spin ? 'attack' : 'new'; }
  else if (I.so) k = 'ring'; else if (lim <= 2) k = spin ? 'new' : 'new'; else if (lim === 4) k = a > .55 ? 'spread' : 'normal'; else { const left = I.maxB - I.b; k = left < I.maxB * .2 ? (b.skills.includes('Death Expert') && !spin ? 'yorker' : 'deep') : a > .5 ? 'deep' : 'spread'; }
  let L = F[k][1].split(' '); const h = hs(cx.P[I.st]); if (fieldLegal(fieldFor(L, h, 70), h, m).length) { k = 'ring'; L = F.ring[1].split(' '); } return { k, L };
}

// ================================================================= the computer bowls
export function planDelivery(cx, rand, dif = {}) { // dif.be: how loose the computer's bowling is
  const m = cx.m, I = R.innings(m), b = cx.P[I.bowler], bt = cx.P[I.st], h = hs(bt), pace = isPace(b.bowl), D = deliveries(b), a = S.intent(cx), sf = S.surface(m), T = m.fmt.id === 'TEST'; const has = k => b.skills.includes(k), g = () => gauss(rand);
  const left = I.maxB ? (I.maxB - I.b) / I.maxB : 1, death = I.maxB && left < .2; let L, lx, d = D[0]; const pick = id => D.find(x => x.id === id) || D[0], r = rand();
  if (pace) {
    const swing = S.swingLeft(m); d = r < .30 * (.4 + swing) + .12 ? pick('away') : r < .5 * (.4 + swing) + .18 ? pick('in') : r < .84 ? pick('seam') : pick(rand() < .5 ? 'offc' : 'legc'); if (!T && a > .5 && rand() < (death ? .34 : .2)) d = pick('slow');
    const y = rand(), yk = death ? (has('Death Expert') ? .56 : .36) : T ? .03 : .06, bo = I.bn < m.fmt.bouncers ? (T ? .10 : death ? .10 : .11) + (sf.bounce > 1.1 ? .06 : 0) : 0; if (y < yk) { L = 1.3; lx = rand() < .7 ? .02 : .38; } else if (y < yk + bo) { L = 11.2; lx = .02; } else { L = lerp(6.9, 7.6, rand()) - (d.sw ? .8 : 0) + (death ? .8 : 0); lx = T ? .20 : .14 + rand() * .14; if (rand() < .16) L += 1.5; if (rand() < .12) L -= 2.4; }
  } else { d = r < .58 ? D[0] : D[1 + Math.floor(rand() * (D.length - 1))]; L = 4.4 + (a > .55 ? .5 : 0); lx = d.dev * h > 0 ? .02 : .30; if (rand() < .14) L += 1.3; if (rand() < .1) L -= 1.6; }
  const err = (1.55 - b.acc / 100 * 1.15) * (has('Miser') ? .85 : 1) * (dif.be || 1); return { d, L: L + g() * err * (L < 2.2 ? .75 : 1.0), lx: lx + g() * (.07 + err * .11) * (rand() < .075 ? 4.2 : 1), round: !pace && b.throwArm === (bt.hand) && rand() < .4, nb: rand() < .004 * (pace ? 1 : .3), effort: 1 - Math.abs(g()) * .025 };
}

// ================================================================= the computer bats
export function planShot(cx, path, spec, field, rand, dif = {}) {
  const m = cx.m, I = R.innings(m), B = cx.P[I.st], W = cx.P[I.bowler], h = hs(B), spin = isSpin(W.bowl), a = cl(S.intent(cx) + (dif.a || 0), 0, 1), T = m.fmt.id === 'TEST', { b, w, set } = S.duel(cx, I.st, I.bowler); const fh = I.fh;
  const at = atZ(path, STZ - 1.9), lx = at.x * h, y = at.y, st = atZ(path, STZ), hit = st && Math.abs(st.x) < .17 && st.y < .80; const wideOff = lx > .95, wideLeg = lx < -.42; if ((wideOff || wideLeg) && rand() < .92) return { leave: true };
  const chances = []; const free = f => { let mn = 99; for (const p of field) { const x = p.x * h, z = CRZ - p.z, an = Math.atan2(x, z) / D2R, dd = Math.hypot(x, z); const df = Math.abs(wrap(an - f)); if (dd > 3) mn = Math.min(mn, df * (dd > 45 ? 1.5 : 1)); } return mn; };
  const deepNear = f => { let mn = 99; for (const p of field) { const x = p.x * h, z = CRZ - p.z; if (Math.hypot(x, z) > 45) mn = Math.min(mn, Math.abs(wrap(Math.atan2(x, z) / D2R - f))); } return mn; }; const trick = B.skills.includes('360°');
  for (const mode of ['ground', 'loft']) for (let f = -180; f < 180; f += 15) {
    const c = chooseStroke({ path, h, spin, mode, aim: f + rand() * 10 - 5 }); if (!c || c.f.q < .22) continue; if (c.s.trick && !trick && rand() < .8) continue; const q = c.f.q; let v;
    if (mode === 'ground') v = q * (.42 + .036 * Math.min(24, free(c.dir))) * (1 - (c.s.risk || 0) * 2) * lerp(1.15, .75, a); else { const dn = Math.min(28, deepNear(c.dir)); v = Math.pow(q, 1.6) * (.85 + .008 * dn) * (1 - (c.s.risk || 0) * 1.5); }
    chances.push({ mode, dir: c.dir, k: c.k, q, v: v * (.8 + rand() * .4) });
  } chances.sort((x, y) => y.v - x.v); const pick = md => chances.find(c => c.mode === md), lf = pick('loft'), pl = lf ? cl((.012 + .45 * Math.pow(a, 1.9)) * (.25 + 1.05 * lf.q) * (B.pow / 80) * (fh ? 2.4 : 1) * (T ? .6 : 1), 0, .92) : 0; const best = lf && rand() < pl ? lf : pick('ground') || lf;
  const outsideOff = lx > .34, good = best ? best.q : 0; let sel = null; const atk = lerp(T ? .10 : .30, 1.0, Math.pow(a, .7)) * (.35 + .9 * good) * (.86 + .25 * set); const threat = hit || Math.abs(lx) < .25;
  const soft = lerp(.40, 1, Math.pow(rand(), lerp(2.4, .95, a)));
  if (best && (rand() < atk || fh || (!threat && good > .75 && rand() < (T ? .22 : .5)))) sel = { mode: best.mode, aim: best.dir + (best.mode === 'loft' ? gauss(rand) * 38 * (1.25 - B.bat / 100) : 0), pw: best.mode === 'ground' ? soft : 1 }; else if (!hit && outsideOff && rand() < (T ? .88 : .35) * (1.1 - a)) return { leave: true }; else sel = { mode: 'block', aim: 0 };
  const adv = spin && sel.mode === 'loft' && rand() < .22 && y < .8 ? 1.05 : 0;
  // timing error in units of the perfect window; the better side of the duel narrows it
  const edge = (b - w + 2) / 100, sg = (sel.mode === 'loft' ? 1.10 : sel.mode === 'block' ? .92 : 1.04) * Math.exp(-1.15 * edge) * (T ? .98 : m.fmt.id === 'ODI' ? 1.08 : .95) * (dif.s || 1) * (spec.bouncer ? 1.12 : 1) * (spec.d.id === 'slow' || spec.d.id === 'other' ? 1.10 : 1) * (W.skills.includes('Mystery') ? 1.05 : 1); return { ...sel, adv, err: gauss(rand) * sg + (spec.d.id === 'slow' ? -.35 * rand() : 0) };
}
export { atZ };
