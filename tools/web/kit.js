// 2D backgrounds. A page sets window.scene(c, p): p runs 0→1 and every motion is a whole number of turns, so the end is the start.
const W = 1920, H = 1080, TAU = Math.PI * 2, { sin, cos, abs, floor, min, max, PI, sqrt, pow, hypot, atan2 } = Math;
const clamp = (x, a = 0, b = 1) => min(b, max(a, x)), lerp = (a, b, u) => a + (b - a) * u, ss = (a, b, x) => { x = clamp((x - a) / (b - a)); return x * x * (3 - 2 * x); };
const hash = i => { const x = sin(i * 127.1 + 311.7) * 43758.5453; return x - floor(x); }, wrap = x => ((x % 1) + 1) % 1;
const w = (p, n = 1, o = 0) => sin((p * n + o) * TAU);                                     // n must be whole
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)), A = (h, a) => `rgba(${rgb(h)},${a})`;
const mix = (a, b, u) => { a = rgb(a); b = rgb(b); return '#' + a.map((v, i) => Math.round(lerp(v, b[i], clamp(u))).toString(16).padStart(2, '0')).join(''); };
const canvas = document.createElement('canvas'), Q = new URLSearchParams(location.search), S = +(Q.get('s') || 1); canvas.width = W * S; canvas.height = H * S; document.body.append(canvas);
const ctx = canvas.getContext('2d'); document.body.style.cssText = 'margin:0;background:#000'; canvas.style.width = '100vw';
const mk = (w, h) => { const c = document.createElement('canvas'); c.width = Math.ceil(w); c.height = Math.ceil(h); return c.getContext('2d'); };
const lin = (c, x0, y0, x1, y1, ...s) => { const g = c.createLinearGradient(x0, y0, x1, y1); s.forEach((v, i) => Array.isArray(v) ? g.addColorStop(v[0], v[1]) : g.addColorStop(i / (s.length - 1), v)); return g; };
const rad = (c, x, y, r, ...s) => { const g = c.createRadialGradient(x, y, 0, x, y, r); s.forEach((v, i) => Array.isArray(v) ? g.addColorStop(v[0], v[1]) : g.addColorStop(i / (s.length - 1), v)); return g; };
const fill = (c, f, path) => { c.fillStyle = f; c.beginPath(); path(c); c.fill(); }, stroke = (c, s, w, path) => { c.strokeStyle = s; c.lineWidth = w; c.lineCap = c.lineJoin = 'round'; c.beginPath(); path(c); c.stroke(); };
const cir = (c, x, y, r, f) => { if (r > 0) fill(c, f, c => c.arc(x, y, r, 0, TAU)); }, ell = (c, x, y, a, b, f, rot = 0) => { if (a > 0 && b > 0) fill(c, f, c => c.ellipse(x, y, a, b, rot, 0, TAU)); };
const box = (c, x, y, w, h, r, f) => fill(c, f, c => c.roundRect(x, y, w, h, r)), poly = (c, f, ...p) => fill(c, f, c => { p.forEach((q, i) => i ? c.lineTo(...q) : c.moveTo(...q)); c.closePath(); });
const at = (c, x, y, r, s, f) => { c.save(); c.translate(x, y); if (r) c.rotate(r); if (Array.isArray(s)) c.scale(...s); else if (s !== 1) c.scale(s, s); f(c); c.restore(); };
const clip = (c, path, f) => { c.save(); c.beginPath(); path(c); c.clip(); f(c); c.restore(); };
const glow = (c, x, y, r, h, a = 1) => { c.save(); c.globalCompositeOperation = 'lighter'; c.fillStyle = rad(c, x, y, r, [0, A(h, a)], [0.25, A(h, a * 0.42)], [0.6, A(h, a * 0.1)], [1, A(h, 0)]); c.fillRect(x - r, y - r, 2 * r, 2 * r); c.restore(); };
const blink = (p, times, secs = LOOP) => 1 - 0.92 * max(...times.map(t => { let d = abs(wrap(p - t + 0.5) - 0.5) * secs; return 1 - ss(0.03, 0.12, d); }));
const LOOP = 20;
window.draw = p => { ctx.setTransform(S, 0, 0, S, 0, 0); ctx.clearRect(0, 0, W, H); scene(ctx, p); };
window.addEventListener('load', async () => { await document.fonts.ready; if (window.setup) await setup(); window.ready = true; if (!Q.has('render')) { const t0 = performance.now(); (function f() { draw(((performance.now() - t0) / 1000 / LOOP) % 1); requestAnimationFrame(f); })(); } });
