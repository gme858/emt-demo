/* Misijos įvykių registras: laiškai, skambučiai, vizitai, susitikimai su užrašais, incidentai. Išvykos, budėjimas ir etapai atsiranda patys.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<misija>. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('reg.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const POLL = 3e4, OLD = 9e4;
let access = null, team = null, D = null, skew = 0, got = 0, hasMis = false, day = '', find = '';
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
    if (window.TEKSTAI[team.lang]?.reg) window.TKalba = document.documentElement.lang = team.lang;
    /* misijos serveryje įrašyti įvykiai į debesį negrįžtų, todėl langas ten kol kas neatidaromas */
    if (!route().id || window.EMT_CONFIG?.base) return location.replace(hasMis ? 'misijos.html' : 'aktyvios.html');
    await load();
  } catch (e) {
    console.error(e); const gone = e.code === 'mission_not_found';
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.mission_not_found') : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="app">${t('home')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() {
  const { id } = route(), asked = day + '|' + find, next = await api.event.state(id, day || null, find); if (route().id !== id || asked !== day + '|' + find) return;
  D = next; skew = new Date(D.now) - Date.now(); got = Date.now(); draw();
}
let loading = false;
const quiet = async () => { if (!D || document.hidden || loading) return; loading = true; try { await load(); } catch (e) { console.warn(e); draw(); } loading = false; };

/* ---------- laikas ---------- */
const tz = () => D.tz || L.HOME, clock = x => L.show(x, tz()), hm = x => L.time(new Date(x), tz()), dayOf = x => clock(x).slice(0, 10), shift = (d, n) => new Date(Date.parse(d + 'T12:00Z') + n * 864e5).toISOString().slice(0, 10), nice = d => L.day(new Date(d + 'T12:00Z'), 'UTC');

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
const kindName = e => V('kinds.' + e.kind + (e.dir ? '_' + e.dir : '')) + (e.no ? ` ${V('no', { n: e.no })}` : ''), at = x => find || dayOf(x) !== D.day ? clock(x) : hm(x);
function draw() {
  if ($('dlg').open || document.querySelector('.menu [aria-expanded=true]') || document.activeElement?.name === 'find') return;
  const focus = document.activeElement?.dataset?.key, opened = new Set([...document.querySelectorAll('details[open]')].map(x => x.id)), full = D.me.full, today = D.day === D.today;
  const rows = [...D.events.map(e => ({ at: e.at, made: e.made_at, html: event(e, opened) })), ...D.auto.map(e => ({ at: e.at, html: auto(e) }))].sort((a, b) => new Date(b.at) - new Date(a.at) || new Date(b.made || 0) - new Date(a.made || 0));
  const open = D.incidents.filter(x => x.state === 'open'), closed = D.incidents.filter(x => x.state !== 'open'), told = D.events.filter(e => e.report);
  document.title = V('title');
  shell(`${Date.now() - got > OLD ? `<p class="lost" role="alert">${s('offline', { at: hm(got + skew) })}</p>` : ''}<a class="back" href="${hasMis ? `misijos.html#${esc(route().id)}` : 'aktyvios.html'}">← ${hasMis ? s('backTo', { name: D.name }) : s('backMine')}</a>${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}
    <div class="head row"><div class="grow"><h2>${esc(D.name)}</h2><p>${s('local')}: <b>${esc(hm(now()))}</b>, ${esc(nice(D.today))}</p></div>${full ? btn('book', V('print.book')) : ''}${D.me.add ? btn('incident', V('incident'), 'bad') : ''}</div>
    ${open.length ? `<section class="box"><h3>${s('open', { n: open.length })}</h3>${open.map(incident).join('')}</section>` : ''}
    ${D.me.add ? `<section class="box"><h3>${s('add')}</h3><div class="quick">${V('quick').map(([k, d, name]) => btn('add', name, '', d ? `${k}_${d}` : k)).join('')}</div></section>` : ''}
    <section class="box"><div class="row nav"><h3 class="grow">${find ? s('found', { n: D.events.length + D.incidents.length, q: find }) : esc(nice(D.day))}</h3>${find ? btn('clear', V('clear')) : `<span class="row">${btn('prev', '‹', 'sq', '', ` aria-label="${s('prev')}"`)}<input class="f" type="date" name="day" value="${esc(D.day)}" max="${esc(D.today)}" aria-label="${s('day')}">${btn('next', '›', 'sq', '', ` aria-label="${s('next')}"${today ? ' disabled' : ''}`)}</span>`}</div>
      <form id="search" class="row" role="search"><input class="f grow" type="search" name="find" value="${esc(find)}" maxlength="100" placeholder="${s('search')}" aria-label="${s('search')}"><button class="b">${s('go')}</button></form>
      ${full ? '' : `<p class="mut">${s(D.me.add ? 'mineOnly' : 'noView')}</p>`}
      ${rows.length ? `<ul class="ev reg">${rows.map(x => `<li><span class="mut">${esc(at(x.at))}</span><div>${x.html}</div></li>`).join('')}</ul>` : `<p>${s(find ? 'notFound' : 'empty')}</p>`}</section>
    ${closed.length ? `<section class="box"><h3>${s('closed', { n: closed.length })}</h3>${closed.map(incident).join('')}</section>` : ''}
    ${full && told.length && !find ? `<section class="box"><div class="row"><h3 class="grow">${s('forReport', { n: told.length })}</h3>${btn('copy', V('copy'))}</div><p class="mut">${s('forReportNote')}</p><p class="pre">${esc(summary())}</p></section>` : ''}
    <p class="mut">${s('about')}</p>`);
  for (const id of opened) if ($(id)) $(id).open = true;
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function event(e) {
  const label = name => ` aria-label="${s(name)}: ${esc(e.subject || kindName(e))}"`, long = e.kind === 'meet' && (e.body.length > 200 || e.decisions), meet = [e.place, e.chair && V('ledBy', { by: e.chair }), e.minutes && V('mins', { n: e.minutes }), e.next_at && V('nextAt', { at: clock(e.next_at) })].filter(Boolean).join(' · ');
  const text = `${e.body ? `<p class="pre">${esc(e.body)}</p>` : ''}${e.decisions ? `<p><b>${s('f.decisions')}</b></p><p class="pre">${esc(e.decisions)}</p>` : ''}`;
  return `<div class="row"><span class="tag kind">${esc(kindName(e))}</span>${e.report ? tag(V('inReport'), 'good') : ''}</div>${e.subject ? `<b>${esc(e.subject)}</b>` : ''}${e.party ? `<span>${esc(e.party)}</span>` : ''}${meet ? `<span>${esc(meet)}</span>` : ''}${long ? `<details id="n${esc(e.id)}"><summary>${s('notes')}</summary>${text}</details>` : text}
    <span class="mut">${esc(e.made_name)}${Math.abs(new Date(e.made_at) - new Date(e.at)) > 6e5 ? `, ${s('madeAt', { at: clock(e.made_at) })}` : ''}</span><div class="row acts">${e.can ? btn('edit', V('edit'), 't', e.id, label('edit')) : ''}${D.me.edit && e.subject ? btn('task', V('task'), 't', e.id, label('task')) : ''}${e.kind === 'meet' ? btn('minutes', V('print.minutes'), 't', e.id, label('print.minutes')) : ''}${e.version > 1 ? btn('old', V('old'), 't', e.id, label('old')) : ''}</div>`;
}
const auto = e => { const v = { place: e.place, by: e.by, from: e.from, to: e.src === 'stage' ? T('mis.stages')[e.to]?.[0] || e.to : e.to };
  return `<div class="row"><span class="tag none">${s('srcs.' + e.src)}</span></div><b>${s('auto.' + e.src + (e.what ? '_' + e.what : ''), v)}</b>${e.names?.length ? `<span>${esc(e.names.join(', '))}</span>` : ''}${e.ref ? `<a class="back" href="isvykos.html#${esc(encodeURIComponent(route().id))}/${esc(encodeURIComponent(e.ref))}">${s('openOuting')}</a>` : ''}`; };
function incident(i) {
  const open = i.state === 'open', name = V('inc.kinds.' + i.kind), label = k => ` aria-label="${s(k)}: ${esc(name)}, ${esc(clock(i.at))}"`, line = (k, x) => x ? `<p><b>${s('inc.' + k)}:</b> <span class="pre">${esc(x)}</span></p>` : '';
  return `<div class="o ${open ? 'a3' : 'off'}"><div class="row"><b class="grow">${esc(name)}</b>${tag(V(open ? 'inc.open' : 'inc.closed'), open ? '' : 'none')}</div><p>${esc([clock(i.at), i.place].filter(Boolean).join(' · '))}</p>
    ${ride(i)}${line('help', i.help)}${line('what', i.what)}${line('who', i.who)}${line('did', i.did)}${facts(i, line)}<p class="mut">${s('inc.by', { by: i.made_name, at: clock(i.made_at) })}. ${i.told_at ? s('inc.toldAt', { at: clock(i.told_at) }) : s('inc.notTold')}</p>
    ${i.notes.length ? `<ul class="ev">${i.notes.map((n, x) => `<li><span class="mut">${esc(clock(n.at))}</span><div><span class="mut">${esc(n.by)}${n.what === 'note' ? '' : `. ${s('inc.did_' + n.what)}`}</span>${n.note ? `<p class="pre">${esc(n.note)}</p>` : ''}${n.data ? facts(n.data, line, i.notes.slice(0, x).reverse().find(y => y.data)?.data || (i.notes.slice(x + 1).some(y => y.data) ? null : n.data)) : ''}</div></li>`).join('')}</ul>` : ''}
    <div class="row">${open && (D.me.inc || i.mine) ? btn('note', V('inc.add'), 'p', i.id, label('inc.add')) + btn('form', V('inc.form'), '', i.id, label('inc.form')) : ''}${btn('report', V('print.report'), '', i.id, label('print.report'))}${i.kind === 'traffic' ? btn('accident', V('print.accident'), '', i.id, label('print.accident')) : ''}${D.me.inc && !i.told_at ? btn('told', V('inc.told'), '', i.id, label('inc.told')) : ''}${D.me.inc ? open ? btn('closeInc', V('inc.close'), '', i.id, label('inc.close')) : btn('reopen', V('inc.reopen'), '', i.id, label('inc.reopen')) : ''}</div></div>`;
}
const ride = i => i.outing_id ? `<a class="back" href="isvykos.html#${esc(encodeURIComponent(route().id))}/${esc(encodeURIComponent(i.outing_id))}">${s('openOuting')}</a>` : '';
const facts = (i, line, before) => `${line('hurt', i.hurt === null ? '' : String(i.hurt))}${line('damage', i.damage)}${line('witnesses', i.witnesses)}${crash(i.crash).filter(([k]) => i.crash[k] !== before?.crash?.[k]).map(([k, v]) => `<p><b>${s('crash.f.' + k)}:</b> <span class="pre">${esc(v)}</span></p>`).join('')}`;
/* eismo įvykio duomenys: užpildyti laukai žmogui suprantamu tekstu */
const CHOICE = { type: 'types', weather: 'weathers', road: 'roads', medical: 'yn', police: 'yn', report: 'yn', photos: 'yn' };
const crash = c => c ? Object.keys(V('crash.f')).filter(k => c[k]).map(k => [k, CHOICE[k] ? V('crash.' + CHOICE[k])[c[k]] : c[k]]) : [];
/* dienos ataskaitai: tik pažymėti įrašai, nuo ryto */
const said = x => x.split('\n').filter(l => !V('topics').includes(l.trim())).join('\n').trim();   // neaptartos darbotvarkės temos į ataskaitą ir popierių nepatenka
const summary = () => [...D.events].filter(e => e.report).sort((a, b) => new Date(a.at) - new Date(b.at)).map(e => [`${hm(e.at)} ${kindName(e)}: ${[e.subject, e.party].filter(Boolean).join('. ')}`, said(e.body), e.decisions && `${V('f.decisions')}: ${e.decisions}`].filter(Boolean).join('\n')).join('\n\n');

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
const saved = async () => { await load(); toast(T('saved')); }, one = id => D.events.find(e => e.id === id), inc = id => D.incidents.find(i => i.id === id);
const when = x => field('at', V('f.at'), L.toField(x || now(), tz()), 'type="datetime-local" required', V('f.atNote')), iso = v => L.fromField(v, tz());
function edit(kind, dir, e) {
  const meet = kind === 'meet', short = ['start', 'end'].includes(kind), f = k => T(`reg.f.${k}_${kind}`) || V('f.' + k), name = V('kinds.' + kind + (dir ? '_' + dir : ''));
  form(name, `${when(e?.at)}${short ? '' : field('subject', f('subject'), e?.subject, 'maxlength="200"')}${short ? '' : field('party', f('party'), e?.party, 'maxlength="200"')}${meet ? field('place', V('f.place'), e?.place, 'maxlength="200"') + field('chair', V('f.chair'), e?.chair, 'maxlength="200"') + field('minutes', V('f.minutes'), e?.minutes, 'type="number" min="1" max="1440" inputmode="numeric"') : ''}${area('body', f('body'), e?.body, 10000, meet ? V('f.bodyNote') : '')}${meet ? `<button type="button" class="b" data-do="topics">${s('topicsAdd')}</button>` : ''}${meet ? area('decisions', V('f.decisions'), e?.decisions, 5000) + field('next_at', V('f.next_at'), e?.next_at ? L.toField(e.next_at, tz()) : '', 'type="datetime-local"', V('f.atNote')) : ''}
    <label class="chk"><input type="checkbox" name="report"${(e ? e.report : meet || kind === 'note') ? ' checked' : ''}><span>${s('f.report')}</span></label>`, T('save'), async d => {
    if (!d.get('at')) return T('errors.event_at'); if (!short && !d.get('subject').trim()) return T('errors.event_subject');
    await api.event.save(route().id, e?.id || null, e?.version ?? null, { kind, dir: dir || '', at: iso(d.get('at')), subject: d.get('subject') || '', party: d.get('party') || '', body: d.get('body'), decisions: d.get('decisions') || '', place: d.get('place') || '', chair: d.get('chair') || '', minutes: d.get('minutes') || '', next_at: d.get('next_at') ? iso(d.get('next_at')) : '', report: !!d.get('report') });
    if (!e) { day = ''; find = ''; } await saved();
  }, 'p', e ? `<button type="button" class="b bad" data-do="remove" data-id="${esc(e.id)}">${s('remove')}</button>` : '');
  if (meet) $('dform').querySelector('[name=body]').rows = 8;
}
const HURT = 'type="number" min="0" max="1000" inputmode="numeric"';
function incForm(i) {
  form(V('inc.form'), `<p>${s('inc.formNote')}</p>${field('hurt', V('inc.hurt'), i.hurt, HURT, V('inc.hurtNote'))}${area('damage', V('inc.damage'), i.damage, 1000)}${area('witnesses', V('inc.witnesses'), i.witnesses, 1000, V('inc.witnessesNote'))}${i.kind === 'traffic' ? crashForm(i.crash || {}) : ''}`, T('save'), async d => {
    const p = {}, c = {}; for (const [k, v] of d) if (k.startsWith('c_')) c[k.slice(2)] = v; else p[k] = v;
    await api.event.form(i.id, i.notes.length, i.kind === 'traffic' ? { ...p, crash: c } : p); await saved();
  });
}
const crashForm = c => `<h3 style="margin:8px 0 0">${s('crash.title')}</h3>${Object.entries(V('crash.f')).map(([k, x]) => CHOICE[k] ? pick('c_' + k, x, [['', V('crash.unknown')], ...Object.entries(V('crash.' + CHOICE[k]))], c[k] || '') : ['others', 'measures'].includes(k) ? area('c_' + k, x, c[k], 1000) : field('c_' + k, x, c[k], 'maxlength="200"', V('crash.notes')[k] || '')).join('')}`;
function newIncident() {
  form(V('incident'), `<p class="tip warn"><b>${s('inc.first')}</b> ${s('inc.firstNote')}</p>${pick('kind', V('inc.kind'), [['', V('inc.pick')], ...Object.entries(V('inc.kinds'))], '')}${area('what', V('inc.what'), '', 5000)}${field('place', V('inc.place'), '', 'maxlength="200"')}${when()}${field('hurt', V('inc.hurt'), '', HURT, V('inc.hurtNote'))}${field('who', V('inc.who'), '', 'maxlength="500"', V('inc.whoNote'))}${area('did', V('inc.did'), '', 5000)}${area('help', V('inc.help'), '', 1000, V('inc.helpNote'))}`, V('inc.send'), async d => {
    if (!d.get('kind')) return T('errors.incident_kind'); if (!d.get('what').trim()) return T('errors.incident_what'); if (!d.get('at')) return T('errors.event_at');
    await api.event.incident(route().id, { ...Object.fromEntries(d), at: iso(d.get('at')) }); await load(); toast(V('inc.sent'));
  }, 'bad');
}
const act = (id, what, title, button, must = true, note = '') => form(title, `${note ? `<p>${esc(note)}</p>` : ''}${area('note', V(must ? 'inc.note' : 'inc.noteMay'), '', 5000)}`, button, async d => { if (must && !d.get('note').trim()) return T('errors.incident_note'); await api.event.act(id, what, d.get('note')); await saved(); });
/* iš įrašo – užduotis: pavadinimas jau įrašytas, lieka kam ir iki kada */
const task = e => form(V('task'), `${field('name', T('reg.taskName'), e.subject || kindName(e), 'maxlength="200"')}${pick('role', V('taskWho'), [['', V('taskAll')], ...Object.entries(T('mis.roles'))], '')}${field('due', V('taskDue'), '', 'type="datetime-local"', V('f.atNote'))}`, V('taskGo'), async d => {
  if (!d.get('name').trim()) return T('errors.job_name');
  await api.job.save(route().id, null, null, { name: d.get('name'), note: V('taskFrom', { kind: kindName(e), at: clock(e.at) }), daily: false, role: d.get('role'), crew: '', due_at: d.get('due') ? iso(d.get('due')) : '' }); toast(V('taskDone'));
});
async function old(e) {
  const list = await api.event.old(e.id);
  form(V('old'), `<ul class="ev">${list.map(x => `<li><span class="mut">${esc(clock(x.at))}</span><div><b>${esc(x.subject || kindName(x))}</b>${x.party ? `<p>${esc(x.party)}</p>` : ''}${x.body ? `<p class="pre">${esc(x.body)}</p>` : ''}${x.decisions ? `<p class="pre">${s('f.decisions')}: ${esc(x.decisions)}</p>` : ''}<span class="mut">${s('oldBy', { by: x.by, at: clock(x.till) })}</span></div></li>`).join('')}</ul>`, T('go'), () => {});
}
/* ---------- spausdinimas pagal SOP formas; formų antraštės angliškos, nes ataskaitos atiduodamos užsienyje ---------- */
const P = (k, v) => s('paper.' + k, v), drill = () => D.kind === 'pratybos' ? `<p><b>${P('drill')}</b></p>` : '';
const rowsOf = list => `<table class="kv"><tbody>${list.map(([k, v]) => `<tr><th>${P(k)}</th><td class="pre">${esc(v)}</td></tr>`).join('')}</tbody></table>`;
const paper = html => { $('sheet').innerHTML = html; window.print(); };
function printIncident(i) {
  const type = ({ health: 0, security: 1, environment: 2 })[i.kind] ?? 3, yes = (x, none) => P(x ? 'yes' : none ? 'no' : 'unknown'), story = [i.what, i.who && `${V('inc.who')}: ${i.who}`, i.did && `${V('inc.did')}: ${i.did}`, i.help && `${V('inc.help')}: ${i.help}`, ...i.notes.filter(n => n.what !== 'form').map(n => `${clock(n.at)} ${n.by}${n.what === 'note' ? '' : `. ${V('inc.did_' + n.what)}`}${n.note ? `: ${n.note}` : ''}`)].filter(Boolean).join('\n');
  const seen = i.notes.some(n => n.what === 'form');
  paper(`<h1>${P('incident')}</h1>${drill()}${rowsOf([['mission', D.name], ['date', dayOf(i.at)], ['time', hm(i.at)], ['place', i.place], ['by', i.made_name], ['told', i.told_at ? clock(i.told_at) : '']])}
    <h2>${P('type')}</h2><p>${V('paper.types').map((x, n) => `${n === type ? '☒' : '☐'} ${esc(x)}${n === 3 && type === 3 && i.kind !== 'other' ? ` (${esc(V('inc.kinds.' + i.kind))})` : ''}`).join('&emsp;')}</p>
    <h2>${P('damageInfo')}</h2><table><tbody><tr><th>${P('hurt')}</th><td>${yes(i.hurt, i.hurt === 0)}</td><th>${P('hurtNo')}</th><td>${esc(i.hurt ?? '')}</td></tr><tr><th>${P('damage')}</th><td>${yes(i.damage, seen)}</td><th>${P('damageType')}</th><td class="pre">${esc(i.damage)}</td></tr></tbody></table>
    <h2>${P('story')}</h2><p class="pre">${esc(story)}</p><h2>${P('witnesses')}</h2><p class="pre">${esc(i.witnesses) || '–'}</p>
    <h2>${P('files')}</h2><table><thead><tr><th>${P('file')}</th><th>${P('fileAbout')}</th></tr></thead><tbody><tr><td>&nbsp;</td><td></td></tr><tr><td>&nbsp;</td><td></td></tr></tbody></table>
    <div class="sign"><p>${P('dtl')}</p><p>${P('sign')}</p><p>${P('date')}</p></div><div class="sign"><p>${P('tl')}</p><p>${P('sign')}</p><p>${P('date')}</p></div>`);
}
/* ANNEX40; vairuotojo pažymėjimo numeris sistemoje nelaikomas, jam palikta vieta */
function printAccident(i) {
  const c = i.crash || {}, box = (list, v) => Object.entries(V('paper.' + list)).map(([k, x]) => `${k === v ? '☒' : '☐'} ${esc(x)}`).join('&emsp;'), row = (k, html) => `<tr><th>${P(k)}</th><td class="pre">${html}</td></tr>`, table = rows => `<table class="kv"><tbody>${rows.join('')}</tbody></table>`;
  const seen = i.notes.filter(n => n.what === 'note').map(n => `${clock(n.at)} ${n.by}: ${n.note}`), tick = (x, k) => `${x ? '☒' : '☐'} ${P(k)}`;
  paper(`<div class="tight"><h1>${P('accident')}</h1>${drill()}<h2>${P('secA')}</h2>${table([row('date', esc(dayOf(i.at))), row('time', esc(hm(i.at))), row('place', esc([i.place, c.gps].filter(Boolean).join('\n'))), row('vehicle', esc(c.vehicle)), row('driver', esc(c.driver)), row('licence', '&nbsp;'), row('staff', esc(c.staff)), row('weather', box('weathers', c.weather)), row('road', box('roads', c.road))])}
    <h2>${P('secB')}</h2>${table([row('crashType', box('crashTypes', c.type)), row('about', esc([i.what, i.who && `${V('inc.who')}: ${i.who}`, i.did && `${V('inc.did')}: ${i.did}`, ...seen].filter(Boolean).join('\n'))), row('ourDamage', esc(i.damage)), row('others', esc([i.hurt === null ? '' : `${V('paper.hurtNo')}: ${i.hurt}`, c.others].filter(Boolean).join('\n')))])}
    <h2>${P('secC')}</h2>${table([row('medical', box('yn', c.medical)), row('medicalBy', esc(c.medical_by)), row('police', box('yn', c.police)), row('policeBy', esc(c.police_by)), row('policeReport', box('yn', c.report)), row('photos', box('yn', c.photos)), row('measures', esc(c.measures))])}
    <h2>${P('secD')}</h2>${['driver', 'logistics', 'tl2'].map(k => `<div class="sign"><p>${P(k)}</p><p>${P('sign')}</p><p>${P('date')}</p></div>`).join('')}
    <h2>${P('attached')}</h2><p>${[tick(c.photos === 'yes', 'aPhotos'), tick(c.report === 'yes', 'aPolice'), tick(false, 'aWitness'), tick(false, 'aDamage')].join('&emsp;')}</p></div>`);
}
const printMeeting = e => paper(`<h1>${P('meeting')}</h1>${drill()}${rowsOf([['mission', D.name], ['purpose', e.subject], ['date', dayOf(e.at)], ['time', hm(e.at)], ['duration', e.minutes ? V('mins', { n: e.minutes }) : ''], ['place', e.place], ['chair', e.chair], ['who', e.party], ['topics', said(e.body)], ['decisions', e.decisions], ['next', e.next_at ? clock(e.next_at) : ''], ['made', e.made_name]])}`);
async function printBook() {
  const b = await api.event.book(route().id), m = b.mission, src = e => { const v = { place: e.place, by: e.by, from: e.from, to: e.src === 'stage' ? T('mis.stages')[e.to]?.[0] || e.to : e.to }; return [V('auto.' + e.src + (e.what ? '_' + e.what : ''), v), ...(e.names?.length ? [e.names.join(', ')] : [])].join('. '); };
  const rows = [...b.events.map(e => [e.at, e.dir === 'in' ? e.no || 'x' : '', e.dir === 'out' ? e.no || 'x' : '', e.party, V('paper.formats')[e.kind], [e.subject, e.place, said(e.body), e.decisions && `${V('f.decisions')}: ${e.decisions}`].filter(Boolean).join('\n')]), ...b.auto.map(e => [e.at, '', '', '', V('paper.formats')[e.src], src(e)])].sort((x, y) => new Date(x[0]) - new Date(y[0]));
  paper(`<h1>${P('book')}</h1>${drill()}${rowsOf([['name', D.name], ['destination', [m.country, m.place].filter(Boolean).join(', ')], ['dates', `${m.from} – ${m.to || ''}`]])}
    <h2>${P('team')}</h2><table><thead><tr><th>${P('expert')}</th><th>${P('role')}</th></tr></thead><tbody>${b.team.map(x => `<tr><td>${esc(x.name)}</td><td>${esc(T('mis.roles')[x.post] || x.post || '')}</td></tr>`).join('')}</tbody></table>
    <h2>${P('actions')}</h2><table class="book"><thead><tr>${['date', 'time', 'in', 'out', 'with', 'format', 'content'].map(k => `<th>${P(k)}</th>`).join('')}</tr></thead><tbody>${rows.map(([x, ...r]) => `<tr><td>${esc(dayOf(x))}</td><td>${esc(hm(x))}</td>${r.map(v => `<td class="pre">${esc(v)}</td>`).join('')}</tr>`).join('')}</tbody></table><p>${P('printed', { at: clock(now()), by: access.name })}</p>`);
}
const move = n => { day = shift(D.day, n); if (day >= D.today) day = ''; return load(); };

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), incident: newIncident, add: b => edit(...b.dataset.id.split('_')), edit: b => { const e = one(b.dataset.id); edit(e.kind, e.dir, e); }, task: b => task(one(b.dataset.id)),
  old: b => direct(b, () => old(one(b.dataset.id))), prev: b => direct(b, () => move(-1)), next: b => direct(b, () => move(1)), clear: b => { find = ''; direct(b, load); },
  copy: b => direct(b, async () => { await navigator.clipboard.writeText(`${nice(D.day)}\n\n${summary()}`); toast(V('copied')); }),
  note: b => act(b.dataset.id, 'note', V('inc.add'), T('save')), told: b => act(b.dataset.id, 'told', V('inc.told'), V('inc.toldGo'), false, V('inc.toldNote')), closeInc: b => act(b.dataset.id, 'closed', V('inc.close'), V('inc.close')), reopen: b => act(b.dataset.id, 'reopened', V('inc.reopen'), V('inc.reopen')),
  remove: b => { const e = one(b.dataset.id); form(V('removeSure'), `<p><b>${esc(e.subject || kindName(e))}</b></p><p>${s('removeText')}</p>`, V('remove'), async () => { await api.event.save(route().id, e.id, e.version, { active: false }); await saved(); }, 'c'); },
  form: b => incForm(inc(b.dataset.id)), report: b => printIncident(inc(b.dataset.id)), accident: b => printAccident(inc(b.dataset.id)), minutes: b => printMeeting(one(b.dataset.id)), book: b => direct(b, printBook),
  topics: () => { const x = $('dform').querySelector('[name=body]'); x.value = [x.value.trimEnd(), ...V('topics')].filter(Boolean).join('\n'); x.rows = 14; x.focus(); },
  menu: b => { const box = b.nextElementSibling, open = box.hidden; closeMenus(); box.hidden = !open; b.setAttribute('aria-expanded', open); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (!b) { if (!e.target.closest('.menu')) closeMenus(); return; } if (b.dataset.do !== 'menu') closeMenus(); DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('submit', e => { if (e.target.id !== 'search') return; e.preventDefault(); find = new FormData(e.target).get('find').trim(); document.activeElement.blur(); load().catch(x => toast(errT(x))); });
addEventListener('change', e => { if (e.target.name !== 'day' || !e.target.value) return; day = e.target.value >= D.today ? '' : e.target.value; load().catch(x => toast(errT(x))); });
addEventListener('hashchange', () => { day = find = ''; if (team) load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet); document.addEventListener('visibilitychange', quiet);
setInterval(quiet, POLL);
start();
})();
