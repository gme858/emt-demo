/* Minčių žemėlapis projekto eigos lange. Medis ateina iš duomenų bazės (project_board, eilutė „map“):
   [pavadinimas, būsena, aprašymas, [vaikai], [susijusių pavadinimai]] */
(() => {
const BUSENOS = { v: ['Veikia', 'live'], d: ['Veikia DEMO', 'indemo'], m: ['Yra maketas ar prototipas', 'mock'], n: ['Poreikis', 'plan'], i: ['Claude siūlymas', 'later'] };
const COLORS = ['#7a3fc2', '#525c6b', '#0b57d0', '#b3261e', '#8a5300', '#b0176e', '#00707e', '#0b7040', '#5a6300'];
const leaves = a => a[3]?.length ? a[3].flatMap(leaves) : [a];
window.ZEMELAPIO_BUSENOS = BUSENOS;
window.ZEMELAPIO_LAPAI = leaves;

window.ZEMELAPIS = (host, tree, start) => {
  const all = [], byName = new Map(), make = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
  const node = (a, parent, i) => {
    const o = { name: a[0], status: a[1], about: a[2], links: a[4] || [], parent, depth: parent ? parent.depth + 1 : 0, open: !parent, count: leaves(a).length };
    o.color = !parent ? '#14211c' : parent.parent ? parent.color : COLORS[i % COLORS.length];
    all.push(o); byName.set(o.name, o); o.kids = (a[3] || []).map((x, j) => node(x, o, j)); return o;
  };
  const root = node(tree, null, 0), els = new Map();
  let picked = root, status = '', view = { x: 0, y: 0, k: 1 }, shown = [], moved = false;

  host.innerHTML = `<div class="mm-bar"><input class="f" type="search" placeholder="Ieškoti" aria-label="Ieškoti žemėlapyje" autocomplete="off"><div class="mm-chips" role="group" aria-label="Rodyti pagal būseną"></div></div>
    <div class="mm-main"><div class="mm-stage"><div class="mm-world"><svg width="1" height="1" aria-hidden="true"></svg></div>
      <div class="mm-zoom"><button aria-label="Priartinti">+</button><button aria-label="Atitolinti">−</button><button>Rodyti visą</button><button>Išskleisti</button><button>Suskleisti</button></div></div>
      <aside class="mm-info" aria-live="polite"></aside></div>`;
  const q = s => host.querySelector(s), stage = q('.mm-stage'), world = q('.mm-world'), svg = q('svg'), search = q('input'), chips = q('.mm-chips'), info = q('.mm-info');
  const dot = s => { const d = make('span', 'dot ' + BUSENOS[s][1]); d.setAttribute('aria-hidden', 'true'); return d; };
  const plain = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  const active = () => status || search.value.trim();
  const match = o => o !== root && plain(o.name + ' ' + o.about).includes(plain(search.value.trim())) && (!status || (o.status === status && !o.kids.length));
  const lit = o => match(o) || o.kids.some(lit);
  const kids = o => { if (!active()) return o.kids; const f = o.kids.filter(lit); return f.length ? f : o.kids; };

  function element(o) {
    if (els.has(o)) return els.get(o);
    const e = make('button', 'mm-n d' + Math.min(o.depth, 3)); e.style.setProperty('--c', o.color);
    if (o !== root) e.append(dot(o.status)); e.append(make('span', '', o.name)); if (o.kids.length && o !== root) e.append(make('b', '', o.count));
    e.onclick = () => { if (!moved) pick(o); }; els.set(o, e); return e;
  }
  function layout() {
    shown = []; (function walk(o) { shown.push(o); if (o.open) kids(o).forEach(walk); })(root);
    const keep = new Set(shown); for (const [o, e] of els) if (!keep.has(o)) e.remove();
    for (const o of shown) if (!element(o).isConnected) world.append(element(o));
    const wide = []; for (const o of shown) { const e = element(o); o.w = e.offsetWidth; o.h = e.offsetHeight; wide[o.depth] = Math.max(wide[o.depth] || 0, o.w); }
    const X = [0]; wide.forEach((w, i) => { X[i + 1] = X[i] + w + 52; });
    let y = 0;
    (function place(o) {
      o.x = X[o.depth]; const k = o.open ? kids(o) : [];
      if (!k.length) { o.y = y; y += o.h + 10; return; }
      const top = y; k.forEach(place); const a = k[0], b = k.at(-1);
      o.y = Math.max(top, (a.y + a.h / 2 + b.y + b.h / 2) / 2 - o.h / 2); y = Math.max(y, o.y + o.h + 10) + (o.depth < 2 ? 8 : 0);
    })(root);
    svg.innerHTML = shown.filter(o => o.open).flatMap(o => kids(o).map(c => { const x1 = o.x + o.w, y1 = o.y + o.h / 2, y2 = c.y + c.h / 2, m = (x1 + c.x) / 2; return `<path d="M${x1} ${y1}C${m} ${y1} ${m} ${y2} ${c.x} ${y2}" fill="none" stroke="${c.color}" stroke-width="${c.depth < 2 ? 3.5 : 2}" opacity=".7"/>`; })).join('');
    for (const o of shown) { const e = element(o); e.style.transform = `translate(${o.x}px,${o.y}px)`; e.classList.toggle('sel', o === picked); e.classList.toggle('hit', !!active() && match(o)); if (o.kids.length) e.setAttribute('aria-expanded', o.open); }
  }
  const paint = () => { world.style.transform = `translate(${view.x}px,${view.y}px) scale(${view.k})`; };
  const size = () => ({ r: Math.max(...shown.map(o => o.x + o.w)), b: Math.max(...shown.map(o => o.y + o.h)) });
  function fit(min = .45) {
    const { r, b } = size(), W = stage.clientWidth, H = stage.clientHeight - 60;
    view.k = Math.max(min, Math.min(1, (W - 32) / r, (H - 32) / b)); view.x = Math.max(16, (W - r * view.k) / 2); view.y = b * view.k > H - 32 ? Math.min(16, H / 2 - (root.y + root.h / 2) * view.k) : (H - b * view.k) / 2; paint();
  }
  /* parodo šaką kartu su jos vaikais, kiek telpa */
  function show(o) {
    const g = [o, ...(o.open ? kids(o) : [])], W = stage.clientWidth, H = stage.clientHeight - 60, k = view.k, l = Math.min(...g.map(n => n.x)), r = Math.max(...g.map(n => n.x + n.w)), t = Math.min(...g.map(n => n.y)), b = Math.max(...g.map(n => n.y + n.h));
    if (r * k + view.x > W - 12) view.x = W - 12 - r * k; const left = (r - l) * k > W - 24 && g.length > 1 ? g[1].x : l; if (left * k + view.x < 12) view.x = 12 - left * k;
    if ((b - t) * k > H - 24) view.y = 12 - t * k; else { if (b * k + view.y > H - 12) view.y = H - 12 - b * k; if (t * k + view.y < 12) view.y = 12 - t * k; } paint();
  }
  function pick(o) {
    const x = o.x * view.k + view.x, y = o.y * view.k + view.y;
    if (o.kids.length && o !== root && (o === picked || !o.open)) o.open = !o.open;
    picked = o; layout(); view.x = x - o.x * view.k; view.y = y - o.y * view.k; if (view.k < .7) view.k = .9; show(o); describe();
  }
  function reveal(o) { for (let p = o.parent; p; p = p.parent) p.open = true; if (o.kids.length) o.open = true; picked = o; layout(); if (view.k < .7) view.k = .9; show(o); describe(); }
  function describe() {
    const o = picked, path = []; for (let p = o.parent; p?.parent; p = p.parent) path.unshift(p.name);
    const st = make('p', 'st'); if (o !== root) st.append(dot(o.status), BUSENOS[o.status][0]);
    info.replaceChildren(make('span', 'mut', path.join(' / ')), make('h2', '', o.name), st, make('p', '', o.about));
    const near = [...new Set([...o.links.map(n => byName.get(n)), ...all.filter(x => x.links.includes(o.name))])].filter(Boolean);
    if (near.length) { info.append(make('h3', '', 'Susiję')); for (const x of near) { const b = make('button', 'b', x.name); b.onclick = () => reveal(x); info.append(b); } }
  }
  function filter() { picked = root; for (const o of all) o.open = o === root || (!!active() && o.kids.some(lit)); layout(); fit(active() ? .75 : .45); describe(); }
  for (const s in BUSENOS) {
    const n = all.filter(o => !o.kids.length && o.status === s).length; if (!n) continue;
    const b = make('button'); b.append(dot(s), `${BUSENOS[s][0]} ${n}`); b.setAttribute('aria-pressed', 'false');
    b.onclick = () => { status = status === s ? '' : s; for (const x of chips.children) x.setAttribute('aria-pressed', x === b && !!status); filter(); }; chips.append(b);
  }
  search.oninput = filter;
  const zoom = (f, cx = stage.clientWidth / 2, cy = stage.clientHeight / 2) => { const k = Math.max(.2, Math.min(2, view.k * f)), r = k / view.k; view = { k, x: cx - (cx - view.x) * r, y: cy - (cy - view.y) * r }; paint(); };
  const tools = host.querySelectorAll('.mm-zoom button');
  tools[0].onclick = () => zoom(1.25); tools[1].onclick = () => zoom(.8); tools[2].onclick = () => fit(.2);
  tools[3].onclick = () => { for (const o of all) o.open = true; layout(); fit(.5); };
  tools[4].onclick = () => { for (const o of all) o.open = o === root; picked = root; layout(); fit(); describe(); };

  /* tempimas pele ar pirštu, didinimas dviem pirštais arba Ctrl ir ratuku */
  const points = new Map(), at = e => [e.clientX, e.clientY];
  stage.onpointerdown = e => { if (e.target.closest('.mm-zoom')) return; if (!points.size) moved = false; points.set(e.pointerId, at(e)); };
  stage.onpointermove = e => {
    const p = points.get(e.pointerId); if (!p) return; const n = at(e);
    if (points.size === 1) { if (!moved && Math.hypot(n[0] - p[0], n[1] - p[1]) < 6) return; if (!moved) { moved = true; stage.setPointerCapture(e.pointerId); } view.x += n[0] - p[0]; view.y += n[1] - p[1]; paint(); }
    else { moved = true; const o = [...points].find(([i]) => i !== e.pointerId)[1], b = stage.getBoundingClientRect(); zoom(Math.hypot(n[0] - o[0], n[1] - o[1]) / Math.max(1, Math.hypot(p[0] - o[0], p[1] - o[1])), (n[0] + o[0]) / 2 - b.left, (n[1] + o[1]) / 2 - b.top); }
    points.set(e.pointerId, n);
  };
  stage.onpointerup = stage.onpointercancel = e => { points.delete(e.pointerId); if (!points.size) setTimeout(() => { moved = false; }); };
  stage.onwheel = e => { e.preventDefault(); const b = stage.getBoundingClientRect(); if (e.ctrlKey || e.metaKey) zoom(Math.exp(-e.deltaY * .01), e.clientX - b.left, e.clientY - b.top); else { view.x -= e.deltaX; view.y -= e.deltaY; paint(); } };
  stage.onscroll = () => { stage.scrollLeft = stage.scrollTop = 0; };
  let width = stage.clientWidth; new ResizeObserver(() => { if (Math.abs(stage.clientWidth - width) > 40) { width = stage.clientWidth; layout(); fit(); } }).observe(stage);
  const open = () => { layout(); fit(); const o = byName.get(start); if (o && o !== root) reveal(o); else describe(); };
  open(); document.fonts?.ready.then(open);
};
})();
