// Grounds: turf, pitch, rope, boards, stands, crowd, floodlights, scoreboard and sky. Everything is generated here apart from the grass and soil photographs.
import * as THREE from 'three';
import { STZ, CRZ } from './physics.js';

const TAU = Math.PI * 2, C = h => new THREE.Color(h), lerp = (a, b, t) => a + (b - a) * t;
const canvas = (w, h, f) => { const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d'), w, h); return c; };
const ctex = (c, srgb = true) => { const t = new THREE.CanvasTexture(c); if (srgb) t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t; };
export const LIGHTS = { // sun, a little fill from the sky, fog colour, exposure, and how bright the photographed sky and rendered stands are
  day: { sun: '#fff1da', sunI: 6.6, pos: [-54, 54, 16], hemi: ['#cfe2ff', '#5d7a43', .12], fog: '#c3d3e2', exp: 1.28, night: 0, env: 1.25, sky: 'sky_day', skyI: .95, gain: 1.34 },
  dusk: { sun: '#ffb47a', sunI: 5.6, pos: [-62, 26, 30], hemi: ['#c9b9d6', '#5f6b3e', 0.37], fog: '#a99aa8', exp: 1.32, night: .55, env: 1.45, sky: 'sky_dusk', skyI: .82, gain: 1.1 },
  night: { sun: '#f1f5ff', sunI: 5.2, pos: [-40, 54, 30], hemi: ['#aebfe2', '#4a5f3a', .30], fog: '#141b28', exp: 1.26, night: 1, env: 1.15, sky: null, skyI: 1, gain: 1.0 }
};
// fictional sponsors only
const SPONSORS = [['VAJRA BATS', '#8f1d2c', '#fff4dd'], ['Monsoon Tea', '#0f5b46', '#f6e7b8'], ['KITE MOBILE', '#1b4fa0', '#ffffff'], ['Saffron Bank', '#d9701a', '#fff6e6'], ['LONGLEG AIR', '#0b2f4f', '#ffd36b'], ['Gully Cola', '#b3161f', '#ffffff'], ['MAIDAN PAINTS', '#f1ece0', '#1d2a24'], ['Tenth Over Tyres', '#1b1c1f', '#f3c43c']];

export class Stadium {
  constructor(scene, base, tex) { this.scene = scene; this.base = base; this.tex = tex; this.group = new THREE.Group(); scene.add(this.group); this.time = { value: 0 }; this.cheer = { value: 0 }; this.nightU = { value: 0 }; }
  static async loadTextures(base) {
    const L = new THREE.TextureLoader(), T = {}; await Promise.all(['grass', 'grass_n', 'pitch', 'pitch_n'].map(async n => { const t = await L.loadAsync(base + n + '.webp'); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8; if (!n.endsWith('_n')) t.colorSpace = THREE.SRGBColorSpace; T[n] = t; }));
    return T;
  }
  // stands and skies are big pictures, so each is fetched the first time a match needs it
  static big(base, name, onReady, onFail) { const M = Stadium.cache ||= new Map(); let e = M.get(name); if (!e) { e = { t: null, w: [] }; M.set(name, e); new THREE.TextureLoader().load(base + name + '.webp', t => { t.colorSpace = THREE.SRGBColorSpace; t.wrapS = THREE.RepeatWrapping; t.anisotropy = 4; e.t = t; for (const f of e.w) f(t); e.w = []; }, undefined, () => { M.delete(name); for (const f of e.bad || []) f(); }); } if (e.t) onReady(e.t); else { e.w.push(onReady); if (onFail) (e.bad ||= []).push(onFail); } if (M.size > 9) for (const [k, v] of M) if (v.t && k !== name && !this.live?.has(k)) { v.t.dispose(); M.delete(k); if (M.size <= 8) break; } }
  clear() { for (const o of [...this.group.children]) { this.group.remove(o); o.traverse(x => { x.geometry?.dispose(); for (const m of [].concat(x.material || [])) { if (m.map && m.map.isCanvasTexture) m.map.dispose(); m.dispose(); } }); } }
  build(venue, time, pitchKind, quality = 2) {
    this.clear(); this.v = venue; this.L = LIGHTS[time]; this.R = venue.size; this.q = quality; this.nightU.value = this.L.night; const G = this.group; this.tm = time; Stadium.live = new Set(); this.ready = new Promise(r => this.onReady = r); this.sky(G); this.ground(G, pitchKind); this.rope(G); this.boards(G); this.bowl(G); this.sight(G); this.screen(G); return this;
  }
  sky(G) {
    const L = this.L, sp = new THREE.Vector3(...L.pos).normalize(), U = this.skyU = { m: { value: null }, has: { value: 0 }, s: { value: sp }, n: this.nightU, i: { value: L.skyI }, az: { value: Math.atan2(sp.x, -sp.z) }, f: { value: C(L.fog) } };
    this.skyMat = new THREE.ShaderMaterial({ side: THREE.BackSide, depthWrite: false, fog: false, uniforms: U, vertexShader: 'varying vec3 d;void main(){d=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: `varying vec3 d;uniform sampler2D m;uniform float has,n,i,az;uniform vec3 s,f;
float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void main(){vec3 v=normalize(d);float el=asin(clamp(v.y,-1.,1.)),a=atan(v.x,-v.z)-az;vec3 k;
if(n<.9){ vec2 u=vec2(a/6.2831853+.5,clamp((el+.0872665)/1.6580628,.002,.998)); k=has>.5?textureLod(m,u,0.).rgb*i:mix(f,vec3(.16,.34,.72),smoothstep(0.,.8,v.y)); float l=max(k.r,max(k.g,k.b)); k*=1.+pow(l,6.)*1.6; }
else { float y=max(v.y,0.); k=mix(vec3(.034,.040,.055),vec3(.0045,.0075,.018),smoothstep(0.,.42,y)); k+=vec3(.05,.052,.055)*exp(-y*9.); float st=step(.9985,h(floor(vec2(a*260.,el*260.)))); k+=st*.10*h(floor(vec2(a*90.,el*90.)))*smoothstep(.25,.7,y); }
gl_FragColor=vec4(k,1.);
#include <tonemapping_fragment>
#include <colorspace_fragment>
}` });
    if (L.sky) { Stadium.live.add(L.sky); Stadium.big(this.base, L.sky, t => { t.wrapT = THREE.ClampToEdgeWrapping; U.m.value = t; U.has.value = 1; this.onSky?.(); }); }
    const m = new THREE.Mesh(new THREE.SphereGeometry(420, 32, 18), this.skyMat); m.frustumCulled = false; m.renderOrder = -10; G.add(m); this.skyMesh = m; this.scene.fog = new THREE.Fog(L.fog, 90, 900);
  }
  ground(G, kind) {
    const R = this.R, T = this.tex; const m = new THREE.MeshStandardMaterial({ map: T.grass, normalMap: T.grass_n, roughness: .95 }); m.normalScale.set(.7, .7); m.envMapIntensity = .5;
    const dry = { Dry: .55, Turning: .4, Flat: .2, Bouncy: .15 }[kind] || 0; m.onBeforeCompile = s => {
      Object.assign(s.uniforms, { uR: { value: R }, uDry: { value: dry }, uPat: { value: this.v.hills % 2 } }); s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec2 vG;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvG=position.xz;');
      s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
varying vec2 vG;uniform float uR,uDry,uPat;float ln(float d,float w){float a=fwidth(d)*1.1+1e-4;return 1.-smoothstep(w-a*.5,w+a,abs(d));}
float hh(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);} float nn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hh(i),hh(i+vec2(1,0)),f.x),mix(hh(i+vec2(0,1)),hh(i+vec2(1,1)),f.x),f.y);}`)
        .replace('#include <map_fragment>', `vec3 g1=texture2D(map,vMapUv).rgb,g2=texture2D(map,vMapUv*.137+.31).rgb; float lu=dot(g1,vec3(.35,.5,.15)),l2=dot(g2,vec3(.35,.5,.15));
float r=length(vG); float far=smoothstep(12.,60.,length(vViewPosition)); float tx=mix(lu*2.6,.92,far*.75)*(.80+l2*.62);
float st=uPat>.5?sin(vG.y*3.14159/5.2)*1.:sin(vG.x*3.14159/6.)*sin(vG.y*3.14159/6.); float sw=fwidth(st)+.05; float stripe=smoothstep(-sw,sw,st);
vec3 base=mix(vec3(.056,.118,.026),vec3(.082,.160,.036),stripe); float n1=nn(vG*.09),n2=nn(vG*.6);
base=mix(base,base*vec3(1.22,1.10,.92),n1*.5); base*=.9+.2*n2; base=mix(base,vec3(.20,.18,.075),uDry*(.25+.4*n1)*smoothstep(.2,.8,n2));
float sq=(1.-smoothstep(9.5,11.,abs(vG.x)))*(1.-smoothstep(12.5,14.,abs(vG.y))); float strip=step(.5,fract(vG.x/6.1+.25)); base=mix(base,mix(vec3(.135,.165,.060),vec3(.108,.150,.048),strip),sq*.75);
float wr=(1.-smoothstep(.4,2.2,length((vG-vec2(0.,${(STZ + 2.6).toFixed(1)}))*vec2(1.,.45))))+(1.-smoothstep(.4,2.2,length((vG+vec2(0.,${(STZ + 2.6).toFixed(1)}))*vec2(1.,.45)))); base=mix(base,vec3(.25,.19,.11),clamp(wr,0.,1.)*.45*(.5+n2));
vec3 c=base*tx*1.45; vec2 q=vec2(vG.x,max(0.,abs(vG.y)-${STZ})); float circ=ln(length(q)-27.43,.05); c=mix(c,vec3(.86),circ*.85*step(.38,fract(atan(vG.y,vG.x)*40.)+far));
if(r>uR+.6){ float o=smoothstep(uR+.6,uR+1.2,r); c=mix(c,c*.78,o); } diffuseColor.rgb=c;`)
        .replace('#include <normal_fragment_maps>', 'float nf=1.-smoothstep(8.,40.,length(vViewPosition)); if(nf>.01){\n#include <normal_fragment_maps>\n}');
    };
    const g = new THREE.CircleGeometry(R + 10.5, 72); g.rotateX(-Math.PI / 2); const uv = g.attributes.uv, p = g.attributes.position; for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / 2.1, p.getZ(i) / 2.1); const gm = new THREE.Mesh(g, m); gm.receiveShadow = true; G.add(gm); this.pitchStrip(G, kind);
  }
  pitchStrip(G, kind) {
    const T = this.tex, m = new THREE.MeshStandardMaterial({ map: T.pitch, normalMap: T.pitch_n, roughness: .93, transparent: true, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }); m.normalScale.set(.5, .5); m.envMapIntensity = .4; const K = { Flat: ['#d9bd90', .04], Balanced: ['#cfb487', .14], Green: ['#b9b77c', .62], Bouncy: ['#d2b892', .10], Dry: ['#d8b07d', .0], Turning: ['#c99f70', .0] }[kind] || ['#cfb487', .1]; this.wear = { value: 0 };
    m.onBeforeCompile = s => {
      Object.assign(s.uniforms, { uT: { value: C(K[0]) }, uG: { value: K[1] }, uW: this.wear, uCr: { value: /Dry|Turning/.test(kind) ? 1 : .25 } }); s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec2 vG;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvG=position.xz;');
      s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
varying vec2 vG;uniform vec3 uT;uniform float uG,uW,uCr;float ln(float d,float w){float a=fwidth(d)*.9+1e-4;return 1.-smoothstep(w-a*.5,w+a,abs(d));} float hh(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);} float nn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hh(i),hh(i+vec2(1,0)),f.x),mix(hh(i+vec2(0,1)),hh(i+vec2(1,1)),f.x),f.y);}`)
        .replace('#include <map_fragment>', `vec3 t=texture2D(map,vMapUv).rgb; float l=dot(t,vec3(.3,.5,.2)); vec3 c=uT*(.52+l*1.05); float n=nn(vG*vec2(3.,1.2)),n2=nn(vG*9.); c*=.92+.14*n;
float gr=uG*(.55+.6*nn(vG*vec2(5.,2.)))*(1.-smoothstep(.9,1.5,abs(vG.x))*.4); c=mix(c,vec3(.20,.30,.085)*(.6+l),clamp(gr,0.,.85));
float az=abs(vG.y); float foot=(1.-smoothstep(.15,.75,length(vec2(abs(vG.x)-.62,(az-7.4)*.45)))); c=mix(c,c*vec3(.72,.62,.52),foot*(.25+.75*uW)); float mid=(1.-smoothstep(.2,1.,abs(vG.x)))*(1.-smoothstep(3.5,7.,abs(az-5.))); c=mix(c,c*1.07,mid*.6);
float ck=smoothstep(.47,.5,abs(nn(vG*vec2(2.6,1.7)+n2*.22)-.5)*2.*.52+.0); float crk=1.-smoothstep(.0,.035,abs(nn(vG*vec2(3.1,2.2))-.5)); c*=1.-crk*.5*uCr*(.25+.75*uW)*step(az,9.5);
float ax=abs(vG.x); float w=ln(az-${STZ.toFixed(2)},.026)*step(ax,1.33)+ln(az-${CRZ.toFixed(2)},.026)*step(ax,1.83)+(ln(ax-1.32,.026)*step(${(CRZ).toFixed(2)},az)*step(az,11.3))+ln(ax-.89,.018)*step(${CRZ.toFixed(2)},az)*step(az,${(STZ).toFixed(2)}); float wn=.80+.2*n2; c=mix(c,vec3(.93)*wn,clamp(w,0.,1.)*.93);
diffuseColor.rgb=c*.62; diffuseColor.a=(1.-smoothstep(1.50,1.62+n2*.10,ax))*(1.-smoothstep(11.6,12.1+n2*.3,az));`);
    };
    const g = new THREE.PlaneGeometry(3.5, 25, 1, 1); g.rotateX(-Math.PI / 2); const uv = g.attributes.uv, p = g.attributes.position; for (let i = 0; i < 4; i++) uv.setXY(i, p.getX(i) / 2.4, p.getZ(i) / 2.4); const q = new THREE.Mesh(g, m); q.position.y = .006; q.receiveShadow = true; q.renderOrder = 1; G.add(q);
  }
  rope(G) { const c = canvas(256, 32, (g, w, h) => { g.fillStyle = '#f5f3ec'; g.fillRect(0, 0, w, h); g.fillStyle = '#a81f2d'; g.fillRect(128, 0, 128, h); g.fillStyle = '#fff'; g.font = '700 20px "Barlow Condensed",sans-serif'; g.fillText('PAVILION END', 140, 23); g.fillStyle = '#a81f2d'; g.fillText('PAVILION END', 12, 23); }); const t = ctex(c); t.wrapS = THREE.RepeatWrapping; t.repeat.set(110, 1); const m = new THREE.Mesh(new THREE.TorusGeometry(this.R, .12, 6, 160), new THREE.MeshStandardMaterial({ map: t, roughness: .8 })); m.rotation.x = Math.PI / 2; m.position.y = .08; G.add(m); }
  boards(G) { // one ring of LED boards that scrolls through the sponsors
    const n = SPONSORS.length, c = canvas(2048, 512, g => { SPONSORS.forEach(([t, bg, fg], i) => { const y = (i % 4) * 128, x = Math.floor(i / 4) * 1024; g.fillStyle = bg; g.fillRect(x, y, 1024, 128); g.fillStyle = fg; g.font = `800 ${t === t.toUpperCase() ? 92 : 98}px "Barlow Condensed","Arial Narrow",sans-serif`; g.textBaseline = 'middle'; const w = g.measureText(t).width; g.fillText(t, x + 60, y + 70); g.fillRect(x + 90 + w, y + 58, Math.max(0, 860 - w), 10); }); }); const tx = ctex(c); tx.wrapS = THREE.RepeatWrapping;
    const m = this.ledMat = new THREE.ShaderMaterial({ side: THREE.DoubleSide, fog: false, toneMapped: true, uniforms: { m: { value: tx }, t: this.time, n: this.nightU, msg: { value: null }, mk: { value: 0 } }, vertexShader: 'varying vec2 u;void main(){u=vec2(1.-uv.x,uv.y);gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: `varying vec2 u;uniform sampler2D m,msg;uniform float t,n,mk;void main(){float x=u.x*36.;float cyc=t/9.;float ph=floor(cyc);float slide=smoothstep(.93,1.,fract(cyc));float id=mod(ph+floor(x),8.);float id2=mod(id+1.,8.);float fx=fract(x);float useN=step(1.-slide,u.y);float k=mix(id,id2,useN);vec2 q=vec2((fx+floor(k/4.))*.5,1.-(mod(k,4.)+1.-u.y)/4.);vec3 c=texture2D(m,q).rgb;if(mk>0.){vec3 z=texture2D(msg,vec2(fract(x*.5-t*.25),u.y)).rgb;c=mix(c,z,mk);}gl_FragColor=vec4(c*(.62+.5*n),1.);\n#include <tonemapping_fragment>\n#include <colorspace_fragment>\n}` });
    const R = this.R + 4.2, g = new THREE.CylinderGeometry(R, R + .12, 1.0, 144, 1, true); const b = new THREE.Mesh(g, m); b.position.y = .55; G.add(b); const bk = new THREE.Mesh(new THREE.CylinderGeometry(R + .25, R + .5, 1.05, 72, 1, true), new THREE.MeshStandardMaterial({ color: '#20262b', roughness: .9, side: THREE.DoubleSide })); bk.position.y = .52; G.add(bk);
  }
  flash(text, bg, fg) { const c = canvas(1024, 128, (g, w, h) => { g.fillStyle = bg; g.fillRect(0, 0, w, h); g.fillStyle = fg; g.font = '900 108px "Barlow Condensed","Arial Narrow",sans-serif'; g.textBaseline = 'middle'; g.fillText(text + '   ' + text, 40, 70); }); this.ledMat.uniforms.msg.value?.dispose(); const t = ctex(c); t.wrapS = THREE.RepeatWrapping; this.ledMat.uniforms.msg.value = t; this.ledT = 5; }
  // The stands are a path-traced panorama (tools/stadium.py) projected from the middle of the ground on to a simple bowl.
  // Two versions of the crowd, seated and on their feet, are blended person by person as the noise rises.
  bowl(G) {
    const kind = this.kind = this.v.tiers > 1 ? 'bowl' : 'oval', k = this.R / 70, PR = { bowl: [[[79.4, -3], [79.4, 2.5]], [[79.5, 2.4], [94.6, 9.7]], [[94.6, 9.7], [94.6, 10.3], [92.7, 10.3], [92.7, 13], [90.9, 13], [90.9, 15.4]], [[91.2, 15.3], [107.4, 26.5]], [[107.4, 26.5], [107.4, 29.4]], [[109, 30.2], [100, 31.7], [92, 31.7], [82.4, 29.8]], [[82.4, 29.8], [82.4, 34.5]]], oval: [[[79.4, -3], [79.4, 2.4]], [[79.5, 2.3], [93.3, 9]], [[93.3, 9], [98.5, 11]], [[99, 10.8], [99, 60]]] }[kind];
    const pos = [], uu = [], idx = [], N = 96; for (const line of PR) for (let j = 0; j < line.length; j++) { const b = pos.length / 3, [r, y] = line[j]; for (let i = 0; i <= N; i++) { const a = i / N * TAU; pos.push(Math.sin(a) * r * k, 8 + (y - 8) * k, Math.cos(a) * r * k); uu.push(1 - i / N); } if (j) for (let i = 0; i < N; i++) { const p = b - N - 1 + i, q = b + i; idx.push(p, q, q + 1, p, q + 1, p + 1); } }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('au', new THREE.Float32BufferAttribute(uu, 1)); g.setIndex(idx); this.top = { r: 100 * k, y: 30 * k };
    const w = this.v.hills * .131, U = this.bowlU = { A: { value: null }, B: { value: null }, has: { value: 0 }, hasB: { value: 0 }, t: this.time, ch: this.cheer, g: { value: this.L.gain }, ni: this.nightU, off: { value: w }, tw: { value: this.q > 0 ? 1 : 0 } };
    const m = new THREE.ShaderMaterial({ side: THREE.DoubleSide, transparent: true, uniforms: U, fog: false, vertexShader: 'attribute float au;varying float u;varying vec3 w;void main(){u=au;w=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(w,1.);}', fragmentShader: `varying float u;varying vec3 w;uniform sampler2D A,B;uniform float has,hasB,t,ch,g,ni,off,tw;
float h(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
void main(){ if(has<.5)discard; float el=degrees(atan(w.y-8.,length(w.xz)));float v=(el+8.)/33.75;if(v>.998)discard;vec2 q=vec2(u+off,max(v,.004));vec4 a=texture2D(A,q);
if(hasB>.5){ vec2 c=vec2(q.x*2100.,q.y*92.);vec2 id=floor(c);float r=h(id),e=clamp(ch,0.,1.);float s=sin(t*(.7+r*1.1)+r*40.)*.10*(.2+e);float on=smoothstep(-.04,.04,e*1.12-r*.96-.06+s);
 float bob=sin(t*(5.+2.*h(id.yx))+r*30.)*.0011*e*tw;vec4 b=texture2D(B,vec2(q.x,q.y+bob*step(.02,on)));a=mix(a,b,on); }
vec3 k=a.rgb/max(a.a,.02);k*=g*1.5;k=mix(vec3(dot(k,vec3(.25,.65,.1))),k,.80);float l=max(k.r,max(k.g,k.b));k*=1.+smoothstep(1.25,1.5,l)*3.*ni;
float fl=step(.99965,h(floor(vec2(u*1500.,v*110.))+floor(t*7.)*3.1))*step(v,.80)*step(.16,v)*(.25+ch)*step(.4,ni);k+=fl*4.;
gl_FragColor=vec4(k,a.a);
#include <tonemapping_fragment>
#include <colorspace_fragment>
}` });
    const suf = this.q > 1 && Stadium.maxTex >= 10240 ? '' : '_s', nm = `st_${kind}_${this.tm}_`; Stadium.live.add(nm + 'calm' + suf); Stadium.live.add(nm + 'loud' + suf); Stadium.big(this.base, nm + 'calm' + suf, t => { U.A.value = t; U.has.value = 1; this.onSky?.(); Stadium.big(this.base, nm + 'loud' + suf, t2 => { U.B.value = t2; U.hasB.value = 1; }); this.onReady(); }, () => this.onReady());
    const M = this.bowlMesh = new THREE.Mesh(g, m); M.frustumCulled = false; M.renderOrder = -4; G.add(M);
    const o = new THREE.Mesh(new THREE.RingGeometry(this.R + 9, 110, 64, 1), new THREE.MeshLambertMaterial({ color: '#33452c' })); o.rotation.x = -Math.PI / 2; o.position.y = -.06; G.add(o);
  }
  sight(G) { const dark = this.white, W = 10.5, H = 5; const t = ctex(canvas(1024, 488, g => { const c = dark ? '#12171b' : '#e9ebe6'; g.fillStyle = c; g.fillRect(0, 0, 1024, 488); g.fillStyle = dark ? 'rgba(255,255,255,.035)' : 'rgba(0,0,0,.05)'; for (let x = 0; x < 1024; x += 93) g.fillRect(x, 0, 3, 488); for (let y = 0; y < 488; y += 122) g.fillRect(0, y, 1024, 2); })); const m = new THREE.MeshStandardMaterial({ map: t, roughness: .7 }), f = new THREE.MeshStandardMaterial({ color: '#8d9499', roughness: .45, metalness: .5 }); for (const s of [1, -1]) { const q = new THREE.Group(), p = new THREE.Mesh(new THREE.PlaneGeometry(W, H), m); p.position.y = H / 2 + .5; q.add(p); for (const [x, y, w, h] of [[0, .45, W + .2, .1], [0, H + .55, W + .2, .1], [-W / 2, H / 2 + .5, .1, H], [W / 2, H / 2 + .5, .1, H]]) { const b = new THREE.Mesh(new THREE.BoxGeometry(w, h, .16), f); b.position.set(x, y, 0); q.add(b); } q.position.set(0, 0, s * (this.R + 5.6)); if (s > 0) q.rotation.y = Math.PI; G.add(q); } }
  screen(G) { // giant scoreboard, redrawn from the live score
    this.scr = canvas(768, 432, () => { }); this.scrT = ctex(this.scr); const m = new THREE.Mesh(new THREE.PlaneGeometry(22, 12.4), new THREE.MeshBasicMaterial({ map: this.scrT, fog: false })); const a = -2.35, k = this.R / 70, bw = this.kind === 'bowl', r = (bw ? 83 : 97) * k, y = bw ? 23.4 : 17; if (bw) m.scale.setScalar(.62); m.position.set(Math.sin(a) * r, y, Math.cos(a) * r); m.lookAt(0, 6, 0); G.add(m); const b = new THREE.Mesh(new THREE.BoxGeometry(23.4, 13.8, .8), new THREE.MeshLambertMaterial({ color: '#1b2024' })); b.position.copy(m.position).multiplyScalar(1.006); b.quaternion.copy(m.quaternion); b.position.y = y; b.scale.copy(m.scale); b.translateZ(-.5); G.add(b); const lg = new THREE.Mesh(new THREE.BoxGeometry(1, y, 1), b.material); for (const s of bw ? [] : [-8, 8]) { const l = lg.clone(); l.position.copy(m.position); l.quaternion.copy(m.quaternion); l.translateX(s); l.translateZ(-1); l.position.y = y / 2 - 3; G.add(l); } this.board({ t: 'PAVILION END', s: '', l: [] });
  }
  board({ t, s, l, big }) { const g = this.scr.getContext('2d'); g.fillStyle = '#10201a'; g.fillRect(0, 0, 768, 432); g.fillStyle = '#1b352b'; g.fillRect(0, 0, 768, 74); g.textBaseline = 'middle'; g.fillStyle = '#f4ead2'; g.font = '800 44px "Barlow Condensed","Arial Narrow",sans-serif'; g.fillText(t, 28, 40); if (big) { g.fillStyle = '#f4c23c'; g.font = '900 230px "Barlow Condensed","Arial Narrow",sans-serif'; g.textAlign = 'center'; let f = 230; while (g.measureText(big).width > 700) { f -= 10; g.font = `900 ${f}px "Barlow Condensed","Arial Narrow",sans-serif`; } g.fillText(big, 384, 262); g.textAlign = 'left'; } else { g.fillStyle = '#ffffff'; g.font = '900 150px "Barlow Condensed","Arial Narrow",sans-serif'; g.fillText(s, 28, 160); g.font = '700 42px "Barlow Condensed","Arial Narrow",sans-serif'; l.forEach((x, i) => { g.fillStyle = i < 2 ? '#f4ead2' : '#f4c23c'; g.fillText(x[0], 28, 270 + i * 54); g.textAlign = 'right'; g.fillText(x[1] || '', 740, 270 + i * 54); g.textAlign = 'left'; }); } this.scrT.needsUpdate = true; }
  update(dt) { this.time.value += dt; const u = this.ledMat?.uniforms; if (u && this.ledT !== undefined) { this.ledT -= dt; u.mk.value = this.ledT > 0 ? Math.min(1, this.ledT * 3) : 0; } }
}
// stumps with removable bails and stumps that can be knocked over
export class Wicket {
  constructor(scene, z) {
    this.g = new THREE.Group(); this.g.position.z = z; scene.add(this.g); this.s = []; this.b = []; const mt = new THREE.MeshStandardMaterial({ color: '#e9c98d', roughness: .45 }), led = this.led = new THREE.MeshStandardMaterial({ color: '#d9d9d9', roughness: .3, emissive: '#ff2a1a', emissiveIntensity: 0 }), top = new THREE.MeshStandardMaterial({ color: '#c62832', roughness: .5, emissive: '#ff2a1a', emissiveIntensity: 0 }); this.topM = top;
    for (const x of [-.0953, 0, .0953]) { const p = new THREE.Group(); const c = new THREE.Mesh(new THREE.CylinderGeometry(.0185, .0185, .60, 12), mt), t = new THREE.Mesh(new THREE.CylinderGeometry(.0185, .0185, .11, 12), top); c.position.y = .30; t.position.y = .655; c.castShadow = t.castShadow = true; p.add(c, t); p.position.x = x; this.g.add(p); this.s.push({ o: p, vx: 0, a: 0, ax: 0, on: false }); } for (const x of [-.048, .048]) { const b = new THREE.Mesh(new THREE.CylinderGeometry(.011, .011, .1, 8), led); b.rotation.z = Math.PI / 2; b.position.set(x, .722, 0); b.castShadow = true; this.g.add(b); this.b.push({ o: b, h: b.position.clone(), v: new THREE.Vector3(), w: new THREE.Vector3(), on: false }); } this.lit = 0;
  }
  reset() { for (const s of this.s) { s.on = false; s.a = 0; s.o.rotation.set(0, 0, 0); s.o.position.y = 0; s.o.position.z = 0; } for (const b of this.b) { b.on = false; b.o.position.copy(b.h); b.o.rotation.set(0, 0, Math.PI / 2); } this.lit = 0; this.led.emissiveIntensity = this.topM.emissiveIntensity = 0; }
  hit(x, dirZ, sp, light) { this.lit = 3; for (const b of this.b) { b.on = true; b.v.set((Math.random() - .5) * 2.4, 1.8 + Math.random() * 1.8, dirZ * (1 + sp * .10) * (.6 + Math.random() * .8)); b.w.set(Math.random() * 16, Math.random() * 12, Math.random() * 16); } if (!light) for (const s of this.s) { const d = Math.abs(s.o.position.x - x); if (d < .075) { s.on = true; s.w = dirZ * (3 + sp * .16) * (1 - d * 7); s.wx = (s.o.position.x - x) * 16; s.fly = d < .03 && sp > 33; } else if (d < .15) { s.on = true; s.w = dirZ * 1.0; s.max = .22; s.wx = 0; } } }
  update(dt) { if (this.lit > 0) { this.lit -= dt; const k = this.lit > 0 ? 2.2 * (.6 + .4 * Math.sin(this.lit * 30)) : 0; this.led.emissiveIntensity = this.topM.emissiveIntensity = k; } for (const b of this.b) if (b.on) { const p = b.o.position; b.v.y -= 9.81 * dt; p.addScaledVector(b.v, dt); b.o.rotation.x += b.w.x * dt; b.o.rotation.y += b.w.y * dt; if (p.y < .012) { p.y = .012; b.v.multiplyScalar(.3); b.v.y = Math.abs(b.v.y) * .3; b.w.multiplyScalar(.3); if (b.v.length() < .2) b.on = false; } } for (const s of this.s) if (s.on) { const m = s.max || 1.45; s.a += s.w * dt; s.w += Math.sign(s.w) * 5 * dt * Math.abs(Math.sin(s.a)); if (Math.abs(s.a) > m) { s.a = Math.sign(s.a) * m; s.w = 0; s.on = false; } s.o.rotation.x = s.a; s.o.rotation.z = -(s.wx || 0) * .12 * Math.abs(s.a); if (s.fly) { s.o.position.z += Math.sign(s.a || 1) * dt * 2.6; s.o.position.y = Math.max(0, Math.sin(Math.min(1, Math.abs(s.a) / 1.45) * Math.PI) * .25); } } }
}
