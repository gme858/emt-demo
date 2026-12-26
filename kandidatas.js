/* Kandidato puslapis: prisijungimas su vienkartine nuoroda (#k=raktas), atrankos eiga, dokumentų pateikimas.
   Duomenų bazė atiduoda tik paties prisijungusio kandidato duomenis. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), a = (key, v) => t('atr.me.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
let me = null, courses = [], F = null, P = null;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }
const failed = e => { console.error(e); $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`; };

async function start() {
  try {
    const key = new URLSearchParams(location.hash.slice(1)).get('k');
    if (key) return await join(key);
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    const access = await api.access();
    if (!access || access.must_change || access.need_code) return location.replace('app');
    me = await api.selection.mine(); if (!me) return location.replace('app');
    /* nepavykus gauti mokymų, puslapis veikia kaip įprasta */
    courses = await api.training.mine().catch(e => (console.warn(e), []));
    F = null; draw();
  } catch (e) { failed(e); }
}

/* ---------- prisijungimas su nuoroda ---------- */
const plain = s => s.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '.').replace(/^\.|\.$/g, '');
async function join(key) {
  let who;
  try { who = await api.team('join_info', { key }); }
  catch (e) {
    if (e.code === 'module_off') { $('app').innerHTML = `<main class="login"><div><h1 class="s">${a('closed')}</h1><p>${a('closedText')}</p></div></main>`; return; }
    if (e.code !== 'bad_link') throw e;
    $('app').innerHTML = `<main class="login"><div><h1 class="s">${a('badLink')}</h1><p>${a('badLinkText')}</p><a class="b p go" style="justify-content:center" href="app">${a('signIn')}</a></div></main>`; return;
  }
  const now = await api.session() ? (await api.access().catch(() => null))?.name : '';
  const pw = (id, name) => `<label>${t(name)}<input class="f" id="${id}" type="password" autocomplete="new-password"></label>`;
  $('app').innerHTML = `<main class="login"><div><h1 class="s">${a(who.username ? 'resetTitle' : 'joinTitle')}</h1><p>${esc(who.team)}</p><p>${a(who.username ? 'resetText' : 'joinText', { name: who.name, user: who.username })}</p>${now ? `<p class="err">${a('other', { name: now })}</p>` : ''}
    <form id="form" novalidate>${who.username ? '' : `<label>${t('username')}<input class="f" id="user" autocomplete="username" autocapitalize="none" spellcheck="false" maxlength="40" value="${esc(plain(who.name).slice(0, 40))}"></label><p>${a('userNote')}</p>`}${pw('pw', 'newPassword')}${pw('pw2', 'repeat')}<p class="err" id="err" role="alert" hidden></p><button class="b p" id="send">${a('join')}</button></form></div></main>`;
  $('form').onsubmit = async e => {
    e.preventDefault(); const p = $('pw').value, err = $('err'), send = $('send'); err.hidden = true;
    let text = p.length < 10 ? T('pwShort') : p !== $('pw2').value ? T('pwDiffer') : '', done = null;
    send.disabled = true;
    if (!text) try { done = await api.team('join', { key, username: who.username || $('user').value.trim().toLowerCase(), password: p }); } catch (x) { console.warn(x); text = errT(x); }
    if (!done) { send.disabled = false; err.textContent = text; err.hidden = false; return; }
    /* nuoroda jau panaudota, todėl pašalinama iš adreso; nepavykus prisijungti iškart, lieka įprastas prisijungimas */
    history.replaceState(null, '', location.pathname);
    try { await api.signIn(done.username, p); await start(); } catch (x) { console.warn(x); location.replace('app'); }
  };
}

/* ---------- puslapis: adresas po # parenka langą, todėl veikia ir naršyklės „Atgal“ ---------- */
const Z = window.ZMOGUS, pp = (key, v) => t('atr.paper.' + key, v);
const open1 = d => d.status !== 'ok' && d.status !== 'sent', wants = d => open1(d) && (d.must || d.from || d.status !== 'none'), today = () => new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
const KIND = { ok: 'ok', sent: 'wait', back: 'fix', gone: 'fix', none: 'need' };
const docHref = d => 'd/' + encodeURIComponent(d.id), byHash = () => { const h = location.hash; if (!h.startsWith('#d/')) return null; try { const id = decodeURIComponent(h.slice(3)); return me.docs.find(d => d.id === id); } catch { return null; } };
/* kas dokumentui sakoma sąraše: grąžintam – priežastis, priimtam – galiojimas */
const docText = d => d.status === 'back' ? esc(d.comment) || a('states.back') : d.status === 'ok' && d.until ? a('okUntil', { date: d.until }) : d.status === 'none' && !d.must ? d.from > today() ? t('atr.mustFrom', { date: d.from }) : a('ifHave') : a('states.' + d.status);
const docRow = d => Z.row({ href: docHref(d), name: esc(d.name), text: docText(d), kind: d.status === 'none' && !d.must && !d.from ? 'extra' : KIND[d.status] });
/* grąžinti – pirmiausia, tada anketa, būtini ir vėliau būtini dokumentai */
const rank = d => ['back', 'gone'].includes(d.status) ? 0 : d.must ? 2 : 3, formOpen = () => ['draft', 'back'].includes(me.form);
const formItem = () => hasForm() ? { form: true, r: me.form === 'back' ? 0 : 1 } : null;
const todo = () => [...formOpen() ? [formItem()] : [], ...me.docs.filter(wants).map(d => ({ d, r: rank(d) }))].sort((x, y) => x.r - y.r);
const formLine = () => Z.row({ href: 'anketa', name: t('ank.title'), text: me.form === 'back' && me.form_comment ? esc(me.form_comment) : m('states.' + me.form), kind: { ok: 'ok', sent: 'wait', back: 'fix', draft: 'need' }[me.form] });
const line = x => x.form ? me.form === 'ok' ? '' : formLine() : docRow(x.d);
const MENU = () => [['', 'home', a('nav.home')], ['dokumentai', 'docs', a('nav.docs')], ['kelias', 'path', a('nav.path')], ['pagalba', 'help', a('nav.help')]];
function shell(body, { here, title = T('atr.me.title'), one = false, back = '' } = {}) {
  $('app').innerHTML = `<header class="top zt">${back ? `<a class="b" style="text-decoration:none" href="#${back === 'home' ? '' : back}">← ${a('back')}</a>` : ''}<h1>${esc(title)}</h1>${back ? '' : `<button class="b" data-do="out">${t('signOut')}</button>`}</header>${here === undefined || me.status === 'member' ? '' : Z.nav(MENU(), here, a('nav.name'))}<main class="z${one ? ' one' : ''}">${body}</main>`;
}
const cur = () => me.stages.findIndex(s => s.id === me.stage);
let shown = null, pick = null, doneId = '', aim = '';
const inForm = () => /^#anketa(\/|$)/.test(location.hash), hasForm = () => me.status === 'active' && me.form && me.form !== 'none';
function draw() {
  if (inForm() && hasForm() && me.form !== 'ok' && !F) return openForm();
  const h = location.hash.slice(1), d = byHash(), move = shown !== null && shown !== h, paper = h.startsWith('p/') && me.docs.find(x => x.paper && open1(x) && 'p/' + encodeURIComponent(x.id) === h); shown = h;
  if (move) pick = null;
  if (me.status === 'member') drawMember();
  else if (inForm() && hasForm()) drawForm(h.split('/')[1]);
  else if (paper) drawPaper(paper);
  else if (d) drawDoc(d);
  else if (h === 'pateikta' && doneId) drawDone();
  else if (h === 'dokumentai') drawDocs(); else if (h === 'kelias') drawPath(); else if (h === 'pagalba') drawHelp(); else drawHome();
  if (move) { scrollTo(0, 0); (aim && document.querySelector(`[data-q="${CSS.escape(aim)}"]`) || $('ftop'))?.focus({ preventScroll: !aim }); }
  aim = '';
}
/* pereinant tarp langų anketos atsakymai išsaugomi; veiksmai vykdomi iš eilės, kad du išsaugojimai nesusidurtų */
let turn = Promise.resolve();
const keep = () => turn = turn.then(() => F?.dirty && F.status !== 'sent' ? store(false).catch(e => { console.warn(e); toast(errT(e)); if (['conflict', 'denied'].includes(e.code)) F = null; }) : null);
async function route() {
  if (location.hash.startsWith('#k=')) return start();
  if (!me) return;
  const was = F; await keep();
  if (F && !inForm()) { if (F.dirty) { if (F.status === 'sent') toast(T('ank.me.unsent')); } else F = null; }
  if (was && !inForm()) me = await api.selection.mine().catch(e => (console.warn(e), me)) || me;
  draw();
}
const drawMember = () => shell(Z.now({ title: a('member'), text: a('memberText'), href: 'mano', button: t('prof.open') }), { one: true });
const titled = (text, more = '') => `<div class="head"><h2 tabindex="-1" id="ftop">${text}</h2>${more}</div>`;
const box = (title, body) => `<section class="box"><h3>${title}</h3>${body}</section>`;
/* vienas svarbiausias darbas arba aiškiai pasakoma, kad dabar daryti nieko nereikia */
function nowCard(list) {
  const x = list[0];
  if (x?.form) return Z.now({ kick: a('now'), title: a(me.form === 'back' ? 'fixIt' : 'fillIt', { name: T('ank.title') }), text: me.form === 'back' ? esc(me.form_comment) : m('about', { n: me.form_parts }), href: '#anketa', button: m('fill') });
  if (x) { const back = x.r === 0; return Z.now({ kick: a('now'), title: a(back ? 'fixIt' : 'sendIt', { name: x.d.name }), text: x.d.status === 'back' ? esc(x.d.comment) : esc(x.d.why || x.d.note), href: '#' + docHref(x.d), button: a(back ? 'fixGo' : 'go') }); }
  const waits = me.form === 'sent' || me.docs.some(d => d.status === 'sent');
  return Z.now({ calm: true, kick: a(waits ? 'ourTurn' : 'calm'), title: waits ? a('allSent') : esc(me.stages[cur()]?.name), text: waits ? a('allSentText') : esc(me.stages[cur()]?.info) });
}
function drawHome() {
  const no = cur(), list = todo(), rest = list.slice(1), extra = me.docs.filter(d => open1(d) && !wants(d)), sent = me.docs.filter(d => !open1(d)), formSent = ['sent', 'ok'].includes(me.form), ask = me.group && me.group.going === null, group = me.group ? window.GRUPES.mine(me.group) : '';
  shell(`<div class="head"><h2 tabindex="-1" id="ftop">${a('hello', { name: me.name })}</h2><p class="zlead">${a('step', { n: no + 1, all: me.stages.length, name: me.stages[no]?.name })}</p><span class="bar" aria-hidden="true">${me.stages.map((_, i) => `<i class="${i < no ? 'was' : i === no ? 'now' : ''}"></i>`).join('')}</span></div>
    <div class="zcols"><div class="zcol">${ask ? group : ''}${nowCard(list)}${rest.length ? box(a('then'), rest.map(line).join('')) : ''}${extra.length ? box(a('canAdd'), extra.map(docRow).join('')) : ''}</div>
    <div class="zcol">${window.MOKYMAI(courses, true)}${ask ? '' : group}${me.talk ? window.POKALBIS.mine(me.talk) : ''}${sent.length || formSent ? box(a('already'), (formSent ? formLine() : '') + sent.map(docRow).join('')) : ''}</div></div>`, { here: '' });
}
function drawDocs() {
  const all = [...me.docs].sort((x, y) => (open1(x) ? wants(x) ? rank(x) : 4 : x.status === 'sent' ? 5 : 6) - (open1(y) ? wants(y) ? rank(y) : 4 : y.status === 'sent' ? 5 : 6)), must = me.docs.filter(d => d.must);
  shell(titled(a('docs'), `<p class="mut">${me.docs.length ? a('docsNote', { n: must.filter(d => !open1(d)).length, all: must.length }) : a('docsNone')}</p>`) + (all.length || hasForm() ? `<section class="box">${hasForm() ? formLine() : ''}${all.map(docRow).join('')}</section>` : ''), { here: 'dokumentai', one: true });
}
function drawPath() {
  const no = cur();
  shell(titled(a('path')) + `<section class="box"><ol class="zway">${me.stages.map((s, i) => `<li${i === no ? ' aria-current="step"' : ''}><span class="zi k-${i < no ? 'was' : i === no ? 'now' : 'part'}" aria-hidden="true">${i < no ? '✓' : i + 1}</span><span class="grow"><b>${esc(s.name)}</b><span class="mut">${i < no ? a('done') : (i === no ? a('nowTag') + (s.info ? ': ' : '') : '') + esc(s.info)}</span></span></li>`).join('')}</ol></section>`, { here: 'kelias', one: true });
}
function drawHelp() {
  const c = me.help || {}, any = c.name || c.phone || c.email;
  shell(titled(a('nav.help')) + box(a('how'), `<div class="zhelp">${[1, 2, 3].map(n => `<p>${n}. ${a('how' + n)}</p>`).join('')}</div>`)
    + box(a('who'), `<div class="zhelp">${any ? `${c.name ? `<p><b>${esc(c.name)}</b></p>` : ''}${c.phone ? `<p><a href="tel:${esc(c.phone.replace(/[^+\d]/g, ''))}">${esc(c.phone)}</a></p>` : ''}${c.email ? `<p><a href="mailto:${esc(encodeURIComponent(c.email).replace('%40', '@'))}">${esc(c.email)}</a></p>` : ''}` : `<p>${a('whoNone')}</p>`}</div>`)
    + box(a('faq'), `<div class="zhelp">${[1, 2, 3].map(n => `<p><b>${a('q' + n)}</b><br>${a('a' + n)}</p>`).join('')}</div>`), { here: 'pagalba', one: true });
}

/* ---------- vienas dokumentas ---------- */
function drawDoc(d) {
  const file = d.type === 'file', closed = !open1(d), plainNote = !d.why && !d.wher && !d.fits, facts = plainNote ? [['', d.note]].filter(x => x[1]) : [['why', d.why], ['wher', d.wher], ['fits', [d.fits, d.note].filter((x, i, l) => x && l.indexOf(x) === i).join('. ').replace(/\.\. /g, '. ')]].filter(x => x[1]);
  const again = closed && !d.again, until = d.dated ? `<label>${a('until')}<input class="f" type="date" id="until" value="${esc(pick?.until ?? d.until)}"></label>` : '';
  const chosen = pick && `<section class="box"><div class="zpick">${pick.url ? `<img src="${pick.url}" alt="${a('chosenAlt')}">` : '<span>PDF</span>'}<div class="grow"><p><b>${esc(pick.name)}</b></p><p class="mut">${a(pick.url ? 'lookPhoto' : 'lookPdf')}</p></div></div>${pick.who ? `<p class="tip">${esc(pick.who)}</p>` : ''}</section>`;
  /* „Fotografuoti“ siūloma tik lietimui valdomuose įrenginiuose: kompiuteryje mygtukas tiesiog atvertų failus */
  const touch = matchMedia('(pointer:coarse)').matches, choose = (id, act, icon, cls) => `<button class="b big ${cls}" type="button" data-do="${act}">${icon && Z.icon(icon, 22)}${a(id)}</button>`;
  const files = `<input type="file" id="cam" accept="image/*" capture="environment" hidden><input type="file" id="pic" accept="application/pdf,image/jpeg,image/png" hidden>`;
  const act = d.status === 'ok' ? '' : again ? `<button class="b big" type="button" data-do="again">${a('resend')}</button>`
    : pick || !file ? `<form id="dform" class="zdo" novalidate>${chosen || ''}${file ? '' : `<label>${a('answer')}<input class="f" id="answer" maxlength="500" autocomplete="off" value="${esc(d.answer)}"></label>`}${until}<p class="mut">${t('atr.demo')}${file ? ' ' + a(me.keep ? 'keepYes' : 'keepNo') : ''}</p><p class="err" id="derr" role="alert" hidden></p><button class="b p big" id="dsend">${a('send')}</button>${file ? `<button class="b t" type="button" data-do="unpick">${a('other1')}</button>` : ''}</form>`
    : `<div class="zdo">${d.paper ? `<button class="b p big" type="button" data-do="go" data-to="p/${esc(encodeURIComponent(d.id))}">${pp('open')}</button><p class="mut">${a('haveSigned')}</p>` : ''}${touch ? choose('photo', 'cam', 'photo', d.paper ? '' : 'p') + choose('chooseFile', 'pic', 'file', '') + `<p class="mut">${a('fileNote')}</p>` : `<div class="zdrop" id="drop">${Z.icon('file', 40)}<b>${a('drop')}</b><p class="mut">${a('fileNote')}</p>${choose('chooseFile', 'pic', '', d.paper ? '' : 'p')}</div>`}<p class="err" id="derr" role="alert" hidden></p></div>${files}`;
  shell(titled(esc(d.name), d.must ? '' : `<p class="mut">${docText({ ...d, status: 'none' })}</p>`)
    + '<div class="zdoc"><div class="zl">' + (d.status === 'back' ? `<section class="zfix"><b>${a('whatFix')}</b>${esc(d.comment)}</section>` : d.status === 'gone' ? `<section class="zfix">${a('states.gone')}</section>` : '')
    + (closed ? `<section class="box"><p><b>${a(d.status === 'ok' ? 'isOk' : 'isSent')}</b></p><p class="mut">${esc([d.answer || d.file_name, d.until && T('atr.me.okUntil', { date: d.until })].filter(Boolean).join(' · '))}</p>${d.status === 'sent' ? `<p class="mut">${a('isSentText')}</p>` : ''}</section>` : '')
    + `<div class="zact">${act}</div></div>` + (facts.length ? `<section class="box zfacts"><dl class="zinfo">${facts.map(([k, x]) => `${k ? `<dt>${a('doc.' + k)}</dt>` : ''}<dd>${esc(x)}</dd>`).join('')}</dl></section>` : '') + '</div>', { title: T('atr.me.doc.title'), one: !facts.length, back: 'home' });
  for (const id of ['cam', 'pic']) if ($(id)) $(id).onchange = e => choose1(d, e.target.files[0]);
  const drop = $('drop');
  if (drop) { drop.ondragover = e => { e.preventDefault(); drop.classList.add('on'); }; drop.ondragleave = () => drop.classList.remove('on'); drop.ondrop = e => { e.preventDefault(); drop.classList.remove('on'); choose1(d, e.dataTransfer.files[0]); }; }
  if ($('dform')) $('dform').onsubmit = e => { e.preventDefault(); sendDoc(d); };
}
const docErr = text => { const e = $('derr'); if (e) { e.textContent = text; e.hidden = false; e.scrollIntoView({ block: 'nearest' }); } else toast(text); };
/* nuotrauka sumažinama ir netenka vietos duomenų (ikelimas.js); rodoma tai, kas bus išsiųsta */
async function choose1(d, f) {
  if (!f) return; $('derr').hidden = true;
  if (!/^(application\/pdf|image\/)/.test(f.type)) return docErr(T('errors.bad_file'));
  try {
    const x = await window.IKELIMAS.read(f), jpg = f.type.startsWith('image/'); let who = '';
    if (d.paper && !jpg) { const l = window.PRASYMAS.signers(new Uint8Array(await f.arrayBuffer())); who = l.length ? T('atr.paper.found', { who: l.map(y => y.name || T('atr.paper.noName')).join(', ') }) : T('atr.paper.notFound'); }
    if (byHash() !== d) return;
    pick = { ...x, who, url: jpg ? 'data:image/jpeg;base64,' + x.data : '' }; drawDoc(d); $('dsend').scrollIntoView({ block: 'nearest' }); $('dsend').focus({ preventScroll: true });
  } catch (e) { console.warn(e); docErr(errT(e)); }
}
async function sendDoc(d) {
  const file = d.type === 'file', until = d.dated ? $('until').value : '', answer = file ? '' : $('answer').value.trim(), b = $('dsend');
  const code = !file && !answer ? 'need_answer' : d.dated && !until ? 'need_date' : '';
  if (code) { docErr(errT({ code })); return $(code === 'need_date' ? 'until' : 'answer').focus(); }
  b.disabled = true; b.textContent = T('atr.me.sending'); if (pick) pick.until = until;
  try { await api.selection.send(d.id, d.version, { answer, until, name: file ? pick.name : undefined, data: file ? pick.data : '' }); }
  catch (e) { console.warn(e); if (e.code === 'conflict') { toast(errT(e)); pick = null; return start(); } b.disabled = false; b.textContent = T('atr.me.send'); return docErr(errT(e)); }
  pick = null; doneId = d.id; me = await api.selection.mine().catch(e => (console.warn(e), { ...me, docs: me.docs.map(x => x.id === d.id ? { ...x, status: 'sent' } : x) })) || me;
  location.replace('#pateikta');
}
const FORM = '#anketa'; /* anketos vietoje dokumento id: tokio id dokumentai neturi */
function drawDone() {
  const next = todo()[0], name = doneId === FORM ? T('ank.title') : me.docs.find(x => x.id === doneId)?.name;
  shell(`<div class="zdone"><span>${Z.icon('ok', 56)}</span><h2 tabindex="-1" id="ftop">${a('sent')}</h2><p><b>${esc(name)}</b></p><p class="mut">${a('sentText')}</p></div><div class="zdo">${next ? `<a class="b p big" href="#${next.form ? 'anketa' : docHref(next.d)}">${a('nextOne', { name: next.form ? T('ank.title') : next.d.name })}</a>` : ''}<a class="b${next ? '' : ' p'} big" href="#">${a('toHome')}</a></div>`, { one: true });
}

/* ---------- nario anketa: dalys pildomos bet kuria tvarka (#anketa/<nr>), pateikiama iš #anketa/pateikti ---------- */
const m = (key, v) => t('ank.me.' + key, v);
async function openForm() {
  try {
    const f = await api.form.mine(), v = { ...f.answers };
    /* pirmą kartą pasiūloma tai, ką komanda jau žino: telefonas ir el. paštas */
    if (!f.version) for (const q of f.form.sections.flatMap(s => s.fields)) if (q.map && f.start[q.map]) v[q.id] = f.start[q.map];
    F = { ...f, v, seen: {}, dirty: false }; draw();
  } catch (e) { console.warn(e); toast(errT(e)); location.replace('#'); }
}
const PHONE = /^\+?[0-9][0-9 ()-]{4,24}$/, MAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/, has = q => F.v[q.id]?.length > 0;
/* klausimas su sąlyga (when) rodomas ir siunčiamas tik tada, kai į kitą klausimą atsakyta nurodytai */
const seen = q => !q.when || F.v[q.when.id] === q.when.is, asked = s => s.fields.filter(seen);
const wrong = q => { const x = F.v[q.id]; return !has(q) ? '' : q.type === 'number' && !/^\d{1,6}([.,]\d{1,2})?$/.test(x) ? 'bad_number' : /phone$/.test(q.map) && !PHONE.test(x) ? 'bad_phone' : q.map === 'email' && !MAIL.test(x) ? 'bad_email' : ''; };
const lacks = s => asked(s).filter(q => q.must && !has(q) || wrong(q)), done = s => !lacks(s).length && (F.seen[s.id] || F.status === 'sent' || s.fields.some(has));
function field(q) {
  const v = F.v[q.id] ?? '', id = esc(q.id), at = `id="q_${id}" data-q="${id}" aria-describedby="${q.note ? `n_${id} ` : ''}e_${id}"`, name = `${esc(q.label)}${q.must ? '' : ` <span class="mut">${m('optional')}</span>`}`, note = q.note ? `<span class="mut sub" id="n_${id}">${esc(q.note)}</span>` : '', err = `<span class="err" id="e_${id}" role="alert" hidden></span>`;
  const wrap = q.when ? ` data-when="${id}"${seen(q) ? '' : ' hidden'}` : '', many = q.type === 'multi', two = q.type === 'select' && q.options.length === 2;
  if (many || two) return `<fieldset class="many${two ? ' zyn' : ''}"${wrap}><legend>${name}</legend>${note}<div>${q.options.map(o => `<label class="tick"><input type="${two ? 'radio' : 'checkbox'}" name="r_${id}" data-q="${id}" value="${esc(o)}"${(two ? v === o : v.includes(o)) ? ' checked' : ''}><span>${esc(o)}</span></label>`).join('')}</div>${err}</fieldset>`;
  const box = q.type === 'long' ? `<textarea class="f" ${at} maxlength="4000">${esc(v)}</textarea>`
    : q.type === 'select' ? `<select class="f" ${at}><option value="">${m('choose')}</option>${q.options.map(o => `<option${o === v ? ' selected' : ''}>${esc(o)}</option>`).join('')}</select>`
    : `<input class="f" ${at} type="${q.type === 'date' ? 'date' : /phone$/.test(q.map) ? 'tel' : q.map === 'email' ? 'email' : 'text'}"${q.type === 'number' ? ' inputmode="decimal"' : ''} maxlength="300" autocomplete="off" value="${esc(v)}">`;
  return `<div${wrap}><label for="q_${id}">${name}</label>${note}${box}${err}</div>`;
}
function partRow(s, i, here) {
  const bad = asked(s).some(wrong), left = lacks(s).length, ok = done(s), must = s.fields.some(q => q.must);
  return Z.row({ href: 'anketa/' + (i + 1), name: esc(s.name), text: ok ? m('partOk') : bad ? m('partBad') : s.fields.some(has) ? m('partLeft', { n: left }) : m(must ? 'partNone' : 'partFree'), kind: ok ? 'ok' : bad ? 'fix' : i === here ? 'now' : 'part', sign: ok || bad ? undefined : i + 1, here: i === here });
}
function drawForm(part) {
  if (me.form === 'ok') return shell(titled(t('ank.title'), `<p class="mut">${m('states.ok')}</p>`), { title: T('ank.title'), one: true, back: 'home' });
  const all = F.form.sections, wide = matchMedia('(min-width:821px)').matches, end = part === 'pateikti', no = +part - 1, s = all[no], ready = all.filter(done).length, first = all.findIndex(x => !done(x));
  if (part && !s && !end) return location.replace('#anketa');
  const here = end ? -1 : s ? no : first, showEnd = end || !s && first < 0;
  const notes = `${F.comment && F.status === 'back' ? `<section class="zfix"><b>${a('whatFix')}</b>${esc(F.comment)}</section>` : ''}${F.status === 'sent' ? `<p class="tip">${m('sentNote')}</p>` : ''}`;
  const list = `<section class="box"><h3>${m('ready1', { n: ready, all: all.length })}</h3>${all.map((x, i) => partRow(x, i, wide || !part ? here : -1)).join('')}${Z.row({ href: 'anketa/pateikti', name: m('last'), text: '', kind: 'part', sign: '→', here: showEnd && wide })}</section>`;
  const prep = !part && F.form.prep ? box(m('prep'), `<p>${esc(F.form.prep)}</p>`) : '', body = showEnd ? endPart() : onePart(all[here], here);
  const head = titled(t('ank.title'), `<p class="mut">${m('any', { n: all.length })}</p>`);
  if (wide) shell(`${head}${notes}<div class="zcols zask"><div class="zcol">${list}</div><div class="zcol">${prep}${body}</div></div>`, { title: T('ank.title'), back: 'home' });
  else if (part) shell(`${end ? '' : notes}${body}`, { title: T('ank.title'), one: true, back: 'anketa' });
  else shell(head + notes + prep + list, { title: T('ank.title'), one: true, back: 'home' });
  if ($('aform')) $('aform').onsubmit = e => { e.preventDefault(); if (showEnd) sendForm(); else next(here); };
  for (const q of !showEnd && s ? asked(s) : []) if (F.seen[s.id]) mark(q);
}
/* telefone dalies pavadinimas yra puslapio antraštė, kompiuteryje – tik kortelės */
const partHead = (name, more = '') => `<div class="head"><h3${matchMedia('(min-width:821px)').matches ? '' : ' tabindex="-1" id="ftop"'}>${name}</h3>${more}</div>`;
const onePart = (s, i) => `<form id="aform" class="box zpart" novalidate>${partHead(esc(s.name), `<p class="mut">${m('step', { n: i + 1, all: F.form.sections.length })}</p>`)}${s.health ? `<p class="tip">${m('healthNote')}</p>` : ''}<p class="mut">${t('atr.demo')}</p>${s.fields.map(field).join('')}<button class="b p big" id="fgo">${m(F.status === 'sent' ? 'nextSent' : 'next')}</button></form>`;
function endPart() {
  const lack = F.form.sections.flatMap((s, i) => lacks(s).map(q => ({ s, i, q })));
  return `<form id="aform" class="box zpart" novalidate>${partHead(m('last'))}${lack.length ? `<p>${m('lack')}</p><div>${lack.map(x => `<button type="button" class="zrow" data-do="aim" data-to="anketa/${x.i + 1}" data-id="${esc(x.q.id)}"><span class="zi k-need" aria-hidden="true"></span><span class="grow"><b>${esc(x.q.label)}</b><span class="s">${esc(x.s.name)}</span></span>${Z.icon('go', 20)}</button>`).join('')}</div>`
    : `<p><b>${m('ready')}</b></p><label class="tick"><input type="checkbox" id="agree"><span>${esc(F.form.consent || T('ank.me.agree'))}</span></label><p class="err" id="ferr" role="alert" hidden></p><button class="b p big" id="fgo">${m('send')}</button>`}</form>`;
}
/* klaidingas atsakymas parodomas prie paties klausimo */
function mark(q) {
  const e = $('e_' + q.id), code = wrong(q) || ($('q_' + q.id)?.validity.badInput ? 'bad_date' : ''); if (!e) return '';
  e.hidden = !code; e.textContent = code && T('errors.' + code); return code;
}
function next(i) {
  const all = F.form.sections, s = all[i], bad = asked(s).filter(mark)[0];
  if (bad) return $('q_' + bad.id)?.focus();
  F.seen[s.id] = true;
  const order = [...all.keys()].slice(i + 1).concat([...all.keys()].slice(0, i)), to = order.find(n => !done(all[n]));
  location.hash = F.status === 'sent' ? i + 1 < all.length ? 'anketa/' + (i + 2) : 'anketa/pateikti' : to === undefined ? 'anketa/pateikti' : 'anketa/' + (to + 1);
}
/* siunčiama tik tai, kas rodoma ir parašyta teisingai; likę atsakymai laukia lange */
async function store(send) {
  const ok = F.form.sections.flatMap(asked).filter(q => has(q) && !wrong(q)), f = F; f.dirty = false;
  try { f.version = await api.form.save(f.version, Object.fromEntries(ok.map(q => [q.id, f.v[q.id]])), send); if (!send && f.status !== 'back') f.status = 'draft'; } catch (e) { f.dirty = true; throw e; }
}
async function sendForm() {
  const say = text => { $('ferr').textContent = text; $('ferr').hidden = false; };
  if (!$('agree')) return; if (!$('agree').checked) { say(T('ank.me.needAgree')); return $('agree').focus(); }
  $('fgo').disabled = true;
  try { await keep(); await store(true); F = null; doneId = FORM; me = await api.selection.mine().catch(e => (console.warn(e), { ...me, form: 'sent' })) || me; location.replace('#pateikta'); }
  catch (e) { console.warn(e); if (['conflict', 'denied'].includes(e.code)) { toast(errT(e)); return start(); } $('fgo').disabled = false; say(errT(e)); }
}
addEventListener('input', e => {
  const id = e.target.dataset?.q; if (!id || !F) return; F.dirty = true; $('e_' + id).hidden = true;
  F.v[id] = e.target.type === 'checkbox' ? [...document.querySelectorAll(`[data-q="${CSS.escape(id)}"]:checked`)].map(x => x.value) : e.target.value.trim();
  for (const w of document.querySelectorAll('[data-when]')) w.hidden = !seen(F.form.sections.flatMap(s => s.fields).find(q => q.id === w.dataset.when));
});
addEventListener('beforeunload', e => { if (F?.dirty || P?.dirty) e.preventDefault(); });

/* ---------- pildomas prašymas: PDF sukuriamas naršyklėje, įrašyti duomenys niekur nesiunčiami ---------- */
const TODAY = () => new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
function openPaper(d) {
  const v = { date: TODAY(), place: '', ...me.start, name: me.name, role: me.role ? T('mis.roles')[me.role] || '' : '' };
  P = { d, v: Object.fromEntries([['date', v.date], ['place', ''], ...d.paper.fields.map(q => [q.id, v[q.id] || ''])]), dirty: false };
}
function drawPaper(d) {
  if (P?.d.id === d.id) P.d = d; else openPaper(d);
  const { v } = P, f = d.paper, type = { phone: 'tel', email: 'email', date: 'date' }, to = 'd/' + esc(encodeURIComponent(d.id));
  const field = (id, label) => `<div><label for="p_${esc(id)}">${esc(label)}</label><input class="f" id="p_${esc(id)}" data-paper="${esc(id)}" type="${type[id] || 'text'}"${id === 'code' ? ' inputmode="numeric"' : ''} maxlength="100" autocomplete="off" value="${esc(v[id])}" aria-describedby="pe_${esc(id)}"><span class="err" id="pe_${esc(id)}" role="alert" hidden></span></div>`;
  const site = (href, name) => `<a class="b go" href="${href}" target="_blank" rel="noopener noreferrer">${name}<span class="hid"> (${pp('newTab')})</span></a>`;
  $('app').innerHTML = `<header class="top"><h1>${pp('title')}</h1><a class="b go" href="#${to}">${pp('back')}</a></header><main class="ask">
    <div class="head"><h2 tabindex="-1" id="ftop">${esc(d.name)}</h2></div>${d.status === 'back' ? `<p class="tip warn" style="margin:0">${a('fix', { text: d.comment })}</p>` : ''}
    <form id="pform" class="box" novalidate><h3>${pp('fill')}</h3><p class="mut">${t('atr.demo')} ${pp('fillNote')}</p>
      <div class="two2">${field('date', T('atr.paper.date'))}${field('place', T('atr.paper.place'))}${f.fields.map(q => field(q.id, q.label)).join('')}</div>
      <details><summary>${pp('read')}</summary><div class="paper"><p>${esc(f.ask)}</p>${f.text.split('\n').map(x => `<p>${esc(x)}</p>`).join('')}</div></details>
      <div class="row"><button class="b p">${pp('get')}</button></div><p class="mut">${pp('blankNote')} <button type="button" class="lnk" data-do="blank">${pp('blank')}</button></p></form>
    <section class="box" id="psign"><h3>${pp('sign')}</h3><div class="two2 ways"><div><h4>${pp('el')}</h4><p>${pp('elText')}</p><div class="row">${site('https://www.gosign.lt', 'GoSign')}${site('https://www.dokobit.com/lt', 'Dokobit')}</div></div><div><h4>${pp('hand')}</h4><p>${pp('handText')}</p></div></div></section>
    <section class="box"><h3>${pp('up')}</h3><p class="mut">${pp('upNote')}</p><a class="b p go" href="#${to}">${pp('upload')}</a></section></main>`;
  $('pform').onsubmit = e => {
    e.preventDefault(); let first = null;
    for (const id of Object.keys(P.v)) { const x = P.v[id], o = $('pe_' + id), text = !x ? T('atr.paper.lack') : id === 'code' && !/^\d{11}$/.test(x) ? T('atr.paper.code') : id === 'phone' && !PHONE.test(x) ? T('errors.bad_phone') : id === 'email' && !MAIL.test(x) ? T('errors.bad_email') : ''; o.textContent = text; o.hidden = !text; if (text) first ||= $('p_' + id); }
    if (first) return first.focus();
    getPaper(P.v);
  };
}
async function getPaper(v) {
  try {
    const url = URL.createObjectURL(new Blob([await window.PRASYMAS.build(P.d.paper, v)], { type: 'application/pdf' })), link = document.createElement('a');
    link.href = url; link.download = `${plain(P.d.name).replace(/\./g, '-')}${v ? '' : '-tuscias'}.pdf`; document.body.append(link); link.click(); link.remove(); setTimeout(() => URL.revokeObjectURL(url), 60000);
    P.dirty = false; toast(T('atr.paper.got')); $('psign').scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth' });
  } catch (e) { console.warn(e); toast(errT(e)); }
}
addEventListener('input', e => { const id = e.target.dataset?.paper; if (id && P) { P.v[id] = e.target.value.trim(); P.dirty = true; $('pe_' + id).hidden = true; } });

const going = on => async b => { b.disabled = true; try { await api.group.going(me.group.id, me.group.version, on); } catch (e) { console.warn(e); toast(errT(e)); } await start(); };
const DO = { groupYes: going(true), groupNo: going(false), groupIcs: () => window.GRUPES.calendar(me.group, me.group.name), talkIcs: () => window.POKALBIS.ics({ ...me.talk, uid: 'mano' }, T('atr.talk.icsMine', { team: me.team })), blank: () => getPaper(null), start, out: () => api.signOut(), go: b => { location.hash = b.dataset.to; },
  cam: () => $('cam').click(), pic: () => $('pic').click(), unpick: () => { pick = null; drawDoc(byHash()); }, again: () => { const d = byHash(); d.again = true; drawDoc(d); }, aim: b => { aim = b.dataset.id; location.hash = b.dataset.to; } };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
/* grįžus į langą parodoma naujausia būsena, bet pradėtas darbas neliečiamas (failo pasirinkimas irgi grąžina į langą) */
addEventListener('focus', () => { if (me && !F && !P?.dirty && !pick && !/^#(d|p|anketa)\b/.test(location.hash)) start(); });
addEventListener('hashchange', route);
addEventListener('visibilitychange', () => { if (document.hidden) keep(); });
matchMedia('(min-width:821px)').addEventListener('change', () => { if (F && inForm()) draw(); });
start();
})();
