/* Atranka: kandidatų sąrašas, kandidato kortelė, komandos etapai ir dokumentų sąrašas.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'atr';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), a = (key, v) => t('atr.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
const L = window.LAIKAS, roleName = r => r ? T('mis.roles')[r] || r : T('atr.noRole');

let access = null, team = null, state = null, card = null, draft = null;
const here = () => location.hash.slice(1), onSettings = () => here() === 'nustatymai', onGroups = () => here() === 'grupes' || here().startsWith('g/'), canEdit = () => state.level >= 2;
const open1 = () => state.list.find(c => c.id === here());
const stages = () => state.setup.stages, stageNo = id => stages().findIndex(s => s.id === id), stage = id => stages()[stageNo(id)];

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

/* ---------- paleidimas ---------- */
async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !(team.levels[M] >= 1)) return location.replace('app');
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() {
  const id = here(), [next] = await Promise.all([api.selection.list(team.id), GP.load({ team: team.id, cards: true, toast, quiet, saved: async text => { toast(text); await load(); } })]), c = next.level >= 2 && next.list.some(c => c.id === id) ? await api.selection.card(id) : null;
  if (here() !== id) return;
  state = next; card = c; draw();
}
/* grįžus į langą parodomi kitų žmonių pakeitimai; atidarytas dialogas ir nebaigti nustatymai netrikdomi */
const quiet = () => { if (team && !$('dlg').open && !document.hidden && !onSettings()) load().catch(e => console.warn(e)); };

/* ---------- langai ---------- */
function shell(body) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(x => x.href).map(x => link(x.href, x.name, x.id === M)).join('')}</nav></div></div>
    <h1>${a('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
function draw() {
  const focus = document.activeElement?.dataset?.key;
  if (onSettings()) drawSettings(); else if (onGroups()) shell(here() === 'grupes' ? `<a class="back" href="#">← ${a('all')}</a>${GP.listPage()}` : GP.onePage(here().slice(2))); else if (open1()) drawCard(open1()); else drawList();
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
const stageText = c => T('atr.stageOf', { n: stageNo(c.stage) + 1, all: stages().length, name: stage(c.stage).name });
const GP = window.GRUPES, PK = window.POKALBIS, talkOn = () => stageNo(state.setup.talk_stage) >= 0, talkWaits = c => c.status === 'active' && talkOn() && c.stage === state.setup.talk_stage && !PK.settled(c.talk);
const talkTag = c => !talkOn() || !c.talk && !talkWaits(c) || PK.settled(c.talk) ? '' : `<span class="tag ${c.talk?.status === 'planned' ? 'none' : 'soon'}">${c.talk?.status === 'planned' ? a('talk.tag', { at: L.show(c.talk.at, L.HOME) }) : a('talk.tagDecide')}</span>`;
const waits = c => c.docs.sent + (c.form === 'sent');
function drawList() {
  const by = s => state.list.filter(c => c.status === s), on = by('active'), wait = on.reduce((n, c) => n + waits(c), 0);
  const num = (name, n, hot) => `<div class="rot${hot ? ' lack' : ''}"><span>${name}</span><strong>${n}</strong></div>`;
  /* pirmi rodomi tie, kurių dokumentai laukia patikros */
  const row = c => `<a class="li cand" href="#${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.name)}</b><span class="mut">${esc(roleName(c.role))}</span>${c.status === 'active' ? `<span class="mut">${esc(stageText(c))}</span><span class="bar" aria-hidden="true">${stages().map((_, i) => `<i class="${i < stageNo(c.stage) ? 'was' : i === stageNo(c.stage) ? 'now' : ''}"></i>`).join('')}</span>` : ''}</span>
    ${c.status === 'active' ? `<span class="docs">${talkTag(c)}${GP.short(c)}${c.docs.sent ? `<span class="tag soon">${a('waiting', { n: c.docs.sent })}</span>` : ''}${c.form === 'sent' ? `<span class="tag soon">${t('ank.waiting')}</span>` : ''}${c.docs.all ? `<span class="tag ${c.docs.ok === c.docs.all ? 'good' : 'none'}">${a('docsOk', { n: c.docs.ok, all: c.docs.all })}</span>` : ''}${c.invite === 'joined' ? '' : `<span class="tag none">${a('invites.' + c.invite)}</span>`}</span>` : ''}</a>`;
  shell(`${team.levels.kom >= 1 ? `<nav class="tabs" aria-label="${t('kom.title')}"><a href="personalas.html">${t('kom.home')}</a><a href="personalas.html#nariai">${t('kom.all')}</a><a href="#" aria-current="page">${t('kom.candidates')}</a></nav>` : ''}<div class="row head"><h2 class="grow">${a('all')}</h2><a class="b go" href="#nustatymai">${a('settings')}</a>${canEdit() && stages().length ? `<button class="b p" data-do="add">${a('add')}</button>` : ''}</div>
    ${here() ? `<p class="tip warn" style="margin:0">${a('gone')}</p>` : ''}${stages().length ? '' : `<p class="tip warn" style="margin:0">${a('noStages')}</p>`}
    <div class="rots three">${num(a('active'), on.length)}${num(a('toCheck'), wait, wait > 0)}${num(a('done'), by('member').length)}</div>
    ${GP.brief()}
    ${state.list.length ? ['active', 'member', 'ended'].map(s => by(s).length || s === 'active' ? `<section class="box"><h3>${a('groups.' + s)}</h3>${by(s).sort((x, y) => (waits(y) > 0) - (waits(x) > 0)).map(row).join('') || `<p class="mut">${a('noneActive')}</p>`}</section>` : '').join('') : `<p class="box">${a('none')}</p>`}`);
}

const later = d => d.from && d.from > new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' });
const docTag = d => `<span class="tag ${{ ok: 'good', sent: 'soon', back: '', gone: '', none: 'none' }[d.status]}">${d.status === 'ok' && d.until ? a('okUntil', { date: d.until }) : a('states.' + d.status)}</span>`;
const checkName = d => d.status === 'ok' ? 'recheck' : d.status === 'sent' ? 'check' : 'mark';
const lacking = no => (card?.docs || []).filter(d => d.must && d.status !== 'ok' && stageNo(d.stage) <= no).map(d => d.name)
  .concat(hasForm() && card?.form !== 'ok' && stageNo(state.setup.form_stage) <= no ? T('ank.title') : []);
const hasForm = () => stageNo(state.setup.form_stage) >= 0 && state.setup.form.sections.length > 0;
function drawCard(c) {
  const edit = canEdit() && card?.id === c.id, on = c.status === 'active', no = stageNo(c.stage), next = stages()[no + 1], v = edit ? card.data.data : null, keep = state.setup.keep, talkNo = stageNo(state.setup.talk_stage);
  const field = f => `<dt>${a('fields.' + f)}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? esc(v[f]) : a('empty')}${f === 'note' ? ` <span class="mut">(${a('noteHelp').replace(/\.$/, '')})</span>` : ''}</dd>`;
  const doc = d => `<div class="li"><span class="grow"><b>${esc(d.name)}</b>${d.must ? '' : ` <span class="mut">${later(d) ? a('mustFrom', { date: d.from }) : a('optional')}</span>`}<span class="mut sub">${esc([d.answer, d.checked && T('atr.checked', { date: d.checked, by: d.by }), d.status === 'none' && stageNo(d.stage) > no && T('atr.later', { name: stage(d.stage).name })].filter(Boolean).join(' · '))}</span></span>${docTag(d)}${on ? `<button class="b${d.status === 'sent' ? ' p' : ''}" data-do="doc" data-id="${esc(d.id)}" data-key="d${esc(d.id)}" aria-label="${a(checkName(d))}: ${esc(d.name)}">${a(checkName(d))}</button>` : ''}${d.status === 'back' ? `<span class="cm">${esc(d.comment)}</span>` : ''}</div>`;
  shell(`<a class="back" href="#">← ${a('all')}</a>
    <div class="row head"><div class="grow"><h2>${esc(c.name)}</h2><p class="mut">${esc(roleName(c.role))}</p></div>${edit && c.status !== 'member' ? `<button class="b" data-do="edit" data-key="edit">${t('edit')}</button>` : ''}</div>
    ${c.status === 'member' ? `<section class="box can yes"><div class="row"><h3 class="grow">${a('isMember')}</h3>${card?.crew_id && team.levels.kom >= 1 ? `<a class="b go" href="personalas.html#${esc(card.crew_id)}">${a('openMember')}</a>` : ''}</div></section>` : ''}
    ${c.status === 'ended' ? `<section class="box can no"><div class="row"><h3 class="grow">${a('ended')}</h3>${edit ? `<button class="b" data-do="resume">${a('resume')}</button>` : ''}</div></section>` : ''}
    ${on ? `<section class="box"><h3>${a('path')}</h3><ol class="st any">${stages().map((s, i) => `<li class="${i < no ? 'was' : i === no ? 'now' : ''}"${i === no ? ' aria-current="step"' : ''}><span>${i + 1}</span>${esc(s.name)}</li>`).join('')}</ol>
      ${edit ? `<div class="row" style="margin-top:16px">${next ? `<button class="b${talkWaits(c) ? '' : ' p'}" data-do="next" data-key="next">${a('next', { name: next.name })}</button>` : `<button class="b p" data-do="finish" data-key="finish">${a('finish')}</button>`}<button class="b" data-do="stage" data-key="stage">${a('changeStage')}</button></div>` : ''}</section>` : ''}
    ${edit ? `${on && talkOn() && no >= talkNo ? PK.section(card.talk, talkWaits(c), stage(state.setup.talk_stage).name) : ''}${on ? GP.card(c) : ''}${on ? `<section class="box"><h3>${a('access')}</h3><div class="row"><p class="grow">${a('accessText.' + c.invite, { date: card.invite_until && L.show(card.invite_until, L.HOME), user: card.username })}</p><button class="b${c.invite === 'none' ? ' p' : ''}" data-do="invite" data-key="invite">${a(c.invite === 'none' ? 'makeLink' : 'newLink')}</button></div></section>` : ''}
    <section class="box"><h3>${a('docs')}</h3><p class="mut" style="margin:-6px 0 8px">${a(keep ? 'docsKeep' : 'docsNote')}</p>${card.docs.map(doc).join('') || `<p class="mut">${a('docsNone')}</p>`}</section>
    ${on && hasForm() ? `<section class="box"><h3>${t('ank.title')}</h3><div class="row"><p class="grow">${card.form ? `<span class="tag ${{ ok: 'good', sent: 'soon', draft: 'none', back: '' }[card.form]}">${t('ank.states.' + card.form)}</span>` : t('ank.notYet', { name: stage(state.setup.form_stage).name })}</p>${card.form && card.form !== 'draft' ? `<button class="b${card.form === 'sent' ? ' p' : ''}" data-do="form" data-key="form">${t('ank.open')}</button>` : ''}</div>${card.form === 'draft' ? `<p class="mut">${t('ank.fillsNow')}</p>` : ''}</section>` : ''}
    ${on && talkOn() && no < talkNo ? PK.section(card.talk, false, stage(state.setup.talk_stage).name) : ''}
    <section class="box"><h3>${a('contacts')}</h3><dl>${['phone', 'email', 'licence_no', 'note'].map(field).join('')}</dl></section>
    <section class="box"><h3>${a('log')}</h3><p class="mut" style="margin:-6px 0 10px">${a('logNote')}</p>${card.log.map(r => `<div class="li"><span class="mut when">${esc(L.show(r.at, L.HOME))}</span><span class="grow"><b>${esc(r.by)}</b> ${a('logs.' + r.action, r.detail.at ? { at: L.show(r.detail.at, L.HOME) } : r.detail)}</span></div>`).join('')}</section>
    ${on ? `<button class="b bad" style="justify-self:start" data-do="end">${a('end')}</button>` : ''}` : ''}`);
}

/* ---------- nustatymai ---------- */
const newId = () => crypto.randomUUID().slice(0, 8);
function drawSettings() {
  const can = state.level === 3; draft ||= structuredClone(state.setup); draft.help ||= { name: '', phone: '', email: '' };
  const dis = can ? '' : ' disabled', lines = (list, k, i) => can ? `<div class="ops"><button type="button" class="b" data-do="move" data-l="${k}" data-i="${i}" data-by="-1"${i ? '' : ' disabled'}>${a('set.up')}</button><button type="button" class="b" data-do="move" data-l="${k}" data-i="${i}" data-by="1"${i < list.length - 1 ? '' : ' disabled'}>${a('set.down')}</button><button type="button" class="b bad" data-do="drop" data-l="${k}" data-i="${i}">${a('set.remove')}</button></div>` : '';
  const opt = (v, name, on) => `<option value="${esc(v)}"${on ? ' selected' : ''}>${esc(name)}</option>`, tick = (i, f, on) => `<label class="tick"><input type="checkbox" data-l="docs" data-i="${i}" data-f="${f}"${on ? ' checked' : ''}${dis}><span>${a('set.' + f)}</span></label>`;
  shell(`<a class="back" href="#">← ${a('all')}</a><div class="head"><h2>${a('set.title')}</h2><p class="mut">${a(can ? 'set.text' : 'set.view')}</p></div>
    <section class="box"><h3>${a('set.stages')}</h3><p class="mut" style="margin:-6px 0 0">${a('set.stagesNote')}</p>${draft.stages.map((s, i) => `<div class="setrow"><div class="two2"><label>${i + 1}. ${a('set.name')}<input class="f" maxlength="80" data-l="stages" data-i="${i}" data-f="name" value="${esc(s.name)}"${dis}></label></div><label>${a('set.info')}<textarea class="f" style="min-height:64px" maxlength="1000" data-l="stages" data-i="${i}" data-f="info"${dis}>${esc(s.info)}</textarea></label><label class="tick"><input type="checkbox" data-l="stages" data-i="${i}" data-f="group"${s.group ? ' checked' : ''}${dis}><span>${t('grp.setGroup')}</span></label>${lines(draft.stages, 'stages', i)}</div>`).join('')}
      ${can ? `<button class="b" style="margin-top:14px" data-do="more" data-l="stages">${a('set.addStage')}</button>` : ''}</section>
    <section class="box"><h3>${a('set.docs')}</h3><label class="tick"><input type="checkbox" id="keep"${draft.keep ? ' checked' : ''}${dis}><span>${a('set.keep')}<span class="mut">${a('set.keepNote')}</span></span></label>
      ${draft.docs.map((d, i) => `<div class="setrow"><div class="two2"><label>${a('set.name')}<input class="f" maxlength="120" data-l="docs" data-i="${i}" data-f="name" value="${esc(d.name)}"${dis}></label><label>${a('set.note')}<input class="f" maxlength="500" data-l="docs" data-i="${i}" data-f="note" value="${esc(d.note)}"${dis}></label>
        <label>${a('set.stage')}<select class="f" data-l="docs" data-i="${i}" data-f="stage"${dis}>${draft.stages.map(s => opt(s.id, s.name, s.id === d.stage)).join('')}</select></label><label>${a('set.type')}<select class="f" data-l="docs" data-i="${i}" data-f="type"${dis}>${Object.entries(T('atr.set.types')).map(([k, n]) => opt(k, n, k === d.type)).join('')}</select></label>
        <label>${a('set.kind')}<select class="f" data-l="docs" data-i="${i}" data-f="kind"${dis}>${opt('', T('atr.set.noKind'), !d.kind)}${[...new Set([...state.kinds, d.kind].filter(Boolean))].map(k => opt(k, state.kind_names?.[k] || T('kom.kinds')[k] || k, k === d.kind)).join('')}</select></label>
        <label>${a('set.from')}<input class="f" type="date" data-l="docs" data-i="${i}" data-f="from" value="${esc(d.from)}"${dis}></label>${['why', 'wher', 'fits'].map(k => `<label>${a('set.' + k)}<input class="f" maxlength="500" data-l="docs" data-i="${i}" data-f="${k}" value="${esc(d[k])}"${dis}></label>`).join('')}</div>
        <div class="ticks">${tick(i, 'must', d.must)}${tick(i, 'dated', d.dated)}${tick(i, 'medic', d.medic)}${d.type === 'file' ? `<label class="tick"><input type="checkbox" data-paper="${i}"${d.paper ? ' checked' : ''}${dis}><span>${a('paper.set')}</span></label>` : ''}</div>${d.paper ? paperSet(d.paper, i, dis) : ''}${lines(draft.docs, 'docs', i)}</div>`).join('')}
      ${can && draft.stages.length ? `<button class="b" style="margin-top:14px" data-do="more" data-l="docs">${a('set.addDoc')}</button>` : ''}</section>
    <section class="box"><h3>${a('set.help')}</h3><p class="mut" style="margin:-6px 0 12px">${a('set.helpText')}</p><div class="two2">${[['name', 'helpName', 120], ['phone', 'helpPhone', 25], ['email', 'helpEmail', 200]].map(([k, name, max]) => `<label>${a('set.' + name)}<input class="f" maxlength="${max}" autocomplete="off" data-p="help.${k}" value="${esc(draft.help[k])}"${dis}></label>`).join('')}</div></section>
    ${drawForm(can, opt)}
    <section class="box"><h3>${a('talk.set.title')}</h3><p class="mut" style="margin:-6px 0 12px">${a('talk.set.text')}</p><label>${a('talk.set.stage')}<select class="f" data-p="talk_stage"${dis}>${opt('', T('atr.talk.set.off'), !draft.talk_stage)}${draft.stages.map(s => opt(s.id, s.name, s.id === draft.talk_stage)).join('')}</select></label>
      ${draft.talk.map((q, i) => `<div class="setrow"><label>${i + 1}. ${a('talk.set.name')}<input class="f" maxlength="120" data-l="talk" data-i="${i}" data-f="name" value="${esc(q.name)}"${dis}></label><label>${a('talk.set.ask')}<textarea class="f" style="min-height:64px" maxlength="1000" data-l="talk" data-i="${i}" data-f="ask"${dis}>${esc(q.ask)}</textarea></label>${lines(draft.talk, 'talk', i)}</div>`).join('')}
      ${can ? `<div class="row" style="margin-top:14px"><button class="b" data-do="more" data-l="talk">${a('talk.set.add')}</button>${draft.talk.length ? '' : `<button class="b" data-do="talkTemplate">${a('talk.set.template')}</button>`}</div>` : ''}</section>
    ${can ? `<div class="stick"><button class="b p" data-do="saveSet">${t('save')}</button><a class="b go" href="#">${t('cancel')}</a></div>` : ''}`);
}
/* pildomos formos tekstas; laukelių sąrašas visoms formoms vienodas */
const paperNew = d => ({ to: '', title: d.name || T('atr.paper.title'), date: '(data)', place: '(sudarymo vieta)', ask: '', mine: 'Mano duomenys:', fields: Object.entries(T('atr.paper.fields')).map(([id, label]) => ({ id, label })), text: '', sign: '(vardas, pavardė, parašas)' });
const paperSet = (f, i, dis) => `<details data-part="paper${i}"${openPart === 'paper' + i ? ' open' : ''}><summary>${a('paper.setText')}</summary><div class="paperset">${[['to', 'setTo', 1], ['title', 'setTitle', 2], ['ask', 'setAsk', 2], ['text', 'setBody', 0], ['sign', 'setSign', 1]].map(([k, name, rows]) => `<label>${a('paper.' + name)}${rows === 1 ? `<input class="f" maxlength="300" data-p="docs.${i}.paper.${k}" value="${esc(f[k])}"${dis}>` : `<textarea class="f" style="min-height:${rows ? 64 : 220}px" maxlength="${rows ? 500 : 9000}" data-p="docs.${i}.paper.${k}"${dis}>${esc(f[k])}</textarea>`}</label>`).join('')}<p class="mut">${a('paper.setFields', { list: f.fields.map(q => q.label).join(', ') })}</p></div></details>`;
/* anketos sudėtis: data-p – kelias iki keičiamos reikšmės juodraštyje */
let openPart = '';
const CARD = ['phone', 'email', 'workplace', 'position', 'langs', 'kin1_name', 'kin1_rel', 'kin1_phone', 'kin2_name', 'kin2_rel', 'kin2_phone'];
const cardName = m => (m.startsWith('kin') ? T('kom.kinN', { n: m[3] }) + ': ' : '') + T('kom.fields')[m];
/* klausimai, nuo kurių gali priklausyti kitas tos pačios dalies klausimas */
const asks = (part, q) => part.fields.filter(x => x !== q && x.type === 'select' && !x.when && x.label && x.options.length);
function drawForm(can, opt) {
  const dis = can ? '' : ' disabled', f = draft.form, s = (key, v) => t('ank.set.' + key, v);
  const input = (p, name, v, max) => `<label>${s(name)}<input class="f" maxlength="${max}" data-p="${p}" value="${esc(v)}"${dis}></label>`, tick = (p, name, on) => `<label class="tick"><input type="checkbox" data-p="${p}"${on ? ' checked' : ''}${dis}><span>${s(name)}</span></label>`;
  const ops = (list, i, p, what) => can ? `<div class="ops"><button type="button" class="b" data-do="fmove" data-at="${p}" data-i="${i}" data-by="-1"${i ? '' : ' disabled'} aria-label="${a('set.up')}: ${esc(what)}">${a('set.up')}</button><button type="button" class="b" data-do="fmove" data-at="${p}" data-i="${i}" data-by="1"${i < list.length - 1 ? '' : ' disabled'} aria-label="${a('set.down')}: ${esc(what)}">${a('set.down')}</button><button type="button" class="b bad" data-do="fdrop" data-at="${p}" data-i="${i}" aria-label="${a('set.remove')}: ${esc(what)}">${a('set.remove')}</button></div>` : '';
  const question = (part, si) => (q, i) => { const p = `form.sections.${si}.fields.${i}`; return `<div class="setrow"><div class="two2">${input(p + '.label', 'label', q.label, 200)}${input(p + '.note', 'note', q.note, 500)}
    <label>${s('type')}<select class="f" data-p="${p}.type"${dis}>${Object.entries(T('ank.set.types')).map(([v, n]) => opt(v, n, v === q.type)).join('')}</select></label>
    ${!part.health && ['text', 'select'].includes(q.type) ? `<label>${s('map')}<select class="f" data-p="${p}.map"${dis}>${opt('', T('ank.set.noMap'), !q.map)}${CARD.map(m => opt(m, cardName(m), m === q.map)).join('')}</select></label>` : ''}</div>
    ${['select', 'multi'].includes(q.type) ? `<label>${s('options')}<textarea class="f" data-p="${p}.options"${dis}>${esc(q.options.join('\n'))}</textarea></label>` : ''}${!q.must && asks(part, q).length ? `<label>${s('when')}<select class="f" data-p="${p}.when"${dis}>${opt('', T('ank.set.always'), !q.when)}${asks(part, q).flatMap(x => x.options.map(v => opt(JSON.stringify({ id: x.id, is: v }), T('ank.set.whenIs', { q: x.label, v }), q.when?.id === x.id && q.when.is === v))).join('')}</select></label>` : ''}${tick(p + '.must', 'must', q.must)}${ops(part.fields, i, `form.sections.${si}.fields`, q.label)}</div>`; };
  return `<section class="box"><h3>${s('title')}</h3><p class="mut" style="margin:-6px 0 12px">${s('text')}</p>
    <label>${s('stage')}<select class="f" data-p="form_stage"${dis}>${opt('', T('ank.set.off'), !draft.form_stage)}${draft.stages.map(x => opt(x.id, x.name, x.id === draft.form_stage)).join('')}</select></label>
    <label style="display:block;margin-top:12px">${s('consent')}<textarea class="f" style="min-height:64px" maxlength="2000" data-p="form.consent"${dis}>${esc(f.consent)}</textarea></label>
    <label style="display:block;margin-top:12px">${s('prep')}<textarea class="f" style="min-height:64px" maxlength="500" data-p="form.prep"${dis}>${esc(f.prep)}</textarea></label>
    ${f.sections.map((x, i) => `<div class="setrow"><div class="two2">${input(`form.sections.${i}.name`, 'part', x.name, 80)}</div>${tick(`form.sections.${i}.health`, 'health', x.health)}
      <details data-part="${esc(x.id)}"${openPart === x.id ? ' open' : ''}><summary>${s('questions', { n: x.fields.length })}</summary>${x.fields.map(question(x, i)).join('')}${can ? `<button class="b" style="margin-top:14px" data-do="fmore" data-i="${i}">${s('addQuestion')}</button>` : ''}</details>${ops(f.sections, i, 'form.sections', x.name)}</div>`).join('')}
    ${can ? `<button class="b" style="margin-top:14px" data-do="fmore">${s('addPart')}</button>` : ''}</section>`;
}
const at = path => path.split('.').reduce((o, key) => o[key], draft);
function setAt(x) {
  const keys = x.dataset.p.split('.'), f = keys.pop(), o = keys.length ? at(keys.join('.')) : draft;
  o[f] = x.type === 'checkbox' ? x.checked : f === 'options' ? x.value.split('\n').map(v => v.trim()).filter(Boolean) : f === 'when' ? x.value ? JSON.parse(x.value) : null : ['map', 'form_stage', 'talk_stage'].includes(f) ? x.value || null : x.value;
  if (f === 'health' && o.health) for (const q of o.fields) q.map = null;
  if (f === 'type' && !['text', 'select'].includes(o.type)) o.map = null;
  if (f === 'must' && o.must) delete o.when;
  if (['type', 'health', 'must', 'when'].includes(f)) { redraw(); document.querySelector(`[data-p="${x.dataset.p}"]`).focus({ preventScroll: true }); }
}
async function saveSettings(b) {
  b.disabled = true;
  try { await api.selection.setup(team.id, state.setup, draft); draft = null; toast(T('saved')); location.hash = ''; }
  catch (e) { console.warn(e); b.disabled = false; toast(errT(e)); if (e.code === 'conflict') { draft = null; await load(); } }
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; unsaved = false; });
/* ilgi užrašai: pirmą kartą uždarant neišsaugotus tik įspėjama */
let unsaved = false;
const guard = () => $('dform').addEventListener('input', () => { unsaved = true; });
function mayClose() { if (!unsaved) return true; unsaved = false; $('derr').textContent = T('atr.talk.unsaved'); $('derr').hidden = false; $('derr').scrollIntoView({ block: 'center' }); return false; }
dlg.addEventListener('cancel', e => { if (!mayClose()) e.preventDefault(); });
function open(html, wide) { dlg.className = wide ? 'wide' : ''; dlg.innerHTML = `<div class="in">${html}</div>`; if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; }
/* buttons: [tekstas, klasė, veiksmas]; veiksmas grąžina klaidos tekstą, false (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, buttons, wide) {
  open(`<h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button>${buttons.map(([name, cls], i) => `<button class="b ${cls}" value="${i}">${esc(name)}</button>`).join('')}</div></form>`, wide);
  $('dform').querySelector('input:not([type=checkbox]),select,textarea')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const all = [...e.target.querySelectorAll('.ft button')], err = $('derr'), go = buttons[+(e.submitter?.value || 0)][2]; for (const b of all) b.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    for (const b of all) b.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else if (r !== false) dlg.close();
  };
}
const saved = async () => { toast(T('saved')); await load(); };
function editCandidate(was) {
  const v = was?.data || {}, f = (name, type = 'text') => `<label>${a('fields.' + name)}<input class="f" name="d_${name}" type="${type}" maxlength="200" autocomplete="off" value="${esc(v[name])}"></label>`;
  form(was ? T('edit') : T('atr.add'), `<p class="mut">${a('demo')}</p><label>${t('fullName')}<input class="f" name="name" maxlength="100" autocomplete="off" value="${esc(was?.name)}"></label>
    <label>${a('role')}<select class="f" name="role"><option value="">${a('noRole')}</option>${state.roles.map(r => `<option value="${r}"${r === was?.role ? ' selected' : ''}>${esc(roleName(r))}</option>`).join('')}</select></label>
    ${f('phone', 'tel')}${f('email', 'email')}${f('licence_no')}<label>${a('fields.note')} <span class="mut">${a('noteHelp')}</span><textarea class="f" name="d_note" maxlength="2000">${esc(v.note)}</textarea></label>`, [[T('save'), 'p', async data => {
    if (!data.get('name').trim()) return T('errors.bad_name');
    const id = await api.selection.save(team.id, was ? here() : null, was || null, { name: data.get('name'), role: data.get('role') || null, data: Object.fromEntries([...data].filter(([n]) => n.startsWith('d_')).map(([n, x]) => [n.slice(2), x])) });
    if (!was) { history.pushState(null, '', '#' + id); scrollTo(0, 0); }
    await saved();
  }]]);
}
const lackText = no => { const l = lacking(no); return l.length ? `<p class="tip warn" style="margin:0">${a('stageLack', { list: l.join(', ') })}</p>` : ''; };
/* einant už pokalbio etapo: dar nenuspręsta arba išvada ne „tinka“ */
const talkText = no => { const x = card?.talk; if (!talkOn() || stageNo(state.setup.talk_stage) > no) return ''; return !PK.settled(x) ? `<p class="tip warn" style="margin:0">${a('talk.lack')}</p>` : x.outcome && x.outcome !== 'yes' ? `<p class="tip warn" style="margin:0">${a('talk.lackOutcome', { outcome: T('atr.talk.outcomes.' + x.outcome) })}</p>` : ''; };
/* einant iš mokymų etapo: dar nebuvo grupėje arba mokymai nebaigti */
const groupText = () => { const s = GP.lack(open1()); return s ? `<p class="tip warn" style="margin:0">${esc(s)}</p>` : ''; };
const move = to => async () => { await api.selection.stage(here(), open1().stage, to); await saved(); };
function nextStage() {
  const no = stageNo(open1().stage), next = stages()[no + 1];
  if (!lacking(no).length && !talkText(no) && !groupText()) return move(next.id)().catch(e => { toast(errT(e)); quiet(); });
  form(T('atr.next', { name: next.name }), lackText(no) + talkText(no) + groupText(), [[T('atr.stageYes'), 'p', move(next.id)]]);
}
function pickStage() {
  const c = open1();
  form(T('atr.changeStage'), `<fieldset class="pick"><legend>${a('pickStage')}</legend>${stages().map((s, i) => `<label><input type="radio" name="to" value="${esc(s.id)}"${s.id === c.stage ? ' checked' : ''}>${i + 1}. ${esc(s.name)}${s.id === c.stage ? `<span class="mut">${a('current')}</span>` : ''}</label>`).join('')}</fieldset>${lackText(stageNo(c.stage))}`, [[T('atr.stageYes'), 'p', data => move(data.get('to'))()]]);
}
async function checkDoc(id) {
  const c = open1(), d = card.docs.find(x => x.id === id), none = ['none', 'gone', 'back'].includes(d.status);
  const act = good => async data => {
    const until = data.get('until') || '', text = data.get('comment') || '';
    if (good && d.dated && !until) return T('errors.need_date'); if (!good && !text.trim()) return T('errors.need_comment');
    await api.selection.check(c.id, d.id, d.version, good, until, text); await saved();
  };
  form(d.name, `${d.note ? `<p class="mut">${esc(d.note)}</p>` : ''}${none ? `<p>${a('acceptPaper')}</p>` : ''}${d.answer ? `<dl><dt>${a('answer')}</dt><dd><b>${esc(d.answer)}</b></dd></dl>` : ''}
    ${d.file ? `<div id="scan"><button type="button" class="b" data-do="file" data-id="${esc(d.id)}">${a('openFile')}</button> <span class="mut">${esc(d.file_name)}</span></div>` : ''}
    ${d.dated ? `<label>${a('until')}<input class="f" type="date" name="until" value="${esc(d.until)}"></label>` : ''}${none ? '' : `<label>${a('comment')}<textarea class="f" name="comment" maxlength="1000">${esc(d.comment)}</textarea></label>`}`,
  [...none ? [] : [[T('atr.sendBack'), 'bad', act(false)]], [T('atr.accept'), 'p', act(true)]], !!d.file);
}
async function checkForm() {
  const c = open1(), f = await api.form.candidate(c.id);
  const act = good => async data => { const text = data.get('comment') || ''; if (!good && !text.trim()) return T('errors.need_comment'); await api.form.check(c.id, f.version, good, text); await saved(); };
  form(`${T('ank.title')}: ${c.name}`, `<div class="sheet">${window.ANKETA.view(f)}</div>${f.status === 'back' ? `<p class="tip warn" style="margin:0">${esc(f.comment)}</p>` : `<label>${t('ank.comment')}<textarea class="f" name="comment" maxlength="1000"></textarea></label>`}`,
    f.status === 'back' ? [] : [[T('ank.acceptBack'), 'bad', act(false)], ...f.status === 'ok' ? [] : [[T('ank.accept'), 'p', act(true)]]], true);
  dlg.scrollTop = 0; $('dform').querySelector('button')?.focus({ preventScroll: true });
}
/* kas pasirašė elektroniniu parašu: rodoma, kas įrašyta faile; galiojimas tikrinamas oficialioje svetainėje */
const words = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').split(/[^a-z]+/).filter(Boolean).sort().join(' ');
function signNote(bytes, name, paper) {
  const l = window.PRASYMAS.signers(bytes); if (!l.length) return paper ? a('paper.none') : '';
  return l.map(x => { const who = x.name || T('atr.paper.noName'); return `<div><b>${x.at ? a('paper.signedBy', { who, at: L.show(x.at, L.HOME) }) : a('paper.signedNoTime', { who })}</b></div>`; }).join('')
    + (l.some(x => words(x.name) === words(name)) ? '' : `<div class="err">${a('paper.other')}</div>`) + `<div>${a('paper.verify')} <a href="https://www.gosign.lt" target="_blank" rel="noopener noreferrer">${a('paper.verifyAt')}</a>.</div>`;
}
/* nuotrauka parodoma čia pat, PDF atidaromas naujame skirtuke; į kompiuterį niekas neišsaugoma */
async function showFile(b) {
  const c = open1();
  if (!await api.code.fresh()) try { await window.KODAS(); } catch { return; }
  const tab = card.docs.find(d => d.id === b.dataset.id).file_name.toLowerCase().endsWith('.pdf') ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const f = await api.selection.file(c.id, b.dataset.id);
    const paper = !!card.docs.find(d => d.id === b.dataset.id).paper, note = html => { $('sig')?.remove(); if (html) $('scan')?.insertAdjacentHTML('beforeend', `<div class="tip" id="sig" role="status">${html}</div>`); };
    if (f.type.startsWith('image/')) { tab?.close(); $('scan').innerHTML = `${paper ? `<p class="mut">${a('paper.photo')}</p>` : ''}<img class="scan" alt="${esc(f.name)}" src="data:${esc(f.type)};base64,${esc(f.data)}">`; return; }
    const bytes = Uint8Array.from(atob(f.data), x => x.charCodeAt(0)); note(signNote(bytes, c.name, paper));
    const url = URL.createObjectURL(new Blob([bytes], { type: 'application/pdf' }));
    if (tab) tab.location = url; else location.assign(url);
    setTimeout(() => URL.revokeObjectURL(url), 60000);
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}
function invite() {
  const c = open1(), run = async () => {
    const key = await api.selection.invite(c.id), url = new URL('kandidatas.html#k=' + key, location.href).href; await load();
    open(`<h2>${a('linkTitle')}</h2><p>${a('linkText', { name: c.name })}</p><p class="link">${esc(url)}</p><p class="mut">${a('linkDemo')}</p><div class="ft"><button class="b p" id="copy">${t('copy')}</button><button class="b" data-do="close">${t('done')}</button></div>`);
    $('copy').onclick = () => navigator.clipboard.writeText(url).then(() => { $('copy').textContent = T('copied'); }, () => { $('copy').textContent = T('copyFail'); });
    return false;
  };
  if (c.invite === 'sent') form(T('atr.newLink'), `<p>${a('newLinkSure')}</p>`, [[T('atr.newLink'), 'p', run]]); else run().catch(e => toast(errT(e)));
}
function finish() {
  const c = open1(), l = lacking(stages().length);
  form(T('atr.finish'), `<p><b>${esc(c.name)}</b>, ${esc(roleName(c.role))}</p><p>${a('finishText')}</p>${l.length ? `<p class="tip warn" style="margin:0">${a('lack', { list: l.join(', ') })}</p>` : ''}${talkText(stages().length)}
    <label>${a('approvedBy')}<input class="f" name="by" maxlength="200" autocomplete="off"></label><label>${a('approvedOn')}<input class="f" type="date" name="on"></label>`, [[T('atr.finishYes'), 'p', async data => {
    if (!c.role) return T('errors.need_role'); if (!data.get('by').trim() || !data.get('on')) return T('errors.need_approval');
    await api.selection.member(c.id, data.get('by'), data.get('on')); await saved();
  }]]);
}

/* ---------- pokalbis (pokalbis.js) ---------- */
function talk() {
  const c = open1(), no = stageNo(c.stage), at = c.stage === state.setup.talk_stage;
  return { form, saved, guard, move: to => api.selection.stage(c.id, c.stage, to), clean: () => { unsaved = false; }, id: c.id, name: c.name, talk: card.talk, people: card.talk_people, topics: state.setup.talk, next: at ? stages()[no + 1] : null, lack: at ? lackText(no) : '' };
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const redraw = () => { const y = scrollY; drawSettings(); scrollTo(0, y); };
const DO = {
  start, out: () => api.signOut(), close: () => { if (mayClose()) dlg.close(); }, talkPlan: () => PK.plan(talk()), talkSkip: () => PK.skip(talk()), talkMiss: () => PK.miss(talk()), talkMark: () => PK.mark(talk()), talkIcs: () => PK.ics({ ...card.talk, uid: here() }, T('atr.talk.icsTitle', { name: open1().name })),
  talkTemplate: () => { draft.talk = structuredClone(state.talk_template); redraw(); }, add: () => editCandidate(), edit: () => editCandidate(card.data), next: nextStage, stage: pickStage, invite, finish, doc: b => checkDoc(b.dataset.id), file: showFile, form: () => checkForm().catch(e => { if (e.code === 'cancelled') return; toast(errT(e)); quiet(); }), health: b => window.ANKETA.health(b).catch(e => e.code === 'cancelled' || toast(errT(e))), saveSet: saveSettings,
  end: () => form(T('atr.endSure'), `<p>${a('endText', { name: open1().name })}</p>`, [[T('atr.endYes'), 'c', async () => { await api.selection.end(here(), true); await saved(); }]]),
  resume: () => api.selection.end(here(), false).then(saved, e => { toast(errT(e)); quiet(); }),
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
  more: b => { if (b.dataset.l === 'stages') draft.stages.push({ id: newId(), name: '', info: '' }); else if (b.dataset.l === 'talk') draft.talk.push({ id: newId(), name: '', ask: '' }); else draft.docs.push({ id: newId(), name: '', note: '', stage: draft.stages[0].id, type: 'file', kind: null, must: true, dated: false, medic: false }); redraw(); [...document.querySelectorAll(`[data-l=${b.dataset.l}][data-f=name]`)].at(-1).focus(); },
  move: b => { const l = draft[b.dataset.l], i = +b.dataset.i, j = i + +b.dataset.by; [l[i], l[j]] = [l[j], l[i]]; redraw(); },
  fmore: b => {
    if (b.dataset.i) draft.form.sections[+b.dataset.i].fields.push({ id: newId(), label: '', note: '', type: 'text', options: [], must: false, map: null }); else draft.form.sections.push({ id: openPart = newId(), name: '', health: false, fields: [] });
    redraw(); const n = b.dataset.i ?? draft.form.sections.length - 1, l = document.querySelectorAll(`[data-p^="form.sections.${n}."][data-p$="${b.dataset.i ? '.label' : '.name'}"]`); l[l.length - 1].focus();
  },
  fmove: b => { const l = at(b.dataset.at), i = +b.dataset.i, j = i + +b.dataset.by; [l[i], l[j]] = [l[j], l[i]]; redraw(); },
  fdrop: b => { at(b.dataset.at).splice(+b.dataset.i, 1); redraw(); },
  drop: b => {
    const l = draft[b.dataset.l], i = +b.dataset.i, used = b.dataset.l === 'stages' ? draft.docs.filter(d => d.stage === l[i].id) : [];
    if (used.length) return toast(T('atr.set.stageBusy', { list: used.map(d => d.name).join(', ') }));
    if (b.dataset.l === 'stages' && draft.form_stage === l[i].id) return toast(T('ank.set.stageBusy'));
    if (b.dataset.l === 'stages' && draft.talk_stage === l[i].id) return toast(T('atr.talk.set.stageBusy'));
    if (b.dataset.l === 'stages' && GP.busyStage(l[i].id)) return toast(T('grp.stageBusy'));
    if (b.dataset.l === 'stages' && state.list.some(c => c.stage === l[i].id)) return toast(T('errors.stage_used'));
    l.splice(i, 1); redraw();
  },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('toggle', e => { const id = e.target.dataset?.part; if (id && e.target.open) openPart = id; else if (id === openPart) openPart = ''; }, true);
addEventListener('input', e => { const x = e.target, { l, i, f } = x.dataset; if (x.dataset.paper) { const d = draft.docs[+x.dataset.paper]; if (x.checked) { d.paper = paperNew(d); openPart = 'paper' + x.dataset.paper; } else delete d.paper; redraw(); document.querySelector(`[data-paper="${x.dataset.paper}"]`).focus({ preventScroll: true }); } else if (x.dataset.p) setAt(x); else if (x.id === 'keep') draft.keep = x.checked; else if (l && f) { draft[l][+i][f] = x.type === 'checkbox' ? x.checked : ['kind', 'from'].includes(f) ? x.value || null : x.value; if (f === 'type') { if (x.value !== 'file') delete draft[l][+i].paper; redraw(); document.querySelector(`[data-l=docs][data-i="${i}"][data-f=type]`).focus({ preventScroll: true }); } } });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!state) return; card = null; draft = null; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
