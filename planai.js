/* Misijos vietų planai: operacijų bazė ir klinika. Adresas: #<misija> – sąrašas, #<misija>/<planas> – planas.
   Skaičiavimai – planai.skaiciai.js, žemėlapis – planai.zemelapis.js. Teises tikrina duomenų bazė. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS, P = window.PLANAI;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('plan.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const num = v => { const n = parseFloat(String(v ?? '').replace(',', '.')); return isFinite(n) ? n : 0; }, dec = (n, d = 1) => String(Math.round(n * 10 ** d) / 10 ** d).replace('.', ','), clamp = (v, a, b) => Math.min(b, Math.max(a, v)), half = v => Math.round(v * 2) / 2;
/* kitose kalbose dvi formos: 1 ir daugiau */
const plural = (n, key) => V(key).length < 3 ? V(key)[n === 1 ? 0 : 1] : V(key)[n % 10 === 1 && n % 100 !== 11 ? 0 : n % 10 === 0 || n % 100 > 10 && n % 100 < 20 ? 2 : 1];
let access = null, team = null, hasMis = false;
let M = null;          // plan_list: misija, teisės, planai
let R = null, p = null; // atidaryto plano įrašas ir jo brėžinys
let ui = null, mapOn = false, leafs = {}, toastTimer = 0;
try { mapOn = sessionStorage.getItem('lemtis-zemelapis') === '1'; } catch { /* privatus langas */ }
const route = () => { const [id, plan] = location.hash.slice(1).split('/'); return { id: decodeURIComponent(id || ''), plan: decodeURIComponent(plan || '') }; };
const fresh = () => ({ tab: 'draw', sel: '', all: false, closed: {}, hist: [], drawing: false, zoom: 1, no: null, sign: '', dir: 'r', a4: false, save: 'ok', signSave: 'ok' });
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code) return location.replace('app');
    hasMis = APLIKACIJOS(team).some(a => a.id === 'mis');
    if (!route().id) return location.replace(hasMis ? 'misijos.html' : 'aktyvios.html');
    await load();
  } catch (e) {
    console.error(e); const gone = e.code === 'mission_not_found';
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.mission_not_found') : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="app">${t('home')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load(no = null, keep = false) {
  const { id, plan } = route(), was = ui;
  const [m, r] = await Promise.all([api.plan.list(id), plan ? api.plan.state(plan, no) : null]);
  if (route().id !== id || route().plan !== plan) return;
  M = m; R = r; p = r && P.whole(r.doc, r.kind, kit(r.kind)); ui = fresh(); ui.no = no;
  if (was && keep) { ui.tab = was.tab; ui.sel = was.sel; ui.zoom = was.zoom; ui.all = was.all; ui.sign = was.sign; }
  else if (r?.can && r.lat == null && !r.pub_no) ui.tab = 'place';
  if (r?.can && p.poly.length < 3) { ui.tab = 'site'; ui.drawing = true; }   // teritorija nebaigta piešti
  draw(); if (!keep) scrollTo(0, 0); if (r) photos();
}
const kit = kind => P.kitOf(M.kit, kind), day = d => d ? L.day(new Date(d + 'T12:00Z'), 'UTC') : '', when = x => L.show(x, M.tz || L.HOME);

/* ---------- saugojimas: pakeitimai išsaugomi patys, po poros sekundžių ---------- */
let saveTimer = 0, saving = null, dirty = false, signTimer = 0, signDirty = false;
function changed() { dirty = true; ui.save = 'wait'; clearTimeout(saveTimer); saveTimer = setTimeout(() => save().catch(() => {}), 2000); state(); }
async function save() {
  clearTimeout(saveTimer); if (saving) { await saving; } if (!dirty || !R?.can) return;
  dirty = false; ui.save = 'busy'; state(); const at = R;
  saving = (async () => {
    try { at.version = await api.plan.save(at.id, at.version, { name: at.name, day: at.day, lat: at.lat, lng: at.lng, doc: p }); at.same = false; if (R === at) { ui.save = dirty ? 'wait' : 'ok'; state(); } }
    catch (e) {
      console.warn(e); if (R !== at) throw e;
      if (e.code === 'conflict') { dirty = false; toast(V('gone')); await load(null, true); throw e; }
      dirty = true; ui.save = 'off'; ui.err = ['unavailable', 'unreachable', undefined].includes(e.code) ? '' : errT(e); state(); clearTimeout(saveTimer); saveTimer = setTimeout(() => save().catch(() => {}), 8000); throw e;
    } finally { saving = null; }
  })();
  return saving;
}
function signsChanged() { signDirty = true; ui.signSave = 'wait'; clearTimeout(signTimer); signTimer = setTimeout(saveSigns, 1500); state(); }
async function saveSigns() {
  clearTimeout(signTimer); if (!signDirty) return; signDirty = false; ui.signSave = 'busy'; state(); const at = R;
  try { at.signs_version = await api.plan.signs(at.id, at.signs_version, at.signs); if (R === at) { ui.signSave = signDirty ? 'wait' : 'ok'; state(); } }
  catch (e) { console.warn(e); if (e.code === 'conflict') { toast(V('gone')); return load(null, true); } signDirty = true; ui.signSave = 'off'; state(); signTimer = setTimeout(saveSigns, 8000); }
}
const worst = () => ['off', 'busy', 'wait'].find(k => ui.save === k || ui.signSave === k) || 'ok';
function state() { const e = $('savest'); if (!e) return; const w = worst(); e.textContent = w === 'off' && ui.err ? ui.err : V('save.' + w); e.className = 'savest' + (w === 'off' ? ' bad' : w === 'ok' ? ' mut' : ''); }
addEventListener('beforeunload', e => { if (dirty || signDirty || saving) e.preventDefault(); });

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button type="button" class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`, boxed = (title, body, id = '') => `<section class="box"${id ? ` id="${id}"` : ''}>${title ? `<h3>${esc(title)}</h3>` : ''}${body}</section>`;
function shell(body) {
  const a = (href, name, cur) => `<a href="${esc(href)}"${cur ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${a('app', T('home'))}${a('app#darbai', T('work'))}${APLIKACIJOS(team).filter(x => x.href).map(x => a(x.href, x.name, x.id === 'mis')).join('')}</nav></div></div>
    <h1>${s('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const drill = () => M.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : '';
function draw() {
  const key = document.activeElement?.dataset?.key, scroll = document.querySelector('.svgscroll'), at = scroll && [scroll.scrollLeft, scroll.scrollTop], tabs = document.querySelector('.tabs')?.scrollLeft;
  document.title = (window.EMT_CONFIG?.demo ? 'DEMO – ' : '') + V('title');
  if (R) drawPlan(); else drawList();
  const now = document.querySelector('.svgscroll'); if (at && now) [now.scrollLeft, now.scrollTop] = at; const row = document.querySelector('.tabs'), cur = row?.querySelector('[aria-pressed=true]'); if (cur) { row.scrollLeft = tabs || 0; if (cur.offsetLeft < row.scrollLeft || cur.offsetLeft + cur.offsetWidth > row.scrollLeft + row.clientWidth) row.scrollLeft = cur.offsetLeft - 40; }
  if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}

/* ---------- planų sąrašas ---------- */
function drawList() {
  const me = M.me, live = M.plans.filter(x => x.active), gone = M.plans.filter(x => !x.active), clinic = me.clinic || me.lead;
  const card = x => `<a class="pcard" href="#${esc(encodeURIComponent(route().id))}/${esc(encodeURIComponent(x.id))}"><span class="mut">${s('kinds.' + x.kind)}, ${esc(x.kind === 'base' ? V('from', { day: day(x.day) }) : day(x.day))}</span><b>${esc(x.name)}</b>
    <span class="row">${x.pub_no ? tag(V('confirmed'), 'good') : tag(V('draft'), 'soon')}${x.can && x.pub_no && x.draft ? tag(V('changed'), 'soon') : ''}${x.unseen && me.grp ? tag(V('unseen'), 'soon') : ''}</span>
    <span class="mut">${esc([x.pub_no ? V('confirmedBy', { by: x.pub_by, at: when(x.pub_at) }) : V('madeBy', { by: x.changed_name, at: when(x.changed_at) }), x.lat == null ? V('noSpot') : `${x.lat}, ${x.lng}`, x.photos ? V('photosN', { n: x.photos }) : ''].filter(Boolean).join('. '))}</span></a>`;
  shell(`<a class="back" href="${hasMis ? `misijos.html#${esc(encodeURIComponent(route().id))}` : 'aktyvios.html'}">← ${hasMis ? s('backTo', { name: M.name }) : s('backMine')}</a>${drill()}
    <div class="head row"><div class="grow"><h2>${esc(M.name)}</h2><p class="mut">${s('about')}</p></div>${me.base ? btn('new', V('newOf.base'), 'p', 'base') : ''}${clinic ? btn('new', V('newOf.clinic'), me.base ? '' : 'p', 'clinic') : ''}</div>
    ${!me.see ? `<section class="box"><p>${s('noView')}</p></section>` : live.length ? `<div class="pcards">${live.map(card).join('')}</div>` : `<section class="box"><p>${s(me.base || clinic ? 'noneCan' : 'none')}</p></section>`}
    ${live.some(x => x.lat != null) ? boxed(V('place.map'), mapBox('see')) : ''}
    ${gone.length ? `<details><summary>${s('archived', { n: gone.length })}</summary><div class="pcards">${gone.map(card).join('')}</div></details>` : ''}
    ${me.see ? `<p class="mut">${s('who')}${!me.clinic && me.lead ? ' ' + s('leadHint') : ''}</p>` : ''}`);
  const pins = live.filter(x => x.lat != null); if (pins.length) showMap({ pins: pins.map(x => ({ lat: +x.lat, lng: +x.lng, text: V('letters.' + x.kind), name: x.name, id: x.id })), open: id => { location.hash = `${encodeURIComponent(route().id)}/${encodeURIComponent(id)}`; } });
}
const mapBox = cls => mapOn ? `<div class="map ${cls}" id="map" data-cls="${cls}"></div><p class="err" id="mapfail" hidden>${s('place.fail')}</p>` : `<div class="row">${btn('map', V('place.show'))}<p class="mut grow">${s('place.showNote')}</p></div>`;
let MAP = null, mapView = null;
function showMap(o) {
  const e = $('map'); if (!e) { MAP = null; return; } const a = o.pins[0];
  const at = mapView?.for === route().plan ? mapView : { at: a ? [a.lat, a.lng] : [55.2, 23.9], zoom: a ? (o.pins.length > 1 ? 11 : 15) : 7 };
  MAP = window.ZEMELAPIS(e, { at: at.at, zoom: at.zoom, ...o, names: { in: V('place.in'), out: V('place.out'), attr: V('place.attr'), map: V('place.map') }, fail: () => { const f = $('mapfail'); if (f) f.hidden = false; } });
}

/* ---------- planas ---------- */
const canEdit = () => !!R?.can, clinic = () => R.kind === 'clinic', find = id => id ? [p.o, p.ext, p.gates, p.meets, p.ob].flatMap(a => a).find(o => o.id === id) : null;
/* visi skaičiavimai priklauso tik nuo plano, todėl kartojami tik jam pasikeitus */
let memo = { key: '', v: {} };
const calc = (name, fn) => { const key = JSON.stringify([p, ui.closed]); if (memo.key !== key) memo = { key, v: {} }; return memo.v[name] ??= fn(); };
const evac = () => calc('evac', () => P.evac(p, ui.closed)), cables = () => calc('cab', () => P.cables(p)), pipes = () => calc('pip', () => P.pipes(p)), flow = () => clinic() ? calc('flow', () => P.flow(p)) : [], lay = () => calc('lay', () => P.layout(p));
const names = list => { const n = list.map(o => o.lab || o.n); return n.length > 4 ? `${n.slice(0, 3).join(', ')} ${V('andMore', { n: n.length - 3 })}` : n.join(', '); };
function drawChecks() {
  const l = lay(), beds = p.o.reduce((a, o) => a + (o.beds || 0), 0), shut = evac().filter(r => !r.ok), k = kit(R.kind), out = [], add = (key, ok, v, lack) => out.push({ key, ok, v, lack }), pair = a => [...new Set(a.flat().filter(x => typeof x === 'object'))];
  add('left', !l.left.length, { n: l.left.length, all: p.items.length }, true); add('out', !l.out.length, { names: names(l.out) }); if (p.ob.length) add('hit', !l.hit.length, { names: names(l.hit) });
  if (l.over.length) add('over', false, { names: names(pair(l.over)) });
  add('tents', !l.tents.length, { n: l.tents.length, pairs: plural(l.tents.length, 'pairs') });
  if (!clinic()) { add('fires', !l.fires.length, { n: l.fires.length, spots: plural(l.fires.length, 'spots') }); add('beds', beds >= p.set.people, { n: beds, all: p.set.people }, true); }
  add('gates', p.gates.length > 1, {}, true); add('meets', p.meets.length > 0, {}, true);
  if (k.fence && !clinic()) { const n = Math.round(P.fence(p.poly)); add('fence', n <= k.fence, { n, all: k.fence }); }
  if (shut.length && !Object.values(ui.closed).some(Boolean)) add('shut', false, { names: names(shut.map(r => r.o)) });
  return out;
}
const fireChecks = () => P.fireChecks(p, R.kind).map(c => ({ key: c.k, ok: c.ok, lack: c.k !== 'smoking', v: { names: c.lack ? c.all > 3 && c.lack.length === c.all ? V('noneOf', { n: c.all }) : names(c.lack) : '' } }));
const nameF = o => p.gates.includes(o) ? V(o.r === 'in' ? 'flow.gateIn' : 'flow.gateOut', { n: o.n }) : o.n;
const riskList0 = () => P.risks(p, flow());
function riskList() {
  return riskList0().map(r => ({ key: r.k, ok: r.ok, lvl: r.lvl, text: V('flow.risk.' + r.k)[r.ok ? 0 : 1].replace(/\{(\w+)\}/g, (_, k) => ({ n: r.n, spots: plural(r.n || 0, 'spots'), d: dec(r.d || 0), miss: (r.miss || []).map(m => V('flow.miss')[m]).join(', '), p: r.s && (r.k === 'fit1' ? r.s.p1 : r.s.p2), c: r.s && (r.k === 'fit1' ? r.s.cap1 : r.s.cap2), names: (r.lost || []).map(f => `${nameF(f.A)} → ${nameF(f.B)}`).join(', ') }[k] ?? '')) }));
}
const checkText = c => c.text || V('chk.' + c.key)[c.ok ? 0 : 1].replace(/\{(\w+)\}/g, (_, k) => c.v[k] ?? '');
const checkTag = c => c.ok ? [V('tag.ok'), 'good'] : c.lvl === 2 ? [V('tag.high'), 'bad'] : c.lvl === 1 ? [V('tag.mid'), 'soon'] : c.lack ? [V('tag.lack'), 'soon'] : [V('tag.fix'), 'bad'];
const checkList = list => `<ul class="ck">${list.map(c => `<li>${tag(...checkTag(c))}<span>${esc(checkText(c))}</span></li>`).join('')}</ul>`;
const checkBox = (list, more = '') => { const n = list.filter(c => !c.ok).length; return boxed(n ? V('checksBad', { n }) : V('checksOk'), checkList(list) + more); };
const kv = rows => `<dl class="kv2">${rows.map(([a, b, bad]) => `<div><dt>${esc(a)}</dt><dd${bad ? ' class="no"' : ''}>${esc(b)}</dd></div>`).join('')}</dl>`;
const tabsOf = () => ['place', ...(canEdit() ? ['site'] : []), 'draw', 'power', 'water', 'fire', 'evac', ...(clinic() ? ['flow'] : []), 'sign'];
const spotText = () => R.lat == null ? V('noSpot') : `${R.lat}, ${R.lng}`;

function drawPlan() {
  const all = tabsOf(); if (!all.includes(ui.tab)) ui.tab = 'draw'; const next = all[all.indexOf(ui.tab) + 1], edit = canEdit();
  const status = [R.pub_no ? tag(V('confirmed'), 'good') : tag(V('draft'), 'soon'), R.may && R.pub_no && !R.same && edit ? tag(V('changed'), 'soon') : '', R.active ? '' : tag(V('inArchive'), 'none')].join('');
  shell(`<a class="back" href="#${esc(encodeURIComponent(route().id))}">← ${s('backList')}</a>${drill()}
    <div class="head row"><div class="grow"><h2>${esc(R.name)}</h2><p class="row"><span>${s('kinds.' + R.kind)}, ${esc(clinic() ? day(R.day) : V('from', { day: day(R.day) }))}</span>${status}<span class="mut">${esc(R.pub_no ? V('confirmedBy', { by: R.pub_by, at: when(R.pub_at) }) : '')}</span></p></div>
      ${edit || R.sign ? '<span id="savest" role="status"></span>' : ''}${btn('print', V('print'))}${edit ? btn('confirm', V('confirm'), 'p') : ''}</div>
    ${ui.no != null ? `<p class="wait"><span>${s(ui.no === R.pub_no ? 'pubBar' : 'oldBar', { n: ui.no })}</span>${btn('viewNow', V('viewDoc'), 't')}</p>` : ''}
    ${clinic() && R.pub_no && !R.seen_at && R.grp ? `<p class="wait soon"><span>${s('unseenText')}</span>${btn('seen', V('seen'))}</p>` : ''}
    <div class="tabs" role="group">${all.map(k => btn('tab', V('tabs.' + k), '', k, ` aria-pressed="${ui.tab === k}"`)).join('')}</div>
    ${ui.tab === 'place' ? placeTab() : `<div class="plan2"><div class="svgbox th-light"><div class="svgbar"><label><input type="checkbox" data-in="all" data-key="all"${ui.all ? ' checked' : ''}>${s('all')}</label>${edit ? btn('undo', V('undo'), '', '', ui.hist.length ? '' : ' disabled') : ''}${btn('zoom', '+', 'sq2', '1', ` aria-label="${s('zoomIn')}"`)}${btn('zoom', '−', 'sq2', '-1', ` aria-label="${s('zoomOut')}"${ui.zoom <= 1 ? ' disabled' : ''}`)}</div><div class="svgscroll${edit ? '' : ' ro'}">${svg()}</div>${legend()}</div><aside class="side">${side()}</aside></div>`}
    <div class="row">${next && edit ? btn('tab', V('next', { name: V('tabs.' + next) }), 'g', next) : ''}${edit ? btn('archive', V('archive'), 't') : ''}${!R.active && R.may ? btn('restore', V('restore')) : ''}${edit && R.pub_no && !R.same ? btn('viewPub', V('viewPub'), 't') : ''}</div>
    ${R.old.length ? `<details><summary>${s('old')} (${R.old.length})</summary><ul class="ev">${R.old.map(o => `<li><span class="mut">${esc(when(o.at))}</span><div class="row">${esc(o.by)}${btn('viewOld', V('oldNo', { n: o.no }), 't', o.no)}</div></li>`).join('')}</ul></details>` : ''}${R.seen_by && clinic() ? `<p class="mut">${s('seenBy', { by: R.seen_by })}</p>` : ''}`);
  state(); if (ui.tab === 'place') showMap({ pins: R.lat == null ? [] : [{ lat: +R.lat, lng: +R.lng, text: V('letters.' + R.kind), name: R.name, on: true }], pick: edit ? (lat, lng) => setSpot(lat, lng, true) : null });
}

/* vieta, data, nuotraukos */
function placeTab() {
  const e = canEdit(), ph = R.photos.map((f, i) => `<figure><button type="button" class="see" data-do="see" data-id="${esc(f.id)}" aria-label="${s('place.full', { n: i + 1 })}"><img alt="${s('place.alt', { n: i + 1 })}" data-photo="${esc(f.id)}"${leafs[f.id] ? ` src="${leafs[f.id]}"` : ''}></button><span class="mut">${esc(f.by)}, ${esc(when(f.at))}</span>${e ? `${p.bg?.id === f.id ? btn('bgOff', V('place.bgOff'), '', f.id) : btn('bgOn', V('place.asBg'), '', f.id)}${btn('photoOff', V('place.off'), 't bad', f.id)}` : ''}</figure>`).join('');
  return `${boxed(V('place.title'), `${e ? `<div class="two"><label>${s('create.name')}<input class="f" data-in="name" data-key="name" maxlength="120" value="${esc(R.name)}"></label><label>${s('create.day.' + R.kind)}<input class="f" type="date" data-in="day" data-key="day" value="${esc(R.day)}"></label><label>${s('place.spot')}<input class="f" data-in="spot" data-key="spot" value="${esc(R.lat == null ? '' : spotText())}" inputmode="text"><span class="mut">${s('place.spotNote')}</span></label></div><p class="err" id="spoterr" role="alert" hidden></p>${navigator.geolocation ? `<p style="margin:12px 0">${btn('here', V('place.here'))}</p>` : ''}` : `<p>${s('place.spot')}: <b>${esc(spotText())}</b></p>`}${e || R.lat != null ? `${mapBox(e ? '' : 'see')}${e && mapOn ? `<p class="mut">${s('place.pick')}</p>` : ''}` : ''}`)}
  ${boxed(V('place.photos'), `${ph ? `<div class="shots">${ph}</div>` : `<p>${s('place.noPhotos')}</p>`}${e ? `<div class="row" style="margin-top:14px">${btn('photo', V('place.add'))}<input type="file" id="pfile" accept="image/*" multiple hidden><p class="mut grow">${s('place.photosNote')}</p></div>` : ''}`)}`;
}
async function photos() {
  const at = R; for (const f of R.photos) if (!leafs[f.id]) try { leafs[f.id] = 'data:image/jpeg;base64,' + await api.plan.photo(f.id); if (R !== at) return; const img = document.querySelector(`img[data-photo="${CSS.escape(f.id)}"]`); if (img) img.src = leafs[f.id]; if (p.bg?.id === f.id) reSvg(); } catch (e) { console.warn(e); }
}
function setSpot(lat, lng, map) {
  R.lat = lat == null ? null : +(+lat).toFixed(5); R.lng = lng == null ? null : +(+lng).toFixed(5); changed();
  const f = document.querySelector('[data-in=spot]'); if (f && map) f.value = R.lat == null ? '' : spotText(); if (map && MAP) { mapView = { ...MAP.view(), for: route().plan }; }
  MAP?.pins(R.lat == null ? [] : [{ lat: R.lat, lng: R.lng, text: V('letters.' + R.kind), name: R.name, on: true }]);
}
async function addPhotos(files) {
  for (const file of [...files].slice(0, 8)) {
    let b; try { b = await createImageBitmap(file); } catch { toast(V('place.bad2')); continue; }
    /* perpiešus dingsta vietos ir įrenginio duomenys */
    const k = Math.min(1, 1600 / Math.max(b.width, b.height)), c = document.createElement('canvas'); c.width = Math.round(b.width * k); c.height = Math.round(b.height * k); const x = c.getContext('2d'); x.fillStyle = 'white'; x.fillRect(0, 0, c.width, c.height); x.drawImage(b, 0, 0, c.width, c.height);
    let q = .85, d = c.toDataURL('image/jpeg', q); while (d.length > 1500000 && q > .3) d = c.toDataURL('image/jpeg', q -= .12);
    try { const id = await api.plan.photoAdd(R.id, d.split(',')[1]); leafs[id] = d; R.photos.push({ id, by: access.name, at: new Date().toISOString() }); } catch (e) { toast(errT(e)); break; }
  }
  draw();
}

/* ---------- brėžinys ---------- */
const FILL = { fuel: 'gen', clean: 'water' }, INK = ['gen', 'fuel', 'car'], fmt = n => n.toFixed(2), path = q => 'M' + q.map(a => fmt(a[0]) + ' ' + fmt(a[1])).join(' L');
const show = k => ui.tab === k || ui.all;
function svg() { return `<svg id="plan" viewBox="0 0 ${p.w} ${p.h}" role="img" aria-label="${s('svg')}" style="width:${ui.zoom * 100}%">${svgIn()}</svg>`; }
const reSvg = () => { const e = $('plan'); if (e) e.innerHTML = svgIn(); };
function shape(o) {
  const z = scaleOf(), cx = o.x + o.w / 2, cy = o.y + o.h / 2, on = o.id === ui.sel, ob = p.ob.includes(o), nm = o.lab || o.n, ink = INK.includes(o.k) ? '#fff' : 'var(--p-ink)', small = { gen: V('small.gen', { n: o.no || '' }), fuel: V('small.fuel'), heat: V('small.heat'), car: V('small.car') }[o.k];
  let rows = [], rot = '';
  if (o.k !== 'light') {
    const tall = !small && o.w < 4.2 && o.h > o.w * 1.35, sp = tall ? o.h : o.w, th = tall ? o.w : o.h; if (tall) rot = ` transform="rotate(-90 ${cx} ${cy})"`;
    const big = sp >= 4.5 && !/\s/.test(nm) || nm.length * .5 * .95 < sp - .4, ws = small ? [small] : big ? [nm] : nm.split(/ (?=\S{3,})/), size = Math.min(1 * z, (sp - .3) / (Math.max(...ws.map(w => w.length)) * .52), th / (ws.length * 1.15));
    rows = ws.map(x => [x, size, 700]); if (o.k === 'tent' && th >= 2.9 && th - ws.length * size * 1.15 > size) rows.push([o.beds ? V('small.beds', { n: o.beds }) : V('small.size', { w: dec(Math.max(o.w, o.h)), h: dec(Math.min(o.w, o.h)) }), size * .85, 400]);
  }
  const lh = rows.length ? rows[0][1] * 1.15 : 0; let d = ''; if (o.d) { const [a, b] = P.door(o, 0); d = `<path d="${o.d === 'n' || o.d === 's' ? `M${a - .7} ${b} h1.4` : `M${a} ${b - .7} v1.4`}" stroke="var(--p-ink)" stroke-width=".4"/>`; }
  return `<g data-id="${esc(o.id)}"><rect x="${o.x}" y="${o.y}" width="${o.w}" height="${o.h}" rx="${o.k === 'tree' ? Math.min(o.w, o.h) / 2 : o.k === 'light' ? .5 : .2}" fill="var(--p-${ob && o.k === 'bld' ? 'ob' : FILL[o.k] || o.k})" stroke="${on ? 'var(--p-sel)' : bad.has(o.id) ? 'var(--p-bad)' : 'var(--p-edge)'}" stroke-width="${on || bad.has(o.id) ? .3 : .1}"${o.k === 'area' ? ' stroke-dasharray=".5 .3"' : ''}/>${d}${rows.map(([x, f, w], i) => `<text x="${fmt(cx)}" y="${fmt(cy + f * .35 + (i - (rows.length - 1) / 2) * lh)}"${rot} text-anchor="middle" font-size="${fmt(f)}" font-weight="${w}" fill="${ink}">${esc(x)}</text>`).join('')}</g>`;
}
const scaleOf = () => clamp(p.w / 55, .75, 1.3);
let bad = new Set();
const dot = (o, r, fill, text, ink = '#fff', edge = '#fff', id = o.id) => `<g data-id="${esc(id)}"><circle cx="${fmt(o.x)}" cy="${fmt(o.y)}" r="${fmt(r * 1.9)}" fill="transparent"/><circle cx="${fmt(o.x)}" cy="${fmt(o.y)}" r="${fmt(r)}" fill="${fill}" stroke="${id === ui.sel ? 'var(--p-sel)' : edge}" stroke-width="${id === ui.sel ? .3 : .18}"/>${text ? `<text x="${fmt(o.x)}" y="${fmt(o.y + r * (text.length > 1 ? .36 : .45))}" text-anchor="middle" font-size="${fmt(r * (text.length > 1 ? 1.05 : 1.35))}" font-weight="700" fill="${ink}">${esc(text)}</text>` : ''}</g>`;
const markText = e => V('fire.items')[e.t][1], mark = e => dot(e, (['sc', 'sm', 'co', 'bl'].includes(e.t) ? .56 : .68) * scaleOf(), e.t === 'ns' ? '#fff' : `var(--p-${e.t})`, markText(e), e.t === 'ns' ? 'var(--p-ext)' : '#fff', e.t === 'ns' ? 'var(--p-ext)' : '#fff');
function svgIn() {
  const z = scaleOf(), site = ui.tab === 'site', drawTab = ui.tab === 'draw', l = drawTab || ui.all ? lay() : null, line = (q, c, w, dash = '') => `<path d="${path(q)}" fill="none" stroke="#fff" stroke-width="${w * 2.3}" stroke-linejoin="round" stroke-linecap="round"/><path d="${path(q)}" fill="none" stroke="var(--p-${c})" stroke-width="${w}"${dash ? ` stroke-dasharray="${dash}"` : ''} stroke-linejoin="round"/>`;
  bad = new Set(l ? [...l.out, ...l.hit, ...l.over.flatMap(q => q.slice(0, 2))].map(o => o.id) : []);
  let g = `<rect width="${p.w}" height="${p.h}" fill="var(--p-ground)"/>`; const pic = p.bg && leafs[p.bg.id];
  if (pic) g += `<image href="${pic}" x="${p.bg.x}" y="${p.bg.y}" width="${p.bg.w}" opacity="${site ? .95 : .6}" preserveAspectRatio="xMinYMin meet"/>`;
  for (let i = 5; i < Math.max(p.w, p.h); i += 5) g += `<path d="${i < p.w ? `M${i} 0 V${p.h}` : ''}${i < p.h ? `M0 ${i} H${p.w}` : ''}" stroke="#fff" stroke-width=".05"/>`;
  if (p.poly.length) g += `<path d="${path(p.poly)}${ui.drawing ? '' : ' Z'}" fill="var(--p-site)" fill-opacity="${ui.drawing ? 0 : pic ? .3 : .85}" stroke="var(--p-ink)" stroke-width=".22" stroke-dasharray=".9 .35"/>`;
  g += p.ob.map(shape).join('') + (ui.drawing ? '' : `<g${site ? ' opacity=".45" style="pointer-events:none"' : ''}>${[...p.o].sort((a, b) => (b.k === 'area') - (a.k === 'area')).map(shape).join('')}</g>`);
  if (site) {
    if (!ui.drawing && canEdit()) p.poly.forEach((a, i) => { const b = p.poly[(i + 1) % p.poly.length]; g += dot({ x: (a[0] + b[0]) / 2, y: (a[1] + b[1]) / 2 }, .5 * z, '#fff', '', '', 'var(--p-sel)', 'm' + i); });
    p.poly.forEach((a, i) => { g += dot({ x: a[0], y: a[1] }, .85 * z, 'var(--p-sel)', '', '', '#fff', 'v' + i); });
  } else {
    if (drawTab && l) { const seen = new Set(); for (const [a, b, d] of [...l.tents, ...l.fires]) { const k = a.id + b.id; if (seen.has(k)) continue; seen.add(k); const n = P.near(a, b), x = (n[0] + n[2]) / 2, y = (n[1] + n[3]) / 2; g += `<g style="pointer-events:none"><path d="M${n[0]} ${n[1]} L${n[2]} ${n[3]}" stroke="var(--p-bad)" stroke-width="${[a.id, b.id].includes(ui.sel) ? .4 : .2}"/><rect x="${x - 1.6 * z}" y="${y - .65 * z}" width="${3.2 * z}" height="${1.3 * z}" rx=".3" fill="var(--p-bad)"/><text x="${x}" y="${y + .33 * z}" text-anchor="middle" font-size="${.95 * z}" font-weight="700" fill="#fff">${dec(d)} m</text></g>`; } }
    let over = ''; const ev = show('evac') || show('power') || show('water') ? evac().filter(r => r.ok) : [], xs = [];
    if (show('evac')) over += ev.map(r => line(r.pts, 'evac', .32)).join('');
    if (show('power')) { over += cables().map(c => line(c.pts, 'cable', .2)).join(''); xs.push(...crossEvac('power').map(c => [c, 'warn'])); }
    if (show('water')) { over += pipes().map(c => line(c.pts, { clean: 'clean', raw: 'rawl', grey: 'greyl' }[c.t], .24, c.can ? '.55 .45' : '')).join(''); xs.push(...crossEvac('water').map(c => [c, 'warn'])); }
    if (clinic() && show('flow')) { const f = flow(), x = P.flowCrosses(p, f); over += f.filter(q => q.pts).map(q => line(q.pts, { in: 'in', out: 'clean', sus: 'sus' }[q.t], q.t === 'sus' ? .38 : .28, q.t === 'out' ? '.7 .4' : '')).join(''); if (ui.tab === 'flow') xs.push(...x.dir.map(c => [c, 'warn']), ...x.sus.map(c => [c, 'xs'])); }
    g += `<g style="pointer-events:none">${over}${xs.map(([c, f]) => `<path d="M${fmt(c[0])} ${fmt(c[1] - .65)} l.65 .65 l-.65 .65 l-.65 -.65 Z" fill="var(--p-${f})" stroke="var(--p-ink)" stroke-width=".14"/>`).join('')}</g>`;
    g += p.ext.filter(e => e.t === 'hw' ? show('flow') || ui.tab === 'fire' && !clinic() : ui.tab === 'fire' || ui.all || ['ext', 'al'].includes(e.t) && (drawTab || ui.tab === 'evac')).map(mark).join('');
    g += p.gates.map(q => dot(q, 1.05 * z, ui.closed[q.id] ? 'var(--p-greyl)' : 'var(--p-evac)', ui.closed[q.id] ? '×' : q.n)).join('') + p.meets.map(q => dot(q, 1.2 * z, '#fff', q.n, 'var(--p-evac)', 'var(--p-evac)')).join('');
  }
  return g + `<path d="M${p.w - 11.5} ${p.h - .8} h10 m-10 -.4 v.8 m10 -.8 v.8" stroke="var(--p-ink)" stroke-width=".18" fill="none"/><text x="${p.w - 6.5}" y="${p.h - 1.2}" text-anchor="middle" font-size="1.1" font-weight="700" fill="var(--p-ink)">10 m</text>`;
}
const crossEvac = k => calc('x' + k, () => P.cross(k === 'power' ? cables().map(c => c.pts) : pipes().filter(c => !c.can).map(c => c.pts), evac().filter(r => r.ok).map(r => r.pts)).filter(c => !p.o.some(o => o.d && Math.hypot(P.door(o, .4)[0] - c[0], P.door(o, .4)[1] - c[1]) < 1.5)));
function legend() {
  const kinds = new Set(p.o.map(o => FILL[o.k] || o.k)), i = (c, x, text = '', pale = true) => `<span><i class="${pale ? 'pale' : ''}" style="background:${c}">${esc(text)}</i>${esc(x)}</span>`, lg = k => V('legend.' + k), out = [], v = k => `var(--p-${k})`;
  if (['draw', 'site', 'sign'].includes(ui.tab) || ui.all) for (const k of ['tent', 'wash', 'water', 'gen', 'heat', 'waste', 'area']) if (kinds.has(k)) out.push(i(v(k), lg(k)));
  if (p.ob.length) out.push(i(v('ob'), lg('ob')));
  if (ui.tab !== 'site') { if (show('evac')) out.push(i(v('evac'), lg('evac'))); else out.push(i(v('evac'), lg('gate'), 'A', false)); out.push(i('#fff', lg('meet'))); }
  if (show('power')) out.push(i(v('cable'), lg('cable')), i(v('warn'), lg('x'))); if (show('water')) out.push(i(v('clean'), lg('clean')), i(v('rawl'), lg('rawl')), i(v('greyl'), lg('greyl')), ...(show('power') ? [] : [i(v('warn'), lg('x'))]));
  if (ui.tab === 'fire' || ui.all) for (const k of new Set(p.ext.map(e => e.t))) if (k !== 'hw') out.push(i(k === 'ns' ? '#fff' : v(k), V('fire.items')[k][0], V('fire.items')[k][1], k === 'ns')); if (ui.tab === 'draw' && p.ext.some(e => e.t === 'ext')) out.push(i(v('ext'), V('fire.items').ext[0], 'g', false));
  if (clinic() && show('flow')) out.push(i(v('in'), lg('in')), i(v('clean'), lg('out')), i(v('sus'), lg('sus')), i(v('hw'), V('fire.items').hw[0], 'H', false), i(v('warn'), lg('xd')), i(v('xs'), lg('xs')));
  return `<div class="leg">${out.join('')}</div>`;
}

/* ---------- šoninės skiltys ---------- */
const inp = (path, label, value, extra = '') => `<label>${esc(label)}<input class="f" data-in="set" data-path="${path}" data-key="set${path}" inputmode="decimal" value="${esc(String(value).replace('.', ','))}" ${extra}></label>`;
const palette = list => `<div class="pal">${list.map(x => `<div>${btn(x.do, x.n, '', x.id, x.off ? ' disabled' : '').replace('</button>', x.left ? ` <span class="mut">${esc(x.left)}</span></button>` : '</button>')}${x.drop ? btn('dropItem', '×', 'sq2', x.id, ` aria-label="${esc(V('draw.drop', { name: x.n }))}"`) : ''}</div>`).join('')}</div>`;
function selBox() {
  const o = find(ui.sel), e = canEdit(), opts = [...p.o, ...(ui.tab === 'site' ? p.ob : []), ...p.gates.map(g => ({ id: g.id, n: `${V('draw.gate')} ${g.n}` })), ...p.meets.map(g => ({ id: g.id, n: `${V('draw.meet')} ${g.n}` })), ...p.ext.map(x => ({ id: x.id, n: V('fire.items')[x.t][0] }))];
  if (!e) return ''; const vertex = ui.sel[0] === 'v' && /^v\d+$/.test(ui.sel);
  const act = (k, name, cls = '', text = name) => btn('move', text, cls, k, ` aria-label="${esc(name)}"`), gens = p.o.filter(x => x.k === 'gen');
  return boxed(V('sel.title'), `<select class="f" data-in="sel" data-key="sel" aria-label="${s('sel.title')}"><option value="">${s('sel.none')}</option>${opts.map(x => `<option value="${esc(x.id)}"${x.id === ui.sel ? ' selected' : ''}>${esc(x.n)}</option>`).join('')}</select>
    ${o || vertex ? `<div class="nud">${act('l', V('sel.left'), '', '←')}${act('r', V('sel.right'), '', '→')}${act('u', V('sel.up'), '', '↑')}${act('d', V('sel.down'), '', '↓')}${o?.w && o.k !== 'tree' ? btn('turn', V('sel.turn'), 'w2') : ''}${o?.d ? btn('door', V('sel.door'), 'w2') : ''}${vertex && p.poly.length <= 3 ? '' : btn('take', V('sel.take'), 'w2')}${o?.w && !p.ob.includes(o) ? btn('editObj', V('sel.edit'), 'w4', o.id) : ''}</div>` : ''}
    ${o?.load && gens.length ? `<label>${s('sel.gen')}<select class="f" data-in="src" data-key="src"><option value="">${s('sel.noGen')}</option>${gens.map(g => `<option value="${esc(g.id)}"${g.id === o.src ? ' selected' : ''}>G${g.no}, ${dec(g.kw || 0)} kW</option>`).join('')}</select></label>` : ''}
    ${o && clinic() && p.gates.includes(o) ? `<label>${s('sel.gate')}<select class="f" data-in="gate" data-key="gate">${Object.entries(V('sel.gates')).map(([k, n]) => `<option value="${k}"${o.r === k ? ' selected' : ''}>${esc(n)}</option>`).join('')}</select></label>` : ''}`);
}
const SIDE = {
  site: () => !canEdit() ? '' : boxed(V('site.title'), `<p>${s(ui.drawing ? 'site.drawing' : 'site.drag')}</p>${ui.drawing ? btn('closePoly', V('site.close'), 'p', '', p.poly.length < 3 ? ' disabled' : '') : `<div class="nums2">${Object.entries(V('site.shapes')).map(([k, n]) => btn('shape', n, '', k)).join('')}</div><p><b>${s('site.area', { a: Math.round(P.area(p.poly)), f: Math.round(P.fence(p.poly)) })}</b></p>`}`)
    + (ui.drawing ? '' : boxed(V('site.obst'), `<div class="nums2">${Object.entries(V('site.obs')).map(([k, n]) => btn('obst', n, '', k)).join('')}</div>${p.ob.some(o => o.id === ui.sel) ? `<div class="nums2">${inp('ob.w', V('site.w'), find(ui.sel).w)}${inp('ob.h', V('site.h'), find(ui.sel).h)}</div>` : ''}`) + selBox())
    + boxed(V('site.size'), `<div class="nums2">${inp('w', V('site.w'), p.w)}${inp('h', V('site.h'), p.h)}</div>`) + (p.bg ? boxed(V('place.bg'), `<p class="mut">${s('site.bgNote')}</p><div class="nums2">${inp('bg.w', V('site.bgW'), p.bg.w)}${inp('bg.x', V('site.bgX'), p.bg.x)}${inp('bg.y', V('site.bgY'), p.bg.y)}</div>${btn('bgOff', V('place.bgOff'))}`) : ''),
  draw: () => {
    const e = canEdit(), left = lay().left, more = (kit(R.kind).more || []).map((m, i) => { const used = p.items.filter(o => o.kit === m.n).length; return { do: 'more', id: String(i), n: m.n, left: m.qty ? V('draw.left', { n: Math.max(0, m.qty - used), all: m.qty }) : '', off: m.qty && used >= m.qty }; });
    return checkBox(drawChecks()) + (e ? selBox() + boxed('', btn('auto', V('draw.auto'), 'g')) + (left.length ? boxed(V('draw.unplaced'), palette(left.map(it => ({ do: 'putItem', id: it.id, n: it.n, drop: true })))) : '')
      + boxed(V('draw.add'), palette([...more, { do: 'gate', id: '', n: V('draw.gate') }, { do: 'meet', id: '', n: V('draw.meet') }]) + btn('own', V('draw.own'), 'g') + `<p class="mut">${s('draw.ownNote')}</p>`)
      + boxed('', `<div class="nums2">${inp('set.hh', V('draw.hh'), p.set.hh)}${clinic() ? '' : inp('set.fire', V('draw.fire'), p.set.fire) + inp('set.people', V('draw.people'), p.set.people)}</div>`) : '');
  },
  power: () => {
    const gens = p.o.filter(o => o.k === 'gen'), us = P.users(p), sum = a => a.reduce((x, o) => x + o.load, 0), lost = us.filter(o => !gens.some(g => g.id === o.src)), n = crossEvac('power').length;
    return boxed(V('power.title'), `${gens.map(g => { const w = sum(us.filter(o => o.src === g.id)), r = w / ((g.kw || .001) * 1000); return `<div class="meter ${r > 1 ? 'over' : r > .85 ? 'edge' : ''}"><div class="row"><b class="grow" style="flex-basis:60px">G${g.no}</b><span>${s('power.of', { a: dec(w / 1000), b: dec(g.kw || 0) })}${r > 1 ? `, <b>${s('power.over')}</b>` : r > .85 ? `, ${s('power.edge')}` : ''}</span></div><i><b style="width:${Math.min(100, Math.round(r * 100))}%"></b></i></div>`; }).join('') || `<p>${s('power.none')}</p>`}
      <p>${s('power.total', { a: dec(sum(us) / 1000), b: dec(gens.reduce((a, g) => a + (g.kw || 0), 0)), m: Math.round(cables().reduce((a, c) => a + P.len(c.pts), 0)) })}${lost.length ? ` <b>${s('power.lost', { names: names(lost) })}</b>` : ''}</p>
      ${canEdit() ? `<label class="chk row"><input type="checkbox" data-in="cold" data-key="cold" style="width:22px;height:22px"${p.set.cold ? ' checked' : ''}>${s('power.cold')}</label>${btn('share', V('power.share'))}` : ''}<p>${n ? s('power.cross', { n, spots: plural(n, 'spots') }) : s('power.noCross')}</p>`) + selBox();
  },
  water: () => {
    const src = P.clean(p), raw = P.one(p, 'raw'), gr = P.one(p, 'grey'), want = clinic() ? p.set.sim.n * p.set.per : p.set.people * p.set.norm, cap = src?.cap || 0, w = p.o.filter(P.wc), kitchen = p.o.find(o => o.role === 'kitchen'), n = crossEvac('water').length, m = o => V('water.m', { n: dec(Math.min(...w.map(q => P.gap(q, o)))) }), no = V('water.none');
    return boxed(V('water.title'), kv([[V('water.need.' + R.kind), V('water.l', { n: want })], [V('water.have'), src ? V('water.l', { n: cap }) : no, !src], ...(src && want ? [[V('water.last'), V('water.days', { n: dec(cap / want), d: V('water.d.' + R.kind) }), cap < want]] : []), ...(p.o.some(o => o.k === 'water') ? [[V('water.raw'), raw ? V('water.marked') : no, !raw]] : []), [V('water.grey'), gr ? gr.cap && want ? V('water.greyFull', { n: gr.cap, h: dec(gr.cap / want * (clinic() ? p.set.sim.h : 24)) }) : V('water.marked') : no, !gr], ...(src && w.length ? [[V('water.wcWater'), m(src)]] : []), ...(kitchen && w.length ? [[V('water.wcKitchen'), m(kitchen)]] : [])])
      + (canEdit() ? inp(clinic() ? 'set.per' : 'set.norm', V(clinic() ? 'water.per' : 'water.norm'), clinic() ? p.set.per : p.set.norm) : '') + `<p class="mut">${s('water.note')}</p><p>${n ? s('power.cross', { n, spots: plural(n, 'spots') }) : s('power.noCross')}</p>`) + selBox();
  },
  fire: () => {
    const e = canEdit(), stock = kit(R.kind).stock || {}, cnt = k => p.ext.filter(x => x.t === k).length, items = Object.entries(V('fire.items')).filter(([k]) => k !== 'hw'), o = find(ui.sel);
    return checkBox(fireChecks(), e ? btn('autoFire', V('fire.auto'), 'g') : '') + boxed(V('fire.stock'), kv(items.filter(([k]) => cnt(k) || stock[k] != null).map(([k, [n]]) => [n, stock[k] != null ? V('fire.of', { n: cnt(k), all: stock[k] }) : String(cnt(k)), stock[k] != null && cnt(k) > stock[k]])) + `<p class="mut">${s('fire.note')}</p>`)
      + (e ? selBox() + boxed(o?.w ? V('fire.addTo', { name: o.n }) : V('fire.add'), palette(items.map(([k, [n]]) => ({ do: 'ext', id: k, n })))) : '');
  },
  evac: () => boxed(V('evac.gates'), `<div class="pal">${p.gates.map(g => `<div>${btn('closeGate', g.n, ui.closed[g.id] ? '' : 'g', g.id, ` aria-pressed="${!!ui.closed[g.id]}"`).replace('</button>', ` <span class="mut">${s(ui.closed[g.id] ? 'evac.shut' : 'evac.open')}</span></button>`)}</div>`).join('')}</div><p class="mut">${s('evac.note')}</p>`) + boxed(V('evac.routes'), kv(evac().map(r => [r.o.n, r.ok ? V(r.m ? 'evac.toMeet' : 'evac.to', { gate: r.g.n, meet: r.m?.n, n: Math.round(r.L) }) : V('evac.no'), !r.ok]))) + selBox(),
  flow: () => {
    const f = flow(), rl = riskList(), a = rl.filter(r => r.lvl === 2).length, b = rl.filter(r => r.lvl === 1).length, q = P.queue(p), r = P.roles(p), F = (k, v) => V('flow.' + k, v), hm = m => m < 1 ? F('zero') : m < 60 ? F('min', { n: Math.round(m) }) : F('hm', { h: Math.floor(m / 60), m: Math.round(m % 60) }), row = (k, v, x) => [V('flow.rows')[k], v, x], e = canEdit();
    const adds = [!r.sc && 'post', !r.iso && 'iso', r.iso && !r.c && 'gate', !r.wi && 'wi', !r.w2 && 'w2', 'hw', !P.one(p, 'waste') && 'waste'].filter(Boolean);
    return boxed(a || b ? F('risks', { a: `${a} ${plural(a, 'flow.high')}`, b: `${b} ${plural(b, 'flow.mid')}` }) : F('none'), checkList(rl)) + (e ? boxed(F('add'), palette(adds.map(k => ({ do: 'flowAdd', id: k, n: V('flow.adds')[k] })))) + selBox() : '')
      + boxed(F('day'), kv([row('sus', String(q.sus)), row('ps', q.ps ? F('upto', { n: q.ps }) : F('zero'), !!q.ps), row('hours', q.hours ? F('h', { n: dec(q.hours) }) : F('zero'), !!q.hours), ...(r.iso ? [row('pi', F('upto', { n: q.pi }))] : []), row('p1', F('fits', { n: q.p1, c: q.cap1 }), q.p1 > q.cap1), row('p2', r.w2 ? F('fits', { n: q.p2, c: q.cap2 }) : F('noPlace', { n: q.p2 }), !r.w2 || q.p2 > q.cap2), row('reg', hm(q.reg)), row('doc', hm(q.doc)), row('over', q.over > 5 ? F('late', { t: hm(q.over) }) : F('onTime'), q.over > 5)])
        + (e ? `<div class="nums2">${Object.entries(V('flow.sim')).map(([k, n]) => inp('sim.' + k, n, p.set.sim[k])).join('')}</div><label class="chk row"><input type="checkbox" data-in="rush" data-key="rush" style="width:22px;height:22px"${p.set.sim.rush ? ' checked' : ''}><span class="grow" style="flex-basis:180px">${s('flow.rush')}</span></label>` : '') + `<p class="mut">${s('flow.note')}</p>`)
      + boxed(F('paths'), kv(f.map(x => [`${nameF(x.A)} → ${nameF(x.B)}`, x.pts ? V('water.m', { n: Math.round(x.L) }) : F('noPath'), !x.pts])));
  },
  sign: () => {
    const all = signList(), may = R.sign && R.active && ui.no == null, cur = all.find(a => a.id === ui.sign) || all[0], lang = signLang(), n = z => all.filter(a => !z || a.size === z).reduce((x, a) => x + a.now, 0), S = k => V('sign.' + k); if (!cur) return ''; const [loc, en] = signText(cur);
    const row = a => `<div class="srow${a === cur ? ' on' : ''}"><button type="button" data-do="signSee" data-id="${esc(a.id)}" data-key="signSee${esc(a.id)}"><b>${esc(signName(a))}</b><br><span class="mut">${esc([a.why, a.size].filter(Boolean).join(', '))}</span></button><div class="q">${may ? btn('signQ', '−', 'sq2', '-' + a.id, ` aria-label="${s('sign.less', { name: signName(a) })}"${a.now ? '' : ' disabled'}`) : ''}<b>${a.now}</b>${may ? btn('signQ', '+', 'sq2', '+' + a.id, ` aria-label="${s('sign.more', { name: signName(a) })}"`) : ''}</div>${may && a.q !== a.now ? btn('signBack', V('sign.back', { n: a.q }), 't', a.id) : ''}</div>`;
    return boxed(S('need'), `<label>${s('sign.lang')}<select class="f" data-in="lang" data-key="lang"${may ? '' : ' disabled'}>${Object.entries(V('sign.langs')).map(([k, x]) => `<option value="${k}"${k === lang ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label><p><b>${s('sign.total', { n: n(), a3: n('A3'), a4: n('A4') })}</b></p>${may ? '' : `<p class="mut">${s('sign.only')}</p>`}<label class="chk row"><input type="checkbox" data-in="a4" data-key="a4" style="width:22px;height:22px"${ui.a4 ? ' checked' : ''}>${s('sign.a4')}</label>${btn('signPrint', V('sign.allGo', { n: n() }), 'g', 'all', n() ? '' : ' disabled')}<p class="mut">${s('sign.arrows')}</p>${may && all.some(a => a.q !== a.now) ? btn('signReset', S('reset'), 't') : ''}`)
      + boxed(signName(cur), `<div class="signp" id="signp">${signSvg(cur, ui.dir)}</div>${cur.pic === 'arrow' ? `<label>${s('sign.dir')}<select class="f" data-in="dir" data-key="dir">${Object.entries(V('sign.dirs')).map(([k, x]) => `<option value="${k}"${k === ui.dir ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>` : ''}
        ${may ? `<label>${s('sign.local')}<input class="f" data-in="txLoc" data-id="${esc(cur.id)}" data-key="txLoc" maxlength="120" value="${esc(loc)}"></label><label>${s('sign.en')}<input class="f" data-in="txEn" data-id="${esc(cur.id)}" data-key="txEn" maxlength="120" value="${esc(en)}"></label>` : ''}${!loc || !en ? `<p class="err">${s('sign.noTr')}</p>` : ''}<p class="mut">${s('sign.check')}</p>${btn('signPrint', S('one'), '', cur.id)}${may && cur.g === 'own' ? btn('signDrop', S('remove'), 't bad', cur.id) : ''}`)
      + [...new Set(all.map(a => a.g))].map(g => boxed(V('sign.groups')[g], `<div>${all.filter(a => a.g === g).map(row).join('')}</div>`)).join('') + (may ? boxed('', btn('signOwn', S('addOwn'), 'g')) : '');
  },
};
const side = () => SIDE[ui.tab]();

/* ---------- ženklai ---------- */
const PIC = { arrow: 'M18 42 H58 V26 L84 50 L58 74 V58 H18 Z', run: 'M18 12 H56 V30 H48 V20 H26 V80 H48 V70 H56 V88 H18 Z M40 44 H66 V32 L88 50 L66 68 V56 H40 Z', meet: 'M50 16 a11 11 0 1 0 .1 0 Z M32 84 V52 q0 -10 10 -10 H58 q10 0 10 10 V84 Z', drop: 'M50 14 C62 36 74 46 74 62 A24 24 0 0 1 26 62 C26 46 38 36 50 14 Z', fire: 'M52 12 C56 30 76 38 76 62 A26 26 0 0 1 24 62 C24 48 34 44 36 32 C44 36 46 42 46 48 C52 40 54 26 52 12 Z', ext: 'M38 34 H62 V86 H38 Z M44 24 H56 V34 H44 Z M56 24 L76 16 V24 L56 30 Z', plus: 'M40 16 H60 V40 H84 V60 H60 V84 H40 V60 H16 V40 H40 Z', bin: 'M26 30 H74 L68 86 H32 Z M20 20 H80 V28 H20 Z', mask: 'M20 38 Q50 24 80 38 V56 Q70 78 50 78 Q30 78 20 56 Z', no: 'M30 44 H70 V56 H30 Z', home: 'M50 16 L86 48 H76 V84 H24 V48 H14 Z' };
const signLang = () => R.signs.lang || 'lt', LI = { lt: 0, en: 1, es: 2, fr: 3 };
function signList() {
  const q = R.signs.q || {}, own = (R.signs.own || []).map(a => ({ id: a.id, g: 'own', q: a.q, why: '', tone: 'name', pic: 'home', size: 'A4', lt: a.lt }));
  return [...P.signs(p, R.kind, flow()).map(a => ({ ...a, why: V('sign.why')[a.why], lt: a.name || V('sign.tx')[a.id][0] })), ...own].map(a => ({ ...a, now: q[a.id] ?? a.q }));
}
/* [vietine kalba, angliškai]: įrašytas tekstas, jei jo nėra – paruoštas vertimas */
function signText(a) {
  const mine = R.signs.tx?.[a.id] || {}, lang = signLang(), tr = a.name ? V('sign.names')[a.name.toLowerCase()] : V('sign.tx')[a.id]?.slice(1), ready = l => l === 'lt' ? a.lt : l === 'oth' ? '' : tr?.[LI[l] - 1] || '';
  return [mine[lang] ?? ready(lang), mine.en ?? ready('en')];
}
/* kaip ženklas vadinamas sąraše: kitomis kalbomis – angliškai */
const signName = a => KALBA.now === 'lt' ? a.lt : signText(a)[1] || a.lt;
const wrapText = (x, m) => x.split(/\s+/).filter(Boolean).reduce((o, w) => { const l = o[o.length - 1]; if (l && (l + ' ' + w).length <= m) o[o.length - 1] = l + ' ' + w; else o.push(w); return o; }, []);
function signSvg(a, dir = 'r', cls = '') {
  const [loc, en] = signText(a), same = loc.trim().toLowerCase() === en.trim().toLowerCase(), l1 = wrapText(loc || en || a.lt, 17), l2 = loc && !same ? wrapText(en, 28) : [], fit = (l, max, m, w) => Math.min(max, 186 / (Math.max(...l.map(x => x.length), m) * w)), f1 = Math.min(fit(l1, 32, 1, .56), 88 / Math.max(1, l1.length) / 1.12), f2 = l2.length ? Math.min(fit(l2, 17, 1, .52), 38 / l2.length / 1.15) : 0;
  const h1 = l1.length * f1 * 1.12, h2 = l2.length * f2 * 1.15, top = 145 + (148 - h1 - h2 - (h2 ? 9 : 0)) / 2, rot = a.pic === 'arrow' && dir !== 'r' ? ` rotate(${dir === 'l' ? 180 : -90} 50 50)` : '';
  return `<svg class="sg ${cls}" viewBox="0 0 210 297" role="img" aria-label="${s('sign.preview')}: ${esc([loc, en].filter(Boolean).join(' / '))}"><rect width="210" height="297" fill="#fff"/><rect class="t-${a.tone}" width="210" height="140"/><path class="pic${a.tone === 'warn' ? ' dark' : ''}" fill-rule="evenodd" transform="translate(50 15) scale(1.1)${rot}" d="${PIC[a.pic]}"/>${l1.map((x, i) => `<text x="105" y="${fmt(top + f1 * .82 + i * f1 * 1.12)}" text-anchor="middle" font-size="${fmt(f1)}" font-weight="800">${esc(x)}</text>`).join('')}${l2.map((x, i) => `<text x="105" y="${fmt(top + h1 + 9 + f2 * .82 + i * f2 * 1.15)}" text-anchor="middle" font-size="${fmt(f2)}" font-weight="500">${esc(x)}</text>`).join('')}</svg>`;
}
const setSign = fn => { R.signs = P.copy(R.signs); fn(R.signs); signsChanged(); draw(); };
const paper = html => { $('sheet').innerHTML = html; window.print(); };
function printSigns(id) {
  const size = a => ui.a4 ? 'A4' : a.size; if (id !== 'all') { const a = signList().find(x => x.id === id); return paper(signSvg(a, ui.dir, size(a))); }
  const list = signList().filter(a => a.now).sort((a, b) => size(a).localeCompare(size(b))); if (!list.length) return toast(V('sign.none'));
  paper(list.flatMap(a => Array.from({ length: a.now }, (_, i) => signSvg(a, i % 2 ? 'l' : 'r', size(a)))).join(''));
}
function printPlan() {
  const info = [`${V('paper.mission')}: ${M.name}${M.kind === 'pratybos' ? ` (${V('paper.exercise')})` : ''}`, `${V('paper.day')}: ${day(R.day)}`, `${V('paper.spot')}: ${spotText()}`, ui.no == null && (!R.pub_no || !R.same && R.can) ? V('paper.draft') : `${V('paper.by')}: ${R.pub_by}, ${when(R.pub_at)}`, V('paper.printed', { at: when(new Date()), by: access.name })], was = ui.tab, sel = ui.sel;
  if (['place', 'site'].includes(was)) ui.tab = 'draw'; ui.sel = ''; const html = `<div class="sheet1"><h1>${esc(R.name)}. ${esc(V('tabs.' + ui.tab))}</h1><p>${esc(info.join(' · '))}</p><div class="svgbox th-light"><svg viewBox="0 0 ${p.w} ${p.h}">${svgIn()}</svg>${legend()}</div></div>`; ui.tab = was; ui.sel = sel; paper(html);
}

/* ---------- keitimas ---------- */
const snapState = () => JSON.stringify(p);
function edit(fn, sel) { if (!canEdit()) return; const was = snapState(), r = fn(p); if (snapState() === was) { if (sel !== undefined) ui.sel = sel; return draw(); } ui.hist = [...ui.hist.slice(-40), was]; if (sel !== undefined) ui.sel = sel; else if (typeof r === 'string') ui.sel = r; changed(); draw(); }
function place(id, x, y) {
  if (/^v\d+$/.test(id)) { p.poly[+id.slice(1)] = [clamp(half(x), .5, p.w - .5), clamp(half(y), .5, p.h - .5)]; for (const g of p.gates) [g.x, g.y] = P.snap(p.poly, g.x, g.y); return; }
  const o = find(id); if (!o) return;
  if (p.gates.includes(o)) { [o.x, o.y] = P.snap(p.poly, x, y); return; }
  const fine = p.ext.includes(o) ? v => Math.round(v * 4) / 4 : half; o.x = clamp(fine(x), 0, p.w - (o.w || 0)); o.y = clamp(fine(y), 0, p.h - (o.h || 0));
}
let drag = null;
const point = e => { const v = $('plan'), q = v.createSVGPoint(); q.x = e.clientX; q.y = e.clientY; const r = q.matrixTransform(v.getScreenCTM().inverse()); return [r.x, r.y]; };
addEventListener('pointerdown', e => {
  const v = e.target.closest?.('#plan'); if (!v || e.button) return; const [x, y] = point(e);
  if (ui.drawing) { if (canEdit()) edit(q => { q.poly.push([clamp(half(x), .5, q.w - .5), clamp(half(y), .5, q.h - .5)]); }, ''); return; }
  const g = e.target.closest('[data-id]'); let id = g?.dataset.id || ''; if (!canEdit()) { return; }
  if (!id) { if (ui.sel) { ui.sel = ''; draw(); } return; }
  const was = snapState(); if (/^m\d+$/.test(id)) { const i = +id.slice(1), a = p.poly[i], b = p.poly[(i + 1) % p.poly.length]; p.poly.splice(i + 1, 0, [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]); id = 'v' + (i + 1); }
  const o = /^v\d+$/.test(id) ? { x: p.poly[+id.slice(1)][0], y: p.poly[+id.slice(1)][1] } : find(id); if (!o) return;
  drag = { id, dx: x - o.x, dy: y - o.y, was, pid: e.pointerId }; ui.sel = id; reSvg(); try { v.setPointerCapture(e.pointerId); } catch { /* palikta */ }
});
addEventListener('pointermove', e => { if (!drag || e.pointerId !== drag.pid || !$('plan')) return; const [x, y] = point(e), was = snapState(); place(drag.id, x - drag.dx, y - drag.dy); if (snapState() !== was) reDrag(); });
/* tempiant neperskaičiuojami keliai: jie nubraižomi iš naujo paleidus */
let frame = 0; const reDrag = () => { if (!frame) frame = requestAnimationFrame(() => { frame = 0; if (!drag) return; const t0 = ui.tab, a = ui.all; if (!['draw', 'site', 'fire', 'sign'].includes(t0) || a) { ui.tab = 'sign'; ui.all = false; } reSvg(); ui.tab = t0; ui.all = a; }); };
const drop = e => { if (!drag || e.pointerId !== drag.pid) return; const d = drag; drag = null; if (snapState() !== d.was) { ui.hist = [...ui.hist.slice(-40), d.was]; changed(); } draw(); };
addEventListener('pointerup', drop); addEventListener('pointercancel', drop);

/* ---------- dialogai ---------- */
const dlg = $('dlg'); dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.className = ''; });
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:not([type=hidden]),select,textarea,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const f = e.target, all = f.querySelectorAll('.ft button'), err = $('derr'); all.forEach(b => { b.disabled = true; }); err.hidden = true;
    let r; try { r = await go(new FormData(f)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); load(null, true).catch(() => {}); return; } }
    all.forEach(b => { b.disabled = false; }); if (r) { err.textContent = r; err.hidden = false; err.scrollIntoView({ block: 'nearest' }); } else dlg.close();
  };
}
const sure = (title, text, yes, go, cls = 'p') => form(title, `<p>${esc(text)}</p>`, yes, go, cls);
function newPlan(kind) {
  const k = kit(kind), copies = M.plans.filter(x => x.kind === kind && (x.can || x.pub_no)), lead = kind === 'clinic' && !M.me.clinic;
  form(V('newOf.' + kind), `<label>${s('create.name')}<input class="f" name="name" maxlength="120" value="${s('create.names.' + kind)}"></label><label>${s('create.day.' + kind)}<input class="f" type="date" name="day" value="${esc(M.today)}"></label>${lead ? `<p class="mut">${s('leadHint')}</p>` : ''}
    <label>${s('create.start')}<select class="f" name="start"><option value="">${s('create.empty')}</option>${(k.examples || []).map(x => `<option value="e:${esc(x.id)}">${s('create.example', { name: x.n })}</option>`).join('')}${copies.map(x => `<option value="p:${esc(x.id)}">${s('create.copy', { name: x.name })}</option>`).join('')}</select></label>`, V('create.go'), async f => {
    if (!f.get('name').trim()) return T('errors.plan_name'); if (!f.get('day')) return T('errors.plan_day');
    const from = f.get('start'); let doc, spot = {};
    if (from[0] === 'e') doc = P.whole(k.examples.find(x => x.id === from.slice(2)).doc, kind, k);
    else if (from[0] === 'p') { const x = await api.plan.state(from.slice(2)); doc = P.whole(x.doc, kind, k); doc.bg = null; spot = { lat: x.lat, lng: x.lng }; }
    else { doc = P.fresh(kind, k); P.auto(doc, kind); }
    const id = await api.plan.add(route().id, kind, { name: f.get('name'), day: f.get('day'), ...spot, doc }); location.hash = `${encodeURIComponent(route().id)}/${encodeURIComponent(id)}`;
  });
}
/* daikto duomenys: naujas (keli vienodi) arba esamas */
const KINDS = { base: ['tent', 'wash', 'gen', 'heat', 'fuel', 'water', 'raw', 'grey', 'waste', 'area', 'light', 'car', 'box'], clinic: ['tent', 'area', 'post', 'wash', 'gen', 'heat', 'fuel', 'water', 'clean', 'raw', 'grey', 'waste', 'car', 'box'] };
const ROLES = (kind, k) => kind === 'base' ? k === 'tent' ? ['', 'kitchen'] : k === 'wash' ? ['wc', 'sh'] : [] : k === 'tent' || k === 'area' ? ['', 'wz', 're', 'w2', 'tr', 'ph', 'iso'] : k === 'wash' ? ['wp', 'wd', 'wi', 'sh'] : [];
function objForm(o) {
  const f = (k, v, extra = '') => `<label data-f="${k}">${s('obj.' + k)}<input class="f" name="${k}" inputmode="decimal" autocomplete="off" value="${esc(v == null ? '' : String(v).replace('.', ','))}" ${extra}></label>`, opt = (list, cur, name) => list.map(x => `<option value="${x}"${x === (cur || '') ? ' selected' : ''}>${esc(name(x))}</option>`).join(''), k0 = o?.k || 'tent';
  form(V(o ? 'obj.edit' : 'obj.new'), `<label>${s('obj.k')}<select class="f" name="k">${opt([...new Set([...KINDS[R.kind], k0])], k0, x => V('obj.kinds')[x])}</select></label><label>${s('obj.n')}<input class="f" name="n" maxlength="60" autocomplete="off" value="${esc(o?.n || '')}"></label>
    <div class="nums2">${f('w', o && Math.max(o.w, o.h))}${f('h', o && Math.min(o.w, o.h))}${f('hh', o ? o.hh || p.set.hh : '')}${R.kind === 'base' ? f('beds', o?.beds || 0) : ''}${f('load', o?.load || 0)}${f('kw', o?.kw)}${f('cap', o?.cap)}${o ? '' : f('qty', 1)}</div>
    <label data-f="role">${s('obj.role')}<select class="f" name="role"></select></label><div class="nums2"><label data-f="wat">${s('obj.wat')}<select class="f" name="wat">${opt(['', 'pipe', 'can'], o?.wat, x => V('obj.lines')[x])}</select></label><label data-f="grey">${s('obj.grey')}<select class="f" name="grey">${opt(['', 'pipe', 'can'], o?.grey, x => V('obj.lines')[x])}</select></label></div>
    <label class="chk row" data-f="cold"><input type="checkbox" name="cold" style="width:22px;height:22px"${o?.cold ? ' checked' : ''}>${s('obj.cold')}</label><p class="mut" data-f="gap">${s('obj.gap')}</p>`, T('save'), d => {
    const k = d.get('k'), on = fieldsOf(k), w = num(d.get('w')), h = num(d.get('h')), e = x => V('obj.e')[x], v = { k, n: d.get('n').trim() }; if (!v.n) return e('n'); if ([w, h].some(x => x < .3 || x > 60)) return e('size');
    if (on.includes('hh')) { v.hh = num(d.get('hh')); if (v.hh < 1 || v.hh > 8) return e('hh'); } if (on.includes('kw')) { v.kw = num(d.get('kw')); if (v.kw <= 0 || v.kw > 1000) return e('kw'); }
    for (const x of ['beds', 'load', 'cap']) v[x] = on.includes(x) ? clamp(Math.round(num(d.get(x))), 0, 100000) || undefined : undefined; for (const x of ['role', 'wat', 'grey']) v[x] = on.includes(x) && d.get(x) || undefined; v.cold = on.includes('cold') && d.get('cold') ? true : undefined; const qty = o ? 1 : Math.round(num(d.get('qty'))); if (qty < 1 || qty > 30) return e('qty');
    edit(q => {
      if (o) for (const x of [q.o.find(y => y.id === o.id), q.items.find(y => y.id === o.id)]) { if (!x) continue; const tall = x.h > x.w; Object.assign(x, v, tall ? { w: Math.min(w, h), h: Math.max(w, h) } : { w: Math.max(w, h), h: Math.min(w, h) }); if (!['tent', 'wash'].includes(k)) delete x.d; }
      else { let id = ''; for (let i = 1; i <= qty; i++) id = put(q, { ...v, n: qty > 1 ? `${v.n} ${i}` : v.n, w: Math.max(w, h), h: Math.min(w, h) }); ui.sel = id; }
      P.numberGens(q); P.doors(q);
    });
  });
  const upd = () => { const k = $('dform').k.value, on = fieldsOf(k), sel = $('dform').role, cur = sel.value || o?.role || ''; for (const x of dlg.querySelectorAll('[data-f]')) x.hidden = !on.includes(x.dataset.f); const list = ROLES(R.kind, k); sel.innerHTML = opt(list, list.includes(cur) ? cur : list[0], x => V('obj.roles')[x]); };
  $('dform').k.onchange = upd; upd();
}
const fieldsOf = k => ['w', 'h', 'qty', ...(k === 'tent' ? ['hh', 'beds', 'gap'] : []), ...(k === 'gen' ? ['kw'] : ['fuel', 'car', 'raw', 'grey', 'area', 'post', 'clean'].includes(k) ? [] : ['load', 'cold']), ...(['water', 'raw', 'grey', 'clean', 'fuel'].includes(k) ? ['cap'] : []), ...(ROLES(R.kind, k).length ? ['role'] : []), ...(['tent', 'wash'].includes(k) ? ['wat', 'grey'] : [])];
/* padeda daiktą laisvoje vietoje ir įtraukia į reikalingų sąrašą */
function put(q, o) { const id = o.id || P.uid(), [x, y] = P.free(q, o.w, o.h), it = { ...o, id }; if (!q.items.some(i => i.id === id)) q.items.push(it); const placed = { ...it, x, y }; if (placed.load) { const g = q.o.filter(z => z.k === 'gen'); if (g.length) placed.src = g.map(z => [P.users(q).filter(u => u.src === z.id).reduce((a, u) => a + u.load, 0) - (z.kw || 0) * 1000, z.id]).sort((a, b) => a[0] - b[0])[0][1]; } q.o.push(placed); P.numberGens(q); P.doors(q); return id; }

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const direct = async (b, run) => { b.disabled = true; try { await run(); } catch (e) { console.warn(e); toast(errT(e)); } if (b.isConnected) b.disabled = false; };
const act = what => async () => { await save(); await api.plan.act(R.id, R.version, what); dlg.close(); await load(null, true); };
const nextGate = () => 'ABCDEFGH'.split('').find(n => !p.gates.some(g => g.n === n)) || '+';
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), new: b => newPlan(b.dataset.id), map: () => { mapOn = true; try { sessionStorage.setItem('lemtis-zemelapis', '1'); } catch { /* privatus langas */ } draw(); },
  tab: b => { if (ui.drawing && p.poly.length < 3 && !['site', 'place'].includes(b.dataset.id)) return toast(V('site.unfinished')); ui.tab = b.dataset.id; ui.drawing = ui.drawing && p.poly.length < 3; if (ui.tab !== 'evac') ui.closed = {}; if (/^v\d+$/.test(ui.sel)) ui.sel = ''; draw(); if (b.closest('main>.row')) document.querySelector('.tabs').scrollIntoView({ block: 'start' }); }, undo: () => { if (!ui.hist.length) return; p = JSON.parse(ui.hist.pop()); ui.sel = ''; ui.drawing = p.poly.length < 3; changed(); draw(); },
  zoom: b => { ui.zoom = clamp(ui.zoom + b.dataset.id * .5, 1, 4); draw(); }, print: printPlan,
  confirm: () => { const notes = [...drawChecks(), ...fireChecks(), ...(clinic() ? riskList() : [])].filter(c => !c.ok); form(V('confirmSure'), `<p>${s('confirmText')}</p>${R.lat == null ? `<p><b>${s('noSpot')}.</b></p>` : ''}${notes.length ? `<p><b>${s('confirmNotes', { n: notes.length })}</b></p>${checkList(notes)}` : ''}`, V('confirmGo'), async () => { await act('confirm')(); toast(V('confirmDone')); }, notes.length ? 'c' : 'p'); },
  archive: () => sure(V('archiveSure'), V('archiveText'), V('archive'), act('archive'), 'c'), restore: b => direct(b, act('restore')), seen: b => direct(b, act('seen')),
  viewPub: b => direct(b, async () => { await save(); await load(R.pub_no, true); }), viewOld: b => direct(b, async () => { await save(); await load(+b.dataset.id, true); }), viewNow: b => direct(b, () => load(null, true)),
  here: b => { b.disabled = true; navigator.geolocation.getCurrentPosition(q => { b.disabled = false; mapView = null; setSpot(q.coords.latitude, q.coords.longitude); draw(); }, () => { b.disabled = false; toast(V('place.hereFail')); }, { timeout: 15e3, enableHighAccuracy: true }); },
  photo: () => $('pfile').click(), see: b => { const src = leafs[b.dataset.id]; if (!src) return; dlg.className = 'wide'; dlg.innerHTML = `<div class="in"><img class="big" alt="" src="${src}"><div class="ft"><button type="button" class="b" data-do="close">${t('done')}</button></div></div>`; dlg.showModal(); },
  photoOff: b => sure(V('place.offSure'), '', V('place.off'), async () => { const id = b.dataset.id; await api.plan.photoOff(id); R.photos = R.photos.filter(f => f.id !== id); if (p.bg?.id === id) { p.bg = null; changed(); } draw(); }, 'c'),
  bgOn: b => edit(q => { q.bg = { id: b.dataset.id, x: 0, y: 0, w: q.w }; }), bgOff: () => edit(q => { q.bg = null; }),
  shape: b => sure(V('site.shapeSure'), V('site.shapeText'), V('site.change'), () => { const k = b.dataset.id; edit(q => { q.poly = k === 'free' ? [] : P.shape(R.kind, k); q.o = []; q.ext = []; q.gates = []; q.meets = []; if (k === 'free') q.ob = []; else { q.w = Math.max(q.w, P.SIZE[R.kind][0]); q.h = Math.max(q.h, P.SIZE[R.kind][1]); } }, ''); ui.drawing = k === 'free'; draw(); }),
  closePoly: () => { ui.drawing = false; draw(); }, obst: b => edit(q => { const [w, h] = { bld: [10, 7], tree: [3, 3], wet: [8, 5] }[b.dataset.id], id = P.uid(); q.ob.push({ id, n: V('site.obs')[b.dataset.id], k: b.dataset.id, x: half(q.w / 2 - w / 2), y: half(q.h / 2 - h / 2), w, h }); return id; }),
  auto: () => { const go = () => { edit(q => P.auto(q, R.kind), ''); }; if (p.o.length) sure(V('draw.autoSure'), V('draw.autoText'), V('draw.auto'), go); else go(); }, putItem: b => edit(q => put(q, q.items.find(i => i.id === b.dataset.id))), dropItem: b => edit(q => { q.items = q.items.filter(i => i.id !== b.dataset.id); }),
  more: b => edit(q => { const { qty, ...m } = kit(R.kind).more[+b.dataset.id]; let n = m.n; for (let i = 2; q.o.concat(q.items).some(o => o.n === n); i++) n = `${m.n} ${i}`; return put(q, { ...P.copy(m), n, kit: m.n }); }), own: () => objForm(), editObj: b => objForm(p.o.find(o => o.id === b.dataset.id)),
  gate: () => edit(q => { const n = nextGate(), id = P.uid(), [x0, y0, x1, y1] = P.box(q.poly), [x, y] = P.snap(q.poly, q.gates.length % 2 ? x1 + 2 : x0 - 2, (y0 + y1) / 2); q.gates.push({ id, n, x, y, r: 'out' }); return id; }), meet: () => edit(q => { const g = q.gates[q.meets.length] || q.gates[0] || { x: q.w / 2, y: q.h / 2 }, m = P.meetFor(q, g, q.meets.length + 1); q.meets.push(m); return m.id; }),
  move: b => edit(() => { const [dx, dy] = { l: [-.5, 0], r: [.5, 0], u: [0, -.5], d: [0, .5] }[b.dataset.id], v = /^v\d+$/.test(ui.sel) && p.poly[+ui.sel.slice(1)], o = v ? { x: v[0], y: v[1] } : find(ui.sel); if (o) place(ui.sel, o.x + dx, o.y + dy); }),
  turn: () => edit(q => { const o = find(ui.sel), [cx, cy] = P.mid(o); [o.w, o.h] = [o.h, o.w]; if (o.d) o.d = { n: 'e', e: 's', s: 'w', w: 'n' }[o.d]; place(o.id, cx - o.w / 2, cy - o.h / 2); }), door: () => edit(() => { const o = find(ui.sel); o.d = { n: 'e', e: 's', s: 'w', w: 'n' }[o.d]; }),
  take: () => edit(q => { if (/^v\d+$/.test(ui.sel)) q.poly.splice(+ui.sel.slice(1), 1); else for (const k of ['o', 'ext', 'gates', 'meets', 'ob']) q[k] = q[k].filter(o => o.id !== ui.sel); }, ''),
  share: () => edit(q => P.power(q)), autoFire: () => edit(q => P.autoFire(q, kit(R.kind).stock)), closeGate: b => { ui.closed[b.dataset.id] = !ui.closed[b.dataset.id]; draw(); },
  ext: b => edit(q => { const k = b.dataset.id, o = find(ui.sel), id = P.uid(), c = o?.w ? P.corner(o, k === 'co' ? 1 : k === 'bl' ? 3 : k === 'ext' ? 2 : 0) : [Math.round(q.w / 2), Math.round(q.h / 2)]; q.ext.push({ id, t: k, x: c[0], y: c[1] }); return o?.w ? undefined : id; }),
  flowAdd: b => edit(q => {
    const k = b.dataset.id, n = V('flow.names')[k], r = P.roles(q); if (k === 'hw') { const miss = riskList0().find(x => x.k === 'hands')?.miss || [], o = { in: r.sc, wc: q.o.find(z => z.role === 'wp'), tr: q.o.find(z => z.role === 'tr'), iso: r.iso }[miss[0]] || find(ui.sel), id = P.uid(), c = o?.w ? P.beside(q, o) : miss[0] === 'in' && r.a ? P.beside(q, { x: r.a.x - .5, y: r.a.y - .5, w: 1, h: 1 }) : [Math.round(q.w / 2), Math.round(q.h / 2)]; q.ext.push({ id, t: 'hw', x: c[0], y: c[1] }); return id; }
    if (k === 'gate') { const [cx, cy] = P.mid(r.iso), [x, y] = P.snap(q.poly, cx, cy), id = P.uid(); q.gates.push({ id, n: nextGate(), x, y, r: 'iso' }); return id; }
    const o = { post: { k: 'post', w: 1.6, h: 1.6 }, iso: { k: 'tent', w: 3, h: 3, role: 'iso', hh: p.set.hh }, wi: { k: 'wash', w: 1.6, h: 1.6, role: 'wi' }, w2: { k: 'area', w: 5, h: 5, role: 'w2' }, waste: { k: 'waste', w: 2, h: 2 } }[k], id = put(q, { ...o, n }); if (k === 'post' && r.a) { const z = q.o.find(x => x.id === id), [mx, my] = [(P.box(q.poly)[0] + P.box(q.poly)[2]) / 2, (P.box(q.poly)[1] + P.box(q.poly)[3]) / 2], d = Math.hypot(mx - r.a.x, my - r.a.y) || 1; z.x = half(r.a.x + (mx - r.a.x) / d * 3 - .8); z.y = half(r.a.y + (my - r.a.y) / d * 3 - .8); } return id;
  }),
  signSee: b => { ui.sign = b.dataset.id; draw(); const e = $('signp'), r = e.getBoundingClientRect(); if (r.top < 0 || r.top > innerHeight - 200) e.closest('.box').scrollIntoView({ block: 'start' }); }, signPrint: b => printSigns(b.dataset.id),
  signQ: b => { const id = b.dataset.id.slice(1), d = b.dataset.id[0] === '+' ? 1 : -1, a = signList().find(x => x.id === id); setSign(z => { z.q ||= {}; const n = clamp(a.now + d, 0, 99); if (n === a.q) delete z.q[id]; else z.q[id] = n; }); }, signBack: b => setSign(z => { delete z.q[b.dataset.id]; }), signReset: () => sure(V('sign.resetSure'), '', V('sign.reset'), () => setSign(z => { z.q = {}; })),
  signOwn: () => form(V('sign.addOwn'), `<label>${s('sign.text')}<input class="f" name="lt" maxlength="120"></label><label>${s('sign.en')}<input class="f" name="en" maxlength="120"></label><label>${s('sign.qty')}<input class="f" name="q" inputmode="numeric" value="1"></label>`, V('sign.add'), d => { const lt = d.get('lt').trim(), en = d.get('en').trim(), id = P.uid(); if (!lt) return V('obj.e').n; ui.sign = id; setSign(z => { (z.own ||= []).push({ id, lt, q: clamp(Math.round(num(d.get('q'))), 1, 99) }); if (en) (z.tx ||= {})[id] = { en }; }); }), signDrop: b => setSign(z => { z.own = z.own.filter(a => a.id !== b.dataset.id); }),
  menu: b => { const box = b.nextElementSibling, open = box.hidden; closeMenus(); box.hidden = !open; b.setAttribute('aria-expanded', open); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (!b) { if (!e.target.closest('.menu')) closeMenus(); return; } if (b.dataset.do !== 'menu') closeMenus(); DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
const LIMIT = { w: [15, 200], h: [15, 200], 'bg.w': [5, 500], 'bg.x': [-200, 200], 'bg.y': [-200, 200], 'set.hh': [1, 8], 'set.fire': [1, 50], 'set.people': [1, 500], 'set.norm': [1, 500], 'set.per': [1, 500], 'ob.w': [.5, 100], 'ob.h': [.5, 100], 'sim.n': [1, 400], 'sim.h': [1, 24], 'sim.inf': [0, 100], 'sim.rm': [1, 120], 'sim.tm': [1, 240], 'sim.rp': [1, 10], 'sim.tp': [1, 20] }, WHOLE = ['sim.n', 'sim.h', 'sim.rm', 'sim.tm', 'sim.rp', 'sim.tp', 'set.people'];
const IN = {
  name: f => { if (!f.value.trim()) { f.value = R.name; return toast(T('errors.plan_name')); } R.name = f.value.trim(); changed(); draw(); }, day: f => { if (!f.value) { f.value = R.day; return; } R.day = f.value; changed(); draw(); },
  spot: f => { const e = $('spoterr'), v = f.value.trim(), m = v.replace(/(\d),(\d)/g, '$1.$2').match(/^(-?\d+(?:\.\d+)?)[\s,;]+(-?\d+(?:\.\d+)?)$/); e.hidden = true; if (!v) { mapView = null; return setSpot(null, null); } if (!m || Math.abs(m[1]) > 90 || Math.abs(m[2]) > 180) { e.textContent = V('place.bad'); e.hidden = false; return; } mapView = null; setSpot(m[1], m[2]); draw(); },
  all: f => { ui.all = f.checked; draw(); }, a4: f => { ui.a4 = f.checked; }, sel: f => { ui.sel = f.value; draw(); }, dir: f => { ui.dir = f.value; draw(); }, cold: f => edit(q => { q.set.cold = f.checked; }), rush: f => edit(q => { q.set.sim.rush = f.checked; }), src: f => edit(() => { find(ui.sel).src = f.value || undefined; }), gate: f => edit(() => { find(ui.sel).r = f.value; }),
  set: f => { const k = f.dataset.path, [a, b] = LIMIT[k]; let v = clamp(num(f.value), a, b); if (WHOLE.includes(k)) v = Math.round(v); edit(q => { const [x, y] = k.split('.'); if (!y) { const [, , x1, y1] = P.box(q.poly.length ? q.poly : [[0, 0]]); q[x] = Math.max(v, Math.ceil(x === 'w' ? x1 + 1 : y1 + 1), ...q.o.concat(q.ob).map(o => x === 'w' ? o.x + o.w : o.y + o.h)); } else if (x === 'ob') find(ui.sel)[y] = v; else (x === 'sim' ? q.set.sim : q[x])[y] = v; }); },
  lang: f => setSign(z => { z.lang = f.value; }), txLoc: f => setSign(z => { ((z.tx ||= {})[f.dataset.id] ||= {})[signLang()] = f.value.trim(); }), txEn: f => setSign(z => { ((z.tx ||= {})[f.dataset.id] ||= {}).en = f.value.trim(); }),
};
addEventListener('change', e => { if (e.target.id === 'pfile') { const f = e.target; addPhotos(f.files).then(() => { f.value = ''; }); return; } const k = e.target.dataset?.in; if (k) IN[k](e.target); });
let at = location.hash;
addEventListener('hashchange', async () => { if (location.hash === at || !team) return; const was = at; at = location.hash; try { if (R) { await save(); await saveSigns(); } } catch { at = was; history.replaceState(null, '', was); return; } mapView = null; load().catch(e => { toast(errT(e)); if (route().plan) location.hash = encodeURIComponent(route().id); }); });
/* atnaujinama tik kai nėra ką prarasti */
const quiet = () => { if (!M || document.hidden || dirty || signDirty || saving || drag || ui?.drawing || dlg.open || document.querySelector('.menu [aria-expanded=true]') || document.activeElement?.matches?.('input:not([type=checkbox]),select')) return; if (R && canEdit()) return; load(ui?.no ?? null, true).catch(e => console.warn(e)); };
addEventListener('focus', quiet); addEventListener('online', () => { if (dirty) save().catch(() => {}); if (signDirty) saveSigns(); quiet(); }); setInterval(quiet, 6e4);
start();
})();
