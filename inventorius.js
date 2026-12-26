/* Inventorius: dėžės, prekės, galiojimas, siuntos, QR lipdukai ir skenavimas.
   Teises ir taisykles tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia.
   Adresai: #dezes, #prekes, #galiojimas, #siuntos, #d/<dėžė> (toks įrašytas ir QR kode), #p/<prekė>, #s/<siunta>, #m/<misija>. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS, M = 'inv';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), I = (key, v) => T('inv.' + key, v), k = (key, v) => esc(I(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other'), fail = code => Object.assign(new Error(code), { code });
let access = null, team = null, D = null, find = '', history = null;
const route = () => { const [what, id = ''] = decodeURIComponent(location.hash.slice(1)).split('/'); return { what: what || 'dezes', id }; };
const edit = () => D.level >= 2, plain = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, ''), num = (n, d = 1) => n.toLocaleString('lt-LT', { maximumFractionDigits: d });

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !(team.levels[M] >= 1)) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.inv) window.TKalba = document.documentElement.lang = team.lang;
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() { D = await api.stock.state(team.id); D.setup ||= { owners: [], warn: 90, version: null }; history = null; draw(); }
const quiet = () => { if (D && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- skaičiavimai ---------- */
const box = id => D.boxes.find(b => b.id === id), product = id => D.products.find(p => p.id === id), ship = id => D.ships.find(s => s.id === id);
const lotsIn = id => D.lots.filter(l => l.box_id === id), openShip = id => D.ships.find(s => !s.closed && s.boxes.some(b => b.id === id));
/* kiekis vienetais; null – pakuotės dydis nežinomas */
const units = (x, p = product(x.product_id)) => !x.pack ? x.qty : p?.pack ? x.qty * p.pack : null;
const qty = (x, p = product(x.product_id)) => !x.pack ? I('units', { n: num(x.qty) }) : p?.pack ? I('packOf', { n: num(x.qty), k: p.pack, all: num(x.qty * p.pack) }) : I('packs', { n: num(x.qty) });
const sumOf = list => { const all = list.map(l => units(l)); return !list.length ? I('none') : all.every(n => n !== null) ? I('units', { n: num(all.reduce((a, n) => a + n, 0)) }) : [[false, 'units'], [true, 'packs']].map(([pack, key]) => [list.filter(l => l.pack === pack).reduce((a, l) => a + l.qty, 0), key]).filter(([n]) => n).map(([n, key]) => I(key, { n: num(n) })).join(' + '); };
/* norma: kiek trūksta; null – palyginti negalima */
function short(n) {
  const list = lotsIn(n.box_id).filter(l => l.product_id === n.product_id), sum = f => list.reduce((a, l) => a + f(l), 0);
  if (n.pack && list.every(l => l.pack)) return { n: Math.max(0, n.qty - sum(l => l.qty)), pack: true };
  const want = units(n), have = list.map(l => units(l)); if (want === null || have.includes(null)) return null;
  return { n: Math.max(0, want - have.reduce((a, x) => a + x, 0)), pack: false };
}
const norms = id => D.norms.filter(n => n.box_id === id && product(n.product_id)), lacks = id => norms(id).filter(n => short(n)?.n !== 0).length;
const day = (from, n) => new Date(Date.parse(from) + n * 864e5).toISOString().slice(0, 10);
const age = l => !l.expires ? '' : l.expires < D.today ? 'expired' : l.expires <= day(D.today, D.setup.warn) ? 'soon' : '';
/* dėžės svoris: pasvertas arba suskaičiuotas; full = false – ne viskas žinoma */
function weight(b) {
  if (b.gross !== null) return { kg: b.gross, full: true };
  let full = b.tare !== null, kg = b.tare || 0;
  for (const l of lotsIn(b.id)) { const n = units(l), w = product(l.product_id)?.weight; if (n === null || w === null || w === undefined) full = false; else kg += n * w / 1000; }
  return { kg, full };
}
const kg = w => w.full ? I('kg', { n: num(w.kg) }) : w.kg ? I('kgSome', { n: num(w.kg) }) : I('unknown'), volume = b => b.l && b.w && b.h ? b.l * b.w * b.h / 1e6 : null;
const total = list => list.reduce((a, b) => { const w = weight(b), v = volume(b); return { kg: a.kg + w.kg, full: a.full && w.full, m3: a.m3 + (v || 0), all: a.all && v !== null }; }, { kg: 0, full: true, m3: 0, all: true });
const m3 = x => !x.m3 ? I('unknown') : I('m3', { n: num(x.m3, 2) }) + (x.all ? '' : ' +');

/* ---------- langas ---------- */
function shell(body, tab) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === M)).join('')}</nav></div></div>
    <h1>${esc(T('modules')[M][0])}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main><nav class="tabs" aria-label="${esc(T('modules')[M][0])}">${Object.entries(I('tabs')).map(([id, name]) => link('#' + id, name, id === tab)).join('')}</nav>${body}</main>`;
}
const btn = (what, name, cls = '', id = '') => `<button class="b ${cls}" data-do="${what}"${id ? ` data-id="${esc(id)}"` : ''} data-key="${what}${esc(id)}">${esc(name)}</button>`;
const stat = (name, n, bad, key) => `<div class="rot${bad ? ' lack' : ''}"><span>${k(name)}</span><strong>${esc(n)}</strong>${key ? `<span>${esc(key)}</span>` : ''}</div>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
const head = (name, buttons = '', note = '') => `<div class="row head"><div class="grow"><h2>${esc(name)}</h2>${note ? `<p class="mut">${esc(note)}</p>` : ''}</div>${buttons}</div>`;
const listBox = rows => `<section class="box"><div class="filter"><label>${k('search')}<input class="f" type="search" id="find" autocomplete="off" value="${esc(find)}"></label></div><div id="rows">${rows}</div></section>`;
const hits = (...words) => plain(words.join(' ')).includes(plain(find.trim()));
const expiry = l => l.expires ? `<span class="tag ${{ soon: 'soon', expired: '' }[age(l)] ?? 'none'}">${k(age(l) === 'expired' ? 'past' : 'until', { date: l.expires })}</span>` : '';
const VIEWS = { dezes: [boxRows, drawBoxes], prekes: [productRows, drawProducts], galiojimas: [null, drawExpiry], siuntos: [null, drawShips], m: [null, drawShips], d: [null, drawBox], p: [null, drawProduct], s: [null, drawShip] };
function draw() {
  const focus = document.activeElement?.dataset?.key; (VIEWS[route().what] || VIEWS.dezes)[1]();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
const goneBox = tab => shell(`<p class="box">${k('gone')} <a class="back" href="#${tab}">${esc(I('backTo')[tab])}</a></p>`, tab), back = tab => `<a class="back" href="#${tab}">← ${esc(I('backTo')[tab])}</a>`;

/* dėžės */
function boxTags(b) {
  const list = lotsIn(b.id), old = list.filter(l => age(l) === 'expired').length, soon = list.filter(l => age(l) === 'soon').length, lack = lacks(b.id);
  return [old && tag(I('expired', { n: old })), lack ? tag(I('lack', { n: lack }), 'soon') : norms(b.id).length && tag(I('full'), 'good'), soon && tag(I('soon', { n: soon }), 'soon'), tag(I(b.checked_at ? 'checked' : 'notChecked'), b.checked_at ? 'good' : 'none')].filter(Boolean).join('');
}
const boxRow = (b, note) => `<a class="li go" href="#d/${esc(b.id)}" data-key="${esc(b.id)}"><span class="grow"><b>${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</b><span class="mut">${esc(note || b.place || I('noPlace'))}</span></span><span class="docs">${boxTags(b)}</span></a>`;
function boxRows() { return D.boxes.filter(b => hits(b.code, b.lt, b.en, b.place, ...lotsIn(b.id).map(l => product(l.product_id)?.lt || ''))).sort((a, b) => a.code.localeCompare(b.code, 'lt', { numeric: true })).map(b => boxRow(b)).join('') || `<p class="mut">${k('notFound')}</p>`; }
function drawBoxes() {
  const n = D.boxes.length, ok = D.boxes.filter(b => b.checked_at).length, lack = D.boxes.filter(b => lacks(b.id)).length, soon = D.lots.filter(age).length;
  shell(`${head(I('boxes'), `${n && edit() ? btn('scan', I('scan')) : ''}${n ? btn('labels', I('labels')) : ''}${D.level === 3 ? btn('settings', I('settings')) : ''}${edit() ? btn('boxNew', I('boxNew'), 'p') : ''}`)}
    ${n ? `<div class="rots">${stat('boxes', n)}${stat('checkedN', I('of', { n: ok, all: n }), ok < n)}${stat('lackN', lack, lack)}${stat('soonN', soon, soon)}</div>${listBox(boxRows())}` : `<p class="box">${k('boxesNone')}</p>`}`, 'dezes');
}
const lotNote = l => [l.batch && I('batchN', { n: l.batch }), l.owner, l.fund].filter(Boolean).join(' · ');
const acts = l => edit() ? btn('lotEdit', I('change'), '', l.id) + btn('lotMove', I('move'), '', l.id) : '';
function drawBox() {
  const b = box(route().id); if (!b) return goneBox('dezes');
  const list = lotsIn(b.id).filter(l => product(l.product_id)).sort((x, y) => product(x.product_id).lt.localeCompare(product(y.product_id).lt, 'lt')), s = openShip(b.id), w = weight(b), v = volume(b);
  shell(`${back('dezes')}${head(`${b.code}${b.lt ? `, ${b.lt}` : ''}`, `${btn('labelOne', I('label'), '', b.id)}${edit() ? btn('mark', I('mark'), '', b.id) + btn('boxEdit', I('edit'), '', b.id) : ''}`, b.en)}
    <div class="docs" style="flex:none">${boxTags(b)}${b.un ? tag(b.un) : ''}${s ? tag(I('inShip', { name: s.name }), 'none') : ''}</div>
    <div class="rots">${stat('place', b.place || I('noPlace'), false, b.last && `${I('actions')[b.last.action]}, ${L.show(b.last.at, L.HOME)}, ${b.last.by}`)}${stat('weight', kg(w), !w.full, v && I('m3', { n: num(v, 2) }))}${stat('state', I(b.checked_at ? 'checked' : 'notChecked'), !b.checked_at, b.checked_at && [I('checkedBy', { by: b.checked_by, date: L.show(b.checked_at, L.HOME) }), b.seal && I('seal', { n: b.seal })].filter(Boolean).join('. '))}</div>
    ${D.level === 3 && (list.length || b.checked_at) ? `<div class="row">${b.checked_at ? btn('uncheck', I('uncheck'), '', b.id) : btn('check', I('check'), 'p', b.id)}</div>` : ''}
    <section class="box"><div class="row"><h3 class="grow">${k('content')}</h3>${edit() ? btn('put', I('put'), 'p', b.id) : ''}</div>${list.map(l => { const p = product(l.product_id); return `<div class="li"><span class="grow"><b><a class="back" href="#p/${esc(p.id)}">${esc(p.lt)}</a></b> ${p.controlled ? tag(I('controlledTag')) : ''}<span class="mut">${esc([p.en, lotNote(l)].filter(Boolean).join(' · '))}</span></span>${expiry(l)}<span class="r">${esc(qty(l))}</span>${acts(l)}</div>`; }).join('') || `<p class="mut" style="margin-top:10px">${k('empty')}</p>`}</section>
    <section class="box"><div class="row"><h3 class="grow">${k('norm')}</h3>${edit() ? btn('norm', I('normAdd'), '', '') : ''}</div>${norms(b.id).map(n => { const p = product(n.product_id), x = short(n); return `<div class="li"><span class="grow"><b>${esc(p.lt)}</b><span class="mut">${k('need')}: ${esc(qty(n))} · ${k('have')}: ${esc(sumOf(lotsIn(b.id).filter(l => l.product_id === p.id)))}</span></span>${!x ? tag(I('noCompare'), 'soon') : x.n ? tag(I('missing', { n: I(x.pack ? 'packs' : 'units', { n: num(x.n) }) }), 'soon') : tag(I('enough'), 'good')}${edit() ? btn('normEdit', I('change'), '', p.id) : ''}</div>`; }).join('') || `<p class="mut" style="margin-top:10px">${k('normNone')}</p>`}</section>${past('box', b.id)}`, 'dezes');
}

/* prekės */
function productRows() {
  return D.products.filter(p => hits(p.lt, p.en, p.code)).map(p => { const list = D.lots.filter(l => l.product_id === p.id), old = list.filter(l => age(l) === 'expired').length, soon = list.filter(l => age(l) === 'soon').length; return `<a class="li go" href="#p/${esc(p.id)}" data-key="${esc(p.id)}"><span class="grow"><b>${esc(p.lt)}</b><span class="mut">${esc([p.en, p.code].filter(Boolean).join(' · '))}</span></span><span class="docs">${p.controlled ? tag(I('controlledTag')) : ''}${p.en ? '' : tag(I('noEn'), 'soon')}${old ? tag(I('expired', { n: old })) : ''}${soon ? tag(I('soon', { n: soon }), 'soon') : ''}</span><span class="r">${esc(sumOf(list))}</span></a>`; }).join('') || `<p class="mut">${k('notFound')}</p>`;
}
function drawProducts() { shell(`${head(I('products'), edit() ? btn('productNew', I('productNew'), 'p') : '')}${D.products.length ? listBox(productRows()) : `<p class="box">${k('productsNone')}</p>`}`, 'prekes'); }
const whereName = l => l.box_id ? box(l.box_id)?.code || '' : I('loose', { place: l.place || I('noPlace') });
const lotRow = l => { const p = product(l.product_id), b = box(l.box_id); return `<div class="li"><span class="grow"><b>${b ? `<a class="back" href="#d/${esc(b.id)}">${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</a>` : esc(whereName(l))}</b><span class="mut">${esc(lotNote(l))}</span></span>${expiry(l)}<span class="r">${esc(qty(l, p))}</span>${acts(l)}</div>`; };
function drawProduct() {
  const p = product(route().id); if (!p) return goneBox('prekes');
  const list = D.lots.filter(l => l.product_id === p.id);
  shell(`${back('prekes')}${head(p.lt, edit() ? btn('productEdit', I('edit'), '', p.id) : '', [p.en, p.code].filter(Boolean).join(' · '))}
    <div class="rots">${stat('total', sumOf(list))}${stat('packSize', p.pack ? I('units', { n: num(p.pack) }) : I('unknown'))}${stat('unitWeight', p.weight === null ? I('unknown') : num(p.weight, 3))}</div>${p.controlled ? `<p>${tag(I('controlledTag'))}</p>` : ''}
    <section class="box"><div class="row"><h3 class="grow">${k('where')}</h3>${edit() ? btn('stock', I('addStock'), 'p', p.id) : ''}</div>${list.map(lotRow).join('') || `<p class="mut" style="margin-top:10px">${k('nowhere')}</p>`}</section>${past('product', p.id)}`, 'prekes');
}
function drawExpiry() {
  const part = (key, a) => { const list = D.lots.filter(l => age(l) === a && product(l.product_id)); return list.length ? `<section class="box"><h3>${k(key)}: ${list.length}</h3>${list.map(l => `<div class="li"><span class="grow"><b><a class="back" href="#p/${esc(l.product_id)}">${esc(product(l.product_id).lt)}</a></b><span class="mut">${esc([whereName(l), lotNote(l)].filter(Boolean).join(' · '))}</span></span>${expiry(l)}<span class="r">${esc(qty(l))}</span>${acts(l)}</div>`).join('')}</section>` : ''; };
  shell(`${head(I('tabs').galiojimas, D.level === 3 ? btn('settings', I('settings')) : '', I('expiryText', { n: D.setup.warn }))}${part('expiredT', 'expired') + part('soonT', 'soon') || `<p class="box">${k('fine')}</p>`}`, 'galiojimas');
}

/* siuntos */
const shipBoxes = s => s.boxes.map(x => ({ ...box(x.id), pallet: x.pallet })).filter(b => b.code).sort((a, b) => a.pallet.localeCompare(b.pallet, 'lt', { numeric: true }) || a.code.localeCompare(b.code, 'lt', { numeric: true }));
function drawShips() {
  const r = route(), m = r.what === 'm' && r.id, list = D.ships.filter(s => !m || s.mission_id === m), name = D.missions.find(x => x.id === m)?.name;
  shell(`${head(I('tabs').siuntos, edit() ? btn('shipNew', I('shipNew'), 'p', m || '') : '')}${m && name ? `<p class="tip" style="margin:0">${k('forMission', { name })} <a class="back" href="misijos.html#${esc(m)}">${esc(T('modules').mis[0])}</a></p>` : ''}
    ${list.length ? `<section class="box">${list.map(s => { const all = shipBoxes(s), w = total(all); return `<a class="li go" href="#s/${esc(s.id)}" data-key="${esc(s.id)}"><span class="grow"><b>${esc(s.name)}</b><span class="mut">${esc([s.mission, [s.origin, s.target].filter(Boolean).join(' → ')].filter(Boolean).join(' · '))}</span></span>${s.closed ? tag(I('closed'), 'none') : ''}<span class="r">${k('boxes')}: ${all.length}${all.length ? `, ${esc(kg(w))}` : ''}</span></a>`; }).join('')}</section>` : `<p class="box">${k('shipsNone')}</p>`}`, 'siuntos');
}
/* skenavimo vietos: tas pats veiksmas toje pačioje vietoje yra vienas patikros taškas */
function points(s) {
  const out = new Map();
  for (const m of s.moves) { const key = m.action + '|' + m.place; if (!out.has(key)) out.set(key, { action: m.action, place: m.place, at: m.at, ids: new Set() }); out.get(key).ids.add(m.box); out.get(key).at = m.at; }
  return [...out.values()].reverse();
}
const codes = list => list.map(b => b.code).join(', ');
function drawShip() {
  const s = ship(route().id); if (!s) return goneBox('siuntos');
  const all = shipBoxes(s), w = total(all), ok = all.filter(b => b.checked_at).length, on = edit() && !s.closed, pallets = [...new Set(all.map(b => b.pallet))];
  shell(`${back('siuntos')}${head(s.name, `${on && all.length ? btn('scan', I('scan'), 'p', s.id) : ''}${all.length ? btn('cargo', I('cargo'), '', s.id) : ''}${all.some(b => b.un) ? btn('danger', I('danger'), '', s.id) : ''}${edit() ? btn('shipEdit', I('edit'), '', s.id) : ''}`, [s.mission, [s.origin, s.target].filter(Boolean).join(' → '), s.carrier].filter(Boolean).join(' · '))}
    ${s.closed ? `<p>${tag(I('closed'), 'none')}</p>` : ''}${s.hidden ? `<p class="tip warn" style="margin:0">${k('hiddenGoods')}</p>` : ''}
    <div class="rots">${stat('boxes', all.length)}${stat('checkedN', I('of', { n: ok, all: all.length }), ok < all.length)}${stat('weight', kg(w), !w.full)}${stat('volume', m3(w), !w.all)}</div>
    ${s.moves.length || all.length ? `<section class="box"><h3>${k('points')}</h3>${points(s).map(p => { const left = all.filter(b => !p.ids.has(b.id)), n = all.length - left.length; return `<div class="point"><div class="row"><b class="grow">${esc(I('actions')[p.action])}: ${esc(p.place)}</b><span class="tag ${left.length ? 'soon' : 'good'}">${left.length ? k('of', { n, all: all.length }) : k('pointAll')}</span></div><div class="bar one"><i class="was" style="width:${all.length ? n / all.length * 100 : 0}%"></i></div><p class="mut">${esc(L.show(p.at, L.HOME))}${left.length ? `. <b class="crit">${k('pointMissing', { list: codes(left) })}</b>` : ''}</p></div>`; }).join('') || `<p class="mut">${k('pointsNone')}</p>`}</section>` : ''}
    <section class="box"><div class="row"><h3 class="grow">${k('boxes')}</h3>${on ? btn('load', I('load'), all.length ? '' : 'p', s.id) : ''}</div>${pallets.map(p => `<h4>${p ? k('palletN', { n: p }) : k('noPallet')}<span class="mut" style="font-weight:400">, ${esc(kg(total(all.filter(b => b.pallet === p))))}</span></h4>${all.filter(b => b.pallet === p).map(b => `<div class="li"><span class="grow"><b><a class="back" href="#d/${esc(b.id)}">${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</a></b><span class="mut">${esc([b.last ? `${I('actions')[b.last.action]}: ${b.place}` : b.place || I('noPlace'), kg(weight(b))].join(' · '))}</span></span><span class="docs">${boxTags(b)}</span>${on ? btn('palletSet', I('palletSet'), '', b.id) + btn('unload', I('unload'), '', b.id) : ''}</div>`).join('')}`).join('')}</section>${past('ship', s.id)}`, 'siuntos');
}

/* istorija skaitoma tik paprašius */
const past = (kind, id) => `<section class="box"><div class="row"><h3 class="grow">${k('history')}</h3>${history ? '' : `<button class="b" data-do="past" data-kind="${kind}" data-id="${esc(id)}">${k('show')}</button>`}</div>${history ? history.map(g => `<div class="li"><span class="when mut">${esc(L.show(g.at, L.HOME))}</span><span class="grow"><b>${esc(g.by)}</b> ${esc(logText(g))}</span></div>`).join('') : ''}</section>`;
function logText({ action, detail: d, product: name, box: code }) {
  const n = x => x && I(x.pack ? 'packs' : 'units', { n: num(x.qty) }), extra = [d.batch && I('batchN', { n: d.batch }), d.expires && I('until', { date: d.expires })].filter(Boolean).join(', ');
  return I('logs.' + action, { ...d, what: [`${name || ''} ${d.qty === undefined ? '' : n(d)}`.trim(), extra].filter(Boolean).join(', '), was: d.from?.qty === undefined ? '' : n(d.from), from: typeof d.from === 'string' && d.from ? d.from : I('noPlace'), to: d.to || I('noPlace'), box: code || '', pallet: d.pallet || I('none') }) || action;
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { stopCam(); dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p', more = '') {
  stopCam();
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button>${button ? `<button class="b ${cls}" id="dsend">${esc(button)}</button>` : ''}</div>${more}</form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:not([type=checkbox]),select,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); if (!send || send.disabled) return; send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
/* „Pridėti dar“ neprireikia: išsaugojus langas užsidaro, o mygtukas lieka toje pačioje vietoje */
async function done(what, ...args) { const r = await api.stock[what](...args); await load(); toast(T('saved')); return r; }
const field = (name, label, v = '', o = '') => `<label>${esc(label)}<input class="f" name="${name}" autocomplete="off" value="${esc(v ?? '')}" ${o}></label>`, dec = 'inputmode="decimal"', int = 'inputmode="numeric"', help = text => `<p class="mut" style="margin-top:-8px">${esc(text)}</p>`;
/* skaičius iš lauko: tuščias – null, kablelis leidžiamas */
function number(d, name, whole) { const s = String(d.get(name) ?? '').replace(/\s/g, '').replace(',', '.'); if (!s) return null; const n = Number(s); if (!(n >= 0) || (whole && !Number.isInteger(n))) throw fail('bad_number'); return n; }
/* „2028-07“ reiškia paskutinę mėnesio dieną */
function date(s) {
  s = s.trim().replace(/[./]/g, '-'); if (!s) return null;
  const m = /^(20\d\d)-(\d\d?)(?:-(\d\d?))?$/.exec(s); if (!m || m[2] < 1 || m[2] > 12) throw fail('bad_date');
  const last = new Date(Date.UTC(m[1], m[2], 0)).getUTCDate(), d = m[3] ? +m[3] : last; if (d < 1 || d > last) throw fail('bad_date');
  return `${m[1]}-${m[2].padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}
const places = () => [...new Set([...D.boxes.map(b => b.place), ...D.lots.map(l => l.place), ...D.ships.flatMap(s => [s.origin, s.target])].filter(Boolean))].sort((a, b) => a.localeCompare(b, 'lt'));
const placeField = (name, label, v = '') => `<label>${esc(label)}<input class="f" name="${name}" list="places" maxlength="120" autocomplete="off" value="${esc(v)}"></label><datalist id="places">${places().map(p => `<option value="${esc(p)}">`).join('')}</datalist>`;
const label = p => p.code ? `${p.lt} (${p.code})` : p.lt;
const productField = () => `<label>${k('product')}<input class="f" name="product" list="plist" autocomplete="off"></label>${help(I('productHelp'))}<datalist id="plist">${D.products.map(p => `<option value="${esc(label(p))}">`).join('')}</datalist>`;
function chosen(d) { const s = plain(d.get('product').trim()), p = D.products.find(p => plain(label(p)) === s) || D.products.find(p => plain(p.lt) === s); if (!p) throw fail('product_not_found'); return p; }
const amount = (q, pack, name = 'qty', title = I('qty')) => `<div class="two2">${field(name, title, q, int)}<label>${k('measure')}<select class="f" name="pack"><option value="">${k('asUnits')}</option><option value="1"${pack ? ' selected' : ''}>${k('asPacks')}</option></select></label></div>`;
const resets = id => { const b = box(id); return b?.checked_at ? `<p class="tip warn" style="margin:0">${k('willReset', { code: b.code })}</p>` : ''; };

function boxForm(b) {
  const go = async d => {
    const v = { code: d.get('code'), lt: d.get('lt'), en: d.get('en'), un: d.get('un'), place: d.get('place') || '', tare: number(d, 'tare'), gross: number(d, 'gross') };
    for (const x of ['l', 'w', 'h']) v[x] = number(d, x, true) || null;
    const id = await done('box', team.id, b?.id ?? null, b?.version ?? null, v); if (!b) location.hash = 'd/' + id;
  };
  form(I(b ? 'boxEdit' : 'boxNew'), `${field('code', I('code'), b?.code, 'maxlength="30"')}${field('lt', I('lt'), b?.lt, 'maxlength="200"')}${field('en', I('en'), b?.en, 'maxlength="200" lang="en"')}${b ? '' : placeField('place', I('placeNow'))}
    <label>${k('size')}<span class="three">${['l', 'w', 'h'].map(x => `<input class="f" name="${x}" ${int} aria-label="${k('size')} ${x}" value="${esc(b?.[x] ?? '')}">`).join('')}</span></label>${field('tare', I('tare'), b?.tare, dec)}${field('gross', I('gross'), b?.gross, dec)}${help(I('grossHelp'))}${field('un', I('un'), b?.un, 'maxlength="60"')}`,
  T('save'), go, 'p', b ? `<div>${btn('boxOff', I('off'), 't bad', b.id)}</div>` : '');
}
function boxOff(b) { form(I('boxOffSure', { code: b.code }), `<p>${k('boxOffText')}</p>`, I('off'), async () => { await done('box', team.id, b.id, b.version, { ...b, active: false }); location.hash = 'dezes'; }, 'c'); }
function productForm(p, then) {
  form(I(p ? 'productEdit' : 'productNew'), `${field('lt', I('lt'), p?.lt, 'maxlength="200"')}${field('en', I('en'), p?.en, 'maxlength="200" lang="en"')}${field('packSize', I('packSize'), p?.pack, int)}${field('weight', I('unitWeight'), p?.weight, dec)}${field('code', I('productCode'), p?.code, 'maxlength="60"')}
    ${D.controlled ? `<label class="tick"><input type="checkbox" name="controlled"${p?.controlled ? ' checked' : ''}><span><b>${k('controlled')}</b><span class="mut">${k('controlledHelp')}</span></span></label>` : ''}`, T('save'), async d => {
    const pack = number(d, 'packSize', true), id = await done('product', team.id, p?.id ?? null, p?.version ?? null, { lt: d.get('lt'), en: d.get('en'), code: d.get('code'), pack: pack > 1 ? pack : null, weight: number(d, 'weight'), controlled: !!d.get('controlled') });
    if (!p) location.hash = 'p/' + id;
  }, 'p', p ? `<div>${btn('productOff', I('off'), 't bad', p.id)}</div>` : '');
}
function productOff(p) { form(I('productOffSure', { name: p.lt }), `<p>${k('boxOffText')}</p>`, I('off'), async () => { await done('product', team.id, p.id, p.version, { ...p, active: false }); location.hash = 'prekes'; }, 'c'); }
const whereField = skip => `<label>${k('to')}<select class="f" name="box" data-where>${D.boxes.filter(b => b.id !== skip).map(b => `<option value="${esc(b.id)}">${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</option>`).join('')}<option value="">${k('toPlace')}</option></select></label><div id="other"${D.boxes.some(b => b.id !== skip) ? ' hidden' : ''}>${placeField('place', I('toPlaceName'))}</div>`;
/* x – keičiama partija arba { box_id } / { product_id } naujai */
function lotForm(x) {
  const old = !!x.id, p = product(x.product_id), owners = [...new Set([...D.setup.owners, x.owner].filter(Boolean))];
  form(old ? I('lotEdit') : I('lotNew'), `${p ? `<p><b>${esc(p.lt)}</b></p>` : productField()}${resets(x.box_id)}${amount(x.qty ?? '', x.pack)}${old ? help(I('lotZero')) : ''}${!old && !x.box_id ? whereField() : ''}
    ${field('expires', I('expires'), x.expires, 'inputmode="numeric" placeholder="2028-07"')}${help(I('expiresHelp'))}${field('batch', I('batch'), x.batch, 'maxlength="60"')}
    <label>${k('owner')}<select class="f" name="owner">${owners.map(o => `<option${o === x.owner ? ' selected' : ''}>${esc(o)}</option>`).join('')}</select></label>
    <details${x.fund || x.price ? ' open' : ''}><summary>${k('more')}</summary>${field('fund', I('fund'), x.fund, 'maxlength="120"')}${field('price', I('price'), x.price, dec)}</details>`, T('save'), async d => {
    const q = number(d, 'qty', true); if (q === null || (!old && !q)) return T('errors.need_qty');
    const v = { qty: q, pack: !!d.get('pack'), expires: date(d.get('expires')), batch: d.get('batch'), owner: d.get('owner'), fund: d.get('fund'), price: number(d, 'price') };
    if (!old) Object.assign(v, { product: (p || chosen(d)).id, box: x.box_id || d.get('box') || '', place: d.get('place') || '' });
    await done('lot', team.id, x.id ?? null, x.version ?? null, v);
  });
}
function moveForm(l) {
  form(I('moveTitle'), `<p><b>${esc(product(l.product_id).lt)}</b>, ${esc(qty(l))}</p>${resets(l.box_id)}${field('qty', `${I('qty')}, ${I(l.pack ? 'asPacks' : 'asUnits').toLowerCase()}`, l.qty, int)}${whereField(l.box_id)}`, I('move'), async d => { const q = number(d, 'qty', true); if (!q || q > l.qty) return T('errors.need_qty'); await done('move', l.id, l.version, q, d.get('box') || null, d.get('place')); });
}
function normForm(id) {
  const b = box(route().id), p = product(id), n = D.norms.find(x => x.box_id === b.id && x.product_id === id);
  form(I('norm'), `${p ? `<p><b>${esc(p.lt)}</b></p>` : productField()}${amount(n?.qty ?? '', n?.pack, 'qty', I('normQty'))}${p ? help(I('normHelp')) : ''}`, T('save'), async d => { const q = number(d, 'qty', true); if (q === null) return T('errors.need_qty'); await done('norm', b.id, (p || chosen(d)).id, q, !!d.get('pack')); });
}
function check(b) {
  const lack = lacks(b.id), old = lotsIn(b.id).some(l => age(l) === 'expired'), warn = text => `<p class="tip warn" style="margin:0">${esc(text)}</p>`;
  form(I('checkTitle', { code: b.code }), `<p>${k('checkText')}</p>${lack ? warn(I('checkLack', { n: lack })) : ''}${old ? warn(I('checkExpired')) : ''}${field('seal', I('sealNo'), '', 'maxlength="60"')}${field('gross', I('gross'), b.gross, dec)}`, I('check'), async d => { await done('check', b.id, b.version, true, d.get('seal'), number(d, 'gross')); });
}
function shipForm(s, mission) {
  const at = s?.mission_id || mission || '', known = D.missions.some(m => m.id === at);
  form(I(s ? 'shipEdit' : 'shipNew'), `${field('name', I('shipName'), s?.name, 'maxlength="120"')}<label>${k('mission')}<select class="f" name="mission"><option value="">${k('noMission')}</option>${at && !known ? `<option value="${esc(at)}" selected>…</option>` : ''}${D.missions.map(m => `<option value="${esc(m.id)}"${m.id === at ? ' selected' : ''}>${esc(m.name)}</option>`).join('')}</select></label>
    ${placeField('origin', I('origin'), s?.origin)}<label>${k('target')}<input class="f" name="target" list="places" maxlength="120" autocomplete="off" value="${esc(s?.target ?? '')}"></label>${field('carrier', I('carrier'), s?.carrier, 'maxlength="200"')}`, T('save'), async d => {
    const id = await done('ship', team.id, s?.id ?? null, s?.version ?? null, { name: d.get('name'), mission: d.get('mission'), origin: d.get('origin'), target: d.get('target'), carrier: d.get('carrier'), closed: !!s?.closed }); if (!s) location.hash = 's/' + id;
  }, 'p', s ? `<div>${btn('shipClose', I(s.closed ? 'openShip' : 'closeShip'), 't', s.id)}</div>` : '');
}
function shipClose(s) { const go = () => done('ship', team.id, s.id, s.version, { name: s.name, mission: s.mission_id || '', origin: s.origin, target: s.target, carrier: s.carrier, closed: !s.closed }).then(() => {}); if (s.closed) form(I('openShip'), `<p>${esc(s.name)}</p>`, I('openShip'), go); else form(I('closeSure'), `<p>${k('closeText')}</p>`, I('closeShip'), go, 'c'); }
function loadForm(s) {
  const list = D.boxes.filter(b => !s.boxes.some(x => x.id === b.id)), used = b => D.ships.find(o => !o.closed && o !== s && o.boxes.some(x => x.id === b.id));
  if (!list.length) return toast(I('loadNone'));
  form(I('loadTitle'), `${field('pallet', I('pallet'), '', 'maxlength="30"')}${help(I('palletHelp'))}<fieldset class="pick">${list.map(b => `<label><input type="checkbox" name="b" value="${esc(b.id)}"><span class="grow">${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</span>${used(b) ? tag(I('taken', { name: used(b).name }), 'soon') : b.checked_at ? '' : tag(I('notChecked'), 'none')}</label>`).join('')}</fieldset>`, I('load'), async d => {
    const ids = d.getAll('b'), twice = ids.map(box).filter(used), pallet = d.get('pallet').trim(), go = async force => { await done('load', s.id, s.version, ids, pallet, true, force); }; if (!ids.length) return T('errors.need_box');
    if (!twice.length) return go(false);
    form(I('load'), `<p>${k('takenSure', { list: codes(twice) })}</p>`, I('takenYes'), () => go(true), 'c'); return true;
  });
}
function settings() {
  form(I('settings'), `<label>${k('owners')}<textarea class="f" name="owners">${esc(D.setup.owners.join('\n'))}</textarea></label>${field('warn', I('warn'), D.setup.warn, int)}`, T('save'), async d => { const owners = [...new Set(d.get('owners').split('\n').map(x => x.trim()).filter(Boolean))], n = number(d, 'warn', true); if (!owners.length || !n || n > 1000) return T('errors.bad_number'); await done('setup', team.id, D.setup.version, owners, n); });
}

/* ---------- spausdinimas ---------- */
function printLabels(list) {
  const url = id => new URL('#d/' + id, location.href).href;
  $('sheet').innerHTML = `<div class="labels">${list.map(b => { const q = qrcode(0, 'M'); q.addData(url(b.id)); q.make(); return `<div class="lab">${q.createSvgTag({ cellSize: 4, margin: 0, scalable: true })}<div><b>${esc(b.code)}</b><span>${esc(b.lt)}</span><span lang="en">${esc(b.en)}</span><span>${esc(D.team)}</span></div></div>`; }).join('')}</div>`;
  window.print();
}
function labels() {
  form(I('labelsTitle'), `<p>${k('labelsText')}</p><fieldset class="pick">${D.boxes.map(b => `<label><input type="checkbox" name="b" value="${esc(b.id)}" checked>${esc(b.code)}${b.lt ? `, ${esc(b.lt)}` : ''}</label>`).join('')}</fieldset>`, I('labels'), d => { const list = d.getAll('b').map(box); if (!list.length) return T('errors.need_box'); setTimeout(() => printLabels(list)); });
}
function cargo(s) {
  const all = shipBoxes(s), lots = all.flatMap(b => lotsIn(b.id)), goods = [...new Set(lots.map(l => l.product_id))].map(product).filter(Boolean), few = a => a.length > 8 ? a.slice(0, 8).join(', ') + ` +${a.length - 8}` : a.join(', ');
  const bad = { en: [...all.filter(b => !b.en).map(b => b.code), ...goods.filter(p => !p.en).map(p => p.lt)], kg: all.filter(b => !weight(b).full).map(b => b.code), size: all.filter(b => volume(b) === null).map(b => b.code), check: all.filter(b => !b.checked_at).map(b => b.code), old: [...new Set(lots.filter(l => age(l) === 'expired').map(l => product(l.product_id).lt))] };
  const list = Object.entries(bad).filter(([, a]) => a.length);
  if (!list.length && !s.hidden) return printCargo(s);
  form(I('cargoCheck'), `${s.hidden ? `<p class="tip warn" style="margin:0">${k('hiddenGoods')}</p>` : ''}${list.map(([key, a]) => `<p class="tip warn" style="margin:0">${esc(I('cargoLack.' + key, { list: few(a) }))}</p>`).join('')}`, I('cargoGo'), () => { setTimeout(() => printCargo(s)); });
}
function printCargo(s) {
  const P = (key, v) => k('paper.' + key, v), all = shipBoxes(s), w = total(all), row = a => `<tr>${a.map(x => `<td>${x}</td>`).join('')}</tr>`, th = a => `<thead><tr>${a.map(x => `<th>${P(x)}</th>`).join('')}</tr></thead>`, two = x => [x.lt, x.en].filter(Boolean).map(esc).join(' / ');
  const eur = l => l.price === null ? null : l.price * l.qty, lots = all.flatMap(b => lotsIn(b.id)), sum = lots.reduce((a, l) => a + (eur(l) || 0), 0), full = w.full && w.all && lots.every(l => l.price !== null) && !s.hidden;
  const q = l => { const p = product(l.product_id); return P(l.pack ? p.pack ? 'packOf' : 'packs' : 'units', { n: num(l.qty), k: p.pack }); };
  $('sheet').innerHTML = `<h1>${P('title')}</h1><p><b>${esc(D.team)}</b>, ${esc([s.name, s.mission].filter(Boolean).join(', '))}<br>${P('from')}: ${esc(s.origin || '–')}. ${P('to')}: ${esc(s.target || '–')}. ${P('carrier')}: ${esc(s.carrier || '–')}. ${P('date')}: ${esc(D.today)}</p>
    <table>${th(['pallet', 'box', 'name', 'size', 'kg', 'un', 'seal'])}<tbody>${all.map(b => row([esc(b.pallet), esc(b.code), two(b), volume(b) === null ? '' : `${b.l} × ${b.w} × ${b.h}`, weight(b).full ? num(weight(b).kg) : '', esc(b.un), esc(b.seal)])).join('')}</tbody></table>
    <p>${P('sum', { n: all.length, kg: w.full ? I('kg', { n: num(w.kg) }) : I('kg', { n: num(w.kg) }) + ' +', m3: m3(w), eur: sum ? num(sum, 2) + ' €' : '–' })}${full ? '' : `<br>${P('part')}`}</p>${s.hidden ? `<p><b>${k('hiddenGoods')}</b></p>` : ''}
    <h2>${P('content')}</h2><table>${th(['box', 'name', 'qty', 'batch', 'exp', 'owner', 'value'])}<tbody>${all.flatMap(b => lotsIn(b.id).map(l => row([esc(b.code), two(product(l.product_id)), q(l), esc(l.batch), esc(l.expires || ''), esc(l.owner), l.price === null ? '' : num(eur(l), 2)]))).join('')}</tbody></table>
    <div class="hands"><div>${P('hand')}<small>${P('sign')}</small></div><div>${P('take')}<small>${P('sign')}</small></div></div>`;
  window.print();
}

/* pagalbinis sąrašas: oficialų pavojingų krovinių manifestą rengia ir dėžes ženklina vežėjas */
function danger(s) {
  const P = (key, v) => k('paper.' + key, v), all = shipBoxes(s).filter(b => b.un), two = x => [x.lt, x.en].filter(Boolean).map(esc).join(' / ');
  $('sheet').innerHTML = `<h1>${P('danger')}</h1><p><b>${esc(D.team)}</b>, ${esc([s.name, s.mission].filter(Boolean).join(', '))}<br>${P('from')}: ${esc(s.origin || '–')}. ${P('to')}: ${esc(s.target || '–')}. ${P('carrier')}: ${esc(s.carrier || '–')}. ${P('date')}: ${esc(D.today)}</p>
    <table><thead><tr>${['un', 'box', 'pallet', 'content', 'kg'].map(x => `<th>${P(x)}</th>`).join('')}</tr></thead><tbody>${all.map(b => `<tr><td><b>${esc(b.un)}</b></td><td>${esc(b.code)}<br>${two(b)}</td><td>${esc(b.pallet)}</td><td>${lotsIn(b.id).map(l => `${two(product(l.product_id))}: ${esc(num(l.qty))} ${l.pack ? 'pak. / packs' : 'vnt. / pcs'}`).join('<br>')}</td><td>${weight(b).full ? num(weight(b).kg) : ''}</td></tr>`).join('')}</tbody></table>
    ${s.hidden ? `<p><b>${k('hiddenGoods')}</b></p>` : ''}<p>${P('dangerNote')}</p>`;
  window.print();
}

/* ---------- skenavimas ---------- */
let cam = null, job = null;
function stopCam() { if (cam) { cam.stream?.getTracks().forEach(x => x.stop()); clearTimeout(cam.timer); cam = null; } job = null; }
const script = src => new Promise((yes, no) => { if (window.jsQR) return yes(); const e = document.createElement('script'); e.src = src; e.onload = yes; e.onerror = no; document.head.append(e); });
let lastPlace = '';
function scanSetup(s) {
  const last = s && points(s)[0], acts = Object.entries(I('actions')).filter(([a]) => s ? a !== 'moved' : a === 'moved');
  form(I('scan'), `${s ? `<p><b>${esc(s.name)}</b></p><label>${k('scanWhat')}<select class="f" name="action">${acts.map(([a, name]) => `<option value="${a}"${last?.action === a ? ' selected' : ''}>${esc(name)}</option>`).join('')}</select></label>` : '<input type="hidden" name="action" value="moved">'}${placeField('place', I('scanWhere'), last?.place || lastPlace)}`, I('scanStart'), d => {
    const place = d.get('place').trim(); if (!place) return T('errors.need_place'); lastPlace = place; scanNow(s?.id ?? null, d.get('action'), place); return true;
  });
}
function scanNow(id, action, place) {
  const all = id ? shipBoxes(ship(id)) : [];
  dlg.innerHTML = `<div class="in"><h2>${esc(I('actions')[action])}: ${esc(place)}</h2><video id="cam" playsinline muted></video><p class="hit" id="hit" role="status">${k('scanAim')}</p><p id="left"></p>
    <form class="hand" id="hand"><label>${k('scanHand')}<input class="f" name="code" autocomplete="off" autocapitalize="characters"></label><button class="b">${k('scanAdd')}</button></form><div class="ft"><button class="b p" data-do="scanEnd">${k('scanDone')}</button></div></div>`;
  job = { id, action, place, all, seen: new Set(id ? ship(id).moves.filter(m => m.action === action && m.place === place).map(m => m.box) : []), busy: false, last: '', at: 0 };
  left(); $('hand').onsubmit = e => { e.preventDefault(); const f = e.target.code, b = D.boxes.find(b => plain(b.code) === plain(f.value.trim())); if (b) { f.value = ''; hit(b.id); } else say('foreign', T('errors.box_not_found')); };
  camera();
}
function say(cls, text) { const h = $('hit'); if (!h) return; h.className = 'hit ' + cls; h.textContent = text; navigator.vibrate?.(cls === 'ok' ? 80 : [120, 80, 120]); }
function left() {
  const rest = job.all.filter(b => !job.seen.has(b.id));
  $('left').innerHTML = job.id ? `<b>${k('scanCount', { n: job.all.length - rest.length, all: job.all.length })}</b><br><span class="mut">${rest.length ? k('scanLeft', { list: codes(rest) }) : k('scanAll')}</span>` : `<b>${k('scanCountFree', { n: job.seen.size })}</b>`;
}
async function hit(id) {
  const now = job; if (!now || now.busy) return; now.busy = true;
  try {
    const r = await api.stock.scan(now.id, id, now.action, now.place); if (job !== now) return;
    if (r.result !== 'foreign') now.seen.add(id);
    say(r.result, I({ ok: 'scanOk', again: 'scanAgain', foreign: 'scanForeign' }[r.result], { code: r.code })); left();
  } catch (e) { console.warn(e); if (job === now) { say('foreign', errT(e)); now.last = ''; } } finally { now.busy = false; }
}
/* tas pats lipdukas kadre per 4 s nekartojamas */
function seen(text) {
  if (job.busy || (text === job.last && Date.now() - job.at < 4000)) return; job.last = text; job.at = Date.now();
  const id = /#d\/([0-9a-f-]{36})$/.exec(text)?.[1]; if (id) hit(id); else say('again', I('scanBad'));
}
async function camera() {
  const me = cam = {}, video = $('cam');
  try {
    await script('lib/jsqr.js?v=1'); const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment', width: { ideal: 1280 } } });
    if (cam !== me) return stream.getTracks().forEach(x => x.stop());
    me.stream = stream; video.srcObject = stream; await video.play();
  } catch (e) { console.warn(e); if (cam === me) { video.hidden = true; say('', I('scanNoCam')); } return; }
  const c = document.createElement('canvas'), g = c.getContext('2d', { willReadFrequently: true });
  const look = () => {
    if (cam !== me) return;
    if (video.videoWidth && !job.busy) { const z = Math.min(1, 800 / video.videoWidth); c.width = video.videoWidth * z; c.height = video.videoHeight * z; g.drawImage(video, 0, 0, c.width, c.height); const r = jsQR(g.getImageData(0, 0, c.width, c.height).data, c.width, c.height, { inversionAttempts: 'dontInvert' }); if (r?.data) seen(r.data); }
    me.timer = setTimeout(look, 150);
  };
  look();
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const direct = p => p.catch(e => { console.warn(e); toast(errT(e)); return load(); }).catch(e => console.warn(e)), lot = id => D.lots.find(l => l.id === id), here = () => ship(route().id);
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), settings, labels, labelOne: id => printLabels([box(id)]), scan: id => scanSetup(id ? ship(id) : null), scanEnd: () => { dlg.close(); load().catch(e => console.warn(e)); },
  boxNew: () => boxForm(), boxEdit: id => boxForm(box(id)), boxOff: id => boxOff(box(id)), put: id => lotForm({ box_id: id }), lotEdit: id => lotForm(lot(id)), lotMove: id => moveForm(lot(id)), norm: () => normForm(), normEdit: normForm, check: id => check(box(id)), uncheck: id => direct(done('check', id, box(id).version, false, '', null)),
  mark: id => form(I('mark'), placeField('place', I('scanWhere'), lastPlace), T('save'), async d => { lastPlace = d.get('place').trim(); await done('scan', null, id, 'moved', lastPlace); }),
  productNew: () => productForm(), productEdit: id => productForm(product(id)), productOff: id => productOff(product(id)), stock: id => lotForm({ product_id: id }),
  shipNew: id => shipForm(null, id), shipEdit: id => shipForm(ship(id)), shipClose: id => shipClose(ship(id)), load: id => loadForm(ship(id)), cargo: id => cargo(ship(id)), danger: id => danger(ship(id)),
  palletSet: id => { const s = here(); form(I('palletSet'), `<p><b>${esc(box(id).code)}</b></p>${field('pallet', I('pallet'), s.boxes.find(x => x.id === id).pallet, 'maxlength="30"')}${help(I('palletHelp'))}`, T('save'), async d => { await done('load', s.id, s.version, [id], d.get('pallet').trim(), true, true); }); },
  unload: id => { const s = here(); form(I('unload'), `<p>${k('unloadSure', { code: box(id).code })}</p>`, I('unload'), async () => { await done('load', s.id, s.version, [id], '', false, false); }, 'c'); },
  past: (id, b) => direct(api.stock.history(team.id, b.dataset.kind, id).then(h => { history = h; draw(); })),
  menu: (_, b) => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b.dataset.id, b); });
addEventListener('input', e => { if (e.target.id === 'find') { find = e.target.value; const rows = VIEWS[route().what]?.[0] || boxRows; $('rows').innerHTML = rows(); } });
addEventListener('change', e => { if ('where' in e.target.dataset) $('other').hidden = !!e.target.value; });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!D) return; find = ''; history = null; draw(); scrollTo(0, 0); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
