/* Komandos sudarymas: kiekvienos rotacijos žmonės pagal pareigas, jų atsakymai, sudėties tvirtinimas.
   Teises ir taisykles tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. Adresas: #<misija> arba #<misija>/<rotacija>. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), s = (key, v) => t('sud.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
let access = null, team = null, D = null;
const route = () => { const [id, no] = location.hash.slice(1).split('/'); return { id: decodeURIComponent(id || ''), no: +no || 1 }; };
const rot = () => D.rotations.find(r => r.no === route().no) || D.rotations[0], edit = () => D.level >= 2;
/* išvykusi rotacija užrakinta: jos žmones keičia misijos vadovas arba kiti jam leidus */
const gone = () => !!rot().gone, asked = id => rot().changes?.find(h => h.crew === id && h.state === 'asked');

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !APLIKACIJOS(team).some(a => a.id === 'mis')) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.sud) window.TKalba = document.documentElement.lang = team.lang;
    if (!route().id) return location.replace('misijos.html');
    await load();
  } catch (e) {
    console.error(e); const gone = e.code === 'mission_not_found';
    $('app').innerHTML = `<main class="login"><div><p>${gone ? t('errors.mission_not_found') : t('errors.other')}</p>${gone ? `<a class="b p go" style="justify-content:center" href="misijos.html">${t('mis.all')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}</div></main>`;
  }
}
async function load() { const { id } = route(), next = await api.roster.state(id); if (route().id === id) { D = next; draw(); } }
const quiet = () => { if (D && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- skaičiavimai ---------- */
const GROUPS = ['valdymo', 'klinikine', 'logistikos', 'kita'], on = p => p.state !== 'declined';
const postName = p => p.startsWith('x:') ? p.slice(2) : T('mis.roles')[p] || p;
/* visos sudėties pareigos su reikiamu skaičiumi; vienodai pavadintos kitos pareigos sudedamos */
function posts() {
  const out = D.roles.filter(r => D.comp.roles[r.id]).map(r => ({ id: r.id, grp: r.grp, n: D.comp.roles[r.id] }));
  for (const e of D.comp.extra) { const id = 'x:' + e.name, was = out.find(p => p.id === id); if (was) was.n += e.n; else out.push({ id, grp: 'kita', n: e.n }); }
  /* pareigos, kurių sudėtyje nebėra, bet žmonių į jas dar parinkta */
  for (const p of rot().picks || []) if (!out.some(x => x.id === p.post)) out.push({ id: p.post, grp: D.roles.find(r => r.id === p.post)?.grp || 'kita', n: 0 });
  return out;
}
const count = p => rot().counts[p] || 0, need = () => posts().reduce((a, p) => a + p.n, 0), have = () => posts().reduce((a, p) => a + count(p.id), 0);
const fits = (c, post) => post.startsWith('x:') || c.role === post || c.also.includes(post);
const can = () => D.crew.filter(c => c.answers[rot().no] === 'gali'), pickOf = id => rot().picks.find(p => p.id === id);
const reserve = () => can().filter(c => !pickOf(c.id));
const elsewhere = id => D.rotations.find(r => r !== rot() && r.picks?.some(p => p.id === id && on(p)))?.no;
const lack = () => posts().filter(p => count(p.id) < p.n).map(p => `${postName(p.id)} ${p.n - count(p.id)}`);
function low() {
  const of = g => posts().filter(p => g === 'total' || p.grp === g).reduce((a, p) => a + count(p.id), 0);
  return Object.entries(D.least || {}).filter(([g, n]) => of(g) < n).map(([g, n]) => T('mis.comp.lowOne', { name: g === 'total' ? T('mis.comp.all') : T('mis.groups')[g].toLowerCase(), n: of(g), min: n }));
}
/* kas neleidžia pateikti; pratybose netvarkingi dokumentai netrukdo */
const trouble = p => !p.active ? T('sud.inactive') : p.answer !== 'gali' ? T('sud.cannot') : !p.ok && D.kind === 'misija' ? T('sud.noDocs') : '';
const blocks = () => rot().picks.filter(on).filter(trouble).map(p => `${p.name} (${trouble(p)})`).concat(posts().filter(p => count(p.id) > p.n).map(p => `${postName(p.id)} (${T('sud.over')})`));

/* ---------- langas ---------- */
function shell(body) {
  const link = (href, name, cur) => `<a href="${esc(href)}"${cur ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === 'mis')).join('')}</nav></div></div>
    <h1>${s('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const dates = r => r.from || r.to ? `${r.from || '…'} – ${r.to || '…'}` : T('sud.noDates');
const ways = list => list.map(c => T('mis.poll.short')[c]).join(', ');
function draw() {
  const focus = document.activeElement?.dataset?.key, r = rot(), draft = r.status === 'draft' && !r.gone, all = need();
  const step = r.status === 'approved' ? 3 : r.status === 'sent' ? 2 : have() && have() >= all ? 1 : 0;
  const num = (name, n, bad) => `<div class="rot${bad ? ' lack' : ''}"><span>${name}</span><strong>${n}</strong></div>`;
  shell(`<a class="back" href="misijos.html#${esc(route().id)}/rotacijos">← ${s('backTo', { name: D.name })}</a>
    ${D.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : ''}
    <nav class="tabs" aria-label="${t('mis.poll.title')}">${D.rotations.map(x => `<a href="#${esc(route().id)}/${x.no}"${x === r ? ' aria-current="page"' : ''}>${s('rot', { n: x.no })}</a>`).join('')}</nav>
    <div class="head"><h2>${s('rot', { n: r.no })}</h2><p class="mut">${esc([D.name, D.country, dates(r)].join(' · '))}</p></div>
    <section class="box"><ol class="st four">${T('sud.steps').map((name, i) => `<li class="${i < step || r.status === 'approved' ? 'was' : i === step ? 'now' : ''}"${i === step ? ' aria-current="step"' : ''}><span>${i + 1}</span>${esc(name)}</li>`).join('')}</ol></section>
    <div class="rots">${num(s('picked'), s('of', { n: have(), all }), have() < all)}${num(s('confirmed'), s('of', { n: r.confirmed, all: have() }), r.confirmed < have())}${edit() ? num(s('reserve'), reserve().length) : ''}</div>
    ${!edit() ? `<p class="tip" style="margin:0">${s('hidden')}</p>` : ''}${r.gone ? away(r) : ''}${edit() ? approval(r) : ''}
    ${!all ? `<p class="box">${s('noComp')}</p>` : ''}
    ${GROUPS.map(g => [g, posts().filter(p => p.grp === g)]).filter(([, l]) => l.length).map(([g, l]) => `<section class="box"><h3>${esc(T('mis.groups')[g])}</h3>${l.map(p => post(p, draft)).join('')}</section>`).join('')}
    ${edit() ? rest(r) : ''}`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function post(p, draft) {
  const men = (rot().picks || []).filter(x => x.post === p.id && on(x)), free = edit() && draft ? Math.max(0, p.n - men.length) : 0;
  return `<div class="post"><div class="row"><b class="grow">${esc(postName(p.id))}</b><span class="tag ${count(p.id) < p.n ? 'soon' : count(p.id) > p.n ? '' : 'good'}">${s('of', { n: count(p.id), all: p.n })}</span></div>${men.map(x => man(x, draft)).join('')}
    ${free ? `<div class="man free"><span class="grow">${s('free')}${free > 1 ? `: ${free}` : ''}</span><button class="b" data-do="pick" data-post="${esc(p.id)}" data-key="f${esc(p.id)}" aria-label="${s('pick')}: ${esc(postName(p.id))}">${s('pick')}</button></div>` : ''}</div>`;
}
function man(x, draft) {
  const bad = trouble(x), warn = bad || (x.ok ? '' : T('sud.noDocs'));
  return `<div class="man${bad ? ' bad' : x.state === 'confirmed' ? ' ok' : ''}"><span class="grow"><b>${esc(x.name)}</b>${warn ? ` <span class="tag">${esc(warn)}</span>` : ''}${elsewhere(x.id) ? ` <span class="tag soon">${s('suggestBoth', { n: elsewhere(x.id) })}</span>` : ''}</span>
    <select class="f" data-do="answer" data-id="${esc(x.id)}" data-key="a${esc(x.id)}"${gone() && !['picked', 'asked'].includes(x.state) ? ' disabled' : ''} aria-label="${s('answerOf', { name: x.name })}">${Object.entries(T('sud.states')).filter(([k]) => k !== 'picked' || x.state === 'picked').map(([k, name]) => `<option value="${k}"${k === x.state ? ' selected' : ''}>${esc(name)}</option>`).join('')}</select>
    ${draft && on(x) ? `<button class="b" data-do="unpick" data-id="${esc(x.id)}" data-key="u${esc(x.id)}" aria-label="${s('remove')}: ${esc(x.name)}">${s('remove')}</button>` : ''}${gone() && on(x) ? asked(x.id) ? `<span class="tag soon">${s('waitsLead')}</span>` : `<button class="b" data-do="strike" data-id="${esc(x.id)}" data-key="k${esc(x.id)}" aria-label="${s('strike')}: ${esc(x.name)}">${s('strike')}</button>` : ''}</div>`;
}
/* išvykusi rotacija: užrakto būsena, laukiantys prašymai ir atlikti pakeitimai */
function away(r) {
  const list = r.changes || [], ask = list.filter(h => h.state === 'asked'), past = list.filter(h => h.state !== 'asked').reverse();
  const line = h => `<b>${s('kinds.' + h.kind, { name: h.name, post: postName(h.post) })}</b><br>${s('reasonIs', { text: h.reason })}<br><span class="mut">${s('askedBy', { by: h.asked_by, date: L.show(h.asked_at, L.HOME) })}${h.done_by ? ' ' + s(h.state === 'done' ? 'doneBy' : 'refusedBy', { by: h.done_by, date: L.show(h.done_at, L.HOME) }) : ''}</span>`;
  const btn = (yes, name, h, cls = '') => `<button class="b ${cls}" data-do="${yes ? 'allow' : 'refuse'}" data-id="${h.id}" data-key="${yes ? 'y' : 'n'}${h.id}">${name}</button>`;
  return `<section class="box"><h3>${s('goneTitle', { date: L.show(r.gone, L.HOME) })}</h3><p>${s(D.boss ? 'goneBoss' : D.lead ? 'goneText' : 'goneNoLead', { lead: D.lead || '' })}</p>${D.boss && !r.moved ? `<div class="row acts2" style="margin-top:16px"><button class="b" data-do="undepart" data-key="undepart">${s('undepart')}</button></div>` : ''}</section>
    ${ask.length ? `<section class="box"><h3>${s('asksTitle')}: ${ask.length}</h3>${ask.map(h => `<div class="li"><span class="grow">${line(h)}</span>${D.boss ? btn(true, s('allow'), h, 'p') + btn(false, s('refuse'), h) : h.mine ? btn(false, s('withdraw'), h) : ''}</div>`).join('')}</section>` : ''}
    ${past.length ? `<section class="box"><h3>${s('changesTitle')}</h3><p class="mut">${s('changesNote')}</p>${past.map(h => `<div class="li"><span class="grow">${line(h)}</span></div>`).join('')}</section>` : ''}`;
}
function approval(r) {
  const wait = r.picks.filter(p => ['picked', 'asked'].includes(p.state)).length, stop = r.gone ? [] : blocks(), leave = !r.gone && have() ? 1 : 0, btn = (what, name, cls = '') => `<button class="b ${cls}" data-do="${what}" data-key="${what}">${name}</button>`;
  const quit = r.list ? r.picks.filter(p => !on(p) && r.list.some(x => x.id === p.id)).map(p => p.name) : [], gave = quit.length && !r.gone ? `<p class="tip warn">${s('gaveUp', { list: quit.join(', ') })}</p>` : '', go = leave ? btn('depart', s('depart')) : '', back = r.gone ? '' : btn('reopen', s('reopen'));
  if (r.status === 'draft') return !need() || (r.gone && !have()) ? '' : `<section class="box"><div class="row acts2">${have() < need() && !r.gone ? btn('suggest', s('suggest'), have() ? '' : 'p') : ''}${D.demo && wait && !r.gone ? btn('notice', s('notice'), have() >= need() ? 'p' : '') : ''}${have() ? btn('submit', s('submit'), have() >= need() && !wait && !stop.length ? 'p' : '') : ''}${go}</div>
    ${r.notice ? `<p class="mut" style="margin-top:12px">${s('noticeLast', { date: L.show(r.notice.at, L.HOME), by: r.notice.by, n: r.notice.people, rest: r.notice.rest })} ${t('mis.poll.sendDemo')}</p>` : ''}
    ${stop.length ? `<p class="tip warn">${s('fix', { list: stop.join('; ') })}</p>` : ''}</section>`;
  if (r.status === 'sent') return `<section class="box"><h3>${esc(T('sud.steps')[2])}</h3><p>${s('sentText', { by: r.sent_by, date: L.show(r.sent_at, L.HOME) })}</p>${gave}<div class="row acts2" style="margin-top:16px">${btn('print', s('print'))}${btn('approve', s('approve'), 'p')}${go}${back}</div></section>`;
  return `<section class="box"><h3>${esc(T('sud.steps')[3])}</h3><p>${s('approvedText', { by: r.approved_by, on: r.approved_on, doc: r.approved_no || T('sud.noNumber'), rec: r.recorded_by })}</p>${r.file ? '' : `<p class="mut">${s('noFile')}</p>`}${gave}
    <div class="row acts2" style="margin-top:16px">${r.file ? btn('file', s('openFile'), 'p') : btn('approve', s('addFile'), 'p')}${btn('print', s('print'))}${go}${back}</div></section>`;
}
function rest(r) {
  const no = r.picks.filter(p => !on(p)), res = reserve();
  return `${no.length ? `<section class="box"><h3>${s('declinedTitle')}</h3>${r.status === 'draft' ? `<p class="mut">${s('declinedNote')}</p>` : ''}${no.map(x => man(x, false)).join('')}</section>` : ''}
    <section class="box"><h3>${s('reserve')}: ${res.length}</h3>${res.length ? `<div class="res">${res.map(c => `<div><b>${esc(c.name)}</b><span class="mut">${esc([c.role, ...c.also].map(postName).join(', '))}</span>${c.ok ? '' : `<span class="tag">${s('noDocs')}</span>`}${!r.gone ? '' : asked(c.id) ? `<span class="tag soon">${s('waitsLead')}</span>` : `<button class="b" data-do="join" data-id="${esc(c.id)}" data-key="j${esc(c.id)}" aria-label="${s('join')}: ${esc(c.name)}">${s('join')}</button>`}</div>`).join('')}</div>` : ''}<p class="mut" style="margin:12px 0 0">${s('pickNote')}</p></section>`;
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button>${button ? `<button class="b ${cls}" id="dsend">${esc(button)}</button>` : ''}</div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:checked,input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); if (!send) return; send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
/* kiekvienas veiksmas siunčia versiją, kurią žmogus matė */
const act = async (what, ...args) => { await api.roster[what](route().id, rot().no, rot().version, ...args); await load(); };
const done = async (text, what, ...args) => { await act(what, ...args); toast(text); };
const direct = p => p.catch(e => { console.warn(e); toast(errT(e)); return load(); }).catch(e => console.warn(e));
/* vadovo keitimas perklausiamas */
const leader = (x, go) => x.post !== 'vadovas' || !on(x) ? direct(go()) : form(T('sud.leaderSure'), `<p>${s('leaderText', { name: x.name })}</p>`, T('sud.leaderYes'), go, 'c');

function choose(id) {
  const order = c => (c.role === id ? 0 : 4) + (pickOf(c.id) ? 2 : 0) + (c.ok ? 0 : 1), list = can().filter(c => fits(c, id) && !(pickOf(c.id)?.post === id && on(pickOf(c.id)))).sort((a, b) => order(a) - order(b));
  const note = c => { const p = pickOf(c.id), no = elsewhere(c.id); return [id.startsWith('x:') ? postName(c.role) : T(c.role === id ? 'sud.main' : 'sud.also'), p && (on(p) ? T('sud.takenAs', { post: postName(p.post) }) : T('sud.declinedBefore')), no && T('sud.suggestBoth', { n: no })].filter(Boolean).join(' · '); };
  form(postName(id), `<p class="mut">${s('pickNote')}</p>${list.length ? `<fieldset class="pick">${list.map((c, i) => `<label><input type="radio" name="crew" value="${esc(c.id)}"${i ? '' : ' checked'}><span class="grow">${esc(c.name)}<span class="mut">${esc(note(c))}</span></span>${c.ok ? '' : `<span class="tag">${s('noDocs')}</span>`}</label>`).join('')}</fieldset>${D.kind === 'misija' && list.some(c => !c.ok) ? `<p class="mut">${s('noDocsNote')}</p>` : ''}` : `<p>${s('nobody')}</p>`}`,
    list.length ? T('sud.pick') : '', data => {
      const x = pickOf(data.get('crew')), go = () => done(T('saved'), 'pick', [{ crew: data.get('crew'), post: id }]);
      return x?.post === 'vadovas' && on(x) ? (leader(x, go), true) : go();
    });
}
/* laisvoms vietoms pirmiausia siūlomi einantys tas pareigas kaip pagrindines, tada galintys jas eiti; pirmenybė tiems, kurie neparinkti į kitą rotaciją */
function proposal() {
  const pool = reserve().filter(c => c.ok).sort((a, b) => !!elsewhere(a.id) - !!elsewhere(b.id) || a.also.length - b.also.length), out = [], left = new Map(posts().filter(p => !p.id.startsWith('x:')).map(p => [p.id, p.n - count(p.id)]));
  for (const main of [true, false]) for (const [id, n] of left) for (let i = n; i > 0; i--) {
    const at = pool.findIndex(c => main ? c.role === id : c.also.includes(id)); if (at < 0) break;
    out.push({ c: pool.splice(at, 1)[0], post: id }); left.set(id, left.get(id) - 1);
  }
  const order = posts().map(p => p.id); out.sort((a, b) => order.indexOf(a.post) - order.indexOf(b.post));
  return { out, lack: [...left].filter(([, n]) => n > 0).map(([id, n]) => `${postName(id)} ${n}`) };
}
function suggest() {
  const { out, lack: no } = proposal(); if (!out.length) return toast(T('sud.suggestNone'));
  form(T('sud.suggestTitle'), `<p>${s('suggestText')}</p><fieldset class="pick">${out.map(({ c, post }, i) => `<label><input type="checkbox" name="i" value="${i}" checked><span class="grow">${esc(c.name)}<span class="mut">${esc([postName(post), elsewhere(c.id) && T('sud.suggestBoth', { n: elsewhere(c.id) })].filter(Boolean).join(' · '))}</span></span></label>`).join('')}</fieldset>${no.length ? `<p class="tip warn" style="margin:0">${s('suggestLack', { list: no.join(', ') })}</p>` : ''}`, T('sud.suggestYes'), data => {
    const list = data.getAll('i').map(i => ({ crew: out[i].c.id, post: out[i].post })); return list.length ? done(T('saved'), 'pick', list) : T('errors.nobody');
  });
}
function notice() {
  const r = rot(), n = r.picks.filter(p => ['picked', 'asked'].includes(p.state)).length, spare = reserve().length, v = { drill: D.kind === 'pratybos' ? T('mis.drill') + '. ' : '', name: D.name, country: D.country, rot: T('sud.rot', { n: r.no }) + (r.from || r.to ? ` (${dates(r)})` : '') };
  form(T('sud.notice'), `<p class="tip warn" style="margin:0">${t('mis.poll.sendDemo')}</p><p>${s('noticeNote', { n })}</p><fieldset class="pick"><legend>${t('mis.poll.ways')}</legend>${Object.entries(T('mis.poll.channels')).map(([k, name]) => `<label><input type="checkbox" name="ch" value="${k}" ${k === 'whatsapp' ? '' : 'checked'}>${esc(name)}</label>`).join('')}</fieldset>
    <label>${s('message')}<textarea class="f" name="message" maxlength="600">${esc(T('sud.text', v))}</textarea></label>
    ${spare ? `<label class="tick"><input type="checkbox" name="spare"${lack().length ? '' : ' checked'}><span>${s('restTick', { n: spare })}</span></label><label>${s('rest')}<textarea class="f" name="rest" maxlength="600">${esc(T('sud.restText', v))}</textarea></label>` : ''}`, T('sud.noticeGo'), data => {
    const channels = data.getAll('ch'), message = data.get('message').trim(); if (!channels.length || !message) return T('mis.poll.pickWay');
    return done(T('sud.noticeDone'), 'demoNotice', { channels, message, rest: data.get('spare') ? data.get('rest').trim() : '' });
  });
}
function submit() {
  const r = rot(), stop = blocks(), wait = r.picks.filter(p => ['picked', 'asked'].includes(p.state)).length, docs = r.picks.filter(p => on(p) && !p.ok).map(p => p.name), warn = (key, list) => list.length ? `<p class="tip warn" style="margin:0">${s(key, { list: list.join('; '), n: list.length })}</p>` : '';
  if (stop.length) return form(T('sud.submit'), warn('fix', stop), '');
  form(T('sud.submit'), `<p>${s('submitText')}</p><p><b>${t('mis.comp.total', { n: have() })}</b></p>${warn('warnLack', lack())}${warn('warnLow', low())}${warn('warnWait', Array(wait).fill(0))}${warn('warnDrill', docs)}`, T('sud.submitYes'), () => done(T('sud.sentDone'), 'submit'));
}
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
function approve() {
  const r = rot(), again = r.status === 'approved';
  form(T(again ? 'sud.addFile' : 'sud.approve'), `<p>${s('approveText')}</p><label>${s('by')}<input class="f" name="by" maxlength="200" autocomplete="off" value="${esc(r.approved_by || T('sud.byDefault'))}"></label><label>${s('doc')}<input class="f" name="doc" maxlength="100" autocomplete="off" value="${esc(r.approved_no)}"></label><label>${s('on')}<input class="f" type="date" name="on" value="${esc(r.approved_on)}"></label>
    <label>${s('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="application/pdf,image/jpeg,image/png">${again ? '' : `<span class="mut">${s('fileLater')}</span>`}</label>`, T('save'), async data => {
    const f = data.get('file'), has = f?.size > 0; if (!data.get('by').trim() || !data.get('on')) return T('errors.need_approval'); if (again && !has) return T('errors.need_file'); if (has && f.size > 5242880) return T('errors.big_file');
    await done(T('sud.approveDone'), 'approve', { by: data.get('by'), doc: data.get('doc'), on: data.get('on'), name: has ? f.name : '', data: has ? await read(f) : '' });
  });
}
const reopen = () => form(T('sud.reopenSure'), `<p>${s(rot().status === 'approved' ? 'reopenApproved' : 'reopenSent')}</p>`, T('sud.reopenYes'), () => done(T('saved'), 'reopen'), 'c');
/* išvykusios rotacijos žmonės */
const reason = () => `<label>${s('reason')}<textarea class="f" name="reason" maxlength="500"></textarea></label><p class="mut">${s(D.boss ? 'changeNow' : 'changeAsk', { lead: D.lead || T('mis.noLead') })}</p>`;
async function change(kind, crew, post, why) {
  if (!why.trim()) return T('errors.need_reason');
  const was = await api.roster.change(route().id, rot().no, rot().version, { kind, crew, post, reason: why }); await load(); toast(T(was === 'done' ? 'saved' : 'sud.askedDone'));
}
function join(b) {
  const c = D.crew.find(x => x.id === b.dataset.id), fit = posts().filter(p => p.n && fits(c, p.id));
  form(T('sud.joinTitle', { name: c.name }), fit.length ? `<fieldset class="pick"><legend>${s('asPost')}</legend>${fit.map((p, i) => `<label><input type="radio" name="post" value="${esc(p.id)}"${i ? '' : ' checked'}><span class="grow">${esc(postName(p.id))}</span><span class="mut">${s('of', { n: count(p.id), all: p.n })}</span></label>`).join('')}</fieldset>${reason()}` : `<p>${s('noPost')}</p>`, fit.length ? T(D.boss ? 'sud.joinYes' : 'sud.askYes') : '', data => change('add', c.id, data.get('post'), data.get('reason')));
}
function strike(b) { const x = pickOf(b.dataset.id); form(T('sud.strikeTitle', { name: x.name }), reason(), T(D.boss ? 'sud.strikeYes' : 'sud.askYes'), data => change('remove', x.id, '', data.get('reason')), D.boss ? 'c' : 'p'); }
const depart = () => { const r = rot(), bad = r.status !== 'approved'; form(T('sud.departSure'), `<p>${s('departText', { n: r.no })}</p>${bad ? `<p class="tip warn" style="margin:0">${s('departEarly')}</p>` : ''}${D.lead ? '' : `<p class="tip warn" style="margin:0">${t('mis.rots.noLead')}</p>`}`, T('sud.departYes'), () => done(T('saved'), 'depart'), 'c'); };
const undepart = () => form(T('sud.undepart'), `<p>${s('undepartText')}</p>`, T('sud.undepartYes'), () => done(T('saved'), 'undepart'), 'c');
async function openFile(b) {
  const tab = window.open('', '_blank'); b.disabled = true;
  try {
    const f = await api.roster.file(route().id, rot().no), url = URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data), x => x.charCodeAt(0))], { type: f.type }));
    if (tab) tab.location = url; else location.assign(url); setTimeout(() => URL.revokeObjectURL(url), 60000);
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}
/* spausdinamas pateiktas nuorašas, ne dabartinis sąrašas */
function print() {
  const r = rot(), P = (key, v) => s('paper.' + key, v), later = (r.changes || []).filter(h => h.state === 'done');
  $('sheet').innerHTML = `<div class="appr"><b>${P('approve')}</b><br>${P('who')}<div class="line"></div><small>${P('sign')}</small></div><h1>${P('title')}</h1><p>${D.kind === 'pratybos' ? `<b>${P('drill')}.</b> ` : ''}${esc([D.name, D.country, D.place].filter(Boolean).join(', '))}<br>${esc(D.team)}, ${s('rot', { n: r.no })}. ${P('dates')}: ${esc(dates(r))}</p>
    <table><thead><tr><th>${P('no')}</th><th>${P('name')}</th><th>${P('post')}</th></tr></thead><tbody>${r.list.map((x, i) => `<tr><td>${i + 1}</td><td>${esc(x.name)}</td><td>${esc(postName(x.post))}</td></tr>`).join('')}</tbody></table><p>${P('total', { n: r.list.length })}</p><p>${P('prepared', { by: r.sent_by, date: L.show(r.sent_at, L.HOME) })}</p>${later.length ? `<h2>${P('later')}</h2><table><thead><tr><th>${P('when')}</th><th>${P('what')}</th><th>${P('why')}</th><th>${P('lead')}</th></tr></thead><tbody>${later.map(h => `<tr><td>${esc(L.show(h.done_at, L.HOME))}</td><td>${s('kinds.' + h.kind, { name: h.name, post: postName(h.post) })}</td><td>${esc(h.reason)}</td><td>${esc(h.done_by)}</td></tr>`).join('')}</tbody></table>` : ''}`;
  window.print();
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), suggest, notice, submit, approve, reopen, print, file: openFile, join, strike, depart, undepart, allow: b => direct(done(T('sud.allowDone'), 'decide', +b.dataset.id, true)), refuse: b => direct(done(T('saved'), 'decide', +b.dataset.id, false)), pick: b => choose(b.dataset.post),
  unpick: b => { const x = pickOf(b.dataset.id); leader(x, () => done(T('saved'), 'unpick', x.id)); },
  menu: b => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => { const { do: what, id } = e.target.dataset; if (what === 'answer') direct(done(T('saved'), 'answer', id, e.target.value)); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; if (D) { draw(); scrollTo(0, 0); } load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
