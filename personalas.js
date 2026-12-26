/* Personalas: narių sąrašas, nario kortelė, dokumentai.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'kom';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), k = (key, v) => t('kom.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
const L = window.LAIKAS, roleName = r => T('mis.roles')[r] || r, kindName = d => T('kom.kinds')[d.kind] || d.kind;

let access = null, team = null, state = null, card = null, sheet = null, cardOf = '', find = '', role = '';
const open1 = () => state?.crew.find(c => c.id === location.hash.slice(1)), canEdit = () => state.level >= 2;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

/* ---------- paleidimas ---------- */
async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !(team.levels[M] >= 1)) return location.replace('app');
    if (window.TEKSTAI[team.lang]) window.TKalba = document.documentElement.lang = team.lang;
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() {
  const next = await api.crew.list(team.id), id = location.hash.slice(1), c = next.level >= 2 && next.crew.some(c => c.id === id) ? await api.crew.card(id) : null;
  const f = next.crew.some(c => c.id === id) ? await api.form.crew(id) : null;
  state = next; if (location.hash.slice(1) !== id) return;
  sheet = f; card = c; cardOf = c ? id : ''; draw();
}
/* grįžus į langą parodomi kitų žmonių pakeitimai; atidarytas dialogas netrikdomas */
const quiet = () => { if (team && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- langai ---------- */
function shell(body) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === M)).join('')}</nav></div></div>
    <h1>${k('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
/* būsena: bad – trukdo vykti arba reikia sutvarkyti, soon – greit baigsis */
const tone = d => ['gerai'].includes(d.state) ? 'good' : d.state === 'baigiasi' ? 'soon' : d.state === 'neturi' ? 'none' : d.travel ? 'bad' : 'soon';
const stateText = d => T('kom.states.' + (d.state === 'gerai' && !d.until ? 'geraiBe' : d.state), { date: d.until });
const todo = c => c.docs.filter(d => ['bad', 'soon'].includes(tone(d))), blocks = c => c.docs.filter(d => tone(d) === 'bad');
const tag = d => `<span class="tag ${{ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)]}">${esc(kindName(d))}: ${esc(stateText(d))}</span>`;
const roles = c => `${esc(roleName(c.role))}${c.also.length ? `, ${k('alsoShort', { list: c.also.map(roleName).join(', ').toLowerCase() })}` : ''}`;

function draw() {
  const focus = document.activeElement?.dataset?.key, x = open1();
  if (x) drawCard(x); else drawList();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function drawList() {
  const on = state.crew.filter(c => c.active), good = on.filter(c => c.ok), rest = on.reduce((s, c) => s + todo(c).filter(d => !blocks(c).includes(d)).length, 0);
  const num = (name, n, note = '', bad) => `<div class="rot${bad ? ' lack' : ''}"><span>${name}</span><strong>${n}</strong>${note ? `<span>${note}</span>` : ''}</div>`;
  shell(`<div class="row head"><h2 class="grow">${k('all')}</h2>${canEdit() ? `<button class="b p" data-do="add">${k('add')}</button>` : ''}</div>
    ${location.hash.length > 1 ? `<p class="tip warn">${k('gone')}</p>` : ''}
    <div class="rots">${num(k('members'), on.length)}${num(k('ready'), k('of', { n: good.length, all: on.length }), '', good.length < on.length)}${num(k('attention'), rest, k('attentionNote'))}</div>
    ${state.crew.length ? `<section class="box"><div class="filter"><label>${k('search')}<input class="f" type="search" id="find" autocomplete="off" value="${esc(find)}"></label>
      <label>${k('role')}<select class="f" id="role"><option value="">${k('anyRole')}</option>${state.roles.map(r => `<option value="${r}"${r === role ? ' selected' : ''}>${esc(roleName(r))}</option>`).join('')}</select></label></div><div id="rows">${rows()}</div></section>` : `<p class="box">${k('none')}</p>`}`);
}
/* pirmi rodomi tie, kurie negali vykti */
function rows() {
  const plain = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, ''), order = c => !c.active ? 3 : !c.ok ? 0 : todo(c).length ? 1 : 2;
  const list = state.crew.filter(c => plain(c.name).includes(plain(find.trim())) && (!role || c.role === role || c.also.includes(role))).sort((a, b) => order(a) - order(b) || a.name.localeCompare(b.name, 'lt'));
  return list.map(c => `<a class="li person" href="#${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.name)}</b><span class="mut">${roles(c)}</span></span><span class="docs">${!c.active ? `<span class="tag none">${k('offTag')}</span>` : `<span class="tag ${c.ok ? 'good' : ''}">${k(c.ok ? 'ready' : 'notReady')}</span>${blocks(c).map(tag).join('')}`}</span></a>`).join('') || `<p class="mut">${k('notFound')}</p>`;
}
function drawCard(c) {
  const edit = canEdit(), bad = blocks(c), soon = todo(c).filter(d => !bad.includes(d) && d.state === 'baigiasi'), v = cardOf === c.id ? card.data.card : null;
  const list = a => a.map(d => kindName(d).toLowerCase()).join(', '), row = f => `<dt>${esc(T('kom.fields')[f])}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? link(f, v[f]) : k('empty')}</dd>`;
  shell(`<a class="back" href="#">← ${k('all')}</a>
    <div class="row head"><div class="grow"><h2>${esc(c.name)}</h2><p class="mut">${roles(c)}</p></div>${edit && v ? `<button class="b" data-do="edit">${t('edit')}</button>` : ''}</div>
    <section class="box can${!c.active ? '' : c.ok ? ' yes' : ' no'}"><h3>${!c.active ? k('off') : c.ok ? k('can') : k('cannot')}</h3>${c.active && bad.length ? `<p>${k('why', { list: list(bad) })}</p>` : ''}${c.active && soon.length ? `<p>${k('soon', { list: list(soon) })}</p>` : ''}</section>
    <section class="box"><h3>${k('docs')}</h3><p class="mut" style="margin:-6px 0 8px">${k('docsNote')}</p>${c.docs.map(d => `<div class="li"><span class="grow"><b>${esc(kindName(d))}</b>${d.travel ? ` <span class="mut">${k('must')}</span>` : ''}<span class="mut sub">${d.checked ? k('checked', { date: d.checked, by: d.by }) : ''}</span></span><span class="tag ${{ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)]}">${esc(stateText(d))}</span>${edit ? `<button class="b" data-do="doc" data-kind="${d.kind}" data-key="d${d.kind}" aria-label="${k('mark')}: ${esc(kindName(d))}">${k('mark')}</button>` : ''}</div>`).join('')}</section>
    ${sheet && (sheet.parts || sheet.see_health) ? `<section class="box"><h3>${t('ank.title')}</h3><div class="row"><p class="grow mut">${t('ank.checked', { date: sheet.checked })}</p><button class="b" data-do="sheet" data-key="sheet">${t('ank.open')}</button></div></section>` : ''}
    ${!edit ? `<p class="tip">${k('hidden')}</p>` : !v ? `<p class="mut">${t('loading')}</p>` : `<section class="box"><h3>${k('contacts')}</h3><dl>${['phone', 'email', 'workplace', 'position', 'langs', 'licence_no'].map(row).join('')}</dl></section>
    <section class="box"><h3>${k('kin')}</h3><p class="mut" style="margin:-6px 0 12px">${k('kinNote')}</p><div class="kins">${[1, 2].map(n => v[`kin${n}_name`] || v[`kin${n}_phone`] || n === 1 ? `<dl>${['name', 'rel', 'phone'].map(f => row(`kin${n}_${f}`)).join('')}</dl>` : '').join('')}</div></section>
    <section class="box"><h3>${k('log')}</h3><p class="mut" style="margin:-6px 0 10px">${k('logNote')}</p>${card.log.map(r => `<div class="li"><span class="mut when">${esc(L.show(r.at, L.HOME))}</span><span class="grow"><b>${esc(r.by || T('kom.system'))}</b> ${esc(logText(r))}</span></div>`).join('')}</section>`}`);
}
const link = (f, v) => f === 'email' ? `<a href="mailto:${esc(v)}">${esc(v)}</a>` : f.endsWith('phone') ? `<a href="tel:${esc(v.replace(/[^+\d]/g, ''))}">${esc(v)}</a>` : esc(v);
function logText({ action, detail: d }) {
  if (action === 'doc') return T('kom.logs.' + (d.until ? 'docUntil' : 'doc'), { kind: kindName(d), date: d.until });
  const w = key => T('kom.logWhat.' + key, key === 'role' ? { from: roleName(d.role.from), to: roleName(d.role.to) } : {});
  if (action === 'edited' && Object.keys(d).length === 1 && 'active' in d) return w(d.active ? 'on' : 'off');
  const what = Object.keys(d).flatMap(key => key === 'card' ? [...new Set(d.card.map(f => T('kom.logFields')[f]))] : key === 'active' ? w(d.active ? 'on' : 'off') : w(key));
  return T('kom.logs.' + action, { what: what.join(', ') });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.className = ''; });
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
function editMember(c, was) {
  const v = was?.card || {}, f = (name, type = 'text') => `<label>${esc(T('kom.fields')[name])}<input class="f" name="c_${name}" type="${type}" maxlength="200" autocomplete="off" value="${esc(v[name])}"></label>`;
  form(c ? T('edit') : T('kom.add'), `<p class="mut">${k('demo')}</p><label>${t('fullName')}<input class="f" name="name" maxlength="100" autocomplete="off" value="${esc(was?.name)}"></label>
    <label>${k('role')}<select class="f" name="role">${state.roles.map(r => `<option value="${r}"${r === was?.role ? ' selected' : ''}>${esc(roleName(r))}</option>`).join('')}</select></label>
    <details class="doc"${was?.also.length ? ' open' : ''}><summary>${k('also')}</summary>${state.roles.map(r => `<label class="tick"><input type="checkbox" name="also" value="${r}" ${was?.also.includes(r) ? 'checked' : ''}><span>${esc(roleName(r))}</span></label>`).join('')}</details>
    <fieldset class="doc"><legend>${k('contacts')}</legend>${f('phone', 'tel')}${f('email', 'email')}${f('workplace')}${f('position')}${f('langs')}${f('licence_no')}</fieldset>
    ${[1, 2].map(n => `<fieldset class="doc"><legend>${k('kinN', { n })}</legend>${f(`kin${n}_name`)}${f(`kin${n}_rel`)}${f(`kin${n}_phone`, 'tel')}</fieldset>`).join('')}
    ${c ? `<label class="tick"><input type="checkbox" name="off" ${was.active ? '' : 'checked'}><span>${k('off')}</span></label>` : ''}`, T('save'), async data => {
    if (!data.get('name').trim()) return T('errors.bad_name');
    const next = { name: data.get('name'), role: data.get('role'), also: data.getAll('also'), active: !data.get('off'), card: Object.fromEntries([...data].filter(([n]) => n.startsWith('c_')).map(([n, x]) => [n.slice(2), x])) };
    const id = await api.crew.save(team.id, c?.id || null, was || null, next);
    if (!c) { history.pushState(null, '', '#' + id); scrollTo(0, 0); }
    toast(T('saved')); await load();
  });
}
function editDoc(c, d) {
  form(kindName(d), `${d.yearly ? `<p>${k('yearly')}</p>` : `<label>${k(d.dated ? 'until' : 'untilOpt')}<input class="f" type="date" name="until" value="${esc(d.until)}"></label>`}`, T('kom.docSave'), async data => {
    const until = data.get('until') || ''; if ($('dform').elements.until?.validity.badInput || (d.dated && !until)) return T('kom.needDate');
    await api.ready.doc(c.id, d.kind, until); toast(T('saved')); await load();
  });
}

function showSheet() {
  dlg.className = 'wide';
  dlg.innerHTML = `<div class="in"><h2>${t('ank.title')}: ${esc(open1().name)}</h2><div class="sheet">${window.ANKETA.view(sheet)}</div><p class="err" id="derr" role="alert" hidden></p><div class="ft"><button class="b p" data-do="close">${t('done')}</button></div></div>`;
  dlg.showModal(); dlg.scrollTop = 0;
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), sheet: showSheet, health: b => window.ANKETA.health(b).catch(e => toast(errT(e))), add: () => editMember(), edit: () => editMember(open1(), card.data), doc: b => { const c = open1(); editDoc(c, c.docs.find(d => d.kind === b.dataset.kind)); },
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('input', e => { if (e.target.id === 'find') find = e.target.value; else if (e.target.id === 'role') role = e.target.value; else return; $('rows').innerHTML = rows(); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!state) return; card = null; sheet = null; cardOf = ''; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', () => { if (document.activeElement?.id !== 'find') quiet(); }); addEventListener('online', quiet);
start();
})();
