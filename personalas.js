/* Personalas: narių sąrašas, nario kortelė, dokumentai.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'kom';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), k = (key, v) => t('kom.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
const L = window.LAIKAS, roleName = r => T('mis.roles')[r] || r, kindName = d => T('kom.kinds')[d.kind] || d.kind;

let access = null, team = null, state = null, card = null, sheet = null, photo = null, files = null, badge = null, cards = null, badges = null, cardOf = '', find = '', role = '';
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
  const has = next.crew.some(c => c.id === id), old = photo?.id === id ? photo : null;
  const [f, ph, fs, bg] = has ? await Promise.all([api.form.crew(id), api.crew.photo(id, old ? old.version : 0), api.crew.files(id), api.crew.badge(id)]) : [];
  const cs = await api.crew.badgeCards(team.id), bs = id === PRINT && cs && next.level >= 2 ? await api.crew.badges(team.id) : null; await PAZYMEJIMAS.ready();
  state = next; cards = cs; badges = bs; if (location.hash.slice(1) !== id) return;
  sheet = f || null; files = fs || null; badge = bg || null; card = c; photo = ph && { id, version: ph.version, data: ph.has ? ph.data || old.data : '' }; cardOf = c ? id : ''; draw();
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
  if (x) drawCard(x); else if (onRoles()) drawRoles(); else if (onPrint()) drawPrint(); else drawList();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function drawList() {
  const on = state.crew.filter(c => c.active), good = on.filter(c => c.ok), rest = on.reduce((s, c) => s + todo(c).filter(d => !blocks(c).includes(d)).length, 0);
  const num = (name, n, note = '', bad) => `<div class="rot${bad ? ' lack' : ''}"><span>${name}</span><strong>${n}</strong>${note ? `<span>${note}</span>` : ''}</div>`;
  shell(`<div class="row head"><h2 class="grow">${k('all')}</h2>${cards ? `<a class="b go" href="#${ROLES}">${k('roles.title')}</a>${canEdit() ? `<a class="b go" href="#${PRINT}">${k('print.title')}</a>` : ''}` : ''}${canEdit() ? `<button class="b p" data-do="add">${k('add')}</button>` : ''}</div>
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
function picture(c, edit) {
  const p = photo?.id === c.id ? photo : null; if (!p || (!p.data && !edit)) return '';
  return `<div class="pic">${p.data ? `<img src="data:image/jpeg;base64,${p.data}" alt="${k('photo.alt', { name: c.name })}">` : `<span>${k('photo.none')}</span>`}${edit ? `<button class="b" data-do="photo" data-key="photo">${k(p.data ? 'photo.change' : 'photo.add')}</button>` : ''}</div>`;
}
/* kopijos prie dokumento eilutės: mygtukas atidaro, sveikatos dokumentų be teisės atidaryti negalima */
const filesOf = kind => files?.files.filter(f => f.kind === kind) || [];
function fileRow(list, label) {
  const open = list.filter(f => f.open);
  return !list.length ? '' : `<span class="files">${open.map(f => `<button class="b" data-do="openFile" data-id="${esc(f.id)}" data-key="f${esc(f.id)}" aria-label="${k('files.open')}: ${esc(label)}, ${esc(f.name)}">${k('files.open')}: ${esc(f.name || label)}</button>`).join('')}${open.length < list.length ? `<span class="mut">${k('files.closed')}</span>` : ''}</span>`;
}
function otherFiles(edit) {
  const list = filesOf(null); if (!files || (!edit && !list.length)) return '';
  return `<section class="box"><div class="row" style="margin-bottom:12px"><div class="grow"><h3>${k('files.other')}</h3><p class="mut">${k('files.otherNote')}</p></div>${edit ? `<button class="b" data-do="addFile" data-key="addFile">${k('files.add')}</button>` : ''}</div>
    ${list.map(f => `<div class="li"><span class="grow"><b>${esc(f.title)}</b><span class="mut sub">${k('files.info', { date: L.show(f.at, L.HOME), by: f.by })}</span></span>${edit ? `<button class="b" data-do="dropFile" data-id="${esc(f.id)}" data-key="x${esc(f.id)}" aria-label="${k('files.remove')}: ${esc(f.title)}">${k('files.remove')}</button>` : ''}${fileRow([f], f.title)}</div>`).join('') || `<p class="mut">${k('files.none')}</p>`}</section>`;
}
/* pažymėjimas: tik narių, kurie dabar yra komandoje; kandidatai nario kortelės neturi */
function badgeBox(c, edit) {
  if (!badge || !c.active) return '';
  const b = { ...badge, photo: photo?.data }, has = badge.code, account = badge.accounts?.find(a => a.id === badge.account);
  return `<section class="box"><div class="row"><h3 class="grow" style="margin:0">${k('badge.title')} <span class="tag ${!has ? 'none' : badge.valid ? 'good' : ''}">${k(!has ? 'badge.none' : badge.valid ? 'badge.valid' : 'badge.over', { date: badge.until })}</span></h3>${state.level >= 3 ? `<button class="b" data-do="badgeSet" data-key="badgeSet">${k('badge.settings')}</button>` : ''}</div>
    <div class="badges"><figure>${PAZYMEJIMAS.front(b)}<figcaption>${k('badge.front')}</figcaption></figure><figure>${PAZYMEJIMAS.back(b)}<figcaption>${k('badge.back')}</figcaption></figure></div>
    ${!edit ? '' : `${photo?.data ? '' : `<p class="tip warn">${k('badge.needPhoto')}</p>`}<div class="row" style="justify-content:center;margin:18px 0">${photo?.data ? `<button class="b${has && badge.valid ? '' : ' p'}" data-do="badge" data-key="badge">${k(has ? 'badge.again' : 'badge.issue')}</button>` : ''}${has && badge.valid ? `<button class="b" data-do="badgePrint" data-key="badgePrint">${k('badge.print')}</button>` : ''}</div>
    ${state.level < 3 ? '' : `<div class="li"><span class="grow"><b>${k('badge.account')}</b><span class="mut sub">${account ? k('badge.linked', { name: account.name, user: account.username }) : k('badge.unlinked')}</span></span><button class="b" data-do="account" data-key="account">${k('badge.link')}</button></div>`}`}</section>`;
}
function issueBadge() {
  const c = open1(), b = badge, d = new Date(); d.setFullYear(d.getFullYear() + 2);
  form(T(b.code ? 'kom.badge.again' : 'kom.badge.issue'), `<p>${k(b.code ? 'badge.againText' : 'badge.issueText', { name: c.name, code: b.code })}</p><label>${k('until')}<input class="f" type="date" name="until" value="${d.toLocaleDateString('lt-LT')}"></label>`, T('kom.badge.issue'), async data => {
    if (!data.get('until')) return T('kom.needDate');
    await api.crew.issueBadge(c.id, b.version, data.get('until')); toast(T('kom.badge.done')); await load();
  });
}
function linkAccount() {
  const c = open1(), b = badge;
  form(T('kom.badge.account'), `<p>${k('badge.linkText', { name: c.name })}</p><label>${k('badge.pick')}<select class="f" name="user"><option value="">${k('badge.nobody')}</option>${b.accounts.map(a => `<option value="${esc(a.id)}"${a.id === b.account ? ' selected' : ''}>${esc(a.name)} (${esc(a.username)})</option>`).join('')}</select></label>`, T('save'), async data => {
    await api.crew.account(c.id, b.account, data.get('user') || null); toast(T('saved')); await load();
  });
}
function badgeSettings() {
  const b = cards, area = (name, rows, max) => `<label>${k('badge.' + name)}<textarea class="f" name="${name}" rows="${rows}" maxlength="${max}" style="height:auto;padding:12px 14px">${esc(b[name])}</textarea></label><p class="mut">${k(`badge.${name}Note`)}</p>`;
  form(T('kom.badge.settings'), area('contact', 3, 160) + area('emergency', 2, 80), T('save'), async data => {
    const v = name => data.get(name).replace(/\r/g, '').trim();
    await api.crew.badgeContact(team.id, b.version, v('contact'), v('emergency')); toast(T('saved')); await load();
  });
}
/* kiekviena pusė spausdinama atskirame lape: priekinė, po jos nugarinė. make(wide) grąžina visų lapų vaizdą */
let wide = false;
async function printCards(make) {
  const box = $('print'); box.innerHTML = await make(wide);
  const loaded = [...box.querySelectorAll('image')].map(x => new Promise(yes => { x.onload = x.onerror = yes; }));
  await Promise.race([Promise.all(loaded), new Promise(yes => setTimeout(yes, 3000))]);
  document.body.classList.add('printing'); setTimeout(() => print(), 300);
}
/* prieš spausdinant pasirenkama kryptis; sample(wide) – pavyzdys lange */
function askPrint(title, count, sample, make) {
  form(title, `<fieldset class="doc"><legend>${k('print.way')}</legend><div class="ways">${[false, true].map(w => `<label><input type="radio" name="wide" value="${w ? 1 : ''}"${w === wide ? ' checked' : ''}><span>${k(w ? 'print.wide' : 'print.tall')}</span>${sample(w)}</label>`).join('')}</div></fieldset><p class="mut">${k('print.sheets', { n: count * 2 })}</p>`, T('kom.badge.print'), async data => { wide = !!data.get('wide'); await printCards(make); });
}
const bothSides = (b, w) => PAZYMEJIMAS.front(b, w) + PAZYMEJIMAS.back(b, w), roleSides = (r, w) => PAZYMEJIMAS.roleFront(r, cards, w) + PAZYMEJIMAS.roleBack(cards, w);
function printBadge() { const b = { ...badge, photo: photo.data }; askPrint(T('kom.badge.title'), 1, w => PAZYMEJIMAS.front(b, w), w => bothSides(b, w)); }

/* visų narių pažymėjimų spausdinimas; off – nuimti varnele, withRole – kartu ir rolės kortelė pagal pagrindines pareigas */
const PRINT = 'spausdinti', onPrint = () => location.hash === '#' + PRINT && cards && canEdit(), off = new Set(); let withRole = false;
const canPrint = b => b.valid && b.has_photo, chosen = () => badges.filter(b => canPrint(b) && !off.has(b.id));
function drawPrint() {
  const why = b => !b.has_photo ? 'print.noPhoto' : !b.code ? 'badge.none' : 'badge.over', list = badges && [...badges].sort((a, b) => canPrint(b) - canPrint(a) || a.name.localeCompare(b.name, 'lt')), can = badges?.filter(canPrint).length, n = badges && chosen().length;
  shell(`<a class="back" href="#">← ${k('all')}</a><div class="row head"><h2 class="grow">${k('print.title')}</h2></div>
    ${!badges ? `<p class="mut">${t('loading')}</p>` : `<section class="box"><p>${k('print.text')}</p>
      <label class="tick" style="margin:14px 0"><input type="checkbox" id="withRole"${withRole ? ' checked' : ''}><span>${k('print.withRole')}</span></label>
      <div class="row"><button class="b p" data-do="printAll" data-key="printAll"${n ? '' : ' disabled'}>${k('print.go', { n, all: can })}</button>${can ? `<button class="b" data-do="printPick" data-key="printPick">${k(n ? 'print.nobody' : 'print.everybody')}</button>` : ''}</div></section>
    <section class="box">${list.map(b => canPrint(b) ? `<label class="li pick"><input type="checkbox" data-print="${esc(b.id)}" data-key="k${esc(b.id)}"${off.has(b.id) ? '' : ' checked'}><span class="grow"><b>${esc(b.name)}</b><span class="mut sub">${esc(roleName(b.role))} · ${esc(b.code)}</span></span><span class="tag good">${k('badge.valid', { date: b.until })}</span></label>`
      : `<div class="li"><span class="grow"><b>${esc(b.name)}</b><span class="mut sub">${esc(roleName(b.role))}</span></span><span class="tag">${k(why(b), { date: b.until })}</span><a class="b go" href="#${esc(b.id)}" aria-label="${k('print.open')}: ${esc(b.name)}">${k('print.open')}</a></div>`).join('') || `<p class="mut">${k('none')}</p>`}</section>`}`);
}
function printAll() {
  const list = chosen(), first = list[0], role = withRole; let got = null;
  askPrint(T('kom.print.title'), list.length * (role ? 2 : 1), w => PAZYMEJIMAS.front({ ...first, photo: '' }, w), async w => {
    /* nuotraukos siunčiamos po kelias, kad didelės komandos kortelės neapkrautų ryšio viena užklausa */
    if (!got) { const all = []; for (let i = 0; i < list.length; i += 4) all.push(...await Promise.all(list.slice(i, i + 4).map(async b => ({ ...b, photo: (await api.crew.photo(b.id, 0)).data })))); got = all; }
    return got.map(b => bothSides(b, w) + (role ? roleSides(b.role, w) : '')).join('');
  });
}
/* misijos rolių kortelės: bendros visai komandai, asmens duomenų jose nėra */
const ROLES = 'roliu-korteles', onRoles = () => location.hash === '#' + ROLES && cards;
function drawRoles() {
  shell(`<a class="back" href="#">← ${k('all')}</a><div class="row head"><h2 class="grow">${k('roles.title')}</h2>${state.level >= 3 ? `<button class="b" data-do="badgeSet" data-key="badgeSet">${k('badge.settings')}</button>` : ''}</div>
    <p class="mut">${k('roles.text')}</p>${cards.contact && cards.emergency ? '' : `<p class="tip warn">${k('roles.empty')}</p>`}
    <section class="box"><div class="row"><h3 class="grow" style="margin:0">${k('roles.back')}</h3><button class="b p" data-do="rolePrint" data-key="rolePrint">${k('roles.printAll', { n: state.roles.length })}</button></div><div class="badges"><figure>${PAZYMEJIMAS.roleBack(cards)}</figure></div></section>
    <section class="box"><h3>${k('roles.front')}</h3><div class="badges many">${state.roles.map(r => `<figure>${PAZYMEJIMAS.roleFront(r, cards)}<figcaption>${esc(roleName(r))}</figcaption><button class="b" data-do="rolePrint" data-role="${esc(r)}" data-key="p${esc(r)}" aria-label="${k('badge.print')}: ${esc(roleName(r))}">${k('badge.print')}</button></figure>`).join('')}</div></section>`);
}
function printRoles(b) { const list = b.dataset.role ? [b.dataset.role] : state.roles; askPrint(T('kom.roles.title'), list.length, w => PAZYMEJIMAS.roleFront(list[0], cards, w), w => list.map(r => roleSides(r, w)).join('')); }
addEventListener('afterprint', () => { document.body.classList.remove('printing'); $('print').innerHTML = ''; });
function drawCard(c) {
  const edit = canEdit(), bad = blocks(c), soon = todo(c).filter(d => !bad.includes(d) && d.state === 'baigiasi'), v = cardOf === c.id ? card.data.card : null;
  const list = a => a.map(d => kindName(d).toLowerCase()).join(', '), row = f => `<dt>${esc(T('kom.fields')[f])}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? link(f, v[f]) : k('empty')}</dd>`;
  shell(`<a class="back" href="#">← ${k('all')}</a>
    <div class="row head">${picture(c, edit)}<div class="grow"><h2>${esc(c.name)}</h2><p class="mut">${roles(c)}</p></div>${edit && v ? `<button class="b" data-do="edit">${t('edit')}</button>` : ''}</div>
    <section class="box can${!c.active ? '' : c.ok ? ' yes' : ' no'}"><h3>${!c.active ? k('off') : c.ok ? k('can') : k('cannot')}</h3>${c.active && bad.length ? `<p>${k('why', { list: list(bad) })}</p>` : ''}${c.active && soon.length ? `<p>${k('soon', { list: list(soon) })}</p>` : ''}</section>
    <section class="box"><h3>${k('docs')}</h3><p class="mut" style="margin:-6px 0 8px">${k('docsNote')}</p>${c.docs.map(d => `<div class="li"><span class="grow"><b>${esc(kindName(d))}</b>${d.travel ? ` <span class="mut">${k('must')}</span>` : ''}<span class="mut sub">${d.checked ? k('checked', { date: d.checked, by: d.by }) : ''}</span></span><span class="tag ${{ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)]}">${esc(stateText(d))}</span>${edit ? `<button class="b" data-do="doc" data-kind="${d.kind}" data-key="d${d.kind}" aria-label="${k('mark')}: ${esc(kindName(d))}">${k('mark')}</button>` : ''}${fileRow(filesOf(d.kind), kindName(d))}</div>`).join('')}</section>
    ${otherFiles(edit)}
    ${badgeBox(c, edit)}
    ${sheet && (sheet.answers || (sheet.health && sheet.see_health)) ? `<section class="box"><h3>${t('ank.title')}</h3><div class="row"><p class="grow mut">${t('ank.checked', { date: sheet.checked })}</p><button class="b" data-do="sheet" data-key="sheet">${t('ank.open')}</button></div></section>` : ''}
    ${!edit ? `<p class="tip">${k('hidden')}</p>` : !v ? `<p class="mut">${t('loading')}</p>` : `<section class="box"><h3>${k('contacts')}</h3><dl>${['phone', 'email', 'workplace', 'position', 'langs', 'licence_no'].map(row).join('')}</dl></section>
    <section class="box"><h3>${k('kin')}</h3><p class="mut" style="margin:-6px 0 12px">${k('kinNote')}</p><div class="kins">${[1, 2].map(n => v[`kin${n}_name`] || v[`kin${n}_phone`] || n === 1 ? `<dl>${['name', 'rel', 'phone'].map(f => row(`kin${n}_${f}`)).join('')}</dl>` : '').join('')}</div></section>
    <section class="box"><h3>${k('log')}</h3><p class="mut" style="margin:-6px 0 10px">${k('logNote')}</p>${card.log.map(r => `<div class="li"><span class="mut when">${esc(L.show(r.at, L.HOME))}</span><span class="grow"><b>${esc(r.by || T('kom.system'))}</b> ${esc(logText(r))}</span></div>`).join('')}</section>`}`);
}
const link = (f, v) => f === 'email' ? `<a href="mailto:${esc(v)}">${esc(v)}</a>` : f.endsWith('phone') ? `<a href="tel:${esc(v.replace(/[^+\d]/g, ''))}">${esc(v)}</a>` : esc(v);
function logText({ action, detail: d }) {
  if (action === 'doc') return T('kom.logs.' + (d.until ? 'docUntil' : 'doc'), { kind: kindName(d), date: d.until });
  if (action === 'form_open') return T('kom.logs.form_open');
  if (action.startsWith('file')) return T('kom.logs.' + action, { kind: d.kind ? kindName(d) : d.title });
  const w = key => T('kom.logWhat.' + key, key === 'role' ? { from: roleName(d.role.from), to: roleName(d.role.to) } : {});
  if (action === 'edited' && Object.keys(d).length === 1 && 'active' in d) return w(d.active ? 'on' : 'off');
  if ('badge' in d) return T('kom.logs.badge', { date: d.badge });
  if ('account' in d) return T('kom.logs.' + (d.account ? 'account' : 'accountOff'));
  if ('photo' in d) return w(d.photo ? 'photo' : 'photoOff');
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
const fileField = more => `<label>${k(more ? 'files.fileMore' : 'files.file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="application/pdf,image/jpeg,image/png"></label>`;
const base64 = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
/* nuotrauka sumažinama iki skaitomo dydžio ir netenka vietos duomenų, PDF siunčiamas toks, koks yra; grąžina klaidos tekstą arba nieko */
async function upload(id, file, f) {
  let data, name = file.name;
  if (file.type.startsWith('image/')) {
    try { data = (await openPicture(file, 2200)).toDataURL('image/jpeg', .85); } catch (e) { console.warn(e); return T('errors.bad_photo'); }
    data = data.slice(data.indexOf(',') + 1); name = name.replace(/\.\w+$/, '') + '.jpg';
  } else { if (file.size > 5242880) return T('errors.big_file'); data = await base64(file); }
  await api.crew.addFile(id, { ...f, name, data });
}
function addFile() {
  const c = open1();
  form(T('kom.files.add'), `<p class="mut">${k('demo')}</p><label>${k('files.title')}<input class="f" name="title" maxlength="120" autocomplete="off"></label>${fileField()}`, T('save'), async data => {
    const title = data.get('title').trim(), file = data.get('file'); if (!title) return T('errors.need_title'); if (!file?.size) return T('errors.need_file');
    const bad = await upload(c.id, file, { title }); if (bad) return bad; toast(T('saved')); await load();
  });
}
function dropFile(b) {
  const f = files.files.find(x => x.id === b.dataset.id);
  form(T('kom.files.sure'), `<p>${k('files.sureText', { name: f.title || f.name || kindName(f) })}</p>`, T('kom.files.remove'), async () => { await api.crew.dropFile(f.id); toast(T('saved')); await load(); });
}
/* nuotrauka parodoma lange, PDF atidaromas naujame skirtuke; į kompiuterį niekas neišsaugoma */
async function openFile(b) {
  const f = files.files.find(x => x.id === b.dataset.id);
  /* kodo paprašoma prieš atidarant skirtuką, kad langas liktų matomas */
  if (!await api.code.fresh()) try { await window.KODAS(); } catch { return; }
  const tab = f.type === 'application/pdf' ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const r = await api.crew.file(f.id);
    if (r.type.startsWith('image/')) {
      dlg.className = 'wide'; dlg.innerHTML = `<div class="in"><h2>${esc(f.title || kindName(f))}</h2><p class="mut">${k('files.opens')}</p><img class="scan" alt="${esc(f.name)}" src="data:${esc(r.type)};base64,${esc(r.data)}"><div class="ft"><button class="b p" data-do="close">${t('done')}</button></div></div>`;
      dlg.showModal(); dlg.scrollTop = 0;
    } else {
      const url = URL.createObjectURL(new Blob([Uint8Array.from(atob(r.data), x => x.charCodeAt(0))], { type: 'application/pdf' }));
      if (tab) tab.location = url; else location.assign(url);
      setTimeout(() => URL.revokeObjectURL(url), 60000);
    }
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}
function editDoc(c, d) {
  const had = filesOf(d.kind);
  form(kindName(d), `${d.yearly ? `<p>${k('yearly')}</p>` : `<label>${k(d.dated ? 'until' : 'untilOpt')}<input class="f" type="date" name="until" value="${esc(d.until)}"></label>`}${had.length ? `<div><b>${k('files.have')}</b>${had.map(f => `<div class="li"><span class="grow">${esc(f.name || kindName(d))}<span class="mut sub">${k('files.info', { date: L.show(f.at, L.HOME), by: f.by })}</span></span><button type="button" class="b" data-do="dropFile" data-id="${esc(f.id)}" aria-label="${k('files.remove')}: ${esc(f.name)}">${k('files.remove')}</button></div>`).join('')}</div>` : ''}${!files || files.unfiled.includes(d.kind) ? '' : fileField(had.length)}`, T('kom.docSave'), async data => {
    const until = data.get('until') || ''; if ($('dform').elements.until?.validity.badInput || (d.dated && !until)) return T('kom.needDate');
    const file = data.get('file');
    if (file?.size) { const bad = await upload(c.id, file, { kind: d.kind }); if (bad) return bad; $('dform').elements.file.value = ''; }
    await api.ready.doc(c.id, d.kind, until); toast(T('saved')); await load();
  });
}

/* Nuotrauka apkarpoma čia, į duomenų bazę siunčiamas tik rezultatas: 1000 × 1000 taškų JPG, be originale buvusių vietos ir telefono duomenų */
const PW = 1000, PH = 1000, MIN = 450; /* 450 taškų – apie 38 mm spausdinant 300 taškų colyje */
async function openPicture(file, max = 3000) {
  const b = await createImageBitmap(file), s = Math.min(1, max / Math.max(b.width, b.height)), e = document.createElement('canvas');
  e.width = Math.max(1, Math.round(b.width * s)); e.height = Math.max(1, Math.round(b.height * s));
  const g = e.getContext('2d'); g.imageSmoothingQuality = 'high'; g.fillStyle = '#fff'; g.fillRect(0, 0, e.width, e.height); g.drawImage(b, 0, 0, e.width, e.height); b.close();
  return e;
}
function editPhoto() {
  const c = open1(), { version, data } = photo; let img = null, x = 0, y = 0, turn = 0;
  form(T('kom.photo.title'), `<p class="mut">${k('photo.demo')}</p><p>${k('photo.tips')}</p><label>${k('photo.file')}<input class="f" style="padding-top:10px" type="file" id="pfile" accept="image/jpeg,image/png,image/webp"></label>
    <div class="crop" id="crop" hidden><p class="mut" id="cropNote">${k('photo.move')}</p><div><canvas id="cut" width="${PW}" height="${PH}" tabindex="0" role="img" aria-label="${k('photo.area')}" aria-describedby="cropNote"></canvas><i></i></div>
      <label>${k('photo.zoom')}<input type="range" id="zoom" min="1" max="4" step="0.02" value="1"></label><p class="tip warn" style="margin:0" id="small" role="status" hidden>${k('photo.small')}</p></div>
    ${data ? `<button type="button" class="b t bad" style="justify-self:start" data-do="photoOff">${k('photo.remove')}</button>` : ''}`, T('save'), async () => {
    if (!img) return T('errors.need_photo');
    const url = $('cut').toDataURL('image/jpeg', .9);
    await api.crew.savePhoto(c.id, version, url.slice(url.indexOf(',') + 1)); toast(T('saved')); await load();
  });
  const cut = $('cut'), g = cut.getContext('2d'), scale = () => Math.max(PW / img.width, PH / img.height) * $('zoom').value;
  const paint = () => {
    const s = scale(), keep = (v, half, all) => Math.min(Math.max(v, half), all - half);
    x = keep(x, PW / 2 / s, img.width); y = keep(y, PH / 2 / s, img.height);
    g.imageSmoothingQuality = 'high'; g.drawImage(img, PW / 2 - x * s, PH / 2 - y * s, img.width * s, img.height * s); $('small').hidden = PW / s >= MIN;
  };
  const move = (dx, dy) => { const s = scale(); x -= dx / s; y -= dy / s; paint(); };
  $('pfile').onchange = async e => {
    const file = e.target.files[0], my = ++turn, err = $('derr'); if (!file) return; err.hidden = true;
    let next; try { next = await openPicture(file); } catch (w) { console.warn(w); }
    if (my !== turn || !cut.isConnected) return;
    img = next || null; $('crop').hidden = !img;
    if (!img) { err.textContent = T('errors.bad_photo'); err.hidden = false; return; }
    $('zoom').value = 1; x = img.width / 2; y = img.height / 2; paint();
  };
  $('zoom').oninput = paint;
  cut.onpointerdown = e => cut.setPointerCapture(e.pointerId);
  cut.onpointermove = e => { if (cut.hasPointerCapture(e.pointerId) && e.isPrimary) { const r = PW / cut.clientWidth; move(e.movementX * r, e.movementY * r); } };
  cut.onkeydown = e => { const d = { ArrowLeft: [-20, 0], ArrowRight: [20, 0], ArrowUp: [0, -20], ArrowDown: [0, 20] }[e.key]; if (d) { e.preventDefault(); move(...d); } };
}
function removePhoto() {
  const c = open1(), { version } = photo;
  form(T('kom.photo.sure'), `<p>${k('photo.sureText', { name: c.name })}</p>`, T('kom.photo.remove'), async () => { await api.crew.savePhoto(c.id, version, null); toast(T('saved')); await load(); });
}

async function showSheet(b) {
  const c = open1(), f = sheet; b.disabled = true;
  try { f.parts = f.answers ? await api.form.parts(c.id) : []; } catch (e) { console.warn(e); b.disabled = false; if (e.code !== 'cancelled') toast(errT(e)); return; }
  b.disabled = false; if (open1()?.id !== c.id) return;
  dlg.className = 'wide';
  dlg.innerHTML = `<div class="in"><h2>${t('ank.title')}: ${esc(c.name)}</h2><div class="sheet">${window.ANKETA.view(f)}</div><p class="err" id="derr" role="alert" hidden></p><div class="ft"><button class="b p" data-do="close">${t('done')}</button></div></div>`;
  dlg.showModal(); dlg.scrollTop = 0;
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), sheet: showSheet, health: b => window.ANKETA.health(b).catch(e => e.code === 'cancelled' || toast(errT(e))), openFile, addFile, dropFile, photo: editPhoto, photoOff: removePhoto, badge: issueBadge, badgeSet: badgeSettings, badgePrint: printBadge, rolePrint: printRoles, printAll, printPick: () => { const n = chosen().length; off.clear(); if (n) for (const b of badges) off.add(b.id); draw(); }, account: linkAccount, add: () => editMember(), edit: () => editMember(open1(), card.data), doc: b => { const c = open1(); editDoc(c, c.docs.find(d => d.kind === b.dataset.kind)); },
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => { const id = e.target.dataset.print; if (id) off[e.target.checked ? 'delete' : 'add'](id); else if (e.target.id === 'withRole') withRole = e.target.checked; else return; draw(); });
addEventListener('input', e => { if (e.target.id === 'find') find = e.target.value; else if (e.target.id === 'role') role = e.target.value; else return; $('rows').innerHTML = rows(); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!state) return; card = null; sheet = null; photo = null; files = null; badge = null; badges = null; cardOf = ''; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', () => { if (document.activeElement?.id !== 'find') quiet(); }); addEventListener('online', quiet);
start();
})();
