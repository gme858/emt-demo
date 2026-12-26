/* Misijos: sąrašas, misijos langas su etapais, žurnalas.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'mis';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), m = (key, v) => t('mis.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
/* laikas šiame modulyje rodomas Lietuvos laiku, kad ir kur būtų žiūrintis žmogus */
const L = window.LAIKAS, when = x => L.show(x, L.HOME);
const stageName = s => T('mis.stages')[s]?.[0] || s;

let access = null, team = null, stages = [], list = [], log = [], poll = null, brief = null, outs = null, jobs = null, events = null, plans = null, logOf = '', ready = null, closing = null;
const isAdmin = () => team.levels[M] === 3, open1 = () => list.find(x => x.id === location.hash.slice(1).split('/')[0]);
/* misijos rotacijų langas: #<misija>/rotacijos */
const onRots = () => location.hash.endsWith('/rotacijos');
/* parengtis yra visos komandos, todėl jos nemato žmogus, kuriam atverta tik viena misija */
const onArchive = () => location.hash === '#archyvas';
const seesReady = () => team.levels[M] >= 1, onReady = () => location.hash === '#parengtis' && seesReady();

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

/* ---------- paleidimas ---------- */
async function start() {
  try {
    /* prisijungiama, slaptažodis ir telefono kodas tvarkomi pradžios lange */
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !APLIKACIJOS(team).some(a => a.id === M)) return location.replace('app');
    if (window.TEKSTAI[team.lang]) window.TKalba = document.documentElement.lang = team.lang;
    stages = await api.missions.stages(); await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() {
  const [all, closings] = await Promise.all([api.missions.list(team.id), api.missions.closings(team.id)]);
  /* uždaryta misija tik skaitoma, todėl keitimo mygtukų nerodoma */
  list = all.map(x => closings[x.id] ? { ...x, level: Math.min(x.level, 1), closing: closings[x.id] } : x);
  const x = open1(), here = location.hash;
  const [rows, answers, state, short, end, away, todo, reg, sites] = await Promise.all([x ? api.missions.log(x.id) : [], x ? api.ready.poll(x.id) : null, onReady() ? api.ready.load(team.id) : null, x ? api.missions.brief(x.id) : null, x && (x.stage === 'po' || x.closing) ? api.missions.closing(x.id) : null, x ? api.outing.brief(x.id).catch(e => { console.warn(e); return null; }) : null, x ? api.job.brief(x.id).catch(e => { console.warn(e); return null; }) : null, x ? api.event.brief(x.id).catch(e => { console.warn(e); return null; }) : null, x && !window.EMT_CONFIG?.base ? api.plan.brief(x.id).catch(e => { console.warn(e); return null; }) : null]);
  if (location.hash !== here) return;
  log = rows; poll = answers; brief = short; closing = end; outs = away; jobs = todo; events = reg; plans = sites; logOf = x?.id || ''; ready = state; draw();
}
/* grįžus į langą parodomi kitų žmonių pakeitimai; atidarytas dialogas netrikdomas */
const quiet = () => { if (team && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- langai ---------- */
function shell(body) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === M)).join('')}</nav></div></div>
    <h1>${m('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const at = x => stages.indexOf(x.stage), state = (x, i) => i < at(x) ? 'was' : i === at(x) ? 'now' : '';
const stageOf = x => m('stageOf', { n: at(x) + 1, all: stages.length, name: stageName(x.stage) });

const tabs = () => `<nav class="tabs">${[['#', T('mis.title'), !onReady() && !onArchive()], ...(seesReady() ? [['#parengtis', T('mis.ready.title'), onReady()]] : []), ['#archyvas', T('mis.close.archive'), onArchive()]].map(([h, n, on]) => `<a href="${h}"${on ? ' aria-current="page"' : ''}>${esc(n)}</a>`).join('')}</nav>`;
function draw() {
  /* perpiešus grąžinamas klaviatūros žymeklis į tą pačią vietą */
  const focus = document.activeElement?.dataset?.key, x = open1();
  if (x && onRots()) drawRots(x); else if (x) drawMission(x); else if (onReady()) drawReady(); else if (onArchive()) drawArchive(); else drawList();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
const missionRow = x => `<a class="m" href="#${esc(x.id)}"><span>${x.kind === 'pratybos' ? `<span class="tag">${m('drill')}</span> ` : ''}${x.closing ? `<span class="tag">${E('tag')}</span> ` : ''}<b>${esc(x.name)}</b><span class="mut">${esc([x.country, x.place, x.notified_on].filter(Boolean).join(' · '))}</span></span>
      <span>${stageOf(x)}<span class="bar" aria-hidden="true">${stages.map((_, i) => `<i class="${state(x, i)}"></i>`).join('')}</span></span></a>`;
function drawArchive() {
  const old = list.filter(x => x.closing?.archived);
  shell(`${tabs()}<div class="head"><h2>${E('archive')}</h2><p class="mut">${E(old.length ? 'archiveNote' : 'archiveNone')}</p></div>${old.length ? `<div class="ms">${old.map(missionRow).join('')}</div>` : ''}`);
}
function drawList() {
  const now = list.filter(x => !x.closing?.archived);
  shell(`${tabs()}<div class="row head"><h2 class="grow">${m('all')}</h2>${isAdmin() ? `<button class="b p" data-do="create">${m('create')}</button>` : ''}</div>
    ${location.hash.length > 1 ? `<p class="tip warn">${m('gone')}</p>` : ''}
    ${now.length ? `<div class="ms">${now.map(missionRow).join('')}</div>`
      : `<p class="box">${isAdmin() ? m('noneAdmin') : `${m('none')} ${m('noneSee')}`}</p>`}`);
}
function drawMission(x) {
  const edit = x.level >= 2, row = (name, value, none) => `<dt>${esc(name)}</dt><dd${value ? '' : ' class="mut"'}>${esc(value || none)}</dd>`;
  shell(`<a class="back" href="#">← ${m('all')}</a>
    ${x.kind === 'pratybos' ? `<p class="drill"><b>${m('drill')}.</b> ${m('drillNote')}</p>` : ''}${closeBox(x)}
    <div class="row head"><h2 class="grow">${esc(x.name)}</h2>${edit ? `<button class="b" data-do="edit">${t('edit')}</button>` : ''}</div>
    ${logOf === x.id ? clockBox(x) : ''}
    <section class="box"><ol class="st">${stages.map((s, i) => `<li class="${state(x, i)}"${s === x.stage ? ' aria-current="step"' : ''}><span>${i + 1}</span>${esc(stageName(s))}</li>`).join('')}</ol>
      <div class="row cur"><div class="grow"><span class="mut">${m('now')}</span><h3>${esc(stageName(x.stage))}</h3><p>${esc(T('mis.stages')[x.stage]?.[1])}</p>${deadline(x)}<p class="mut">${m('building')}</p></div>${edit ? `<button class="b p" data-do="stage">${m('changeStage')}</button>` : ''}</div></section>
    ${parts(x)}
    <section class="box"><div class="row"><h3 class="grow">${m('about')}</h3>${logOf === x.id && brief.can_set && !x.closing ? `<button class="b" data-do="lead">${m(brief.lead ? 'setLead' : 'addLead')}</button>` : ''}</div><dl>${logOf === x.id ? row(T('mis.lead'), brief.lead, T('mis.noLead')) : ''}${row(T('mis.country'), x.country)}${row(T('mis.place'), x.place, T('mis.noPlace'))}${logOf === x.id ? row(T('mis.tz'), L.label(poll.time.tz)) : ''}${row(T('mis.notified'), x.notified_on)}${row(T('mis.situation'), x.situation, T('mis.noSituation'))}</dl></section>
    <section class="box"><h3>${m('log')}</h3><p class="mut" style="margin:-6px 0 10px">${m('logNote')}</p>${logOf === x.id ? log.map(r => `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(r.by_name)}</b> ${esc(logText(r))}</span></div>`).join('') : `<p class="mut">${t('loading')}</p>`}</section>`);
}
/* ---------- uždarymas ir archyvas ---------- */
const E = (key, v) => m('close.' + key, v);
function closeBox(x) {
  if (logOf !== x.id || !closing) return '';
  const c = closing;
  if (c.closed_at) return `<section class="box shut"><div class="row"><div class="grow"><h3>${E(c.archived ? 'archived' : 'closed')}</h3><p>${E('by', { name: c.by, at: when(c.closed_at) })} ${E(c.archived ? 'kept' : 'until', { archive: c.archive_on })}</p>${c.note ? `<p class="mut">${esc(c.note)}</p>` : ''}</div>${c.can ? `<button class="b" data-do="reopen">${E('reopen')}</button>` : ''}</div></section>`;
  return `<section class="box shut"><div class="row"><div class="grow"><h3>${E('title')}</h3><p>${E('how', { date: c.ended_on, archive: c.archive_on })}</p>${c.can ? c.at_base ? `<p class="tip warn">${E('atBase')}</p>` : '' : `<p class="mut">${E('later')}</p>`}</div>${c.can && !c.at_base ? `<button class="b p" data-do="shut">${E('go')}</button>` : ''}</div></section>`;
}
/* pirmiausia parodoma, kas nebaigta, tada perklausiama */
function shutMission(x) {
  const left = Object.entries(closing.open).filter(([, n]) => n);
  form(T('mis.close.go'), `${left.length ? `<div class="tip warn"><b>${E('open')}</b><ul>${left.map(([k, n]) => `<li>${E('opens.' + k, { n })}</li>`).join('')}</ul>${E('openNote')}</div>` : `<p class="tip">${E('none')}</p>`}<label>${E('note')}<textarea class="f" name="note" maxlength="1000" rows="3"></textarea></label>`, T('mis.close.next'), async data => {
    const note = data.get('note');
    form(T('mis.close.sure'), `<p>${E('sureText', { name: x.name })}</p>`, T('mis.close.yes'), async () => { await api.missions.close(x.id, x.version, note); toast(T('mis.close.done')); await load(); });
    return true;
  });
}
function reopenMission(x) {
  form(T('mis.close.reopen'), `<p>${E('reopenText')}</p><label>${E('reason')}<textarea class="f" name="reason" maxlength="1000" rows="3"></textarea></label>`, T('mis.close.reopenYes'), async data => {
    if (!data.get('reason').trim()) return T('mis.close.needReason');
    await api.missions.reopen(x.id, data.get('reason')); toast(T('mis.close.reopened')); await load();
  });
}
/* misijos dalys pagal grupes; misijos serveryje dokumentų, inventoriaus ir vykimo nėra */
const PARTS = { administravimas: ['rotacijos', 'dokumentai'], veikla: ['planai', 'uzduotys', 'isvykos', 'registras', 'blaivumas'], klinika: ['klinika', 'skundai'], logistika: ['inventorius', 'vykimas'] };
function parts(x) {
  const id = esc(x.id), href = { rotacijos: `#${id}/rotacijos`, inventorius: `inventorius.html#m/${id}`, skundai: `registras.html#${id}/skundai`, blaivumas: `registras.html#${id}/blaivumas` }, can = k => window.EMT_CONFIG?.base && ['dokumentai', 'inventorius', 'vykimas', 'planai', 'skundai', 'blaivumas'].includes(k) ? false : ['isvykos', 'uzduotys', 'registras', 'planai', 'skundai'].includes(k) ? true : k === 'blaivumas' ? logOf === x.id && !!events?.check : k === 'inventorius' ? APLIKACIJOS(team).some(a => a.id === 'inv' && a.href) : !ISJUNGTA(team, { klinika: 'kli', vykimas: 'vyk', dokumentai: 'dok' }[k]);
  return `<div class="groups">${Object.entries(PARTS).filter(([, list]) => list.some(can)).map(([g, list]) => `<section class="box"><h3>${esc(T('mis.partGroups')[g])}</h3><div class="plist">${list.filter(can).map(k => { const [name, about] = T('mis.partList')[k];
    return `<a class="part" href="${href[k] || `${k}.html#${id}`}"><b>${esc(name)}</b><span class="mut">${esc(about)}</span>${k === 'rotacijos' && logOf === x.id ? brief.rotations.map(r => `<span class="rline"><b>${p('rot', { n: r.no })}</b> ${esc(rotState(r))}${r.asks ? ` <span class="tag soon">${m('rots.asks', { n: r.asks })}</span>` : ''}</span>`).join('') : ''}${k === 'planai' && logOf === x.id && plans?.n ? `<span class="rline">${m('plansNow', { n: plans.n })}${plans.unseen ? ` <span class="tag soon">${m('plansUnseen', { n: plans.unseen })}</span>` : ''}</span>` : ''}${k === 'isvykos' && logOf === x.id && outs ? outLine() : ''}${k === 'blaivumas' ? `<span class="rline">${events.sober ? m('soberToday', events.sober) : `<span class="tag soon">${m('soberNone')}</span>`}</span>` : ''}${k === 'skundai' && logOf === x.id && events?.complaints ? `<span class="rline"><span class="tag">${m('complaintsNow', { n: events.complaints })}</span></span>` : ''}${k === 'uzduotys' && logOf === x.id && jobs ? `<span class="rline">${m('jobsNow', { n: jobs.open })}${jobs.late ? ` <span class="tag">${m('outLate', { n: jobs.late })}</span>` : ''}</span>` : ''}${k === 'registras' && logOf === x.id && events && (events.today != null || events.open) ? `<span class="rline">${events.today != null ? m('eventsNow', { n: events.today }) : ''}${events.open ? ` <span class="tag">${m('incidentsNow', { n: events.open })}</span>` : ''}</span>` : ''}</a>`; }).join('')}</div></section>`).join('')}</div>`;
}
const outLine = () => `<span class="rline">${m('outNow', { n: outs.out })}${outs.help ? ` <span class="tag">${m('outHelp', { n: outs.help })}</span>` : ''}${outs.late ? ` <span class="tag">${m('outLate', { n: outs.late })}</span>` : ''}${outs.asked ? ` <span class="tag soon">${m('outAsked', { n: outs.asked })}</span>` : ''}</span>`;
/* ---------- rotacijos ---------- */
const rotState = r => r.gone ? T('mis.rots.gone', { date: L.show(r.gone, L.HOME).slice(0, 10), n: r.have }) : r.status === 'draft' ? T('mis.rots.' + (r.have ? 'forming' : 'empty'), { n: r.have, all: brief.need }) : T('mis.rots.' + r.status, { n: r.have });
function drawRots(x) {
  shell(`<a class="back" href="#${esc(x.id)}">← ${m('rots.back', { name: x.name })}</a>
    ${x.kind === 'pratybos' ? `<p class="drill"><b>${m('drill')}.</b> ${m('drillNote')}</p>` : ''}
    <div class="head"><h2>${m('rots.title')}</h2><p class="mut">${esc([x.name, x.country].join(' · '))}</p></div>
    ${logOf !== x.id ? `<p class="mut">${t('loading')}</p>` : `${!brief.lead && brief.rotations.some(r => r.gone) ? `<p class="tip warn">${m('rots.noLead')}</p>` : ''}
    <div class="ms">${brief.rotations.map(r => `<a class="m" href="sudarymas.html#${esc(x.id)}/${r.no}"><span><b>${p('rot', { n: r.no })}</b><span class="mut">${esc(rotDates(poll.rotations.find(q => q.no === r.no)))}</span></span><span>${esc(rotState(r))}${r.asks ? `<br><span class="tag soon">${m('rots.asks', { n: r.asks })}</span>` : ''}</span></a>`).join('')}</div>
    ${pollBox(x)}${compBox(x)}`}`);
}
const rotDates = r => r?.from || r?.to ? `${r.from || '…'} – ${r.to || '…'}` : T('mis.poll.noDates');
/* vadovo keitimas perklausiamas */
function editLead(x) {
  const was = brief.lead_id || '';
  form(T('mis.lead'), `<p class="mut">${m('leadNote')}</p><label>${m('lead')}<select class="f" name="lead"><option value="">${m('leadNone')}</option>${brief.people.map(u => `<option value="${esc(u.id)}"${u.id === was ? ' selected' : ''}>${esc(u.name)}</option>`).join('')}</select></label>`, T('save'), async data => {
    const to = data.get('lead'); if (to === was) return;
    const go = async () => { await api.missions.lead(x.id, was, to); toast(T('saved')); await load(); };
    if (!was) return go();
    form(T('mis.leadSure'), `<p>${m('leadSureText', { from: brief.lead || T('mis.noLead'), to: brief.people.find(u => u.id === to)?.name || T('mis.noLead') })}</p>`, T('mis.leadYes'), go);
    return true;
  });
}
/* ---------- laikrodžiai ---------- */
const K = (key, v) => m('clocks.' + key, v), clockName = tz => T('mis.clocks.names')[tz] || L.label(tz).replace(/ \(UTC.*/, '');
/* kiek vietos laikas skiriasi nuo Lietuvos */
const gap = tz => { const d = L.offset(tz) - L.offset(L.HOME); return tz === L.HOME ? '' : d ? T('mis.clocks.gap', { n: L.sign(d) }) : T('mis.clocks.same'); };
function clockBox(x) {
  const { tz, clocks } = poll.time, now = Date.now();
  const card = (z, here) => `<div class="clock${here ? ' here' : ''}"><span>${esc(here ? T('mis.clocks.here', { name: clockName(z) }) : clockName(z))}</span><strong data-tz="${esc(z)}">${L.time(now, z)}</strong><span class="mut"><span data-day="${esc(z)}">${esc(L.day(now, z))}</span>${gap(z) ? `<br>${esc(gap(z))}` : ''}</span></div>`;
  return `<section class="box"><div class="row"><h3 class="grow">${K('title')}</h3>${x.level >= 2 ? `<button class="b" data-do="clocks" aria-label="${t('edit')}: ${K('title')}">${t('edit')}</button>` : ''}</div><div class="clocks">${card(tz, true)}${clocks.filter(z => z !== tz).map(z => card(z)).join('')}</div></section>`;
}
setInterval(() => { const now = Date.now(); for (const e of document.querySelectorAll('[data-tz]')) e.textContent = L.time(now, e.dataset.tz); for (const e of document.querySelectorAll('[data-day]')) e.textContent = L.day(now, e.dataset.day); }, 5000);
const zoneOptions = v => `<option value="">${m('pickZone')}</option>${L.zones().map(z => `<option value="${esc(z.tz)}"${z.tz === v ? ' selected' : ''}>${esc(z.label)}</option>`).join('')}${v && !L.zones().some(z => z.tz === v) ? `<option value="${esc(v)}" selected>${esc(v)}</option>` : ''}`;
const clockRow = z => `<div class="row"><select class="f grow" name="clock" aria-label="${K('one')}">${zoneOptions(z)}</select><button type="button" class="b" data-do="unclock">${K('remove')}</button></div>`;
function editClocks(x) {
  const { tz, clocks } = poll.time;
  form(T('mis.clocks.title'), `<p class="mut">${K('note', { name: clockName(tz) })}</p><div id="clist" class="clist">${clocks.map(clockRow).join('')}</div><button type="button" class="b" data-do="addClock">${K('add')}</button>`, T('save'), async data => {
    const next = [...new Set(data.getAll('clock').filter(Boolean))]; if (next.length > 6) return T('mis.clocks.many');
    await api.missions.time(x.id, poll.time, tz, next); toast(T('saved')); await load();
  });
}
/* pagal įrašytą šalį laiko juosta parenkama pati, jei ji šalyje viena */
function linkZone(x) {
  const f = $('dform').elements; let own = !!x;
  f.tz.addEventListener('change', () => { own = !!f.tz.value; });
  const sync = () => { const z = L.ofCountry(f.country.value); if (!own) f.tz.value = z.length === 1 ? z[0].tz : ''; $('tznote').textContent = T(z.length > 1 ? 'mis.tzMany' : 'mis.tzNote'); };
  f.country.addEventListener('input', sync); sync();
}
/* terminas rodomas, kol pagalba dar nepradėta teikti */
function deadline(x) {
  if (logOf !== x.id || !poll.deadline || at(x) >= stages.indexOf('veikla')) return '';
  const h = Math.floor((new Date(poll.deadline) - Date.now()) / 36e5);
  return `<p class="tip${h < 24 ? ' warn' : ''}">${m('deadline', { date: when(poll.deadline) })} ${poll.time.tz === L.HOME ? '' : m('deadlineHere', { date: L.show(poll.deadline, poll.time.tz) })} <b>${h < 0 ? m('late') : m('left', { n: h })}</b></p>`;
}

/* ---------- komandos sudėtis ---------- */
const C = (key, v) => m('comp.' + key, v), sum = list => list.reduce((s, n) => s + n, 0);
const compTotal = c => sum(Object.values(c.roles)) + sum(c.extra.map(e => e.n));
const GROUPS = ['valdymo', 'klinikine', 'logistikos'];
/* roles: pareigos iš eilės, groups: kuriai grupei jos priklauso */
function compList(c, roles, groups) {
  if (!compTotal(c)) return `<p class="mut">${C('none')}</p>`;
  const block = (g, rows) => rows.length ? `<div class="cg"><h4>${esc(T('mis.groups')[g])}: ${sum(rows.map(r => r[1]))}</h4>${rows.map(([name, n]) => `<div><span>${esc(name)}</span><b>${n}</b></div>`).join('')}</div>` : '';
  return `<div class="comp">${GROUPS.map(g => block(g, roles.filter(r => groups[r] === g && c.roles[r]).map(r => [roleName(r), c.roles[r]]))).join('')}${block('kita', c.extra.map(e => [e.name, e.n]))}</div>`;
}
function compBox(x) {
  const c = poll.comp, least = poll.least || {}, size = g => g === 'total' ? compTotal(c) : sum(poll.roles.filter(r => poll.groups[r] === g).map(r => c.roles[r] || 0));
  const low = Object.keys(least).filter(g => size(g) < least[g]).map(g => T('mis.comp.lowOne', { name: g === 'total' ? T('mis.comp.all') : T('mis.groups')[g].toLowerCase(), n: size(g), min: least[g] }));
  return `<section class="box"><div class="row"><h3 class="grow">${C('title')}</h3>${x.level >= 2 ? `<button class="b" data-do="comp" aria-label="${t('edit')}: ${C('title')}">${t('edit')}</button>` : ''}</div><p class="mut">${C('note')}</p>
    <p class="sum">${C('total', { n: compTotal(c) })}</p>${low.length ? `<p class="tip warn">${C('low', { list: low.join('; ') })}</p>` : ''}${compList(c, poll.roles, poll.groups)}</section>`;
}
const extraRow = e => `<div class="ex"><label class="grow">${C('name')}<input class="f" name="xname" maxlength="60" autocomplete="off" value="${esc(e?.name)}"></label><label>${C('n')}<input class="f" name="xn" type="number" inputmode="numeric" min="0" max="999" value="${e?.n ?? 1}"></label></div>`;
function editComp(title, c, roles, groups, save) {
  form(title, `<p class="sum" id="ctotal" role="status">${C('total', { n: compTotal(c) })}</p>
    ${GROUPS.map(g => `<fieldset class="doc nums"><legend>${esc(T('mis.groups')[g])}</legend>${roles.filter(r => groups[r] === g).map(r => `<label><span>${esc(roleName(r))}</span><input class="f" name="r_${r}" type="number" inputmode="numeric" min="0" max="999" value="${c.roles[r] || 0}"></label>`).join('')}</fieldset>`).join('')}
    <fieldset class="doc"><legend>${esc(T('mis.groups').kita)}</legend><div id="cextra">${c.extra.map(extraRow).join('')}</div><button type="button" class="b" data-do="extra">${C('add')}</button></fieldset>`, T('save'), async data => {
    const next = readComp(data); if (!next) return T('errors.bad_comp');
    await save(c, next); toast(T('saved')); await load();
  });
  $('dform').oninput = () => { const now = readComp(new FormData($('dform'))); if (now) $('ctotal').textContent = T('mis.comp.total', { n: compTotal(now) }); };
}
/* tuščias laukas reiškia 0; netinkamas skaičius – null */
function readComp(data) {
  const num = v => /^\d{0,3}$/.test(v.trim()) ? +v : NaN, names = data.getAll('xname'), ns = data.getAll('xn').map(num);
  const roles = Object.fromEntries([...data].filter(([k]) => k.startsWith('r_')).map(([k, v]) => [k.slice(2), num(v)])), extra = names.map((name, i) => ({ name: name.trim(), n: ns[i] })).filter(e => e.name || e.n);
  if ([...Object.values(roles), ...ns].some(Number.isNaN) || [...$('dform').querySelectorAll('[type=number]')].some(i => i.validity.badInput)) return null;
  return extra.some(e => e.n && !e.name) ? null : { roles, extra };
}
const compDiff = ({ from, to }) => [...new Set([...Object.keys(from.roles), ...Object.keys(to.roles)])].map(r => [roleName(r), from.roles[r] || 0, to.roles[r] || 0])
  .concat([...new Set([...from.extra, ...to.extra].map(e => e.name))].map(n => [n, ...[from, to].map(c => sum(c.extra.filter(e => e.name === n).map(e => e.n)))]))
  .filter(([, a, b]) => a !== b).map(([n, a, b]) => `${n} ${a} → ${b}`).join(', ');

/* ---------- kas gali vykti kurioje rotacijoje ---------- */
const p = (key, v) => m('poll.' + key, v), roleName = r => T('mis.roles')[r] || r;
function pollBox(x) {
  const edit = x.level >= 2, crew = poll.crew, last = poll.callouts?.[0];
  return `<section class="box"><div class="row"><h3 class="grow">${p('title')}</h3>${edit && poll.rotations.length < 9 ? `<button class="b" data-do="rotation">${p('add')}</button>` : ''}${edit && poll.demo && crew.length ? `<button class="b p" data-do="send">${p('send')}</button>` : ''}</div><p class="mut">${p('note')}</p>
    ${last ? `<p class="tip">${p('last', { date: when(last.at), by: last.by, ways: ways(last.channels), n: last.people })} ${p('sendDemo')}</p>` : ''}
    ${rotCards(poll.rotations, poll.roles, poll.total, edit, poll.comp)}
    ${!crew ? `<p class="mut">${p('hidden')}</p>` : !crew.length ? `<p>${p('empty')}</p>` : crew.map(c => `<div class="li who"><span class="grow"><b>${esc(c.name)}</b> <span class="mut">${esc(roleName(c.role))}</span>${c.ok ? '' : ` <span class="tag">${p('noDocs')}</span>`}</span>
      ${poll.rotations.map(r => { const g = c.answers[r.no], a = g?.answer || ''; return `<label class="mut">${p('rot', { n: r.no })}<select class="f a-${a}" data-do="answer" data-id="${esc(c.id)}" data-no="${r.no}" data-key="a${esc(c.id)}${r.no}"><option value="">${p('wait')}</option>${Object.entries(T('mis.poll.answers')).map(([k, name]) => `<option value="${k}"${k === a ? ' selected' : ''}>${esc(name)}</option>`).join('')}</select>${g ? `<span>${esc(T('mis.poll.short')[g.channel])}</span>` : ''}</label>`; }).join('')}</div>`).join('')}</section>`;
}
const ways = list => list.map(c => T('mis.poll.short')[c]).join(', ');
function rotCards(rotations, roles, total, edit, comp) {
  return `<div class="rots">${rotations.map(r => { const a = r.answers, n = k => a[k] || 0;
      return `<div class="rot"><div class="row"><b class="grow">${p('rot', { n: r.no })}</b>${edit ? `<button class="b t" data-do="rotation" data-no="${r.no}" aria-label="${p('rot', { n: r.no })}: ${p('dates')}">${p('dates')}</button>` : ''}</div><span class="mut">${r.from || r.to ? esc(`${r.from || '…'} – ${r.to || '…'}`) : p('noDates')}</span>
        <strong>${p('can', { n: n('gali') })}</strong>${needs(r.roles, roles, comp)}<span class="mut">${p('rest', { no: n('negali'), maybe: n('nezino'), wait: total - n('gali') - n('negali') - n('nezino') })}</span></div>`; }).join('')}</div>`;
}
/* kiek kurioms pareigoms gali vykti ir kiek reikia */
function needs(can, roles, comp) {
  const need = k => comp.roles[k] || 0, line = k => `<li${can[k] < need(k) ? ' class="lack"' : ''}>${need(k) ? p('canOf', { name: roleName(k), n: can[k], all: need(k) }) : p('canExtra', { name: roleName(k), n: can[k] })}</li>`;
  const lack = roles.filter(k => can[k] < need(k)), rest = roles.filter(k => can[k] >= need(k) && can[k]), some = roles.some(need);
  return `${lack.length ? `<span class="lt">${p('lack')}</span><ul>${lack.map(line).join('')}</ul>` : some ? `<span>${p('full')}</span>` : ''}${rest.length ? `<ul>${rest.map(line).join('')}</ul>` : ''}`;
}
function editRotation(x, no) {
  const r = poll.rotations.find(r => r.no === no), f = (name, label, v) => `<label>${p(label)}<input class="f" type="date" name="${name}" value="${esc(v)}"></label>`;
  form(r ? T('mis.poll.rot', { n: no }) : T('mis.poll.add'), f('from', 'from', r?.from) + f('to', 'to', r?.to), T('save'), async data => { await api.ready.rotation(x.id, r ? no : null, data.get('from'), data.get('to')); toast(T('saved')); await load(); });
}

function sendPoll(x) {
  const rots = poll.rotations.map(r => T('mis.poll.rot', { n: r.no }) + (r.from || r.to ? ` (${r.from || '…'} – ${r.to || '…'})` : '')).join(', ');
  const text = T('mis.poll.text', { drill: x.kind === 'pratybos' ? T('mis.drill') + '. ' : '', name: x.name, country: x.country, rots });
  form(T('mis.poll.send'), `<p class="tip warn">${p('sendDemo')}</p><fieldset class="pick"><legend>${p('ways')}</legend>${Object.entries(T('mis.poll.channels')).map(([k, name]) => `<label><input type="checkbox" name="ch" value="${k}" ${k === 'whatsapp' ? '' : 'checked'}>${esc(name)}</label>`).join('')}</fieldset>
    <label>${p('message')}<textarea class="f" name="message" maxlength="600" rows="5">${esc(text)}</textarea></label>`, T('mis.poll.sendGo'), async data => {
    const ch = data.getAll('ch'), message = data.get('message').trim(); if (!ch.length || !message) return T('mis.poll.pickWay');
    await api.ready.demoCallout(x.id, ch, message); toast(T('mis.poll.sent')); await load();
  });
}

/* ---------- parengtis ---------- */
const R = (key, v) => m('ready.' + key, v), must = c => c.docs.filter(d => d.travel), badDoc = d => !['gerai', 'baigiasi'].includes(d.state);
function drawReady() {
  if (!ready) return shell(`${tabs()}<p class="mut">${t('loading')}</p>`);
  const all = ready.roles.reduce((s, r) => s + r.all, 0), good = ready.roles.reduce((s, r) => s + r.ok, 0), edit = team.levels[M] >= 2;
  const card = (name, n, of) => `<div class="rot${n < of || !of ? ' lack' : ''}"><span>${esc(name)}</span><strong>${R('of', { n, all: of })}</strong><span>${!of ? R('none') : n < of ? R('need', { n: of - n }) : R('allOk')}</span></div>`;
  const areas = ['iranga', 'atsargos'].map(a => [a, ready.stock.filter(s => s.area === a)]);
  const order = c => c.active ? c.ok ? must(c).some(d => d.state === 'baigiasi') ? 1 : 2 : 0 : 3, crew = ready.crew && [...ready.crew].sort((a, b) => order(a) - order(b));
  shell(`${tabs()}<div class="head"><h2>${R('title')}</h2><p class="mut">${R('about')}</p></div>
    <div class="rots">${card(T('mis.ready.people'), good, all)}${areas.map(([a, s]) => card(T('mis.ready.' + a), s.filter(x => x.ok).length, s.length)).join('')}</div>
    <section class="box"><h3>${p('now')}</h3><p class="mut">${p(ready.polls.length ? 'nowNote' : 'nowNone')}</p>${ready.polls.map(x => `<div class="pollnow"><h4>${x.kind === 'pratybos' ? `<span class="tag">${m('drill')}</span> ` : ''}<a href="#${esc(x.id)}">${esc(x.name)}</a></h4>${rotCards(x.rotations, ready.roles.map(r => r.id), ready.total, false, x.comp)}</div>`).join('')}</section>
    <section class="box"><h3>${R('byRole')}</h3><dl>${ready.roles.map(r => `<dt>${esc(roleName(r.id))}</dt><dd>${R('of', { n: r.ok, all: r.all })}</dd>`).join('')}</dl></section>
    <section class="box"><div class="row"><h3 class="grow">${C('team')}</h3>${isAdmin() ? `<button class="b" data-do="teamComp" aria-label="${t('edit')}: ${C('team')}">${t('edit')}</button>` : ''}</div><p class="mut">${C('teamNote')}</p><p class="sum">${C('total', { n: compTotal(ready.comp) })}</p>${compList(ready.comp, ready.roles.map(r => r.id), readyGroups())}</section>
    ${areas.map(([a, s]) => `<section class="box"><div class="row"><h3 class="grow">${R(a)}</h3>${edit ? `<button class="b" data-do="stock" data-area="${a}">${R('add')}</button>` : ''}</div><p class="mut">${R('stockNote')}</p>${s.map(x => `<div class="li"><label class="tick grow"><input type="checkbox" data-do="tick" data-id="${esc(x.id)}" data-key="s${esc(x.id)}" ${x.ok ? 'checked' : ''} ${edit ? '' : 'disabled'}><span><b>${esc(x.name)}</b><span class="mut">${esc([x.note, T('mis.ready.by', { by: x.by, date: when(x.at) })].filter(Boolean).join('. '))}</span></span></label>${edit ? `<button class="b t" data-do="stock" data-id="${esc(x.id)}" aria-label="${t('edit')}: ${esc(x.name)}">${t('edit')}</button>` : ''}</div>`).join('')}</section>`).join('')}
    <section class="box"><div class="row"><h3 class="grow">${R('docs')}</h3>${crew ? `<a class="b go" href="personalas.html">${R('openCrew')}</a>` : ''}</div><p class="mut">${crew ? R('docsNote') : R('docsHidden')}</p>
      ${(crew || []).map(c => `<div class="li"><span class="grow"><b>${esc(c.name)}</b> <span class="mut">${esc(roleName(c.role))}${c.active ? '' : ', ' + R('offTag')}</span></span><span class="docs">${c.active ? must(c).map(d => `<span class="tag ${badDoc(d) ? '' : d.state === 'baigiasi' ? 'soon' : 'good'}">${esc(d.name || T('mis.ready.kinds')[d.kind] || d.kind)}: ${R('states.' + d.state, { date: d.until })}</span>`).join(' ') : ''}</span><a class="b t go" href="personalas.html#${esc(c.id)}" aria-label="${R('openCard')}: ${esc(c.name)}">${R('openCard')}</a></div>`).join('')}</section>`);
}
const readyGroups = () => Object.fromEntries(ready.roles.map(r => [r.id, r.grp]));
function editStock(s, area) {
  form(T('mis.ready.' + (s?.area || area)), `<label>${R('item')}<input class="f" name="name" maxlength="160" autocomplete="off" value="${esc(s?.name)}"></label><label>${R('note')}<input class="f" name="note" maxlength="300" autocomplete="off" value="${esc(s?.note)}"></label>${s ? `<button type="button" class="b t bad" data-do="unstock" data-id="${esc(s.id)}">${R('remove')}</button>` : ''}`, T('save'), async data => {
    if (!data.get('name').trim()) return T('errors.bad_stock');
    await api.ready.stock(team.id, { id: s?.id, area: s?.area || area, ok: s?.ok || false, name: data.get('name'), note: data.get('note') }); toast(T('saved')); await load();
  });
}
const stockOf = id => ready.stock.find(s => s.id === id);
const removeStock = s => form(T('mis.ready.removeSure', { name: s.name }), '', T('mis.ready.remove'), async () => { await api.ready.stockDelete(team.id, s.id); await load(); });
/* pakeitimas sąraše įrašomas iškart; nepavykus parodoma, kas iš tikrųjų įrašyta */
async function change(run) { try { await run(); toast(T('saved')); } catch (e) { console.warn(e); toast(errT(e)); } await load().catch(e => toast(errT(e))); }

function logText({ action, detail: d }) {
  if (d.closing) return T('mis.close.logs.' + d.closing.what) + (d.closing.note ? `: ${d.closing.note}` : '');
  if (d.team) return T('mis.teamLogs.' + d.team.what, { ...d.team, doc: d.team.doc || T('empty') });
  if (d.trip) return T('mis.tripLogs.' + d.trip.what, d.trip);
  if (d.outing) return T('mis.outingLogs.' + d.outing.what, d.outing);
  if (d.job) return T('mis.jobLogs.' + d.job.what, d.job);
  if (d.event) return T('mis.eventLogs.' + d.event.what);
  if (d.plan) return T(`mis.planLogs.${d.plan.kind}.${d.plan.what}`);
  if (d.away) return T('mis.awayLog');
  if (d.duty) return T('mis.dutyLogs.' + d.duty.what, d.duty);
  if (action === 'callout') return T('mis.logs.callout', { what: ways(d.channels), n: d.people });
  if (action === 'rotation') return T('mis.logs.' + (d.new ? 'rotationNew' : 'rotation'), { n: d.no, from: d.from || '…', to: d.to || '…' });
  return T('mis.logs.' + action, { from: stageName(d.from), to: stageName(d.to), what: action === 'edited' ? Object.keys(d).map(k => {
    if (k === 'comp') return `${T('mis.fields.comp')} (${compDiff(d.comp)})`;
    if (k === 'tz') return `${T('mis.fields.tz')} „${L.label(d.tz.from)}“ → „${L.label(d.tz.to)}“`;
    if (k === 'clocks') return `${T('mis.fields.clocks')} (${d.clocks.to.map(clockName).join(', ') || T('empty')})`;
    if (k === 'requested_at') return `${T('mis.fields.requested_at')} „${d[k].from ? when(d[k].from) : T('empty')}“ → „${d[k].to ? when(d[k].to) : T('empty')}“`;
    const change = k === 'situation' ? '' : ` „${d[k].from || T('empty')}“ → „${d[k].to || T('empty')}“`; return T('mis.fields')[k] + change;
  }).join(', ') : '' });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.classList.remove('wide'); });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0;
  $('dform').querySelector('input:checked,input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const today = () => local(Date.now()).slice(0, 10), local = v => v ? L.toField(v, L.HOME) : '';
/* naujos misijos aplankai: visa struktūra su varnelėmis ir teisėmis; nepažymėti lieka tik komandos struktūroje */
const levelPick = (value, top) => `<select class="f" data-do="flevel" aria-label="${m('folders.level')}">${[...(top ? [] : [['', T('mis.folders.like')]]), ...T('mis.folders.levels').map((x, i) => [i, x])].map(([v, x]) => `<option value="${v}"${String(v) === String(value ?? '') ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select>`;
const folderRow = (f, depth) => `<li${f.k ? ` data-k="${esc(f.k)}" data-n="${esc(f.n)}"` : ''}><div class="fr"><label class="tick"><input type="checkbox" data-do="fold"${f.off ? '' : ' checked'}>${f.n ? `<span>${esc(f.n)}</span>` : `<input class="f" data-new maxlength="120" autocomplete="off" aria-label="${m('folders.name')}" placeholder="${m('folders.name')}">`}</label>${levelPick(f.b ?? (depth === 1 ? 2 : null), depth === 1)}${depth < 4 ? `<button type="button" class="b" data-do="subfold" aria-label="${m('folders.addIn', { name: f.n || '' })}">+</button>` : '<span></span>'}</div><ul>${(f.s || []).map(x => folderRow(x, depth + 1)).join('')}</ul></li>`;
const depthOf = li => { let n = 0; for (let e = li; e; e = e.parentElement.closest('#ftree li')) n++; return n; };
function readFolders(ul) {
  return [...ul.children].map(li => {
    const row = li.firstElementChild, name = row.querySelector('[data-new]'), level = row.querySelector('select').value, off = !row.querySelector('[type=checkbox]').checked;
    return { k: li.dataset.k, n: name ? name.value.trim() : li.dataset.n, b: level === '' ? null : +level, off: off || undefined, s: readFolders(li.lastElementChild) };
  }).filter(f => f.n || !f.off);
}
/* aplankas be aukštesniojo neegzistuoja, todėl varnelės derinamos į abi puses */
function tickFolder(box) {
  const li = box.closest('li'); for (const b of li.querySelectorAll('[data-do=fold]')) b.checked = box.checked;
  if (box.checked) for (let e = li.parentElement.closest('#ftree li'); e; e = e.parentElement.closest('#ftree li')) e.querySelector('[data-do=fold]').checked = true;
  countFolders();
}
function countFolders() { $('fcount').textContent = T('mis.folders.count', { n: $('ftree').querySelectorAll('[data-do=fold]:checked').length }); }
function addFolder(b) {
  const li = b.closest('#ftree li'), ul = li ? li.lastElementChild : $('ftree'); ul.insertAdjacentHTML('beforeend', folderRow({}, li ? depthOf(li) + 1 : 1));
  const box = ul.lastElementChild.querySelector('[data-do=fold]'); tickFolder(box); ul.lastElementChild.querySelector('[data-new]').focus();
}
function step(n) { $('step1').hidden = n === 2; $('step2').hidden = n === 1; $('dsend').textContent = T(n === 1 ? 'mis.folders.next' : 'create'); $('dsend').disabled = false; $('derr').hidden = true; dlg.classList.toggle('wide', n === 2); dlg.scrollTop = 0; if (n === 2) countFolders(); }

function editMission(x, tree) {
  const asked = x ? local(poll.requested) : '', was = poll?.time;
  const f = (name, label, type, more = '') => `<label>${esc(label)}<input class="f" name="${name}" type="${type}" ${more} value="${esc(x ? x[name] : name === 'notified_on' ? today() : '')}"></label>`;
  form(x ? T('edit') : T('mis.create'), `<div id="step1" class="step">${x ? '' : `<fieldset class="pick"><legend>${m('kind')} <span class="mut">${m('kindNote')}</span></legend>${Object.entries(T('mis.kinds')).map(([k, name], i) => `<label><input type="radio" name="kind" value="${k}" ${i ? '' : 'checked'}>${esc(name)}</label>`).join('')}</fieldset>`}
    ${f('name', T('mis.name'), 'text', 'maxlength="120" autocomplete="off"')}${f('country', T('mis.country'), 'text', 'maxlength="100" autocomplete="off"')}${f('place', T('mis.place'), 'text', 'maxlength="200" autocomplete="off"')}
    <label>${m('tz')}<select class="f" name="tz">${zoneOptions(poll && x ? poll.time.tz : '')}</select><span class="mut" id="tznote"></span></label>${f('notified_on', T('mis.notified'), 'date')}
    <label>${m('requested')}<input class="f" name="requested" type="datetime-local" value="${esc(asked)}"><span class="mut">${m('requestedNote')}</span></label>
    <label>${m('situation')}<textarea class="f" name="situation" maxlength="4000" rows="4">${esc(x?.situation)}</textarea></label></div>
    ${tree ? `<div id="step2" class="step" hidden><div><h3>${m('folders.title')}</h3><p class="mut">${m('folders.note')}</p></div><div class="row"><b class="grow" id="fcount"></b><button type="button" class="b" data-do="addfold">${m('folders.add')}</button><button type="button" class="b" data-do="step1">${m('folders.back')}</button></div>
      <ul id="ftree">${tree.map(f => folderRow(f, 1)).join('')}</ul><p class="tip" style="margin:0">${m('folders.levelNote')}</p><label class="tick"><input type="checkbox" name="remember"><span>${m('folders.remember')}<span class="mut">${m('folders.rememberNote')}</span></span></label></div>` : ''}`, x ? T('save') : T(tree ? 'mis.folders.next' : 'create'), async data => {
    const v = Object.fromEntries(data);
    if (!v.name.trim() || !v.country.trim() || !v.notified_on) return T('errors.bad_mission');
    if (!v.tz) return T('errors.bad_zone');
    if (tree && $('step2').hidden) { step(2); return true; }
    const folders = tree && readFolders($('ftree')); if (folders && [...$('ftree').querySelectorAll('[data-new]')].some(e => !e.value.trim() && e.parentElement.firstElementChild.checked)) return T('mis.folders.needName');
    const ask = id => v.requested === asked ? null : api.missions.request(id, v.requested ? L.fromField(v.requested, L.HOME) : null);
    if (x) { await api.missions.edit(x.id, x.version, v); await api.missions.time(x.id, was, v.tz, was.clocks); await ask(x.id); }
    else { const id = tree ? await api.missions.createWith(team.id, v, folders, !!v.remember) : await api.missions.create(team.id, v); await ask(id); history.pushState(null, '', '#' + id); scrollTo(0, 0); }
    toast(T('saved')); await load();
  });
  linkZone(x);
}
/* jei struktūros gauti nepavyksta, misiją vis tiek galima sukurti, aplankus tada sukuria duomenų bazė */
async function newMission() { const tree = ISJUNGTA(team, 'dok') ? null : await api.folders.template(team.id).catch(e => { console.warn(e); return null; }); editMission(null, tree); }
/* pirmiausia pasirenkamas etapas, tada perklausiama */
function changeStage(x) {
  const now = at(x);
  form(T('mis.pickStage'), `<fieldset class="pick">${stages.map((s, i) => i === now ? '' : `<label><input type="radio" name="to" value="${s}" ${i === Math.min(now + 1, stages.length - 1) || (now === stages.length - 1 && i === now - 1) ? 'checked' : ''}>${i + 1}. ${esc(stageName(s))}${i === now + 1 ? `<span class="mut">${m('next')}</span>` : ''}</label>`).join('')}</fieldset>`, T('mis.next2'), async data => {
    const to = data.get('to'), i = stages.indexOf(to), skipped = stages.slice(now + 1, i).map(stageName);
    form(T('mis.sure'), `<p>${m('sureText', { name: x.name, from: stageName(x.stage), to: stageName(to) })}</p>${i < now ? `<p class="tip warn">${m('sureBack')}</p>` : skipped.length ? `<p class="tip warn">${m('sureSkip', { list: skipped.join(', ') })}</p>` : ''}`, T('mis.yes'), async () => {
      await api.missions.stage(x.id, x.stage, to); toast(T('mis.stageDone')); await load();
    });
    return true;
  });
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), create: newMission, addfold: addFolder, subfold: addFolder, step1: () => step(1), edit: () => { if (logOf === open1().id) editMission(open1()); }, stage: () => changeStage(open1()), lead: () => editLead(open1()), shut: () => shutMission(open1()), reopen: () => reopenMission(open1()),
  comp: () => { const x = open1(); editComp(T('mis.comp.title'), poll.comp, poll.roles, poll.groups, (from, to) => api.missions.comp(x.id, from, to)); },
  teamComp: () => editComp(T('mis.comp.team'), ready.comp, ready.roles.map(r => r.id), readyGroups(), (from, to) => api.missions.teamComp(team.id, from, to)),
  extra: () => { $('cextra').insertAdjacentHTML('beforeend', extraRow()); $('cextra').lastElementChild.querySelector('input').focus(); $('dform').oninput(); },
  clocks: () => editClocks(open1()), addClock: () => { $('clist').insertAdjacentHTML('beforeend', clockRow('')); $('clist').lastElementChild.querySelector('select').focus(); }, unclock: b => b.parentElement.remove(),
  send: () => sendPoll(open1()), rotation: b => editRotation(open1(), +b.dataset.no), stock: b => editStock(stockOf(b.dataset.id), b.dataset.area), unstock: b => removeStock(stockOf(b.dataset.id)),
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => {
  const x = e.target, d = x.dataset;
  if (d.do === 'answer') { const id = open1().id; change(() => api.ready.answer(id, +d.no, d.id, x.value)); }
  if (d.do === 'fold') tickFolder(x);
  if (d.do === 'tick') change(() => api.ready.stock(team.id, { ...stockOf(d.id), ok: x.checked }));
});
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; ready = null; logOf = ''; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
