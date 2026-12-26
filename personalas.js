/* Personalas: apžvalga, narių sąrašas, nario kortelė, dokumentai, administravimas.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'kom';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), k = (key, v) => t('kom.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
const L = window.LAIKAS, roleName = r => T('mis.roles')[r] || r, kindName = d => d.name || T('kom.kinds')[d.kind] || state?.kind_names?.[d.kind] || d.kind;

let access = null, team = null, state = null, card = null, sheet = null, photo = null, files = null, badge = null, train = null, progs = null, cards = null, badges = null, picks = null, setup = null, sends = [], cardOf = '', find = '', role = '';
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
  const [next, st] = await Promise.all([api.crew.list(team.id), api.profile.sends(team.id).catch(e => (console.warn(e), []))]), id = location.hash.slice(1), c = next.level >= 2 && next.crew.some(c => c.id === id) ? await api.crew.card(id) : null;
  const has = next.crew.some(c => c.id === id), old = photo?.id === id ? photo : null;
  const [f, ph, fs, bg, tr, pg] = has ? await Promise.all([api.form.crew(id), api.crew.photo(id, old ? old.version : 0), api.crew.files(id), api.crew.badge(id), api.training.member(id).catch(e => (console.warn(e), null)), api.training.memberPrograms(id).catch(e => (console.warn(e), null))]) : [];
  const cs = await api.crew.badgeCards(team.id), bs = id === PRINT && cs && next.level >= 2 ? await api.crew.badges(team.id) : null; await PAZYMEJIMAS.ready();
  const sl = !id && team.levels.atr >= 1 ? await api.selection.list(team.id).catch(e => { console.warn(e); return null; }) : null, su = id === ADMIN && next.level >= 3 ? await api.crew.setup(team.id) : null;
  state = next; sends = st; cards = cs; badges = bs; if (location.hash.slice(1) !== id) return; picks = sl; setup = su;
  sheet = f || null; files = fs || null; badge = bg || null; train = tr || null; progs = pg || null; card = c; photo = ph && { id, version: ph.version, data: ph.has ? ph.data || old.data : '' }; cardOf = c ? id : ''; draw();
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
const tone = d => ['gerai'].includes(d.state) ? 'good' : d.state === 'baigiasi' ? 'soon' : d.state === 'neturi' ? 'none' : d.state === 'laukiama' ? 'soon' : d.travel ? 'bad' : 'soon';
const stateText = d => T('kom.states.' + (d.state === 'gerai' && !d.until ? 'geraiBe' : d.state), { date: d.state === 'laukiama' ? d.from : d.until });
const todo = c => c.docs.filter(d => ['bad', 'soon'].includes(tone(d))), blocks = c => c.docs.filter(d => tone(d) === 'bad');
const tag = d => `<span class="tag ${{ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)]}">${esc(kindName(d))}: ${esc(stateText(d))}</span>`;
const roles = c => `${esc(roleName(c.role))}${c.also.length ? `, ${k('alsoShort', { list: c.also.map(roleName).join(', ').toLowerCase() })}` : ''}`;

function draw() {
  const focus = document.activeElement?.dataset?.key, x = open1();
  if (x) drawCard(x); else if (onRoles()) drawRoles(); else if (onPrint()) drawPrint(); else if (onAdmin()) drawAdmin(); else if (location.hash.length > 1) drawList(); else drawHome();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
/* ---------- apžvalga ---------- */
const LIST = 'nariai', ADMIN = 'administravimas', onList = () => location.hash === '#' + LIST || location.hash.startsWith(`#${LIST}/`), onAdmin = () => location.hash === '#' + ADMIN && state.level >= 3;
/* sąraše paliekami tik tie, kam trūksta pasirinkto dokumento: #nariai/<dokumentas> */
const lack = () => onList() ? location.hash.slice(LIST.length + 2) : '';
const docKinds = () => { const all = new Map(); for (const c of state.crew) for (const d of c.docs) if (!all.has(d.kind)) all.set(d.kind, d); return [...all.values()]; };
const tabs = on => `<div class="row"><nav class="tabs grow" aria-label="${k('title')}">${[['#', 'home', 'home'], ['#' + LIST, 'all', 'list'], ...team.levels.atr >= 1 ? [['atranka.html', 'candidates', '']] : []].map(([href, name, id]) => `<a href="${href}"${id === on ? ' aria-current="page"' : ''}>${k(name)}</a>`).join('')}</nav>${state.level >= 3 ? `<a class="b go" href="#${ADMIN}">${k('admin.title')}</a>` : ''}</div>`;
function drawHome() {
  const on = state.crew.filter(c => c.active), good = on.filter(c => c.ok), cannot = on.filter(c => !c.ok);
  const num = (href, title, n, note = '', bad) => `<a class="rot go${bad ? ' lack' : ''}" href="${href}"><span>${title}</span><strong>${n}</strong>${note ? `<span>${note}</span>` : ''}</a>`;
  /* kiekvieno dokumento eilutė: kiek trūksta dabar, kiek greit baigsis, kiek dar neturi būsimo reikalavimo */
  const docs = docKinds().map(d => { const all = on.flatMap(c => c.docs.filter(x => x.kind === d.kind)), n = f => all.filter(f).length; return { d, travel: all.some(x => x.travel), from: d.from, soon: n(x => x.state === 'baigiasi'), wait: n(x => x.state === 'laukiama'), miss: n(x => !['gerai', 'baigiasi', 'neturi', 'laukiama'].includes(x.state)) }; });
  const act = docs.filter(x => x.miss || x.soon || x.wait).sort((a, b) => (b.travel && b.miss > 0) - (a.travel && a.miss > 0) || b.miss - a.miss), fine = docs.filter(x => !act.includes(x) && !on.some(c => c.docs.some(y => y.kind === x.d.kind && y.state === 'neturi'))), ends = docs.reduce((s, x) => s + x.soon, 0);
  const cand = picks?.list.filter(c => c.status === 'active') || [], waits = c => c.docs.sent + (c.form === 'sent'), wait = cand.reduce((s, c) => s + waits(c), 0), stages = picks?.setup.stages || [];
  shell(`${tabs('home')}
    <div class="rots">${num('#' + LIST, k('ready'), k('of', { n: good.length, all: on.length }), k(cannot.length ? 'homeCannot' : 'homeAll', { n: cannot.length }), cannot.length > 0)}${num('#' + LIST, k('ends'), ends, k('endsNote'))}
      ${picks ? num('atranka.html', k('candidates'), cand.length, k('candNote')) + num('atranka.html', k('toCheck'), wait, k('toCheckNote'), wait > 0) : ''}</div>
    ${sentBox(sends, true)}
    <div class="halves"><section class="box"><h3>${k('homeDocs')}</h3><p class="mut">${k('homeDocsNote')}</p>
      ${act.map(x => `<a class="li person" href="#${LIST}/${esc(x.d.kind)}" data-key="h${esc(x.d.kind)}"><span class="grow"><b>${esc(kindName(x.d))}</b>${x.travel ? `<span class="mut">${k('must')}</span>` : ''}</span><span class="docs">${x.miss ? `<span class="tag${x.travel ? '' : ' soon'}">${k('missing', { n: x.miss })}</span>` : ''}${x.soon ? `<span class="tag soon">${k('ending', { n: x.soon })}</span>` : ''}${x.wait ? `<span class="tag soon">${k('waitFrom', { n: x.wait, date: x.from })}</span>` : ''}</span></a>`).join('')}
      ${fine.length && on.length ? `<p class="li mut">${k('homeFine', { list: fine.map(x => kindName(x.d)).join(', ') })}</p>` : ''}${on.length ? '' : `<p class="mut">${k('none')}</p>`}</section>
    <div class="stack"><section class="box"><h3>${k('homeWho')}</h3>${cannot.length ? '' : `<p class="mut">${k(on.length ? 'homeAll' : 'none')}</p>`}${cannot.sort((a, b) => a.name.localeCompare(b.name, 'lt')).slice(0, 6).map(c => `<a class="li person" href="#${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.name)}</b><span class="mut">${esc(roleName(c.role))}: ${esc(blocks(c).map(d => kindName(d).toLowerCase()).join(', '))}</span></span></a>`).join('')}${cannot.length > 6 ? `<a class="b go" href="#${LIST}">${k('homeMore', { n: cannot.length - 6 })}</a>` : ''}</section>
    ${picks ? `<section class="box"><h3>${k('homeStages')}</h3>${cand.length ? stages.map((s, i) => { const here = cand.filter(c => c.stage === s.id); return here.length ? `<div class="li"><span class="grow"><b>${i + 1}. ${esc(s.name)}</b><span class="names">${here.map(c => `<a href="atranka.html#${esc(c.id)}">${esc(c.name)}</a>${waits(c) ? ` <span class="tag soon">${k('waits', { n: waits(c) })}</span>` : ''}`).join('<br>')}</span></span></div>` : ''; }).join('') : `<p class="mut">${k('noCand')}</p>`}</section>` : ''}</div></div>`);
}

/* ---------- administravimas ---------- */
const need = d => d.travel ? 'travel' : d.optional ? 'optional' : 'must', valid = d => d.yearly ? 'year' : d.dated ? 'date' : 'free', later = d => d.from && d.from > new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
const A = (key, v) => k('admin.' + key, v), ruleName = d => kindName({ kind: d.id, name: d.name }), stageName = id => setup.stages.find(s => s.id === id)?.name || '';
function drawAdmin() {
  if (!setup) return shell(`<a class="back" href="#">← ${k('home')}</a><p class="mut">${t('loading')}</p>`);
  const row = d => `<div class="li"><span class="grow"><b>${esc(ruleName(d))}</b><span class="mut sub">${[A(d.medic ? 'medics' : 'everyone'), A('needs.' + need(d)), A('valids.' + valid(d)).toLowerCase(), d.yearly ? '' : A('warnText', { n: d.warn }), d.least ? A('least', { n: d.least }) : '', d.health ? A('healthShort') : ''].filter(Boolean).join(' · ')}</span>${d.stage ? `<span class="mut sub">${A('candStage', { name: stageName(d.stage) })}</span>` : ''}</span>${later(d) ? `<span class="tag soon">${A('from', { date: d.from })}</span>` : ''}<button class="b" data-do="rule" data-id="${esc(d.id)}" data-key="r${esc(d.id)}" aria-label="${A('change')}: ${esc(ruleName(d))}">${A('change')}</button></div>`;
  const on = setup.docs.filter(d => d.active), offs = setup.docs.filter(d => !d.active), line = v => v ? esc(v).replace(/\n/g, '<br>') : `<span class="mut">${k('empty')}</span>`;
  shell(`<a class="back" href="#">← ${k('home')}</a><div class="head"><h2>${A('title')}</h2><p class="mut">${A('text')}</p></div>
    <section class="box"><div class="row"><h3 class="grow">${A('docs')}</h3><button class="b p" data-do="rule" data-key="newRule">${A('add')}</button></div><p class="mut">${A('docsNote')}</p>${on.map(row).join('')}
      ${offs.length ? `<details class="li off"><summary>${A('offs', { n: offs.length })}</summary>${offs.map(row).join('')}</details>` : ''}</section>
    ${setup.atr >= 1 ? `<section class="box"><div class="row"><h3 class="grow">${A('path')}</h3><a class="b go" href="atranka.html#nustatymai">${A('pathOpen')}</a></div><p class="mut">${A('pathNote')}</p>
      <dl><dt>${A('stages')}</dt><dd>${esc(setup.stages.map(s => s.name).join(', ')) || k('empty')}</dd>${setup.only.length ? `<dt>${A('only')}</dt><dd>${esc(setup.only.map(d => d.name).join(', '))}</dd>` : ''}</dl></section>` : ''}
    ${cards ? `<section class="box"><div class="row"><h3 class="grow">${A('cards')}</h3><button class="b" data-do="badgeSet" data-key="badgeSet">${A('change')}</button></div><dl style="margin:12px 0 18px"><dt>${k('badge.emergency')}</dt><dd>${line(cards.emergency)}</dd><dt>${k('badge.contact')}</dt><dd>${line(cards.contact)}</dd></dl>
      <div class="row"><a class="b go" href="#${PRINT}">${k('print.title')}</a><a class="b go" href="#${ROLES}">${k('roles.title')}</a></div></section>` : ''}`);
}
/* naujas arba esamas dokumentas; prieš išsaugant parodoma, ką tai pakeis nariams */
function editRule(d) {
  const own = !d || d.own, v = d || { medic: false, travel: false, optional: false, dated: true, yearly: false, warn: 2, active: true }, opts = (map, now) => Object.entries(map).map(([id, name]) => `<option value="${esc(id)}"${id === now ? ' selected' : ''}>${esc(name)}</option>`).join('');
  const used = {}; for (const x of [...setup.docs, ...setup.only]) if (x.stage) used[x.stage] = (used[x.stage] || 0) + 1;
  const usual = Object.keys(used).sort((a, b) => used[b] - used[a])[0] || setup.stages[0]?.id, all = state.crew.filter(c => c.active), title = d ? ruleName(d) : T('kom.admin.add');
  form(title, `${own ? `<label>${A('name')}<input class="f" name="name" maxlength="120" autocomplete="off" value="${esc(v.name)}"></label>` : ''}
    <fieldset class="pick"><legend>${A('need')}</legend>${['travel', 'must', 'optional'].map(n => `<label><input type="radio" name="need" value="${n}"${n === need(v) ? ' checked' : ''}><span>${A('needPick.' + n)}</span></label>`).join('')}</fieldset>
    <label data-if="from">${A('fromPick')}<input class="f" type="date" name="from" value="${esc(v.from)}"><span class="mut">${A('fromNote')}</span></label>
    <label>${A('who')}<select class="f" name="medic">${opts({ '': T('kom.admin.everyone'), 1: T('kom.admin.medics') }, v.medic ? '1' : '')}</select></label>
    <label>${A('valid')}<select class="f" name="valid">${opts(T('kom.admin.valids'), valid(v))}</select></label>
    <label data-if="warn">${A('warn')}<input class="f" type="number" name="warn" min="0" max="24" value="${v.warn}"></label>
    ${d ? '' : `<label class="tick"><input type="checkbox" name="health"><span>${A('health')}<span class="mut">${A('healthNote')}</span></span></label>`}
    ${setup.atr < 3 || !setup.stages.length ? (v.stage ? `<p class="tip" style="margin:0">${A('candOther')}</p>` : '') : v.stage ? `<p class="tip" style="margin:0">${A(own ? 'candHas' : 'candHasDate', { name: stageName(v.stage) })}</p>`
      : `<label>${A('cand')}<select class="f" name="stage"><option value="">${A('candNo')}</option>${opts(Object.fromEntries(setup.stages.map(s => [s.id, T('kom.admin.candIn', { name: s.name })])), d ? '' : usual)}</select></label>`}
    ${d ? `<label class="tick"><input type="checkbox" name="stop"${v.active ? '' : ' checked'}><span>${A('stop')}<span class="mut">${A('stopNote')}</span></span></label>` : ''}`, T('kom.admin.next'), async data => {
    const n = data.has('name') ? data.get('name').trim() : T('kom.kinds')[d.id], p = { name: n, need: data.get('need'), valid: data.get('valid'), medic: !!data.get('medic'), warn: data.get('warn') || '0', from: data.get('need') === 'optional' ? '' : data.get('from'), health: !!data.get('health'), active: !data.get('stop'), stage: data.get('stage') || null };
    if (!n) return T('errors.need_title'); if (!/^\d+$/.test(p.warn) || +p.warn > 24) return T('errors.bad_warn');
    if (setup.docs.some(x => x !== d && ruleName(x).toLowerCase() === n.toLowerCase())) return T('errors.same_doc');
    const who = all.filter(c => !p.medic || setup.medics.includes(c.role)), miss = who.filter(c => !['gerai', 'baigiasi'].includes(c.docs.find(x => x.kind === d?.id)?.state)).length, wait = later(p);
    const what = !p.active ? 'sure.off' : p.need === 'optional' ? 'sure.optional' : `sure.${p.need}${wait ? 'Later' : ''}`;
    form(T('kom.admin.sure.title'), `<p>${A(what, { name: n, date: p.from })}</p>${p.active && p.need !== 'optional' ? `<p class="tip${p.need === 'travel' && !wait && miss ? ' warn' : ''}" style="margin:0">${A('sure.miss', { n: miss, all: who.length })}</p>` : ''}${p.active && p.stage ? `<p>${A('sure.cand', { name: stageName(p.stage) })}</p>` : ''}`, T('save'), async () => {
      await api.crew.saveRule(team.id, d?.id || null, d?.version || 0, p); toast(T('saved')); await load();
    });
    return false;
  });
  const f = $('dform'), show = () => { const g = new FormData(f); f.querySelector('[data-if=from]').hidden = g.get('need') === 'optional'; f.querySelector('[data-if=warn]').hidden = g.get('valid') === 'year'; };
  f.addEventListener('change', show); show();
}

/* ---------- narių sąrašas ir kortelė ---------- */
function drawList() {
  const on = state.crew.filter(c => c.active), good = on.filter(c => c.ok), rest = on.reduce((s, c) => s + todo(c).filter(d => !blocks(c).includes(d)).length, 0);
  const num = (name, n, note = '', bad) => `<div class="rot${bad ? ' lack' : ''}"><span>${name}</span><strong>${n}</strong>${note ? `<span>${note}</span>` : ''}</div>`;
  const gone = !onList(), wanted = lack(), kinds = docKinds();
  shell(`${tabs('list')}<div class="row head"><h2 class="grow">${k('all')}</h2>${cards ? `<a class="b go" href="#${ROLES}">${k('roles.title')}</a>${canEdit() ? `<a class="b go" href="#${PRINT}">${k('print.title')}</a>` : ''}` : ''}${canEdit() ? `<button class="b p" data-do="add">${k('add')}</button>` : ''}</div>
    ${gone ? `<p class="tip warn">${k('gone')}</p>` : ''}
    <div class="rots">${num(k('members'), on.length)}${num(k('ready'), k('of', { n: good.length, all: on.length }), '', good.length < on.length)}${num(k('attention'), rest, k('attentionNote'))}</div>
    ${state.crew.length ? `<section class="box"><div class="filter"><label>${k('search')}<input class="f" type="search" id="find" autocomplete="off" value="${esc(find)}"></label>
      <label>${k('role')}<select class="f" id="role"><option value="">${k('anyRole')}</option>${state.roles.map(r => `<option value="${r}"${r === role ? ' selected' : ''}>${esc(roleName(r))}</option>`).join('')}</select></label>
      <label>${k('lack')}<select class="f" id="lack"><option value="">${k('anyDoc')}</option>${kinds.map(d => `<option value="${esc(d.kind)}"${d.kind === wanted ? ' selected' : ''}>${esc(kindName(d))}</option>`).join('')}</select></label></div><div id="rows">${rows()}</div></section>` : `<p class="box">${k('none')}</p>`}`);
}
/* pirmi rodomi tie, kurie negali vykti */
function rows() {
  const plain = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, ''), order = c => !c.active ? 3 : !c.ok ? 0 : todo(c).length ? 1 : 2;
  const kind = lack(), need = c => todo(c).filter(d => d.kind === kind);
  const list = state.crew.filter(c => (!kind || (c.active && need(c).length)) && plain(c.name).includes(plain(find.trim())) && (!role || c.role === role || c.also.includes(role))).sort((a, b) => order(a) - order(b) || a.name.localeCompare(b.name, 'lt'));
  return list.map(c => `<a class="li person" href="#${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.name)}</b><span class="mut">${roles(c)}</span></span><span class="docs">${!c.active ? `<span class="tag none">${k('offTag')}</span>` : `<span class="tag ${c.ok ? 'good' : ''}">${k(c.ok ? 'ready' : 'notReady')}</span>${(kind ? need(c) : blocks(c)).map(tag).join('')}`}</span></a>`).join('') || `<p class="mut">${k(kind ? 'nobodyLacks' : 'notFound')}</p>`;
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
  const c = open1(), list = files?.files.filter(f => !f.kind || !c.docs.some(d => d.kind === f.kind)) || [], name = f => f.title || kindName(f); if (!files || (!edit && !list.length)) return '';
  return `<section class="box"><div class="row" style="margin-bottom:12px"><div class="grow"><h3>${k('files.other')}</h3><p class="mut">${k('files.otherNote')}</p></div>${edit ? `<button class="b" data-do="addFile" data-key="addFile">${k('files.add')}</button>` : ''}</div>
    ${list.map(f => `<div class="li"><span class="grow"><b>${esc(name(f))}</b><span class="mut sub">${k('files.info', { date: L.show(f.at, L.HOME), by: f.by })}</span></span>${edit ? `<button class="b" data-do="dropFile" data-id="${esc(f.id)}" data-key="x${esc(f.id)}" aria-label="${k('files.remove')}: ${esc(name(f))}">${k('files.remove')}</button>` : ''}${fileRow([f], name(f))}</div>`).join('') || `<p class="mut">${k('files.none')}</p>`}</section>`;
}
/* pažymėjimas: tik narių, kurie dabar yra komandoje; kandidatai nario kortelės neturi */
/* mokymai: baigti kursai ir privalomi, kurių dar trūksta */
function trainBox() {
  const now = new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' }), dead = x => x.until && x.until < now;
  if (!train?.length && !progs?.list.length) return '';
  const prog = x => `<div class="li"><span class="grow"><b>${esc(x.title)}</b>${x.must ? ` <span class="mut">${k('train.must')}</span>` : ''}<span class="mut sub">${k('train.prog', { n: x.n, all: x.all })}</span></span>${x.n >= x.all ? `<span class="tag good">${k('train.progDone')}</span>` : x.due ? `<span class="tag ${x.due < now ? '' : 'soon'}">${k('train.due', { date: x.due })}</span>` : ''}</div>`;
  return `<section class="box"><h3>${esc(T('modules').mok[0])}</h3>${progs?.hours ? `<p class="mut">${k('train.year', { n: progs.hours })}</p>` : ''}${(progs?.list || []).map(prog).join('')}${(train || []).map(x => `<div class="li"><span class="grow"><b>${esc(x.title)}</b>${x.must ? ` <span class="mut">${k('train.must')}</span>` : ''}${x.at ? `<span class="mut sub">${esc([T('kom.train.at', { date: x.at }), x.hours && T('kom.train.hours', { n: x.hours }), x.by && T('kom.train.by', { name: x.by })].filter(Boolean).join(' · '))}</span>` : ''}</span><span class="tag ${!x.at || dead(x) ? x.at || x.due < now ? '' : 'soon' : 'good'}">${!x.at ? k('train.due', { date: x.due }) : dead(x) ? k('train.over', { date: x.until }) : x.until ? k('train.until', { date: x.until }) : k('train.forever')}</span></div>`).join('')}</section>`;
}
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
  shell(`<a class="back" href="#${LIST}">← ${k('all')}</a><div class="row head"><h2 class="grow">${k('print.title')}</h2></div>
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
  shell(`<a class="back" href="#${LIST}">← ${k('all')}</a><div class="row head"><h2 class="grow">${k('roles.title')}</h2>${state.level >= 3 ? `<button class="b" data-do="badgeSet" data-key="badgeSet">${k('badge.settings')}</button>` : ''}</div>
    <p class="mut">${k('roles.text')}</p>${cards.contact && cards.emergency ? '' : `<p class="tip warn">${k('roles.empty')}</p>`}
    <section class="box"><div class="row"><h3 class="grow" style="margin:0">${k('roles.back')}</h3><button class="b p" data-do="rolePrint" data-key="rolePrint">${k('roles.printAll', { n: state.roles.length })}</button></div><div class="badges"><figure>${PAZYMEJIMAS.roleBack(cards)}</figure></div></section>
    <section class="box"><h3>${k('roles.front')}</h3><div class="badges many">${state.roles.map(r => `<figure>${PAZYMEJIMAS.roleFront(r, cards)}<figcaption>${esc(roleName(r))}</figcaption><button class="b" data-do="rolePrint" data-role="${esc(r)}" data-key="p${esc(r)}" aria-label="${k('badge.print')}: ${esc(roleName(r))}">${k('badge.print')}</button></figure>`).join('')}</div></section>`);
}
function printRoles(b) { const list = b.dataset.role ? [b.dataset.role] : state.roles; askPrint(T('kom.roles.title'), list.length, w => PAZYMEJIMAS.roleFront(list[0], cards, w), w => list.map(r => roleSides(r, w)).join('')); }
addEventListener('afterprint', () => { document.body.classList.remove('printing'); $('print').innerHTML = ''; });
function drawCard(c) {
  const edit = canEdit(), bad = blocks(c), soon = todo(c).filter(d => !bad.includes(d) && d.state === 'baigiasi'), v = cardOf === c.id ? card.data.card : null;
  const list = a => a.map(d => kindName(d).toLowerCase()).join(', '), row = f => `<dt>${esc(T('kom.fields')[f])}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? link(f, v[f]) : k('empty')}</dd>`;
  shell(`<a class="back" href="#${LIST}">← ${k('all')}</a>
    <div class="row head">${picture(c, edit)}<div class="grow"><h2>${esc(c.name)}</h2><p class="mut">${roles(c)}</p></div>${edit && v ? `<button class="b" data-do="edit">${t('edit')}</button>` : ''}</div>
    <section class="box can${!c.active ? '' : c.ok ? ' yes' : ' no'}"><h3>${!c.active ? k('off') : c.ok ? k('can') : k('cannot')}</h3>${c.active && bad.length ? `<p>${k('why', { list: list(bad) })}</p>` : ''}${c.active && soon.length ? `<p>${k('soon', { list: list(soon) })}</p>` : ''}</section>
    ${sentBox(sends.filter(s => s.crew === c.id))}
    <section class="box"><h3>${k('docs')}</h3><p class="mut" style="margin:-6px 0 8px">${k('docsNote')}</p>${c.docs.map(d => `<div class="li"><span class="grow"><b>${esc(kindName(d))}</b>${d.travel ? ` <span class="mut">${k('must')}</span>` : ''}<span class="mut sub">${d.checked ? k('checked', { date: d.checked, by: d.by }) : ''}</span></span><span class="tag ${{ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)]}">${esc(stateText(d))}</span>${edit ? `<button class="b" data-do="doc" data-kind="${d.kind}" data-key="d${d.kind}" aria-label="${k('mark')}: ${esc(kindName(d))}">${k('mark')}</button>` : ''}${fileRow(filesOf(d.kind), kindName(d))}</div>`).join('')}</section>
    ${otherFiles(edit)}
    ${badgeBox(c, edit)}
    ${trainBox()}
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
  const own = ['sent', 'taken', 'back', 'accepted'].find(x => x in d); if (own) return T('kom.logs.' + own, { kind: d[own].title || kindName(d[own]) });
  if ('photo' in d) return w(d.photo ? 'photo' : 'photoOff');
  const what = Object.keys(d).flatMap(key => key === 'card' ? [...new Set(d.card.map(f => T('kom.logFields')[f]))] : key === 'active' ? w(d.active ? 'on' : 'off') : w(key));
  return T('kom.logs.' + action, { what: what.join(', ') });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; dlg.className = ''; });
/* go grąžina klaidos tekstą, false (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else if (r !== false) dlg.close();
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
/* grąžina klaidos tekstą arba nieko */
async function upload(id, file, f) {
  try { await api.crew.addFile(id, { ...f, ...await FAILAS.read(file) }); } catch (e) { if (!['bad_photo', 'big_file'].includes(e.code)) throw e; return errT(e); }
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
const openFile = b => { const f = files.files.find(x => x.id === b.dataset.id); return showFile(b, f, f.type === 'application/pdf', () => api.crew.file(f.id)); };
async function showFile(b, f, pdf, get) {
  /* kodo paprašoma prieš atidarant skirtuką, kad langas liktų matomas */
  if (!await api.code.fresh()) try { await window.KODAS(); } catch { return; }
  const tab = pdf ? window.open('', '_blank') : null, box = $('scan'); b.disabled = true;
  try {
    const r = await get(), img = r.type.startsWith('image/') && `<img class="scan" alt="${esc(f.name)}" src="data:${esc(r.type)};base64,${esc(r.data)}">`;
    /* tikrinant nuotrauka parodoma tame pačiame lange, šalia sprendimo */
    if (img && box?.isConnected) { box.innerHTML = img; dlg.className = 'wide'; }
    else if (img) {
      dlg.className = 'wide'; dlg.innerHTML = `<div class="in"><h2>${esc(f.title || kindName(f))}</h2><p class="mut">${k('files.opens')}</p>${img}<div class="ft"><button class="b p" data-do="close">${t('done')}</button></div></div>`;
      dlg.showModal(); dlg.scrollTop = 0;
    } else {
      const url = URL.createObjectURL(new Blob([Uint8Array.from(atob(r.data), x => x.charCodeAt(0))], { type: 'application/pdf' }));
      if (tab) tab.location = url; else location.assign(url);
      setTimeout(() => URL.revokeObjectURL(url), 60000);
    }
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}
/* nario pateikto dokumento patikra: priėmus įsigalioja ir kopija lieka kortelėje, grąžinus failas ištrinamas */
const sentName = s => s.title || kindName({ kind: s.kind, name: s.kind_name }), dayOf = at => L.show(at, L.HOME).slice(0, 10);
const sentRow = (s, who) => `<div class="li"><span class="grow"><b>${esc(who ? s.who : sentName(s))}</b><span class="mut sub">${who ? esc(sentName(s)) + ' · ' : ''}${k('sends.by', { date: dayOf(s.at) })}${s.can ? '' : ` · ${s.kind && canEdit() ? k('sends.health') : ''}`}</span></span>${s.can ? `<button class="b p" data-do="checkSend" data-id="${s.id}" data-key="c${s.id}" aria-label="${k('sends.check')}: ${esc(s.who)}, ${esc(sentName(s))}">${k('sends.check')}</button>` : `<span class="tag soon">${k('sends.waits')}</span>`}</div>`;
const sentBox = (list, who) => !list.length ? '' : `<section class="box"><h3>${k(who ? 'sends.title' : 'sends.one')}</h3><p class="mut" style="margin:-6px 0 8px">${k('sends.note')}</p>${list.map(s => sentRow(s, who)).join('')}</section>`;
function checkSend(b) {
  const s = sends.find(x => x.id === b.dataset.id), d = s.kind && state.crew.find(c => c.id === s.crew)?.docs.find(x => x.kind === s.kind);
  form(sentName(s), `<p>${k('sends.text', { who: s.who, date: dayOf(s.at) })}</p><div class="row"><button type="button" class="b" data-do="openSent" data-id="${s.id}">${k('sends.open')}</button><span class="mut">${k('sends.logged')}</span></div><div id="scan"></div>
    <fieldset class="pick"><legend>${k('sends.what')}</legend>${['yes', 'no'].map(x => `<label><input type="radio" name="ok" value="${x}"><span>${k('sends.' + x)}</span></label>`).join('')}</fieldset>
    ${!d || d.yearly ? '' : `<label data-if="yes" hidden>${k(d.dated ? 'until' : 'untilOpt')}<input class="f" type="date" name="until" value="${esc(s.until)}"></label>`}
    <label data-if="no" hidden>${k('sends.comment')}<textarea class="f" name="comment" rows="3" maxlength="1000" style="height:auto;padding:12px 14px"></textarea><span class="mut">${k('sends.commentNote')}</span></label>`, T('kom.sends.save'), async data => {
    const good = data.get('ok') === 'yes', until = data.get('until') || ''; if (!data.get('ok')) return T('kom.sends.pick');
    if (good && d && !d.yearly && ((d.dated && !until) || $('dform').elements.until.validity.badInput)) return T('kom.needDate');
    if (!good && !data.get('comment').trim()) return T('errors.need_comment');
    await api.profile.check(s.id, good, good ? until : '', data.get('comment')); toast(T('kom.sends.done')); await load();
  });
  const f = $('dform'); f.addEventListener('change', () => { const x = new FormData(f).get('ok'); for (const e of f.querySelectorAll('[data-if]')) e.hidden = e.dataset.if !== x; });
}
const openSent = b => { const s = sends.find(x => x.id === b.dataset.id); return showFile(b, { name: s.file }, s.pdf, () => api.profile.sentFile(s.id)); };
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
    let next; try { next = await FAILAS.picture(file); } catch (w) { console.warn(w); }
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
  start, out: () => api.signOut(), close: () => dlg.close(), sheet: showSheet, health: b => window.ANKETA.health(b).catch(e => e.code === 'cancelled' || toast(errT(e))), openFile, checkSend, openSent, addFile, dropFile, photo: editPhoto, photoOff: removePhoto, rule: b => editRule(setup.docs.find(d => d.id === b.dataset.id)), badge: issueBadge, badgeSet: badgeSettings, badgePrint: printBadge, rolePrint: printRoles, printAll, printPick: () => { const n = chosen().length; off.clear(); if (n) for (const b of badges) off.add(b.id); draw(); }, account: linkAccount, add: () => editMember(), edit: () => editMember(open1(), card.data), doc: b => { const c = open1(); editDoc(c, c.docs.find(d => d.kind === b.dataset.kind)); },
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => { const id = e.target.dataset.print; if (id) off[e.target.checked ? 'delete' : 'add'](id); else if (e.target.id === 'withRole') withRole = e.target.checked; else return; draw(); });
addEventListener('input', e => { if (e.target.id === 'find') find = e.target.value; else if (e.target.id === 'role') role = e.target.value; else if (e.target.id === 'lack') history.replaceState(null, '', '#' + LIST + (e.target.value ? '/' + e.target.value : '')); else return; $('rows').innerHTML = rows(); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!state) return; card = null; sheet = null; photo = null; files = null; badge = null; badges = null; picks = null; setup = null; cardOf = ''; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', () => { if (document.activeElement?.id !== 'find') quiet(); }); addEventListener('online', quiet);
start();
})();
