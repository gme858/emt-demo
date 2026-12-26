/* Misijos užduotys: kas ką turi padaryti ir iki kada, vienkartinės ir kasdienės.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<misija>. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('uzd.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const POLL = 3e4, OLD = 9e4;
let access = null, team = null, D = null, skew = 0, got = 0, hasMis = false, own = null;
const route = () => ({ id: decodeURIComponent(location.hash.slice(1).split('/')[0] || '') });
const now = () => Date.now() + skew;
let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code) return location.replace('app');
    hasMis = APLIKACIJOS(team).some(a => a.id === 'mis');
    if (window.TEKSTAI[team.lang]?.uzd) window.TKalba = document.documentElement.lang = team.lang;
    if (!route().id) return location.replace(hasMis ? 'misijos.html' : 'aktyvios.html');
    await load();
  } catch (e) {
    console.error(e); const gone = e.code === 'mission_not_found';
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.mission_not_found') : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="app">${t('home')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() {
  const { id } = route(), next = await api.job.state(id); if (route().id !== id) return;
  D = next; skew = new Date(D.now) - Date.now(); got = Date.now(); own ??= !D.me.edit && !!D.me.crew; draw();
}
let loading = false;
const quiet = async () => { if (!D || document.hidden || loading) return; loading = true; try { await load(); } catch (e) { console.warn(e); draw(); } loading = false; };

/* ---------- užduotys pagal dieną ---------- */
const tz = () => D.tz || L.HOME, clock = x => L.show(x, tz()), hm = x => L.time(new Date(x), tz()), dayOf = x => clock(x).slice(0, 10), shift = (day, n) => new Date(Date.parse(day + 'T12:00Z') + n * 864e5).toISOString().slice(0, 10);
const nice = day => L.day(new Date(day + 'T12:00Z'), 'UTC'), short = x => dayOf(x) === D.today ? hm(x) : clock(x);
const holds = (j, day) => j.from_day <= day && (!j.to_day || day <= j.to_day);
/* vienas darbas viena diena: vienkartinė turi vieną žymėjimą, kasdienė – po vieną kiekvienai dienai */
const once = (j, day) => { const d = j.daily ? day : j.from_day, mark = j.marks[d]; return { j, day: d, mark: mark?.state === 'open' ? null : mark, due: j.daily ? L.fromField(`${d}T${j.at_time.slice(0, 5)}`, tz()) : j.due_at }; };
const role = x => T('mis.roles')[x] || x, names = j => j.who, whom = j => [...Object.keys(T('mis.roles')).filter(x => j.roles.includes(x)).map(role), ...[...names(j)].sort((a, b) => a.localeCompare(b, 'lt'))].join(', ') || V('all'), lateNow = x => !x.mark && x.due && new Date(x.due) < now(), may = j => D.me.edit || j.mine;
const byDue = (a, b) => (a.due ? +new Date(a.due) : Infinity) - (b.due ? +new Date(b.due) : Infinity) || a.j.name.localeCompare(b.j.name, 'lt');

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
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
  if ($('dlg').open || document.querySelector('.menu [aria-expanded=true]')) return;
  const focus = document.activeElement?.dataset?.key, opened = [...document.querySelectorAll('details[open]')].map(x => x.id);
  const jobs = D.jobs.filter(j => !j.list && (!own || j.mine)), sets = [...new Set(D.jobs.filter(j => j.list).map(j => j.list))].map(name => ({ name, all: D.jobs.filter(j => j.list === name).sort((a, b) => a.step - b.step).map(j => once(j, D.today)) })), all = jobs.filter(j => !j.daily || holds(j, D.today)).map(j => once(j, D.today)).sort(byDue), open = all.filter(x => !x.mark);
  const late = open.filter(lateNow), today = open.filter(x => !lateNow(x) && x.due && dayOf(x.due) === D.today), later = open.filter(x => !lateNow(x) && x.due && dayOf(x.due) > D.today), free = open.filter(x => !x.due);
  const done = all.filter(x => x.mark && (x.j.daily || dayOf(x.mark.at) === D.today)), old = all.filter(x => x.mark && !x.j.daily && dayOf(x.mark.at) < D.today).sort((a, b) => new Date(b.mark.at) - new Date(a.mark.at)), daily = jobs.filter(j => j.daily);
  document.title = `${late.length ? `(${late.length}) ` : ''}${V('title')}`;
  const part = (name, list, body = list.map(row).join('')) => list.length ? `<section class="box"><h3>${s(name)} (${list.length})</h3>${body}</section>` : '', fold = (id, name, body) => `<section class="box"><details id="${id}"${opened.includes(id) ? ' open' : ''}><summary>${esc(name)}</summary>${body}</details></section>`;
  shell(`${Date.now() - got > OLD ? `<p class="lost" role="alert">${s('offline', { at: hm(got + skew) })}</p>` : ''}<a class="back" href="${hasMis ? `misijos.html#${esc(route().id)}` : 'aktyvios.html'}">← ${hasMis ? s('backTo', { name: D.name }) : s('backMine')}</a>${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}
    <div class="head row"><div class="grow"><h2>${esc(D.name)}</h2><p>${s('local')}: <b>${esc(hm(now()))}</b>, ${esc(nice(D.today))}</p></div>${D.me.edit ? btn('lists', V('lists.add')) + btn('pack', V('pack')) + btn('add', V('add'), 'p') : ''}</div>
    ${D.me.all && D.me.crew ? `<div class="seg" role="group" aria-label="${s('show')}">${[[true, 'mine'], [false, 'every']].map(([v, k]) => `<button class="b" data-do="own" data-id="${v ? 1 : ''}" data-key="${k}" aria-pressed="${own === v}">${s(k)}</button>`).join('')}</div>` : ''}
    <div class="rots">${stat('late', late.length, late.length ? 'alarm' : '')}${stat('left', today.length)}${stat('done', done.concat(sets.flatMap(x => x.all).filter(x => x.mark && dayOf(x.mark.at) === D.today)).filter(x => x.mark.state === 'done').length)}</div>
    ${open.length || sets.some(x => x.all.some(y => !y.mark)) ? '' : `<section class="box"><p>${s(D.jobs.length ? 'allDone' : D.me.edit ? 'noneEdit' : 'none')}</p></section>`}
    ${part('late', late)}${sets.filter(x => x.all.some(y => !y.mark)).map(x => listBox(x, fold)).join('')}${part('today', today)}${part('free', free)}${part('later', later)}${part('done', done)}
    ${daily.length ? history(daily, fold) : ''}${daily.length && D.me.edit ? fold('fd', V('dailyAll', { n: daily.length }), daily.map(j => `<div class="li"><span class="grow"><b>${esc(j.at_time.slice(0, 5))} ${esc(j.name)}</b><span class="mut">${esc([whom(j), j.from_day > D.today && V('from', { day: j.from_day }), j.to_day && V('to', { day: j.to_day })].filter(Boolean).join(' · '))}</span></span>${btn('edit', V('edit'), '', j.id, ` aria-label="${s('edit')}: ${esc(j.name)}"`)}</div>`).join('')) : ''}
    ${sets.filter(x => x.all.every(y => y.mark)).map(x => listBox(x, fold)).join('')}
    ${old.length ? fold('fo', V('old', { n: old.length }), old.map(row).join('')) : ''}
    <p class="mut">${s('about')}</p>`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
/* iš eilės atliekamas sąrašas: matomi trys artimiausi darbai, kiti suskleisti */
function listBox({ name, all }, fold) {
  const open = all.filter(x => !x.mark), marked = all.filter(x => x.mark), inner = (id, text, list) => list.length ? fold(id + name, text, list.map(row).join('')).replace('<section class="box">', '<div class="sub">').replace('</section>', '</div>') : '';
  return `<section class="box"><div class="row"><h3 class="grow">${esc(name)}</h3><span class="tag">${s('lists.ofAll', { n: marked.filter(x => x.mark.state === 'done').length, all: all.length })}</span></div><progress max="${all.length}" value="${marked.length}" aria-label="${esc(name)}"></progress>
    ${open.length ? open.slice(0, 3).map(row).join('') : `<p>${s('lists.whole')}</p>`}${inner('lr', V('lists.rest', { n: open.length - 3 }), open.slice(3))}${inner('lm', V('lists.marked', { n: marked.length }), marked)}${open.length && D.me.edit ? `<div class="row">${btn('listAdd', V('lists.own'), 't', name, ` aria-label="${s('lists.own')}: ${esc(name)}"`)}${btn('listOff', V('lists.off'), 't', name, ` aria-label="${s('lists.off')}: ${esc(name)}"`)}</div>` : ''}</section>`;
}
const stat = (name, n, cls = '') => `<div class="rot ${cls}"><span>${s('stats.' + name)}</span><strong>${n}</strong></div>`;
function row(x) {
  const { j, mark } = x, id = `${j.id}|${x.day}`, label = name => ` aria-label="${s(name)}: ${esc(j.name)}"`, late = lateNow(x);
  return `<div class="o ${mark ? mark.state === 'done' ? '' : 'a1' : late ? 'a2' : 'off'}"><div class="row"><b class="grow">${j.step ? `${j.step}. ` : ''}${esc(j.name)}</b>${mark ? tag(V('states.' + mark.state), mark.state === 'done' ? 'good' : 'soon') : late ? tag(V('states.late')) : ''}</div>
    <p>${esc([whom(j), x.due && V(late ? 'was' : 'until', { at: short(x.due) }), j.daily && V('daily')].filter(Boolean).join(' · '))}</p>${j.note ? `<p class="pre">${esc(j.note)}</p>` : ''}${mark ? `<p class="mut">${esc(`${mark.by}, ${short(mark.at)}`)}${mark.note ? `. ${s('reason')}: ${esc(mark.note)}` : ''}</p>` : ''}
    <div class="row">${may(j) ? mark ? btn('open', V('undo'), '', id, label('undo')) : btn('done', V('did'), 'p', id, label('did')) + btn('not', V('didNot'), '', id, label('didNot')) : ''}${D.me.edit && !mark ? btn('edit', V('edit'), 't', j.id, label('edit')) : ''}</div></div>`;
}
/* praėjusios savaitės kasdienės: kiek atlikta ir kas praleista */
function history(daily, fold) {
  const days = [1, 2, 3, 4, 5, 6, 7].map(n => shift(D.today, -n)).map(day => ({ day, list: daily.filter(j => holds(j, day)).map(j => once(j, day)) })).filter(x => x.list.length); if (!days.length) return '';
  return fold('fh', V('history'), days.map(({ day, list }) => { const ok = list.filter(x => x.mark?.state === 'done').length, bad = list.filter(x => x.mark?.state !== 'done');
    return `<div class="hist"><h4>${esc(nice(day))}: ${s('ofAll', { n: ok, all: list.length })}</h4>${bad.map(x => `<div class="li"><span class="grow"><b>${esc(x.j.name)}</b><span class="mut">${esc(whom(x.j))}${x.mark ? `. ${s('reason')}: ${esc(x.mark.note)}` : `. ${s('missed')}`}</span></span>${!x.mark && may(x.j) && day === shift(D.today, -1) ? btn('done', V('did'), '', `${x.j.id}|${day}`, ` aria-label="${s('did')}: ${esc(x.j.name)}"`) + btn('not', V('didNot'), '', `${x.j.id}|${day}`, ` aria-label="${s('didNot')}: ${esc(x.j.name)}"`) : ''}</div>`).join('')}</div>`; }).join(''));
}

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
const direct = async (b, run) => { b.disabled = true; try { await run(); } catch (e) { console.warn(e); toast(errT(e)); if (e.code) await load().catch(() => {}); } if (b.isConnected) b.disabled = false; };
const field = (name, label, value, extra = '', note = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const pick = (name, label, all, value) => `<label>${esc(label)}<select class="f" name="${name}">${all.map(([v, x]) => `<option value="${esc(v)}"${v === value ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
const area = (name, label, value = '', max = 500, note = '') => `<label>${esc(label)}<textarea class="f" name="${name}" maxlength="${max}">${esc(value)}</textarea>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const opts = (name, all, value) => `<div class="opts">${all.map(([v, x]) => `<label><input type="radio" name="${name}" value="${esc(v)}"${String(v) === String(value) ? ' checked' : ''}><span>${esc(x)}</span></label>`).join('')}</div>`;
const saved = async () => { await load(); toast(T('saved')); }, find = id => D.jobs.find(j => j.id === id), roles = () => Object.entries(T('mis.roles'));
/* list – savas darbas įterpiamas į paruoštą sąrašą */
function edit(id, list) {
  const j = id && find(id), steps = list ? D.jobs.filter(x => x.list === list).sort((a, b) => a.step - b.step) : [], daily = !!j?.daily, to = { roles: j?.roles || [], crew_ids: j?.crew_ids || [] }, people = [...D.people]; j?.crew_ids.forEach((x, i) => { if (!people.some(p => p.id === x)) people.push({ id: x, name: names(j)[i] }); });
  const chips = (name, title, list) => `<details class="to"${name === 'roles' || to[name].length ? ' open' : ''}><summary>${esc(title)}<span class="mut" data-n="${name}"></span></summary><div class="opts">${list.map(([v, x]) => `<label><input type="checkbox" name="${name}" value="${esc(v)}"${to[name].includes(v) ? ' checked' : ''}><span>${esc(x)}</span></label>`).join('')}</div></details>`;
  form(list ? `${V('lists.own')}: ${list}` : V(j ? 'edit' : 'add'), `${field('name', V('f.name'), j?.name, 'maxlength="200"')}<fieldset class="set"><legend><b>${s('f.who')}</b></legend><p id="to" aria-live="polite"></p><p class="mut">${s('f.whoNote')}</p>${chips('roles', V('f.roles'), roles())}${chips('crew_ids', V('f.people'), people.map(p => [p.id, p.name]))}</fieldset>
    ${list ? pick('after', V('lists.after'), [['0', V('lists.first')], ...steps.map(x => [String(x.step), `${x.step}. ${x.name}`])], String(steps.at(-1).step)) : ''}${j || list ? '' : `<fieldset class="set"><legend><b>${s('f.how')}</b></legend>${opts('daily', [['', V('f.once')], ['1', V('f.daily')]], '')}</fieldset>`}
    <div data-if="once"${daily || list ? ' hidden' : ''}>${field('due', V('f.due'), j?.due_at ? L.toField(j.due_at, tz()) : '', 'type="datetime-local"', V('f.dueNote'))}</div>
    <div class="two" data-if="daily"${daily ? '' : ' hidden'}>${field('at_time', V('f.time'), j?.at_time?.slice(0, 5) || '08:00', 'type="time"')}${field('to_day', V('f.to'), j?.to_day, 'type="date"', V('f.toNote'))}</div>${area('note', V('f.note'), j?.note, 1000)}`, T('save'), async d => {
    const every = j ? daily : !!d.get('daily'); if (!d.get('name').trim()) return T('errors.job_name'); if (every && !d.get('at_time')) return T('errors.job_time');
    if (list) { await api.job.listAdd(route().id, list, +d.get('after'), { name: d.get('name'), note: d.get('note'), roles: d.getAll('roles'), crew_ids: d.getAll('crew_ids') }); return saved(); }
    await api.job.save(route().id, j?.id || null, j?.version ?? null, { name: d.get('name'), note: d.get('note'), daily: every, roles: d.getAll('roles'), crew_ids: d.getAll('crew_ids'), ...(every ? { at_time: d.get('at_time'), to_day: d.get('to_day') } : { due_at: d.get('due') ? L.fromField(d.get('due'), tz()) : '' }) }); await saved();
  }, 'p', j ? `<button type="button" class="b bad" data-do="remove" data-id="${esc(j.id)}">${s('remove')}</button>` : '');
  const f = $('dform'), show = () => {
    const on = [...f.querySelectorAll('.to :checked')]; $('to').innerHTML = `${s('f.now')}: <b>${esc(on.map(x => x.nextElementSibling.textContent).join(', ') || V('all'))}</b>`;
    for (const x of f.querySelectorAll('[data-n]')) { const n = on.filter(y => y.name === x.dataset.n).length; x.textContent = n ? ` (${n})` : ''; }
  };
  show(); f.addEventListener('change', e => { show(); if (e.target.name === 'daily') for (const x of $('dform').querySelectorAll('[data-if]')) x.hidden = (x.dataset.if === 'daily') !== !!e.target.value; });
}
/* pavyzdžiai: pridedami tik pažymėti, vėliau kiekvieną galima keisti */
function pack() {
  const have = new Set(D.jobs.filter(j => j.daily).map(j => `${j.at_time.slice(0, 5)} ${j.name}`)), list = V('packs').filter(([at, , name]) => !have.has(`${at} ${name}`));
  if (!list.length) return form(V('pack'), `<p>${s('packAll')}</p>`, T('go'), () => {});
  form(V('pack'), `<p class="mut">${s('packNote')}</p><fieldset class="pick">${list.map(([at, r, name], i) => `<label><input type="checkbox" name="i" value="${i}"><span>${esc(`${at} ${name}`)}</span><span class="mut">${esc(role(r))}</span></label>`).join('')}</fieldset>`, V('packGo'), async d => {
    const on = d.getAll('i').map(i => list[i]); if (!on.length) return V('packNone'); await api.job.add(route().id, on.map(([at_time, r, name]) => ({ name, role: r, daily: true, at_time }))); await saved();
  });
}
/* paruošti sąrašai: turinys laikomas tik duomenų bazėje */
async function lists() {
  const all = await api.job.templates(route().id), of = k => all.find(x => x.key === k);
  if (!all.length) return form(V('lists.add'), `<p>${s('lists.empty')}</p>`, T('go'), () => {});
  form(V('lists.add'), `<p class="mut">${s('lists.note')}</p><fieldset class="pick"><legend><b>${s('lists.which')}</b></legend>${all.map((x, i) => `<label><input type="radio" name="k" value="${esc(x.key)}"${i ? '' : ' checked'}><span>${esc(x.name)}</span><span class="mut">${s('lists.count', { n: x.steps.length })}</span></label>`).join('')}</fieldset>
    <details id="look"><summary></summary><p class="mut">${s('lists.lookNote')}</p><fieldset class="pick"></fieldset></details>${field('list', V('lists.name'), '', 'maxlength="80"', V('lists.nameNote'))}`, V('lists.go'), async d => {
    if (!d.get('list').trim()) return T('errors.job_list'); const on = new Set(d.getAll('step').map(Number)); if (!on.size) return V('packNone');
    await api.job.list(route().id, d.get('list'), of(d.get('k')).steps.filter((x, i) => on.has(i))); await saved();
  });
  const f = $('dform'), count = () => { f.querySelector('#look summary').textContent = V('lists.look', { n: f.querySelectorAll('[name=step]:checked').length, all: f.querySelectorAll('[name=step]').length }); };
  const show = () => { const x = of(f.elements.k.value); f.elements.list.value = x.name; f.querySelector('#look .pick').innerHTML = x.steps.map((j, i) => `<label><input type="checkbox" name="step" value="${i}" checked><span>${esc(j.name)}</span><span class="mut">${esc((j.roles || [j.role]).filter(Boolean).map(role).join(', ') || V('all'))}</span></label>`).join(''); count(); };
  f.addEventListener('change', e => { if (e.target.name === 'k') show(); if (e.target.name === 'step') count(); }); show();
}
const mark = async (key, state, note = '') => { const [id, day] = key.split('|'); await api.job.mark(id, day, state, note); await saved(); };

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), add: () => edit(), edit: b => edit(b.dataset.id), pack, lists: b => direct(b, lists), listAdd: b => edit(null, b.dataset.id),
  listOff: b => { const name = b.dataset.id, n = D.jobs.filter(j => j.list === name && !once(j, D.today).mark).length; form(V('lists.offSure'), `<p><b>${esc(name)}</b></p><p>${s('lists.offText', { n })}</p>`, V('lists.off'), async () => { await api.job.listOff(route().id, name); await saved(); }, 'c'); }, own: b => { own = !!b.dataset.id; draw(); },
  done: b => direct(b, () => mark(b.dataset.id, 'done')), open: b => direct(b, () => mark(b.dataset.id, 'open')),
  not: b => { const key = b.dataset.id; form(find(key.split('|')[0]).name, area('note', V('why')), V('didNot'), d => d.get('note').trim() ? mark(key, 'not', d.get('note')) : T('errors.need_reason')); },
  remove: b => { const j = find(b.dataset.id); form(V('removeSure'), `<p><b>${esc(j.name)}</b></p><p>${s('removeText')}</p>`, V('remove'), async () => { await api.job.save(route().id, j.id, j.version, { active: false }); await saved(); }, 'c'); },
  menu: b => { const box = b.nextElementSibling, open = box.hidden; closeMenus(); box.hidden = !open; b.setAttribute('aria-expanded', open); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (!b) { if (!e.target.closest('.menu')) closeMenus(); return; } if (b.dataset.do !== 'menu') closeMenus(); DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (team) load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet); document.addEventListener('visibilitychange', quiet);
setInterval(quiet, POLL);
start();
})();
