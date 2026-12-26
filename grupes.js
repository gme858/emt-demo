/* Mokymų grupės: vienas sąrašas, kurį rodo Atranka (atranka.js) ir Mokymai (mokymai.js); mine – kandidato puslapiui (kandidatas.js).
   Teises ir taisykles tikrina duomenų bazė. Adresai abiejuose languose vienodi: #grupes ir #g/<grupė>. */
window.GRUPES = (() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const G = (key, v) => T('grp.' + key, v), g = (key, v) => esc(G(key, v)), errT = e => T('errors.' + e?.code) || T('errors.other');
const cap = s => s.replace(/^./, c => c.toUpperCase()), roleName = r => r ? T('mis.roles')[r] || r : T('atr')?.noRole || '';
/* S – būsena iš duomenų bazės (null – dar neįjungta), C – lango veiksmai: { team, saved(tekstas), quiet(), toast(tekstas), cards } */
let S = null, C = null;
async function load(ctx) { C = ctx; S = await api.group.state(ctx.team); return S; }

const past = x => Date.parse(x.ends ?? x.ends_at) <= Date.now(), begun = x => Date.parse(x.starts ?? x.starts_at) <= Date.now(), edit = () => S.level >= 2;
/* „Antradienis, sausio 5 d., 09:00–17:00“ arba „Antradienis, sausio 5 d., 09:00 – ketvirtadienis, sausio 7 d., 17:00“ */
function when(from, to) {
  const a = new Date(from), b = new Date(to), day = d => L.day(d, L.HOME), at = d => L.time(d, L.HOME);
  return cap(day(a) === day(b) ? `${day(a)}, ${at(a)}–${at(b)}` : `${day(a)}, ${at(a)} – ${day(b)}, ${at(b)}`);
}
const link = s => /^https:\/\/\S+$/.test(s) ? `<a class="lnk" href="${esc(s)}" target="_blank" rel="noopener noreferrer">${esc(s)}</a>` : esc(s);
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`, btn = (act, name, cls = '', id = '') => `<button class="b ${cls}" data-grp="${act}"${id ? ` data-id="${esc(id)}"` : ''} data-key="grp${act}${esc(id)}">${esc(name)}</button>`;
const phase = x => x.state !== 'open' ? x.state : past(x) ? 'mark' : begun(x) ? 'now' : 'soon';
const stTag = x => tag(G('states')[phase(x)], { mark: 'soon', now: 'soon', done: 'good', cancelled: 'none', soon: 'none' }[phase(x)]);
const passed = x => x.people.filter(p => p.result === 'passed'), stageAt = id => S.stages.findIndex(s => s.id === id), waiting = () => (S.free || []).filter(c => c.waits);
const amount = x => x.state === 'done' ? G('passedOf', { n: passed(x).length, all: x.people.length }) : G(x.places ? 'countOf' : 'count', { n: x.people.length, all: x.places });
const row = x => `<a class="li gp-row" href="#g/${esc(x.id)}" data-key="g${esc(x.id)}"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc(when(x.starts_at, x.ends_at))}</span><span class="mut">${esc([x.place, amount(x)].filter(Boolean).join(' · '))}</span></span>${stTag(x)}</a>`;
const waitBox = () => { const w = waiting(); return w.length && edit() ? `<div class="gp-wait"><div class="grow"><p><b>${g('waitN', { n: w.length })}</b></p><p class="mut">${esc(w.slice(0, 6).map(c => c.name).join(', '))}${w.length > 6 ? '…' : ''}</p></div>${btn('make', G('make'), 'p')}</div>` : ''; };

/* valandos nuo pradžios iki pabaigos, suapvalintos iki pusvalandžio */
const span = x => Math.round((Date.parse(x.ends_at) - Date.parse(x.starts_at)) / 18e5) / 2, num = n => String(n).replace('.', ',');

/* trumpai Atrankos sąraše: laukiantys ir nebaigtos grupės; kai rodyti nėra ko, skyriaus nėra */
function brief() {
  if (!S) return '';
  const on = S.list.filter(x => x.state === 'open'), wait = waitBox();
  return !wait && !S.list.length ? '' : `<section class="box"><div class="row"><h3 class="grow">${g('title')}</h3>${S.list.length ? `<a class="b go" href="#grupes">${g('all')}</a>` : ''}</div>${wait}${on.map(row).join('')}</section>`;
}
function listPage() {
  if (!S) return '';
  const part = st => { const l = S.list.filter(x => x.state === st); return l.length ? `<section class="box"><h3>${g(st)}</h3>${l.map(row).join('')}</section>` : ''; }, w = waitBox();
  return `<div class="row head"><div class="grow"><h2>${g('title')}</h2><p class="mut">${g('about')}</p></div>${edit() && !w && S.stages.some(s => s.group) ? btn('make', G('make'), 'p') : ''}</div>
    ${S.stages.some(s => s.group) ? '' : `<p class="tip warn" style="margin:0">${g('noStage')}</p>`}${w ? `<section class="box">${w}</section>` : ''}${S.list.length ? ['open', 'done', 'cancelled'].map(part).join('') : `<p class="box">${g(edit() ? 'none' : 'noneSee')}</p>`}`;
}
const one = id => S?.list.find(x => x.id === id);
const movable = x => S.atr && x.state === 'done' && S.stages[stageAt(x.stage) + 1] ? passed(x).filter(p => p.status === 'active' && p.stage === x.stage) : [];
function person(p, x) {
  const name = C.cards && S.atr ? `<a href="#${esc(p.id)}">${esc(p.name)}</a>` : esc(p.name), res = p.result && tag(G('results')[p.result].toLowerCase(), { passed: 'good', failed: '', absent: 'none' }[p.result]);
  const tags = [p.status === 'ended' && tag(G('ended'), 'none'), res, x.state === 'open' && !p.result && (p.account ? tag(G(p.going === null ? 'noAnswer' : p.going ? 'going' : 'notGoing'), p.going === null ? 'soon' : p.going ? 'good' : '') : tag(G('noAccount'), 'none')), x.state === 'open' && p.studied !== null && p.account && tag(G((x.meet ? 'parts' : 'studied') + (p.studied ? 'Yes' : 'No')), p.studied ? 'good' : 'soon')].filter(Boolean);
  const now = x.state === 'done' && p.status === 'member' ? G('member') : x.state === 'done' && p.stage !== x.stage && S.stages[stageAt(p.stage)]?.name;
  return `<div class="li gp-p"><span class="grow"><b>${name}</b><span class="mut">${esc([roleName(p.role), now].filter(Boolean).join(' · '))}</span></span><span class="gp-tags">${tags.join('')}</span>${p.note ? `<p class="cm2">${esc(p.note)}</p>` : ''}</div>`;
}
function onePage(id) {
  const x = one(id), back = `<a class="back" href="#grupes">← ${g('back')}</a>`; if (!x) return `${back}<p class="box">${g('gone')}</p>`;
  const on = edit() && x.state === 'open', move = movable(x), next = S.stages[stageAt(x.stage) + 1], marked = x.people.filter(p => p.result).length;
  const dl = [['when', `<b>${esc(when(x.starts_at, x.ends_at))}</b>`], ['place', x.place ? link(x.place) : `<span class="mut">${g('noPlace')}</span>`], x.teachers && ['teachers', esc(x.teachers)], x.course && [x.meet ? 'courseMeet' : 'course', esc(x.course)], x.state === 'done' && x.meet && (x.hours ?? x.course_hours) && ['lasted', g('hoursN', { n: num(x.hours ?? x.course_hours) })], x.info && ['info', `<span class="gp-pre">${esc(x.info)}</span>`]].filter(Boolean);
  return `${back}<div class="row head"><div class="grow"><h2>${esc(x.name)}</h2><p class="mut">${esc([S.stages[stageAt(x.stage)]?.name, amount(x)].filter(Boolean).join(' · '))}</p></div>${stTag(x)}${on ? btn('edit', G('edit'), '', x.id) : ''}</div>
    ${move.length ? `<section class="box"><div class="gp-wait"><div class="grow"><p><b>${g('nextText', { n: move.length })}</b></p>${passed(x).length < x.people.length ? `<p class="mut">${g('again')}</p>` : ''}</div>${btn('next', G('next', { name: next.name }), 'p', x.id)}</div></section>` : ''}
    <section class="box"><h3>${g('facts')}</h3><dl>${dl.map(([k, v]) => `<dt>${g(k)}</dt><dd>${v}</dd>`).join('')}</dl>${on && x.meet && span(x) < x.course_hours ? `<p class="tip warn" style="margin:14px 0 0">${g('short', { n: num(span(x)), all: num(x.course_hours) })}</p>` : ''}${x.state === 'open' && !past(x) ? `<div class="row" style="margin-top:14px">${btn('ics', G('ics'), '', x.id)}</div>` : ''}</section>
    <section class="box"><h3>${g('people')}</h3>${x.people.map(p => person(p, x)).join('') || `<p class="mut">${g('peopleNone')}</p>`}
      ${edit() && x.people.length && x.state !== 'cancelled' ? `<div class="gp-wait" style="margin-top:16px">${x.state === 'open' && !begun(x) ? `<p class="mut">${g('early')}</p>` : `${btn('mark', G(x.state === 'done' ? 'markChange' : 'mark'), x.state === 'done' ? '' : 'p', x.id)}${x.state === 'open' && marked ? `<p class="mut">${g('partly', { n: marked, all: x.people.length })}</p>` : ''}`}</div>` : ''}</section>
    ${on ? `<div>${btn('cancel', G('cancel'), 'bad', x.id)}</div>` : ''}`;
}

/* ---------- dialogai ---------- */
/* neišsaugotus rezultatus uždarant pirmą kartą tik įspėjama */
let dirty = false;
function shut() { if (dirty) { dirty = false; $('derr').textContent = G('unsaved'); $('derr').hidden = false; $('derr').scrollIntoView({ block: 'center' }); } else $('dlg').close(); }
addEventListener('cancel', e => { if (e.target === $('dlg') && dirty) { e.preventDefault(); shut(); } }, true);
/* buttons: [tekstas, klasė, veiksmas]; veiksmas grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, buttons, wide) {
  const dlg = $('dlg'); dirty = false; dlg.className = wide ? 'wide' : '';
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" class="gp-form" novalidate>${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-grp="shut">${esc(T('cancel'))}</button>${buttons.map(([name, cls], i) => `<button class="b ${cls}" value="${i}">${esc(name)}</button>`).join('')}</div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input:not([type=checkbox],[type=radio]),button')?.focus({ preventScroll: true });
  $('dform').onsubmit = async e => {
    e.preventDefault(); const all = [...e.target.querySelectorAll('.ft button')], err = $('derr'), go = buttons[+(e.submitter?.value || buttons.length - 1)][2]; for (const b of all) b.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dirty = false; dlg.close(); C.toast(r); C.quiet(); return; } }
    for (const b of all) b.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else { dirty = false; dlg.close(); }
  };
}
function edits(x, first) {
  const at = v => v ? L.toField(v, L.HOME) : '', stages = S.stages.filter(s => s.group || s.id === x?.stage), on = new Set(x ? x.people.map(p => p.id) : waiting().filter(c => !first || c.id === first).map(c => c.id));
  /* siūlomas pavadinimas seka pradžios mėnesį, kol žmogus jo nepakeičia pats */
  const nameFor = d => G('nameHint', { month: d.toLocaleDateString('lt', { timeZone: 'UTC', year: 'numeric', month: 'long' }) });
  let hint = x ? null : nameFor(new Date());
  /* pirmi laukiantys ir jau įtraukti, kiti suskleisti; esantys kitoje grupėje nepasirenkami */
  const mine = c => c.group?.id === x?.id && !!x, main = S.free.filter(c => on.has(c.id) || c.waits), rest = S.free.filter(c => !main.includes(c)), busy = c => c.group?.state === 'open' && !mine(c);
  const pick = c => `<label class="tick"><input type="checkbox" name="people" value="${esc(c.id)}"${on.has(c.id) ? ' checked' : ''}${busy(c) ? ' disabled' : ''}><span>${esc(c.name)}<span class="mut">${esc([roleName(c.role), busy(c) ? G('busy', { name: c.group.name }) : c.group?.result === 'passed' ? G('passed') : !c.waits && !mine(c) && S.stages[stageAt(c.stage)]?.name].filter(Boolean).join(' · '))}</span></span></label>`;
  const f = (name, v, o = '') => `<label>${g(name)}<input class="f" name="${name}" autocomplete="off" value="${esc(v)}" ${o}></label>`;
  form(x ? G('edit') : G('make'), `${f('name', x?.name ?? hint, 'maxlength="120"')}
    ${stages.length > 1 ? `<label>${g('stage')}<select class="f" name="stage">${stages.map(s => `<option value="${esc(s.id)}"${s.id === x?.stage ? ' selected' : ''}>${esc(s.name)}</option>`).join('')}</select></label>` : `<input type="hidden" name="stage" value="${esc(stages[0].id)}">`}
    <div class="two">${f('starts', at(x?.starts_at), 'type="datetime-local"')}${f('ends', at(x?.ends_at), 'type="datetime-local"')}</div>${f('place', x?.place, 'maxlength="500"')}
    <div class="two">${f('teachers', x?.teachers, 'maxlength="300"')}<label>${g('places')}<input class="f" name="places" type="number" min="1" max="500" inputmode="numeric" value="${esc(x?.places)}"><span class="mut">${g('placesHelp')}</span></label></div>
    <label>${g('info')}<textarea class="f" name="info" maxlength="2000">${esc(x?.info)}</textarea><span class="mut">${g('infoHelp')}</span></label>
    ${S.courses.length || x?.course ? `<label>${g('coursePick')}<select class="f" name="course"><option value="">${g('noCourse')}</option>${[...S.courses, ...x?.training_id && !S.courses.some(c => c.id === x.training_id) ? [{ id: x.training_id, title: x.course }] : []].map(c => `<option value="${esc(c.id)}"${c.id === x?.training_id ? ' selected' : ''}>${esc(c.title)}</option>`).join('')}</select><span class="mut">${g('courseHelp')}</span></label>` : ''}
    <fieldset><legend>${g('who')}</legend>${main.map(pick).join('') || `<p class="mut">${g('noWait')}</p>`}${rest.length ? `<details${main.length ? '' : ' open'}><summary>${g('others', { n: rest.length })}</summary>${rest.map(pick).join('')}</details>` : ''}<p class="count2" id="gpn" role="status"></p></fieldset>
    <p class="mut" style="margin:0">${g(x ? 'editNote' : 'newNote')}</p>`, [[x ? T('save') : G('make'), 'p', async d => {
    if (!d.get('name').trim()) return T('errors.need_title'); if (!d.get('starts') || !d.get('ends')) return T('errors.group_time');
    const places = d.get('places').trim(), people = d.getAll('people'); if (places && !/^([1-9]\d?|[1-4]\d\d|500)$/.test(places)) return T('errors.bad_request'); if (places && people.length > +places) return T('errors.group_full');
    const p = { name: d.get('name'), stage: d.get('stage'), starts: L.fromField(d.get('starts'), L.HOME), ends: L.fromField(d.get('ends'), L.HOME), place: d.get('place'), teachers: d.get('teachers'), info: d.get('info'), places: +places || null, course: d.get('course') || '', people };
    if (p.ends <= p.starts) return T('errors.group_order');
    const id = await api.group.save(C.team, x?.id ?? null, x?.version ?? null, p); if (!x) history.pushState(null, '', '#g/' + id); await C.saved(x ? T('saved') : G('made')); if (!x) scrollTo(0, 0);
  }]], true);
  const el = $('dform').elements, count = () => { const n = $('dform').querySelectorAll('[name=people]:checked').length, all = +el.places.value; $('gpn').textContent = G(all ? 'pickedOf' : 'picked', { n, all }); };
  count(); $('dform').addEventListener('input', count);
  /* pradžią pasirinkus pirmą kartą, pabaiga pasiūloma tą pačią dieną po 8 valandų */
  el.starts.addEventListener('change', () => { if (el.starts.value && el.name.value === hint) el.name.value = hint = nameFor(new Date(el.starts.value + 'Z')); if (el.starts.value && !el.ends.value) el.ends.value = new Date(Date.parse(el.starts.value + 'Z') + 8 * 36e5).toISOString().slice(0, 16); });
}
function mark(x) {
  const send = end => async d => {
    const list = x.people.map(p => ({ id: p.id, result: d.get('r_' + p.id) || null, note: d.get('n_' + p.id) }));
    if (end && list.some(p => !p.result)) return T('errors.group_results');
    const hours = x.meet ? d.get('hours').trim().replace(',', '.') : ''; if (hours && !(/^\d{1,3}(\.\d)?$/.test(hours) && +hours > 0)) return T('errors.group_hours');
    await api.group.mark(x.id, x.version, list, end, +hours || null); await C.saved(end ? G('finished') : T('saved'));
  }, done = x.state === 'done';
  form(G('markTitle'), `${x.meet ? `<p style="margin:0">${g('markMeet', { name: x.course })}</p><label>${g('hours')}<input class="f gp-num" name="hours" inputmode="decimal" maxlength="5" autocomplete="off" value="${esc(num(x.hours ?? x.course_hours ?? span(x)))}"><span class="mut">${g('hoursHelp', { n: num(span(x)) })}${x.course_hours ? ' ' + g('hoursCourse', { n: num(x.course_hours) }) : ''}</span></label>` : ''}<p class="mut" style="margin:0">${g('noteHelp')}</p><div><button type="button" class="b" data-grp="all">${g('allPassed')}</button></div>${x.people.map(p => `<fieldset class="gm"><legend>${esc(p.name)}</legend><div class="gp-segs">${Object.entries(G('results')).map(([v, name]) => `<label><input type="radio" name="r_${esc(p.id)}" value="${v}"${p.result === v ? ' checked' : ''}><span>${esc(name)}</span></label>`).join('')}</div><label>${g('note')}<input class="f" name="n_${esc(p.id)}" maxlength="1000" autocomplete="off" value="${esc(p.note)}"></label></fieldset>`).join('')}`,
    done ? [[T('save'), 'p', send(true)]] : [[G('later'), '', send(false)], [G('finish'), 'p', send(true)]], true);
  $('dform').addEventListener('input', () => { dirty = true; });
}
function next(x) {
  const to = S.stages[stageAt(x.stage) + 1].name;
  form(G('nextTitle', { name: to }), `<fieldset><legend>${g('who')}</legend>${movable(x).map(p => `<label class="tick"><input type="checkbox" name="who" value="${esc(p.id)}" checked><span>${esc(p.name)}${p.lack?.length ? `<span class="mut">${g('nextLack', { list: p.lack.join(', ') })}</span>` : ''}</span></label>`).join('')}</fieldset>`, [[G('nextYes'), 'p', async d => {
    if (!d.getAll('who').length) return G('nextNone'); const n = await api.group.next(x.id, x.version, d.getAll('who')); await C.saved(G('moved', { n }));
  }]]);
}
const calendar = (x, title) => window.POKALBIS.ics({ file: 'mokymai', uid: x.id, version: x.version, at: x.starts ?? x.starts_at, minutes: (Date.parse(x.ends ?? x.ends_at) - Date.parse(x.starts ?? x.starts_at)) / 6e4, place: x.place }, title);
const DO = {
  shut, make: b => edits(null, b.dataset.id), edit: b => edits(one(b.dataset.id)), mark: b => mark(one(b.dataset.id)), next: b => next(one(b.dataset.id)), ics: b => { const x = one(b.dataset.id); calendar(x, x.name); },
  all: () => { for (const r of $('dform').querySelectorAll('[value=passed]')) r.checked = true; dirty = true; },
  cancel: b => { const x = one(b.dataset.id); form(G('cancelSure', { name: x.name }), `<p style="margin:0">${g('cancelText')}</p>`, [[G('cancelYes'), 'c', async () => { await api.group.cancel(x.id, x.version); await C.saved(T('saved')); }]]); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-grp]'); if (b) DO[b.dataset.grp]?.(b); });

/* ---------- Atrankos sąraše ir kandidato kortelėje; c – kandidatas iš selection_list ---------- */
const short = c => !c.group || c.group.state !== 'open' ? c.group_waits ? tag(G('tagWait'), 'soon') : '' : past(c.group) ? tag(G('tagMark'), 'soon') : tag(G('tagIn', { at: L.show(c.group.starts, L.HOME) }), 'none');
const lack = c => c.group?.state === 'open' ? G('lackOpen', { name: c.group.name }) : c.group_waits ? G('lackWait') : '';
const card = c => !c.group && !c.group_waits ? '' : `<section class="box" id="grp"><h3>${g('card')}</h3>${c.group ? `<div class="gp-wait"><div class="grow"><p><b>${esc(c.group.name)}</b></p><p class="mut">${esc(when(c.group.starts, c.group.ends))}</p></div>${c.group.result ? tag(G('results')[c.group.result].toLowerCase(), { passed: 'good', failed: '', absent: 'none' }[c.group.result]) : ''}<a class="b go" href="#g/${esc(c.group.id)}">${g('openGroup')}</a></div>` : ''}${c.group_waits ? `<div class="gp-wait"${c.group ? ' style="margin-top:14px"' : ''}><p class="grow">${g('cardWait')}</p>${S && edit() ? btn('make', G('make'), 'p', c.id) : ''}</div>` : ''}</section>`;

/* ---------- kandidato puslapyje ---------- */
function mine(x) {
  const box = body => `<section class="box" id="grp"><h3>${g('me.title')}</h3>${body}</section>`, b = (act, name, cls = '') => `<button class="b ${cls}" data-do="${act}">${g('me.' + name)}</button>`;
  if (x.state === 'cancelled') return box(`<p>${g('me.cancelled', { name: x.name })}</p>`); if (x.result) return box(`<p><b>${esc(x.name)}</b></p><p>${g('me.' + x.result)}</p>`);
  const c = x.course, dl = [['when', `<b>${esc(when(x.starts, x.ends))}</b>`], ['place', x.place ? link(x.place) : g('noPlace')], x.teachers && ['teachers', esc(x.teachers)], x.info && ['info', `<span class="gp-pre">${esc(x.info)}</span>`]].filter(Boolean);
  return box(`<p><b>${esc(x.name)}</b></p><dl>${dl.map(([k, v]) => `<dt>${g(k)}</dt><dd>${v}</dd>`).join('')}</dl>
    ${c && c.done !== null ? `<div class="gp-wait" style="margin-top:14px"><p class="grow">${g(c.meet ? c.done ? 'me.partsDone' : 'me.parts' : c.done ? 'me.courseDone' : 'me.course', { name: c.title })}</p>${c.done ? '' : `<a class="b go" href="mokymai#k/${esc(c.id)}">${g('me.courseOpen')}</a>`}</div>` : ''}
    ${begun(x) ? `<p class="mut">${g('me.over')}</p>` : `<div class="gp-wait" style="margin-top:14px"><p class="grow"><b>${g(x.going === null ? 'me.ask' : x.going ? 'me.saidYes' : 'me.saidNo')}</b></p>${x.going === null ? b('groupYes', 'yes', 'p') + b('groupNo', 'no') : b(x.going ? 'groupNo' : 'groupYes', x.going ? 'no' : 'yes')}</div><div class="row" style="margin-top:14px"><button class="b" data-do="groupIcs">${g('ics')}</button></div>`}`);
}
return { load, brief, listPage, onePage, short, lack, card, mine, calendar, busyStage: id => !!S?.list.some(x => x.state === 'open' && x.stage === id) };
})();
