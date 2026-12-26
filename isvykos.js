/* Išvykos į užduotis: kas misijos metu išvykęs iš bazės, kas leido, kada grįš ir kas vėluoja.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<misija>[/<išvyka>]. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('isv.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const POLL = 2e4, OLD = 9e4;
let access = null, team = null, D = null, events = null, skew = 0, got = 0, hasMis = false;
const route = () => { const [id, one] = location.hash.slice(1).split('/').map(decodeURIComponent); return { id: id || '', one: one || '' }; };
const now = () => Date.now() + skew, link = one => `#${encodeURIComponent(route().id)}${one ? '/' + encodeURIComponent(one) : ''}`;
let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code) return location.replace('app');
    hasMis = APLIKACIJOS(team).some(a => a.id === 'mis');
    if (window.TEKSTAI[team.lang]?.isv) window.TKalba = document.documentElement.lang = team.lang;
    /* misijos serveryje įrašytos išvykos į debesį negrįžtų, todėl langas ten kol kas neatidaromas */
    if (!route().id || window.EMT_CONFIG?.base) return location.replace(hasMis ? 'misijos.html' : 'aktyvios.html');
    await load();
  } catch (e) {
    console.error(e); const gone = e.code === 'mission_not_found';
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.mission_not_found') : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="app">${t('home')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() {
  const { id, one } = route(), [next, away] = await Promise.all([api.outing.state(id), api.outing.away(id)]), o = next.outings?.find(x => x.id === one);
  const ev = o && !o.other ? await api.outing.events(one) : null;
  if (route().id !== id || route().one !== one) return;
  D = next; D.away = away; events = ev; skew = new Date(D.now) - Date.now(); got = Date.now(); draw();
}
let loading = false;
/* kol atidarytas dialogas, duomenys atnaujinami, bet langas neperpiešiamas (žr. draw) */
const quiet = async () => { if (!D || document.hidden || loading) return; loading = true; try { await load(); } catch (e) { console.warn(e); draw(); } loading = false; };

/* ---------- laikas ir vėlavimas ---------- */
const tz = () => D.tz || L.HOME, clock = x => L.show(x, tz()), hm = x => L.time(new Date(x), tz()), dayOf = x => clock(x).slice(0, 10);
const short = x => dayOf(x) === dayOf(now()) ? hm(x) : clock(x), mins = x => Math.floor((now() - new Date(x)) / 6e4);
/* tą patį skaičiuoja duomenų bazės funkcija private.outing_alert */
function alertOf(o) {
  const r = D.rules, m = x => x ? mins(x) : -1e9;
  if (o.state !== 'out') return 0; if (o.help_at) return 5; if (o.reported_at) return m(o.reported_at) >= r.contact_min ? 2 : 0;
  const back = m(o.back_at); if (back >= r.crit_min) return 4; if (back >= r.boss_min) return 3;
  if (back >= r.contact_min || m(o.last_ok) >= r.check_min + r.contact_min || (!o.recall_ok_at && m(o.recall_at) >= r.contact_min)) return 2;
  return back >= 0 || m(o.last_ok) >= r.check_min ? 1 : 0;
}
function why(o) {
  const r = D.rules, a = alertOf(o); if (o.state !== 'out' || a === 5) return ''; if (o.reported_at) return V('why.report', { n: mins(o.reported_at) });
  const back = mins(o.back_at), late = mins(o.last_ok) - r.check_min;
  return [back > 0 ? V('why.back', { n: back }) : back === 0 ? V('why.back1') : '', late > 0 ? V('why.check', { n: late }) : late === 0 ? V('why.check1') : '', o.recall_at && !o.recall_ok_at ? V('why.recall', { n: mins(o.recall_at) }) : ''].filter(Boolean).join(' ');
}
/* trumpas išėjimas ir darbas klinikoje; klinikoje žmogaus vieta žinoma, todėl pasibaigęs laikas tik primenamas */
const awayAlert = a => { const m = mins(a.back_at), r = D.away.rules; return m < 0 ? 0 : a.kind === 'clinic' ? 1 : m >= r.boss_min ? 3 : m >= r.contact_min ? 2 : 1; };
const awayNow = kind => (D.away.list || []).filter(a => !a.ended_at && (!kind || a.kind === kind)), awayName = a => a.kind === 'clinic' ? V('aw.clinic') : a.place;
const desk = () => D.me.duty || D.me.boss, dueAt = o => new Date(+new Date(o.last_ok) + D.rules.check_min * 6e4);
const post = p => !p ? '' : p.startsWith('x:') ? p.slice(2) : T('mis.roles')[p] || p, count = o => o.people?.length ?? o.n;

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
function badge(o) {
  if (o.state !== 'out') return tag(V('states.' + (o.state === 'plan' && !o.leave_at ? 'delayed' : o.state)), { allowed: 'good', done: 'good', asked: 'soon' }[o.state] || 'none');
  const a = alertOf(o); if (a >= 3) return tag(V('alerts')[a], 'now'); if (a === 2 && !o.reported_at) return tag(V('alerts')[2]);
  return tag(V('alerts')[o.reported_at ? 'back' : o.recall_at ? 'recall' : a], a || o.reported_at || o.recall_at ? 'soon' : 'good');
}
function shell(body) {
  const a = (href, name, cur) => `<a href="${esc(href)}"${cur ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${a('app', T('home'))}${a('app#darbai', T('work'))}${APLIKACIJOS(team).filter(x => x.href).map(x => a(x.href, x.name, x.id === 'mis')).join('')}</nav></div></div>
    <h1>${s('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const sorted = list => [...list].sort((a, b) => alertOf(b) - alertOf(a) || new Date(a.back_at) - new Date(b.back_at));
function draw() {
  if ($('dlg').open) return;
  const focus = document.activeElement?.dataset?.key, menu = document.querySelector('.menu [aria-expanded=true]'); if (menu) return;
  const all = D.outings || [], out = all.filter(o => o.state === 'out'), late = [...out.filter(o => alertOf(o) > 1), ...(D.me.full ? awayNow().filter(a => awayAlert(a) > 1) : [])], o = route().one && all.find(x => x.id === route().one && !x.other);
  document.title = `${late.length ? `(${late.length}) ` : ''}${V('title')}`;
  const top = `${Date.now() - got > OLD ? `<p class="lost" role="alert">${s('offline', { at: hm(got + skew) })}</p>` : ''}<a class="back" href="${o ? link() : hasMis ? `misijos.html#${esc(route().id)}` : 'aktyvios.html'}">← ${o ? s('all') : hasMis ? s('backTo', { name: D.name }) : s('backMine')}</a>${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}`;
  shell(top + (o ? card(o) : main(all, out, late)));
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
const stat = (name, n, cls = '') => `<div class="rot ${cls}"><span>${s('stats.' + name)}</span><strong>${n}</strong></div>`;
function main(all, out, late) {
  const full = D.me.full, asked = all.filter(o => o.state === 'asked' && !o.other), mine = all.filter(o => o.mine && ['asked', 'allowed', 'out'].includes(o.state)), plans = all.filter(o => ['plan', 'allowed'].includes(o.state) || (o.state === 'asked' && o.other));
  const past = all.filter(o => ['done', 'cancelled', 'refused'].includes(o.state)).reverse(), days = [...new Set(plans.filter(o => o.leave_at).map(o => dayOf(o.leave_at)))], wait = plans.filter(o => !o.leave_at);
  const head = `<div class="head row"><div class="grow"><h2>${esc(D.name)}</h2><p class="mut">${esc([D.country, D.place].filter(Boolean).join(' · '))}</p><p>${s('local')}: <b>${esc(hm(now()))}</b>${L.offset(tz()) === L.offset(L.HOME) ? '' : ` <span class="mut">(${s('home', { at: L.time(new Date(now()), L.HOME) })})</span>`}</p></div>${full ? btn('settings', V('settings')) : ''}</div>`;
  const stats = `<div class="rots">${stat('out', D.out)}${stat('short', D.away.short)}${stat('base', Math.max(0, D.all - D.out - D.away.short))}${full ? stat('late', late.length, late.length ? 'alarm' : '') + (asked.length ? stat('asked', asked.length, 'lack') : '') : ''}</div>`;
  if (!D.outings) return `${head}${stats}<p class="tip" style="margin:0">${s('counts')}</p>${duty()}`;
  const add = full || D.me.crew ? btn('add', V('add'), 'p') : '';
  const parts = full && { out: `<section class="box"><div class="row"><h3 class="grow">${s('now')}</h3>${add}</div>${out.length ? sorted(out).map(row).join('') : `<p class="mut">${s('none')}</p>`}</section>${asked.length ? `<section class="box"><h3>${s('wait')}</h3>${asked.map(row).join('')}</section>` : ''}`, short: awayPart('short'), clinic: awayPart('clinic') };
  return `${head}${mine.map(panel).join('')}${self(mine)}${stats}
    ${full ? order().map(k => parts[k]).join('') : ''}
    ${duty()}
    <section class="box"><div class="row"><h3 class="grow">${s('plans')}</h3>${full ? '' : add}</div>${plans.length ? '' : `<p class="mut">${s('noPlans')}</p>`}${days.map(d => `<h4 class="day">${esc(L.day(new Date(plans.find(o => o.leave_at && dayOf(o.leave_at) === d).leave_at), tz()))}</h4>${plans.filter(o => o.leave_at && dayOf(o.leave_at) === d).map(row).join('')}`).join('')}${wait.length ? `<h4 class="day">${s('later')}</h4>${wait.map(row).join('')}` : ''}</section>
    <section class="box"><h3>${s('past')}</h3>${past.length ? past.map(o => `<a class="li go" href="${link(o.id)}"><span class="grow"><b>${esc(o.place)}</b><span class="mut">${esc([o.left_at ? `${clock(o.left_at)} – ${o.ended_at ? short(o.ended_at) : ''}` : o.leave_at && clock(o.leave_at), V('people', { n: count(o) })].filter(Boolean).join(' · '))}</span></span>${badge(o)}</a>`).join('') : `<p class="mut">${s('noPast')}</p>`}</section>
    <p class="mut">${s('about')}</p>`;
}
function row(o) {
  const a = alertOf(o), text = why(o), when = o.state === 'out' ? V('until', { at: short(o.back_at) }) : o.leave_at ? `${hm(o.leave_at)} – ${dayOf(o.leave_at) === dayOf(o.back_at) ? hm(o.back_at) : clock(o.back_at)}` : '';
  const body = `<div class="row"><b class="grow">${esc(o.place)}</b>${badge(o)}</div><p>${esc([when, V('people', { n: count(o) }), o.other ? V('other') : o.people.map(p => p.name).join(', ')].filter(Boolean).join(' · '))}</p>${text ? `<p><strong>${esc(text)}</strong></p>` : ''}${a === 5 && o.help_note ? `<p class="pre"><strong>${esc(o.help_note)}</strong></p>` : ''}${o.contact && a > 1 ? `<p>${s('card.contact')}: <strong>${esc(o.contact)}</strong></p>` : ''}`;
  return o.other ? `<div class="o off">${body}</div>` : `<a class="o ${o.state === 'out' ? 'a' + a : 'off'}" href="${link(o.id)}" data-key="o${esc(o.id)}">${body}</a>`;
}
/* ---------- trumpi išėjimai ir klinika ---------- */
const PARTS = ['out', 'short', 'clinic'], KEEP = 'lemtis-isvyku-tvarka';
/* dalių tvarką kiekvienas susideda sau, ji prisimenama šiame įrenginyje; pirmos – ilgos išvykos, nes rizikingiausios */
function order() { let o = []; try { o = JSON.parse(localStorage.getItem(KEEP)) || []; } catch { /* sugadintas įrašas – įprasta tvarka */ } return PARTS.every(k => o.includes(k)) && o.length === 3 ? o : PARTS; }
function awayBadge(a) { const n = awayAlert(a); return n >= 3 ? tag(V('alerts')[3], 'now') : n === 2 ? tag(V('aw.call')) : n ? tag(V(a.kind === 'clinic' ? 'aw.shift' : 'aw.time'), 'soon') : tag(V(a.kind === 'clinic' ? 'aw.works' : 'aw.fine'), 'good'); }
function awayPart(kind) {
  const list = awayNow(kind).sort((a, b) => awayAlert(b) - awayAlert(a) || new Date(a.back_at) - new Date(b.back_at)), past = kind === 'short' ? D.away.list.filter(a => a.ended_at && a.kind === kind).reverse() : [];
  return `<section class="box"><div class="row"><h3 class="grow">${s('aw.' + kind + 'Title')}${list.length ? ` (${list.length})` : ''}</h3>${btn('awayFor', V('aw.mark'), '', kind, ` aria-label="${s('aw.mark')}: ${s('aw.' + kind + 'Title')}"`)}</div>${list.length ? list.map(a => { const n = awayAlert(a), late = mins(a.back_at);
    return `<div class="o a${n}"><div class="row"><b class="grow">${esc(a.name)}</b>${awayBadge(a)}</div><p>${esc([a.kind === 'short' && a.place, V(a.kind === 'short' ? 'aw.until' : 'aw.works2', { at: short(a.back_at) }), a.note].filter(Boolean).join(' · '))}</p>${late > 0 && a.kind === 'short' ? `<p><strong>${s('aw.late', { n: late })}${n === 2 ? ` ${s('aw.todo2')}` : n === 3 ? ` ${s('aw.todo3')}` : ''}</strong></p>` : ''}<div class="row">${btn('awayEnd', V(kind === 'short' ? 'aw.back1' : 'aw.end1'), n ? 'p' : '', a.id, ` aria-label="${s(kind === 'short' ? 'aw.back1' : 'aw.end1')}: ${esc(a.name)}"`)}${btn('awayLater', V('aw.longer'), '', a.id, ` aria-label="${s('aw.longer')}: ${esc(a.name)}"`)}</div></div>`; }).join('') : `<p class="mut">${s('aw.' + kind + 'None')}</p>`}
    ${past.length ? `<details><summary>${s('aw.past', { n: past.length })}</summary>${past.map(a => `<div class="li"><span class="grow"><b>${esc(a.name)}</b><span class="mut">${esc(`${a.place} · ${short(a.out_at)} – ${short(a.ended_at)}`)}</span></span></div>`).join('')}</details>` : ''}</section>`;
}
/* paties žmogaus mygtukai: išeinant pakanka dviejų paspaudimų */
function self(mine) {
  if (!D.me.crew || !D.people.some(p => p.id === D.me.crew) || mine.some(o => o.state === 'out')) return '';
  const a = awayNow().find(x => x.mine); if (!a) return `<section class="box"><div class="go2" style="margin:0">${btn('awayShort', V('aw.go'), 'g')}${btn('awayClinic', V('aw.goClinic'))}</div></section>`;
  const n = awayAlert(a), clinic = a.kind === 'clinic';
  return `<section class="box me a${n}"><div class="row"><p class="grow mut">${s(clinic ? 'aw.mineClinic' : 'aw.mine')}</p>${awayBadge(a)}</div><strong class="big">${esc(awayName(a))}</strong><p>${s(clinic ? 'aw.works2' : 'aw.until', { at: short(a.back_at) })}</p><div class="go2">${btn('awayEnd', V(clinic ? 'aw.end' : 'aw.back'), 'p wide', a.id)}${btn('awayLater', V('aw.longerMe'), '', a.id)}${clinic ? btn('awayShort', V('aw.go')) : ''}</div></section>`;
}
function duty() {
  const mine = D.duty.find(d => d.mine), busy = D.duty.some(d => d.since);
  return `<section class="box"><div class="row"><h3 class="grow">${s('duty')}</h3>${D.me.edit && !mine ? btn('dutyStart', V('start'), busy ? '' : 'p') : ''}${D.me.edit ? btn('dutyAsk', V('ask')) : ''}</div>${busy ? '' : `<p class="tip warn">${s('nobody')}</p>`}
    ${D.duty.map(d => `<div class="li"><span class="grow"><b>${esc(d.name)}</b><span class="mut">${d.since ? s('since', { at: short(d.since) }) : d.from ? s('takes', { name: d.from }) : s('waiting', { by: d.by })}</span></span>${d.mine && !d.since ? btn('dutyAccept', V('accept'), 'p', d.id) + btn('dutyEnd', V('decline'), '', d.id) : ''}${d.mine && d.since ? btn('dutyHand', V('hand')) : ''}${d.since && (d.mine || D.me.edit) ? btn('dutyEnd', V('end'), '', d.id, ` aria-label="${s('end')}: ${esc(d.name)}"`) : ''}</div>`).join('')}</section>`;
}
/* paties vykstančiojo skydelis: telefone tai pirmas dalykas, kurį jis mato */
function panel(o) {
  const a = alertOf(o), me = o.people.find(p => p.id === D.me.crew), open = o.people.filter(p => !p.kit_at);
  const head = `<div class="row"><p class="grow mut">${s('mine')}</p>${badge(o)}</div><a class="big go" href="${link(o.id)}"><strong>${esc(o.place)}</strong></a>`;
  let body = '';
  if (o.state === 'out') {
    body = `<p>${s('until', { at: short(o.back_at) })}</p>${o.help_at ? `<p class="tip warn">${s('helpOn', { at: hm(o.help_at) })}</p>` : ''}${o.recall_at ? `<p class="tip warn">${s('recallOn')} ${esc(o.recall_note)}</p>` : ''}
      ${o.reported_at ? `<p class="tip">${s('reported', { at: hm(o.reported_at) })}</p>` : `<p><b>${new Date(dueAt(o)) > now() ? s('next', { at: hm(dueAt(o)) }) : s('nextNow')}</b></p>`}
      <div class="go2">${o.recall_at && !o.recall_ok_at ? btn('recalled', V('recalled'), 'p wide', o.id) : o.reported_at ? '' : btn('ok', V('ok'), 'p wide', o.id)}${o.reported_at ? '' : btn('report', V('report'), 'g', o.id)}${btn('later', V('delay'), '', o.id)}${o.help_at ? '' : btn('help', V('help'), 'c', o.id)}</div>`;
  } else {
    body = `<p>${esc(`${clock(o.leave_at)}, ${V('until', { at: short(o.back_at) })}`)}</p>${o.state === 'asked' ? `<p class="tip">${s('waitPermit')}</p>` : ''}
      <div class="go2">${me && !me.kit_at ? btn('kit', V('kit'), 'p', o.id) : ''}${needCar(o) ? btn('car', V('car.go'), 'p', o.id) : ''}${o.state === 'allowed' && !open.length && !needCar(o) && (!badCar(o) || desk()) ? btn('left', V('leave'), 'p wide', o.id) : ''}</div>${o.state === 'allowed' && !open.length ? needCar(o) ? `<p class="mut" style="margin-top:10px">${s('car.leave')}</p>` : badCar(o) && !desk() ? `<p class="tip warn">${t('errors.car_fault')}</p>` : '' : ''}${o.state === 'allowed' && open.length ? `<p class="mut" style="margin-top:10px">${s('leaveKit')} (${esc(open.map(p => p.name).join(', '))})</p>` : ''}`;
  }
  return `<section class="box me a${a}">${head}${body}</section>`;
}
/* automobilio patikra ir vietos vertinimas (SOP ANNEX87, ANNEX74) */
const byCar = o => ['car', 'local'].includes(o.way), needCar = o => byCar(o) && D.rules.car_check && !o.car, carItems = o => Object.entries({ ...V('car.items'), ...(o.way === 'local' ? V('car.first') : {}) });
const worry = (k, v) => v === (['crowd', 'weather'].includes(k) ? 'yes' : 'no'), badCar = o => o.car?.bad.length > 0, badNames = (o, bad) => bad.map(k => V('car.items')[k] || V('car.first')[k]).join('; ');
const madeBy = x => `<p class="mut">${esc(x.by)}, ${esc(clock(x.at))}</p>`;
function checks(o) {
  const may = o.mine || desk(), mayCar = may && ['asked', 'allowed'].includes(o.state), maySite = may && ['plan', 'asked', 'allowed', 'out'].includes(o.state), c = o.car, p = o.site, bad = p ? Object.keys(V('site.items')).map(k => [k, p.answers[k]]).filter(([k, a]) => worry(k, a.v)) : [];
  const car = byCar(o) && (c || o.state !== 'plan') ? `<section class="box"><div class="row"><h3 class="grow">${s('car.title')}</h3>${c ? tag(V(c.bad.length ? 'car.bad' : 'car.good', { n: c.bad.length }), c.bad.length ? 'soon' : 'good') : tag(V('car.none'), needCar(o) && mayCar ? 'soon' : 'none')}${mayCar ? btn('car', V(c ? 'car.again' : 'car.go'), c ? '' : 'p', o.id) : ''}</div>${c?.bad.length ? `<p><b>${s('car.badList')}:</b> ${esc(badNames(o, c.bad))}.</p><p><b>${s('car.why')}:</b> <span class="pre">${esc(c.note)}</span></p>` : ''}${c ? madeBy(c) : ''}</section>` : '';
  const site = p || maySite ? `<section class="box"><div class="row"><h3 class="grow">${s('site.title')}</h3>${p ? tag(V(bad.length ? 'site.bad' : 'site.good', { n: bad.length }), bad.length ? 'soon' : 'good') : tag(V('site.none'), 'none')}${maySite ? btn('site', V(p ? 'site.again' : 'site.go'), '', o.id) : ''}</div>${bad.map(([k, a]) => `<p><b>${s('site.items.' + k)}: ${s('site.' + a.v).toLowerCase()}.</b> ${esc(a.note)}</p>`).join('')}${p?.note ? `<p class="pre">${esc(p.note)}</p>` : ''}${p ? madeBy(p) : ''}</section>` : '';
  return car + site;
}
const pair = (k, v) => v ? `<dt>${s('card.' + k)}</dt><dd>${esc(v)}</dd>` : '', spot = (name, lat, lng) => lat == null ? name : `${name} (${lat}, ${lng})`;
function card(o) {
  const a = alertOf(o), d = desk(), own = o.mine, live = ['plan', 'asked', 'allowed'].includes(o.state), mayEdit = D.me.full || o.made || o.leader_id === D.me.crew, open = o.people.some(p => !p.kit_at), onDuty = D.duty.some(x => x.since);
  const mayAllow = d && o.state === 'asked' && (D.me.boss || !own) && (D.me.boss || !o.why), head = `<div class="head row"><div class="grow"><h2>${esc(o.place)}</h2><p>${badge(o)}</p></div>${(live || o.state === 'refused') && mayEdit ? btn('edit', V('edit'), '', o.id) : ''}</div>`;
  /* svarbiausia viršuje: ką dabar reikia padaryti su šia išvyka */
  let act = '';
  if (o.state === 'asked') act = `<section class="box"><h3>${s('states.asked')}</h3>${o.why ? `<p class="tip warn">${s('needLead.' + o.why)}${D.lead ? ` (${esc(D.lead)})` : ''}</p>` : ''}${d ? `<div class="go2">${mayAllow ? btn('allow', V('permit'), 'p', o.id) : ''}${btn('refuse', V('refuse'), '', o.id)}</div>${!mayAllow && !o.why ? `<p class="mut">${t('errors.own_outing')}</p>` : ''}` : `<p>${s('waitPermit')}</p>`}</section>`;
  if (o.state === 'allowed' && d && !own) act = `<section class="box"><h3>${s('states.allowed')}</h3>${badCar(o) ? `<p class="tip warn">${s('car.badList')}: ${esc(badNames(o, o.car.bad))}. ${esc(o.car.note)}</p>` : ''}${open ? `<p>${s('leaveKit')}</p>` : needCar(o) ? `<p>${s('car.leave')}</p>` : !onDuty ? `<p class="tip warn">${s('leaveDuty')}</p>` : `<div class="go2">${btn('left', V('leaveDesk'), 'p', o.id)}</div>`}</section>`;
  if (o.state === 'out' && d && !own) act = `<section class="box me a${a}"><strong class="big">${esc(V('alerts')[a >= 2 ? (o.reported_at ? 'back' : a) : o.reported_at ? 'back' : o.recall_at ? 'recall' : a])}</strong>${why(o) ? `<p>${esc(why(o))}</p>` : ''}${o.help_at ? `<p class="tip warn">${s('ev.help')}, ${esc(hm(o.help_at))}${o.help_note ? `. ${esc(o.help_note)}` : ''}</p>` : ''}${V('todo')[a] && !o.reported_at ? `<p><b>${esc(V('todo')[a])}</b></p>` : ''}${o.recall_at ? `<p class="tip">${s(o.recall_ok_at ? 'recallOk' : 'recallWait')} ${s('reason')}: ${esc(o.recall_note)}</p>` : ''}
      <div class="go2">${o.help_at ? btn('helped', V('helped'), 'p', o.id) : btn('returned', V('returned'), o.reported_at ? 'p' : 'g', o.id)}${btn('call', V('call'), a >= 2 && !o.reported_at ? 'p' : '', o.id)}${btn('later', V('delayDesk'), '', o.id)}${o.recall_at ? '' : btn('cancel', V('cancel'), 'bad', o.id)}</div></section>`;
  const mayKit = p => ['asked', 'allowed'].includes(o.state) && (p.id === D.me.crew || d || o.leader_id === D.me.crew);
  return `${head}${own && ['asked', 'allowed', 'out'].includes(o.state) ? panel(o) : ''}${own && d && o.state === 'out' ? `<p class="tip" style="margin:0">${s('ownReturn')}</p>` : ''}${act}
    <section class="box"><p class="pre" style="font-size:19px">${esc(o.purpose)}</p><dl style="margin-top:14px">${pair('from', spot(o.origin, o.origin_lat, o.origin_lng))}${o.place_lat != null ? `<dt>${s('f.place')}</dt><dd>${esc(spot(o.place, o.place_lat, o.place_lng))}</dd>` : ''}${pair(o.left_at ? 'left' : 'leave', o.left_at ? clock(o.left_at) : o.leave_at ? clock(o.leave_at) : V('states.delayed'))}${pair('back', o.back_at && clock(o.back_at))}${pair('last', o.state === 'out' && clock(o.last_ok))}${pair('way', V('ways')[o.way])}${pair('vehicle', o.vehicle)}${pair('contact', o.contact)}${pair('made', `${o.made_name}, ${clock(o.made_at)}`)}${pair('ended', o.ended_at && clock(o.ended_at))}</dl>
      ${o.permit_at ? `<p class="tip">${s(o.state === 'refused' ? 'refusedBy' : 'permitBy', { by: o.permit_name, at: clock(o.permit_at) })}${o.permit_note ? `. ${esc(o.permit_note)}` : ''}</p>` : ''}${live && (d || o.made || o.leader_id === D.me.crew) ? `<p style="margin-top:16px">${btn('cancel', V('cancel'), 'bad', o.id)}</p>` : ''}</section>
    <section class="box"><h3>${s('f.who')}</h3>${o.kit.length ? `<p class="mut">${s('kitNote')}</p>` : ''}${o.people.map(p => `<div class="li"><span class="grow"><b>${esc(p.name)}</b><span class="mut">${esc([post(p.post), p.id === o.leader_id && V('card.leader'), p.kit_at && p.kit_by !== p.name && V('kitBy', { by: p.kit_by })].filter(Boolean).join(' · '))}</span>${p.missing.length ? `<span>${s('kitNo', { list: p.missing.join(', ') })}. ${s('reason')}: ${esc(p.reason)}</span>` : ''}</span>${o.state === 'plan' ? '' : p.kit_at ? tag(p.missing.length ? V('kitNo', { list: p.missing.length }) : V('kitYes'), p.missing.length ? 'soon' : 'good') : tag(V('kitWait'), 'soon')}${mayKit(p) ? btn('kit', V(p.id === D.me.crew ? 'kitGo' : 'kitFor'), '', o.id + '|' + p.id, ` aria-label="${s('kitGo')}: ${esc(p.name)}"`) : ''}</div>`).join('')}</section>
    ${checks(o)}
    <section class="box"><h3>${s('history')}</h3><ol class="ev">${(events || []).map(e => `<li><span class="mut">${esc(clock(e.at))}</span><span><b>${esc(e.by)}</b> ${esc(evText(e))}${e.d.note && e.what !== 'kit' ? `${e.what === 'car' ? '.' : ':'} ${esc(e.d.note)}` : ''}</span></li>`).join('')}</ol></section>`;
}
const evText = ({ what, d }) => what === 'kit' ? V(d.missing.length ? 'ev.kitNo' : 'ev.kit', { who: d.who, list: `${d.missing.join(', ')}. ${d.note}` }) : what === 'call' ? V(d.answered ? 'ev.callYes' : 'ev.callNo') : what === 'car' && d.bad.length ? V('ev.carBad', { list: badNames(null, d.bad) }) : what === 'site' ? V('ev.site', { n: Object.entries(d.answers).filter(([k, a]) => worry(k, a.v)).length }) : V('ev.' + what, { at: d.at && short(d.at), to: d.to && short(d.to) });

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; if (D) draw(); });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p', more = '') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button>${more}<button class="b ${cls}" value="main">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:not([type=hidden]),select,textarea,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const f = e.target, all = f.querySelectorAll('.ft button'), err = $('derr'); all.forEach(b => { b.disabled = true; }); err.hidden = true;
    let r; try { r = await go(new FormData(f), e.submitter?.value); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    all.forEach(b => { b.disabled = false; }); if (r) { err.textContent = r; err.hidden = false; err.scrollIntoView({ block: 'nearest' }); } else dlg.close();
  };
}
const find = id => D.outings.find(o => o.id === id);
const act = async (id, what, p = {}, say = T('saved')) => { await api.outing.act(id, what, p); await load(); toast(say); };
/* be dialogo: nepavykus klaida lieka matoma, o mygtukas vėl veikia */
const direct = async (b, run) => { b.disabled = true; try { await run(); } catch (e) { console.warn(e); toast(errT(e)); if (e.code) await load().catch(() => {}); } if (b.isConnected) b.disabled = false; };
const field = (name, label, value, extra = '', note = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const pick = (name, label, all, value) => `<label>${esc(label)}<select class="f" name="${name}">${all.map(([v, x]) => `<option value="${esc(v)}"${v === value ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
const area = (name, label, value = '', max = 500, note = '') => `<label>${esc(label)}<textarea class="f" name="${name}" maxlength="${max}">${esc(value)}</textarea>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const withNote = (o, what, title, body, label, button, cls, must) => form(title, `${body}${area('note', label)}`, button, d => must && !d.get('note').trim() ? T('errors.need_reason') : act(o.id, what, { note: d.get('note'), version: o.version }), cls);
const when = (name, label, x, note) => field(name, label, x ? L.toField(x, tz()) : '', 'type="datetime-local"', note), coords = v => { const x = String(v || '').trim(); if (!x) return [null, null]; const m = /^(-?\d{1,2}(?:\.\d+)?)\s*[,;\s]\s*(-?\d{1,3}(?:\.\d+)?)$/.exec(x); return m && Math.abs(m[1]) <= 90 && Math.abs(m[2]) <= 180 ? [+(+m[1]).toFixed(5), +(+m[2]).toFixed(5)] : null; };

function editOuting(id) {
  const o = id && find(id), round = x => new Date(Math.ceil(x / 6e5) * 6e5), people = [...D.people]; for (const p of o?.people || []) if (!people.some(x => x.id === p.id)) people.push(p);
  if (!people.length) return form(V('add'), `<p>${s('f.nobody')}</p>`, T('go'), () => {});
  const on = new Set(o ? o.people.map(p => p.id) : D.me.crew ? [D.me.crew] : []), xy = (a, b) => a == null ? '' : `${a}, ${b}`, leave = o ? o.leave_at : round(now() + 18e5), back = o ? o.back_at : round(now() + 90e5);
  /* kitos to žmogaus išvykos, kad sutapimas būtų matomas prieš registruojant */
  const meets = p => p.out && p.out !== id ? V('f.busy') : D.outings.filter(x => x.id !== id && x.people && x.leave_at && ['plan', 'asked', 'allowed'].includes(x.state) && x.people.some(y => y.id === p.id)).map(x => V('f.meet', { at: `${short(x.leave_at)} – ${hm(x.back_at)}` })).join(', ');
  const places = [...new Set(D.outings.map(x => x.place))];
  form(o ? o.place : V('add'), `${o ? `<p class="mut">${s('editNote')}</p>` : ''}${field('place', V('f.place'), o?.place, 'maxlength="120" list="places"')}<datalist id="places">${places.map(x => `<option value="${esc(x)}">`).join('')}</datalist>${area('purpose', V('f.purpose'), o?.purpose)}
    <div class="two">${when('leave', V('f.leave'), leave)}${when('back', V('f.back'), back)}</div><p class="mut" style="margin:0">${s('f.backNote')}</p><label class="tick"><input type="checkbox" name="later"${o && !o.leave_at ? ' checked' : ''}><span>${s('f.noTime')}</span></label>
    <fieldset class="pick"><legend><b>${s('f.who')}</b></legend>${people.map(p => { const m = meets(p); return `<label><input type="checkbox" name="who" value="${esc(p.id)}"${on.has(p.id) ? ' checked' : ''}><span>${esc(p.name)}</span><span class="mut">${esc([post(p.post), m].filter(Boolean).join(' · '))}</span></label>`; }).join('')}</fieldset>${pick('leader', V('f.leader'), [], '')}
    <div class="two">${pick('way', V('f.way'), Object.entries(V('ways')), o?.way || 'car')}${field('vehicle', V('f.vehicle'), o?.vehicle, 'maxlength="120"', V('f.plateNote'))}</div>${field('contact', V('f.contact'), o?.contact, 'maxlength="120"', V('f.contactHint'))}
    ${field('origin', V('f.origin'), o ? o.origin : V('f.base'), 'maxlength="120"')}<div class="two">${field('from', `${V('f.origin')}: ${V('f.coords').toLowerCase()}`, xy(o?.origin_lat, o?.origin_lng), 'inputmode="text"')}${field('to', `${V('f.place')}: ${V('f.coords').toLowerCase()}`, xy(o?.place_lat, o?.place_lng), 'inputmode="text"', V('f.coordsHint'))}</div>${navigator.geolocation ? `<button type="button" class="b" data-do="here">${s('f.here')}</button>` : ''}<p class="mut" style="margin:0">${s('planNote')}</p>`,
  V('askGo'), async (d, button) => {
    const ask = button !== 'plan', later = !!d.get('later'), who = d.getAll('who'), a = coords(d.get('from')), b = coords(d.get('to'));
    if (!d.get('place').trim() || !d.get('purpose').trim() || !d.get('origin').trim()) return T('errors.outing_fields'); if (!who.length) return T('errors.outing_people'); if (!a || !b) return T('errors.bad_coords');
    if ((ask && later) || (!later && (!d.get('leave') || !d.get('back')))) return T('errors.outing_times');
    const at = k => later ? null : L.fromField(d.get(k), tz());
    const saved = await api.outing.save(route().id, id || null, o?.version ?? null, { place: d.get('place'), purpose: d.get('purpose'), origin: d.get('origin'), origin_lat: a[0], origin_lng: a[1], place_lat: b[0], place_lng: b[1], way: d.get('way'), vehicle: d.get('vehicle'), contact: d.get('contact'), leader: d.get('leader'), people: who, leave_at: at('leave'), back_at: at('back') }, ask);
    toast(T('saved')); if (route().one === saved) await load(); else location.hash = link(saved);
  }, 'p', `<button class="b" value="plan">${s('planGo')}</button>`);
  const f = $('dform'), lead = () => { const v = f.leader.value || o?.leader_id || D.me.crew, list = [...f.querySelectorAll('[name=who]:checked')].map(x => people.find(p => p.id === x.value)); f.leader.innerHTML = list.map(p => `<option value="${esc(p.id)}"${p.id === v ? ' selected' : ''}>${esc(p.name)}</option>`).join(''); };
  const times = () => { f.leave.disabled = f.back.disabled = f.later.checked; };
  f.addEventListener('change', e => { if (e.target.name === 'who') lead(); if (e.target.name === 'later') times(); }); lead(); times();
}
function kit(key) {
  const [id, who] = key.split('|'), o = find(id), p = o.people.find(x => x.id === (who || D.me.crew));
  form(V('kit'), `<p><b>${esc(p.name)}</b></p>${o.kit.length ? `<p>${s('kitTick')}</p><fieldset class="pick">${o.kit.map((k, i) => `<label><input type="checkbox" name="has" value="${i}"${p.kit_at && !p.missing.includes(k) ? ' checked' : ''}><span>${esc(k)}</span></label>`).join('')}</fieldset>${area('note', V('kitReason'), p.reason, 300)}` : `<p>${s('kitEmpty')}</p>`}`, V('kitGo'), d => {
    const has = d.getAll('has').map(Number), missing = o.kit.filter((_, i) => !has.includes(i)), note = (d.get('note') || '').trim(); if (missing.length && !note) return `${V('kitNo', { list: missing.join(', ') })}. ${T('errors.need_reason')}`;
    return act(id, 'kit', { crew: p.id, missing, note: missing.length ? note : '' });
  });
}
function carCheck(id) {
  const o = find(id), ticks = list => list.map(([k, x]) => `<label><input type="checkbox" name="good" value="${k}"><span>${esc(x)}</span></label>`).join('');
  form(V('car.title'), `<p>${o.vehicle ? `<b>${esc(o.vehicle)}</b>. ` : ''}${s('car.tick')}</p><fieldset class="pick">${ticks(Object.entries(V('car.items')))}</fieldset>${o.way === 'local' ? `<fieldset class="pick"><legend><b>${s('car.firstTitle')}</b></legend>${ticks(Object.entries(V('car.first')))}</fieldset>` : ''}${area('note', V('car.reason'), '', 500)}`, V('car.save'), d => {
    const good = d.getAll('good'), bad = carItems(o).map(([k]) => k).filter(k => !good.includes(k)), note = d.get('note').trim(); if (bad.length && !note) return `${bad.length > 3 ? V('car.left', { n: bad.length }) : `${V('car.badList')}: ${badNames(o, bad)}`}. ${T('errors.need_reason')}`;
    return act(id, 'car', { way: o.way, vehicle: o.vehicle, bad, note });
  });
}
function siteCheck(id) {
  const o = find(id), old = o.site?.answers || {};
  form(V('site.title'), `<p><b>${esc(o.place)}</b></p>${Object.entries(V('site.items')).map(([k, x]) => `<fieldset class="set" data-item="${k}"><legend><b>${esc(x)}</b></legend>${opts(k, [['yes', V('site.yes')], ['no', V('site.no')]], old[k]?.v)}<div${old[k] && worry(k, old[k].v) ? '' : ' hidden'} style="margin-top:8px">${field('note_' + k, V('site.note'), old[k]?.note, 'maxlength="300"')}</div></fieldset>`).join('')}${area('note', V('noteOpt'), o.site?.note)}`, V('site.save'), d => {
    const answers = {}; for (const k of Object.keys(V('site.items'))) { const v = d.get(k); if (!v) return T('errors.site_open'); answers[k] = { v, note: worry(k, v) ? d.get('note_' + k) : '' }; }
    return act(id, 'site', { place: o.place, answers, note: d.get('note') });
  });
  $('dform').addEventListener('change', e => { const f = e.target.closest('[data-item]'); if (f && e.target.type === 'radio') f.lastElementChild.hidden = !worry(f.dataset.item, e.target.value); });
}
function left(b) {
  const o = find(b.dataset.id), own = o.mine;
  form(V('leave') + '?', `<p>${s('permitText', { place: o.place, n: o.people.length, at: short(o.back_at) })}</p><p>${s('leaveText', { n: D.rules.check_min })}</p>${own ? '' : when('at', V('leaveAt'), now())}`, V(own ? 'leave' : 'leaveDesk'), d => {
    const at = d.get('at') && L.fromField(d.get('at'), tz()); return act(o.id, 'left', at ? { at: new Date(Math.min(+new Date(at), now() - 1000)).toISOString() } : {});
  });
}
function rules() {
  const r = D.rules, n = k => field(k, V('r.' + k), r[k], 'type="number" inputmode="numeric" min="1" max="720"');
  form(V('rules'), `<p class="mut">${s('rulesNote')}</p>${['check_min', 'contact_min', 'boss_min', 'crit_min'].map(n).join('')}<label class="tick"><input type="checkbox" name="new_place"${r.new_place ? ' checked' : ''}><span>${s('r.new_place')}</span></label><label class="tick"><input type="checkbox" name="car_check"${r.car_check ? ' checked' : ''}><span>${s('r.car_check')}</span></label>${area('kit', V('r.kit'), r.kit.join('\n'), 5000, V('r.kitNote'))}`, T('save'), d => {
    const p = { new_place: !!d.get('new_place'), car_check: !!d.get('car_check'), kit: d.get('kit').split('\n').map(x => x.trim()).filter(Boolean) }; for (const k of ['check_min', 'contact_min', 'boss_min', 'crit_min']) p[k] = Math.round(+d.get(k));
    if (!(p.check_min >= 5 && p.check_min <= 240 && p.contact_min >= 1 && p.contact_min < p.boss_min && p.boss_min < p.crit_min && p.crit_min <= 720)) return T('errors.bad_rules');
    form(V('saveSure'), `<p>${s('saveText')}</p>`, T('save'), async () => { await api.outing.rules(route().id, r.version, p); await load(); toast(T('saved')); }); return true;
  });
}
const opts = (name, all, value) => `<div class="opts">${all.map(([v, x]) => `<label><input type="radio" name="${name}" value="${esc(v)}"${String(v) === String(value) ? ' checked' : ''}><span>${esc(x)}</span></label>`).join('')}</div>`;
const span = m => m < 60 ? V('aw.min', { n: m }) : m === 90 ? V('aw.h15') : V('aw.h', { n: m / 60 }), HOW = { short: [15, 30, 45, 60, 90, 120], clinic: [240, 360, 480, 720] };
const spans = (kind, value, me) => `<fieldset class="set"><legend><b>${s((kind === 'short' ? 'aw.when' : 'aw.whenClinic') + (me ? 'Me' : ''))}</b></legend>${opts('mins', HOW[kind].map(m => [m, `${span(m)} (${hm(now() + m * 6e4)})`]), value)}</fieldset>`;
/* other – žymima už kitą žmogų */
function goAway(kind, other) {
  const free = D.people.filter(p => !p.out), r = D.away.rules, isShort = kind === 'short';
  if (other && !free.length) return form(V('aw.mark'), `<p>${s('f.nobody')}</p>`, T('go'), () => {});
  form(V(other ? 'aw.' + kind + 'Title' : isShort ? 'aw.go' : 'aw.goClinic'), `${other ? pick('crew', V('aw.who'), [['', V('aw.pick')], ...free.map(p => [p.id, p.name])], '') : ''}
    ${isShort ? `<fieldset class="set"><legend><b>${s('aw.where')}</b></legend>${opts('place', [...r.places.map(x => ['=' + x, x]), ['', V('aw.other')]], null)}</fieldset><div id="other" hidden>${field('other', V('aw.otherName'), '', 'maxlength="120"')}</div>` : ''}${spans(kind, isShort ? 30 : 480, !other)}${field('note', V('noteOpt'), '', 'maxlength="300"')}${isShort ? `<p class="mut" style="margin:0">${s('aw.near')}</p>` : ''}`, V(isShort ? 'aw.goGo' : 'aw.clinicGo'), async d => {
    if (other && !d.get('crew')) return V('aw.needWho'); const p = d.get('place'), place = p ? p.slice(1) : (d.get('other') || '').trim(); if (isShort && !place) return T('errors.away_place');
    await api.outing.awayStart(route().id, other ? d.get('crew') : null, kind, place, d.get('note'), +d.get('mins')); await load(); toast(T('saved'));
  });
  if (isShort) $('dform').addEventListener('change', e => { if (e.target.name === 'place') { $('other').hidden = e.target.value !== ''; if (!e.target.value) $('dform').other.focus(); } });
}
function awayRules() {
  const r = D.away.rules, n = k => field(k, V('aw.r.' + k), r[k], 'type="number" inputmode="numeric" min="1" max="480"');
  form(V('aw.rules'), `<p class="mut">${s('rulesNote')}</p>${area('places', V('aw.r.places'), r.places.join('\n'), 2500, V('aw.r.placesNote'))}${n('contact_min')}${n('boss_min')}`, T('save'), async d => {
    const p = { places: d.get('places').split('\n').map(x => x.trim()).filter(Boolean), contact_min: Math.round(+d.get('contact_min')), boss_min: Math.round(+d.get('boss_min')) };
    if (!p.places.length || p.places.length > 20) return T('errors.away_places'); if (!(p.contact_min >= 1 && p.contact_min < p.boss_min && p.boss_min <= 480)) return T('errors.away_rules');
    form(V('saveSure'), `<p>${s('aw.saveText')}</p>`, T('save'), async () => { await api.outing.awayRules(route().id, r.version, p); await load(); toast(T('saved')); }); return true;
  });
}
function arrange() {
  form(V('aw.order'), `<p class="mut">${s('aw.orderNote')}</p><ol class="ord">${order().map(k => `<li data-part="${k}"><b class="grow">${s(k === 'out' ? 'now' : `aw.${k}Title`)}</b><button type="button" class="b" data-do="up" aria-label="${s('aw.up')}: ${s(k === 'out' ? 'now' : `aw.${k}Title`)}">${s('aw.up')}</button></li>`).join('')}</ol>`, T('save'), () => {
    try { localStorage.setItem(KEEP, JSON.stringify([...$('dform').querySelectorAll('[data-part]')].map(x => x.dataset.part))); } catch { return T('errors.other'); }
  });
}
function settings() {
  dlg.innerHTML = `<div class="in"><h2>${s('settings')}</h2><div class="go2">${D.me.edit ? btn('rules', V('rules')) + btn('awayRules', V('aw.rules')) : ''}${btn('arrange', V('aw.order'))}</div><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button></div></div>`; dlg.showModal();
}
function toWhom(what) {
  const list = D.can_duty || [];
  if (!list.length) return form(V(what), `<p>${s('noOne')}</p>`, T('go'), () => {});
  form(V(what), `<p class="mut">${s(what === 'hand' ? 'handNote' : 'askNote')}</p>${pick('user', V('who'), list.map(u => [u.id, u.name]), '')}`, V(what), d => dutyAct(what, d.get('user')));
}
const dutyAct = async (what, user = null, id = null) => { await api.outing.duty(route().id, what, user, id); await load(); toast(T('saved')); };

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const of = b => find(b.dataset.id);
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), settings, rules, awayRules, arrange, add: () => editOuting(), edit: b => editOuting(b.dataset.id), kit: b => kit(b.dataset.id), car: b => carCheck(b.dataset.id), site: b => siteCheck(b.dataset.id), left,
  allow: b => { const o = of(b); withNote(o, 'allow', V('permitSure'), `<p>${s('permitText', { place: o.place, n: o.people.length, at: short(o.back_at) })}</p>${o.why ? `<p class="tip warn">${s('needLead.' + o.why)}</p>` : ''}`, V('noteOpt'), V('permit')); },
  refuse: b => withNote(of(b), 'refuse', V('refuse') + '?', '', V('reason'), V('refuse'), 'c', true),
  cancel: b => { const o = of(b); withNote(o, 'cancel', V('cancel') + '?', `<p>${s(o.state === 'out' ? 'recallText' : 'cancelText')}</p>`, V('reason'), V('cancel'), 'c', true); },
  help: b => withNote(of(b), 'help', V('helpTitle'), `<p>${s('helpText')}</p>`, V('helpNote'), V('help'), 'c'),
  helped: b => withNote(of(b), 'helped', V('helped') + '?', '', V('helpedNote'), V('helped'), 'p', true),
  ok: b => direct(b, () => act(b.dataset.id, 'ok', {}, V('okDone', { at: hm(now() + D.rules.check_min * 6e4) }))),
  recalled: b => direct(b, () => act(b.dataset.id, 'recalled')),
  report: b => { const o = of(b); form(V('report') + '?', `<p>${s('reportText')}</p>`, V('report'), () => act(o.id, 'report')); },
  returned: b => { const o = of(b); form(V('returned'), `<p>${s('returnedText', { n: o.people.length })}</p><ul style="margin:0">${o.people.map(p => `<li>${esc(p.name)}</li>`).join('')}</ul>`, V('returnedGo'), () => act(o.id, 'returned')); },
  call: b => { const o = of(b); form(V('call'), `${o.contact ? `<p>${s('card.contact')}: <b>${esc(o.contact)}</b></p>` : ''}${area('note', V('callNote'))}`, V('called'), (d, x) => act(o.id, 'call', { answered: x !== 'no', note: d.get('note') }), 'p', `<button class="b" value="no">${s('notCalled')}</button>`); },
  later: b => { const o = of(b); form(V('delayTitle'), `${when('back', V('f.back'), Math.max(+new Date(o.back_at), now()) + 18e5)}${area('note', V('noteOpt'))}`, T('save'), d => d.get('back') ? act(o.id, 'later', { back_at: L.fromField(d.get('back'), tz()), note: d.get('note') }) : T('errors.outing_times')); },
  awayShort: () => goAway('short'), awayClinic: () => goAway('clinic'), awayFor: b => goAway(b.dataset.id, true),
  awayEnd: b => direct(b, async () => { await api.outing.awayAct(+b.dataset.id); await load(); toast(T('saved')); }),
  awayLater: b => { const a = awayNow().find(x => x.id === +b.dataset.id); form(a.mine ? awayName(a) : `${a.name}: ${awayName(a)}`, spans(a.kind, a.kind === 'short' ? 30 : 240, a.mine), T('save'), async d => { await api.outing.awayAct(a.id, +d.get('mins')); await load(); toast(T('saved')); }); },
  up: b => { const li = b.closest('li'); li.previousElementSibling?.before(li); b.focus(); },
  dutyStart: b => direct(b, () => dutyAct('start')), dutyAsk: () => toWhom('ask'), dutyHand: () => toWhom('hand'), dutyAccept: b => direct(b, () => dutyAct('accept', null, +b.dataset.id)),
  dutyEnd: b => { const d = D.duty.find(x => x.id === +b.dataset.id); d.since ? form(V('endSure'), `<p>${esc(d.name)}</p>`, V('end'), () => dutyAct('end', null, d.id), 'c') : direct(b, () => dutyAct('end', null, d.id)); },
  here: b => { b.disabled = true; navigator.geolocation.getCurrentPosition(p => { b.disabled = false; const f = $('dform')?.from; if (f) f.value = `${p.coords.latitude.toFixed(5)}, ${p.coords.longitude.toFixed(5)}`; }, () => { b.disabled = false; const e = $('derr'); if (e) { e.textContent = V('f.hereFail'); e.hidden = false; } }, { timeout: 15e3, enableHighAccuracy: true }); },
  menu: b => { const box = b.nextElementSibling, open = box.hidden; closeMenus(); box.hidden = !open; b.setAttribute('aria-expanded', open); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (!b) { if (!e.target.closest('.menu')) closeMenus(); return; } if (b.dataset.do !== 'menu') closeMenus(); DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; if (D) { events = null; draw(); scrollTo(0, 0); } load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet); document.addEventListener('visibilitychange', quiet);
setInterval(quiet, POLL);
start();
})();
