/* Svečio puslapis: lektorius ar kita organizacija siūlo komandai mokymus. Prisijungiama su vienkartine nuoroda (#k=raktas).
   Svečias nėra komandos žmogus: duomenų bazė jam atiduoda tik jo paties mokymus (my_guest). Formą ir aprašymą piešia kvietimai.js. Adresas #s/<mokymai>. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, dlg = $('dlg');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), I = (key, v) => T('sv.' + key, v), k = (key, v) => esc(I(key, v)), errT = e => T('errors.' + e?.code) || T('errors.other');
let me = null;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }
const btn = (what, name, cls = '', id = '', label = '') => `<button class="b ${cls}" data-do="${what}"${id ? ` data-id="${esc(id)}"` : ''}${label ? ` aria-label="${esc(name)}: ${esc(label)}"` : ''}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`, field = (name, label, v = '', o = '') => `<label>${esc(label)}<input class="f" name="${name}" autocomplete="off" value="${esc(v ?? '')}" ${o}></label>`, help = text => `<p class="mut" style="margin-top:-8px">${esc(text)}</p>`;
const head = (name, buttons = '', note = '') => `<div class="row head"><div class="grow"><h2>${esc(name)}</h2>${note ? `<p class="mut">${esc(note)}</p>` : ''}</div>${buttons}</div>`;
const options = (map, now) => Object.entries(map).map(([id, name]) => `<option value="${esc(id)}"${id === now ? ' selected' : ''}>${esc(name)}</option>`).join('');
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.className = ''; });
function form(title, body, button, go, cls = 'p', wide = false) {
  dlg.className = wide ? 'wide' : '';
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,select,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); if (send.disabled) return; send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (['conflict', 'denied'].includes(x.code)) { dlg.close(); toast(r); return start(); } }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const KV = window.KVIETIMAI({ esc, t, btn, tag, head, form, field, help, options, read, errT, toast, edit: () => false });

async function start() {
  try {
    const key = new URLSearchParams(location.hash.slice(1)).get('k'); if (key) return await join(key);
    if (!await api.session()) return location.replace('app');
    me = await api.guest.mine(); if (!me) return location.replace('app');
    /* svečias komandos neturi, todėl jos kalbą pasako my_guest */
    if (!KALBA.set(me.lang)) draw();
  } catch (e) { console.error(e); $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`; }
}

/* ---------- prisijungimas su nuoroda ---------- */
const plain = s => s.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '.').replace(/^\.|\.$/g, '');
const card = (title, text) => { $('app').innerHTML = `<main class="login"><div><h1 class="s">${k(title)}</h1><p>${k(text)}</p><a class="b p go" style="justify-content:center" href="app">${k('signIn')}</a></div></main>`; };
async function join(key) {
  let who; try { who = await api.team('join_info', { key }); } catch (e) { if (e.code === 'module_off') return card('closed', 'closedText'); if (e.code !== 'bad_link') throw e; return card('badLink', 'badLinkText'); }
  if (!who.guest) return location.replace('kandidatas.html' + location.hash);
  const session = await api.session(); if (!session && KALBA.set(who.lang)) return;
  const now = session ? (await api.access().catch(() => null))?.name : '', pw = (id, name) => `<label>${t(name)}<input class="f" id="${id}" type="password" autocomplete="new-password"></label>`;
  $('app').innerHTML = `<main class="login"><div><h1 class="s">${k(who.username ? 'resetTitle' : 'joinTitle')}</h1><p>${esc(who.team)}</p><p>${k(who.username ? 'resetText' : 'joinText', { name: who.name, user: who.username })}</p>${now ? `<p class="err">${k('other', { name: now })}</p>` : ''}
    <form id="form" novalidate>${who.username ? '' : `<label>${t('username')}<input class="f" id="user" autocomplete="username" autocapitalize="none" spellcheck="false" maxlength="40" value="${esc(plain(who.name).slice(0, 40))}"></label><p>${k('userNote')}</p>`}${pw('pw', 'newPassword')}${pw('pw2', 'repeat')}<p class="err" id="err" role="alert" hidden></p><button class="b p" id="send">${k('join')}</button></form></div></main>`;
  $('form').onsubmit = async e => {
    e.preventDefault(); const p = $('pw').value, err = $('err'), send = $('send'); err.hidden = true; send.disabled = true;
    let text = p.length < 10 ? T('pwShort') : p !== $('pw2').value ? T('pwDiffer') : '', done = null;
    if (!text) try { done = await api.team('join', { key, username: who.username || $('user').value.trim().toLowerCase(), password: p }); } catch (x) { console.warn(x); text = errT(x); }
    if (!done) { send.disabled = false; err.textContent = text; err.hidden = false; return; }
    history.replaceState(null, '', location.pathname); /* nuoroda jau panaudota */
    try { await api.signIn(done.username, p); await start(); } catch (x) { console.warn(x); location.replace('app'); }
  };
}

/* ---------- mokymai ---------- */
const one = id => me.calls.find(c => c.id === id), open = () => decodeURIComponent(location.hash).match(/^#s\/(.+)/)?.[1];
const st = c => tag(I('states')[c.state], { draft: 'soon', offered: 'soon', open: 'good' }[c.state] || 'none');
function draw() {
  const id = open(), c = id && one(id);
  $('app').innerHTML = `<header class="top"><h1>${k('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main><div class="narrow">${id ? page(c) : `${head(I('hello', { name: me.name }), btn('make', I('new'), 'p'), I('team', { team: me.team, org: me.org, date: me.until }))}
    ${me.calls.length ? `<section class="box">${me.calls.map(c => `<a class="li go" href="#s/${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${esc([KV.when(c), c.place, c.n && `${I('yes')}: ${c.n.yes}`].filter(Boolean).join(' · '))}</span></span>${st(c)}</a>`).join('')}</section>` : `<p class="box">${k('none')}</p>`}`}</div></main>`;
}
function page(c) {
  const top = `<a class="back" href="#">← ${k('all')}</a>`; if (!c) return `${top}<p class="box">${k('gone')}</p>`;
  const row = (key, n) => n === null || n === undefined ? '' : `<dt>${k(key)}</dt><dd>${esc(n)}</dd>`;
  return `${top}${head(c.title, st(c))}${c.state === 'draft' ? `${c.back ? `<p class="tip warn">${k('back', { note: c.back })}</p>` : ''}<div class="row">${btn('send', I('send'), 'p', c.id)}${btn('change', T('mok.edit'), '', c.id)}${btn('drop', I('drop'), 'bad', c.id)}</div>` : c.state === 'offered' ? `<section class="box"><p>${k('offeredText')}</p><div class="row" style="margin-top:14px">${btn('take', I('take'), '', c.id)}</div></section>` : ''}
    ${c.n ? `<section class="box"><h3>${k('people')}</h3>${c.state === 'open' ? `<p class="mut">${k('openText')}</p>` : ''}<dl style="margin-top:14px">${row('yes', c.n.yes)}${row('maybe', c.n.maybe)}${row('picked', c.n.picked)}${row('went', c.n.went)}</dl>${c.names ? `<h4>${k(c.state === 'done' ? 'namesDone' : 'names')}</h4><ul>${c.names.map(x => `<li>${esc(x)}</li>`).join('')}</ul>` : `<p class="mut" style="margin-top:14px">${k('namesNo')}</p>`}</section>` : ''}${KV.facts(c)}`;
}
const act = async (text, what, ...args) => { const r = await api.guest[what](...args); me = await api.guest.mine(); if (!me) return location.replace('app'); draw(); if (text) toast(text); return r; };
const edit = c => KV.callForm(c, '', async (p, name, data) => { const id = await act(I('saved'), 'save', c?.id ?? null, c?.version ?? null, p, name, data); location.hash = 's/' + id; });
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), make: () => edit(null), change: id => edit(one(id)),
  send: id => { const c = one(id); form(I('sendSure', { name: c.title }), `<p>${k('sendText')}</p>`, I('send'), async () => { await act(I('sent'), 'to', c.id, c.version, 'offered'); }); },
  take: (id, b) => { const c = one(id); b.disabled = true; return act(I('taken'), 'to', c.id, c.version, 'draft').catch(e => { console.warn(e); toast(errT(e)); return start(); }); },
  drop: id => { const c = one(id); form(I('dropSure', { name: c.title }), `<p>${k('dropText')}</p>`, I('drop'), async () => { await act(I('dropped'), 'to', c.id, c.version, 'cancelled'); location.hash = ''; }, 'c'); },
  callFile: async (id, b) => {
    const c = one(id), tab = /pdf|image/.test(c.type) ? window.open('', '_blank') : null; b.disabled = true;
    try { const f = await api.guest.file(id), url = URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data), x => x.charCodeAt(0))], { type: f.type })); if (tab) tab.location = url; else { const a = document.createElement('a'); a.href = url; a.download = f.name; a.click(); } setTimeout(() => URL.revokeObjectURL(url), 60000); }
    catch (e) { tab?.close(); console.warn(e); toast(errT(e)); } b.disabled = false;
  },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do]?.(b.dataset.id, b); });
addEventListener('hashchange', () => { if (/^#k=/.test(location.hash)) return start(); if (me) { draw(); scrollTo(0, 0); } });
start();
})();
