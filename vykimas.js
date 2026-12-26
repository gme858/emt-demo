/* Vykimas ir atvykimas: kelionės atkarpos, vykstančiųjų krepšiai, ką pasiimti, dokumentai ir atvykimo darbai.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<misija>/<rotacija>/<skirtukas>[/<narys>]. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('vyk.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const TABS = ['kelias', 'zmones', 'daiktai', 'darbai'];
let access = null, team = null, D = null;
const route = () => { const [id, no, tab, who] = location.hash.slice(1).split('/').map(decodeURIComponent); return { id: id || '', no: +no || 1, tab: TABS.includes(tab) ? tab : 'kelias', who }; };
const rot = () => D.rotations.find(r => r.no === route().no) || D.rotations[0], edit = () => D.level >= 2, link = (tab, no = rot().no, who = '') => `#${encodeURIComponent(route().id)}/${no}/${tab}${who ? '/' + encodeURIComponent(who) : ''}`;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !APLIKACIJOS(team).some(a => a.id === 'mis')) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.vyk) window.TKalba = document.documentElement.lang = team.lang;
    if (!route().id) return location.replace('misijos.html');
    await load();
  } catch (e) {
    console.error(e); const gone = ['mission_not_found', 'module_off'].includes(e.code);
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.' + e.code) : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="misijos.html">${t('mis.all')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() { const { id } = route(), next = await api.trip.state(id); if (route().id === id) { D = next; draw(); } }
const quiet = () => { if (D && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- skaičiavimai ---------- */
const num = (n, d = 1) => new Intl.NumberFormat('lt-LT', { maximumFractionDigits: d }).format(n);
const kg = (n, part) => V(part ? 'kgPart' : 'kg', { n: num(n) });
const post = p => p.startsWith('x:') ? p.slice(2) : T('mis.roles')[p] || p, grp = p => D.groups[p] || 'kita';
const span = min => V('hours', { h: Math.floor(min / 60), m: Math.round(min % 60) });
const itemsOf = p => rot().items.filter(i => !i.grp || i.grp === grp(p.post)), has = (p, i) => p.packed.includes(i.id);
const bagSum = p => p.bags.reduce((a, b) => a + (b.weight || 0), 0), over = p => rot().info?.limit && bagSum(p) > rot().info.limit;
const person = id => rot().people?.find(p => p.id === id);
function legState(g, now = Date.now()) {
  if (g.cancelled) return 'off'; if (g.came_at) return 'done';
  if (g.left_at) return g.arrive_at && now > +new Date(g.arrive_at) ? 'over' : 'road';
  return g.depart_at && now > +new Date(g.depart_at) ? 'late' : 'plan';
}
/* atvykta, kai baigtos visos atkarpos, kuriomis vyksta žmonės */
function arrival() { const legs = rot().legs.filter(g => !g.cancelled && g.what !== 'cargo'); return legs.length && legs.every(g => g.came_at) ? Math.max(...legs.map(g => +new Date(g.came_at))) : null; }
const at = (x, tz) => `${L.show(x, tz)}${L.offset(tz, +new Date(x)) === L.offset(L.HOME, +new Date(x)) ? '' : ` (${V('home', { date: L.show(x, L.HOME) })})`}`;

/* atvykimo darbai rodomi misijos vietos laiku */
const doneAt = k => k.area === 'arrival' && D.tz ? at(k.at, D.tz) : L.show(k.at, L.HOME);

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
const stat = (name, n, bad, sub) => `<div class="rot${bad ? ' lack' : ''}"><span>${s(name)}</span><strong>${esc(n)}</strong>${sub ? `<span class="mut">${esc(sub)}</span>` : ''}</div>`;
function shell(body) {
  const a = (href, name, cur) => `<a href="${esc(href)}"${cur ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${a('app', T('home'))}${a('app#darbai', T('work'))}${APLIKACIJOS(team).filter(x => x.href).map(x => a(x.href, x.name, x.id === 'mis')).join('')}</nav></div></div>
    <h1>${s('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
function draw() {
  const focus = document.activeElement?.dataset?.key, r = rot(), { tab, who } = route(), one = tab === 'zmones' && who && person(who);
  const head = `<a class="back" href="${one ? link('zmones') : `misijos.html#${esc(route().id)}`}">← ${one ? s('allPeople') : s('backTo', { name: D.name })}</a>${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}`;
  shell(one ? head + profile(one) : `${head}
    <div class="head"><h2>${esc(D.name)}</h2><p class="mut">${esc([D.country, D.place, r.from && `${r.from} – ${r.to || '…'}`].filter(Boolean).join(' · '))}</p></div>
    ${D.rotations.length > 1 ? `<nav class="tabs" aria-label="${t('mis.poll.title')}">${D.rotations.map(x => `<a href="${link(tab, x.no)}"${x === r ? ' aria-current="page"' : ''}>${s('rot', { n: x.no })}</a>`).join('')}</nav>` : ''}
    <nav class="tabs" aria-label="${s('title')}">${TABS.map(k => `<a href="${link(k)}"${k === tab ? ' aria-current="page"' : ''}>${s('tabs.' + k)}</a>`).join('')}</nav>
    ${{ kelias, zmones, daiktai, darbai }[tab](r)}`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function kelias(r) {
  const came = arrival(), first = D.first_patient && +new Date(D.first_patient), ships = D.ships.reduce((a, x) => a + x.kg, 0), part = r.bags.unweighed > 0 || D.ships.some(x => !x.full);
  return `${came ? `<div class="rots">${first && first >= came ? stat('toPatient', span((first - came) / 6e4)) : stat('sinceArrival', span((Date.now() - came) / 6e4), false, V('arrivedNow'))}</div>` : ''}
    <section class="box"><div class="row"><h3 class="grow">${s('legs')}</h3>${edit() ? btn('leg', V('addLeg'), r.legs.length ? '' : 'p') : ''}</div>${r.legs.length ? r.legs.map((g, i) => leg(g, r.legs[i - 1])).join('') : `<p class="mut">${s('noLegs')} ${s('legsNote')}</p>`}</section>
    <section class="box"><h3>${s('cargo')}</h3>${D.ships.length ? D.ships.map(x => `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${s('boxes', { n: x.boxes, ok: x.checked })}</span></span><span>${esc(kg(x.kg, !x.full))}</span></div>`).join('') : `<p class="mut">${s('noShips')}</p>`}
      <dl class="sums"><dt>${s('shipsKg')}</dt><dd>${esc(kg(ships, D.ships.some(x => !x.full)))}</dd><dt>${s('bagsHold')}</dt><dd>${esc(kg(r.bags.hold))}</dd><dt>${s('bagsCabin')}</dt><dd>${esc(kg(r.bags.kg - r.bags.hold))}</dd><dt><b>${s('totals')}</b></dt><dd><b>${esc(kg(ships + r.bags.kg, part))}</b></dd></dl>
      ${part ? `<p class="tip warn">${s('dangers', { list: [D.ships.some(x => !x.full) && V('noWeight').replace(/\.$/, '').toLowerCase(), r.bags.unweighed && `${V('bagsN').toLowerCase()} ${V('unweighed', { n: r.bags.unweighed })}`].filter(Boolean).join('; ') })}</p>` : ''}
      ${APLIKACIJOS(team).some(a => a.id === 'inv' && a.href) ? `<p style="margin-top:14px"><a class="b go" href="inventorius.html#m/${esc(route().id)}">${s('openShips')}</a></p>` : ''}</section>`;
}
const crashOn = () => !window.EMT_CONFIG?.base;
function leg(g, before) {
  const st = legState(g), gap = before && !before.cancelled && !g.cancelled && before.arrive_at && g.depart_at ? (new Date(g.depart_at) - new Date(before.arrive_at)) / 6e4 : 0;
  const time = (name, plan, fact, tz) => `<div><span class="mut">${s(name)}</span><b>${plan ? esc(at(plan, tz)) : s('noTime')}</b>${fact ? `<span>${s(name === 'depart' ? 'leftAt' : 'cameAt', { date: L.show(fact, tz) })}</span>` : ''}</div>`;
  return `${gap > 0 && gap < 2880 ? `<p class="stop">${s('stop', { name: g.origin, n: span(gap) })}</p>` : ''}<article class="leg ${st}"><div class="row"><h4 class="grow">${esc(g.origin)} → ${esc(g.target)}</h4>${tag(V('states.' + st), { done: 'good', road: 'soon', plan: 'none', off: 'none' }[st] || '')}</div>
    <p class="mut">${esc([V('ways')[g.way], V('whats')[g.what], g.what !== 'cargo' && V('people', { n: g.n }), g.carrier, g.organizer && `${V('organizer').toLowerCase()}: ${g.organizer}`].filter(Boolean).join(' · '))}</p>
    <div class="times">${time('depart', g.depart_at, g.left_at, g.depart_tz)}${time('arrive', g.arrive_at, g.came_at, g.arrive_tz)}</div>${g.note ? `<p class="pre">${esc(g.note)}</p>` : ''}${PATIKRA.list(g.checks || [], g.depart_tz)}
    ${edit() ? `<div class="row acts2">${st === 'off' ? btn('on', V('on'), '', g.id) : `${!g.left_at ? btn('left', V('left'), 'g', g.id) : !g.came_at ? btn('came', V('came'), 'p', g.id) : ''}${btn('leg', T('vyk.edit'), '', g.id, ` aria-label="${s('edit')}: ${esc(g.origin)} → ${esc(g.target)}"`)}${g.left_at ? btn('undo', V('undo'), '', g.id) : btn('off', V('off'), '', g.id)}`}</div>${st !== 'off' && PATIKRA.ROAD.includes(g.way) ? `<div class="row acts2">${g.came_at ? '' : btn('car', T('isv.car.title'), '', g.id, ` aria-label="${t('isv.car.title')}: ${esc(g.origin)} → ${esc(g.target)}"`)}${crashOn() ? (g.left_at ? btn('crash', T('isv.crash'), 'bad', g.id, ` aria-label="${t('isv.crash')}: ${esc(g.origin)} → ${esc(g.target)}"`) : '') + (g.crashes ? `<a class="b go" href="registras.html#${esc(encodeURIComponent(route().id))}">${t('isv.crashOpen')}</a>` : '') : ''}</div>` : ''}` : ''}</article>`;
}
function zmones(r) {
  const none = r.n ? '' : `<section class="box"><p>${s('nobody')}</p><p style="margin-top:14px"><a class="b go" href="sudarymas.html#${esc(route().id)}/${r.no}">${s('toTeam')}</a></p></section>`;
  const ok = (r.people || []).filter(p => p.ok).length;
  return `<div class="rots">${stat('peopleN', r.n)}${edit() ? stat('docsOk', V('of', { n: ok, all: r.n }), ok < r.n) : ''}${stat('bagsN', r.bags.n, r.bags.unweighed > 0, `${kg(r.bags.kg)}${r.bags.unweighed ? `, ${V('unweighed', { n: r.bags.unweighed })}` : ''}`)}</div>
    ${edit() ? '' : `<p class="tip" style="margin:0">${s('hidden')}</p>`}${none}${r.n && r.status !== 'approved' ? `<p class="tip" style="margin:0">${s('draft')}</p>` : ''}
    ${edit() && r.n ? `<section class="box"><div class="row"><h3 class="grow">${s('tabs.zmones')}</h3>${btn('print', V('printPeople'))}</div>${r.people.map(p => {
      const need = itemsOf(p).filter(i => i.must), got = need.filter(i => has(p, i)).length;
      return `<a class="li go" href="${link('zmones', r.no, p.id)}" data-key="z${esc(p.id)}"><span class="grow"><b>${esc(p.name)}</b><span class="mut">${esc(post(p.post))}</span></span>${p.ok ? '' : tag(V('bad'))}${need.length ? tag(V('packedOf', { n: got, all: need.length }), got < need.length ? 'soon' : 'good') : ''}${over(p) ? tag(V('over', { n: num(r.info.limit) })) : ''}<span class="r">${esc(p.bags.length ? `${p.bags.map(b => V('bagKinds')[b.kind]).join(', ')}: ${bagSum(p) ? kg(bagSum(p), p.bags.some(b => !b.weight)) : V('notWeighed')}` : V('noBags'))}</span></a>`;
    }).join('')}</section>` : ''}`;
}
function profile(p) {
  const r = rot(), state = d => T('mis.ready.states')[d.state] ? T('mis.ready.states.' + d.state, { date: d.state === 'laukiama' ? d.from : d.until }) : V(d.state), good = d => ['gerai', 'baigiasi', 'neturi'].includes(d.state);
  return `<div class="head"><h2>${esc(p.name)}</h2><p class="mut">${esc([post(p.post), D.name, V('rot', { n: r.no })].join(' · '))}</p></div>
    <section class="box"><div class="row"><h3 class="grow">${s('bags')}</h3>${btn('bag', V('addBag'), p.bags.length ? '' : 'p')}</div><p class="mut">${s('bagsNote')}</p>${p.bags.map(b => `<div class="li"><span class="grow"><b>${s('bagKinds.' + b.kind)}</b><span class="mut">${esc([V('holds')[b.hold ? 'hold' : 'cabin'], b.note].filter(Boolean).join(' · '))}</span></span>${b.weight ? `<b>${esc(kg(b.weight))}</b>` : tag(V('notWeighed'), 'soon')}${btn('bag', V('edit'), '', b.id, ` aria-label="${s('edit')}: ${s('bagKinds.' + b.kind)}"`)}</div>`).join('')}
      ${p.bags.length ? `<p style="margin-top:12px"><b>${s('totals')}: ${esc(kg(bagSum(p)))}</b> ${over(p) ? tag(V('over', { n: num(r.info.limit) })) : ''}</p>` : ''}</section>
    <section class="box"><h3>${s('takes')}</h3>${itemsOf(p).length ? itemsOf(p).map(i => `<label class="tick"><input type="checkbox" data-do="pack" data-id="${esc(i.id)}" data-key="p${esc(i.id)}"${has(p, i) ? ' checked' : ''}><span>${esc(i.name)}${i.must ? '' : ` (${s('optional')})`}${i.note ? `<span class="mut">${esc(i.note)}</span>` : ''}</span></label>`).join('') : `<p class="mut">${s('noItems')}</p>`}</section>
    <section class="box"><div class="row"><h3 class="grow">${s('docs')}</h3>${tag(V(p.ok ? 'ok' : 'bad'), p.ok ? 'good' : '')}</div><p class="mut">${s('docsNote')}</p>${p.docs.map(d => `<div class="li"><span class="grow">${esc(d.name || V('kinds')[d.kind] || d.kind)}</span>${tag(state(d), good(d) ? (d.state === 'baigiasi' ? 'soon' : 'good') : d.travel ? '' : 'soon')}</div>`).join('')}</section>`;
}
function daiktai(r) {
  const n = i => r.people?.filter(p => itemsOf(p).includes(i)) || [];
  return `<section class="box"><div class="row"><h3 class="grow">${s('info')}</h3>${edit() ? btn('info', V('edit')) : ''}</div>${r.info?.text ? `<p class="pre">${esc(r.info.text)}</p>` : `<p class="mut">${s('noInfo')}</p>`}${r.info?.limit ? `<p><b>${s('limitText', { n: num(r.info.limit) })}</b></p>` : ''}<p class="tip">${s('portal')}</p></section>
    <section class="box"><div class="row"><h3 class="grow">${s('items')}</h3>${edit() ? btn('add', V('add'), r.items.length ? '' : 'p', 'item') : ''}</div>${r.items.length ? `${edit() ? `<p class="mut">${s('itemsNote')}</p>` : ''}${r.items.map(i => { const l = n(i), g = l.filter(p => has(p, i)).length; return `<div class="li"><span class="grow"><b>${esc(i.name)}</b><span class="mut">${esc([i.grp ? T('mis.groups')[i.grp] : V('all'), i.must ? V('must').toLowerCase() : V('optional'), i.note].filter(Boolean).join(' · '))}</span></span>${edit() ? `${l.length ? tag(V('of', { n: g, all: l.length }), g < l.length ? 'soon' : 'good') : ''}${btn('item', V('edit'), '', i.id, ` aria-label="${s('edit')}: ${esc(i.name)}"`)}` : ''}</div>`; }).join('')}` : `<p class="mut">${s('empty')}</p>`}</section>`;
}
function darbai(r) {
  return ['docs', 'arrival'].map(area => {
    const list = r.tasks.filter(k => k.area === area), left = list.filter(k => k.state !== 'skip'), ok = left.filter(k => k.state === 'done').length, name = area === 'docs' ? 'docsList' : 'arrival';
    return `<section class="box"><div class="row"><h3 class="grow">${s(name)}</h3>${left.length ? tag(V('of', { n: ok, all: left.length }), ok < left.length ? 'soon' : 'good') : ''}${edit() ? btn('add', V('add'), list.length ? '' : 'p', area) : ''}</div><p class="mut">${s(name + 'Note')}</p>${list.length ? list.map(k => `<div class="li task ${k.state}"><span class="grow"><b>${esc(k.name)}</b>${late(k) ? tag(V('dueLate', { date: k.due }), 'crit') : ''}<span class="mut">${esc([k.due && !late(k) && ['todo', 'doing'].includes(k.state) && V('dueBy', { date: k.due }), edit() && `${V('owner')}: ${k.owner || V('noOwner')}`, k.ref, k.note, k.state === 'done' && k.at && (k.by_name ? V('doneBy', { by: k.by_name, date: doneAt(k) }) : doneAt(k))].filter(Boolean).join(' · '))}</span></span>
      ${edit() ? `<select class="f" data-do="state" data-id="${esc(k.id)}" data-key="s${esc(k.id)}" aria-label="${s('stateOf', { name: k.name })}">${Object.entries(V('taskStates')).map(([v, x]) => `<option value="${v}"${v === k.state ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select>${btn('task', V('edit'), '', k.id, ` aria-label="${s('edit')}: ${esc(k.name)}"`)}` : tag(V('taskStates')[k.state], { done: 'good', doing: 'soon' }[k.state] || 'none')}</div>`).join('') : `<p>${s('empty')}</p>`}</section>`;
  }).join('');
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,select,textarea,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const done = async (what, ...args) => { await api.trip[what](...args); await load(); toast(T('saved')); };
const direct = p => p.catch(e => { console.warn(e); toast(errT(e)); return load(); }).catch(e => console.warn(e));
const sure = (title, body, button, go) => form(title, body, button, go, 'c');
const field = (name, label, value, extra = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}></label>`;
const pick = (name, label, all, value) => `<label>${esc(label)}<select class="f" name="${name}">${all.map(([v, x]) => `<option value="${esc(v)}"${v === value ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
const area = (name, label, value, max, note = '') => `<label>${esc(label)}<textarea class="f" name="${name}" maxlength="${max}">${esc(value)}</textarea>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const number = v => { const x = String(v ?? '').trim().replace(',', '.'); return x === '' ? null : Number(x); };
const find = (list, id) => rot()[list].find(x => x.id === id), args = () => [route().id, rot().no];

function editLeg(id) {
  const g = find('legs', id), last = rot().legs.filter(x => !x.cancelled).at(-1), zones = L.zones().map(z => [z.tz, z.label]), v = (x, tz) => x ? L.toField(x, tz) : '';
  const dz = g?.depart_tz || last?.arrive_tz || L.HOME, az = g?.arrive_tz || D.tz || L.HOME, people = rot().people;
  form(V(g ? 'editLeg' : 'addLeg'), `${field('origin', V('origin'), g ? g.origin : last?.target, 'maxlength="120"')}${field('target', V('target'), g?.target, 'maxlength="120"')}
    <div class="two">${pick('way', V('way'), Object.entries(V('ways')), g?.way || 'bus')}${pick('what', V('what'), Object.entries(V('whats')), g?.what || 'both')}</div><p class="mut">${s('localNote')}</p>
    <div class="two">${field('depart', V('depart'), v(g?.depart_at, dz), 'type="datetime-local"')}${pick('dz', V('zone'), zones, dz)}</div><div class="two">${field('arrive', V('arrive'), v(g?.arrive_at, az), 'type="datetime-local"')}${pick('az', V('zone'), zones, az)}</div>
    <div class="two">${field('carrier', V('carrier'), g?.carrier, 'maxlength="120"')}${field('organizer', V('organizer'), g?.organizer, 'maxlength="120"')}</div>${area('note', V('note'), g?.note, 1000)}
    ${people.length ? `<fieldset class="pick" id="who"><legend>${s('skip')}</legend><p class="mut" style="margin:0">${s('skipNote')}</p>${people.map(p => `<label><input type="checkbox" name="who" value="${esc(p.id)}"${g?.skip.includes(p.id) ? '' : ' checked'}><span>${esc(p.name)}</span><span class="mut">${esc(post(p.post))}</span></label>`).join('')}</fieldset>` : ''}`, T('save'), d => {
    const on = d.getAll('who'), time = (name, tz) => d.get(name) ? L.fromField(d.get(name), d.get(tz)) : null, dep = time('depart', 'dz'), arr = time('arrive', 'az');
    if (!d.get('origin').trim() || !d.get('target').trim()) return T('errors.need_places'); if (dep && arr && arr <= dep) return T('errors.bad_times');
    /* „tik krovinys“ atkarpos žmonių sąrašas nesvarbus */
    return done('leg', ...args(), g?.id ?? null, g?.version ?? null, { what: d.get('what'), way: d.get('way'), origin: d.get('origin'), target: d.get('target'), depart_at: dep, arrive_at: arr, depart_tz: d.get('dz'), arrive_tz: d.get('az'), carrier: d.get('carrier'), organizer: d.get('organizer'), note: d.get('note'), skip: d.get('what') === 'cargo' ? [] : people.filter(p => !on.includes(p.id)).map(p => p.id) });
  });
  const hide = () => { const w = $('who'); if (w) w.hidden = $('dform').what.value === 'cargo'; }; $('dform').what.onchange = hide; hide();
}
function mark(what, id) {
  const g = find('legs', id), tz = what === 'left' ? g.depart_tz : g.arrive_tz;
  form(V(what), `<p>${esc(g.origin)} → ${esc(g.target)}</p>${field('at', V('when', { zone: L.label(tz) }), L.toField(new Date(), tz), 'type="datetime-local"')}${what === 'left' && g.what !== 'cargo' ? `<p class="mut">${V('locks')}</p>` : ''}`, V(what), d => d.get('at') ? done('mark', g.id, g.version, what, L.fromField(d.get('at'), tz)) : T('errors.bad_times'));
}
function editBag(id) {
  const p = person(route().who), b = p.bags.find(x => x.id === id);
  form(V(b ? 'editBag' : 'addBag'), `${pick('kind', V('kind'), Object.entries(V('bagKinds')), b?.kind || 'backpack')}${pick('hold', V('hold'), Object.entries(V('holds')), b && !b.hold ? 'cabin' : 'hold')}<label>${s('weight')}<input class="f" name="weight" inputmode="decimal" autocomplete="off" value="${esc(b?.weight != null ? num(b.weight, 2).replace(/\s/g, '') : '')}"><span class="mut">${s('weightLater')}</span></label>${field('note', V('bagNote'), b?.note, 'maxlength="200"')}${b ? `<button type="button" class="b bad" data-do="bagOff" data-id="${esc(b.id)}">${s('removeBag')}</button>` : ''}`, T('save'), d => {
    const w = number(d.get('weight')); if (w !== null && !(w > 0 && w <= 500)) return T('errors.bad_weight');
    return done('bag', ...args(), p.id, b?.id ?? null, b?.version ?? null, { kind: d.get('kind'), hold: d.get('hold') === 'hold', weight: w, note: d.get('note') });
  });
}
function bagOff(id) {
  const p = person(route().who), b = p.bags.find(x => x.id === id), name = V('bagKinds')[b.kind];
  sure(V('removeSure', { name }), `<p>${esc(p.name)}</p>`, V('removeBag'), () => done('bag', ...args(), p.id, b.id, b.version, { ...b, active: false }));
}
function editInfo() {
  const i = rot().info;
  form(V('info'), `${area('info', V('info'), i?.text, 4000, V('infoNote'))}<label>${s('limit')}<input class="f" name="limit" inputmode="decimal" autocomplete="off" value="${esc(i?.limit ? num(i.limit, 2) : '')}"></label>`, T('save'), d => {
    const n = number(d.get('limit')); if (n !== null && !(n > 0 && n <= 500)) return T('errors.bad_weight'); return done('info', ...args(), i?.version ?? null, d.get('info'), n);
  });
}
/* siūlomi įrašai yra pavyzdžiai; rodomi tik tie, kurių sąraše dar nėra */
function add(kind) {
  const have = new Set((kind === 'item' ? rot().items : rot().tasks.filter(k => k.area === kind)).map(x => x.name.toLowerCase())), packs = Object.entries(kind === 'item' ? V('packs') : V('taskPacks')[kind]).map(([name, l]) => [name, l.filter(x => !have.has(x.toLowerCase()))]).filter(([, l]) => l.length);
  form(V('addTitle'), `${packs.length ? `<h3>${s('suggested')}</h3><p class="mut">${s('suggestNote')}</p>${packs.map(([name, l]) => `<fieldset class="pick"><legend><b>${esc(name)}</b></legend>${l.map(x => `<label><input type="checkbox" name="name" value="${esc(x)}">${esc(x)}</label>`).join('')}</fieldset>`).join('')}` : ''}${area('more', V('addTitle'), '', 4000, V('addNote'))}`, V('add'), d => {
    const names = [...d.getAll('name'), ...d.get('more').split('\n')].map(x => x.trim()).filter(Boolean); if (!names.length) return T('errors.need_name'); if (names.some(x => x.length > 200) || names.length > 60) return T('errors.too_long');
    return done('add', ...args(), kind, names);
  });
}
const offBtn = (what, id) => `<button type="button" class="b bad" data-do="${what}" data-id="${esc(id)}">${s('remove')}</button>`;
function editItem(id) {
  const i = find('items', id);
  form(V('items'), `${field('name', V('name'), i.name, 'maxlength="200"')}${pick('grp', V('forWho'), [['', V('all')], ...Object.entries(T('mis.groups'))], i.grp || '')}<label class="tick"><input type="checkbox" name="must"${i.must ? ' checked' : ''}><span>${s('must')}</span></label>${field('note', V('note'), i.note, 'maxlength="300"')}${offBtn('itemOff', id)}`, T('save'), d => done('item', i.id, i.version, { name: d.get('name'), grp: d.get('grp'), must: !!d.get('must'), note: d.get('note') }));
}
function editTask(id) {
  const k = find('tasks', id), people = rot().people.map(p => [p.id, p.name]); if (k.owner_id && !people.some(([v]) => v === k.owner_id)) people.unshift([k.owner_id, k.owner]);
  form(V(k.area === 'docs' ? 'docsList' : 'arrival'), `${field('name', V('name'), k.name, 'maxlength="200"')}${pick('state', V('state'), Object.entries(V('taskStates')), k.state)}${pick('owner', V('owner'), [['', V('noOwner')], ...people], k.owner_id || '')}${field('due', V('due'), k.due || '', 'type="date"')}${field('ref', V('ref'), k.ref, 'maxlength="120"')}${area('note', V('note'), k.note, 500)}${offBtn('taskOff', id)}`, T('save'), d => done('task', k.id, k.version, Object.fromEntries(['name', 'state', 'owner', 'due', 'ref', 'note'].map(x => [x, d.get(x)]))));
}
const late = k => !!k.due && ['todo', 'doing'].includes(k.state) && k.due < new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
const taskData = k => ({ name: k.name, state: k.state, owner: k.owner_id, ref: k.ref, note: k.note, due: k.due || '' });
function print() {
  const r = rot(), P = (key, v) => s('paper.' + key, v), en = V('rolesEn');
  $('sheet').innerHTML = `<h1>${P('title')}</h1><p>${D.kind === 'pratybos' ? `<b>${P('drill')}.</b> ` : ''}<b>${esc(D.team)}</b>, ${esc([D.name, D.country].filter(Boolean).join(', '))}<br>${P('date')}: ${esc(D.today)}${r.status === 'approved' ? '' : `<br><b>${P('draft')}</b>`}</p>
    <table><thead><tr>${['no', 'name', 'post', 'doc', 'bags', 'kg'].map(k => `<th>${P(k)}</th>`).join('')}</tr></thead><tbody>${r.people.map((p, i) => `<tr><td>${i + 1}</td><td>${esc(p.name)}</td><td>${esc(post(p.post))}${en[p.post] ? ` / ${esc(en[p.post])}` : ''}</td><td></td><td>${p.bags.length || ''}</td><td>${p.bags.length && p.bags.every(b => b.weight) ? esc(num(bagSum(p))) : ''}</td></tr>`).join('')}</tbody></table>
    <p>${P('total', { n: r.people.length, b: r.bags.n, kg: num(r.bags.kg) })}${r.bags.unweighed ? `<br>${P('part')}` : ''}</p>`;
  toast(V('paper.hand')); window.print();
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), print, info: editInfo, leg: b => editLeg(b.dataset.id), left: b => mark('left', b.dataset.id), came: b => mark('came', b.dataset.id),
  car: b => { const g = find('legs', b.dataset.id); PATIKRA.legCheck(g, p => done('check', g.id, p)); },
  crash: b => { const g = find('legs', b.dataset.id); PATIKRA.crash({ tz: g.depart_tz, vehicle: g.checks.length === 1 ? g.checks[0].vehicle : '' }, async p => { await api.event.incident(route().id, { ...p, leg: g.id }); await load(); toast(T('reg.crash.sent')); }); },
  undo: b => { const g = find('legs', b.dataset.id); sure(V('undoSure'), `<p>${esc(g.origin)} → ${esc(g.target)}</p>`, V('undo'), () => done('mark', g.id, g.version, 'undo', null)); },
  off: b => { const g = find('legs', b.dataset.id); sure(V('offSure'), `<p>${s('offText', { from: g.origin, to: g.target })}</p>`, V('off'), () => done('mark', g.id, g.version, 'off', null)); },
  on: b => { const g = find('legs', b.dataset.id); direct(done('mark', g.id, g.version, 'on', null)); },
  bag: b => editBag(b.dataset.id), bagOff: b => bagOff(b.dataset.id), add: b => add(b.dataset.id), item: b => editItem(b.dataset.id), task: b => editTask(b.dataset.id),
  itemOff: b => { const i = find('items', b.dataset.id); sure(V('removeSure', { name: i.name }), '', V('remove'), () => done('item', i.id, i.version, { ...i, active: false })); },
  taskOff: b => { const k = find('tasks', b.dataset.id); sure(V('removeSure', { name: k.name }), '', V('remove'), () => done('task', k.id, k.version, { ...taskData(k), active: false })); },
  menu: b => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => {
  const { do: what, id } = e.target.dataset;
  if (what === 'pack') direct(done('pack', id, route().who, e.target.checked));
  if (what === 'state') { const k = find('tasks', id); direct(done('task', k.id, k.version, { ...taskData(k), state: e.target.value })); }
});
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; if (D) { draw(); scrollTo(0, 0); } load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
