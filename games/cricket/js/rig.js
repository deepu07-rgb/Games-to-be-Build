// Player model: loads the body built in Blender, assembles kit, faces and equipment, and solves poses with IK.
// Every bone's rest rotation is identity, so a bone's world rotation maps rest space straight to posed space.
import * as THREE from 'three';

export const PART = { skin: 0, lips: 1, eyew: 2, iris: 3, pupil: 4, hair: 5, shirt: 6, shtrim: 7, trouser: 8, shoe: 9, sole: 10, cap: 11, captrim: 12, helmet: 13, grille: 14, pad: 15, padtrim: 16, glove: 17, glovetrim: 18, gum: 19, teeth: 20 };
const NPART = 21;

// ---------------------------------------------------------------- pose channels
export const CH = { hip: [0, 3], hipR: [3, 3], sp: [6, 3], hd: [9, 3], lh: [12, 3], rh: [15, 3], le: [18, 3], re: [21, 3], lf: [24, 3], rf: [27, 3], lfr: [30, 2], rfr: [32, 2], bat: [34, 3], bd: [37, 3], bf: [40, 3], gl: [43, 1], gr: [44, 1], lc: [45, 1], rc: [46, 1], hsl: [47, 1], hsr: [48, 1], kn: [49, 2], lw: [51, 2], rw: [53, 2], ptl: [55, 1], ptr: [56, 1], cup: [57, 1] };
export const NCH = 58;
export const REST = new Float32Array(NCH);
export function setPose(P, o) { for (const k in o) { const c = CH[k]; const v = o[k]; if (!c) throw new Error('bad channel ' + k); if (c[1] === 1) P[c[0]] = v; else for (let i = 0; i < c[1]; i++) if (v[i] !== undefined && v[i] !== null) P[c[0] + i] = v[i]; } return P; }
setPose(REST, { hip: [0, .912, 0], hipR: [0, 0, 0], sp: [0, .02, 0], hd: [0, 0, 0], lh: [.27, .80, .06], rh: [-.27, .80, .06], le: [.5, -.1, -1], re: [-.5, -.1, -1], lf: [.11, 0, .08], rf: [-.11, 0, .08], lfr: [.12, 0], rfr: [-.12, 0], bat: [-.2, .8, .2], bd: [0, -1, 0], bf: [0, 0, 1], gl: 0, gr: 0, lc: .35, rc: .35, hsl: 0, hsr: 0, kn: [0, 0], lw: [0, 0], rw: [0, 0], ptl: 0, ptr: 0, cup: 0 });
export const pose = o => setPose(REST.slice(), o);

// Hand shapes. lc and rc in an animation go from 0 open, through .35 hanging loose and .8 holding a ball, to 1 fist. ptl and ptr point the index finger.
// bend: how far each joint turns in radians, on top of the modelled hand, for index, middle, ring and little finger, knuckle first.
// close: how far the fingers come together. thumb: where its three bones point, as [along the fingers, towards the palm, towards the index side].
export const HAND = {
  open: { bend: [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], close: 0, thumb: null },
  loose: { bend: [[.10, .22, .12], [.17, .29, .16], [.23, .35, .20], [.28, .38, .22]], close: .60, thumb: [[.74, .30, .60], [.90, .30, .32], [.94, .32, .10]] },
  ball: { bend: [[.34, .48, .30], [.34, .50, .30], [.50, .78, .45], [.62, .90, .50]], close: .45, thumb: [[.66, .62, .42], [.72, .66, .16], [.84, .52, -.10]] },
  fist: { bend: [[1.22, 1.62, .90], [1.28, 1.66, .95], [1.32, 1.66, .95], [1.34, 1.62, .95]], close: .95, thumb: [[.84, .50, .26], [.60, .34, -.72], [.16, -.04, -.98]] },
  bat: { bend: [[.78, 1.10, .60], [.88, 1.18, .65], [.95, 1.20, .65], [1.0, 1.15, .65]], close: .80, thumb: [[.72, .62, .32], [.56, .52, -.64], [.22, .06, -.97]] },
  point: { bend: [[-.05, -.12, -.10], [1.28, 1.66, .95], [1.32, 1.66, .95], [1.34, 1.62, .95]], close: .80, thumb: [[.84, .52, .20], [.58, .36, -.72], [.16, -.02, -.98]] }
};

// ---------------------------------------------------------------- tiny vector maths on plain arrays (no allocation in the hot path)
const V = () => new THREE.Vector3();
const _u2 = V(), _w2 = V(), _v = V(), _x = V(), _y = V(), _z = V(), _a = V(), _b = V(), _c = V(), _d = V(), _e = V(), _n = V(), _p = V(), _f = V(), _g = V(), _h = V();
const mA = new THREE.Matrix4(), mB = new THREE.Matrix4();
const eul = new THREE.Euler(0, 0, 0, 'YXZ');
function basisQ(out, prim, sec) { // orthonormal basis with x=prim, z=prim×sec
  _x.copy(prim).normalize(); _z.crossVectors(_x, sec); if (_z.lengthSq() < 1e-8) _z.set(_x.y, -_x.x, .01).cross(_x); _z.normalize(); _y.crossVectors(_z, _x);
  return out.setFromRotationMatrix(mA.makeBasis(_x, _y, _z));
}

export class PlayerModel {
  static async load(base) {
    const m = new PlayerModel(), js = await (await fetch(base + 'body.json')).json(), buf = Uint8Array.from(atob(js.bin), c => c.charCodeAt(0)).buffer;
    const move = (d, n) => { const A = new (d.b === 2 ? Int16Array : Int8Array)(buf, d.at, d.n * n * 3), k = d.s / (d.b === 2 ? 32767 : 127); return Array.from({ length: d.n }, (_, i) => ({ a: A.subarray(i * n * 3, (i + 1) * n * 3), k })); }; m.mods = {};
    for (const [name, p] of Object.entries(js.parts)) { const n = p.n, q = new Uint16Array(buf, p.P, n * 3), P = new Float32Array(n * 3); for (let i = 0; i < n * 3; i++) P[i] = p.lo[i % 3] + q[i] / 65535 * p.sz[i % 3]; const nq = new Int8Array(buf, p.N, n * 3), N = Float32Array.from(nq, v => v / 127); m.mods[name] = { n, P, N, T: new Int8Array(buf, p.T, n * 4), U: new Uint16Array(buf, p.U, n * 2), A: new Uint8Array(buf, p.A, n * 3), J: new Uint8Array(buf, p.J, n * 4), W: new Uint8Array(buf, p.W, n * 4), I: new Uint16Array(buf, p.I, p.ni), D: move(p.D, n), F: p.F ? move(p.F, n) : null, FN: p.FN ? move(p.FN, n) : null, E: p.E ? move(p.E, n) : null, EN: p.EN ? move(p.EN, n) : null }; }
    m.bones = js.bones.map(([name, parent, o]) => ({ name, parent, off: new THREE.Vector3(...o) }));
    for (const b of m.bones) { b.head = b.off.clone(); if (b.parent >= 0) b.head.add(m.bones[b.parent].head); }
    m.bi = Object.fromEntries(m.bones.map((b, i) => [b.name, i])); m.pts = js.points; m.headC = js.headC; m.headR = js.headR; m.geoCache = new Map(); m._prep(); return m;
  }
  _prep() {
    const H = n => this.bones[this.bi[n]].head, P = n => new THREE.Vector3(...this.pts[n]);
    this.L = {};
    for (const s of ['l', 'r']) {
      const u = H('uarm_' + s), f = H('farm_' + s), h = H('hand_' + s), k = ['index1_', 'middle1_', 'ring1_', 'little1_'].reduce((v, n) => v.addScaledVector(H(n + s), .25), new THREE.Vector3());
      const du = f.clone().sub(u), df = h.clone().sub(f), nr = du.clone().cross(df);
      const dn = P('dorsal_' + s), fd = k.clone().sub(h);
      const t = H('thigh_' + s), c = H('calf_' + s), a = H('foot_' + s), b = H('toe_' + s);
      const dt = c.clone().sub(t), dc = a.clone().sub(c);
      this.L[s] = {
        la: du.length(), lb: df.length(), qU: basisQ(new THREE.Quaternion(), du, df).invert(), qF: null,
        du: du.normalize(), df: df.normalize(), clav: u.clone().sub(H('clav_' + s)),
        qH: basisQ(new THREE.Quaternion(), fd, dn).invert(), fd: fd.clone().normalize(), dn, palm: fd.clone().multiplyScalar(.85).addScaledVector(dn, -.028), handLen: fd.length(), palmLen: fd.length() * .85,
        lt: dt.length(), lc: dc.length(), dt: dt.normalize(), dc: dc.normalize(), ankle: a.clone(), ball: new THREE.Vector3(b.x, 0, b.z + .03), curl: P('f51_' + s).sub(P('f21_' + s)).normalize(), wc: P('f21_' + s).sub(P('f51_' + s)).normalize()
      };
      // forearm rest basis uses the same bend normal as the upper arm
      const zz = new THREE.Vector3().crossVectors(this.L[s].du, this.L[s].df).normalize();
      this.L[s].nr = zz;
      this.L[s].qU = basisQ(new THREE.Quaternion(), this.L[s].du, new THREE.Vector3().crossVectors(zz, this.L[s].du)).invert();
      this.L[s].qF = basisQ(new THREE.Quaternion(), this.L[s].df, new THREE.Vector3().crossVectors(zz, this.L[s].df)).invert();
      const fw = new THREE.Vector3(0, 0, 1), kn = new THREE.Vector3().crossVectors(this.L[s].dt, fw).normalize();
      this.L[s].qT = basisQ(new THREE.Quaternion(), this.L[s].dt, new THREE.Vector3().crossVectors(kn, this.L[s].dt)).invert();
      this.L[s].qC = basisQ(new THREE.Quaternion(), this.L[s].dc, new THREE.Vector3().crossVectors(kn, this.L[s].dc)).invert();
    }
    this.off = this.bones.map(b => b.off);
    for (const s of ['l', 'r']) { const L = this.L[s]; L.wr = new THREE.Quaternion().setFromUnitVectors(L.fd, L.fd.clone().lerp(L.df, .8).normalize()); }
    this._hands();
  }
  _hands() { // each finger bends about its own axis; each thumb shape is three turns that aim its bones
    const P = n => new THREE.Vector3(...this.pts[n]), cr = (a, b) => new THREE.Vector3().crossVectors(a, b); this.fin = new Uint8Array(this.bones.length);
    for (const s of ['l', 'r']) {
      const L = this.L[s], dn = L.dn.clone().normalize(), fd = L.fd.clone().addScaledVector(dn, -L.fd.dot(dn)).normalize(), side = L.curl.clone().negate(); side.addScaledVector(dn, -side.dot(dn)).addScaledVector(fd, -side.dot(fd)).normalize();
      const at = (f, k) => P(`f${f}${k}_${s}`), dir = (f, a, b) => at(f, b).sub(at(f, a)).normalize(), mid = dir(3, 1, 4); mid.addScaledVector(dn, -mid.dot(dn)).normalize();
      L.fingers = ['index', 'middle', 'ring', 'little'].map((n, i) => { const d = dir(i + 2, 1, 4), q = d.clone().addScaledVector(dn, -d.dot(dn)).normalize(); return { b: [1, 2, 3].map(k => this.bi[n + k + '_' + s]), ax: cr(d, dn.clone().negate()).normalize(), sp: Math.atan2(cr(mid, q).dot(dn), mid.dot(q)) }; });
      L.thumb = [1, 2, 3].map(k => this.bi[`thumb${k}_${s}`]); L.dnn = dn; L.hold = L.palm.clone().addScaledVector(dn, -.017).addScaledVector(fd, .010); L.aim = {}; for (const f of L.fingers) f.b.forEach(i => this.fin[i] = 1); L.thumb.forEach(i => this.fin[i] = 1);
      for (const k in HAND) L.aim[k] = [0, 1, 2].map(i => { const t = HAND[k].thumb; return t ? new THREE.Quaternion().setFromUnitVectors(dir(1, i + 1, i + 2), fd.clone().multiplyScalar(t[i][0]).addScaledVector(dn, -t[i][1]).addScaledVector(side, t[i][2]).normalize()) : new THREE.Quaternion(); });
    }
  }
  // one mesh for a whole outfit. solid parts are one draw call; loose hair, named after a "/", is a second one
  geometry(kind, build = 0, face = 0) { // build: 0 fielder and spin bowler, 1 power batter, 2 fast bowler, 3 umpire. face: one of seven heads, or 7 and 8 for umpires
    const key = kind + '|' + build + '|' + face, old = this.geoCache.get(key); if (old) { this.geoCache.delete(key); this.geoCache.set(key, old); return old; }
    const g = new THREE.BufferGeometry(), groups = kind.split('/').map(l => l.split(',').filter(Boolean).map(n => this.mods[n])), all = groups.flat(); let nv = 0, ni = 0; for (const m of all) { nv += m.n; ni += m.I.length; }
    const P = new Float32Array(nv * 3), N = new Float32Array(nv * 3), T = new Int8Array(nv * 4), U = new Uint16Array(nv * 2), A = new Uint8Array(nv * 4), J = new Uint8Array(nv * 4), W = new Uint8Array(nv * 4), I = new (nv > 65535 ? Uint32Array : Uint16Array)(ni); let v = 0, k = 0; const X = [0, 1, 2, 3].map(() => new Int8Array(nv * 4)), XN = [1, 2].map(() => new Int8Array(nv * 4));
    groups.forEach((ms, gi) => { const k0 = k; for (const m of ms) {
      const o = v * 3; P.set(m.P, o); N.set(m.N, o); const add = (B, d) => { for (let i = 0; i < d.a.length; i++) B[o + i] += d.a[i] * d.k; }; if (build) add(P, m.D[build - 1]); if (m.F) add(P, m.F[face]); if (m.FN) add(N, m.FN[face]);
      if (m.E) m.E.forEach((d, e) => { const q = d.k / EXS * 127, X0 = X[e]; for (let i = 0; i < m.n; i++) for (let j = 0; j < 3; j++) X0[(v + i) * 4 + j] = Math.max(-127, Math.min(127, Math.round(d.a[i * 3 + j] * q))); }); if (m.EN) [1, 2].forEach((e, z) => { const d = m.EN[e], q = d.k * 63; for (let i = 0; i < m.n; i++) for (let j = 0; j < 3; j++) XN[z][(v + i) * 4 + j] = Math.max(-127, Math.min(127, Math.round(d.a[i * 3 + j] * q))); });
      T.set(m.T, v * 4); U.set(m.U, v * 2); J.set(m.J, v * 4); W.set(m.W, v * 4); for (let i = 0; i < m.n; i++) { A[(v + i) * 4] = m.A[i * 3]; A[(v + i) * 4 + 1] = m.A[i * 3 + 1]; A[(v + i) * 4 + 2] = m.A[i * 3 + 2]; } for (let i = 0; i < m.I.length; i++) I[k + i] = m.I[i] + v; v += m.n; k += m.I.length; } g.addGroup(k0, k - k0, gi); });
    const at = (n, a, c, u) => g.setAttribute(n, new THREE.BufferAttribute(a, c, u)); at('position', P, 3); at('normal', N, 3); at('tangent', T, 4, true); at('uv', U, 2, true); at('aInfo', A, 4, false); X.forEach((a, i) => at('ex' + i, a, 4, true)); XN.forEach((a, i) => at('en' + i, a, 4, true)); at('skinIndex', J, 4); at('skinWeight', W, 4, true); g.setIndex(new THREE.BufferAttribute(I, 1)); g.boundingSphere = new THREE.Sphere(new THREE.Vector3(0, .9, 0), 1.6);
    this.geoCache.set(key, g); if (this.geoCache.size > 60) { const [k2, g2] = this.geoCache.entries().next().value; this.geoCache.delete(k2); g2.dispose(); } return g;
  }
}

// ---------------------------------------------------------------- faces: head shape, skin photograph, eyebrows and hair cut, always the same for the same person
export const PHOTOS = ['sa', 'sb', 'af', 'ag', 'eu'];
const hash = s => { let h = 2166136261; for (const c of String(s)) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return h >>> 0; };
export function features(id, L) {
  const h = hash(id) >>> 3, q = n => Math.floor(h / n), t = L.tone, o = t < 2 ? { face: 5 + h % 2, photo: ['eu', 'sb'][q(2) % 2] } : t < 5 ? { face: h % 3, photo: ['sa', 'sb'][q(3) % 2] } : { face: 3 + h % 2, photo: ['af', 'ag'][q(2) % 2] };
  if (L.face !== undefined && L.face >= 0) o.face = L.face; o.brow = q(6) % 3; o.hair = [',hair0', ',hair1', '', ',hair2', ',hair3', ',hair1,tail0', ',hair5'][L.style] ?? ',hair0'; o.tail = L.style === 5 ? ',tail0' : L.style === 6 ? ',tail1' : ''; o.blue = t < 2 && q(36) % 2 === 0; return o;
}

// ---------------------------------------------------------------- material
const C3 = h => new THREE.Color(h);
const NOISE = `
float hs3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float ns3(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(hs3(i),hs3(i+vec3(1,0,0)),f.x),mix(hs3(i+vec3(0,1,0)),hs3(i+vec3(1,1,0)),f.x),f.y),mix(mix(hs3(i+vec3(0,0,1)),hs3(i+vec3(1,0,1)),f.x),mix(hs3(i+vec3(0,1,1)),hs3(i+vec3(1,1,1)),f.x),f.y),f.z);}`;
const EXS = .03; // metres that a full-scale expression movement stands for
const EXV = `#include <begin_vertex>
if(uEx.x+uEx.y+uEx.z+uEx.w>.001) transformed+=(ex0.xyz*uEx.x+ex1.xyz*uEx.y+ex2.xyz*uEx.z+ex3.xyz*uEx.w)*${EXS.toFixed(3)};`;
const VHEAD = '#include <common>\nattribute vec4 aInfo,ex0,ex1,ex2,ex3,en0,en1; uniform vec4 uEx; flat varying float vPart; varying vec3 vRest; varying float vRestN; varying vec2 vShade;';
// skin, kit and equipment for one player in a single material
export function playerMaterial(tex, look, blank) {
  const m = new THREE.MeshStandardMaterial({ map: tex.skin.sa, normalMap: tex.cloth, side: THREE.DoubleSide, metalness: 0, roughness: 1 });
  const cols = []; for (let i = 0; i < NPART; i++) cols.push(new THREE.Color(1, 1, 1));
  const U = m.userData.U = { uCol: { value: cols }, uK2: { value: C3('#fff') }, uK3: { value: C3('#fff') }, uPat: { value: 0 }, uBeard: { value: .5 }, uBs: { value: 0 }, uHairC: { value: C3('#120c08') }, uDecal: { value: blank }, uRim: { value: 0 }, uEx: { value: new THREE.Vector4() }, uBlue: { value: 0 }, tMask: { value: tex.mask }, tKnit: { value: tex.knit }, tBits: { value: tex.bits } };
  m.onBeforeCompile = s => {
    Object.assign(s.uniforms, U);
    s.vertexShader = s.vertexShader.replace('#include <common>', VHEAD)
      .replace('#include <beginnormal_vertex>', '#include <beginnormal_vertex>\nobjectNormal=normalize(objectNormal+(en0.xyz*uEx.y+en1.xyz*uEx.z)*2.);')
      .replace('#include <begin_vertex>', EXV + `
vPart=aInfo.x; vRest=position; vRestN=normal.z; vShade=aInfo.yz/255.;
if(aInfo.x<.5&&abs(position.x)>.165&&position.y>1.05){ float ta=(abs(position.x)-.185)*.66-(position.y-1.37)*.752; transformed-=normal*.016*smoothstep(.195,.165,ta); } // keep the upper arm inside the sleeve
if(aInfo.x<.5&&abs(position.x)<.165&&position.y>1.2) transformed-=normal*.02*smoothstep(1.445,1.40,position.y); // and the chest inside the shirt`);
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
flat varying float vPart; varying vec3 vRest; varying float vRestN; varying vec2 vShade;
uniform vec3 uCol[${NPART}]; uniform vec3 uK2,uK3,uHairC; uniform float uBeard,uRim,uBlue; uniform int uPat,uBs; uniform sampler2D uDecal,tMask,tKnit,tBits;
float whisk(vec2 u){ if(uBs==0)return 1.; float l=abs(u.y-.498); float m=(1.-smoothstep(.378,.398,u.x))*(1.-smoothstep(.070,.082,l)),g=smoothstep(.392,.402,u.x)*(1.-smoothstep(.052,.066,l+.10*max(0.,.43-u.x))); if(uBs==1)return m; if(uBs==2)return max(max(m,g),(1.-smoothstep(.060,.072,l))*step(.36,u.x)); if(uBs==3)return smoothstep(-.010,.010,u.x-(.437-l*l*2.5)); return max(m,.34); }
${NOISE}
float ed(float d){ float w=fwidth(d)*.75+1e-5; return smoothstep(-w,w,d); }
// shirt designs: sides, yoke, sash, fade, pinstripe, centre band
vec3 kit(vec3 p,vec3 c){
  float ax=abs(p.x),ta=(ax-.185)*.66-(p.y-1.37)*.752,arm=step(.165+max(0.,1.29-p.y)*.5,ax)*step(1.10,p.y),sl=ed(ta+.012+max(0.,1.30-p.y)*.4)*arm;
  if(uPat==1){ float w=mix(.050,.012,smoothstep(.95,1.30,p.y)),d=abs(p.z-.012+(p.y-1.1)*.06)-w,side=(1.-arm*step(-.02,ta))*step(.09,ax)*ed(1.335-p.y); c=mix(c,uK2,side*ed(-d)); c=mix(c,uK3,side*ed(.0028-abs(d))); }
  else if(uPat==2){ float y=p.y+(p.z>0.?ax*.35:0.); c=mix(c,uK2,max(sl,ed(y-1.300))); c=mix(c,uK3,ed(.006-abs(y-1.300))*(1.-sl)); }
  else if(uPat==3){ float d=p.y-1.17-p.x*.75,fr=step(0.,p.z); c=mix(c,uK2,ed(.05-abs(d))*(1.-sl)*fr); c=mix(c,uK3,ed(.008-abs(abs(d)-.062))*(1.-sl)*fr); c=mix(c,uK2,sl); }
  else if(uPat==4){ float g=smoothstep(1.24,.90,p.y+.02*sin(p.x*60.)+.015*sin(p.x*23.+2.)); c=mix(c,uK2,g*(1.-sl)); c=mix(c,uK2,sl*smoothstep(.02,.15,ta)); }
  else if(uPat==5){ float s=ed(.0022-abs(fract(p.x*22.)-.5)/22.); c=mix(c,uK2,s*(1.-sl)*.8); c=mix(c,uK2,sl); }
  else if(uPat==6){ c=mix(c,uK2,(1.-sl)*ed(.05-ax)*step(0.,p.z)); c=mix(c,uK3,(1.-sl)*ed(.004-abs(ax-.058))*step(0.,p.z)); }
  return mix(c,uK3,arm*ed(ta-.150)); }`)
      .replace('#include <map_fragment>', `
int pt=int(vPart+.5); vec3 c=uCol[pt],nm=vec3(.5,.5,1.); float gRough=.8,gSpec=1.,gMet=0.,ao=vShade.x,dist=vViewPosition.z,nDep=1.; vec2 uv0=vMapUv;
if(pt<2){ // skin: a photograph, in this player's tone
  vec3 t=texture2D(map,uv0).rgb/.35; vec4 k=texture2D(tMask,uv0); float bd=clamp(k.b*whisk(uv0)*uBeard*1.15,0.,1.),hd=smoothstep(.1,.9,(1.-k.a)*2.);
  c*=mix(t,vec3(dot(t,vec3(.33))),.1); c*=mix(1.04,.80,smoothstep(.12,.55,dot(uCol[0],vec3(.3,.6,.1)))); float st=ns3(vRest*vec3(900.,260.,420.)),sk=ns3(vRest*vec3(160.,60.,90.)); hd*=clamp(.66+.5*st-.35*(1.-smoothstep(.55,1.,hd)),0.,1.); c=mix(c,uHairC*(.55+.5*sk)*mix(1.,.42,smoothstep(.08,.35,dot(uHairC,vec3(.33))))+uCol[0]*.05,max(bd*.82,hd*.92)); float hairy=max(bd,hd),oil=smoothstep(.035,.0,abs(vRest.x))*smoothstep(1.53,1.58,vRest.y);
  gRough=mix(.50-.07*oil,.80,hairy); gSpec=.9; nm.xy=k.rg; nDep=.62*smoothstep(9.,2.,dist); }
else if(pt==2){ c=pow(texture2D(map,uv0+vec2(uBlue*.24740,0.)).rgb,vec3(.86))*mix(.62,.98,ao); ao=mix(.62,1.,ao); gRough=.07; gSpec=1.5; }
else if(pt==19){ c*=mix(.25,1.,smoothstep(.06,.13,vRest.z)); gRough=.35; } else if(pt==20){ c*=mix(.45,1.1,smoothstep(.10,.125,vRest.z)); ao=mix(.9,1.,ao); gRough=.28; }
else if(pt==5){ c=uHairC*(.7+.6*ns3(vRest*vec3(500.,90.,500.))); gRough=.7; }
else if(pt==6||pt==8){ // knitted shirt with name and number; trousers
  vec3 f=texture2D(normalMap,uv0).rgb,w=texture2D(tKnit,uv0*62.).rgb; float near=smoothstep(5.,1.2,dist),crease=mix(.66,1.10,f.b);
  if(pt==6){ c=kit(vRest,c); float hem=(1.-vShade.y)*.10; bool sleeve=abs(vRest.x)>.20+max(0.,1.27-vRest.y)*.5&&vRest.y<1.44;
    if(sleeve) c=mix(c,uK3,ed(.016-(.10-hem))); else if(vRest.y>1.36) c=mix(c,uK3,ed(.014-(.10-hem)));
    if(abs(.10-hem-((sleeve||vRest.y>1.36)?.017:.022))<.0011) crease*=mix(1.,.72,near);
    bool bk=vRest.z<-.005; vec2 q=vec2((bk?.17-vRest.x:vRest.x+.17)/.34,(vRest.y-1.04)/.34);
    if(abs(vRestN)>.25&&q.x>0.&&q.x<1.&&q.y>0.&&q.y<1.){ vec4 d=texture2D(uDecal,vec2((bk?0.:.5)+q.x*.5,q.y)); c=mix(c,d.rgb,d.a*.96); } }
  else { float t=clamp((.913-vRest.y)/.85,0.,1.); if(uRim>.5&&abs(vRest.x)-mix(.108,.195,t)>.03) c=mix(c,uK2,ed(.012-abs(vRest.z-.012))); c*=mix(vec3(1.),vec3(.86,.82,.70),smoothstep(.30,.03,vRest.y)*.3*ns3(vRest*34.)); }
  c=mix(vec3(dot(c,vec3(.25,.65,.1))),c,.86); c*=crease*mix(1.,.80+.32*w.b,near); nm.xy=.5+(f.rg-.5)*1.15+(w.rg-.5)*.5*near; nDep=1.05; gRough=mix(.72,.80,w.b); gSpec=.56; }
else if(pt==9){ float t=texture2D(tBits,uv0).g/.62; c*=.12+.88*t*t; c=mix(c,uK2,.9*ed(.010-abs(vRest.y-.050-vRest.z*.12))*step(-.06,vRest.z)*step(vRest.z,.09)*step(.3,t)); gRough=.5; }
else if(pt==7||pt==11||pt==12){ c*=.92+.16*ns3(vRest*900.)*smoothstep(6.,2.,dist); gRough=.85; gSpec=.5; }
else if(pt==13){ gRough=.30; } else if(pt==14){ gRough=.38; gMet=.8; }
else if(pt==15||pt==17){ float w=ns3(vRest*38.),f=ns3(vRest*420.); c*=.90+.12*w-.10*smoothstep(.72,.9,f)*smoothstep(8.,2.,dist); gRough=.52+.2*w; }
diffuseColor.rgb=min(c,vec3(.76))*mix(.45,1.,ao);`)
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor=gRough;').replace('#include <metalnessmap_fragment>', 'float metalnessFactor=gMet;')
      .replace('#include <normal_fragment_maps>', 'vec3 mapN=nm*2.-1.; mapN.xy*=nDep; normal=normalize(tbn*mapN);')
      .replace('#include <lights_physical_fragment>', '#include <lights_physical_fragment>\nmaterial.specularColor*=gSpec;')
      .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
{ float nv=clamp(dot(normal,normalize(vViewPosition)),0.,1.);
#if NUM_DIR_LIGHTS > 0
if(pt<2){ float nl=dot(normal,directionalLights[0].direction); reflectedLight.directDiffuse+=diffuseColor.rgb*directionalLights[0].color*vec3(.46,.17,.09)*exp(-pow((nl-.03)/.24,2.))*.07; }
#endif
if(pt==6||pt==8||pt==11) reflectedLight.indirectDiffuse*=1.+pow(1.-nv,3.5)*.6;
reflectedLight.indirectDiffuse*=ao; reflectedLight.indirectSpecular*=ao; reflectedLight.directDiffuse*=mix(1.,ao,.25); if(pt<2) reflectedLight.indirectDiffuse*=1.55; }`);
  };
  m.customProgramCacheKey = () => 'player6';
  // hair, eyebrows and eyelashes: strands cut out of a photograph, in the player's hair colour
  const hm = m.userData.hair = new THREE.MeshStandardMaterial({ map: tex.bits, side: THREE.DoubleSide, roughness: .52, metalness: 0, alphaToCoverage: true });
  hm.onBeforeCompile = s => {
    s.uniforms.uHairC = U.uHairC; s.uniforms.uEx = U.uEx;
    s.vertexShader = s.vertexShader.replace('#include <common>', VHEAD).replace('#include <begin_vertex>', EXV + '\nvPart=aInfo.x; vRest=position; vRestN=normal.z; vShade=aInfo.yz/255.;').replace('#include <beginnormal_vertex>', '#include <beginnormal_vertex>\nif(aInfo.x>4.9&&uv.x>.75&&abs(uv.y-.5)>.25) objectNormal=normalize(position-vec3(0.,1.665,.03));');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nflat varying float vPart; varying vec3 vRest; varying float vRestN; varying vec2 vShade; uniform vec3 uHairC;' + NOISE)
      .replace('#include <map_fragment>', `vec4 t=texture2D(map,vMapUv); float hA=clamp(t.a*mix(1.5,1.15,smoothstep(7.,1.5,vViewPosition.z)),0.,1.); hA=clamp((hA-.38)/max(fwidth(hA),.0001)+.5,0.,1.); bool curl=vMapUv.x>.75&&abs(vMapUv.y-.5)>.25&&vPart>4.9; float cn=0.; if(curl){ cn=mix(ns3(vRest*420.),ns3(vRest*900.+7.),.4); hA=clamp(hA*3.,0.,1.); } if(hA<.06) discard;
float lk=curl?.5+2.2*smoothstep(.25,.8,cn):pow(t.g/.42,1.7); diffuseColor.rgb=mix((uHairC*1.25+.0035)*lk,vec3(.006),step(vPart,4.9))*mix(.35,1.,vShade.x);`)
      .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\nif(curl){ normal=normalize(normal+(vec3(ns3(vRest*380.+3.),ns3(vRest*380.+11.),ns3(vRest*380.+23.))-.5)*1.5); roughnessFactor=.95; }')
      .replace('#include <lights_physical_fragment>', '#include <lights_physical_fragment>\nmaterial.specularColor*=curl?.5:.34;')
      .replace('#include <opaque_fragment>', 'gl_FragColor=vec4(outgoingLight,hA);');
  };
  hm.customProgramCacheKey = () => 'hair6';
  applyLook(m, look); return m;
}
export function applyLook(m, L) {
  const U = m.userData.U, c = U.uCol.value, P = PART, S = C3(L.skin);
  c[P.skin].copy(S); c[P.lips].copy(S).multiply(new THREE.Color(.92, .62, .60)); c[P.eyew].set('#d9d4cc'); U.uBlue.value = L.blue ? 1 : 0; c[P.iris].set(L.iris || '#3a2413'); c[P.pupil].set('#050505'); c[P.hair].set(L.hair);
  c[P.gum].set('#3a0f0e'); c[P.teeth].set('#d8d2c4');
  c[P.shirt].set(L.shirt); c[P.shtrim].set(L.k3 || L.k2); c[P.trouser].set(L.trouser); c[P.shoe].set(L.shoe || '#f2f2f2'); c[P.sole].set(L.sole || '#e8e8e8'); c[P.cap].set(L.cap); c[P.captrim].set(L.cap).multiplyScalar(.78); c[P.helmet].set(L.cap); c[P.grille].set('#c9ced6');
  c[P.pad].set(L.pad || '#f3f3f0'); c[P.padtrim].set(L.padTrim || '#dcdcd8'); c[P.glove].set(L.glove || '#f5f5f2'); c[P.glovetrim].set(L.gloveTrim || L.k2);
  U.uK2.value.set(L.k2); U.uK3.value.set(L.k3 || L.k2); U.uPat.value = L.pat || 0; U.uBeard.value = L.beard ?? .4; U.uBs.value = L.bs || 0; U.uHairC.value.set(L.hair); U.uRim.value = L.stripe ? 1 : 0;
}

// ---------------------------------------------------------------- name + number decal (one small canvas per shirt)
export function decalTexture(name, num, team, col, stroke, edge = stroke) {
  const c = document.createElement('canvas'); c.width = 512; c.height = 256; const g = c.getContext('2d');
  g.clearRect(0, 0, 512, 256); g.textAlign = 'center'; g.fillStyle = col; g.strokeStyle = stroke; g.lineJoin = 'round';
  const nm = String(name).toUpperCase(); let fs = 38; g.font = `800 ${fs}px "Barlow Condensed","Arial Narrow",sans-serif`; while (g.measureText(nm).width > 210 && fs > 15) { fs -= 2; g.font = `800 ${fs}px "Barlow Condensed","Arial Narrow",sans-serif`; }
  g.fillText(nm, 128, 58); g.font = '800 142px "Barlow Condensed","Arial Narrow",sans-serif'; g.lineWidth = 7; g.strokeText(num, 128, 180); g.fillText(num, 128, 180);
  g.font = '800 62px "Barlow Condensed","Arial Narrow",sans-serif'; let ts = 62; while (g.measureText(team.toUpperCase()).width > 205) { ts -= 2; g.font = `800 ${ts}px "Barlow Condensed","Arial Narrow",sans-serif`; }
  g.lineWidth = 9; g.strokeStyle = edge; g.strokeText(team.toUpperCase(), 384, 146); g.fillText(team.toUpperCase(), 384, 146);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t;
}

// ---------------------------------------------------------------- bat mesh
let batGeo = null;
export function batGeometry() {
  if (batGeo) return batGeo;
  // built along -Y: handle top at y=0, toe at y=-0.86; face looks along +Z
  const pos = [], idx = [], col = []; const ringN = 14;
  const ring = (y, f, c) => { const b = pos.length / 3; for (let i = 0; i < ringN; i++) { const [x, z] = f(i / ringN * Math.PI * 2); pos.push(x, y, z); col.push(...c); } return b; };
  const link = (a, b) => { for (let i = 0; i < ringN; i++) { const j = (i + 1) % ringN; idx.push(a + i, b + i, b + j, a + i, b + j, a + j); } };
  const grip = [.07, .10, .35], wood = [.80, .62, .40], dark = [.62, .45, .26];
  const circ = r => t => [Math.cos(t) * r, Math.sin(t) * r];
  let p = ring(.002, circ(.012), grip), q; const add = (y, f, c) => { q = ring(y, f, c); link(p, q); p = q; };
  add(0, circ(.0185), grip); for (let i = 1; i <= 9; i++) add(-i * .0305, circ(.0165 + (i % 2) * .0011), grip); add(-.276, circ(.0165), grip); add(-.277, circ(.0155), wood);
  const blade = (w, th, sp) => t => { const x = Math.cos(t), z = Math.sin(t); const px = Math.sign(x) * Math.pow(Math.abs(x), .42) * w; const u = px / w; return z >= 0 ? [px, .010 + .004 * (1 - u * u)] : [px, -(th * .55 + sp * Math.pow(Math.max(0, 1 - Math.abs(u)), 1.1)) * Math.pow(Math.abs(z), .35)]; };
  for (const [y, w, th, sp, c] of [[-.295, .020, .02, .010, wood], [-.325, .042, .022, .012, wood], [-.355, .0525, .024, .016, wood], [-.45, .054, .032, .022, wood], [-.62, .054, .038, .030, wood], [-.74, .054, .036, .026, wood], [-.83, .053, .024, .012, wood], [-.855, .046, .016, .004, dark], [-.862, .03, .008, .001, dark]]) add(y, blade(w, th, sp), c);
  const cc = pos.length / 3; pos.push(0, -.863, 0); col.push(...dark); for (let i = 0; i < ringN; i++) idx.push(p + i, cc, p + (i + 1) % ringN);
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); g.setIndex(idx); g.computeVertexNormals();
  // orient consistently
  const n = g.attributes.normal; let s = 0; for (let i = 0; i < ringN; i++) s += n.getZ(ringN * 14 + i) * g.attributes.position.getZ(ringN * 14 + i); if (s < 0) { const a = g.index.array; for (let i = 0; i < a.length; i += 3) { const t = a[i]; a[i] = a[i + 1]; a[i + 1] = t; } g.computeVertexNormals(); }
  return batGeo = g;
}
function batStickers(c1, c2) { // simple fictional brand graphic on the blade
  const c = document.createElement('canvas'); c.width = 64; c.height = 256; const g = c.getContext('2d'); g.fillStyle = c1; g.fillRect(8, 20, 48, 92); g.fillStyle = c2; g.beginPath(); g.moveTo(8, 60); g.lineTo(56, 28); g.lineTo(56, 52); g.lineTo(8, 84); g.fill(); g.save(); g.translate(40, 200); g.rotate(-Math.PI / 2); g.fillStyle = c1; g.font = '800 30px "Barlow Condensed",sans-serif'; g.fillText('VAJRA', -40, 4); g.restore();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}
let batMat = null, stickMat = {};
export function makeBat(c1 = '#c0392b', c2 = '#f4d03f') {
  batMat ||= new THREE.MeshStandardMaterial({ vertexColors: true, roughness: .55, side: THREE.DoubleSide });
  const g = new THREE.Group(), b = new THREE.Mesh(batGeometry(), batMat); b.castShadow = true; g.add(b);
  const k = c1 + c2; stickMat[k] ||= new THREE.MeshStandardMaterial({ map: batStickers(c1, c2), transparent: true, roughness: .4, polygonOffset: true, polygonOffsetFactor: -2 });
  const s = new THREE.Mesh(new THREE.PlaneGeometry(.098, .40), stickMat[k]); s.position.set(0, -.60, .0152); g.add(s);
  return g;
}

// ---------------------------------------------------------------- skeleton instance
const _s = new THREE.Vector3(), _u = new THREE.Vector3(), _w = new THREE.Vector3(), soft = (d, L, s) => d > L - s ? L - s * Math.exp(-(d - L + s) / s) : d; // a limb comes to full stretch gently: without this the last centimetre snaps the knee or elbow straight
export class Rig {
  static G = [1, .9, .2, 4, .5, .16]; // batting grip: how far a hand turns round the handle and slants along it to keep the wrist straight, elbow step in radians, how much a bent wrist and a moved elbow each count, and how far the shoulder goes with a hand at full stretch
  constructor(model, geo, mat) {
    this.m = model; const bs = this.bones = model.bones.map(b => { const o = new THREE.Bone(); o.name = b.name; o.position.copy(b.off); return o; });
    model.bones.forEach((b, i) => { if (b.parent >= 0) bs[b.parent].add(bs[i]); });
    this.group = new THREE.Group(); this.mesh = new THREE.SkinnedMesh(geo, [mat, mat.userData.hair]); this.mesh.add(bs[0]);
    const inv = model.bones.map(b => new THREE.Matrix4().makeTranslation(-b.head.x, -b.head.y, -b.head.z));
    this.skel = new THREE.Skeleton(bs, inv); this.mesh.bind(this.skel, new THREE.Matrix4()); this.mesh.castShadow = true; this.mesh.receiveShadow = true; this.mesh.frustumCulled = false; this.group.add(this.mesh);
    this.R = bs.map(() => new THREE.Quaternion()); this.X = bs.map(() => new THREE.Vector3()); // posed world rotation and head position in character space
    this.batP = new THREE.Vector3(); this.batQ = new THREE.Quaternion(); this.bat = null; this.mirror = false;
    this.palmL = new THREE.Vector3(); this.palmR = new THREE.Vector3(); this.holdL = new THREE.Vector3(); this.holdR = new THREE.Vector3(); // middle of the palm, and of a ball held in it
    this.lq = bs.map(() => new THREE.Quaternion()); this.miss = new THREE.Vector3();
  }
  // A hand goes round the handle with its forearm, so the wrist stays straight. Where the forearm runs along the handle the way round means little, so the hand keeps the turn it had.
  _roll(j, a, flat) { const k = this.rolls ||= {}, dt = this.dt; if (!(dt > 0) || k[j] === undefined) return k[j] = a; let d = a - k[j]; d -= Math.PI * 2 * Math.round(d / (Math.PI * 2)); const most = dt * 14 * Math.min(1, flat * 1.5); return k[j] += Math.max(-most, Math.min(most, d)); }
  attachBat(b) { this.bat = b; this.group.add(b); }
  // Swings a batting elbow round the line from shoulder to wrist until the forearm runs into the hand, keeping near the pose's own elbow (n).
  // All positions are weighed together rather than picking the best one, so the elbow never jumps from one frame to the next.
  _elbow(l, c, n, ca, sa, d, w, left) {
    const yb = _f.set(0, 1, 0).applyQuaternion(this.batQ), xb = _g.set(1, 0, 0).applyQuaternion(this.batQ), zb = _h.set(0, 0, 1).applyQuaternion(this.batQ), m = _p.crossVectors(c, n); let sum = 0, mean = 0;
    for (let i = -6; i <= 6; i++) {
      const th = i * Rig.G[2], F = _b.copy(c).multiplyScalar(d - ca * l.la).addScaledVector(n, -sa * l.la * Math.cos(th)).addScaledVector(m, -sa * l.la * Math.sin(th)).normalize();
      const x = F.dot(xb), y = F.dot(yb), z = F.dot(zb), flat = Math.hypot(x, z), de = Math.atan2(z, -x), turn = de, sl = -.22 + Rig.G[1] * Math.max(-1, Math.min(1, y + .22)); // as in grip
      const bend = Math.acos(Math.max(-1, Math.min(1, (flat * Math.cos(de - turn) + y * sl) / Math.hypot(1, sl)))), k = Math.exp(-(bend * bend * Rig.G[3] + th * th * Rig.G[4])); sum += k; mean += k * th;
    }
    mean *= w / sum; n.multiplyScalar(Math.cos(mean)).addScaledVector(m, Math.sin(mean));
  }
  _arms(P, gl, gr) {
    const { L, bi } = this.m, R = this.R, X = this.X, q0 = Rig.q0, q1 = Rig.q1, q2 = Rig.q2, q3 = Rig.q3; let most = 1e-5;
    for (const s of ['l', 'r']) {
      const l = L[s], left = s === 'l', o = left ? 12 : 15, po = left ? 18 : 21, w = left ? gl : gr, hs = P[left ? 47 : 48], ci = this._child('clav_' + s, 'spine3');
      const chest = R[bi.spine3];
      // free-hand target, optionally in chest space (relative to shoulder)
      _a.set(P[o], P[o + 1], P[o + 2]); _e.set(P[po], P[po + 1], P[po + 2]);
      if (hs > 0) { _b.copy(_a).applyQuaternion(chest).add(X[ci]); _a.lerp(_b, hs); _b.copy(_e).applyQuaternion(chest); _e.lerp(_b, hs); }
      // grip target: top hand near the top of the handle, bottom hand below it
      const top = left ? 1 : 0, along = top ? .055 : .165; let hq = null;
      // palm wraps the handle: finger axis runs across it, knuckles face away from the palm. The second pass turns the hand
      // round the handle and slants the fingers along it, so that the wrist follows the forearm instead of folding back.
      const grip = (roll, slant) => {
        const yb = _y.set(0, 1, 0).applyQuaternion(this.batQ), zb = _z.set(0, 0, 1).applyQuaternion(this.batQ), xb = _x.set(1, 0, 0).applyQuaternion(this.batQ);
        const dors = _p.copy(zb).multiplyScalar(left ? 1 : -1).applyAxisAngle(yb, roll); // the top hand's knuckles face down the pitch, the bottom hand's face back; fingers point away from the body
        const fdir = _c.crossVectors(yb, dors).multiplyScalar(left ? -1 : 1).addScaledVector(yb, slant).normalize();
        q2.copy(basisQ(q3, fdir, dors)).multiply(l.qH); hq = q2;
        _a.copy(_f).lerp(_b.copy(this.batP).addScaledVector(_y.set(0, 1, 0).applyQuaternion(this.batQ), -along).sub(_n.copy(l.palm).applyQuaternion(q2)), w); // wrist so the palm sits on the handle
      };
      // On the bat the hand first counts as part of the forearm: shoulder, elbow and handle make the arm, which gives a straight wrist.
      // Then the hand is laid on the handle facing that way, and the arm is solved again to the wrist.
      _f.copy(_a); const off = w > 0 ? l.palmLen * w : 0, cup = P[57] * (1 - w), sg = left ? 1 : -1; let fi, cq = null; if (cup > 0) { const D = _b.subVectors(_a, X[ci]).normalize(), k = cup * Math.min(1, Math.max(0, (.95 - Math.abs(D.x)) / .25)); _e.normalize().lerp(_b.set(sg * .42, -1, -.2), k); }
      for (let pass = w > 0 || cup > 0 ? 0 : 1; pass < 2; pass++) { const lb = pass ? l.lb : l.lb + off;
      if (w <= 0) { if (pass && cup > 0) { const F = _g.copy(l.df).applyQuaternion(R[fi]); cq = this._cup(l, sg, F, _a.y - X[ci].y); _b.copy(l.hold).applyQuaternion(cq); if (Math.abs(F.x) < .8) _b.x += sg * .02; _a.addScaledVector(_n.subVectors(_f, X[ci]).normalize(), .075 * cup).addScaledVector(_b, -cup); } }
      else if (!pass) _a.copy(_f).lerp(_b.copy(this.batP).addScaledVector(_y.set(0, 1, 0).applyQuaternion(this.batQ), -along), w); else {
        grip(0, -.22); const F = _g.copy(l.df).applyQuaternion(R[fi]), yb = _y.set(0, 1, 0).applyQuaternion(this.batQ), up = F.dot(yb), H = _h.copy(l.fd).applyQuaternion(q2); F.addScaledVector(yb, -up); H.addScaledVector(yb, -H.dot(yb)).normalize();
        const flat = F.length(), roll = Math.atan2(_n.crossVectors(H, F).dot(yb), H.dot(F)); // what is left of the forearm's direction across the handle
        _v.copy(X[fi]); grip(this._roll(left ? 0 : 1, roll, flat), -.22 + Rig.G[1] * Math.max(-1, Math.min(1, up + .22)));
      }
      // shoulder: clavicle lifts and swings towards the target, and goes with it at full stretch
      _b.copy(l.clav).applyQuaternion(chest).add(X[ci]); _c.subVectors(_a, _b); const dist = _c.length(); _c.normalize(); _n.copy(l.clav).applyQuaternion(chest).normalize();
      const reach = Math.min(1, dist / (l.la + lb)); const k = .16 + .16 * Math.max(0, _c.y) * reach + Rig.G[5] * Math.max(0, Math.min(1, (dist / (l.la + lb) - .84) / .26));
      q3.setFromUnitVectors(_n, _y.copy(_n).lerp(_c, k * reach).normalize()); R[ci].copy(chest).premultiply(q3);
      const ui = this._child('uarm_' + s, 'clav_' + s), S = X[ui]; _c.subVectors(_a, S); let d = soft(_c.length(), (l.la + lb) * .999, w > .5 ? .008 : .03); if (d < .12) d = .12; _c.normalize();
      const ca = Math.min(1, (l.la * l.la + d * d - lb * lb) / (2 * l.la * d)), sa = Math.sqrt(Math.max(0, 1 - ca * ca)); if (w > 0 && pass) _e.subVectors(_v, S).normalize(); _n.copy(_e).addScaledVector(_c, -_e.dot(_c)); if (_n.lengthSq() < 1e-6) _n.set(0, -1, 0).addScaledVector(_c, _c.y); const sure = Math.min(1, _n.length() / (_e.length() || 1)); _n.normalize();
      if (!pass && w > 0) this._elbow(l, _c, _n, ca, sa, d, w, left); if (pass) this._swing(left ? 0 : 1, _c, _n, sure);
      const dirU = _d.copy(_c).multiplyScalar(ca).addScaledVector(_n, sa); const dirF = _b.copy(_c).multiplyScalar(d).addScaledVector(dirU, -l.la).normalize();
      _p.crossVectors(_c, _n).negate(); // bend normal
      R[ui].copy(basisQ(q3, dirU, _y.crossVectors(_p, dirU).clone())).multiply(l.qU);
      fi = this._child('farm_' + s, 'uarm_' + s); R[fi].copy(basisQ(q3, dirF, _y.crossVectors(_p, dirF).clone())).multiply(l.qF);
      }
      const hi = this._child('hand_' + s, 'farm_' + s); if (w > .6) { _n.subVectors(X[hi], _a); const e = _n.lengthSq(); if (e > most) { most = e; this.miss.copy(_n); } }
      // free hand orientation: forearm plus wrist flex / twist
      const wo = left ? 51 : 53; q0.copy(R[fi]).multiply(l.wr); if (P[wo] || P[wo + 1]) { q1.setFromAxisAngle(l.wc, P[wo] * (left ? 1 : -1)); q0.multiply(q1); q1.setFromAxisAngle(l.df, P[wo + 1]); q0.multiply(q1); }
      if (cq) q0.slerp(cq, cup); if (hq) q0.slerp(hq, w); if (hq || cq) { // share the wrist twist with the forearm so it does not candy-wrap
        q1.copy(R[fi]).invert().multiply(q0); const pr = q1.x * l.df.x + q1.y * l.df.y + q1.z * l.df.z; const tw = 2 * Math.atan2(pr, q1.w); const t2 = tw > Math.PI ? tw - 2 * Math.PI : tw < -Math.PI ? tw + 2 * Math.PI : tw; q3.setFromAxisAngle(l.df, t2 * .6); R[fi].multiply(q3); }
      R[hi].copy(q0);
      this._fingers(left ? 0 : 1, l, P[left ? 45 : 46], w, P[left ? 55 : 56]);
      (left ? this.palmL : this.palmR).copy(l.palm).applyQuaternion(R[hi]).add(X[hi]); (left ? this.holdL : this.holdR).copy(l.hold).applyQuaternion(R[hi]).add(X[hi]);
    }
  }
  // Hands ready for a catch or a pick-up, little fingers together and palms towards the ball: facing forward for a low one, up for one that drops in
  // at the chest or the eyes. Above the head the hands turn over, thumbs together and palms forward. The fingers go on from the forearm as far as
  // that allows. F: the forearm's direction, h: how far the hand is above the shoulder. Returns the turn of the hand.
  _cup(l, sg, F, h) {
    const T = Rig.CUP; let i = 0; while (i < T.length - 2 && h > T[i + 1][0]) i++; const u = Math.max(0, Math.min(1, (h - T[i][0]) / (T[i + 1][0] - T[i][0]))), el = Math.atan2(F.y, Math.hypot(F.z, F.x * .5) * (F.z < 0 ? -1 : 1)), an = Math.max(el + .95, Math.min(el + 2.1, T[i][1] + (T[i + 1][1] - T[i][1]) * u)), v = Math.max(0, Math.min(1, (h - .34) / .18)), o = v * v * (3 - 2 * v);
    const N = _h.set(-sg * (.24 * (1 - o) + 3 * o * (1 - o) + .12 * o), Math.sin(an) * (1 - o) + .25 * o, Math.cos(an) * (1 - o) + .97 * o).normalize();
    const f = _u2.copy(F); f.x -= Math.max(-.6, Math.min(.6, f.x)) * .75; f.normalize(); _w2.copy(f).addScaledVector(N, -f.dot(N)).normalize(); f.lerp(_w2, .7).normalize(); return this.cqs[sg > 0 ? 0 : 1].copy(basisQ(Rig.q3, f, _w2.copy(N).negate())).multiply(l.qH);
  }
  static CUP = [[-1, .1], [-.6, .55], [-.25, .9], [0, 1.25], [.2, 1.7]]; // which way the palms face (radians above straight ahead) at each height
  cqs = [new THREE.Quaternion(), new THREE.Quaternion()];
  _child(name, par, q) { const i = this.m.bi[name], p = this.m.bi[par]; this.X[i].copy(this.m.off[i]).applyQuaternion(this.R[p]).add(this.X[p]); if (q) this.R[i].copy(q); return i; }
  // An elbow or knee can sit anywhere on a circle round the line from its root to the hand or foot. As that line swings past the side the
  // elbow points to, the best place on the circle can jump to the far side: a real arm turns there, it does not jump. c: the line, n: the wish
  _swing(j, c, n, sure) {
    const k = this.pole ||= {}, o = k[j], dt = this.dt; if (!o) { k[j] = n.clone(); return; } if (!(dt > 0)) { o.copy(n); return; }
    o.addScaledVector(c, -o.dot(c)); if (o.lengthSq() < 1e-4) { o.copy(n); return; } o.normalize(); const a = Math.atan2(_s.crossVectors(o, n).dot(c), o.dot(n)), most = dt * (4 + 12 * sure), st = Math.max(-most, Math.min(most, a * (1 - Math.exp(-dt * (6 + 40 * sure))))); o.applyAxisAngle(c, st).normalize(); n.copy(o);
  }
  flip() { this.mirror = this.was = !this.mirror; const k = this.pole; this.rolls = null; if (k) { [k[0], k[1]] = [k[1], k[0]]; [k[2], k[3]] = [k[3], k[2]]; for (const v of Object.values(k)) if (v) v.x *= -1; } } // drawn the other way round, limbs staying where they are
  _trunk(P) { const { bi } = this.m, R = this.R, q0 = Rig.q0; this.X[bi.pelvis].set(P[0], P[1], P[2]); R[bi.pelvis].setFromEuler(eul.set(P[4], P[3], P[5], 'YXZ')); q0.setFromEuler(eul.set(P[7] / 3, P[6] / 3, P[8] / 3, 'YXZ')); let prev = 'pelvis'; for (const n of ['spine1', 'spine2', 'spine3']) { const i = this._child(n, prev); R[i].copy(R[bi[prev]]).multiply(q0); prev = n; } }
  // rewrites where a hand is (i: 12 left, 15 right) from the room to the chest or back, without moving it
  space(P, i, to) { this._trunk(P); const left = i === 12, hs = left ? 47 : 48, w = P[hs], ci = this._child(left ? 'clav_l' : 'clav_r', 'spine3'), R = this.R[this.m.bi.spine3], X = this.X[ci];
    for (const [o, at] of [[i, 1], [i + 6, 0]]) { _a.set(P[o], P[o + 1], P[o + 2]); _b.copy(_a).applyQuaternion(R); if (at) _b.add(X); _a.lerp(_b, w); if (to > .5) { if (at) _a.sub(X); _a.applyQuaternion(Rig.q3.copy(R).invert()); } P[o] = _a.x; P[o + 1] = _a.y; P[o + 2] = _a.z; } P[hs] = to > .5 ? 1 : 0; }
  solve(P, dt = 0) {
    const { bi, L } = this.m, R = this.R, X = this.X, q0 = Rig.q0, q1 = Rig.q1, q2 = Rig.q2, q3 = Rig.q3; this.dt = this.mirror === this.was ? dt : 0; this.was = this.mirror;
    this._trunk(P);
    q1.setFromEuler(eul.set(P[10], P[9], P[11], 'YXZ')); // head is absolute in character space
    q2.copy(R[bi.spine3]).invert().multiply(q1); eul.setFromQuaternion(q2, 'YXZ'); const lm = (v, a) => a * Math.tanh(v / a); eul.set(lm(eul.x, .62), lm(eul.y, 1.15), lm(eul.z, .16), 'YXZ'); q1.setFromEuler(eul); q1.premultiply(R[bi.spine3]); eul.setFromQuaternion(q1, 'YXZ'); eul.z *= .35; q1.setFromEuler(eul);
    let i = this._child('neck', 'spine3'); R[i].copy(R[bi.spine3]).slerp(q1, .45); i = this._child('head', 'neck'); R[i].copy(q1);
    // bat frame
    const gl = P[43], gr = P[44]; _d.set(P[37], P[38], P[39]).normalize(); _n.set(P[40], P[41], P[42]); // d: handle->toe, n: face normal
    _x.crossVectors(_d, _n); if (_x.lengthSq() < 1e-6) _x.set(1, 0, 0); _x.normalize(); _z.crossVectors(_x, _d).normalize(); // x = -y×z with y=-d
    _y.copy(_d).negate(); _x.crossVectors(_y, _z); this.batQ.setFromRotationMatrix(mA.makeBasis(_x, _y, _z)); this.batP.set(P[34], P[35], P[36]);
    // arms. If a hand cannot quite reach the handle the bat gives way to it, and the arms are done once more.
    this.miss.set(0, 0, 0); const pl = this.pole?.[0], pr = this.pole?.[1]; const K = this.rolls, k0 = K?.[0], k1 = K?.[1]; if (pl && pr) { _u.copy(pl); _w.copy(pr); } this._arms(P, gl, gr); for (let k = 0; k < 3 && this.miss.lengthSq() > 2e-5; k++) { if (pl && pr) { pl.copy(_u); pr.copy(_w); } if (K) { K[0] = k0; K[1] = k1; } this.batP.add(this.miss); this.miss.set(0, 0, 0); this._arms(P, gl, gr); }
    // legs
    for (const s of ['l', 'r']) {
      const l = L[s], left = s === 'l', o = left ? 24 : 27, ro = left ? 30 : 32, yaw = P[ro], pit = P[ro + 1];
      q1.setFromEuler(eul.set(pit, yaw, 0, 'YXZ')); _a.copy(l.ankle).sub(l.ball).applyQuaternion(q1); _a.x += P[o]; _a.y += P[o + 1]; _a.z += P[o + 2];
      const ti = this._child('thigh_' + s, 'pelvis'), S = X[ti]; _c.subVectors(_a, S); let d = soft(_c.length(), (l.lt + l.lc) * .9992, .016); if (d < .2) d = .2; _c.normalize();
      const kx = P[left ? 49 : 50]; const ky = yaw * .7 + P[3] * .3 + kx; _n.set(Math.sin(ky), 0, Math.cos(ky)); const lie = Math.max(0, Math.min(1, (.85 - Math.abs(_c.y)) / .3)); _n.y += .6 * lie * lie * (3 - 2 * lie); _n.addScaledVector(_c, -_n.dot(_c)); { const sure = Math.min(1, _n.length()); _n.normalize(); this._swing(left ? 2 : 3, _c, _n, sure); }
      const ca = (l.lt * l.lt + d * d - l.lc * l.lc) / (2 * l.lt * d), sa = Math.sqrt(Math.max(0, 1 - ca * ca)); const dirT = _d.copy(_c).multiplyScalar(ca).addScaledVector(_n, sa), dirC = _b.copy(_c).multiplyScalar(d).addScaledVector(dirT, -l.lt).normalize();
      _p.crossVectors(_c, _n);
      R[ti].copy(basisQ(q3, dirT, _y.crossVectors(_p, dirT).clone())).multiply(l.qT); const ci = this._child('calf_' + s, 'thigh_' + s); R[ci].copy(basisQ(q3, dirC, _y.crossVectors(_p, dirC).clone())).multiply(l.qC);
      const fi = this._child('foot_' + s, 'calf_' + s); R[fi].copy(q1); const bi2 = this._child('toe_' + s, 'foot_' + s); q2.setFromEuler(eul.set(pit > 0 && P[o + 1] < .06 ? pit * .25 : pit, yaw, 0, 'YXZ')); R[bi2].copy(q2);
    }
    this._write();
  }
  _fingers(h, l, c, w, pt) { // turns of the finger bones inside the hand. They depend on the shape only, so they are kept until it changes
    c = Math.min(1, Math.max(0, c)); const k = this.hk ||= [[-1, 0, 0], [-1, 0, 0]], o = k[h]; if (Math.abs(o[0] - c) + Math.abs(o[1] - w) + Math.abs(o[2] - pt) < .002) return; o[0] = c; o[1] = w; o[2] = pt;
    const a = c < .35 ? 'open' : c < .8 ? 'loose' : 'ball', b = c < .35 ? 'loose' : c < .8 ? 'ball' : 'fist', u = c < .35 ? c / .35 : c < .8 ? (c - .35) / .45 : (c - .8) / .2, t = u * u * (3 - 2 * u), A = HAND[a], B = HAND[b], mix = (x, y, z, v) => { const m = x + (y - x) * t, n = m + (z - m) * w; return n + (v - n) * pt; }, lq = this.lq, q0 = Rig.q0, q1 = Rig.q1, q2 = Rig.q2;
    const cl = mix(A.close, B.close, HAND.bat.close, HAND.point.close);
    l.fingers.forEach((f, i) => { for (let j = 0; j < 3; j++) lq[f.b[j]].setFromAxisAngle(f.ax, mix(A.bend[i][j], B.bend[i][j], HAND.bat.bend[i][j], HAND.point.bend[i][j])); lq[f.b[0]].premultiply(q0.setFromAxisAngle(l.dnn, -f.sp * cl)); });
    q0.identity(); for (let j = 0; j < 3; j++) { q1.copy(l.aim[a][j]).slerp(l.aim[b][j], t); if (w) q1.slerp(l.aim.bat[j], w); if (pt) q1.slerp(l.aim.point[j], pt); lq[l.thumb[j]].copy(q0.invert()).multiply(q1); q0.copy(q1); }
  }
  _write() {
    const bs = this.m.bones, R = this.R, lq = this.lq;
    for (let i = 0; i < bs.length; i++) { if (this.m.fin[i]) continue; const p = bs[i].parent; if (p < 0) lq[i].copy(R[i]); else lq[i].copy(R[p]).invert().multiply(R[i]); }
    const pel = this.X[0];
    if (this.mirror) {
      for (let i = 0; i < bs.length; i++) { const j = this._mi(i), q = lq[j]; this.bones[i].quaternion.set(q.x, -q.y, -q.z, q.w); }
      this.bones[0].position.set(-pel.x, pel.y, pel.z); const t = _a.copy(this.palmL); this.palmL.set(-this.palmR.x, this.palmR.y, this.palmR.z); this.palmR.set(-t.x, t.y, t.z); t.copy(this.holdL); this.holdL.set(-this.holdR.x, this.holdR.y, this.holdR.z); this.holdR.set(-t.x, t.y, t.z); this.batP.x *= -1; const b = this.batQ; b.set(b.x, -b.y, -b.z, b.w);
    } else { for (let i = 0; i < bs.length; i++) this.bones[i].quaternion.copy(lq[i]); this.bones[0].position.copy(pel); }
    if (this.bat) { this.bat.position.copy(this.batP); this.bat.quaternion.copy(this.batQ); }
  }
  _mi(i) { if (!this.m.mir) this.m.mir = this.m.bones.map(b => { const n = b.name; return n.endsWith('_l') ? this.m.bi[n.slice(0, -1) + 'r'] : n.endsWith('_r') ? this.m.bi[n.slice(0, -1) + 'l'] : this.m.bi[n]; }); return this.m.mir[i]; }
}
Rig.q0 = new THREE.Quaternion(); Rig.q1 = new THREE.Quaternion(); Rig.q2 = new THREE.Quaternion(); Rig.q3 = new THREE.Quaternion();

// module lists for each role
export const KIT = {
  fielder: 'head,mouth,teeth,neck,arms,hands,eyes,shirt,trousers,shoes',
  batter: 'head,mouth,teeth,neck,arms,eyes,shirt,trousers,shoes,helmet,padsBat,glovesBat',
  keeper: 'head,mouth,teeth,neck,arms,eyes,shirt,trousers,shoes,padsKeep,glovesKeep',
  far: 'lo_head,lo_neck,lo_arms,lo_hands,lo_shirt,lo_trousers,lo_shoes'
};
