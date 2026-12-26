/* Kandidato puslapis: prisijungimas su vienkartine nuoroda (#k=raktas), atrankos eiga, dokumentų pateikimas.
   Duomenų bazė atiduoda tik paties prisijungusio kandidato duomenis. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), a = (key, v) => t('atr.me.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
let me = null;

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
    draw();
  } catch (e) { failed(e); }
}

/* ---------- prisijungimas su nuoroda ---------- */
const plain = s => s.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '.').replace(/^\.|\.$/g, '');
async function join(key) {
  let who;
  try { who = await api.team('join_info', { key }); }
  catch (e) {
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
const open1 = d => d.status !== 'ok' && d.status !== 'sent';
const docTag = d => `<span class="tag ${{ ok: 'good', sent: 'soon', back: '', gone: '', none: 'none' }[d.status]}">${a('states.' + d.status)}</span>`;
function draw() {
  const no = me.stages.findIndex(s => s.id === me.stage), now = me.stages[no], member = me.status === 'member', todo = me.docs.filter(d => open1(d) && (d.must || d.status !== 'none')), rest = me.docs.filter(d => !todo.includes(d));
  const row = d => `<div class="li"><span class="grow"><b>${esc(d.name)}</b>${d.must ? '' : ` <span class="mut">${t('atr.optional')}</span>`}<span class="mut sub">${esc([d.note, d.status !== 'none' && d.status !== 'back' && d.answer, d.status === 'sent' && d.file_name].filter(Boolean).join(' · '))}</span></span>${docTag(d)}${d.status === 'ok' ? '' : `<button class="b${open1(d) && d.must ? ' p' : ''}" data-do="send" data-id="${esc(d.id)}" aria-label="${a(d.status === 'none' ? 'send' : 'resend')}: ${esc(d.name)}">${a(d.status === 'none' ? 'send' : 'resend')}</button>`}${d.status === 'back' ? `<span class="cm">${a('fix', { text: d.comment })}</span>` : ''}</div>`;
  $('app').innerHTML = `<header class="top"><h1>${a('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main style="max-width:860px">
    <div class="head"><h2>${a('hello', { name: me.name })}</h2><p class="mut">${a('team', { team: me.team })}</p></div>
    ${member ? `<section class="box can yes"><h3>${a('member')}</h3><p>${a('memberText')}</p></section>` : `<section class="box"><h3>${esc(now.name)}</h3><p>${esc(now.info)}</p></section>
    <section class="box"><h3>${a('todo')}</h3>${todo.map(row).join('') || `<p class="mut">${a(me.docs.some(d => d.status === 'sent') ? 'allSent' : 'nothing')}</p>`}</section>
    ${rest.length ? `<section class="box"><h3>${a('docs')}</h3>${rest.map(row).join('')}</section>` : ''}
    <section class="box"><h3>${a('path')}</h3><ol class="steps">${me.stages.map((s, i) => `<li class="${i < no ? 'was' : i === no ? 'now' : ''}"${i === no ? ' aria-current="step"' : ''}><span>${i + 1}</span><div class="grow"><b>${esc(s.name)}</b>${i < no ? a('done') : i === no ? a('nowTag') : ''}</div></li>`).join('')}</ol></section>`}</main>`;
}
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
function send(id) {
  const d = me.docs.find(x => x.id === id), file = d.type === 'file';
  dlg.innerHTML = `<div class="in"><h2>${esc(d.name)}</h2>${d.note ? `<p>${esc(d.note)}</p>` : ''}${d.status === 'back' ? `<p class="tip warn" style="margin:0">${a('fix', { text: d.comment })}</p>` : ''}<p class="mut">${t('atr.demo')}</p><form id="dform" novalidate style="display:grid;gap:14px">
    ${file ? `<label>${a('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="application/pdf,image/jpeg,image/png"></label>` : `<label>${a('answer')}<input class="f" name="answer" maxlength="500" autocomplete="off" value="${esc(d.answer)}"></label>`}
    ${d.dated ? `<label>${a('until')}<input class="f" type="date" name="until" value="${esc(d.until)}"></label>` : ''}${file && !me.keep ? `<p class="mut">${a('keepNo')}</p>` : ''}
    <p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${a('send')}</button></div></form></div>`;
  dlg.showModal();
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
const DO = { start, out: () => api.signOut(), close: () => dlg.close(), send: b => send(b.dataset.id) };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
addEventListener('focus', () => { if (me && !dlg.open) start(); });
addEventListener('hashchange', () => { if (location.hash.startsWith('#k=')) start(); });
start();
})();
