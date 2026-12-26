/* „Administravimas“ → „Išvaizda“: komandos logotipas ir spalvos su peržiūra abiem temoms; žmogaus temos pasirinkimas.
   Spalvas skaičiuoja ir pritaiko tema.js, išsaugo duomenų bazė (save_look), kuri tikrina ir teisę. */
window.ISVAIZDA = (() => {
  const $ = id => document.getElementById(id), esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const i = (k, v) => esc(T('isv.' + k, v)), png = l => 'data:image/png;base64,' + l;
  const EMPTY = { brand: null, bar: null, logo: null, plate: true, version: 0 };
  /* saved – kas įrašyta bazėje, draft – kas pakeista lange */
  let saved = null, draft = null, found = [], o = null;
  const changed = () => ['brand', 'bar', 'logo', 'plate'].some(k => draft[k] !== saved[k]);

  /* ---------- logotipo failas ---------- */
  const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result); r.onerror = no; r.readAsDataURL(file); });
  const image = src => new Promise((yes, no) => { const m = new Image(); m.onload = () => yes(m); m.onerror = no; m.src = src; });
  const canvas = (w, h) => Object.assign(document.createElement('canvas'), { width: Math.max(1, Math.round(w)), height: Math.max(1, Math.round(h)) });
  /* perpiešiama į PNG: taip dingsta viskas, kas SVG ar nuotraukoje yra be paties vaizdo */
  async function prepare(file) {
    if (file.size > 5e6) throw 'bigFile';
    let m; try { m = await image(await read(file)); } catch { throw 'badFile'; }
    const w = m.naturalWidth || 300, h = m.naturalHeight || 150, k = Math.min(1200 / w, 1200 / h, file.type === 'image/svg+xml' ? Infinity : 1), a = canvas(w * k, h * k), g = a.getContext('2d', { willReadFrequently: true });
    g.drawImage(m, 0, 0, a.width, a.height);
    const box = trim(g, a.width, a.height); if (!box) throw 'badFile';
    for (let most = 1; most > .1; most *= .7) {
      const s = Math.min(1, 640 * most / box.w, 240 * most / box.h), c = canvas(box.w * s, box.h * s), d = c.getContext('2d');
      d.imageSmoothingQuality = 'high'; d.drawImage(a, box.x, box.y, box.w, box.h, 0, 0, c.width, c.height);
      const out = c.toDataURL('image/png').split(',')[1]; if (out.length <= 400000) return out;
    }
    throw 'badFile';
  }
  /* tuščias kraštas: permatomas arba tos pačios spalvos kaip kampas */
  function trim(g, w, h) {
    const p = g.getImageData(0, 0, w, h).data, far = n => p[n + 3] > 12 && (p[3] < 12 || Math.abs(p[n] - p[0]) + Math.abs(p[n + 1] - p[1]) + Math.abs(p[n + 2] - p[2]) > 24);
    let x0 = w, y0 = h, x1 = -1, y1 = -1;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (far((y * w + x) * 4)) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; y1 = y; }
    return x1 < 0 ? null : { x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1 };
  }
  /* iki keturių ryškiausių logotipo spalvų; pilkos, baltos ir juodos nesiūlomos */
  async function palette(logo) {
    if (!logo) return [];
    const m = await image(png(logo)), c = canvas(96, 96 * m.naturalHeight / m.naturalWidth), g = c.getContext('2d', { willReadFrequently: true }); g.imageSmoothingEnabled = false; g.drawImage(m, 0, 0, c.width, c.height);
    const p = g.getImageData(0, 0, c.width, c.height).data, seen = new Map(); let all = 0;
    for (let n = 0; n < p.length; n += 4) {
      const [r, y, b, a] = p.slice(n, n + 4), top = Math.max(r, y, b), low = Math.min(r, y, b); if (a < 200 || top < 40 || (top - low) / top < .25) continue;
      const k = (r >> 4) + '.' + (y >> 4) + '.' + (b >> 4), s = seen.get(k) || [0, 0, 0, 0]; s[0]++; s[1] += r; s[2] += y; s[3] += b; seen.set(k, s); all++;
    }
    const out = [];
    for (const [n, r, y, b] of [...seen.values()].sort((a, b) => b[0] - a[0])) {
      const v = [r / n, y / n, b / n]; if (n < all * .03 || out.length === 4) break;
      if (out.every(x => x.reduce((s, z, k) => s + Math.abs(z - v[k]), 0) > 70)) out.push(v);
    }
    return out.map(v => '#' + v.map(x => Math.round(x).toString(16).padStart(2, '0')).join(''));
  }

  /* ---------- langas ---------- */
  function sample(dark) {
    const s = k => i('sample.' + k);
    return `<figure><div class="mini ${dark ? 'th-dark' : 'th-light'}" style="${esc(TEMA.css(TEMA.vars(draft, dark)))}" aria-hidden="true">
      <div class="mtop">${draft.logo ? `<img src="${png(draft.logo)}" alt=""${draft.plate ? ' class="pl8"' : ''}>` : ''}<b>${s('title')}</b><span class="n on">3</span></div>
      <div class="mbody"><div class="mcard"><b>${s('name')}</b><span class="mut">${s('text')}</span><span class="mlink">${s('link')}</span>
        <div class="row"><span class="tag good">${s('good')}</span><span class="tag soon">${s('soon')}</span><span class="tag">${s('bad')}</span></div></div>
        <div class="mpale">${s('chosen')}</div><div class="row"><span class="b p">${s('main')}</span><span class="b">${s('other')}</span></div></div></div><figcaption>${i(dark ? 'dark' : 'light')}</figcaption></figure>`;
  }
  /* raudona, kurią būtų galima palaikyti įspėjimu */
  function alarming(c) {
    const [r, g, b] = [1, 3, 5].map(n => parseInt(c.slice(n, n + 2), 16)), top = Math.max(r, g, b), d = top - Math.min(r, g, b);
    return top === r && d / top > .55 && Math.abs(g - b) / d < .4;
  }
  function hints() {
    const b = draft.brand, out = []; if (!b) return '';
    if (TEMA.vars(draft, false).green !== b) out.push('shifted'); if (alarming(b)) out.push('dangerous');
    return out.map(k => `<p class="tip${k === 'dangerous' ? ' warn' : ''}">${i(k)}</p>`).join('');
  }
  const color = k => { const v = draft[k] || TEMA.NEUTRAL[k]; return `<fieldset class="hue1"><legend>${i(k)}</legend><p class="mut">${i(k + 'Note')}</p>
    <div class="row"><input type="color" data-hue="${k}" value="${v}" aria-label="${i(k)}"><input class="f" data-hex="${k}" value="${v}" maxlength="7" spellcheck="false" autocomplete="off" aria-label="${i(k)}: ${i('hex')}">
    <button type="button" class="b" data-do="lookHue" data-k="${k}" data-c="" data-key="n${k}" aria-pressed="${!draft[k]}">${i('neutral')}</button></div>
    ${found.length ? `<div class="row chips"><span class="mut">${i('fromLogo')}</span>${found.map(c => `<button type="button" class="chip" style="background:${c}" data-do="lookHue" data-k="${k}" data-c="${c}" data-key="${k}${c}" aria-pressed="${c === draft[k]}" aria-label="${i('use', { c })}" title="${c}"></button>`).join('')}</div>` : ''}</fieldset>`; };
  function paint() {
    const key = document.activeElement?.dataset?.key, y = scrollY;
    o.shell(`<div class="row"><div class="grow"><h2>${i('title')}</h2><p class="mut">${i('note')}</p></div></div>
      <section class="box llang"><h3>${esc(T('lang.team'))}</h3><p class="mut">${esc(T('lang.teamNote'))}</p><div class="row"><select class="f" id="llang" aria-label="${esc(T('lang.team'))}">${Object.entries(KALBA.NAMES).map(([k, n]) => `<option value="${k}"${k === o.lang() ? ' selected' : ''}>${n}</option>`).join('')}</select><button class="b" data-do="lookLang" id="llangGo" disabled>${esc(T('lang.change'))}</button></div></section>
      <div class="look"><div class="lset"><section class="box"><h3>${i('logo')}</h3><div class="row">${draft.logo ? `<span class="shown${draft.plate ? ' pl8' : ''}"><img src="${png(draft.logo)}" alt="${i('logoAlt')}"></span>` : `<span class="shown none">${i('noLogo')}</span>`}
          <button class="b" data-do="lookFile" data-key="file">${i(draft.logo ? 'replace' : 'upload')}</button>${draft.logo ? `<button class="b t" data-do="lookNoLogo">${i('remove')}</button>` : ''}<input type="file" id="lfile" accept="image/png,image/svg+xml,image/jpeg,image/webp" hidden></div>
          <p class="mut">${i('logoNote')}</p>${draft.logo ? `<label class="tip"><input type="checkbox" id="lplate" data-key="plate"${draft.plate ? ' checked' : ''}><span><b>${i('plate')}</b><span>${i('plateNote')}</span></span></label>` : ''}</section>
        <section class="box"><h3>${i('colors')}</h3>${color('brand')}<div id="lhints">${hints()}</div>${color('bar')}<p class="mut">${i('semantic')}</p></section></div>
      <section class="box lsee"><h3>${i('preview')}</h3><div id="lsee">${sample(false)}${sample(true)}</div>
        <div class="row lact"><button class="b p" data-do="lookSave" data-key="save"${changed() ? '' : ' disabled'}>${i('save')}</button><button class="b" data-do="lookUndo" id="lundo"${changed() ? '' : ' hidden'}>${i('undo')}</button>${saved.brand || saved.bar || saved.logo ? `<button class="b t" data-do="lookReset">${i('reset')}</button>` : ''}</div></section></div>`);
    if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
    scrollTo(0, y);
    $('llang').onchange = e => { $('llangGo').disabled = e.target.value === o.lang(); };
    $('lfile').onchange = async e => { const f = e.target.files[0]; if (!f) return; try { draft.logo = await prepare(f); found = await palette(draft.logo); if (o.here()) paint(); } catch (x) { console.warn(x); o.toast(T('isv.' + (typeof x === 'string' ? x : 'badFile'))); } };
    if ($('lplate')) $('lplate').onchange = e => { draft.plate = e.target.checked; paint(); };
    /* renkantis spalvą perpiešiama tik peržiūra, kad neužsidarytų spalvų langelis */
    const live = () => { $('lsee').innerHTML = sample(false) + sample(true); $('lhints').innerHTML = hints(); document.querySelector('[data-do=lookSave]').disabled = !changed(); $('lundo').hidden = !changed(); };
    const set = (k, c) => { draft[k] = c; document.querySelector(`[data-hue=${k}]`).value = c; for (const b of document.querySelectorAll(`[data-do=lookHue][data-k=${k}]`)) b.setAttribute('aria-pressed', b.dataset.c === c); live(); };
    for (const x of document.querySelectorAll('[data-hue]')) x.oninput = () => { document.querySelector(`[data-hex=${x.dataset.hue}]`).value = x.value; set(x.dataset.hue, x.value); };
    for (const x of document.querySelectorAll('[data-hex]')) {
      const value = () => { const c = x.value.trim().toLowerCase().replace(/^#?/, '#').replace(/^#(.)(.)(.)$/, '#$1$1$2$2$3$3'); return /^#[0-9a-f]{6}$/.test(c) ? c : null; };
      x.oninput = () => { const c = value(); if (c && x.value.trim().length >= 6) set(x.dataset.hex, c); };
      x.onchange = () => { const c = value(); if (!c) o.toast(T('isv.badHex')); else set(x.dataset.hex, c); x.value = draft[x.dataset.hex] || TEMA.NEUTRAL[x.dataset.hex]; };
    }
  }
  /* rėmas: { team, load, save, here, shell, toast, confirm, failed } */
  async function draw(frame) {
    o = frame;
    if (saved && changed()) return paint();   /* grįžus į skirtuką neišsaugoti pakeitimai lieka */
    o.shell(`<p class="mut">${esc(T('loading'))}</p>`);
    const r = await o.load(); if (!o.here()) return;
    if (!r) return o.shell(`<p class="box">${i('off')}</p>`);
    TEMA.take(r, o.team); saved = { ...EMPTY, ...(r.look || {}) }; draft = { ...saved }; found = await palette(saved.logo).catch(() => []); if (o.here()) paint();
  }
  async function store(next) {
    try { const r = await o.save(saved.version, next); TEMA.take(r, o.team); saved = { ...EMPTY, ...r.look }; draft = { ...saved }; found = await palette(saved.logo).catch(() => []); o.toast(T('isv.saved')); }
    catch (e) { console.warn(e); o.failed(e); if (e.code === 'conflict') { saved = null; if (o.here()) return draw(o); } }
    if (o.here()) paint();
  }
  const DO = {
    lookLang: () => o.askLang($('llang').value),
    lookFile: () => $('lfile').click(), lookNoLogo: () => { draft.logo = null; draft.plate = true; found = []; paint(); },
    lookHue: b => { draft[b.dataset.k] = b.dataset.c || null; paint(); },
    lookUndo: () => { draft = { ...saved }; palette(saved.logo).catch(() => []).then(f => { found = f; paint(); }); },
    lookSave: () => { const { brand, bar, plate, logo } = draft; o.confirm('look', () => store({ brand, bar, plate, ...(logo === saved.logo ? {} : { logo }) })); },
    lookReset: () => o.confirm('lookOff', () => store({ brand: null, bar: null, logo: null, plate: true })),
  };
  /* temos pasirinkimas: pritaikoma iškart paspaudus */
  const themes = () => `<fieldset class="themes"><legend class="mut">${i('themeNote')}</legend>${Object.keys(T('isv.themes')).map(k => `<label><input type="radio" name="theme" value="${k}"${k === TEMA.theme ? ' checked' : ''}><span class="sw ${k}" aria-hidden="true"><i></i><i></i></span><span><b>${i(`themes.${k}.0`)}</b><span class="mut">${i(`themes.${k}.1`)}</span></span></label>`).join('')}</fieldset>`;
  return { draw, DO, themes };
})();
