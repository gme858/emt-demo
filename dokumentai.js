/* Misijos dokumentai: aplankai, jų dokumentai ir teisės.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<misija>[/<aplankas>], be misijos – misijų sąrašas. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('dok.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const MAX = 5242880, ACCEPT = '.pdf,.jpg,.jpeg,.png,.docx,.xlsx,.pptx';
let access = null, team = null, D = null, mine = [];
const route = () => { const [id, folder] = location.hash.slice(1).split('/').map(decodeURIComponent); return { id: id || '', folder: folder || '' }; };
const link = (folder = '') => `#${encodeURIComponent(route().id)}${folder ? '/' + encodeURIComponent(folder) : ''}`;
const byId = id => D.folders.find(f => f.id === id), kids = id => D.folders.filter(f => (f.parent || '') === id), here = () => byId(route().folder);
const hasMis = () => APLIKACIJOS(team).some(a => a.id === 'mis' && a.href);

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 6000); }

/* misijos narys šį langą atidaro ir neturėdamas Misijų modulio teisės */
async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.dok) window.TKalba = document.documentElement.lang = team.lang;
    await load();
  } catch (e) {
    console.error(e); const gone = ['mission_not_found', 'module_off'].includes(e.code);
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.' + e.code) : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="app">${t('home')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() {
  const { id } = route(); if (!id) { mine = await api.folders.mine(); if (!route().id) { D = null; draw(); } return; }
  const next = await api.folders.state(id); if (route().id === id) { D = next; draw(); }
}
const quiet = () => { if (team && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- skaičiavimai ---------- */
const size = n => n < 1048576 ? `${Math.max(1, Math.round(n / 1024))} KB` : `${new Intl.NumberFormat('lt-LT', { maximumFractionDigits: 1 }).format(n / 1048576)} MB`;
const total = f => f.docs.length + f.auto.length + kids(f.id).reduce((a, k) => a + total(k), 0);
const path = f => f ? [...path(byId(f.parent)), f] : [];
/* artimiausias aplankas, turintis savo nustatymą */
const baseOf = f => f.base ?? baseOf(byId(f.parent));
const canFix = (f, d) => f.level >= 3 || (f.level >= 2 && d.mine), canDrop = (f, d) => f.level >= 4 || (f.level >= 2 && d.mine);
const when = x => L.show(x, L.HOME), shown = type => /pdf|image/.test(type);
/* ko kelti nereikia: tai jau pildoma kituose misijos languose */
function live(f) {
  const id = encodeURIComponent(route().id), inv = APLIKACIJOS(team).some(a => a.id === 'inv' && a.href), out = [];
  if (D.mission >= 1 && !ISJUNGTA(team, 'vyk') && f.key === 'travel' && T('mis.partList').vykimas) out.push(['travel', `vykimas.html#${id}`]);
  if (inv && ['logistics', 'pharmacy'].includes(f.key)) out.push(['inv', `inventorius.html#m/${id}`]);
  if (D.mission >= 1 && !ISJUNGTA(team, 'kli') && f.key === 'sitrep_emtcc') out.push(['klinika', `klinika.html#${id}`]);
  return out;
}

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
const ICON = '<svg width="34" height="30" viewBox="0 0 34 30" fill="currentColor" aria-hidden="true"><path d="M2 5a3 3 0 0 1 3-3h8l4 4h12a3 3 0 0 1 3 3v16a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3z"/></svg>';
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
  const focus = document.activeElement?.dataset?.key, { id } = route();
  if (!id) return shell(`${hasMis() ? `<a class="back" href="misijos.html">← ${s('all')}</a>` : ''}<div class="head"><h2>${s('mine')}</h2></div>${mine.length ? `<div class="ms">${mine.map(m => `<a class="m" href="#${esc(encodeURIComponent(m.id))}"><span><b>${esc(m.name)}</b><span class="mut">${esc([T('mis.kinds')[m.kind], m.country].filter(Boolean).join(' · '))}</span></span></a>`).join('')}</div>` : `<p class="box">${s('mineNone')}</p>`}`);
  const f = here(), up = path(f);
  shell(`${f ? `<nav class="path" aria-label="${s('folders')}"><a href="${link()}">← ${s('root')}</a>${up.slice(0, -1).map(x => `<span>/</span><a href="${link(x.id)}">${esc(x.name)}</a>`).join('')}</nav>` : D.mission >= 1 && hasMis() ? `<a class="back" href="misijos.html#${esc(id)}">← ${s('backTo', { name: D.name })}</a>` : `<a class="back" href="dokumentai.html">← ${s('mine')}</a>`}
    ${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}
    ${f ? folder(f) : `<div class="head row"><div class="grow"><h2>${esc(D.name)}</h2><p class="mut">${esc([D.country, D.place].filter(Boolean).join(' · '))}</p></div>${D.manage ? btn('newFolder', V('newFolder')) : ''}</div>
      ${D.folders.length ? grid('') : `<p class="box">${s(D.manage ? 'noFolders' : 'notMember')}</p>`}${D.manage ? journal() : ''}`}`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
const grid = id => `<div class="fold">${kids(id).map(f => { const n = total(f); return `<a href="${link(f.id)}" data-key="f${esc(f.id)}">${ICON}<b>${esc(f.name)}</b><span class="${n ? '' : 'none'}">${esc(n ? V('count', { n }) : V('countNone'))}</span></a>`; }).join('')}</div>`;
function folder(f) {
  const sub = kids(f.id), sys = live(f), wait = f.expected.filter(x => !f.docs.some(d => d.slot === x)), warn = V('warn')[f.key];
  const own = f.rights?.length ? ` · ${V('extra', { n: f.rights.length })}` : '';
  return `<div class="head row"><div class="grow"><h2>${esc(f.name)}</h2>${D.manage ? `<p class="mut">${esc(V('now', { level: V('levels')[baseOf(f)].toLowerCase() }) + own)}</p>` : f.level ? `<p class="mut">${esc(V('levels')[f.level])}</p>` : ''}</div>${D.manage ? `${!sub.length && path(f).length < 4 ? btn('newFolder', V('newSub'), '', f.id) : ''}${btn('editFolder', V('edit'))}${btn('rights', V('rights'))}` : ''}</div>
    ${f.strict ? `<p class="tip" style="margin:0">${s('strict')}</p>` : ''}${warn ? `<p class="drill">${esc(warn)}</p>` : ''}${f.level ? '' : `<p class="tip" style="margin:0">${s('pathOnly')}</p>`}
    ${sub.length ? `<section class="box"><div class="row"><h3 class="grow">${s('inside')}</h3>${D.manage && path(f).length < 4 ? btn('newFolder', V('newSub'), '', f.id) : ''}</div><div style="margin-top:14px">${grid(f.id)}</div></section>` : ''}
    ${f.level ? `<section class="box"><div class="row"><h3 class="grow">${s('docs')}</h3>${f.level >= 2 ? btn('add', V('add'), 'p') : ''}</div>${f.docs.length ? f.docs.map(d => doc(f, d)).join('') : f.auto.length ? '' : `<p class="mut">${s('empty')}</p>`}
      ${f.auto.map(a => `<div class="li"><span class="grow"><b>${esc(a.kind === 'crew' ? a.info.name : V('team', { n: a.info.no }))}</b><span class="mut">${esc([V(a.kind === 'crew' ? 'fromCrew' : 'auto'), a.info.on && V('approvedOn', { date: a.info.on })].filter(Boolean).join(' · '))}</span></span>${btn('auto', V(shown(a.info.type) ? 'open' : 'download'), '', `${a.kind}/${a.ref}`)}</div>`).join('')}</section>` : ''}
    ${f.expected.length ? `<section class="box"><h3>${s('expected')}</h3>${f.expected.map((x, i) => `<div class="li"><span class="grow">${esc(x)}</span>${wait.includes(x) ? `${tag(V('waits'), 'none')}${f.level >= 2 ? btn('add', V('add'), '', String(i), ` aria-label="${s('add')}: ${esc(x)}"`) : ''}` : tag(V('has'), 'good')}</div>`).join('')}</section>` : ''}
    ${sys.length ? `<section class="box"><h3>${s('live')}</h3><p class="mut" style="margin:-6px 0 14px">${s('liveNote')}</p><div class="tiles">${sys.map(([k, href]) => `<a class="part" href="${esc(href)}"><b>${esc(V('links')[k][0])}</b><span class="mut">${esc(V('links')[k][1])}</span></a>`).join('')}</div></section>` : ''}
    ${f.gone?.length ? `<section class="box"><h3>${s('gone')}</h3>${f.gone.map(d => `<div class="li"><span class="grow">${esc(d.title)}</span>${btn('restore', V('restore'), '', d.id, ` aria-label="${s('restore')}: ${esc(d.title)}"`)}</div>`).join('')}</section>` : ''}`;
}
function doc(f, d) {
  const [x, ...old] = d.files, open = (y, cls) => btn('open', V(shown(y.type) ? 'open' : 'download'), cls, `${d.id}/${y.no}`, ` aria-label="${s(shown(y.type) ? 'open' : 'download')}: ${esc(d.title)}${y === x ? '' : `, ${s('version', { n: y.no })}`}"`), about = y => [V('by', { by: y.by, date: when(y.at) }), size(y.size)].join(' · ');
  return `<div class="li"><span class="grow"><b>${esc(d.title)}</b><span class="mut">${esc([d.slot !== d.title && d.slot, about(x)].filter(Boolean).join(' · '))}</span></span>${open(x, '')}${canFix(f, d) ? btn('editDoc', V('edit'), '', d.id, ` aria-label="${s('edit')}: ${esc(d.title)}"`) : ''}
    ${old.length ? `<details class="old"><summary>${s('versions', { n: old.length })}</summary>${old.map(y => `<div class="li"><span class="grow">${s('version', { n: y.no })}<span class="mut">${esc(about(y))}</span></span>${open(y, '')}</div>`).join('')}</details>` : ''}</div>`;
}
const level = n => n == null ? V('like') : V('levels')[n].toLowerCase();
function logText({ action, detail: d }) {
  if (action !== 'rights') return V('logs.' + action, d);
  const what = [d.base && `${V('base').toLowerCase()} – ${level(d.base.to)}`, ...d.people.map(p => `${p.name} – ${p.to == null ? V('asAll').toLowerCase() : level(p.to)}`)].filter(Boolean).join('; ');
  return V('logs.rights', { name: d.name, what });
}
const journal = () => `<section class="box"><h3>${s('log')}</h3><p class="mut" style="margin:-6px 0 10px">${s('logNote')}</p>${D.log.map(r => `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(r.by_name)}</b> ${esc(logText(r))}</span></div>`).join('') || `<p class="mut">${s('logNone')}</p>`}</section>`;

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,select,textarea,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const done = async (what, ...args) => { await api.folders[what](...args); await load(); toast(T('saved')); };
const sure = (title, body, button, go) => form(title, body, button, go, 'c');
const field = (name, label, value, extra = '', note = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}>${note ? `<span class="mut">${esc(note)}</span>` : ''}</label>`;
const pick = (name, label, all, value) => `<label>${esc(label)}<select class="f" name="${name}">${all.map(([v, x]) => `<option value="${esc(v)}"${String(v) === String(value) ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
const slots = (f, value) => f.expected.length ? pick('slot', V('slot'), [['', V('other')], ...f.expected.map(x => [x, x])], value) : '';
const upload = (label, note, multiple = '') => `<label>${esc(label)}<input class="f" style="padding-top:10px" type="file" name="file" accept="${ACCEPT}" ${multiple}><span class="mut">${esc(note)}</span></label>`;
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });

function add(i) {
  const f = here(), slot = i === '' ? '' : f.expected[+i];
  form(V('addTitle', { name: f.name }), `${V('warn')[f.key] ? `<p class="drill">${esc(V('warn')[f.key])}</p>` : ''}${upload(V('file'), V('fileNote'), 'multiple')}${slots(f, slot)}${field('title', V('name'), slot, 'maxlength="200"', V('nameNote'))}`, V('add'), async d => {
    const files = d.getAll('file').filter(x => x.size); if (!files.length) return T('errors.need_file');
    const big = files.find(x => x.size > MAX); if (big) return `${big.name}: ${T('errors.big_file')}`;
    /* laukiamas dokumentas ir pavadinimas tinka tik vienam failui */
    const one = files.length === 1; let ok = 0;
    for (const x of files) {
      try { await api.folders.add(f.id, { title: (one && d.get('title').trim()) || x.name.replace(/\.[^.]+$/, '').slice(0, 200), slot: one ? d.get('slot') || '' : '', name: x.name, data: await read(x) }); ok++; }
      catch (e) { if (ok) await load(); if (one) throw e; dlg.close(); toast(V('someFailed', { ok, all: files.length, name: x.name, why: errT(e) })); return true; }
    }
    await load(); toast(V('added', { n: ok }));
  });
}
function editDoc(id) {
  const f = here(), d = f.docs.find(x => x.id === id), to = D.folders.filter(x => x.level >= 2 || x === f).map(x => [x.id, path(x).map(y => y.name).join(' / ')]);
  form(V('editDoc'), `${field('title', V('name'), d.title, 'maxlength="200"')}${pick('folder', V('folder'), to, f.id)}<div id="slotbox">${slots(f, d.slot)}</div>${upload(V('newVersion'), V('newVersionNote'))}${canDrop(f, d) ? `<button type="button" class="b bad" data-do="drop" data-id="${esc(id)}">${s('remove')}</button>` : ''}`, T('save'), async x => {
    const file = x.get('file'), title = x.get('title').trim(), folder = x.get('folder'), slot = x.get('slot') || ''; let v = d.version;
    if (!title) return T('errors.need_title'); if (file.size > MAX) return T('errors.big_file');
    if (file.size) { await api.folders.version(id, v, file.name, await read(file)); v++; }
    if (title !== d.title || folder !== f.id || slot !== d.slot) { try { await api.folders.saveDoc(id, v, { title, slot, folder }); } catch (e) { await load(); throw e; } }
    await load(); toast(T('saved'));
  });
  $('dform').folder.onchange = e => { $('slotbox').innerHTML = slots(byId(e.target.value), ''); };
}
function drop(id) { const d = here().docs.find(x => x.id === id); sure(V('removeSure', { name: d.title }), `<p>${s('removeText')}</p>`, V('remove'), () => done('removeDoc', id, d.version)); }
function saveFolder(f, parent) {
  form(V(f ? 'editFolder' : parent ? 'newSub' : 'newFolder'), `${field('name', V('folderName'), f?.name, 'maxlength="120"')}<label>${s('expectedEdit')}<textarea class="f" name="expected" maxlength="4000">${esc(f?.expected.join('\n'))}</textarea><span class="mut">${s('expectedNote')}</span></label>${f ? `<button type="button" class="b bad" data-do="dropFolder">${s('removeFolder')}</button>` : ''}`, T('save'), d => d.get('name').trim() ? done('save', route().id, { id: f?.id, parent, version: f?.version, name: d.get('name'), expected: d.get('expected').split('\n').map(x => x.trim()).filter(Boolean) }) : T('errors.need_name'));
}
function dropFolder() {
  const f = here(); sure(V('removeSure', { name: f.name }), `<p>${s('removeFolderText')}</p>`, V('removeFolder'), async () => { await api.folders.remove(f.id, f.version); location.hash = link(f.parent || ''); });
}
function rights() {
  const f = here(), parent = byId(f.parent), lv = V('levels').map((x, i) => [i, x]), name = p => `${p.name}${p.member ? '' : ` (${V('notMemberMark')})`}`;
  const people = new Map(D.people.map(p => [p.id, p])), row = (id, label, value) => `<label class="rr"><span>${esc(label)}</span><select class="f" name="u:${esc(id)}">${[['', V('asAll')], ...lv].map(([v, x]) => `<option value="${v}"${String(v) === String(value) ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
  const free = () => `<option value="">${s('pickPerson')}</option>${D.people.filter(p => !document.querySelector(`[name="u:${CSS.escape(p.id)}"]`)).map(p => `<option value="${esc(p.id)}">${esc(name(p))}</option>`).join('')}`;
  form(V('rightsTitle', { name: f.name }), `${pick('base', V('base'), [...(parent ? [['', V('asParent', { name: parent.name, level: V('levels')[baseOf(parent)].toLowerCase() })]] : []), ...lv], f.base ?? '')}
    <div><h3>${s('people')}</h3><p class="mut">${s('peopleNote')}</p></div><div id="rlist">${f.rights.map(r => row(r.user, people.has(r.user) ? name(people.get(r.user)) : r.name, r.level)).join('')}</div><label>${s('addPerson')}<select class="f" id="radd"></select></label><p class="tip" style="margin:0">${s('rightsNote')}</p>`, T('save'), d => {
    const map = {}; for (const [k, v] of d) if (k.startsWith('u:') && v !== '') map[k.slice(2)] = +v;
    return done('rights', f.id, f.version, d.get('base') === '' ? null : +d.get('base'), map);
  });
  const list = $('radd'); list.innerHTML = free();
  list.onchange = () => { const id = list.value; if (!id) return; $('rlist').insertAdjacentHTML('beforeend', row(id, name(people.get(id)), 1)); list.innerHTML = free(); $('rlist').lastElementChild.querySelector('select').focus(); };
}
async function show(b, get, code) {
  /* kodo paprašoma prieš atidarant skirtuką, kad langas liktų matomas */
  if (code && !await api.code.fresh()) try { await window.KODAS(); } catch { return; }
  const inTab = b.textContent === V('open'), tab = inTab ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const f = await get(), url = URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data), x => x.charCodeAt(0))], { type: f.type }));
    if (tab) tab.location = url; else { const a = document.createElement('a'); a.href = url; a.download = f.name; a.click(); }
    setTimeout(() => URL.revokeObjectURL(url), 60000);
  } catch (e) { tab?.close(); if (e.code !== 'cancelled') { console.warn(e); toast(errT(e)); } }
  b.disabled = false;
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const direct = p => p.catch(e => { console.warn(e); toast(errT(e)); return load(); }).catch(e => console.warn(e));
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), add: b => add(b.dataset.id), editDoc: b => editDoc(b.dataset.id), drop: b => drop(b.dataset.id), rights, dropFolder,
  newFolder: b => saveFolder(null, b.dataset.id || null), editFolder: () => saveFolder(here(), null),
  restore: b => direct(done('restore', b.dataset.id, here().gone.find(d => d.id === b.dataset.id).version)),
  open: b => { const [id, no] = b.dataset.id.split('/'); show(b, () => api.folders.file(id, +no), here().strict); },
  auto: b => { const [kind, ...ref] = b.dataset.id.split('/'); show(b, () => api.folders.auto(route().id, kind, ref.join('/')), kind === 'crew'); },
  menu: b => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; if (D && route().id) { draw(); scrollTo(0, 0); } load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
