/* Paties nario langas: jo kelionės. Duomenų bazė atiduoda tik prisijungusio nario duomenis, teisės į Misijas nereikia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('akt.' + key, v), s = (key, v) => t('akt.' + key, v);
/* kelionės planas, daiktai ir dokumentų aplankai į misijos serverį nekeliauja */
const base = !!window.EMT_CONFIG?.base;
let trips = null, docs = true, tasks = true, waiting = 0, toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    const access = await api.access(); if (!access || access.must_change || access.need_code) return location.replace('app');
    const lang = access.teams[0]?.lang; if (window.TEKSTAI[lang]?.akt) window.TKalba = document.documentElement.lang = lang;
    docs = !base && !access.teams[0]?.off?.includes('dok'); tasks = !access.teams[0]?.off?.includes('mis'); trips = await api.trip.mine(); draw();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`;
  }
}
/* grįžus į langą parodomi pakeitimai; kol įrašoma varnelė, nepertraukiama */
const quiet = () => { if (trips && !document.hidden && !waiting) api.trip.mine().then(x => { if (!waiting) { trips = x; draw(); } }).catch(e => console.warn(e)); };

const num = n => new Intl.NumberFormat('lt-LT', { maximumFractionDigits: 1 }).format(n), kg = n => V('kg', { n: num(n) });
const post = p => p.startsWith('x:') ? p.slice(2) : T('mis.roles')[p] || p, tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
const key = x => `${x.id}/${x.no}`, current = () => trips.find(x => key(x) === decodeURIComponent(location.hash.slice(1))) || trips[0];
/* vietos laikas, o jei jis kitoks, šalia ir Lietuvos */
const other = (at, tz) => L.offset(tz, +new Date(at)) !== L.offset(L.HOME, +new Date(at)), local = (at, tz) => L.show(at, tz) + (other(at, tz) ? ` (${V('home', { at: L.show(at, L.HOME) })})` : '');
const legState = g => g.came_at ? 'done' : g.left_at ? 'road' : g.depart_at && Date.now() > +new Date(g.depart_at) ? 'late' : 'plan';
function left(g) {
  if (legState(g) === 'late') return V('late');
  const day = x => Date.parse(L.show(x, g.depart_tz).slice(0, 10)), n = Math.round((day(g.depart_at) - day(new Date().toISOString())) / 864e5);
  return n < 1 ? V('today') : n === 1 ? V('tomorrow') : V('inDays', { n });
}
/* automobiliu važiuojant kelionėje – patikra ir eismo įvykis; registre jį papildo visi važiavusieji */
const crashOn = () => tasks && !window.EMT_CONFIG?.base;
const ride = g => !PATIKRA.ROAD.includes(g.way) ? '' : `${PATIKRA.list(g.checks, g.depart_tz)}<div class="row" style="margin-top:16px">${g.came_at ? '' : `<button class="b" data-do="car" data-id="${esc(g.id)}">${t('isv.car.title')}</button>`}${crashOn() && g.left_at ? `<button class="b bad" data-do="crash" data-id="${esc(g.id)}">${t('isv.crash')}</button>` : ''}${crashOn() && g.crashes ? `<a class="b go" href="registras.html#${esc(encodeURIComponent(current().id))}">${t('isv.crashOpen')}</a>` : ''}</div>`;
function first(x) {
  const g = x.legs.find(y => !y.came_at);
  if (!x.legs.length) return `<section class="box go1"><h3>${s('next')}</h3><p>${s('noLegs')}</p>${x.from ? `<p>${s('dates', { from: x.from, to: x.to || '…' })}</p>` : ''}</section>`;
  if (!g) return `<section class="box go1"><h3>${s('there')}</h3><p>${s('thereText')}</p></section>`;
  const state = legState(g), name = state === 'road' ? 'road' : x.legs[0] === g ? 'next' : 'then';
  return `<section class="box go1"><div class="row"><h3 class="grow">${s(name)}</h3>${state !== 'road' && g.depart_at ? tag(left(g), state === 'late' ? '' : 'soon') : ''}</div>
    ${state === 'road' ? '' : `<strong class="big">${g.depart_at ? esc(L.show(g.depart_at, g.depart_tz)) : s('noTime')}</strong>${g.depart_at && other(g.depart_at, g.depart_tz) ? `<p class="mut">${s('home', { at: L.show(g.depart_at, L.HOME) })}</p>` : ''}`}
    <p class="way"><b>${esc(g.origin)}</b> → ${esc(g.target)}</p><p class="mut">${esc([T('akt.ways')[g.way], g.carrier].filter(Boolean).join(' · '))}</p>${g.arrive_at ? `<p>${s('arrive', { at: local(g.arrive_at, g.arrive_tz) })}</p>` : ''}${g.note ? `<p class="pre">${esc(g.note)}</p>` : ''}${ride(g)}</section>`;
}
const route = x => x.legs.length < 2 ? '' : `<section class="box"><h3>${s('route')}</h3>${x.legs.map(g => { const st = legState(g); return `<div class="li"><span class="grow"><b>${esc(g.origin)} → ${esc(g.target)}</b><span class="mut">${esc([g.depart_at ? local(g.depart_at, g.depart_tz) : V('noTime'), T('akt.ways')[g.way]].join(' · '))}</span></span>${tag(V('leg')[st], { done: 'good', road: 'soon', plan: 'none' }[st] || '')}</div>`; }).join('')}</section>`;
function lacks(x) {
  const bad = x.docs.filter(d => !['gerai', 'neturi'].includes(d.state)), stop = bad.filter(d => d.travel && d.state !== 'baigiasi'), soon = bad.filter(d => !stop.includes(d));
  const line = d => `<div class="li"><span class="grow"><b>${esc(d.name || T('mis.ready.kinds')[d.kind] || d.kind)}</b></span>${tag(T('mis.ready.states.' + d.state, { date: d.state === 'laukiama' ? d.from : d.until }), stop.includes(d) ? '' : 'soon')}</div>`;
  return `<section class="box"><h3>${s('missing')}</h3>${stop.length ? `<p class="tip warn">${s(x.kind === 'pratybos' ? 'stopDrill' : 'stop')}</p>${stop.map(line).join('')}` : `<p class="fine">${s('allOk')}</p>`}${soon.length ? `<p style="margin-top:14px">${s('soon')}</p>${soon.map(line).join('')}` : ''}${bad.length ? `<p class="mut" style="margin-top:12px">${s('docHow')}</p>` : ''}</section>`;
}
function takes(x) {
  const must = x.items.filter(i => i.must), got = must.filter(i => i.has).length;
  return `<section class="box"><div class="row"><h3 class="grow">${s('take')}</h3>${must.length ? tag(V('packed', { n: got, all: must.length }), got < must.length ? 'soon' : 'good') : ''}</div>${x.limit ? `<p>${s('limit', { n: num(x.limit) })}</p>` : ''}
    ${x.items.length ? x.items.map(i => `<label class="tick"><input type="checkbox" data-id="${esc(i.id)}"${i.has ? ' checked' : ''}><span>${esc(i.name)}${i.must ? '' : ` (${s('optional')})`}${i.note ? `<span class="mut">${esc(i.note)}</span>` : ''}</span></label>`).join('') : `<p class="mut">${s('noItems')}</p>`}
    ${x.bags.length ? `<h4 style="margin:18px 0 0">${s('bags')}</h4>${x.bags.map(b => `<div class="li"><span class="grow">${esc([T('akt.bagKinds')[b.kind], T('akt.holds')[b.hold ? 'hold' : 'cabin'], b.note].filter(Boolean).join(' · '))}</span>${b.weight ? `<b>${esc(kg(b.weight))}</b>` : tag(V('notWeighed'), 'soon')}</div>`).join('')}` : ''}</section>`;
}
function draw() {
  const focus = document.activeElement?.dataset?.id, x = trips.length && current();
  $('app').innerHTML = `<header class="top"><a class="b" style="display:flex;align-items:center;text-decoration:none;color:inherit" href="app">${t('home')}</a><h1>${s('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main class="my">${!x ? `<section class="box"><h2>${s('none')}</h2><p>${s('noneText')}</p></section>` : `
    ${trips.length > 1 ? `<nav class="tabs" aria-label="${s('title')}">${trips.map(y => `<a href="#${esc(encodeURIComponent(key(y)))}"${y === x ? ' aria-current="page"' : ''}>${esc(y.name)}${trips.filter(z => z.id === y.id).length > 1 ? `, ${s('rot', { n: y.no })}` : ''}</a>`).join('')}</nav>` : ''}
    ${x.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}
    <div class="head"><h2>${esc(x.name)}</h2><p class="mut">${esc([x.country, x.place, V('rot', { n: x.no }), x.from && `${x.from} – ${x.to || '…'}`].filter(Boolean).join(' · '))}</p><p>${s('as', { post: post(x.post) })}${x.lead ? `<br>${s('lead', { name: x.lead })}` : ''}</p></div>
    ${x.final ? '' : `<p class="tip" style="margin:0">${s('draft')}</p>`}
    ${base ? `<p class="tip" style="margin:0">${s('noTrip')}</p>` : first(x)}${lacks(x)}${base ? '' : takes(x)}${!base && x.info ? `<section class="box"><h3>${s('info')}</h3><p class="pre">${esc(x.info)}</p></section>` : ''}${base ? '' : route(x)}
    <p class="row">${!tasks ? '' : `<a class="b go" href="uzduotys.html#${esc(encodeURIComponent(x.id))}">${s('jobs')}</a><a class="b go" href="isvykos.html#${esc(encodeURIComponent(x.id))}">${s('outings')}</a><a class="b go" href="registras.html#${esc(encodeURIComponent(x.id))}">${s('events')}</a>`}${window.EMT_CONFIG?.base || !tasks ? '' : `<a class="b go" href="planai.html#${esc(encodeURIComponent(x.id))}">${s('plans')}</a>`}${docs ? `<a class="b go" href="dokumentai.html#${esc(encodeURIComponent(x.id))}">${s('docs')}</a>` : ''}</p>`}</main>`;
  if (focus) document.querySelector(`[data-id="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
async function pack(box) {
  const x = current(), i = x.items.find(y => y.id === box.dataset.id); i.has = box.checked; draw(); waiting++;
  try { await api.trip.myPack(i.id, i.has); } catch (e) { console.warn(e); toast(T('errors.' + e?.code) || T('errors.other')); }
  waiting--; quiet();
}
const leg = b => current().legs.find(g => g.id === b.dataset.id), renew = async say => { trips = await api.trip.mine(); draw(); toast(say); };
const DO = { start, out: () => api.signOut(),
  car: b => { const g = leg(b); PATIKRA.legCheck(g, async p => { await api.trip.check(g.id, p); await renew(T('saved')); }); },
  crash: b => { const g = leg(b), id = current().id; PATIKRA.crash({ tz: g.depart_tz, vehicle: g.checks.length === 1 ? g.checks[0].vehicle : '' }, async p => { await api.event.incident(id, { ...p, leg: g.id }); await renew(T('reg.crash.sent')); }); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => { if (e.target.matches('.tick [data-id]')) pack(e.target); });
addEventListener('hashchange', () => { if (trips) { draw(); scrollTo(0, 0); } });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
