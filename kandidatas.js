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
    F = null; P = null; draw();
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

/* ---------- puslapis ---------- */
const pp = (key, v) => t('atr.paper.' + key, v);
const open1 = d => d.status !== 'ok' && d.status !== 'sent';
const docTag = d => `<span class="tag ${{ ok: 'good', sent: 'soon', back: '', gone: '', none: 'none' }[d.status]}">${a('states.' + d.status)}</span>`;
function draw() {
  const no = me.stages.findIndex(s => s.id === me.stage), now = me.stages[no], member = me.status === 'member', todo = me.docs.filter(d => open1(d) && (d.must || d.from || d.status !== 'none')), rest = me.docs.filter(d => !todo.includes(d));
  const row = d => `<div class="li"><span class="grow"><b>${esc(d.name)}</b>${d.must ? '' : ` <span class="mut">${d.from && d.from > new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' }) ? t('atr.mustFrom', { date: d.from }) : t('atr.optional')}</span>`}<span class="mut sub">${esc([d.paper && open1(d) ? T('atr.paper.about') : d.note, d.status !== 'none' && d.status !== 'back' && d.answer, d.status === 'sent' && d.file_name].filter(Boolean).join(' · '))}</span></span>${docTag(d)}${d.status === 'ok' ? '' : d.paper ? `<button class="b${open1(d) ? ' p' : ''}" data-do="paper" data-id="${esc(d.id)}">${open1(d) ? pp('open') : a('resend')}</button>` : `<button class="b${open1(d) && d.must ? ' p' : ''}" data-do="send" data-id="${esc(d.id)}" aria-label="${a(d.status === 'none' ? 'send' : 'resend')}: ${esc(d.name)}">${a(d.status === 'none' ? 'send' : 'resend')}</button>`}${d.status === 'back' ? `<span class="cm">${a('fix', { text: d.comment })}</span>` : ''}</div>`;
  $('app').innerHTML = `<header class="top"><h1>${a('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main style="max-width:860px">
    <div class="head"><h2>${a('hello', { name: me.name })}</h2><p class="mut">${a('team', { team: me.team })}</p></div>
    ${member ? `<section class="box can yes"><h3>${a('member')}</h3><p>${a('memberText')}</p><a class="b p go" style="margin-top:12px" href="mano">${t('prof.open')}</a></section>` : `<section class="box"><h3>${esc(now.name)}</h3><p>${esc(now.info)}</p></section>
    ${window.MOKYMAI(courses, true)}
    ${me.group ? window.GRUPES.mine(me.group) : ''}
    ${me.talk ? window.POKALBIS.mine(me.talk) : ''}
    <section class="box"><h3>${a('todo')}</h3>${(['draft', 'back'].includes(me.form) ? formRow() : '') + todo.map(row).join('') || `<p class="mut">${a(me.form === 'sent' || me.docs.some(d => d.status === 'sent') ? 'allSent' : 'nothing')}</p>`}</section>
    ${rest.length || ['sent', 'ok'].includes(me.form) ? `<section class="box"><h3>${a('docs')}</h3>${['sent', 'ok'].includes(me.form) ? formRow() : ''}${rest.map(row).join('')}</section>` : ''}
    <section class="box"><h3>${a('path')}</h3><ol class="steps">${me.stages.map((s, i) => `<li class="${i < no ? 'was' : i === no ? 'now' : ''}"${i === no ? ' aria-current="step"' : ''}><span>${i + 1}</span><div class="grow"><b>${esc(s.name)}</b>${i < no ? a('done') : i === no ? a('nowTag') : ''}</div></li>`).join('')}</ol></section>`}</main>`;
}

/* ---------- nario anketa: po vieną dalį; juodraštis išsaugomas pereinant toliau ---------- */
const m = (key, v) => t('ank.me.' + key, v);
function formRow() {
  const go = me.form !== 'ok', first = go && me.form !== 'sent';
  return `<div class="li"><span class="grow"><b>${t('ank.title')}</b>${first ? `<span class="mut sub">${m('about', { n: me.form_parts })}</span>` : ''}</span><span class="tag ${{ ok: 'good', sent: 'soon', back: '', draft: 'none' }[me.form]}">${m('states.' + me.form)}</span>${go ? `<button class="b${first ? ' p' : ''}" data-do="form">${m(first ? 'fill' : 'change')}</button>` : ''}${first && me.form_comment ? `<span class="cm">${a('fix', { text: me.form_comment })}</span>` : ''}</div>`;
}
async function openForm() {
  try {
    const f = await api.form.mine(), v = { ...f.answers };
    /* pirmą kartą pasiūloma tai, ką komanda jau žino: telefonas ir el. paštas */
    if (!f.version) for (const q of f.form.sections.flatMap(s => s.fields)) if (q.map && f.start[q.map]) v[q.id] = f.start[q.map];
    F = { ...f, v, no: 0, dirty: false }; drawForm();
  } catch (e) { console.warn(e); toast(errT(e)); start(); }
}
const PHONE = /^\+?[0-9][0-9 ()-]{4,24}$/, MAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/, has = q => F.v[q.id]?.length > 0;
const lackList = () => F.form.sections.flatMap((s, i) => s.fields.filter(q => q.must && !has(q)).map(q => ({ i, q })));
/* tikrinama tik tai, kas įrašyta; būtini klausimai primenami prieš pateikiant */
const wrong = q => { const x = F.v[q.id]; return !has(q) ? '' : q.type === 'number' && !/^\d{1,6}([.,]\d{1,2})?$/.test(x) ? 'bad_number' : /phone$/.test(q.map) && !PHONE.test(x) ? 'bad_phone' : q.map === 'email' && !MAIL.test(x) ? 'bad_email' : ''; };
function drawForm(focus) {
  const all = F.form.sections, s = all[F.no], last = !s, sent = F.status === 'sent', lack = last ? lackList() : [];
  const field = q => {
    const v = F.v[q.id] ?? '', at = `id="q_${esc(q.id)}" data-q="${esc(q.id)}"${q.note ? ` aria-describedby="n_${esc(q.id)}"` : ''}`, name = `${esc(q.label)}${q.must ? '' : ` <span class="mut">${m('optional')}</span>`}`, note = q.note ? `<span class="mut sub" id="n_${esc(q.id)}">${esc(q.note)}</span>` : '', err = `<span class="err" id="e_${esc(q.id)}" role="alert" hidden></span>`;
    if (q.type === 'multi') return `<fieldset class="many"><legend>${name}</legend>${note}<div>${q.options.map(o => `<label class="tick"><input type="checkbox" data-q="${esc(q.id)}" value="${esc(o)}"${v.includes(o) ? ' checked' : ''}><span>${esc(o)}</span></label>`).join('')}</div>${err}</fieldset>`;
    const box = q.type === 'long' ? `<textarea class="f" ${at} maxlength="4000">${esc(v)}</textarea>`
      : q.type === 'select' ? `<select class="f" ${at}><option value="">${m('choose')}</option>${q.options.map(o => `<option${o === v ? ' selected' : ''}>${esc(o)}</option>`).join('')}</select>`
      : `<input class="f" ${at} type="${q.type === 'date' ? 'date' : /phone$/.test(q.map) ? 'tel' : q.map === 'email' ? 'email' : 'text'}"${q.type === 'number' ? ' inputmode="decimal"' : ''} maxlength="300" autocomplete="off" value="${esc(v)}">`;
    return `<div><label for="q_${esc(q.id)}">${name}</label>${note}${box}${err}</div>`;
  };
  $('app').innerHTML = `<header class="top"><h1>${t('ank.title')}</h1><button class="b" data-do="leave">${m(sent ? 'leave' : 'later')}</button></header><main class="ask">
    <div class="head"><p class="mut">${last ? esc(me.name) : m('step', { n: F.no + 1, all: all.length })}</p><h2 tabindex="-1" id="ftop">${last ? m('last') : esc(s.name)}</h2><span class="bar" aria-hidden="true">${all.map((_, i) => `<i class="${i < F.no ? 'was' : i === F.no ? 'now' : ''}"></i>`).join('')}</span></div>
    ${!F.no && F.comment ? `<p class="tip warn" style="margin:0">${a('fix', { text: F.comment })}</p>` : ''}${!F.no && sent ? `<p class="tip" style="margin:0;background:var(--card)">${m('sentNote')}</p>` : ''}
    <form id="aform" class="box" novalidate>${last ? `${lack.length ? `<p class="err">${m('lack')}</p>${lack.map(x => `<div class="li"><span class="grow"><b>${esc(x.q.label)}</b><span class="mut sub">${esc(all[x.i].name)}</span></span><button type="button" class="b" data-do="goto" data-i="${x.i}" data-id="${esc(x.q.id)}" aria-label="${m('fill')}: ${esc(x.q.label)}">${t('edit')}</button></div>`).join('')}` : `<p><b>${m('ready')}</b></p>`}
      <label class="tick"><input type="checkbox" id="agree"><span>${esc(F.form.consent || T('ank.me.agree'))}</span></label>` : `${s.health ? `<p class="tip" style="margin:0">${m('healthNote')}</p>` : ''}<p class="mut">${t('atr.demo')}</p>${s.fields.map(field).join('')}`}
      <p class="err" id="ferr" role="alert" hidden></p><div class="row">${F.no ? `<button type="button" class="b" data-do="prev">${m('back')}</button>` : ''}<button class="b p" id="fgo"${lack.length ? ' disabled' : ''}>${m(last ? 'send' : sent ? 'nextSent' : 'next')}</button></div></form></main>`;
  $('aform').onsubmit = e => { e.preventDefault(); if (last) sendForm(); else step(F.no + 1); };
  scrollTo(0, 0); (focus && document.querySelector(`[data-q="${CSS.escape(focus)}"]`) || $('ftop')).focus();
}
/* klaidingas atsakymas parodomas prie paties klausimo */
function checkPart() {
  let first = null;
  for (const q of F.form.sections[F.no]?.fields || []) { const e = $('e_' + q.id), code = wrong(q) || ($('q_' + q.id)?.validity.badInput ? 'bad_date' : ''); e.hidden = !code; e.textContent = code && T('errors.' + code); if (code) first ||= $('q_' + q.id); }
  first?.focus(); return !first;
}
async function store(send) {
  F.version = await api.form.save(F.version, F.v, send); F.dirty = false; if (!send) F.status = 'draft';
}
function formError(e) {
  console.warn(e);
  if (['conflict', 'denied'].includes(e.code)) { toast(errT(e)); return start(); }
  for (const b of $('aform').querySelectorAll('button')) b.disabled = false; $('ferr').textContent = errT(e); $('ferr').hidden = false;
}
async function step(no, focus) {
  if (!checkPart()) return;
  try { if (F.dirty && F.status !== 'sent') { $('fgo').disabled = true; await store(false); } F.no = no; drawForm(focus); } catch (e) { formError(e); }
}
async function sendForm() {
  if (!$('agree').checked) { $('ferr').textContent = T('ank.me.needAgree'); $('ferr').hidden = false; return $('agree').focus(); }
  $('fgo').disabled = true;
  try { await store(true); toast(T('ank.me.sent')); await start(); scrollTo(0, 0); } catch (e) { formError(e); }
}
async function leave() {
  if (F.status !== 'sent' && F.dirty) { if (!checkPart()) return; try { await store(false); toast(T('ank.me.saved')); } catch (e) { return formError(e); } }
  await start(); scrollTo(0, 0);
}
addEventListener('input', e => {
  const id = e.target.dataset?.q; if (!id || !F) return; F.dirty = true; $('e_' + id).hidden = true;
  F.v[id] = e.target.type === 'checkbox' ? [...document.querySelectorAll(`[data-q="${CSS.escape(id)}"]:checked`)].map(x => x.value) : e.target.value.trim();
});
addEventListener('beforeunload', e => { if (F?.dirty || P?.dirty) e.preventDefault(); });

/* ---------- pildomas prašymas: PDF sukuriamas naršyklėje, įrašyti duomenys niekur nesiunčiami ---------- */
const TODAY = () => new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
function openPaper(id) {
  const d = me.docs.find(x => x.id === id), v = { date: TODAY(), place: '', ...me.start, name: me.name, role: me.role ? T('mis.roles')[me.role] || '' : '' };
  P = { d, v: Object.fromEntries([['date', v.date], ['place', ''], ...d.paper.fields.map(q => [q.id, v[q.id] || ''])]), dirty: false }; drawPaper();
}
function drawPaper() {
  const { d, v } = P, f = d.paper, type = { phone: 'tel', email: 'email', date: 'date' };
  const field = (id, label) => `<div><label for="p_${esc(id)}">${esc(label)}</label><input class="f" id="p_${esc(id)}" data-paper="${esc(id)}" type="${type[id] || 'text'}"${id === 'code' ? ' inputmode="numeric"' : ''} maxlength="100" autocomplete="off" value="${esc(v[id])}" aria-describedby="pe_${esc(id)}"><span class="err" id="pe_${esc(id)}" role="alert" hidden></span></div>`;
  const site = (href, name) => `<a class="b go" href="${href}" target="_blank" rel="noopener noreferrer">${name}<span class="hid"> (${pp('newTab')})</span></a>`;
  $('app').innerHTML = `<header class="top"><h1>${pp('title')}</h1><button class="b" data-do="start">${pp('back')}</button></header><main class="ask">
    <div class="head"><h2 tabindex="-1" id="ftop">${esc(d.name)}</h2></div>${d.status === 'back' ? `<p class="tip warn" style="margin:0">${a('fix', { text: d.comment })}</p>` : ''}
    <form id="pform" class="box" novalidate><h3>${pp('fill')}</h3><p class="mut">${t('atr.demo')} ${pp('fillNote')}</p>
      <div class="two2">${field('date', T('atr.paper.date'))}${field('place', T('atr.paper.place'))}${f.fields.map(q => field(q.id, q.label)).join('')}</div>
      <details><summary>${pp('read')}</summary><div class="paper"><p>${esc(f.ask)}</p>${f.text.split('\n').map(x => `<p>${esc(x)}</p>`).join('')}</div></details>
      <div class="row"><button class="b p">${pp('get')}</button></div><p class="mut">${pp('blankNote')} <button type="button" class="lnk" data-do="blank">${pp('blank')}</button></p></form>
    <section class="box" id="psign"><h3>${pp('sign')}</h3><div class="two2 ways"><div><h4>${pp('el')}</h4><p>${pp('elText')}</p><div class="row">${site('https://www.gosign.lt', 'GoSign')}${site('https://www.dokobit.com/lt', 'Dokobit')}</div></div><div><h4>${pp('hand')}</h4><p>${pp('handText')}</p></div></div></section>
    <section class="box"><h3>${pp('up')}</h3><p class="mut">${pp('upNote')}</p><button class="b p" data-do="send" data-id="${esc(d.id)}">${pp('upload')}</button></section></main>`;
  $('pform').onsubmit = e => {
    e.preventDefault(); let first = null;
    for (const id of Object.keys(P.v)) { const x = P.v[id], o = $('pe_' + id), text = !x ? T('atr.paper.lack') : id === 'code' && !/^\d{11}$/.test(x) ? T('atr.paper.code') : id === 'phone' && !PHONE.test(x) ? T('errors.bad_phone') : id === 'email' && !MAIL.test(x) ? T('errors.bad_email') : ''; o.textContent = text; o.hidden = !text; if (text) first ||= $('p_' + id); }
    if (first) return first.focus();
    getPaper(P.v);
  };
  scrollTo(0, 0); $('ftop').focus();
}
async function getPaper(v) {
  try {
    const url = URL.createObjectURL(new Blob([await window.PRASYMAS.build(P.d.paper, v)], { type: 'application/pdf' })), link = document.createElement('a');
    link.href = url; link.download = `${plain(P.d.name).replace(/\./g, '-')}${v ? '' : '-tuscias'}.pdf`; document.body.append(link); link.click(); link.remove(); setTimeout(() => URL.revokeObjectURL(url), 60000);
    P.dirty = false; toast(T('atr.paper.got')); $('psign').scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth' });
  } catch (e) { console.warn(e); toast(errT(e)); }
}
addEventListener('input', e => { const id = e.target.dataset?.paper; if (id && P) { P.v[id] = e.target.value.trim(); P.dirty = true; $('pe_' + id).hidden = true; } });

const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
function send(id) {
  const d = me.docs.find(x => x.id === id), file = d.type === 'file';
  dlg.innerHTML = `<div class="in"><h2>${esc(d.name)}</h2>${d.note ? `<p>${esc(d.note)}</p>` : ''}${d.status === 'back' ? `<p class="tip warn" style="margin:0">${a('fix', { text: d.comment })}</p>` : ''}<p class="mut">${t('atr.demo')}</p><form id="dform" novalidate style="display:grid;gap:14px">
    ${file ? `<label>${a('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="application/pdf,image/jpeg,image/png"></label>${d.paper ? '<p class="tip" id="who" role="status" style="margin:0" hidden></p>' : ''}` : `<label>${a('answer')}<input class="f" name="answer" maxlength="500" autocomplete="off" value="${esc(d.answer)}"></label>`}
    ${d.dated ? `<label>${a('until')}<input class="f" type="date" name="until" value="${esc(d.until)}"></label>` : ''}${file ? `<p class="mut">${a(me.keep ? 'keepYes' : 'keepNo')}</p>` : ''}
    <p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${a('send')}</button></div></form></div>`;
  dlg.showModal();
  if (d.paper) $('dform').file.onchange = async e => {
    const f = e.target.files[0], who = $('who'); who.hidden = true; if (!f || f.size > 5242880 || !/\.pdf$/i.test(f.name)) return;
    const l = window.PRASYMAS.signers(new Uint8Array(await f.arrayBuffer())); if (e.target.files[0] !== f) return;
    who.textContent = l.length ? T('atr.paper.found', { who: l.map(x => x.name || T('atr.paper.noName')).join(', ') }) : T('atr.paper.notFound'); who.hidden = false;
  };
  $('dform').onsubmit = async e => {
    e.preventDefault(); const data = new FormData(e.target), f = data.get('file'), until = data.get('until') || '', answer = (data.get('answer') || '').trim(), err = $('derr'), b = $('dsend');
    let code = file && !f?.size ? 'need_file' : file && f.size > 5242880 ? 'big_file' : !file && !answer ? 'need_answer' : d.dated && !until ? 'need_date' : '';
    err.hidden = true; b.disabled = true;
    if (!code) try { await api.selection.send(d.id, d.version, { answer, until, name: f?.name, data: file ? await read(f) : '' }); }
    catch (x) { console.warn(x); code = x.code || 'other'; if (code === 'conflict') { dlg.close(); toast(errT(x)); return start(); } }
    b.disabled = false;
    if (code) { err.textContent = errT({ code }); err.hidden = false; return; }
    dlg.close(); toast(T('atr.me.sent')); await start();
  };
}
const going = on => async b => { b.disabled = true; try { await api.group.going(me.group.id, me.group.version, on); } catch (e) { console.warn(e); toast(errT(e)); } await start(); };
const DO = { groupYes: going(true), groupNo: going(false), groupIcs: () => window.GRUPES.calendar(me.group, me.group.name), talkIcs: () => window.POKALBIS.ics({ ...me.talk, uid: 'mano' }, T('atr.talk.icsMine', { team: me.team })), paper: b => openPaper(b.dataset.id), blank: () => getPaper(null), form: openForm, leave, prev: () => step(F.no - 1), goto: b => step(+b.dataset.i, b.dataset.id), start, out: () => api.signOut(), close: () => dlg.close(), send: b => send(b.dataset.id) };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
addEventListener('focus', () => { if (me && !dlg.open && !F && !P) start(); });
addEventListener('hashchange', () => { if (location.hash.startsWith('#k=')) start(); });
start();
})();
