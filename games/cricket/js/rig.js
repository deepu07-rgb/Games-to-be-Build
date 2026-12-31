// Player model: loads the GLB built in Blender, assembles kit variants, and solves poses with IK.
// Every bone's rest rotation is identity, so a bone's world rotation maps rest space straight to posed space.
import * as THREE from 'three';

export const PART = { skin: 0, lips: 1, eyew: 2, iris: 3, pupil: 4, hair: 5, shirt: 6, shtrim: 7, trouser: 8, shoe: 9, sole: 10, cap: 11, captrim: 12, helmet: 13, grille: 14, pad: 15, padtrim: 16, glove: 17, glovetrim: 18 };
const NPART = 19;

// ---------------------------------------------------------------- pose channels
export const CH = { hip: [0, 3], hipR: [3, 3], sp: [6, 3], hd: [9, 3], lh: [12, 3], rh: [15, 3], le: [18, 3], re: [21, 3], lf: [24, 3], rf: [27, 3], lfr: [30, 2], rfr: [32, 2], bat: [34, 3], bd: [37, 3], bf: [40, 3], gl: [43, 1], gr: [44, 1], lc: [45, 1], rc: [46, 1], hsl: [47, 1], hsr: [48, 1], kn: [49, 2], lw: [51, 2], rw: [53, 2] };
export const NCH = 55;
export const REST = new Float32Array(NCH);
export function setPose(P, o) { for (const k in o) { const c = CH[k]; const v = o[k]; if (!c) throw new Error('bad channel ' + k); if (c[1] === 1) P[c[0]] = v; else for (let i = 0; i < c[1]; i++) if (v[i] !== undefined && v[i] !== null) P[c[0] + i] = v[i]; } return P; }
setPose(REST, { hip: [0, .912, 0], hipR: [0, 0, 0], sp: [0, .02, 0], hd: [0, 0, 0], lh: [.27, .80, .06], rh: [-.27, .80, .06], le: [.5, -.1, -1], re: [-.5, -.1, -1], lf: [.11, 0, .08], rf: [-.11, 0, .08], lfr: [.12, 0], rfr: [-.12, 0], bat: [-.2, .8, .2], bd: [0, -1, 0], bf: [0, 0, 1], gl: 0, gr: 0, lc: .35, rc: .35, hsl: 0, hsr: 0, kn: [0, 0], lw: [0, 0], rw: [0, 0] });
export const pose = o => setPose(REST.slice(), o);

// ---------------------------------------------------------------- tiny vector maths on plain arrays (no allocation in the hot path)
const V = () => new THREE.Vector3();
const _x = V(), _y = V(), _z = V(), _a = V(), _b = V(), _c = V(), _d = V(), _e = V(), _n = V(), _p = V();
const mA = new THREE.Matrix4(), mB = new THREE.Matrix4();
const eul = new THREE.Euler(0, 0, 0, 'YXZ');
function basisQ(out, prim, sec) { // orthonormal basis with x=prim, z=prim×sec
  _x.copy(prim).normalize(); _z.crossVectors(_x, sec); if (_z.lengthSq() < 1e-8) _z.set(_x.y, -_x.x, .01).cross(_x); _z.normalize(); _y.crossVectors(_z, _x);
  return out.setFromRotationMatrix(mA.makeBasis(_x, _y, _z));
}

export class PlayerModel {
  static async load(base) {
    const m = new PlayerModel();
    const buf = Uint8Array.from(atob((await (await fetch(base + 'player.json')).json()).glb), c => c.charCodeAt(0)).buffer;
    const dv = new DataView(buf), jl = dv.getUint32(12, true);
    const js = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, jl)));
    const bin = 20 + jl + 8;
    const acc = i => { const a = js.accessors[i], v = js.bufferViews[a.bufferView], n = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }[a.type], C = { 5126: Float32Array, 5121: Uint8Array, 5123: Uint16Array }[a.componentType]; return new C(buf.slice(bin + v.byteOffset, bin + v.byteOffset + v.byteLength), 0, a.count * n); };
    m.mods = {};
    for (const me of js.meshes) {
      const p = me.primitives[0], A = p.attributes;
      m.mods[me.name] = { P: acc(A.POSITION), N: acc(A.NORMAL), U: acc(A.TEXCOORD_0), J: acc(A.JOINTS_0), W: acc(A.WEIGHTS_0), Q: acc(A._PART), I: acc(p.indices), D: p.targets.map(t => acc(t.POSITION)) };
    }
    const nb = js.skins[0].joints.length;
    m.bones = []; const par = {};
    js.nodes.slice(0, nb).forEach((n, i) => (n.children || []).forEach(c => par[c] = i));
    for (let i = 0; i < nb; i++) m.bones.push({ name: js.nodes[i].name, parent: par[i] ?? -1, off: new THREE.Vector3(...js.nodes[i].translation) });
    for (const b of m.bones) { b.head = b.off.clone(); if (b.parent >= 0) b.head.add(m.bones[b.parent].head); }
    m.bi = Object.fromEntries(m.bones.map((b, i) => [b.name, i]));
    m.pts = js.extras.points; m.headC = js.extras.headC; m.headR = js.extras.headR;
    m.geoCache = new Map();
    m._prep();
    return m;
  }
  _prep() {
    const H = n => this.bones[this.bi[n]].head, P = n => new THREE.Vector3(...this.pts[n]);
    this.L = {};
    for (const s of ['l', 'r']) {
      const u = H('uarm_' + s), f = H('farm_' + s), h = H('hand_' + s), k = H('fing1_' + s);
      const du = f.clone().sub(u), df = h.clone().sub(f), nr = du.clone().cross(df);
      const dn = P('dorsal_' + s), fd = k.clone().sub(h);
      const t = H('thigh_' + s), c = H('calf_' + s), a = H('foot_' + s), b = H('toe_' + s);
      const dt = c.clone().sub(t), dc = a.clone().sub(c);
      this.L[s] = {
        la: du.length(), lb: df.length(), qU: basisQ(new THREE.Quaternion(), du, df).invert(), qF: null,
        du: du.normalize(), df: df.normalize(), clav: u.clone().sub(H('clav_' + s)),
        qH: basisQ(new THREE.Quaternion(), fd, dn).invert(), fd: fd.clone().normalize(), dn, palm: fd.clone().multiplyScalar(.85).addScaledVector(dn, -.028), handLen: fd.length(),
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
    this._hands(); this._collar(); this._sleeves();
  }
  // the scanned hand is splayed flat; bring the fingers together, each a little more bent than its neighbour, and tuck the thumb in
  _hands() {
    const P = n => new THREE.Vector3(...this.pts[n]), q = new THREE.Quaternion(), v = new THREE.Vector3(), t = new THREE.Vector3();
    for (const s of ['l', 'r']) {
      const L = this.L[s], F = [1, 2, 3, 4, 5].map(f => [1, 2, 3, 4].map(k => P(`f${f}${k}_${s}`))), dir = F.map(f => f[3].clone().sub(f[0]).normalize()), mid = dir[2].clone().lerp(dir[3], .4).normalize(); const w = this.bones[this.bi['hand_' + s]].head;
      const sp = F.map((f, i) => { if (!i) { const to = dir[0].clone().lerp(mid, .42).normalize(); return new THREE.Quaternion().setFromUnitVectors(dir[0], to); } const to = dir[i].clone().lerp(mid, .84).normalize(); const a = new THREE.Quaternion().setFromUnitVectors(dir[i], to); const b = new THREE.Quaternion().setFromAxisAngle(L.curl, (s === 'l' ? 1 : -1) * [0, .02, .07, .13, .20][i]); return b.multiply(a); });
      const seg = (p, a, b) => { t.subVectors(b, a); const u = Math.max(0, Math.min(1, v.subVectors(p, a).dot(t) / t.lengthSq())); return p.distanceTo(t.multiplyScalar(u).add(a)); };
      for (const n of ['hands', 'lo_hands']) { const m = this.mods[n]; if (!m) continue; const p = new THREE.Vector3(), o = new THREE.Vector3(); for (let i = 0; i < m.P.length; i += 3) { p.set(m.P[i], m.P[i + 1], m.P[i + 2]); if ((p.x > 0) !== (s === 'l')) continue; let best = -1, bd = 1; F.forEach((f, k) => { for (let j = 0; j < 3; j++) { const d = seg(p, f[j], f[j + 1]); if (d < bd) { bd = d; best = k; } } }); const f = F[best], al = o.subVectors(p, f[0]).dot(dir[best]), k = Math.max(0, Math.min(1, (al + .006) / .020)); if (k <= 0) continue; q.identity().slerp(sp[best], k * k * (3 - 2 * k)); o.applyQuaternion(q).add(f[0]); m.P[i] = o.x; m.P[i + 1] = o.y; m.P[i + 2] = o.z; o.set(m.N[i], m.N[i + 1], m.N[i + 2]).applyQuaternion(q); m.N[i] = o.x; m.N[i + 1] = o.y; m.N[i + 2] = o.z; } }
      void w;
    }
  }
  // short sleeves sit close to the arm instead of flaring like a cape when it goes up
  _sleeves() { const d = new THREE.Vector3(), p = new THREE.Vector3(), q = new THREE.Vector3(); for (const s of ['l', 'r']) { const a = this.bones[this.bi['uarm_' + s]].head, b = this.bones[this.bi['farm_' + s]].head; const A = new THREE.Vector3(...(a.isVector3 ? a.toArray() : a)), B = new THREE.Vector3(...(b.isVector3 ? b.toArray() : b)); d.subVectors(B, A); const L2 = d.lengthSq(); for (const n of ['shirt', 'lo_shirt']) { const m = this.mods[n]; if (!m) continue; for (let i = 0; i < m.P.length; i += 3) { p.set(m.P[i], m.P[i + 1], m.P[i + 2]); if ((p.x > 0) !== (s === 'l')) continue; const u = q.subVectors(p, A).dot(d) / L2; if (u < .18) continue; q.copy(d).multiplyScalar(u).add(A); const r = p.distanceTo(q); if (r > .17) continue; const k = Math.min(1, (u - .18) / .42), f = 1 - .24 * k * k * (3 - 2 * k), R = Math.max(r * f, Math.min(r, .052)); p.sub(q).multiplyScalar(R / Math.max(r, 1e-4)).add(q); m.P[i] = p.x; m.P[i + 1] = p.y; m.P[i + 2] = p.z; } } } }
  _collar() { const m = this.mods.collar; if (!m) return; for (let i = 0; i < m.P.length; i += 3) { const y = m.P[i + 1], k = .965; m.P[i] *= k; m.P[i + 2] = .012 + (m.P[i + 2] - .012) * k; m.P[i + 1] = 1.47 + (y - 1.47) * .90; }
  }
  geometry(kind, build = 0) {
    // kind: comma separated module list
    const key = kind + '|' + build; if (this.geoCache.has(key)) return this.geoCache.get(key);
    const ms = kind.split(',').map(n => this.mods[n]); let nv = 0, ni = 0; for (const m of ms) { nv += m.P.length / 3; ni += m.I.length; }
    const P = new Float32Array(nv * 3), N = new Float32Array(nv * 3), U = new Float32Array(nv * 2), J = new Uint8Array(nv * 4), W = new Uint8Array(nv * 4), Q = new Float32Array(nv), I = new Uint16Array(ni); let v = 0, k = 0;
    for (const m of ms) {
      P.set(m.P, v * 3); if (build) { const d = m.D[build - 1]; for (let i = 0; i < d.length; i++) P[v * 3 + i] += d[i]; }
      if (m.tr ??= m.Q[0] === 8 && m.Q[m.Q.length - 1] === 8) for (let i = 0; i < m.P.length; i += 3) { const j = v * 3 + i, y = P[j + 1], t = Math.max(0, Math.min(1, (.80 - y) / .45)), k = t * t * (3 - 2 * t) * .24, sx = Math.sign(P[j]) || 1, cx = sx * (.108 + .087 * Math.min(1, Math.max(0, (.913 - y) / .85))); P[j] += (cx - P[j]) * k; P[j + 2] += (.028 - P[j + 2]) * k * .9; }
      N.set(m.N, v * 3); U.set(m.U, v * 2); J.set(m.J, v * 4); W.set(m.W, v * 4); Q.set(m.Q, v); for (let i = 0; i < m.I.length; i++) I[k + i] = m.I[i] + v; v += m.P.length / 3; k += m.I.length;
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.BufferAttribute(N, 3)); g.setAttribute('uv', new THREE.BufferAttribute(U, 2));
    g.setAttribute('skinIndex', new THREE.BufferAttribute(J, 4)); g.setAttribute('skinWeight', new THREE.BufferAttribute(W, 4, true)); g.setAttribute('aPart', new THREE.BufferAttribute(Q, 1)); g.setIndex(new THREE.BufferAttribute(I, 1));
    g.boundingSphere = new THREE.Sphere(new THREE.Vector3(0, .9, 0), 1.6);
    this.geoCache.set(key, g); return g;
  }
}

// ---------------------------------------------------------------- material
const C3 = h => new THREE.Color(h);
export function playerMaterial(tex, look, blank) {
  const m = new THREE.MeshStandardMaterial({ normalMap: tex.normal, map: tex.detail, side: THREE.DoubleSide, metalness: 0, roughness: 1 });
  m.normalScale.set(1.35, 1.35);
  const cols = []; for (let i = 0; i < NPART; i++) cols.push(new THREE.Color(1, 1, 1));
  const U = m.userData.U = { uCol: { value: cols }, uK2: { value: C3('#fff') }, uK3: { value: C3('#fff') }, uPat: { value: 0 }, uBeard: { value: .5 }, uHairC: { value: C3('#120c08') }, uDecal: { value: blank }, uRim: { value: .0 } };
  m.onBeforeCompile = s => {
    Object.assign(s.uniforms, U);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nattribute float aPart; flat varying float vPart; varying vec3 vRest; varying vec3 vRestN;')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\nvPart=aPart; vRest=position; vRestN=normal;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
flat varying float vPart; varying vec3 vRest; varying vec3 vRestN;
uniform vec3 uCol[${NPART}]; uniform vec3 uK2,uK3,uHairC; uniform float uBeard,uRim; uniform int uPat; uniform sampler2D uDecal;
float gRough;
float hs3(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float ns3(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(hs3(i),hs3(i+vec3(1,0,0)),f.x),mix(hs3(i+vec3(0,1,0)),hs3(i+vec3(1,1,0)),f.x),f.y),mix(mix(hs3(i+vec3(0,0,1)),hs3(i+vec3(1,0,1)),f.x),mix(hs3(i+vec3(0,1,1)),hs3(i+vec3(1,1,1)),f.x),f.y),f.z);}
float gs(vec3 p,vec3 c,vec3 r){vec3 d=(p-c)/r;return exp(-dot(d,d));}
float ed(float d){ float w=fwidth(d)*.75+1e-5; return smoothstep(-w,w,d); }
vec3 kit(vec3 p,vec3 n,vec3 c){
  float ax=abs(p.x); float ta=(ax-.185)*.66-(p.y-1.37)*.752; float sl=ed(ta+.012+max(0.,1.30-p.y)*.4)*step(.165,ax)*step(1.10,p.y);
  if(uPat==1){ c=mix(c,uK2,(1.-sl)*ed(ax-.13)*ed(1.32-p.y)); }
  else if(uPat==2){ float y=p.y+(p.z>0.?ax*.35:0.); c=mix(c,uK2,max(sl,ed(y-1.300))); c=mix(c,uK3,ed(.006-abs(y-1.300))*(1.-sl)); }
  else if(uPat==3){ float d=p.y-1.17-p.x*.75; if(p.z>0.) { c=mix(c,uK2,ed(.05-abs(d))*(1.-sl)); c=mix(c,uK3,ed(.008-abs(abs(d)-.062))*(1.-sl)); } c=mix(c,uK2,sl); }
  else if(uPat==4){ float g=smoothstep(1.24,.90,p.y+.02*sin(p.x*60.)+.015*sin(p.x*23.+2.)); c=mix(c,uK2,g*(1.-sl)); c=mix(c,uK2,sl*smoothstep(.02,.15,ta)); }
  else if(uPat==5){ float s=ed(.0022-abs(fract(p.x*22.)-.5)/22.); c=mix(c,uK2,s*(1.-sl)*.8); c=mix(c,uK2,sl); }
  else if(uPat==6){ c=mix(c,uK2,(1.-sl)*ed(.05-ax)*step(0.,p.z)); c=mix(c,uK3,(1.-sl)*ed(.004-abs(ax-.058))*step(0.,p.z)); }
  c=mix(c,uK3,step(.165,ax)*step(1.10,p.y)*ed(ta-.150));
  return c; }`)
      .replace('#include <map_fragment>', `
vec3 tx=texture2D(map,vMapUv).rgb; int pt=int(vPart+.5); vec3 c=uCol[pt]; gRough=.8;
if(pt==0||pt==1){ vec3 p=vRest,m=vec3(abs(p.x),p.yz); float bd=clamp(tx.b*uBeard,0.,1.),dk=1.-smoothstep(.10,.45,dot(c,vec3(.3,.6,.1)));
  float mo=ns3(p*46.)*.55+ns3(p*130.)*.3+ns3(p*420.)*.15; c*=.86+.28*mo;
  float rd=gs(m,vec3(.045,1.572,.128),vec3(.026,.024,.04))*.8+gs(p,vec3(0.,1.572,.166),vec3(.018,.018,.03))*.9+gs(m,vec3(.084,1.60,.03),vec3(.02,.04,.05))*.8+gs(p,vec3(0.,1.515,.14),vec3(.03,.012,.04))*.3+step(p.y,1.09)*step(.42,abs(p.x))*.35*ns3(p*60.);
  c=mix(c,c*vec3(1.16,.80,.74),clamp(rd,0.,1.)*mix(.85,.45,dk));
  float sh=gs(m,vec3(.030,1.598,.136),vec3(.020,.008,.03))*.30+gs(m,vec3(.030,1.622,.132),vec3(.024,.008,.03))*.22+gs(m,vec3(.030,1.548,.140),vec3(.007,.020,.03))*.16+gs(p,vec3(0.,1.527,.150),vec3(.020,.0045,.02))*.25; c*=1.-sh;
  c*=mix(1.,tx.r,.92); c=mix(c,uHairC*(.75+.5*tx.r),max(tx.g*.96,bd*.80)*(.80+.35*mo)); float oil=gs(p,vec3(0.,1.66,.13),vec3(.05,.03,.05))+gs(p,vec3(0.,1.585,.16),vec3(.012,.03,.03)); gRough=mix(.56-.12*clamp(oil,0.,1.)+.10*mo,.88,max(tx.g,bd)); if(pt==1){ c=mix(c,uCol[0]*vec3(.86,.60,.56),.45); gRough=.42+.2*mo; } }
else if(pt==5){ float k=tx.r; c=uHairC*(.55+k*.95); gRough=.62; }
else if(pt==6){ tx.r=mix(max(tx.r,.88),tx.r,smoothstep(1.02,1.14,vRest.y)); c=kit(vRest,vRestN,c)*(.42+.58*tx.r);
  float bk=step(vRest.z,-.005); vec2 q=bk>.5?vec2((.17-vRest.x)/.34,(vRest.y-1.04)/.34):vec2((vRest.x+.17)/.34,(vRest.y-1.04)/.34);
  if(abs(vRestN.z)>.25&&q.x>0.&&q.x<1.&&q.y>0.&&q.y<1.){ vec4 d=texture2D(uDecal,vec2((bk>.5?0.:.5)+q.x*.5,q.y)); c=mix(c,d.rgb*(.42+.58*tx.r),d.a);} gRough=.82; }
else if(pt==8){ float t=clamp((.913-vRest.y)/.85,0.,1.); float cx=mix(.108,.195,t); float o=abs(vRest.x)-cx; c*=(.45+.55*tx.r); if(o>.05&&abs(vRest.z-.0)<.013) c=mix(c,uK2,.95*step(.5,uRim)); gRough=.85; }
else if(pt==9){ c*=(.5+.5*tx.r); c=mix(c,uK2,step(.5,1.-smoothstep(.0,.004,abs(vRest.y-.045-(vRest.z)*.10)-.004))); gRough=.55; }
else if(pt==2||pt==3||pt==4){ gRough=.10; float up=smoothstep(1.606,1.624,vRest.y); c*=pt==2?mix(.62,.30,up):mix(1.,.55,up); }
else if(pt==13){ gRough=.32; } else if(pt==14){ gRough=.4; } else if(pt==15){ gRough=.62; }
if(pt==6||pt==7||pt==8||pt==11||pt==12){ float w=ns3(vRest*34.),f=ns3(vRest*900.)*.5+ns3(vRest*vec3(260.,1300.,260.))*.5; c*=.93+.09*w+.07*(f-.5)*smoothstep(9.,2.,length(vViewPosition)); float gm=dot(c,vec3(.3,.6,.1)); c=mix(vec3(gm),c,.88); gRough=.86; if(pt==8) c*=mix(vec3(1.),vec3(.88,.84,.72),smoothstep(.30,.03,vRest.y)*.35*w); }
diffuseColor.rgb*=c;`)
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor=gRough;')
      .replace('#include <lights_fragment_end>', `#include <lights_fragment_end>
{ int q=int(vPart+.5); float nv=clamp(dot(normal,normalize(vViewPosition)),0.,1.); 
#if NUM_DIR_LIGHTS > 0
if(q<2){ float nl=dot(normal,directionalLights[0].direction); vec3 sss=vec3(.62,.16,.07)*exp(-pow((nl-.03)/.24,2.))*.34; reflectedLight.directDiffuse+=diffuseColor.rgb*directionalLights[0].color*sss*.3183; }
#endif
if(q==6||q==7||q==8||q==11){ float rim=pow(1.-nv,3.5); reflectedLight.indirectDiffuse*=1.+rim*.7; reflectedLight.directSpecular*=.35; reflectedLight.indirectSpecular*=.35; } }`)
      .replace('#include <metalnessmap_fragment>', 'float metalnessFactor=(int(vPart+.5)==14)?.75:0.;');
  };
  m.customProgramCacheKey = () => 'player2';
  applyLook(m, look); return m;
}
export function applyLook(m, L) {
  const U = m.userData.U, c = U.uCol.value, P = PART, S = C3(L.skin);
  c[P.skin].copy(S); c[P.lips].copy(S).multiply(new THREE.Color(.92, .62, .60)); c[P.eyew].set('#d9d4cc'); c[P.iris].set(L.iris || '#3a2413'); c[P.pupil].set('#050505'); c[P.hair].set(L.hair);
  c[P.shirt].set(L.shirt); c[P.shtrim].set(L.k3 || L.k2); c[P.trouser].set(L.trouser); c[P.shoe].set(L.shoe || '#f2f2f2'); c[P.sole].set(L.sole || '#e8e8e8'); c[P.cap].set(L.cap); c[P.captrim].set(L.cap).multiplyScalar(.78); c[P.helmet].set(L.cap); c[P.grille].set('#c9ced6');
  c[P.pad].set(L.pad || '#f3f3f0'); c[P.padtrim].set(L.padTrim || '#dcdcd8'); c[P.glove].set(L.glove || '#f5f5f2'); c[P.glovetrim].set(L.gloveTrim || L.k2);
  U.uK2.value.set(L.k2); U.uK3.value.set(L.k3 || L.k2); U.uPat.value = L.pat || 0; U.uBeard.value = L.beard ?? .4; U.uHairC.value.set(L.hair); U.uRim.value = L.stripe ? 1 : 0;
}

// ---------------------------------------------------------------- name + number decal (one small canvas per shirt)
export function decalTexture(name, num, team, col, stroke) {
  const c = document.createElement('canvas'); c.width = 512; c.height = 256; const g = c.getContext('2d');
  g.clearRect(0, 0, 512, 256); g.textAlign = 'center'; g.fillStyle = col; g.strokeStyle = stroke; g.lineJoin = 'round';
  const nm = String(name).toUpperCase(); let fs = 38; g.font = `800 ${fs}px "Barlow Condensed","Arial Narrow",sans-serif`; while (g.measureText(nm).width > 210 && fs > 15) { fs -= 2; g.font = `800 ${fs}px "Barlow Condensed","Arial Narrow",sans-serif`; }
  g.fillText(nm, 128, 58); g.font = '800 142px "Barlow Condensed","Arial Narrow",sans-serif'; g.lineWidth = 7; g.strokeText(num, 128, 180); g.fillText(num, 128, 180);
  g.font = '800 40px "Barlow Condensed","Arial Narrow",sans-serif'; let ts = 40; while (g.measureText(team.toUpperCase()).width > 190) { ts -= 2; g.font = `800 ${ts}px "Barlow Condensed","Arial Narrow",sans-serif`; }
  g.fillText(team.toUpperCase(), 384, 128); g.font = '800 26px "Barlow Condensed","Arial Narrow",sans-serif'; g.fillText(num, 324, 74);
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
export class Rig {
  constructor(model, geo, mat) {
    this.m = model; const bs = this.bones = model.bones.map(b => { const o = new THREE.Bone(); o.name = b.name; o.position.copy(b.off); return o; });
    model.bones.forEach((b, i) => { if (b.parent >= 0) bs[b.parent].add(bs[i]); });
    this.group = new THREE.Group(); this.mesh = new THREE.SkinnedMesh(geo, mat); this.mesh.add(bs[0]);
    const inv = model.bones.map(b => new THREE.Matrix4().makeTranslation(-b.head.x, -b.head.y, -b.head.z));
    this.skel = new THREE.Skeleton(bs, inv); this.mesh.bind(this.skel, new THREE.Matrix4()); this.mesh.castShadow = true; this.mesh.receiveShadow = true; this.mesh.frustumCulled = false; this.group.add(this.mesh);
    this.R = bs.map(() => new THREE.Quaternion()); this.X = bs.map(() => new THREE.Vector3()); // posed world rotation and head position in character space
    this.batP = new THREE.Vector3(); this.batQ = new THREE.Quaternion(); this.bat = null; this.mirror = false;
    this.palmL = new THREE.Vector3(); this.palmR = new THREE.Vector3();
    this.lq = bs.map(() => new THREE.Quaternion());
  }
  attachBat(b) { this.bat = b; this.group.add(b); }
  _child(name, par, q) { const i = this.m.bi[name], p = this.m.bi[par]; this.X[i].copy(this.m.off[i]).applyQuaternion(this.R[p]).add(this.X[p]); if (q) this.R[i].copy(q); return i; }
  solve(P) {
    const { bi, L } = this.m, R = this.R, X = this.X, q0 = Rig.q0, q1 = Rig.q1, q2 = Rig.q2, q3 = Rig.q3;
    // pelvis and spine
    X[bi.pelvis].set(P[0], P[1], P[2]); R[bi.pelvis].setFromEuler(eul.set(P[4], P[3], P[5], 'YXZ'));
    q0.setFromEuler(eul.set(P[7] / 3, P[6] / 3, P[8] / 3, 'YXZ'));
    let prev = 'pelvis'; for (const n of ['spine1', 'spine2', 'spine3']) { const i = this._child(n, prev); R[i].copy(R[bi[prev]]).multiply(q0); prev = n; }
    q1.setFromEuler(eul.set(P[10], P[9], P[11], 'YXZ')); // head is absolute in character space
    q2.copy(R[bi.spine3]).invert().multiply(q1); eul.setFromQuaternion(q2, 'YXZ'); const lm = (v, a) => a * Math.tanh(v / a); eul.set(lm(eul.x, .62), lm(eul.y, 1.15), lm(eul.z, .16), 'YXZ'); q1.setFromEuler(eul); q1.premultiply(R[bi.spine3]); eul.setFromQuaternion(q1, 'YXZ'); eul.z *= .35; q1.setFromEuler(eul);
    let i = this._child('neck', 'spine3'); R[i].copy(R[bi.spine3]).slerp(q1, .45); i = this._child('head', 'neck'); R[i].copy(q1);
    // bat frame
    const gl = P[43], gr = P[44]; _d.set(P[37], P[38], P[39]).normalize(); _n.set(P[40], P[41], P[42]); // d: handle->toe, n: face normal
    _x.crossVectors(_d, _n); if (_x.lengthSq() < 1e-6) _x.set(1, 0, 0); _x.normalize(); _z.crossVectors(_x, _d).normalize(); // x = -y×z with y=-d
    _y.copy(_d).negate(); _x.crossVectors(_y, _z); this.batQ.setFromRotationMatrix(mA.makeBasis(_x, _y, _z)); this.batP.set(P[34], P[35], P[36]);
    // arms
    for (const s of ['l', 'r']) {
      const l = L[s], left = s === 'l', o = left ? 12 : 15, po = left ? 18 : 21, w = left ? gl : gr, hs = P[left ? 47 : 48], ci = this._child('clav_' + s, 'spine3');
      const chest = R[bi.spine3];
      // free-hand target, optionally in chest space (relative to shoulder)
      _a.set(P[o], P[o + 1], P[o + 2]); _e.set(P[po], P[po + 1], P[po + 2]);
      if (hs > 0) { _b.copy(_a).applyQuaternion(chest).add(X[ci]); _a.lerp(_b, hs); _b.copy(_e).applyQuaternion(chest); _e.lerp(_b, hs); }
      // grip target: top hand near the top of the handle, bottom hand below it
      const top = left ? 1 : 0, along = top ? .055 : .165; let hq = null;
      if (w > 0) {
        // palm wraps the handle: finger axis runs across it, knuckles face away from the palm
        const yb = _y.set(0, 1, 0).applyQuaternion(this.batQ), zb = _z.set(0, 0, 1).applyQuaternion(this.batQ), xb = _x.set(1, 0, 0).applyQuaternion(this.batQ);
        // hand frame in bat space: dorsal direction and finger direction
        const dors = _p.copy(xb).multiplyScalar(left ? .86 : .80).addScaledVector(zb, left ? .50 : -.35).normalize(); // off-side pointing knuckles
        const fdir = _c.crossVectors(yb, dors).multiplyScalar(left ? -1 : 1).addScaledVector(yb, -.22).normalize();
        q2.copy(basisQ(q3, fdir, dors)).multiply(l.qH); hq = q2;
        _b.copy(this.batP).addScaledVector(_y.set(0, 1, 0).applyQuaternion(this.batQ), -along).sub(_n.copy(l.palm).applyQuaternion(q2)); // wrist so the palm sits on the handle
        _a.lerp(_b, w);
      }
      // shoulder: clavicle lifts and swings towards the target
      _b.copy(l.clav).applyQuaternion(chest).add(X[ci]); _c.subVectors(_a, _b); const dist = _c.length(); _c.normalize(); _n.copy(l.clav).applyQuaternion(chest).normalize();
      const reach = Math.min(1, dist / (l.la + l.lb)); const k = .16 + .16 * Math.max(0, _c.y) * reach; q3.setFromUnitVectors(_n, _y.copy(_n).lerp(_c, k * reach).normalize()); R[ci].copy(chest).premultiply(q3);
      const ui = this._child('uarm_' + s, 'clav_' + s), S = X[ui]; _c.subVectors(_a, S); let d = _c.length(); const mx = (l.la + l.lb) * .998; if (d > mx) d = mx; if (d < .12) d = .12; _c.normalize();
      const ca = (l.la * l.la + d * d - l.lb * l.lb) / (2 * l.la * d), sa = Math.sqrt(Math.max(0, 1 - ca * ca)); _n.copy(_e).addScaledVector(_c, -_e.dot(_c)); if (_n.lengthSq() < 1e-6) _n.set(0, -1, 0).addScaledVector(_c, _c.y); _n.normalize();
      const dirU = _d.copy(_c).multiplyScalar(ca).addScaledVector(_n, sa); const dirF = _b.copy(_c).multiplyScalar(d).addScaledVector(dirU, -l.la).normalize();
      _p.crossVectors(_c, _n).negate(); // bend normal
      R[ui].copy(basisQ(q3, dirU, _y.crossVectors(_p, dirU).clone())).multiply(l.qU);
      const fi = this._child('farm_' + s, 'uarm_' + s); R[fi].copy(basisQ(q3, dirF, _y.crossVectors(_p, dirF).clone())).multiply(l.qF);
      const hi = this._child('hand_' + s, 'farm_' + s);
      // free hand orientation: forearm plus wrist flex / twist
      const wo = left ? 51 : 53; q0.copy(R[fi]).multiply(l.wr); if (P[wo] || P[wo + 1]) { q1.setFromAxisAngle(l.wc, P[wo] * (left ? 1 : -1)); q0.multiply(q1); q1.setFromAxisAngle(l.df, P[wo + 1]); q0.multiply(q1); }
      if (hq) { q0.slerp(hq, w); // share the wrist twist with the forearm so it does not candy-wrap
        q1.copy(R[fi]).invert().multiply(q0); const pr = q1.x * l.df.x + q1.y * l.df.y + q1.z * l.df.z; const tw = 2 * Math.atan2(pr, q1.w); const t2 = tw > Math.PI ? tw - 2 * Math.PI : tw < -Math.PI ? tw + 2 * Math.PI : tw; q3.setFromAxisAngle(l.df, t2 * .6); R[fi].multiply(q3); }
      R[hi].copy(q0);
      const c0 = P[left ? 45 : 46], cu = (.20 + .80 * Math.min(1.15, Math.max(0, c0))) * (1 - w) + 1.05 * w; const f1 = this._child('fing1_' + s, 'hand_' + s); q1.setFromAxisAngle(l.curl, (left ? 1 : -1) * cu * 1.02); R[f1].copy(R[hi]).multiply(q1); const f2 = this._child('fing2_' + s, 'fing1_' + s); q1.setFromAxisAngle(l.curl, (left ? 1 : -1) * cu * 1.5); R[f2].copy(R[f1]).multiply(q1);
      const ti = this._child('thumb_' + s, 'hand_' + s); q1.setFromAxisAngle(l.fd, (left ? -1 : 1) * cu * .55); R[ti].copy(R[hi]).multiply(q1);
      (left ? this.palmL : this.palmR).copy(l.palm).applyQuaternion(R[hi]).add(X[hi]);
      // bat axes were clobbered: _d etc are scratch from here on
    }
    // legs
    for (const s of ['l', 'r']) {
      const l = L[s], left = s === 'l', o = left ? 24 : 27, ro = left ? 30 : 32, yaw = P[ro], pit = P[ro + 1];
      q1.setFromEuler(eul.set(pit, yaw, 0, 'YXZ')); _a.copy(l.ankle).sub(l.ball).applyQuaternion(q1); _a.x += P[o]; _a.y += P[o + 1]; _a.z += P[o + 2];
      const ti = this._child('thigh_' + s, 'pelvis'), S = X[ti]; _c.subVectors(_a, S); let d = _c.length(); const mx = (l.lt + l.lc) * .9985; if (d > mx) { d = mx; } if (d < .2) d = .2; _c.normalize();
      const kx = P[left ? 49 : 50]; const ky = yaw * .7 + P[3] * .3 + kx; _n.set(Math.sin(ky), 0, Math.cos(ky)); if (Math.abs(_c.y) < .7) _n.y += .6; _n.addScaledVector(_c, -_n.dot(_c)).normalize();
      const ca = (l.lt * l.lt + d * d - l.lc * l.lc) / (2 * l.lt * d), sa = Math.sqrt(Math.max(0, 1 - ca * ca)); const dirT = _d.copy(_c).multiplyScalar(ca).addScaledVector(_n, sa), dirC = _b.copy(_c).multiplyScalar(d).addScaledVector(dirT, -l.lt).normalize();
      _p.crossVectors(_c, _n);
      R[ti].copy(basisQ(q3, dirT, _y.crossVectors(_p, dirT).clone())).multiply(l.qT); const ci = this._child('calf_' + s, 'thigh_' + s); R[ci].copy(basisQ(q3, dirC, _y.crossVectors(_p, dirC).clone())).multiply(l.qC);
      const fi = this._child('foot_' + s, 'calf_' + s); R[fi].copy(q1); const bi2 = this._child('toe_' + s, 'foot_' + s); q2.setFromEuler(eul.set(pit > 0 && P[o + 1] < .06 ? pit * .25 : pit, yaw, 0, 'YXZ')); R[bi2].copy(q2);
    }
    this._write();
  }
  _write() {
    const bs = this.m.bones, R = this.R, lq = this.lq;
    for (let i = 0; i < bs.length; i++) { const p = bs[i].parent; if (p < 0) lq[i].copy(R[i]); else lq[i].copy(R[p]).invert().multiply(R[i]); }
    const pel = this.X[0];
    if (this.mirror) {
      for (let i = 0; i < bs.length; i++) { const j = this._mi(i), q = lq[j]; this.bones[i].quaternion.set(q.x, -q.y, -q.z, q.w); }
      this.bones[0].position.set(-pel.x, pel.y, pel.z); const t = _a.copy(this.palmL); this.palmL.set(-this.palmR.x, this.palmR.y, this.palmR.z); this.palmR.set(-t.x, t.y, t.z); this.batP.x *= -1; const b = this.batQ; b.set(b.x, -b.y, -b.z, b.w);
    } else { for (let i = 0; i < bs.length; i++) this.bones[i].quaternion.copy(lq[i]); this.bones[0].position.copy(pel); }
    if (this.bat) { this.bat.position.copy(this.batP); this.bat.quaternion.copy(this.batQ); }
  }
  _mi(i) { if (!this.m.mir) this.m.mir = this.m.bones.map(b => { const n = b.name; return n.endsWith('_l') ? this.m.bi[n.slice(0, -1) + 'r'] : n.endsWith('_r') ? this.m.bi[n.slice(0, -1) + 'l'] : this.m.bi[n]; }); return this.m.mir[i]; }
}
Rig.q0 = new THREE.Quaternion(); Rig.q1 = new THREE.Quaternion(); Rig.q2 = new THREE.Quaternion(); Rig.q3 = new THREE.Quaternion();

// module lists for each role
export const KIT = {
  fielder: 'head,neck,arms,hands,eyes,shirt,trousers,shoes,soles,collar',
  batter: 'head,neck,arms,eyes,shirt,trousers,shoes,soles,collar,helmet,padsBat,glovesBat',
  keeper: 'head,neck,arms,eyes,shirt,trousers,shoes,soles,collar,padsKeep,glovesKeep',
  far: 'lo_head,lo_neck,lo_arms,lo_hands,lo_shirt,lo_trousers,lo_shoes'
};
