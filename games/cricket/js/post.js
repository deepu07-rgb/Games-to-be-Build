// Camera and film: HDR render, contact shading, glow, lens blur, colour grade. Falls back to a plain render when a device cannot do it.
import * as THREE from 'three';
const VS = 'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}';
const DEP = `uniform sampler2D tD;uniform float nr,fr;float lin(vec2 p){float z=texture2D(tD,p).x;return nr*fr/(fr-z*(fr-nr));}`;
const mat = (fs, U, o = {}) => new THREE.ShaderMaterial({ vertexShader: VS, fragmentShader: fs, uniforms: U, depthTest: false, depthWrite: false, toneMapped: false, ...o });
const V = v => ({ value: v });

export class Post {
  constructor(r) {
    this.r = r; this.ok = r.capabilities.isWebGL2 && !!(r.extensions.get('EXT_color_buffer_float') || r.extensions.get('EXT_color_buffer_half_float')); this.on = false; if (!this.ok) return;
    this.cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1); this.q = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)); this.q.frustumCulled = false; this.sc = new THREE.Scene(); this.sc.add(this.q); this.focus = 20; this.blur = 0; this.exp = 1; this.warm = new THREE.Vector3(1, 1, 1); this.t = 0;
    this.mAO = mat(`varying vec2 u;${DEP}uniform vec2 px;uniform vec2 pj;vec3 P(vec2 p){float z=lin(p);return vec3((p*2.-1.)*pj*z,z);}
void main(){vec3 c=P(u);if(c.z>70.){gl_FragColor=vec4(1.);return;}vec3 r=P(u+vec2(px.x,0.)),l=P(u-vec2(px.x,0.)),t=P(u+vec2(0.,px.y)),b=P(u-vec2(0.,px.y));vec3 dx=abs(r.z-c.z)<abs(l.z-c.z)?r-c:c-l,dy=abs(t.z-c.z)<abs(b.z-c.z)?t-c:c-b;vec3 n=normalize(cross(dy,dx));if(n.z>0.)n=-n;
float a=fract(52.9829189*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))*6.2832;float R=.42,o=0.;float sr=clamp(R/(c.z*pj.y),px.y*3.,.12);
for(int i=0;i<10;i++){float f=(float(i)+.5)/10.;float g=a+float(i)*2.39996;vec2 q=u+vec2(cos(g)*px.x/px.y,sin(g))*sr*f;vec3 d=P(q)-c;float m=length(d);o+=max(0.,dot(d,n)/(m+1e-4)-.12)*(1.-smoothstep(R*.6,R*1.3,m));}
o=1.-o/10.*2.1;gl_FragColor=vec4(vec3(clamp(o,0.,1.)),1.);}`, { tD: V(null), nr: V(.1), fr: V(900), px: V(new THREE.Vector2()), pj: V(new THREE.Vector2()) });
    this.mAB = mat(`varying vec2 u;${DEP}uniform sampler2D m;uniform vec2 d;void main(){float z=lin(u),s=0.,w=0.;for(int i=-3;i<=3;i++){vec2 p=u+d*float(i);float k=exp(-float(i*i)*.12)*step(abs(lin(p)-z),.18+z*.01);s+=texture2D(m,p).r*k;w+=k;}gl_FragColor=vec4(vec3(s/max(w,1e-3)),1.);}`, { tD: V(null), nr: V(.1), fr: V(900), m: V(null), d: V(new THREE.Vector2()) });
    this.mDn = mat(`varying vec2 u;uniform sampler2D m;uniform vec2 px;uniform float th;void main(){vec3 c=texture2D(m,u+px*vec2(-.5,-.5)).rgb+texture2D(m,u+px*vec2(.5,-.5)).rgb+texture2D(m,u+px*vec2(-.5,.5)).rgb+texture2D(m,u+px*vec2(.5,.5)).rgb;c=min(c*.25,vec3(24.));if(th>0.){float l=max(c.r,max(c.g,c.b));c*=max(0.,l-th)/max(l,1e-3);}gl_FragColor=vec4(c,1.);}`, { m: V(null), px: V(new THREE.Vector2()), th: V(0) });
    this.mUp = mat(`varying vec2 u;uniform sampler2D m;uniform vec2 px;uniform float k;void main(){vec3 c=texture2D(m,u).rgb*4.;c+=(texture2D(m,u+px*vec2(1,0)).rgb+texture2D(m,u-px*vec2(1,0)).rgb+texture2D(m,u+px*vec2(0,1)).rgb+texture2D(m,u-px*vec2(0,1)).rgb)*2.;c+=texture2D(m,u+px).rgb+texture2D(m,u-px).rgb+texture2D(m,u+px*vec2(1,-1)).rgb+texture2D(m,u+px*vec2(-1,1)).rgb;gl_FragColor=vec4(c/16.*k,1.);}`, { m: V(null), px: V(new THREE.Vector2()), k: V(1) }, { blending: THREE.AdditiveBlending, transparent: true });
    // lens blur: far background only, so the players in front always stay sharp
    this.mBk = mat(`varying vec2 u;${DEP}uniform sampler2D m;uniform vec2 px;uniform float foc,bl;float coc(float z){return clamp((z-foc*1.12)/z,0.,1.)*bl;}
void main(){float c=coc(lin(u));vec3 s=texture2D(m,u).rgb;float w=1.;if(c>.4)for(int i=0;i<20;i++){float f=sqrt((float(i)+.5)/20.),g=float(i)*2.39996;vec2 q=u+vec2(cos(g),sin(g))*f*c*px;float k=smoothstep(0.,.5,coc(lin(q))/max(c,.01));vec3 t=min(texture2D(m,q).rgb,vec3(6.));s+=t*k;w+=k;}gl_FragColor=vec4(s/w,c);}`, { tD: V(null), nr: V(.1), fr: V(900), m: V(null), px: V(new THREE.Vector2()), foc: V(20), bl: V(0) });
    this.mF = mat(`varying vec2 u;uniform sampler2D m,ao,gl,bk;uniform vec2 px;uniform float ex,kg,ka,kb,t,vg;uniform vec3 wb;
vec3 aces(vec3 x){const mat3 a=mat3(.59719,.07600,.02840,.35458,.90834,.13383,.04823,.01566,.83777),b=mat3(1.60475,-.10208,-.00327,-.53108,1.10813,-.07276,-.07367,-.00605,1.07602);x=a*x;x=(x*(x+.0245786)-.000090537)/(x*(.983729*x+.4329510)+.238081);return clamp(b*x,0.,1.);}
void main(){vec3 c=texture2D(m,u).rgb;
if(kb>0.){vec4 b=texture2D(bk,u);c=mix(c,b.rgb,smoothstep(.4,1.4,b.a));}
if(ka>0.){float o=mix(1.,texture2D(ao,u).r,ka);c*=mix(vec3(o),vec3(1.),.12*vec3(1.,.6,.4)*(1.-o)+0.);}
c+=texture2D(gl,u).rgb*kg;c*=wb*ex;vec2 q=u-.5;c*=1.-dot(q,q)*vg;c=aces(c*1.02);
float l=dot(c,vec3(.2126,.7152,.0722));c=clamp(mix(vec3(l),c,1.16),0.,1.);c=mix(c,c*c*(3.-2.*c),.24);
c=mix(c*12.92,1.055*pow(max(c,vec3(1e-5)),vec3(1./2.4))-.055,step(.0031308,c));float n=fract(52.9829189*fract(dot(gl_FragCoord.xy+t*61.,vec2(.06711056,.00583715))))-.5;gl_FragColor=vec4(c+n*.012,1.);}`, { m: V(null), ao: V(null), gl: V(null), bk: V(null), px: V(new THREE.Vector2()), ex: V(1), kg: V(.10), ka: V(1), kb: V(0), t: V(0), vg: V(.55), wb: V(this.warm) });
    // smooths edges left jagged by the lens blur
    this.mAA = mat(`varying vec2 u;uniform sampler2D m;uniform vec2 px;float L(vec3 c){return dot(c,vec3(.299,.587,.114));}
void main(){vec3 c=texture2D(m,u).rgb;float M=L(c),a=L(texture2D(m,u+px*vec2(-1,-1)).rgb),b=L(texture2D(m,u+px*vec2(1,-1)).rgb),d=L(texture2D(m,u+px*vec2(-1,1)).rgb),e=L(texture2D(m,u+px*vec2(1,1)).rgb);float lo=min(M,min(min(a,b),min(d,e))),hi=max(M,max(max(a,b),max(d,e)));
// crispness: lift each pixel away from its neighbours, less where contrast is already high, and never past them
vec3 n=texture2D(m,u+vec2(0.,px.y)).rgb,s=texture2D(m,u-vec2(0.,px.y)).rgb,w=texture2D(m,u-vec2(px.x,0.)).rgb,o=texture2D(m,u+vec2(px.x,0.)).rgb;vec3 mn=min(c,min(min(n,s),min(w,o))),mx=max(c,max(max(n,s),max(w,o)));vec3 am=sqrt(clamp(min(mn,1.-mx)/max(mx,1e-3),0.,1.))*-.17;vec3 k2=clamp((c+(n+s+w+o)*am)/(1.+4.*am),mn*.92,mx*1.06+.004);
if(hi-lo<max(.10,hi*.22)){gl_FragColor=vec4(k2,1.);return;}vec2 g=vec2(-((a+b)-(d+e)),(a+d)-(b+e));float k=max((a+b+d+e)*.03125,.0078);g=clamp(g/(min(abs(g.x),abs(g.y))+k),-8.,8.)*px;
vec3 A=.5*(texture2D(m,u+g*(1./3.-.5)).rgb+texture2D(m,u+g*(2./3.-.5)).rgb),B=A*.5+.25*(texture2D(m,u-g*.5).rgb+texture2D(m,u+g*.5).rgb);float l=L(B);gl_FragColor=vec4(l<lo||l>hi?A:B,1.);}`, { m: V(null), px: V(new THREE.Vector2()) });
  }
  free() { for (const k of ['A', 'F', 'ao', 'ab', 'bk', ...'01234'.split('').map(i => 'b' + i)]) { this[k]?.dispose(); this[k] = null; } }
  size(w, h, q) { // q 0 off, 1 light, 2 full
    this.on = this.ok && q > 0; if (!this.ok) return; const key = [w, h, q].join(); if (key === this.key) return; this.key = key; this.free(); if (!this.on) return; this.lv = q; this.w = w; this.h = h; const o = { type: THREE.HalfFloatType, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter, depthBuffer: false }; const rt = (a, b, x = {}) => new THREE.WebGLRenderTarget(Math.max(2, a >> 0), Math.max(2, b >> 0), { ...o, ...x });
    this.A = rt(w, h, { depthBuffer: true, samples: 4 }); this.A.depthTexture = new THREE.DepthTexture(w, h, THREE.UnsignedIntType); this.A.depthTexture.minFilter = this.A.depthTexture.magFilter = THREE.NearestFilter; this.F = rt(w, h, { type: THREE.UnsignedByteType }); const hw = w / 2, hh = h / 2; if (q > 1) { this.ao = rt(hw, hh, { type: THREE.UnsignedByteType }); this.ab = rt(hw, hh, { type: THREE.UnsignedByteType }); } this.bk = rt(hw, hh); for (let i = 0; i < 5; i++) this['b' + i] = rt(w / (2 << i), h / (2 << i));
  }
  pass(m, t) { this.q.material = m; this.r.setRenderTarget(t); this.r.render(this.sc, this.cam); }
  render(scene, cam) {
    const r = this.r; if (!this.on) { r.setRenderTarget(null); r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = (this.exp ?? 1) * .74; r.render(scene, cam); return; }
    const tm = r.toneMapping, sh = r.shadowMap.autoUpdate; r.toneMapping = THREE.NoToneMapping; r.setRenderTarget(this.A); r.clear(); r.render(scene, cam); r.shadowMap.autoUpdate = false; const ac = r.autoClear; r.autoClear = false; const w = this.w, h = this.h, D = this.A.depthTexture, N = cam.near, F = cam.far; const dp = m => { const U = m.uniforms; U.tD.value = D; U.nr.value = N; U.fr.value = F; return U; };
    if (this.lv > 1) { let U = dp(this.mAO); U.px.value.set(2 / w, 2 / h); const ty = Math.tan(cam.fov * Math.PI / 360); U.pj.value.set(ty * cam.aspect, ty); this.pass(this.mAO, this.ao); U = dp(this.mAB); U.m.value = this.ao.texture; U.d.value.set(2 / w, 0); this.pass(this.mAB, this.ab); U.m.value = this.ab.texture; U.d.value.set(0, 2 / h); this.pass(this.mAB, this.ao); }
    let src = this.A, U = this.mDn.uniforms; for (let i = 0; i < 5; i++) { const t = this['b' + i]; U.m.value = src.texture; U.px.value.set(1 / src.width, 1 / src.height); U.th.value = i ? 0 : 1.9; this.pass(this.mDn, t); src = t; } U = this.mUp.uniforms; for (let i = 3; i >= 0; i--) { const t = this['b' + i], s = this['b' + (i + 1)]; U.m.value = s.texture; U.px.value.set(1 / s.width, 1 / s.height); U.k.value = .8; this.pass(this.mUp, t); }
    const bl = this.blur * h / 900; if (bl > .5) { U = dp(this.mBk); U.m.value = this.A.texture; U.px.value.set(1 / w, 1 / h); U.foc.value = this.focus; U.bl.value = bl; this.pass(this.mBk, this.bk); }
    U = this.mF.uniforms; U.m.value = this.A.texture; U.ao.value = this.ao?.texture || null; U.gl.value = this.b0.texture; U.bk.value = this.bk.texture; U.px.value.set(1 / w, 1 / h); U.ex.value = this.exp; U.ka.value = this.lv > 1 ? 1 : 0; U.kb.value = bl > .5 ? 1 : 0; U.t.value = (this.t = (this.t + 1) % 64); this.pass(this.mF, this.F); U = this.mAA.uniforms; U.m.value = this.F.texture; U.px.value.set(1 / w, 1 / h); this.pass(this.mAA, null); r.autoClear = ac; r.shadowMap.autoUpdate = sh; r.toneMapping = tm;
  }
}
