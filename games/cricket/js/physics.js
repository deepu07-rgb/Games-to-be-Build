// Ball flight: gravity, drag, swing, drift and dip in the air, seam or turn off the pitch, then skid and roll on the outfield.
export const G = 9.81, BR = .036, KD = .0060;           // ball radius, drag constant (1/m)
export const STZ = 10.06, CRZ = 8.84;                    // stumps and popping crease distance from the middle of the pitch
export const SW2 = .1143 + BR * .9, SH = .711 + BR * .8; // half width and height of the stumps, allowing for the ball
const DT = 1 / 240;

// a cricket ball swings most at about 115 km/h; above 140 the airflow turns turbulent on both sides and conventional swing fades
export const swingAt = v => 1.12 - Math.min(.42, Math.pow((v - 32) / 14, 2) * .42);

// one integration step of a delivery. s: state {x,y,z,vx,vy,vz,t,n}; d: movement {sw, dip, dev, e, mu}
export function stepDelivery(s, d, dt) {
  const sp = Math.hypot(s.vx, s.vy, s.vz), k = KD * sp; let ax = -k * s.vx, ay = -G - k * s.vy; const az = -k * s.vz;
  if (!s.n) { const f = Math.min(1, s.t / .28); ax += (d.sw || 0) * f * f * 1.35 * swingAt(sp); ay -= d.dip || 0; } // swing builds late in the flight
  s.vx += ax * dt; s.vy += ay * dt; s.vz += az * dt; s.x += s.vx * dt; s.y += s.vy * dt; s.z += s.vz * dt; s.t += dt;
  if (s.y < BR && s.vy < 0) {
    s.y = BR; s.n++; const steep = Math.min(1, -s.vy / 9);
    if (s.n === 1) { // impact with friction: the steeper the ball comes down, the more pace the pitch takes out of it; a full ball skids on
      const e = (d.e || .56) - .06 * steep, J = -s.vy * (1 + e), g = Math.min((1 - (d.mu || .87)) * 3.04 * J, s.vz * 2 / 7); s.vz -= g; s.vx = s.vx * (1 - g / Math.max(8, s.vz + g)) + (d.dev || 0); s.vy = -s.vy * e; s.bx = s.x; s.bz = s.z; s.bt = s.t; } else { s.vy = -s.vy * .42; s.vz *= .82; s.vx *= .82; }
  } return s;
}
export function flight(p0, v0, d, zEnd = 30, tMax = 2.6) { // sampled path of a delivery
  const s = { x: p0[0], y: p0[1], z: p0[2], vx: v0[0], vy: v0[1], vz: v0[2], t: 0, n: 0 }, P = [{ ...s }]; while (s.t < tMax && s.z < zEnd) { stepDelivery(s, d, DT); P.push({ ...s }); } P.bt = s.bt; P.bx = s.bx; P.bz = s.bz; return P;
}
export function atTime(P, t) { const i = t / DT, a = Math.max(0, Math.min(P.length - 1, Math.floor(i))), b = Math.min(P.length - 1, a + 1), f = Math.max(0, Math.min(1, i - a)), A = P[a], B = P[b]; return { x: A.x + (B.x - A.x) * f, y: A.y + (B.y - A.y) * f, z: A.z + (B.z - A.z) * f, vx: A.vx, vy: A.vy, vz: A.vz, n: A.n, t }; }
export function atZ(P, z) { let a = 0, b = P.length - 1; if (P[b].z < z) return null; while (b - a > 1) { const m = (a + b) >> 1; if (P[m].z < z) a = m; else b = m; } const f = (z - P[a].z) / (P[b].z - P[a].z || 1); return atTime(P, (a + f) * DT); }

// find the launch direction that lands the ball on (tx, tz) at a given release speed
export function aimDelivery(p0, speed, tx, tz, d) {
  const land = (el, az) => { const s = { x: p0[0], y: p0[1], z: p0[2], vx: speed * Math.cos(el) * Math.sin(az), vy: speed * Math.sin(el), vz: speed * Math.cos(el) * Math.cos(az), t: 0, n: 0 }; const h = 1 / 160; while (s.t < 2.5) { const y0 = s.y, x0 = s.x, z0 = s.z; const sp = Math.hypot(s.vx, s.vy, s.vz), k = KD * sp, f = Math.min(1, s.t / .28); s.vx += (-k * s.vx + (d.sw || 0) * f * f * 1.35 * swingAt(sp)) * h; s.vy += (-G - k * s.vy - (d.dip || 0)) * h; s.vz += -k * s.vz * h; s.x += s.vx * h; s.y += s.vy * h; s.z += s.vz * h; s.t += h; if (s.y < BR) { const u = (y0 - BR) / (y0 - s.y || 1); return [x0 + (s.x - x0) * u, z0 + (s.z - z0) * u]; } } return [s.x, s.z]; };
  let el = -.06, az = Math.atan2(tx - p0[0], tz - p0[2]);
  for (let i = 0; i < 14; i++) { const [x, z] = land(el, az); const ez = tz - z, ex = tx - x; if (Math.abs(ez) < .01 && Math.abs(ex) < .004) break; const [, z2] = land(el + .002, az); const g = Math.max(8, (z2 - z) / .002); el += Math.max(-.06, Math.min(.06, ez / g)); az += ex / (tz - p0[2]); }
  return [speed * Math.cos(el) * Math.sin(az), speed * Math.sin(el), speed * Math.cos(el) * Math.cos(az)];
}

// batted ball on the field. returns samples every 1/60 s until it stops or crosses the rope
export function batted(p, v, R, wet = 0) {
  const s = { x: p[0], y: p[1], z: p[2], vx: v[0], vy: v[1], vz: v[2] }, P = [], h = 1 / 120; let n = 0, t = 0, roll = false, first = -1; const v0 = Math.hypot(v[0], v[1], v[2]) || 1, slice = v[1] / v0 > .25 ? Math.sin(Math.atan2(v[0], -v[2])) * .034 : 0; // side spin off the face bends a lofted ball away from straight P.push({ ...s, t, n });
  for (let i = 1; i < 120 * 14; i++) {
    const sp = Math.hypot(s.vx, s.vy, s.vz), k = KD * sp;
    if (!roll) { s.vx -= k * s.vx * h; s.vz -= k * s.vz * h; s.vy -= (G + k * s.vy) * h; if (slice && !n) { const hs = Math.hypot(s.vx, s.vz) || 1, a = slice * sp * h; s.vx += -s.vz / hs * a * hs / 30; s.vz += s.vx / hs * a * hs / 30; } } else { const g = Math.hypot(s.vx, s.vz), dec = 1.55 + .058 * g + wet; const f = Math.max(0, 1 - dec * h / (g || 1)); s.vx *= f; s.vz *= f; }
    s.x += s.vx * h; s.y += s.vy * h; s.z += s.vz * h; t += h;
    if (!roll && s.y < BR && s.vy < 0) { s.y = BR; if (!n) first = P.length; n++; const on = Math.abs(s.x) < 1.5 && Math.abs(s.z) < 11, vy = -s.vy; const loss = Math.min(.24, .05 + vy * .018); s.vx *= 1 - loss; s.vz *= 1 - loss; s.vy = vy * (on ? .54 : .40); if (s.vy < .75) { roll = true; s.vy = 0; } }
    if (i % 2 === 0) { P.push({ ...s, t, n }); const r = Math.hypot(s.x, s.z); if (r >= R) { P.end = n ? 'four' : 'six'; if (P.end === 'six') { for (let j = 0; j < 150; j++) { s.vx -= k * s.vx * h * 2; s.vz -= k * s.vz * h * 2; s.vy -= G * h * 2; s.x += s.vx * h * 2; s.y += s.vy * h * 2; s.z += s.vz * h * 2; t += h * 2; if (s.y < .3 || Math.hypot(s.x, s.z) > R + 34) break; P.push({ ...s, t, n: 0, over: 1 }); } } break; } if (roll && Math.hypot(s.vx, s.vz) < .15) break; }
  } if (!P.end) { const e = P[P.length - 1]; e.vx = e.vy = e.vz = 0; for (let j = 0; j < 480; j++) { t += 1 / 60; P.push({ ...e, t }); } } P.first = first; return P;
}
export const sampleAt = (P, t) => { const i = Math.max(0, Math.min(P.length - 1.001, t * 60)), a = Math.floor(i), f = i - a, A = P[a], B = P[Math.min(P.length - 1, a + 1)]; return { x: A.x + (B.x - A.x) * f, y: A.y + (B.y - A.y) * f, z: A.z + (B.z - A.z) * f, vx: A.vx, vy: A.vy, vz: A.vz, n: A.n, t }; };
// a throw that arrives at the given height; returns [velocity, time]
export function throwTo(p, q, speed) { const dx = q[0] - p[0], dy = q[1] - p[1], dz = q[2] - p[2], d = Math.hypot(dx, dz), T = Math.max(.12, d / speed * (1 + d * .0022)); return [[dx / T, dy / T + .5 * G * T, dz / T], T]; }
