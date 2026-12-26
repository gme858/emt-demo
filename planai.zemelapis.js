/* Paprastas žemėlapis: tempti, artinti, pažymėti vietą. Vaizdai – openstreetmap.org, įkeliami tik žmogui paspaudus „Rodyti žemėlapį“.
   ZEMELAPIS(elementas, { at: [platuma, ilguma], zoom, pins: [{ lat, lng, text, name, id, on }], pick: (lat, lng) => {}, open: id => {}, fail: () => {}, names: { in, out, attr, map } }) */
window.ZEMELAPIS = (box, o) => {
  const S = 256, MIN = 3, MAX = 18;
  let z = o.zoom, c = proj(...o.at, z), drag = null, bad = 0, good = 0;
  function proj(lat, lng, zoom) { const n = S * 2 ** zoom, r = Math.min(85, Math.max(-85, lat)) * Math.PI / 180; return [(lng + 180) / 360 * n, (1 - Math.asinh(Math.tan(r)) / Math.PI) / 2 * n]; }
  const back = (x, y) => { const n = S * 2 ** z; return [Math.atan(Math.sinh(Math.PI * (1 - 2 * y / n))) * 180 / Math.PI, ((x / n * 360 - 180) % 360 + 540) % 360 - 180]; };
  box.innerHTML = '<div class="tiles2"></div><div class="pins"></div><div class="zoom"><button type="button" class="b sq2" data-z="1">+</button><button type="button" class="b sq2" data-z="-1">−</button></div><a class="attr" href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener"></a>';
  const [tiles, pins, zoom, attr] = box.children; attr.textContent = o.names.attr; zoom.children[0].setAttribute('aria-label', o.names.in); zoom.children[1].setAttribute('aria-label', o.names.out);
  box.setAttribute('role', 'application'); box.setAttribute('aria-label', o.names.map);
  function draw() {
    const w = box.clientWidth, h = box.clientHeight, n = 2 ** z, x0 = c[0] - w / 2, y0 = c[1] - h / 2, keep = new Set();
    for (let y = Math.max(0, Math.floor(y0 / S)); y <= Math.min(n - 1, Math.floor((y0 + h) / S)); y++) for (let x = Math.floor(x0 / S); x <= Math.floor((x0 + w) / S); x++) {
      const id = `${z}/${(x % n + n) % n}/${y}`, key = `${z}/${x}/${y}`; keep.add(key); let img = tiles.querySelector(`[data-k="${key}"]`);
      if (!img) {
        img = new Image(S, S); img.dataset.k = key; img.alt = ''; img.draggable = false; img.referrerPolicy = 'strict-origin-when-cross-origin';   // openstreetmap.org reikalauja nurodyti svetainę
        img.onload = () => { good++; }; img.onerror = () => { img.remove(); if (++bad >= 3 && !good) o.fail?.(); };
        img.src = `https://tile.openstreetmap.org/${id}.png`; tiles.append(img);
      }
      img.style.transform = `translate(${Math.round(x * S - x0)}px,${Math.round(y * S - y0)}px)`;
    }
    for (const img of [...tiles.children]) if (!keep.has(img.dataset.k)) img.remove();
    pins.replaceChildren(...o.pins.map(p => { const [x, y] = proj(p.lat, p.lng, z), e = document.createElement(p.id ? 'button' : 'span'); e.className = 'pin' + (p.on ? ' on' : ''); e.textContent = p.text; if (p.id) { e.type = 'button'; e.dataset.pin = p.id; e.setAttribute('aria-label', p.name); e.title = p.name; } e.style.transform = `translate(${Math.round(x - x0)}px,${Math.round(y - y0)}px) translate(-50%,-100%)`; return e; }));
  }
  function turn(d, x = box.clientWidth / 2, y = box.clientHeight / 2) { const next = Math.min(MAX, Math.max(MIN, z + d)); if (next === z) return; const f = 2 ** (next - z), dx = x - box.clientWidth / 2, dy = y - box.clientHeight / 2; c = [(c[0] + dx) * f - dx, (c[1] + dy) * f - dy]; z = next; draw(); }
  box.onpointerdown = e => { if (e.target.closest('button,a')) return; drag = { x: e.clientX, y: e.clientY, c: [...c], moved: false }; box.setPointerCapture(e.pointerId); };
  box.onpointermove = e => { if (!drag) return; const dx = e.clientX - drag.x, dy = e.clientY - drag.y; if (Math.hypot(dx, dy) > 4) drag.moved = true; if (drag.moved) { c = [drag.c[0] - dx, drag.c[1] - dy]; draw(); } };
  box.onpointerup = e => { const d = drag; drag = null; if (!d || d.moved || !o.pick) return; const r = box.getBoundingClientRect(); o.pick(...back(c[0] + e.clientX - r.left - box.clientWidth / 2, c[1] + e.clientY - r.top - box.clientHeight / 2)); };
  box.onpointercancel = () => { drag = null; };
  box.onclick = e => { const b = e.target.closest('button'); if (b?.dataset.z) turn(+b.dataset.z); else if (b?.dataset.pin) o.open?.(b.dataset.pin); };
  box.addEventListener('wheel', e => { e.preventDefault(); const r = box.getBoundingClientRect(); turn(e.deltaY < 0 ? 1 : -1, e.clientX - r.left, e.clientY - r.top); }, { passive: false });
  draw();
  return { pins: list => { o.pins = list; draw(); }, view: () => ({ at: back(...c), zoom: z }) };
};
