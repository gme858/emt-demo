/* Mokymai: nario kursai, kas ką baigė ir kursų kūrimas.
   Teises ir taisykles tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. Teisingų atsakymų į klausimus narys negauna.
   Adresai: #mano, #k/<kursas>, #m/<programa> (narys), #baige, #programos, #p/<programa>, #kursai, #r/<kursas> (instruktorius), #grupes, #g/<grupė> (grupes.js),
   kvietimai į mokymus – kvietimai.js. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS, GP = window.GRUPES, M = 'mok';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), I = (key, v) => T('mok.' + key, v), k = (key, v) => esc(I(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
/* mine – paties žmogaus kursai, D – instruktoriaus sąrašas (null, jei teisės nėra); picked ir wrong – klausimų atsakymai pagal dalį */
let access = null, team = null, mine = null, progs = [], D = null, picked = {}, wrong = {};
const route = () => { const [what, id = ''] = decodeURIComponent(location.hash.slice(1)).split('/'); return { what: what || (D && !mine.length && !KV.any() ? 'baige' : 'mano'), id }; };
const edit = () => D?.level >= 2;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || ISJUNGTA(team, M)) return location.replace('app');
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() { [mine, progs, D] = await Promise.all([api.training.mine(), api.training.programs(), team.levels[M] >= 1 ? api.training.state(team.id) : null, team.levels[M] >= 1 ? GP.load({ team: team.id, cards: false, toast, quiet, saved: async text => { await load(); toast(text); } }) : null, KV.load(team.id, team.levels[M])]); draw(); }
/* grįžus į langą parodomi pakeitimai, bet nepertraukiamas atsakinėjimas */
const quiet = () => { if (mine && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

function shell(body, tab) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${D ? link('app#darbai', T('work')) : ''}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === M)).join('')}</nav></div></div>
    <h1>${esc(T('modules')[M][0])}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${D ? `<nav class="tabs" aria-label="${esc(T('modules')[M][0])}">${Object.entries(I('tabs')).filter(([id]) => id !== 'sveciai' || D.level === 3).map(([id, name]) => link('#' + id, name, id === tab)).join('')}</nav>` : ''}${body}</main>`;
}
const btn = (what, name, cls = '', id = '', label = '') => `<button class="b ${cls}" data-do="${what}"${id ? ` data-id="${esc(id)}"` : ''} data-key="${what}${esc(id)}"${label ? ` aria-label="${esc(name)}: ${esc(label)}"` : ''}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`, back = tab => `<a class="back" href="#${tab}">← ${esc(I('all')[tab])}</a>`;
const head = (name, buttons = '', note = '') => `<div class="row head"><div class="grow"><h2>${esc(name)}</h2>${note ? `<p class="mut">${esc(note)}</p>` : ''}</div>${buttons}</div>`;
const VIEWS = { mano: drawMine, k: drawCourse, baige: drawWho, kursai: drawList, r: drawEdit, m: drawMyProg, programos: drawProgs, p: drawProg, grupes: () => shell(GP.listPage(), 'grupes'), g: () => shell(GP.onePage(route().id), 'grupes'),
  i: () => shell(KV.myPage(route().id), 'mano'), kvietimai: () => shell(KV.listPage(), 'kvietimai'), v: () => shell(KV.onePage(route().id), 'kvietimai'), sveciai: () => D.level === 3 ? shell(KV.guestPage(), 'sveciai') : drawMine() };
function draw() {
  const { what } = route(), focus = document.activeElement?.dataset?.key; (!D && !['mano', 'k', 'm', 'i'].includes(what) ? drawMine : VIEWS[what] || drawMine)();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}

/* ---------- narys ---------- */
const real = c => c.parts.filter(p => p.kind !== 'video'), doneN = c => real(c).filter(p => p.done).length;
/* reikia: privalomas ir dar negalioja; kol senas baigimas galioja, kartoti galima, bet neskubinama */
const dead = c => c.pass?.until && c.pass.until < c.today, fresh = c => c.proof && c.open, cert = c => fresh(c) && c.cert?.kept ? null : c.cert,
/* fresh – baigimui reikia (naujo) pažymėjimo; cert – pažymėjimas, kuris dabar svarbus, ne ankstesnio baigimo */
  need = c => c.must && c.open && (!c.pass || dead(c)) && !(fresh(c) && cert(c)?.status === 'sent'), late = c => !c.pass && c.due && c.due < c.today;
const passText = p => p.until ? I('valid', { date: p.until }) : I('forever');
function stateTag(c) {
  const s = cert(c)?.status; if (s === 'back') return tag(I('certBackTag')); if (s === 'sent' && fresh(c)) return tag(I('certSentTag'), 'soon');
  if (dead(c)) return tag(I('expired', { date: c.pass.until }), c.must ? '' : 'soon');
  if (c.pass) return tag(c.open ? I('renew') : I('done'), c.open ? 'soon' : 'good');
  return !c.must ? '' : late(c) ? tag(I('late', { date: c.due })) : tag(I('until', { date: c.due }), 'soon');
}
const mineRow = c => `<a class="li go" href="#k/${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${esc([c.open && doneN(c) ? I('partsN', { n: doneN(c), all: real(c).length }) : '', c.about].filter(Boolean).join(' · '))}</span></span>${stateTag(c)}</a>`;
const partState = p => I({ live: 'liveDone', quiz: 'quizDone', link: 'linkDone', meet: 'meetDone' }[p.kind] || 'readDone');
/* seminaras: nuoroda rodoma tik nuo https, tai patikrina ir duomenų bazė */
const liveText = p => [p.at ? L.show(p.at, L.HOME) : I('noDate'), p.place && I('place', { place: p.place }), p.host && I('host', { name: p.host })].filter(Boolean).join(' · ');
const joinLink = p => /^https:\/\//.test(p.url || '') ? `<a class="b p go" href="${esc(p.url)}" target="_blank" rel="noopener noreferrer">${k('join')}</a>` : `<span class="mut">${k('noUrl')}</span>`;
const goingBtn = p => p.going ? `<span class="tag good">${k('goingYes')}</span>${btn('going', I('goingNo'), 't', p.id)}` : btn('going', I('going'), '', p.id);
function drawMine() {
  const todo = mine.filter(need).sort((a, b) => (a.due || '9') < (b.due || '9') ? -1 : 1), first = todo[0], must = mine.filter(c => c.must), rest = mine.filter(c => !c.must && !c.pass), got = mine.filter(c => c.pass);
  const lives = mine.filter(c => c.open).flatMap(c => c.parts.filter(p => (p.kind === 'live' || p.kind === 'meet' && p.at) && !p.done && +new Date(p.at) > Date.now() - 2 * 36e5).map(p => ({ ...p, course: c.title }))).sort((a, b) => a.at < b.at ? -1 : 1);
  const over = first && (late(first) || dead(first)), when = first && (dead(first) ? first.pass.until : first.due);
  shell(`<div class="narrow">${first ? `<section class="box hero${over ? ' late' : ''}"><h2>${k(over ? 'heroLate' : 'hero', { date: when, name: first.title })}</h2>${first.reminded ? `<p><b>${k('heroReminder')}</b></p>` : ''}${todo.length > 1 ? `<p>${k('heroMore', { n: todo.length })}</p>` : ''}<a class="b p" href="#k/${esc(first.id)}">${k(doneN(first) ? 'go' : 'start')}</a></section>`
      : must.length ? `<section class="box hero"><h2>${k('fine')}</h2><p>${k('fineText')}</p></section>` : ''}
    ${KV.mineBox()}${progs.length ? `<section class="box"><h3>${k('mine')}</h3>${progs.map(g => { const n = inProg(g).filter(valid).length, all = g.items.length; return `<a class="li go" href="#m/${esc(g.id)}" data-key="m${esc(g.id)}"><span class="grow"><b>${esc(g.title)}</b><span class="mut">${esc([I('progN', { n, all }), g.months && repeatText(g.months)].filter(Boolean).join(' · '))}</span></span>${progTag(g, n >= all, inProg(g)[0]?.today)}</a>`; }).join('')}</section>` : ''}
    <section class="box"><h3>${k('must')}</h3>${must.map(mineRow).join('') || `<p class="mut">${k('mustNone')}</p>`}</section>
    ${lives.length ? `<section class="box"><h3>${k('live')}</h3>${lives.map(p => `<div class="li"><span class="grow"><b>${esc(p.title)}</b><span class="mut">${esc(liveText(p))}</span><span class="mut">${esc(p.course)}</span></span>${p.kind === 'live' ? joinLink(p) : ''}${goingBtn(p)}</div>`).join('')}</section>` : ''}
    <section class="box"><h3>${k('library')}</h3><p class="mut">${k(rest.length ? 'libraryText' : 'libraryNone')}</p>${rest.map(mineRow).join('')}</section>
    ${got.length ? `<section class="box"><h3>${k('passes')}</h3>${got.map(c => `<a class="li go" href="#k/${esc(c.id)}" data-key="g${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${k('doneAt', { date: c.pass.at })}</span></span>${tag(dead(c) ? I('expired', { date: c.pass.until }) : passText(c.pass), dead(c) ? '' : 'good')}</a>`).join('')}</section>` : ''}</div>`, 'mano');
}
/* programa: paties žmogaus kursai iš eilės */
const inProg = g => g.items.map(id => mine.find(c => c.id === id)).filter(Boolean), valid = c => c.pass && !dead(c);
const repeatText = n => I('repeatOf')[n ?? ''] || I('repeatN', { n });
const progTag = (g, ok, today) => ok ? tag(I('progDone'), 'good') : g.due ? g.due < today ? tag(I('late', { date: g.due })) : tag(I('until', { date: g.due }), 'soon') : '';
const barOf = (n, all) => `<div class="bar" aria-hidden="true">${Array.from({ length: all }, (_, i) => `<i${i < n ? ' class="was"' : ''}></i>`).join('')}</div>`;
function drawMyProg() {
  const g = progs.find(x => x.id === route().id); if (!g) return shell(`${back('mano')}<p class="box">${k('gone')}</p>`, 'mano');
  const list = inProg(g), n = list.filter(valid).length;
  shell(`<div class="narrow">${back('mano')}${head(g.title, progTag(g, n >= list.length, list[0]?.today), g.about)}<section class="box count"><p>${esc([I('progN', { n, all: list.length }), repeatText(g.months)].join(' · '))}</p>${barOf(n, list.length)}<p class="mut" style="margin-top:12px">${k('progText')}</p></section>
    <section class="box"><h3>${k('progCourses')}</h3>${list.map(mineRow).join('')}</section></div>`, 'mano');
}
/* paprastas tekstas: „## “ – paantraštė, „- “ – sąrašas */
function rich(text) {
  let out = '', list = false; const end = () => { if (list) out += '</ul>'; list = false; };
  for (const x of text.split(/\r?\n/)) { const s = x.trim(); if (/^- /.test(s)) { if (!list) out += '<ul>'; list = true; out += `<li>${esc(s.slice(2))}</li>`; continue; } end(); if (s) out += /^## /.test(s) ? `<h4>${esc(s.slice(3))}</h4>` : `<p>${esc(s)}</p>`; }
  end(); return `<div class="rich">${out}</div>`;
}
function quizBody(p, c) {
  const a = picked[p.id] || [], bad = wrong[p.id] || [];
  return `<form class="quiz" data-quiz="${esc(p.id)}" novalidate>${p.items.map((q, i) => `<fieldset class="pick${bad.includes(i) ? ' bad' : ''}"><legend>${i + 1}. ${esc(q.q)}${bad.includes(i) ? ` ${tag(I('wrong'))}` : ''}</legend>${q.a.map((x, n) => `<label><input type="radio" name="q${i}" value="${n}"${a[i] === n ? ' checked' : ''}><span>${esc(x)}</span></label>`).join('')}</fieldset>`).join('')}
    <p class="tip warn" role="alert" style="margin:0" data-err${bad.length ? '' : ' hidden'}>${bad.length ? k('wrongN', { n: bad.length }) : ''}</p><div><button class="b p" data-key="quiz${esc(p.id)}">${k('check')}</button></div></form>`;
}
const soonAt = p => +new Date(p.at) > Date.now();
function partBox(p, n, c) {
  const on = c.open && !p.done, soon = p.kind === 'live' && soonAt(p);
  const body = p.kind === 'file' ? `<div class="row">${btn('file', I('open'), on ? 'p' : '', p.id, p.title)}${on ? btn('mark', I('read'), '', p.id, p.title) : ''}</div>`
    : p.kind === 'live' ? `<p>${esc(liveText(p))}</p>${on ? `<div class="row">${joinLink(p)}${soon ? goingBtn(p) : btn('mark', I('attended'), '', p.id, p.title)}</div>${soon ? `<p class="mut">${k('beforeLive')}</p>` : ''}` : ''}`
    : p.kind === 'text' ? `${rich(p.text)}${on ? `<div class="row">${btn('mark', I('read'), 'p', p.id, p.title)}</div>` : ''}`
    : p.kind === 'link' ? `${on ? `<p class="mut">${k(fresh(c) ? 'linkProof' : 'linkText')}</p>` : ''}<div class="row"><a class="b go${on ? ' p' : ''}" href="${esc(p.url)}" target="_blank" rel="noopener noreferrer">${k('linkOpen')}</a>${on && !fresh(c) ? btn('mark', I('linkMark'), '', p.id, p.title) : ''}</div>`
    : p.kind === 'meet' ? `<p>${esc(liveText(p))}</p>${on ? `${!p.at || soonAt(p) ? `<div class="row">${goingBtn(p)}</div>` : ''}<p class="mut">${k('meetText')}</p>` : ''}`
    : p.kind === 'quiz' ? (on ? quizBody(p, c) : '') : `<div class="hole">${k('video')}</div>`;
  return `<section class="box part2"><div class="row"><span class="no${p.done ? ' ok' : ''}" aria-hidden="true">${p.done ? '✓' : n}</span><h3 class="grow">${esc(p.title)}</h3>${p.done ? tag(partState(p), 'good') : `<span class="mut">${esc(I('kinds')[p.kind])}</span>`}</div>${body}</section>`;
}
/* baigimo pažymėjimas: paskutinis žingsnis arba priedas prie jau baigto kurso */
function certBox(c, n) {
  const x = cert(c), f = fresh(c), s = x?.status; if (!f && !c.pass) return '';
  const what = s === 'ok' ? '' : `<p${s === 'back' ? ' class="tip warn" style="margin:0"' : ''}>${k(s === 'back' ? 'certBack' : s === 'sent' ? f ? 'certSent' : 'certSentKept' : f ? 'certNeed' : 'certMay', { note: x?.note })}</p>`;
  return `<section class="box part2"><div class="row"><span class="no${s === 'ok' ? ' ok' : ''}" aria-hidden="true">${s === 'ok' ? '✓' : f ? n : '+'}</span><h3 class="grow">${k('cert')}</h3>${s === 'ok' ? tag(I('certOk'), 'good') : s === 'sent' ? tag(I('certSentTag'), 'soon') : ''}</div>${what}${x ? `<p class="mut">${k('certFile', { name: x.name })}</p>` : ''}${s === 'ok' ? '' : `<div class="row">${btn('certSend', I(s === 'sent' ? 'certSwap' : 'certAdd'), f && s !== 'sent' ? 'p' : '', c.id)}</div>`}</section>`;
}
function certForm(c) {
  form(I('certAdd'), `${fresh(c) ? `${field('at', I('certAt'), '', `type="date" max="${c.today}"`)}${help(I('certAtHelp'))}` : ''}${certFile()}`, I('certGo'), async d => {
    const at = d.get('at') || null; if (fresh(c) && !at) return T('errors.need_cert_date');
    return sendCert(d, (name, data) => done(I('certGone'), 'proofSend', c.id, at, name, data));
  });
}
const certFile = () => `<label>${k('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept=".pdf,.jpg,.jpeg,.png"></label>${help(I('certHelp'))}`;
async function sendCert(d, go) {
  const f = d.get('file'); if (!f?.size) return T('errors.need_file'); if (f.size > 5242880) return T('errors.big_file');
  try { await go(f.name, await read(f)); } catch (e) { if (e.code === 'bad_file') return T('errors.proof_type'); throw e; }
}
function drawCourse() {
  const c = mine.find(x => x.id === route().id); if (!c) return shell(`${back('mano')}<p class="box">${k('gone')}</p>`, 'mano');
  const f = fresh(c), all = [...real(c), ...f ? [{ kind: 'cert', done: cert(c)?.status === 'ok' }] : []], n = all.filter(p => p.done).length, lone = all.filter(p => !p.done).map(p => p.kind);
  const top = c.pass && !c.open ? `<section class="box can yes"><h3>${k(c.pass.until ? 'finishedUntil' : 'finished', { date: c.pass.until })}</h3>${c.pass.by ? `<p>${k('by', { name: c.pass.by })}</p>` : ''}</section>` : `<section class="box count">${c.pass ? `<p><b>${k(dead(c) ? 'expiredText' : 'renewText', { date: c.pass.until })}</b></p>` : ''}<p>${k('progress', { n, all: all.length })} ${k(lone.length && lone.every(x => x === 'meet') ? 'waiting' : lone.join() === 'cert' && cert(c)?.status === 'sent' ? 'certWait' : 'needed')}</p><div class="bar" aria-hidden="true">${all.map(p => `<i${p.done ? ' class="was"' : ''}></i>`).join('')}</div>${n === all.length ? `<p style="margin-top:14px">${btn('finish', I('finish'), 'p', all[0].id)}</p>` : ''}</section>`;
  shell(`<div class="narrow">${back('mano')}${head(c.title, stateTag(c), [c.about, c.hours && I('hoursN', { n: c.hours })].filter(Boolean).join(' · '))}${top}${c.parts.map((p, i) => partBox(p, i + 1, c)).join('')}${certBox(c, c.parts.length + 1)}</div>`, 'mano');
}
async function mark(id, answers) {
  const r = await api.training.mark(id, answers); wrong[id] = r.wrong || [];
  if (r.done) toast(r.until ? I('finishedUntil', { date: r.until }) : I('finished'));
  await load(); if (r.done) scrollTo({ top: 0, behavior: matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth' });
}

/* ---------- kas baigė ---------- */
const course = id => D.list.find(c => c.id === id), passed = x => x.at && !(x.until && x.until < D.today), left = c => c.people.filter(x => x.own && !passed(x)), own = c => c.people.filter(x => x.own);
const roleOf = x => x.role ? T('mis.roles')[x.role] || x.role : I('cand');
const bar = c => { const all = own(c).length || 1, n = own(c).length - left(c).length; return `<div class="bar" aria-hidden="true">${n ? `<i class="was" style="flex:${n}"></i>` : ''}${n < all ? `<i style="flex:${all - n}"></i>` : ''}</div>`; };
function leftRow(x, c) {
  const all = real(c).length;
  return `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc(roleOf(x))}</span></span>${x.cert?.status === 'sent' ? tag(I('certSentTag'), 'soon') : x.at ? tag(I('expired', { date: x.until })) : tag(!x.account ? I('noAccount') : x.part ? I('partsN', { n: x.part, all }) : I('notStarted'), x.part ? 'soon' : 'none')}</div>`;
}
/* ar šiandien jau priminta */
const remindedNow = c => c.reminded && new Date(c.reminded).toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' }) >= D.today;
const remindBox = c => !left(c).some(x => x.account) ? '' : remindedNow(c) ? tag(I('remindedAt', { date: L.show(c.reminded, L.HOME) }), 'none') : edit() ? btn('remind', I('remind'), '', c.id, c.title) : '';
/* pažymėjimai, kuriuos reikia patikrinti: viename kurse arba visuose */
function certsBox(list) {
  const rows = edit() ? list.flatMap(c => c.people.filter(x => x.cert?.status === 'sent').map(x => ({ c, x }))) : []; if (!rows.length) return '';
  return `<section class="box hero"><h3>${k('certsWait')}: ${rows.length}</h3><p class="mut">${k('certsText')}</p>${rows.map(({ c, x }) => `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc([route().what === 'r' ? roleOf(x) : c.title, I('certDate', { date: x.cert.got })].join(' · '))}</span></span>${btn('certOpen', I('open'), '', x.cert.id, x.name)}${btn('certYes', I('certYes'), 'p', x.cert.id, x.name)}${btn('certNo', I('certNo'), 'bad', x.cert.id, x.name)}</div>`).join('')}</section>`;
}
function drawWho() {
  const list = D.list.filter(c => c.state === 'open' && c.must).sort((a, b) => a.due < b.due ? -1 : 1);
  const programs = D.programs.filter(g => g.state === 'open' && g.must);
  shell(`${certsBox(D.list)}${head(I('whoTitle'))}${programs.map(progPeople).join('')}${list.map(c => { const l = left(c), over = c.due < D.today && l.length; return `<section class="box count"><div class="row"><div class="grow"><h3><a class="back" href="#r/${esc(c.id)}">${esc(c.title)}</a></h3><p class="mut">${esc([I('who')[c.who], I('due', { date: c.due })].join(' · '))}</p></div>${over ? tag(I('late', { date: c.due })) : ''}<b>${k('of', { n: own(c).length - l.length, all: own(c).length })}</b></div>${bar(c)}
    ${!own(c).length ? `<p class="mut" style="margin-top:14px">${k('noneIn')}</p>` : l.length ? `<div class="row" style="margin-top:16px"><h4 class="grow" style="margin:0">${k('left')}: ${l.length}</h4>${remindBox(c)}</div>${l.map(x => leftRow(x, c)).join('')}` : `<p style="margin-top:14px">${k('leftNone')}</p>`}</section>`; }).join('') || (programs.length ? '' : `<p class="box">${k('whoNone')}</p>`)}`, 'baige');
}

/* ---------- kursai ---------- */
const stTag = c => tag(I(c.items ? 'progStates' : 'states')[c.state], c.state === 'open' ? 'good' : c.state === 'draft' ? 'soon' : 'none');
const monthsText = n => I('monthsOf')[n ?? ''] || I('monthsN', { n });
function drawList() {
  const list = D.list.filter(c => !c.call); /* kvietimo mokymai rodomi prie kvietimo */
  shell(`${head(I('tabs').kursai, edit() ? btn('courseNew', I('newCourse'), 'p') : '')}${list.length ? `<section class="box">${list.map(c => `<a class="li go" href="#r/${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${esc([I('who')[c.who], c.must && I('mustTag'), c.due && I('until', { date: c.due }), c.state !== 'draft' && I('of', { n: own(c).length - left(c).length, all: own(c).length })].filter(Boolean).join(' · '))}</span></span>${stTag(c)}</a>`).join('')}</section>` : `<p class="box">${k(edit() ? 'none' : 'noneSee')}</p>`}`, 'kursai');
}
const partNote = p => [I('kinds')[p.kind], p.file, ['live', 'meet'].includes(p.kind) && liveText(p), ['live', 'meet'].includes(p.kind) && I('goingN', { n: p.going }), p.items && I('questionsN', { n: p.items.length })].filter(Boolean).join(' · ');
const certOf = (x, c, on) => x.cert?.status === 'ok' ? on ? btn('certOpen', I('certShort'), '', x.cert.id, x.name) : `<span class="mut">${k('certHas')}</span>` : x.cert ? '' : `${c.proof ? tag(I('certNone'), 'soon') : ''}${on ? btn('certPut', I('certAttach'), '', x.last, x.name) : ''}`;
function drawEdit() {
  const c = course(route().id); if (!c) return shell(`${back('kursai')}<p class="box">${k('gone')}</p>`, 'kursai');
  const on = edit(), ok = c.people.filter(passed);
  shell(`${back('kursai')}${head(c.title, `${stTag(c)}${on ? btn('courseEdit', I('edit'), '', c.id) : ''}`, c.about)}
    ${on && c.state !== 'open' ? `<div class="row">${btn('publish', I('publish'), 'p', c.id)}</div>` : on ? `<p class="mut">${k('live2')}</p>` : ''}
    ${certsBox([c])}<section class="box"><h3>${k('content')}</h3>${c.parts.map((p, i) => `<div class="li"><span class="no" aria-hidden="true">${i + 1}</span><span class="grow"><b>${esc(p.title)}</b><span class="mut">${esc(partNote(p))}</span></span>${p.kind === 'file' ? btn('file', I('open'), '', p.id, p.title) : ''}${on ? `${i ? btn('up', I('up'), '', p.id, p.title) : ''}${i < c.parts.length - 1 ? btn('down', I('down'), '', p.id, p.title) : ''}${btn('partEdit', I('change'), '', p.id, p.title)}${btn('partDrop', I('drop'), 'bad', p.id, p.title)}` : ''}</div>`).join('') || `<p class="mut">${k('contentNone')}</p>`}
      ${on ? `<div class="adds">${Object.entries(I('addBtn')).map(([id, name]) => `<button class="b${id === 'video' ? ' soon' : ''}" data-do="partNew" data-id="${id}" data-key="new${id}">+ ${esc(name)}</button>`).join('')}</div>` : ''}</section>
    <section class="box"><h3>${k('facts')}</h3><dl><dt>${k('forWho')}</dt><dd>${esc(I('who')[c.who])}</dd><dt>${k('isMust')}</dt><dd>${c.must ? k('until', { date: c.due }) : k('mustNo')}</dd><dt>${k('months')}</dt><dd>${esc(monthsText(c.months))}</dd>${c.hours ? `<dt>${k('hours')}</dt><dd>${esc(c.hours)}</dd>` : ''}<dt>${k('cert')}</dt><dd>${k(c.proof ? 'proofYes' : 'proofNo')}</dd></dl></section>
    ${c.state === 'draft' ? '' : `<section class="box count"><div class="row"><h3 class="grow">${k('finishedList')}</h3><b>${k('of', { n: ok.length, all: c.people.length })}</b>${on ? btn('record', I('record'), 'p', c.id) : ''}</div>${barOf(ok.length, c.people.length)}${ok.map(x => `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc(roleOf(x))}</span></span>${tag(I('doneAt', { date: x.at }), 'good')}<span class="mut">${esc([passText(x), x.by && I('by', { name: x.by })].filter(Boolean).join(' · '))}</span>${certOf(x, c, on)}${on && x.pass ? btn('undo', I('undo'), 'bad', x.pass, x.name) : ''}</div>`).join('')}
      ${left(c).length && c.must ? `<div class="row" style="margin-top:18px"><h4 class="grow" style="margin:0">${k('left')}: ${left(c).length}</h4>${c.state === 'open' ? remindBox(c) : ''}</div>${left(c).map(x => leftRow(x, c)).join('')}` : ''}</section>`}
    ${D.level === 3 && c.state === 'open' ? `<div>${btn('unpublish', I('close'), 'bad', c.id)}</div>` : ''}`, 'kursai');
}

/* ---------- programos ---------- */
const program = id => D.programs.find(g => g.id === id), counted = g => g.items.filter(id => course(id)?.state === 'open').length;
function progPeople(g) {
  const all = counted(g), ok = g.people.filter(x => x.n >= all), rest = g.people.filter(x => x.n < all);
  return `<section class="box count"><div class="row"><div class="grow"><h3>${route().what === 'p' ? k('progWho') : `<a class="back" href="#p/${esc(g.id)}">${esc(g.title)}</a>`}</h3><p class="mut">${esc([I('who')[g.who], g.due && I('due', { date: g.due }), repeatText(g.months)].filter(Boolean).join(' · '))}</p></div>${g.due < D.today && rest.length ? tag(I('late', { date: g.due })) : ''}<b>${k('of', { n: ok.length, all: g.people.length })}</b></div>${barOf(ok.length, g.people.length)}
    ${!g.people.length ? `<p class="mut" style="margin-top:14px">${k('noneIn')}</p>` : [...rest, ...ok].map(x => `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc(roleOf(x))}</span></span>${tag(I('progN', { n: x.n, all }), x.n >= all ? 'good' : x.n ? 'soon' : 'none')}</div>`).join('')}</section>`;
}
function drawProgs() {
  shell(`${head(I('tabs').programos, edit() ? btn('progNew', I('newProg'), 'p') : '')}${D.programs.length ? `<section class="box">${D.programs.map(g => `<a class="li go" href="#p/${esc(g.id)}" data-key="${esc(g.id)}"><span class="grow"><b>${esc(g.title)}</b><span class="mut">${esc([I('who')[g.who], g.must && I('progMustTag'), g.due && I('until', { date: g.due }), repeatText(g.months), KALBA.low(I('tabs').kursai) + ': ' + g.items.length].filter(Boolean).join(' · '))}</span></span>${stTag(g)}</a>`).join('')}</section>` : `<p class="box">${k('progNone')}</p>`}`, 'programos');
}
function drawProg() {
  const g = program(route().id); if (!g) return shell(`${back('programos')}<p class="box">${k('gone')}</p>`, 'programos');
  const on = edit(), more = D.list.filter(c => !c.call && !g.items.includes(c.id) && (g.state !== 'open' || c.state === 'open')), idle = g.items.map(course).filter(c => c.state !== 'open');
  shell(`${back('programos')}${head(g.title, `${stTag(g)}${on ? btn('progEdit', I('progEdit'), '', g.id) : ''}`, g.about)}
    ${on && g.state !== 'open' && g.items.length ? idle.length ? `<p class="tip">${k('progNeed', { names: idle.map(c => c.title).join(', ') })}</p>` : `<div class="row">${btn('progPublish', I('progPublish'), 'p', g.id)}</div>` : ''}
    <section class="box"><h3>${k('progCourses')}</h3>${g.items.map((id, i) => { const c = course(id); return `<div class="li"><span class="no" aria-hidden="true">${i + 1}</span><span class="grow"><b><a class="back" href="#r/${esc(id)}">${esc(c.title)}</a></b><span class="mut">${esc([c.hours && I('hoursN', { n: c.hours }), g.state === 'open' && c.state !== 'open' && I('progOut')].filter(Boolean).join(' · '))}</span></span>${c.state === 'open' ? '' : stTag(c)}${on ? `${i ? btn('itemUp', I('up'), '', id, c.title) : ''}${i < g.items.length - 1 ? btn('itemDown', I('down'), '', id, c.title) : ''}${btn('itemOut', I('takeOut'), 'bad', id, c.title)}` : ''}</div>`; }).join('') || `<p class="mut">${k('progEmpty')}</p>`}
      ${!on ? '' : more.length ? `<form class="row" id="addItem" style="margin-top:16px"><label class="grow"><span class="mut">${k('progPick')}</span><select class="f" name="course">${more.map(c => `<option value="${esc(c.id)}">${esc(c.title)}</option>`).join('')}</select></label><button class="b" data-key="addItem">${k('progAdd')}</button></form>` : `<p class="mut" style="margin-top:14px">${k('progNoMore')}</p>`}</section>
    <section class="box"><h3>${k('progFacts')}</h3><dl><dt>${k('forWho')}</dt><dd>${esc(I('who')[g.who])}</dd><dt>${k('isMust')}</dt><dd>${g.must ? k('until', { date: g.due }) : k('mustNo')}</dd><dt>${k('kind')}</dt><dd>${esc(repeatText(g.months))}</dd></dl></section>
    ${g.state === 'draft' ? '' : progPeople(g)}${D.level === 3 && g.state === 'open' ? `<div>${btn('progClose', I('progClose'), 'bad', g.id)}</div>` : ''}`, 'programos');
  if ($('addItem')) $('addItem').onsubmit = e => { e.preventDefault(); busy(e.target.querySelector('button'), setItems(g, [...g.items, new FormData(e.target).get('course')])); };
}
const progBody = (g, items) => ({ title: g.title, about: g.about, who: g.who, must: g.must, due: g.due, months: g.months, items });
const setItems = (g, items) => done('', 'program', team.id, g.id, g.version, progBody(g, items));
const moveItem = (id, by) => { const g = program(route().id), a = [...g.items], i = a.indexOf(id); [a[i], a[i + by]] = [a[i + by], a[i]]; return direct(setItems(g, a)); };

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.className = ''; });
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p', wide = false) {
  dlg.className = wide ? 'wide' : '';
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:not([type=checkbox]),select,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); if (send.disabled) return; send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const done = async (text, what, ...args) => { const r = await api.training[what](...args); await load(); if (text) toast(text); return r; };
const field = (name, label, v = '', o = '') => `<label>${esc(label)}<input class="f" name="${name}" autocomplete="off" value="${esc(v ?? '')}" ${o}></label>`, help = text => `<p class="mut" style="margin-top:-8px">${esc(text)}</p>`;
const options = (map, now) => Object.entries(map).map(([id, name]) => `<option value="${esc(id)}"${id === String(now ?? '') ? ' selected' : ''}>${esc(name)}</option>`).join('');
const proofSwitch = on => `<label class="switch"><input type="checkbox" name="proof"${on ? ' checked' : ''}><span>${k('proof')}<span class="mut">${k('proofHelp')}</span></span></label>`;
function courseForm(c) {
  const months = { ...I('monthsOf') }; if (c?.months && !months[c.months]) months[c.months] = monthsText(c.months);
  form(c ? I('edit') : I('newCourse'), `${field('title', I('title'), c?.title, 'maxlength="120"')}<label>${k('about')}<textarea class="f" name="about" maxlength="1000">${esc(c?.about)}</textarea></label>${help(I('aboutHelp'))}
    <label>${k('forWho')}<select class="f" name="who">${options(I('who'), c?.who || 'all')}</select></label>
    <label class="switch"><input type="checkbox" name="must"${c?.must ? ' checked' : ''}><span>${k('isMust')}<span class="mut">${k('mustHelp')}</span></span></label><div id="due"${c?.must ? '' : ' hidden'}>${field('due', I('dueBy'), c?.due, 'type="date"')}</div>
    ${field('hours', I('hours'), c?.hours, 'type="number" inputmode="decimal" min="0.5" max="999" step="0.5"')}${help(I('hoursHelp'))}<label>${k('months')}<select class="f" name="months">${['', ...Object.keys(months).filter(Boolean)].map(id => `<option value="${id}"${id === String(c ? c.months ?? '' : 12) ? ' selected' : ''}>${esc(months[id])}</option>`).join('')}</select></label>${proofSwitch(c?.proof)}`, T('save'), async d => {
    const p = { title: d.get('title').trim(), about: d.get('about').trim(), who: d.get('who'), must: d.has('must'), due: d.get('due') || null, months: +d.get('months') || null, hours: +d.get('hours') || null, proof: d.has('proof') };
    if (!p.title) return T('errors.need_title'); if (p.must && !p.due) return T('errors.need_due');
    const id = await done(c ? T('saved') : I('made'), 'save', team.id, c?.id ?? null, c?.version ?? null, p); if (!c) location.hash = 'r/' + id;
  });
  $('dform').must.onchange = e => { $('due').hidden = !e.target.checked; };
}
function progForm(g) {
  const kinds = { ...I('repeatOf') }; if (g?.months && !kinds[g.months]) kinds[g.months] = repeatText(g.months);
  form(g ? I('progEdit') : I('newProg'), `${field('title', I('title'), g?.title, 'maxlength="120"')}<label>${k('about')}<textarea class="f" name="about" maxlength="1000">${esc(g?.about)}</textarea></label>
    <label>${k('forWho')}<select class="f" name="who">${options(I('who'), g?.who || 'all')}</select></label>
    <label class="switch"><input type="checkbox" name="must"${g?.must ? ' checked' : ''}><span>${k('isMust')}<span class="mut">${k('progMustHelp')}</span></span></label><div id="due"${g?.must ? '' : ' hidden'}>${field('due', I('dueBy'), g?.due, 'type="date"')}</div>
    <label>${k('kind')}<select class="f" name="months">${['', ...Object.keys(kinds).filter(Boolean)].map(id => `<option value="${id}"${id === String(g?.months ?? '') ? ' selected' : ''}>${esc(kinds[id])}</option>`).join('')}</select></label>${help(I('repeatHelp'))}`, T('save'), async d => {
    const p = { title: d.get('title').trim(), about: d.get('about').trim(), who: d.get('who'), must: d.has('must'), due: d.get('due') || null, months: +d.get('months') || null, items: g?.items || [] };
    if (!p.title) return T('errors.need_title'); if (p.must && !p.due) return T('errors.need_due');
    const id = await done(g ? T('saved') : I('progMade'), 'program', team.id, g?.id ?? null, g?.version ?? null, p); if (!g) location.hash = 'p/' + id;
  });
  $('dform').must.onchange = e => { $('due').hidden = !e.target.checked; };
}
/* kas baigė: pirma tie, kurie dar nebaigė */
function recordForm(c) {
  const list = [...c.people.filter(x => !passed(x)), ...c.people.filter(passed)];
  if (!list.length) return toast(I('recordNone'));
  form(I('record'), `<p>${k('recordText')}</p>${field('at', I('recordAt'), D.today, `type="date" max="${D.today}"`)}<div><button type="button" class="b" data-do="tickAll">${k('recordAll')}</button></div><div class="ticks">${list.map(x => `<label class="switch"><input type="checkbox" name="who" value="${esc(x.id)}"><span>${esc(x.name)}<span class="mut">${esc([roleOf(x), x.at && I('doneAt', { date: x.at })].filter(Boolean).join(' · '))}</span></span></label>`).join('')}</div>`, T('save'), async d => {
    const who = d.getAll('who'); if (!who.length) return T('errors.record_who'); if (!d.get('at')) return T('errors.record_date');
    await done(I('recorded', { n: who.length }), 'record', c.id, who, d.get('at'));
  });
}
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });

/* klausimų sąrašas kuriamas čia pat; items – [{ q, a: [...], ok }] */
let items = [];
const quizEdit = () => `<div id="qs" class="step">${items.map((x, i) => `<fieldset class="qe"><legend>${k('question', { n: i + 1 })}</legend><input class="f" data-q="${i}" maxlength="500" autocomplete="off" aria-label="${k('question', { n: i + 1 })}" value="${esc(x.q)}"><p class="mut">${k('answers')}</p>
  ${x.a.map((v, n) => `<div class="qa"><input type="radio" name="ok${i}" data-ok="${i}/${n}" aria-label="${k('right', { n: n + 1 })}"${x.ok === n ? ' checked' : ''}><input class="f" data-a="${i}/${n}" maxlength="300" autocomplete="off" aria-label="${k('answer', { n: n + 1 })}" value="${esc(v)}"></div>`).join('')}
  <div class="row">${x.a.length < 6 ? `<button type="button" class="b" data-do="addAnswer" data-id="${i}">${k('addAnswer')}</button>` : ''}${items.length > 1 ? `<button type="button" class="b bad" data-do="dropQuestion" data-id="${i}">${k('dropQuestion')}</button>` : ''}</div></fieldset>`).join('')}<div><button type="button" class="b" data-do="addQuestion">${k('addQuestion')}</button></div></div>`;
const redo = focus => { $('qs').outerHTML = quizEdit(); document.querySelector(focus)?.focus(); };
const blank = () => ({ q: '', a: ['', ''], ok: null });
function partForm(kind, p) {
  const c = course(route().id); items = kind === 'quiz' ? (p?.items || [blank()]).map(x => ({ q: x.q, a: [...x.a], ok: x.ok })) : [];
  const body = { file: () => `<label>${k(p ? 'fileNew' : 'file')}<input class="f" style="padding-top:10px" type="file" name="file" accept=".pdf,.jpg,.jpeg,.png,.docx,.xlsx,.pptx"></label>${help(I('fileHelp'))}`,
    text: () => `<label>${k('textIn')}<textarea class="f" name="text" rows="12" maxlength="20000">${esc(p?.text)}</textarea></label>${help(I('textHelp'))}`,
    link: () => `${field('url', I('linkUrl'), p?.url, 'type="url" inputmode="url" maxlength="500" placeholder="https://"')}${help(I('linkHelp'))}${proofSwitch(p ? c.proof : true)}`,
    meet: () => `${field('at', I('at'), p?.at ? L.toField(p.at, L.HOME) : '', 'type="datetime-local"')}${field('place', I('placeIn'), p?.place, 'maxlength="300"')}${field('host', I('hostBy'), p?.host, 'maxlength="120"')}${help(I('meetHelp'))}`,
    live: () => `${field('at', I('at'), p ? L.toField(p.at, L.HOME) : '', 'type="datetime-local"')}${field('host', I('hostBy'), p?.host, 'maxlength="120"')}${field('url', I('url'), p?.url, 'type="url" inputmode="url" maxlength="500" placeholder="https://"')}${help(I('urlHelp'))}`,
    quiz: quizEdit, video: () => `<p class="tip" style="margin:0">${k('videoHelp')}</p>` }[kind]();
  form(I(p ? 'partTitle' : 'addTitle')[kind], `${field('title', I('title'), p?.title ?? (kind === 'quiz' ? I('quizTitle') : ''), 'maxlength="120"')}${body}`, p ? T('save') : I('add'), async d => {
    const f = d.get('file'), out = { kind, title: d.get('title').trim() }; let name = '', data = '';
    if (!out.title) return T('errors.need_title');
    if (kind === 'file') { if (!p && !f?.size) return T('errors.need_file'); if (f?.size > 5242880) return T('errors.big_file'); if (f?.size) { name = f.name; data = await read(f); } }
    if (kind === 'text') { out.text = d.get('text').trim(); if (!out.text) return T('errors.need_text'); }
    if (kind === 'link') { out.url = d.get('url').trim(); if (!out.url) return T('errors.bad_url'); }
    if (kind === 'meet') Object.assign(out, { at: d.get('at') ? L.fromField(d.get('at'), L.HOME) : null, place: d.get('place').trim(), host: d.get('host').trim() });
    if (kind === 'live') { if (!d.get('at')) return T('errors.need_time'); Object.assign(out, { at: L.fromField(d.get('at'), L.HOME), host: d.get('host').trim(), url: d.get('url').trim() }); }
    if (kind === 'quiz') {
      /* tušti atsakymai praleidžiami, teisingo numeris perskaičiuojamas */
      out.items = items.map(x => { const a = x.a.map(v => v.trim()); return { q: x.q.trim(), a: a.filter(Boolean), ok: x.ok === null || !a[x.ok] ? null : a.slice(0, x.ok).filter(Boolean).length }; });
      if (out.items.some(x => !x.q || x.a.length < 2 || x.ok === null)) return T('errors.need_items');
    }
    /* nustatymas priklauso visam kursui, todėl įrašomas atskirai; versija imama naujausia */
    await done(T('saved'), 'part', c.id, p?.id ?? null, p?.version ?? null, out, name, data);
    const now = course(c.id); if (kind === 'link' && d.has('proof') !== now.proof) await done('', 'save', team.id, now.id, now.version, { title: now.title, about: now.about, who: now.who, must: now.must, due: now.due, months: now.months, hours: now.hours, proof: d.has('proof') });
  }, 'p', kind === 'quiz' || kind === 'text');
}
function publish(c) {
  if (!real(c).length) return toast(T('errors.training_empty'));
  const who = KALBA.low(I('who')[c.who]);
  form(I('publishSure', { name: c.title }), `<p>${!c.must ? k(c.who === 'cand' ? 'publishFree' : 'publishAll', { who }) : k('publishMust', { who, n: c.aud, date: c.due })}</p>`, I('publish'), async () => { await done(I('published'), 'to', c.id, c.version, 'open'); });
}

/* ---------- veiksmai ---------- */
const part = id => (course(route().id)?.parts || []).find(p => p.id === id);
/* skirtukas atidaromas iškart paspaudus, kitaip naršyklė jį užblokuotų; „Office“ failai atsisiunčiami */
const openFile = (id, b) => kept(b, [...mine, ...(D?.list || [])].flatMap(c => c.parts).find(p => p.id === id).type, () => api.training.file(id));
async function kept(b, type, get) {
  const tab = /pdf|image/.test(type) ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const f = await get(), url = URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data), x => x.charCodeAt(0))], { type: f.type }));
    if (tab) tab.location = url; else { const a = document.createElement('a'); a.href = url; a.download = f.name; a.click(); }
    setTimeout(() => URL.revokeObjectURL(url), 60000);
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const direct = p => p.catch(e => { console.warn(e); toast(errT(e)); return load(); }).catch(e => console.warn(e));
const busy = async (b, p) => { b.disabled = true; await direct(p); b.disabled = false; };
const whose = id => { for (const c of D.list) { const x = c.people.find(x => x.cert?.id === id); if (x) return { c, x }; } };
const KV = window.KVIETIMAI({ esc, t, btn, tag, head, form, field, help, options, read, certFile, sendCert, errT, toast, edit, kept, reload: () => load() });
const DO = {
  ...KV.DO, start, out: () => api.signOut(), close: () => dlg.close(), file: openFile, mark: (id, b) => busy(b, mark(id)), finish: (id, b) => busy(b, mark(id, picked[id])),
  going: (id, b) => busy(b, done('', 'going', id, !mine.flatMap(c => c.parts).find(p => p.id === id).going)),
  remind: id => { const c = course(id); form(I('remindSure'), `<p>${k('remindText', { n: left(c).filter(x => x.account).length })}</p>`, I('remindGo'), async () => { await done(I('reminded'), 'remind', c.id, c.version); }); },
  courseNew: () => courseForm(), courseEdit: id => courseForm(course(id)), publish: id => publish(course(id)),
  unpublish: id => { const c = course(id); form(I('closeSure', { name: c.title }), `<p>${k('closeText')}</p>`, I('close'), async () => { await done(I('closed'), 'to', c.id, c.version, 'closed'); }, 'c'); },
  record: id => recordForm(course(id)), tickAll: () => { for (const x of $('dform').querySelectorAll('[name=who]')) x.checked = true; },
  undo: id => { const x = course(route().id).people.find(x => String(x.pass) === id); form(I('undoSure'), `<p>${k('undoText', { name: x.name, date: x.at })}</p>`, I('undo'), async () => { await done(I('undone'), 'unrecord', +id); }, 'c'); },
  certSend: id => certForm(mine.find(c => c.id === id)),
  certOpen: (id, b) => { const { c, x } = whose(id); return window.FAILAS(b, { title: `${x.name}: ${c.title}`, type: x.cert.type, note: I('certOpens'), get: () => api.training.proof(id) }).catch(e => { console.warn(e); toast(errT(e)); }); },
  certYes: (id, b) => { const { x } = whose(id); return busy(b, done(I('certYesDone', { name: x.name }), 'proofCheck', id, x.cert.version, true)); },
  certNo: id => { const { x } = whose(id); form(I('certNoSure', { name: x.name }), `<label>${k('certWhy')}<textarea class="f" name="note" maxlength="500"></textarea></label>${help(I('certWhyHelp'))}`, I('certNo'), async d => { const n = d.get('note').trim(); if (!n) return T('errors.proof_note'); await done(I('certNoDone'), 'proofCheck', id, x.cert.version, false, n); }, 'c'); },
  certPut: id => { const x = course(route().id).people.find(x => String(x.last) === id); form(I('certPutTitle', { name: x.name }), certFile(), I('certAttach'), d => sendCert(d, (name, data) => done(T('saved'), 'proofAdd', x.last, name, data))); },
  progNew: () => progForm(), progEdit: id => progForm(program(id)), itemUp: id => moveItem(id, -1), itemDown: id => moveItem(id, 1), itemOut: id => { const g = program(route().id); return direct(setItems(g, g.items.filter(x => x !== id))); },
  progPublish: id => { const g = program(id), n = g.aud; form(I('progPublishSure', { name: g.title }), `<p>${k('progPublishText', { who: KALBA.low(I('who')[g.who]), n })}${g.must ? ' ' + k('progPublishMust', { date: g.due }) : ''}</p>`, I('progPublish'), async () => { await done(I('progPublished'), 'programTo', g.id, g.version, 'open'); }); },
  progClose: id => { const g = program(id); form(I('progCloseSure', { name: g.title }), `<p>${k('progCloseText')}</p>`, I('progClose'), async () => { await done(I('progClosed'), 'programTo', g.id, g.version, 'closed'); }, 'c'); },
  partNew: kind => partForm(kind), partEdit: id => partForm(part(id).kind, part(id)), up: id => direct(done('', 'move', id, part(id).version, 'up')), down: id => direct(done('', 'move', id, part(id).version, 'down')),
  partDrop: id => { const p = part(id); form(I('dropSure', { name: p.title }), `<p>${k('dropText')}</p>`, I('drop'), async () => { await done(T('saved'), 'move', p.id, p.version, 'drop'); }, 'c'); },
  addQuestion: () => { items.push(blank()); redo(`[data-q="${items.length - 1}"]`); }, dropQuestion: i => { items.splice(+i, 1); redo('[data-q]'); }, addAnswer: i => { items[i].a.push(''); redo(`[data-a="${i}/${items[i].a.length - 1}"]`); },
  menu: (_, b) => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b.dataset.id, b); });
addEventListener('input', e => {
  const { q, a, ok } = e.target.dataset;
  if (q) items[q].q = e.target.value; else if (a) { const [i, n] = a.split('/'); items[i].a[n] = e.target.value; } else if (ok) { const [i, n] = ok.split('/'); items[i].ok = +n; }
  /* pasirinkti atsakymai įsimenami, kad perpiešus langą nedingtų */
  const f = e.target.closest('form[data-quiz]'); if (f) (picked[f.dataset.quiz] ||= [])[+e.target.name.slice(1)] = +e.target.value;
});
addEventListener('submit', e => {
  const id = e.target.dataset?.quiz; if (!id) return; e.preventDefault();
  const c = mine.find(c => c.parts.some(p => p.id === id)), n = c.parts.find(p => p.id === id).items.length, a = Array.from({ length: n }, (_, i) => picked[id]?.[i]);
  if (a.includes(undefined)) { const err = e.target.querySelector('[data-err]'); err.textContent = I('answerAll'); err.hidden = false; return; }
  busy(e.target.querySelector('button'), mark(id, a));
});
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!mine) return; picked = {}; wrong = {}; draw(); scrollTo(0, 0); quiet(); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
