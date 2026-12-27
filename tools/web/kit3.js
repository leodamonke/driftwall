// 3D helpers on three.js. The 3D picture is drawn into the 2D canvas of kit.js, so grading and bloom are plain 2D.
import * as THREE from 'three';
import { RoundedBoxGeometry } from './three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { RoomEnvironment } from './three/examples/jsm/environments/RoomEnvironment.js';
export { THREE, RoundedBoxGeometry };
export function stage({ fov = 35, env = 0, w = W * S, h = H * S, aa = true, exposure = 1, shadow = true, tone = THREE.ACESFilmicToneMapping } = {}) {
  const r = new THREE.WebGLRenderer({ antialias: aa, preserveDrawingBuffer: true, powerPreference: 'high-performance' }); r.setPixelRatio(1); r.setSize(w, h, false); r.toneMapping = tone; r.toneMappingExposure = exposure; r.shadowMap.enabled = shadow; r.shadowMap.type = THREE.PCFSoftShadowMap;
  const sc = new THREE.Scene(), cam = new THREE.PerspectiveCamera(fov, W / H, .1, 600); if (env) { const g = new THREE.PMREMGenerator(r); sc.environment = g.fromScene(new RoomEnvironment(), .04).texture; sc.environmentIntensity = env; }
  return { r, sc, cam };
}
export const std = (color, o = {}) => new THREE.MeshPhysicalMaterial({ color, roughness: .6, ...o });
export const add = (p, g, m, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.rotation.set(rx, ry, rz); o.castShadow = o.receiveShadow = true; p.add(o); return o; };
export const group = (p, x = 0, y = 0, z = 0) => { const g = new THREE.Group(); g.position.set(x, y, z); p.add(g); return g; };
export const rb = (w, h, d, r = .1, s = 5) => new RoundedBoxGeometry(w, h, d, s, min(r, w / 2.01, h / 2.01, d / 2.01));
export const cyl = (a, b, h, n = 40) => new THREE.CylinderGeometry(a, b, h, n);
export function sun(sc, x, y, z, color, power, size = 12, map = 4096, soft = 4) { const l = new THREE.DirectionalLight(color, power); l.position.set(x, y, z); l.castShadow = true; l.shadow.mapSize.set(map, map); Object.assign(l.shadow.camera, { left: -size, right: size, top: size, bottom: -size, near: .5, far: 200 }); l.shadow.bias = -.0004; l.shadow.normalBias = .03; l.shadow.radius = soft; sc.add(l, l.target); return l; }
// a cat curled up asleep, breathing; n = breaths in the loop
export function sleepyCat(parent, { fur = '#4b4660', tip = '#f6e7d0', n = 5 } = {}) {
  const g = group(parent), f = std(fur, { roughness: .85, sheen: 1, sheenColor: new THREE.Color('#ffb890'), sheenRoughness: .5 }), t = std(tip, { roughness: .85 }), S1 = new THREE.SphereGeometry(1, 48, 32), ball = (p, m, x, y, z, a, b, c) => { const o = add(p, S1, m, x, y, z); o.scale.set(a, b, c); return o; };
  const body = ball(g, f, 0, .34, 0, .72, .38, .56), hip = ball(g, f, .34, .32, .08, .42, .36, .44), head = group(g, -.56, .33, .40); head.scale.setScalar(1.28); ball(head, f, 0, 0, 0, .30, .245, .27); ball(head, t, -.03, -.08, .19, .13, .09, .10); ball(head, std('#e88a90'), -.03, -.03, .285, .028, .02, .02);
  for (const s of [-1, 1]) { const e = group(head, s * .17, .2, 0); e.rotation.z = -s * .28; add(e, new THREE.ConeGeometry(.095, .2, 24), f).scale.z = .55; const l = add(head, new THREE.TorusGeometry(.05, .011, 8, 20, PI), std('#1a1626'), s * .125 - .02, .035, .245, .1, s * .35, PI); l.castShadow = false; }
  const pts = [[.62, .16, -.1], [.78, .13, .3], [.45, .13, .62], [-.05, .12, .68], [-.3, .11, .62]].map(a => new THREE.Vector3(...a)), tail = add(g, new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 60, .095, 18), f); ball(g, t, -.3, .11, .62, .1, .095, .095); for (const x of [-.5, -.28]) ball(g, t, x - .1, .07, .56, .11, .07, .13);
  const ear = head.children.filter(o => o.isGroup)[1];
  return { g, go(p) { const b = .5 - .5 * w(p, n, .25); body.scale.y = .38 + .022 * b; hip.scale.y = .36 + .014 * b; head.position.y = .33 + .008 * b; ear.rotation.x = -.35 * pow(max(0, w(p, 3, .4)), 40) ; tail.rotation.y = .02 * w(p, 2); } };
}
let tmp; export function show(c, st, { bloom = .5, cut = 1.6, blur = 8 } = {}) {
  st.r.render(st.sc, st.cam); c.drawImage(st.r.domElement, 0, 0, W, H); if (!bloom) return;
  tmp ??= [mk(W / 4, H / 4), mk(W / 16, H / 16)]; const [a, b] = tmp; a.globalCompositeOperation = 'copy'; a.filter = `contrast(${cut * 100}%) brightness(62%)`; a.drawImage(st.r.domElement, 0, 0, W / 4, H / 4); a.filter = 'none';
  c.save(); c.globalCompositeOperation = 'screen'; c.globalAlpha = bloom; c.filter = `blur(${blur * S}px)`; c.drawImage(a.canvas, 0, 0, W, H); c.restore();
}
export const vignette = (c, a = .4, col = '#000000') => { c.fillStyle = rad(c, W / 2, H / 2, 1180, [0, A(col, 0)], [.6, A(col, 0)], [1, A(col, a)]); c.fillRect(0, 0, W, H); };
