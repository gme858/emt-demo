/* Vietos plano skaičiavimai: atstumai, keliai, išdėstymas, gaisrinė sauga, pacientų eilės, ženklų kiekiai. Be lango ir be tekstų.
   Planas (mission_plans.doc), matmenys metrais, y didėja žemyn:
   { v: 1, w, h – brėžinio plotas; poly – teritorijos kampai [[x, y]]; ob – kliūtys {id, n, k: bld|tree|wet, x, y, w, h};
     items – ką reikia sudėti; o – kas jau padėta {id, n, k, x, y, w, h, d – durų pusė n|e|s|w, hh – aukštis, beds, load – W, src – generatorius, kw, cap – litrai, wat, grey – can|pipe, cold – tik šaltuoju metu, role, grp – sujungtos palapinės, at – prie ko statyti, ax, ay – pageidaujama vieta 0–1};
     ext – priemonės {id, t, x, y}; gates – išėjimai {id, n, x, y, r: in|out|iso}; meets – susitikimo vietos; bg – nuotraukos fonas {id, x, y, w, on}; set – nustatymai }
   Komandos rinkinys (plan_kits.data[kind]): { items, more – papildomi daiktai su qty, stock – turimas priemonių kiekis, people, fence – tvoros metrai, examples: [{ id, n, doc }] }. */
window.PLANAI = (() => {
  const TENT = 'tent', FIRE = ['gen', 'fuel', 'waste'];
  const solid = o => !['car', 'area', 'light', 'post'].includes(o.k), hot = o => FIRE.includes(o.k) || o.role === 'kitchen', wc = o => o.k === 'wash' && o.role !== 'sh';
  const same = (a, t) => a === t || a === 'sc' && (t === 'sm' || t === 'co');   // kombinuotas detektorius atstoja abu
  const copy = x => JSON.parse(JSON.stringify(x)), uid = () => 'n' + crypto.getRandomValues(new Uint32Array(2)).reduce((a, x) => a + x.toString(36), '');
  const bare = n => n.replace(/\s*\(.*\)$/, '').replace(/\s+(\d+|I{1,3})$/, '');

  /* ---------- geometrija ---------- */
  const gap = (a, b) => Math.hypot(Math.max(a.x - (b.x + (b.w || 0)), b.x - (a.x + (a.w || 0)), 0), Math.max(a.y - (b.y + (b.h || 0)), b.y - (a.y + (a.h || 0)), 0));
  const mid = o => [o.x + (o.w || 0) / 2, o.y + (o.h || 0) / 2];
  const near = (a, b) => { const ax = (p, q, r, s) => q < r ? [q, r] : s < p ? [p, s] : [(Math.max(p, r) + Math.min(q, s)) / 2, (Math.max(p, r) + Math.min(q, s)) / 2], X = ax(a.x, a.x + a.w, b.x, b.x + b.w), Y = ax(a.y, a.y + a.h, b.y, b.y + b.h); return [X[0], Y[0], X[1], Y[1]]; };
  const door = (o, g, d = o.d) => { const [cx, cy] = mid(o); return d === 'n' ? [cx, o.y - g] : d === 's' ? [cx, o.y + o.h + g] : d === 'w' ? [o.x - g, cy] : d === 'e' ? [o.x + o.w + g, cy] : [cx, cy]; };
  const len = q => q.reduce((L, a, i) => i ? L + Math.hypot(a[0] - q[i - 1][0], a[1] - q[i - 1][1]) : 0, 0);
  const inPoly = (p, x, y) => { let c = false; for (let i = 0, j = p.length - 1; i < p.length; j = i++) { const [a, b] = p[i], [d, e] = p[j]; if ((b > y) !== (e > y) && x < (d - a) * (y - b) / (e - b) + a) c = !c; } return c; };
  const inside = (p, o) => {
    if (p.length < 3) return false;
    const e = .05, nx = Math.max(1, Math.ceil(o.w)), ny = Math.max(1, Math.ceil(o.h));
    for (let i = 0; i <= nx; i++) for (const y of [o.y + e, o.y + o.h - e]) if (!inPoly(p, o.x + e + (o.w - 2 * e) * i / nx, y)) return false;
    for (let i = 0; i <= ny; i++) for (const x of [o.x + e, o.x + o.w - e]) if (!inPoly(p, x, o.y + e + (o.h - 2 * e) * i / ny)) return false;
    return !p.some(q => q[0] > o.x + e && q[0] < o.x + o.w - e && q[1] > o.y + e && q[1] < o.y + o.h - e);
  };
  const snap = (p, x, y) => { let r = null; p.forEach((a, i) => { const b = p[(i + 1) % p.length], dx = b[0] - a[0], dy = b[1] - a[1], t = Math.min(1, Math.max(0, ((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy || 1))), q = [a[0] + t * dx, a[1] + t * dy], d = Math.hypot(q[0] - x, q[1] - y); if (!r || d < r[0]) r = [d, q]; }); return r ? r[1] : [x, y]; };
  const box = p => { const xs = p.map(q => q[0]), ys = p.map(q => q[1]); return [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)]; };
  const area = p => Math.abs(p.reduce((A, a, i) => { const b = p[(i + 1) % p.length]; return A + a[0] * b[1] - b[0] * a[1]; }, 0)) / 2;
  const fence = p => len([...p, p[0]]);
  const cross = (A, B) => {
    const out = [];
    for (const a of A) for (const b of B) for (let i = 1; i < a.length; i++) for (let j = 1; j < b.length; j++) {
      const [p1, p2, q1, q2] = [a[i - 1], a[i], b[j - 1], b[j]], dx = p2[0] - p1[0], dy = p2[1] - p1[1], ex = q2[0] - q1[0], ey = q2[1] - q1[1], D = dx * ey - dy * ex;
      if (Math.abs(D) < 1e-9) continue;
      const t = ((q1[0] - p1[0]) * ey - (q1[1] - p1[1]) * ex) / D, u = ((q1[0] - p1[0]) * dy - (q1[1] - p1[1]) * dx) / D;
      if (t >= 0 && t <= 1 && u >= 0 && u <= 1) { const c = [p1[0] + t * dx, p1[1] + t * dy]; if (!out.some(o => Math.hypot(o[0] - c[0], o[1] - c[1]) < 1.2)) out.push(c); }
    }
    return out;
  };

  /* ---------- trumpiausi praeinami keliai nuo pradžios taškų, apeinant daiktus, kliūtis ir teritorijos ribą ---------- */
  const S = .5;
  let ground = ['', null];
  function groundOf(p, W, H) {
    const key = JSON.stringify([p.poly, p.ob, W, H]); if (ground[0] === key) return ground[1];
    const bl = new Uint8Array(W * H);
    for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) {
      const x = (i + .5) * S, y = (j + .5) * S; let bad = false;
      if (p.poly.length > 2 && !inPoly(p.poly, x, y)) { const q = snap(p.poly, x, y); bad = Math.hypot(q[0] - x, q[1] - y) > .4; }
      if (bad || p.ob.some(o => x > o.x - .3 && x < o.x + o.w + .3 && y > o.y - .3 && y < o.y + o.h + .3)) bl[j * W + i] = 1;
    }
    ground = [key, bl]; return bl;
  }
  function field(p, starts, skip = []) {
    const W = Math.ceil(p.w / S), H = Math.ceil(p.h / S), N = W * H, bl = groundOf(p, W, H).slice();
    for (const o of p.o) {
      if (!solid(o) || skip.includes(o.id)) continue;
      const m = .45, x0 = Math.max(0, Math.floor((o.x - m) / S)), x1 = Math.min(W - 1, Math.ceil((o.x + o.w + m) / S)), y0 = Math.max(0, Math.floor((o.y - m) / S)), y1 = Math.min(H - 1, Math.ceil((o.y + o.h + m) / S));
      for (let j = y0; j <= y1; j++) for (let i = x0; i <= x1; i++) { const x = (i + .5) * S, y = (j + .5) * S; if (x > o.x - m && x < o.x + o.w + m && y > o.y - m && y < o.y + o.h + m) bl[j * W + i] = 1; }
    }
    const dist = new Float64Array(N).fill(1e9), prev = new Int32Array(N).fill(-1), own = new Int8Array(N).fill(-1), heap = [];
    const push = (d, c) => { heap.push([d, c]); let i = heap.length - 1; while (i) { const q = (i - 1) >> 1; if (heap[q][0] <= heap[i][0]) break; [heap[q], heap[i]] = [heap[i], heap[q]]; i = q; } };
    const pop = () => { const r = heap[0], l = heap.pop(); if (heap.length) { heap[0] = l; let i = 0; for (;;) { let a = 2 * i + 1; if (a >= heap.length) break; if (a + 1 < heap.length && heap[a + 1][0] < heap[a][0]) a++; if (heap[a][0] >= heap[i][0]) break; [heap[a], heap[i]] = [heap[i], heap[a]]; i = a; } } return r; };
    const cell = (x, y) => Math.min(H - 1, Math.max(0, Math.floor(y / S))) * W + Math.min(W - 1, Math.max(0, Math.floor(x / S)));
    starts.forEach((g, k) => { if (!g) return; const c = cell(g[0], g[1]); dist[c] = 0; own[c] = k; push(0, c); });
    while (heap.length) {
      const [d, c] = pop(); if (d > dist[c]) continue; const x = c % W, y = (c / W) | 0;
      for (let dy = -1; dy < 2; dy++) for (let dx = -1; dx < 2; dx++) {
        if (!dx && !dy) continue; const a = x + dx, b = y + dy; if (a < 0 || b < 0 || a >= W || b >= H) continue;
        const e = b * W + a; if (bl[e] || dx && dy && (bl[y * W + a] || bl[b * W + x])) continue;
        const nd = d + S * (dx && dy ? 1.41421 : 1); if (nd < dist[e] - 1e-9) { dist[e] = nd; prev[e] = c; own[e] = own[c]; push(nd, e); }
      }
    }
    const P = c => [(c % W + .5) * S, (((c / W) | 0) + .5) * S];
    const clear = (a, b) => { const n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / .2); for (let i = 0; i <= n; i++) if (bl[cell(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)]) return false; return true; };
    const out = (x, y) => x < 0 || y < 0 || x > p.w || y > p.h, at = (x, y) => out(x, y) ? 1e9 : dist[cell(x, y)];
    const from = (x, y) => { if (at(x, y) > 1e8) return null; const c = cell(x, y), raw = []; let q = c; while (q >= 0) { raw.push(P(q)); q = prev[q]; } raw.push(starts[own[c]]); const pts = [raw[0]]; let i = 0; while (i < raw.length - 1) { let j = raw.length - 1; while (j > i + 1 && !clear(raw[i], raw[j])) j--; pts.push(raw[j]); i = j; } return { pts, own: own[c] }; };
    /* linija iki daikto krašto: kabelis ar žarna */
    const attach = o => {
      let b = null; const [cx, cy] = mid(o), g = .8;
      for (const q of [[cx, o.y - g, cx, o.y], [cx, o.y + o.h + g, cx, o.y + o.h], [o.x - g, cy, o.x, cy], [o.x + o.w + g, cy, o.x + o.w, cy], [o.x + .3, o.y - g, o.x + .3, o.y], [o.x + o.w - .3, o.y - g, o.x + o.w - .3, o.y], [o.x + .3, o.y + o.h + g, o.x + .3, o.y + o.h], [o.x + o.w - .3, o.y + o.h + g, o.x + o.w - .3, o.y + o.h]]) { const d = at(q[0], q[1]); if (d < 1e8 && (!b || d < b[0])) b = [d, q]; }
      return b && [[b[1][2], b[1][3]], ...from(b[1][0], b[1][1]).pts];
    };
    return { at, from, attach, blocked: (x, y) => out(x, y) || !!bl[cell(x, y)] };
  }

  /* ---------- išdėstymas ---------- */
  const height = (p, o) => o.hh || p.set.hh, both = (a, b, f) => f(a, b) || f(b, a);
  const need = (p, a, b) => a.k === 'area' || b.k === 'area' ? .5 : a.k === TENT && b.k === TENT ? (a.grp && a.grp === b.grp ? 0 : 2 * Math.max(height(p, a), height(p, b)))
    : both(a, b, (x, y) => x.beds && hot(y)) ? p.set.fire : both(a, b, (x, y) => x.at === y.id) ? .6 : 1;
  const apart = (p, a, b) => both(a, b, (x, y) => x.beds && hot(y)) ? Math.max(need(p, a, b), p.set.fire) : need(p, a, b);
  function exitsFor(p, kind) {
    const [x0, y0, x1, y1] = box(p.poly), r = kind === 'clinic' ? ['in', 'out'] : ['out', 'out'];
    return [['A', x0 + (x1 - x0) * .3, y0 - 3], ['B', x0 + (x1 - x0) * .35, y1 + 3]].map(([n, x, y], i) => { const q = snap(p.poly, x, y); return { id: 'g' + n, n, x: q[0], y: q[1], r: r[i] }; });
  }
  const meetFor = (p, g, n) => { const [x0, y0, x1, y1] = box(p.poly), dx = g.x - (x0 + x1) / 2, dy = g.y - (y0 + y1) / 2, f = 4.5, side = Math.abs(dx) / (x1 - x0) > Math.abs(dy) / (y1 - y0), lim = (v, m) => Math.min(m - 1.5, Math.max(1.5, v)); return { id: uid(), n: 'S' + n, x: lim(g.x + (side ? Math.sign(dx) * f : 0), p.w), y: lim(g.y + (side ? 0 : Math.sign(dy) * f), p.h) }; };
  /* durys į tą pusę, iš kurios trumpiausia iki išėjimo */
  function doors(p, all) {
    const F = field(p, p.gates.map(g => [g.x, g.y]));
    for (const o of p.o) if ((o.k === TENT || o.k === 'wash') && (all || !o.d)) { let b = null; for (const d of ['s', 'n', 'e', 'w']) { const q = door(o, .8, d), L = F.at(q[0], q[1]); if (!b || L < b[0] - .01) b = [L, d]; } o.d = b[1]; }
  }
  function power(p) {   // apkrovos paskirstomos generatoriams, kuriuose lieka daugiausia laisvos galios
    const gens = p.o.filter(o => o.k === 'gen').map(g => ({ g, left: g.kw * 1000 })); if (!gens.length) return;
    for (const o of p.o.filter(o => o.load).sort((a, b) => b.load - a.load)) { gens.sort((a, b) => b.left - a.left); o.src = gens[0].g.id; gens[0].left -= o.load; }
  }
  const numberGens = p => { let n = Math.max(0, ...p.o.filter(o => o.k === 'gen').map(o => o.no || 0)); for (const o of p.o) if (o.k === 'gen' && !o.no) o.no = ++n; };
  function auto(p, kind) {
    if (!p.gates.length) p.gates = exitsFor(p, kind);
    if (!p.meets.length) p.meets = p.gates.slice(0, 2).map((g, i) => meetFor(p, g, i + 1));
    const [x0, y0, x1, y1] = box(p.poly), done = [], st = p.w > 45 ? 1 : .5;
    for (const it of p.items) {
      const by = it.at && done.find(d => d.id === it.at); let best = null;
      const want = by ? mid(by) : [x0 + (it.ax ?? .5) * (x1 - x0), y0 + (it.ay ?? .5) * (y1 - y0)], step = by ? .5 : st;
      [[it.w, it.h], [it.h, it.w]].forEach(([w, h], turn) => {
        if (turn && w === h) return;
        for (let y = Math.ceil(y0) + .5; y + h <= y1; y += step) for (let x = Math.ceil(x0) + .5; x + w <= x1; x += step) {
          const c = { ...it, x, y, w, h }, ds = Math.hypot(x + w / 2 - want[0], y + h / 2 - want[1]) + turn * 2;
          if (best && ds >= best[0] || by && gap(by, c) > 1.5 || !done.every(d => gap(d, c) >= apart(p, d, c)) || !p.ob.every(d => gap(d, c) >= 1) || p.gates.some(g => gap(g, c) < 1.5) || !inside(p.poly, c)) continue;
          best = [ds, c];
        }
      });
      if (best) { delete best[1].d; done.push(best[1]); }
    }
    p.o = done; p.ext = []; numberGens(p); doors(p, true); power(p);
  }
  /* laisva vieta naujam daiktui */
  const free = (p, w, h) => { for (let y = 1; y + h < p.h; y++) for (let x = 1; x + w < p.w; x++) { const c = { x, y, w, h }; if (p.o.every(o => gap(o, c) > 1) && p.ob.every(o => gap(o, c) > .5) && p.gates.every(g => gap(g, c) > 2) && inside(p.poly, c)) return [x, y]; } const m = mid({ x: 0, y: 0, w: p.w, h: p.h }); return [Math.round(m[0] - w / 2), Math.round(m[1] - h / 2)]; };
  function layout(p) {
    const out = p.o.filter(o => o.k !== 'car' && !inside(p.poly, o)), hit = p.o.filter(o => p.ob.some(b => gap(o, b) < .01)), over = [], tents = [], fires = [];
    p.o.forEach((a, i) => p.o.slice(i + 1).forEach(b => {
      const d = gap(a, b);
      if (d < .01 && a.k !== 'area' && b.k !== 'area' && !(a.grp && a.grp === b.grp)) over.push([a, b, d]);
      if (a.k === TENT && b.k === TENT && d < need(p, a, b) - .01) tents.push([a, b, d]);
      if (both(a, b, (x, y) => x.beds && hot(y)) && d < p.set.fire - .01) fires.push([a, b, d]);
    }));
    return { out, hit, over, tents, fires, left: p.items.filter(it => !p.o.some(o => o.id === it.id)) };
  }

  /* ---------- gaisrinė sauga ---------- */
  const at0 = (o, e) => gap(o, { x: e.x, y: e.y, w: 0, h: 0 }), has = (p, t, o, r) => p.ext.some(e => same(e.t, t) && at0(o, e) <= r + 1e-6);
  const heated = (p, o) => p.o.some(h => h.k === 'heat' && gap(h, o) <= 2);
  const smokeGap = (p, e) => Math.min(99, ...p.o.filter(o => [TENT, 'fuel', 'gen', 'heat', 'waste'].includes(o.k)).map(o => at0(o, e)), ...p.gates.map(g => Math.hypot(g.x - e.x, g.y - e.y)));
  const corner = (o, i) => { const m = .1; return [[o.x + m, o.y + m], [o.x + o.w - m, o.y + m], [o.x + m, o.y + o.h - m], [o.x + o.w - m, o.y + o.h - m]][i]; };
  function beside(p, o) {
    const g = .75, all = [...p.o, ...p.ob], pts = [...p.ext, ...p.gates];
    return [[o.x - g, o.y + o.h - .4], [o.x + o.w + g, o.y + o.h - .4], [o.x + .5, o.y + o.h + g], [o.x + .5, o.y - g], [o.x + o.w + g, o.y + .4], [o.x - g, o.y + .4], [o.x + o.w - .4, o.y + o.h + g], [o.x + o.w - .4, o.y - g]]
      .find(([x, y]) => inPoly(p.poly, x, y) && pts.every(q => Math.hypot(q.x - x, q.y - y) > 1.2) && all.every(q => q.k === 'area' || x < q.x - .45 || y < q.y - .45 || x > q.x + q.w + .45 || y > q.y + q.h + .45)) || corner(o, 2);
  }
  /* sudeda trūkstamas priemones, bet ne daugiau, negu komanda turi */
  function autoFire(p, stock = {}) {
    const n = t => p.ext.filter(e => e.t === t).length, left = t => stock[t] === undefined || n(t) < stock[t], put = (t, c) => p.ext.push({ id: uid(), t, x: c[0], y: c[1] });
    const by = (t, o, r) => { if (!has(p, t, o, r) && left(t)) put(t, beside(p, o)); }, tents = p.o.filter(o => o.k === TENT), of = k => p.o.filter(o => o.k === k);
    for (const o of tents) { if ((!has(p, 'sm', o, 0) || heated(p, o) && !has(p, 'co', o, 0)) && left('sc')) put('sc', corner(o, 0)); if (o.role === 'kitchen' && !has(p, 'bl', o, 0) && left('bl')) put('bl', corner(o, 3)); }
    for (const o of [...of('fuel'), ...of('heat'), ...tents, ...of('gen')]) by('ext', o, 3);
    for (const o of of('fuel')) { by('sb', o, 2); by('ns', o, 2); }
    if (!n('sa')) { let b = null; for (let y = 1; y < p.h - 1; y++) for (let x = 1; x < p.w - 1; x++) { const d = smokeGap(p, { x, y }); if (d < 5 || b && d >= b[0] || [...p.o, ...p.ob].some(o => at0(o, { x, y }) < 1)) continue; b = [d, x, y]; } if (b) put('sa', [b[1], b[2]]); }
    if (!n('al') && tents[0]) put('al', beside(p, tents[0]));
  }
  function fireChecks(p, kind) {
    const of = k => p.o.filter(o => o.k === k), tents = of(TENT), warm = tents.filter(o => heated(p, o)), fuel = of('fuel'), sa = p.ext.filter(e => e.t === 'sa'), out = [];
    const each = (k, list, t, r) => { if (!list.length) return; const lack = list.filter(o => !has(p, t, o, r)); out.push({ k, ok: !lack.length, lack, all: list.length }); };
    each('smoke', tents, 'sm', 0); each('co', warm, 'co', 0); each('extTent', tents, 'ext', 3); each('extFire', [...of('heat'), ...fuel, ...of('gen')], 'ext', 3); each('blanket', tents.filter(o => o.role === 'kitchen'), 'bl', 0);
    if (fuel.length) out.push({ k: 'fuel', ok: fuel.every(o => has(p, 'sb', o, 2) && has(p, 'ns', o, 2)) }); else if (kind === 'base') out.push({ k: 'fuelSpot', ok: false });
    out.push(sa.length ? { k: 'smoking', ok: sa.every(e => smokeGap(p, e) >= 5) } : { k: 'smokingSpot', ok: false }, { k: 'alarm', ok: p.ext.some(e => e.t === 'al') });
    return out;
  }

  /* ---------- evakuacija, elektra, vanduo ---------- */
  function evac(p, closed = {}) {
    const F = field(p, p.gates.map(g => closed[g.id] ? null : [g.x, g.y]));
    return p.o.filter(o => o.d).map(o => {
      const s = door(o, .8), r = F.from(s[0], s[1]); if (!r) return { o, ok: false, shut: F.blocked(s[0], s[1]) };
      const g = p.gates[r.own], m = [...p.meets].sort((a, b) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(b.x - g.x, b.y - g.y))[0], pts = [door(o, 0), ...r.pts]; if (m) pts.push([m.x, m.y]);
      return { o, ok: true, g, m, pts, L: len(pts) };
    });
  }
  const users = p => p.o.filter(o => o.load && (!o.cold || p.set.cold));
  const cables = p => p.o.filter(g => g.k === 'gen').flatMap(g => { const us = users(p).filter(o => o.src === g.id); if (!us.length) return []; const F = field(p, [mid(g)], [g.id]); return us.map(o => ({ o, g, pts: F.attach(o) })).filter(x => x.pts); });
  const clean = p => p.o.find(o => o.k === 'water') || p.o.find(o => o.k === 'clean'), one = (p, k) => p.o.find(o => o.k === k);
  function pipes(p) {
    const out = [], src = clean(p), raw = one(p, 'raw'), gr = one(p, 'grey'), add = (F, t, o, can) => { const pts = F.attach(o); if (pts) out.push({ t, o, can, pts }); };
    if (src) { const F = field(p, [mid(src)], [src.id]); p.o.filter(o => o.wat).forEach(o => add(F, 'clean', o, o.wat === 'can')); if (raw) add(F, 'raw', raw); }
    if (gr) { const F = field(p, [mid(gr)], [gr.id]); p.o.filter(o => o.grey).forEach(o => add(F, 'grey', o, o.grey === 'can')); }
    return out;
  }

  /* ---------- pacientų srautas ir infekcijų rizikos ---------- */
  const roles = p => { const r = x => p.o.find(o => o.role === x), g = x => p.gates.find(q => q.r === x); return { a: g('in') || p.gates[0], b: g('out') || g('in') || p.gates[0], c: g('iso'), sc: one(p, 'post'), w1: r('wz'), re: r('re'), w2: r('w2'), tr: p.o.filter(o => o.role === 'tr'), ph: r('ph'), iso: r('iso'), wp: r('wp'), wi: r('wi') }; };
  function flow(p) {
    const r = roles(p), out = [], leg = (A, B, t) => { if (!A || !B) return; const pt = o => o.d ? door(o, .8) : mid(o), a = pt(A), b = pt(B), q = field(p, [b]).from(a[0], a[1]); if (!q) return out.push({ A, B, t }); const pts = [A.d ? door(A, 0) : a, ...q.pts, B.d ? door(B, 0) : b]; out.push({ A, B, t, pts, L: len(pts) }); };
    const ch = [r.a, r.sc, r.w1, r.re, r.w2].filter(Boolean); for (let i = 1; i < ch.length; i++) leg(ch[i - 1], ch[i], 'in');
    for (const t of r.tr) { leg(r.w2 || r.re, t, 'in'); leg(t, r.ph || r.b, 'out'); }
    leg(r.ph, r.b, 'out'); if (r.iso) { leg(r.sc || r.re, r.iso, 'sus'); leg(r.iso, r.c || r.b, 'sus'); }
    return out;
  }
  /* kas kur laukia ir kiek: pacientai atvyksta, po vieną registruojami, tada laukia laisvos gydymo vietos. Skaičiuojama be atsitiktinumo */
  const SIM = { n: 50, h: 8, inf: 20, rm: 10, tm: 20, rp: 1, tp: 2, rush: true, iso: 30, m2: 2 };
  function queue(p) {
    const v = { ...SIM, ...p.set.sim }, r = roles(p), H = v.h * 60, q = v.inf / 100, reg = Array(v.rp).fill(0), tr = Array(v.tp).fill(0), is = [0], w1 = [], w2 = [], iso = [], shared = [], ready = []; let last = 0, longest = 0, cnt = 0;
    const serve = (a, t, d) => { let k = 0; a.forEach((x, i) => { if (x < a[k]) k = i; }); const st = Math.max(a[k], t); a[k] = st + d; return st; };
    for (let i = 0; i < v.n; i++) {
      const half = Math.ceil(v.n / 2), t = v.rush && H > 150 ? (i < half ? i / half * 120 : 120 + (i - half) / Math.max(1, v.n - half) * (H - 120)) : i / v.n * H, sus = Math.floor((i + 1) * q + 1e-9) > Math.floor(i * q + 1e-9); if (sus) cnt++;
      if (sus && r.sc && r.iso) { const st = serve(is, t, v.iso); iso.push([t, st + v.iso]); last = Math.max(last, st + v.iso); continue; }
      const st = serve(reg, t, v.rm); w1.push([t, st]);
      if (sus && r.iso) { const e = st + v.rm, g = serve(is, e, v.iso); iso.push([e, g + v.iso]); shared.push([t, e]); last = Math.max(last, g + v.iso); continue; }
      ready.push([st + v.rm, t, sus]);
    }
    ready.sort((a, b) => a[0] - b[0]).forEach(([rd, t, sus]) => { const st = serve(tr, rd, v.tm); w2.push([rd, st]); if (sus) shared.push([t, st]); longest = Math.max(longest, st - rd); last = Math.max(last, st + v.tm); });
    const peak = l => { const e = []; for (const [a, b] of l) if (b > a + 1e-9) e.push([a, 1], [b, -1]); e.sort((a, b) => a[0] - b[0] || a[1] - b[1]); let c = 0, m = 0; for (const x of e) { c += x[1]; m = Math.max(m, c); } return m; }, cap = o => o ? Math.floor(o.w * o.h / v.m2) : 0;
    return { v, p1: peak(w1), p2: peak(w2), pi: peak(iso), ps: peak(shared), sus: cnt, cap1: cap(r.w1), cap2: cap(r.w2), reg: Math.max(0, ...w1.map(x => x[1] - x[0])), doc: longest, over: last - H, hours: shared.reduce((a, x) => a + x[1] - x[0], 0) / 60 };
  }
  function flowCrosses(p, fl) {
    const r = roles(p), legs = t => fl.filter(f => f.t === t && f.pts).map(f => f.pts), nodes = [...p.gates.map(mid), ...p.o.filter(o => o.d).map(o => door(o, .4)), ...[r.sc, r.w1, r.w2].filter(Boolean).map(mid)], far = c => nodes.every(n => Math.hypot(n[0] - c[0], n[1] - c[1]) > 1.6);
    return { sus: cross(legs('sus'), [...legs('in'), ...legs('out')]).filter(far), dir: cross(legs('in'), legs('out')).filter(far) };
  }
  function risks(p, fl) {   // lvl 2 – didelė, 1 – vidutinė
    const r = roles(p), x = flowCrosses(p, fl), s = queue(p), hw = o => !!o && p.ext.some(e => e.t === 'hw' && at0(o, e) <= 3), out = [], add = (k, lvl, ok, v = {}) => out.push({ k, ok, lvl: ok ? 0 : lvl, ...v });
    const d = r.iso ? Math.min(99, ...[r.w1, r.w2, r.re, r.ph, ...r.tr].filter(Boolean).map(o => gap(r.iso, o))) : 0;
    const miss = [['in', r.sc || r.a], ['wc', r.wp]].filter(q => q[1] && !hw(q[1])).map(q => q[0]).concat(r.tr.some(hw) ? [] : ['tr'], r.iso && !hw(r.iso) ? ['iso'] : []);
    add('screen', 2, !!r.sc); add('iso', 2, !!r.iso);
    if (r.iso) { add('susCross', 2, !x.sus.length, { n: x.sus.length }); add('isoExit', 1, !!r.c); add('isoFar', 1, d >= 5, { d }); }
    add('isoWc', 2, !!r.wi); add('oneWay', 1, !x.dir.length, { n: x.dir.length }); add('wait2', 1, !!r.w2); add('hands', 1, !miss.length, { miss });
    add(s.p1 > s.cap1 ? 'fit1' : 'fit2', 1, s.p1 <= s.cap1 && (!r.w2 || s.p2 <= s.cap2), { s }); add('waste', 1, !!one(p, 'waste'));
    const lost = fl.filter(f => !f.pts); if (lost.length) add('path', 2, false, { lost });
    return out.sort((a, b) => b.lvl - a.lvl);
  }

  /* ---------- ženklai: kokių ir kiek reikia pagal planą ---------- */
  function signs(p, kind, fl) {
    const L = [], cl = kind === 'clinic', c = f => p.o.filter(f).length, k = x => c(o => o.k === x), ext = t => p.ext.filter(e => e.t === t).length, add = (id, g, q, why, tone, pic, size = 'A4', v = {}) => { if (q > 0) L.push({ id, g, q, why, tone, pic, size, ...v }); };
    const names = new Map(); for (const o of p.o) if ([TENT, 'wash', 'area', 'post', 'waste'].includes(o.k)) { const n = bare(o.n); names.set(n, [(names.get(n)?.[0] || 0) + 1, o]); }
    for (const [n, [q, o]] of names) add('n:' + n, 'names', q, q > 1 ? 'each' : 'door', 'name', o.k === 'wash' ? 'drop' : o.k === 'waste' ? 'bin' : cl && o.role ? 'plus' : 'home', 'A3', { name: n });
    if (cl) {
      const n = t => fl.filter(f => f.t === t && f.pts).reduce((a, f) => a + Math.max(1, Math.round(f.L / 10)), 0);
      add('in', 'move', n('in'), 'per10', 'must', 'arrow'); add('out', 'move', n('out'), 'per10', 'go', 'arrow'); add('sus', 'move', n('sus'), 'per10', 'warn', 'arrow'); add('sick', 'move', 1 + c(o => ['wz', 'w2'].includes(o.role)), 'sick', 'warn', 'mask', 'A3');
    } else add('dir', 'move', p.gates.length * 2, 'gate2', 'go', 'arrow');
    add('exit', 'move', cl ? Math.max(1, p.gates.filter(g => g.r !== 'in').length) : p.gates.length, 'gate', 'go', 'run', 'A3'); add('meet', 'move', Math.max(1, p.meets.length), p.meets.length ? 'spot' : 'noMeet', 'go', 'meet', 'A3');
    add('ext', 'safe', ext('ext') || k(TENT), ext('ext') ? 'spot' : 'noExt', 'no', 'ext'); add('fuel', 'safe', k('fuel') + k('gen'), 'fuel', 'no', 'fire'); add('smoke', 'safe', ext('sa'), 'spot', 'name', 'fire');
    add('staff', 'safe', cl ? Math.max(1, c(o => o.role === 'wd')) + k('gen') : p.gates.length, cl ? 'staff' : 'gate', 'no', 'no'); add('gun', 'safe', cl ? 1 : p.gates.length, 'entry', 'no', 'no');
    add('hand', 'clean', Math.max(ext('hw'), c(wc) + (cl ? 1 : c(o => o.role === 'kitchen'))), 'hand', 'must', 'drop'); add('drink', 'clean', k('water') + k('clean'), 'tap', 'must', 'drop'); add('raw', 'clean', k('raw') + k('grey'), 'tap', 'no', 'drop');
    if (cl) { add('mw', 'clean', Math.max(1, k('waste')), 'spot', 'warn', 'bin'); add('isoIn', 'clean', c(o => ['iso', 'wi'].includes(o.role)), 'isoIn', 'warn', 'mask', 'A3'); }
    return L;
  }

  /* ---------- naujas planas ---------- */
  /* bendras rinkinys, kai komanda savojo neturi; skaičiai – pavyzdiniai */
  const I = (n, k, w, h, ax, ay, o) => ({ id: 'i' + n, n, k, w, h, ax, ay, ...o }), E = o => ({ load: 200, ...o });
  const KIT = {
    base: { people: 24, items: [I('Atliekos', 'waste', 3, 3, 1, 0), I('Kuras', 'fuel', 3, 2, .85, 0), I('Generatorius 1', 'gen', 1.4, 2, .68, 0, { kw: 5 }), I('Generatorius 2', 'gen', 1.4, 2, .6, 0, { kw: 5 }), ...[0, 1, 2, 3].map(i => I('Miegamoji ' + (i + 1), TENT, 4, 6, i * .22, 1, E({ beds: 6 }))), I('Štabas', TENT, 6, 4, 0, 0, E({ load: 1000 })), I('Sandėlis', TENT, 6, 4, .3, 0, E({ load: 100 })), I('Virtuvė', TENT, 6, 4, .45, .3, E({ role: 'kitchen', load: 2500, wat: 'can', grey: 'can' })), I('Med. palapinė', TENT, 6, 4, 0, .35, E({ load: 1000, wat: 'can' })), I('Tualetai', 'wash', 6, 5, 1, .4, { wat: 'pipe', grey: 'pipe', role: 'wc' }), I('Dušai', 'wash', 6, 5, 1, .75, { role: 'sh', load: 3000, wat: 'pipe', grey: 'pipe' }), I('Vanduo', 'water', 3, 3, 1, 1, { cap: 2000, load: 500 }), I('Nuotekos', 'grey', 2.4, 1.4, 1, .55, { cap: 1000 })] },
    clinic: { items: [I('Izoliacija', TENT, 3, 3, 0, .3, E({ role: 'iso', wat: 'can' })), I('Atranka', 'post', 1.6, 1.6, .3, 0), I('Laukiamasis', 'area', 6, 5, .5, .1, { role: 'wz' }), I('Registracija', TENT, 6, 3, .9, .05, E({ role: 're', wat: 'can' })), I('Laukia gydytojo', 'area', 5, 5, .95, .4, { role: 'w2' }), I('Gydymas 1', TENT, 6, 3, .95, .75, E({ role: 'tr', wat: 'can' })), I('Gydymas 2', TENT, 6, 3, .7, 1, E({ role: 'tr', wat: 'can' })), I('Vaistinė', TENT, 6, 3, .4, .8, E({ role: 'ph' })), I('Izoliacijos tualetas', 'wash', 1.6, 1.6, 0, .55, { role: 'wi' }), I('Tualetai pacientams', 'wash', 2.7, 2.6, .6, .45, { role: 'wp', wat: 'can' }), I('Tualetas komandai', 'wash', 1.6, 1.6, 1, 1, { role: 'wd' }), I('Med. atliekos', 'waste', 2, 2, 0, 1), I('Vandens kanistrai', 'clean', 1.6, 1.1, .5, .6, { cap: 250 }), I('Generatorius 1', 'gen', 1.2, 1, 1, 0, { kw: 2 })] },
  };
  const SIZE = { base: [60, 48], clinic: [40, 34] };
  const SHAPE = { rect: [[0, 0], [1, 0], [1, 1], [0, 1]], ell: [[0, 0], [1, 0], [1, .5], [.62, .5], [.62, 1], [0, 1]], strip: [[0, .25], [1, .12], [1, .75], [0, .88]] };
  const shape = (kind, name) => { const [w, h] = SIZE[kind], m = 6; return SHAPE[name].map(([x, y]) => [m + x * (w - 2 * m), m + y * (h - 2 * m)].map(v => Math.round(v * 2) / 2)); };
  const kitOf = (kits, kind) => ({ ...KIT[kind], ...kits?.[kind] });
  function fresh(kind, kit) { const [w, h] = SIZE[kind]; return { v: 1, w, h, poly: shape(kind, 'rect'), ob: [], items: copy(kit.items), o: [], ext: [], gates: [], meets: [], bg: null, set: { hh: 2.5, fire: 10, people: kit.people || 24, norm: 55, per: 5, cold: false, sim: { ...SIM } } }; }
  /* pavyzdys ar senesnis įrašas gali neturėti visų laukų */
  function whole(doc, kind, kit) { const f = fresh(kind, kit); return { ...f, ...copy(doc), items: copy(doc.items || doc.o || []), set: { ...f.set, ...doc.set, sim: { ...SIM, ...doc.set?.sim } } }; }

  return { solid, hot, wc, same, copy, uid, bare, gap, mid, near, door, len, inPoly, inside, snap, box, area, fence, cross, field, need, exitsFor, meetFor, doors, power, numberGens, auto, free, layout, has, heated, smokeGap, corner, beside, autoFire, fireChecks, evac, users, cables, clean, one, pipes, roles, flow, SIM, queue, flowCrosses, risks, signs, KIT, SIZE, shape, kitOf, fresh, whole };
})();
