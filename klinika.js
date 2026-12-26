/* Klinika – viena iš misijos dalių: pacientų registracija, eilė, rūšiavimas, baigtis, dienos ataskaita ir kortelės laukai.
   Adresas: klinika.html#misija, #misija/p/apsilankymas, #misija/ataskaita/diena, #misija/vaistai, #misija/kontrole, #misija/registrai, #misija/laukai, #misija/eilutes, #misija/komanda, #misija/zurnalas.
   Ką kas mato, sprendžia duomenų bazė; šis langas tik parodo, ką ji atidavė. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, dlg = $('dlg');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), K = (key, v) => T('klin.' + key, v), k = (key, v) => t('klin.' + key, v);
/* klinikoje viskas rodoma misijos vietos laiku */
const when = x => LAIKAS.show(x, st.mission.tz);
const lead = () => st.role === 'vadovas', medic = () => ['medikas', 'vadovas'].includes(st.role), works = () => st.role !== 'valdymas', reads = () => ['vadovas', 'valdymas'].includes(st.role);
const newKey = () => crypto.randomUUID(), SECS = ['reg', 'tri', 'doc', 'proc', 'ref'], FILLED = ['reg', 'tri', 'doc', 'ref'];

/* st – klinikos būsena, card – atidaryta kortelė, draft – dar neišsaugoti kortelės laukų nustatymai */
let access = null, team = null, st = null, card = null, hist = null, rep = null, meds = null, follow = null, regs = null, zeros = false, draft = null, sec = 'reg', skew = 0;
const route = () => { const [id, view = '', visit = ''] = location.hash.slice(1).split('/'); return { id, view, visit }; };

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 6000); }

/* ---------- kortelės laukai ---------- */
const FIXED = { name: 'name', age: 'age', sex: 'sexQ', why: 'whyQ', informed: 'informed', allergy: 'allergyQ', allergy_text: 'allergyText', triage: 'colorQ' };
const nameOf = f => f.name || K('fields')[f.id] || f.id;
/* kodas gali būti pastovi kortelės vieta arba nustatomas laukas */
const fixedName = id => K('short')[id] || K(FIXED[id]);
const labelOf = (id, fields) => FIXED[id] ? fixedName(id) : nameOf(fields?.find(f => f.id === id) || { id });
const optOf = (f, v) => K('opts')[f.id]?.[v] || v;
function valueText(f, v) {
  if (v === undefined || v === null || v === '') return '';
  if (f.type === 'yn') return v === 'taip' ? K('yes') : K('no');
  if (f.type === 'gks') { const n = v.split('/'); return `${n.reduce((s, x) => s + +x, 0)} (${v.replaceAll('/', ' + ')})`; }
  return f.type === 'pick' ? optOf(f, v) : f.type === 'num' ? String(v).replace('.', ',') : v;
}
/* pastovių kortelės vietų reikšmės */
const fixedText = (id, v) => v === null || v === undefined || v === '' ? '' : id === 'sex' ? K('sex')[v] : id === 'why' ? K('why')[v] : id === 'allergy' ? K('allergy')[v] : id === 'triage' ? K('color')[v][0] : id === 'informed' ? K(v ? 'yes' : 'no') : String(v);

function errText(e, fields) {
  const [code, id] = String(e?.code || '').split(':');
  if (code === 'missing') return K('missing', { name: labelOf(id, fields).toLowerCase() });
  if (code === 'bad_value') return K('badValue', { name: labelOf(id, fields).toLowerCase() });
  return K('errors')[code] || T('errors.' + code) || T('errors.other');
}

/* ---------- paleidimas ---------- */
async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !APLIKACIJOS(team).some(a => a.id === 'mis')) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.klin) window.TKalba = document.documentElement.lang = team.lang;
    if (!route().id) return location.replace('misijos.html');
    await load();
  } catch (e) { failed(e); }
}
function failed(e) {
  console.error(e);
  const gone = ['mission_not_found', 'visit_not_found', 'module_off'].includes(e.code);
  $('app').innerHTML = `<main class="login"><div><p>${esc(errText(e))}</p>${gone ? `<a class="b p" style="display:grid;place-items:center" href="misijos.html">${t('mis.all')}</a>` : `<button class="b p" data-do="start">${t('retry')}</button>`}<button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
}
async function load() {
  const r = route(), here = location.hash;
  const [state, c] = await Promise.all([api.clinic.state(r.id), r.view === 'p' ? api.clinic.card(r.visit) : null]);
  const h = r.view === 'zurnalas' && state.open ? await api.clinic.history(r.id) : null;
  const day = r.view === 'ataskaita' && ['vadovas', 'valdymas'].includes(state.role), [d, drugs, f, g] = await Promise.all([day ? api.clinic.report(r.id, r.visit) : null, day || (r.view === 'vaistai' && ['vadovas', 'valdymas', 'medikas'].includes(state.role)) ? api.clinic.meds(r.id) : null, r.view === 'kontrole' && ['vadovas', 'valdymas', 'medikas'].includes(state.role) ? api.clinic.follow(r.id) : null, r.view === 'registrai' && ['vadovas', 'valdymas', 'medikas'].includes(state.role) ? api.clinic.registers(r.id) : null]);
  if (location.hash !== here) return;
  st = state; card = c; hist = h; rep = d; meds = drugs; follow = f; regs = g; if (st.now) skew = new Date(st.now) - Date.now(); draw();
}
/* kitų žmonių pakeitimai; atidarytas dialogas ir neišsaugoti laukai netrikdomi */
const quiet = () => { if (st && !dlg.open && !document.hidden && !(draft && route().view === 'laukai')) load().catch(e => console.warn(e)); };

/* ---------- langai ---------- */
function shell(body) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === 'mis')).join('')}</nav></div></div>
    <h1>${t('mis.title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const drill = () => st.mission.kind === 'pratybos' ? `<p class="drill"><b>${t('mis.drill')}.</b> ${t('mis.drillNote')}</p>` : '';
const back = (href, name) => `<a class="back" href="${esc(href)}">← ${esc(name)}</a>`;
function draw() {
  const focus = document.activeElement?.dataset?.key, { id, view } = route();
  if (view === 'p') drawCard();
  else if (view === 'ataskaita' && rep) drawReport();
  else if (view === 'vaistai' && meds) drawMeds();
  else if (view === 'kontrole' && follow) drawFollow();
  else if (view === 'registrai' && regs) drawLife();
  else if (['laukai', 'eilutes', 'komanda', 'zurnalas'].includes(view) && st.open && st.people) drawSettings(view);
  else drawQueue(id);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}

/* ---------- eilė ---------- */
const RANK = { raudona: 0, geltona: 1, zalia: 2 };
const minutes = x => Math.max(0, Math.floor((Date.now() + skew - new Date(x)) / 6e4));
const span = x => { const n = minutes(x); return n < 60 ? K('min', { n }) : K('hour', { h: Math.floor(n / 60), n: n % 60 }); };
const who = v => [v.sex && K('sex')[v.sex], v.age === null ? K('ageNone') : K('years', { n: v.age })].filter(Boolean).join(', ');
/* paciento be vardo numerį suteikia duomenų bazė */
const titleOf = (name, no) => name || (no ? K('unknownNo', { n: no }) : K('noName'));
const colorTag = c => `<span class="col${c ? ' c-' + c : ''}">${esc(c ? K('color')[c][0] : K('noTriage'))}</span>`;
const lackText = (list, fields) => K('lack', { list: list.map(id => labelOf(id, fields).toLowerCase()).join(', ') });
function rowOf(v) {
  const tags = [v.urgent && ['', K('urgentTag')], v.risk && !v.isolate && ['soon', K('scr.tag')], v.isolate && ['', K('isolate')], v.allergy === 'yra' && ['', K('allergyTag')], v.missing.length && ['soon', lackText(v.missing, st.template.fields)]].filter(Boolean);
  return `<a class="q" href="#${esc(st.mission.id)}/p/${esc(v.id)}" data-key="${esc(v.id)}">${colorTag(v.triage)}<span><b>${esc(titleOf(v.name, v.unknown_no))}</b><span class="mut">${esc(v.no)} · ${esc(who(v))}</span>${tags.length ? `<span class="tags">${tags.map(([c, x]) => `<span class="tag ${c}">${esc(x)}</span>`).join('')}</span>` : ''}</span>
    <span class="w">${esc(['isejo', 'baigtas'].includes(v.status) ? '' : K(v.status === 'vyksta' ? 'inCare' : 'waits', { t: span(v.since) }))}</span></a>`;
}
function drawQueue(id) {
  const top = `${back('misijos.html#' + id, st.mission.name)}${drill()}`;
  const gear = st.people && st.open ? `<a class="b" style="display:flex;align-items:center;color:inherit;text-decoration:none" href="#${esc(id)}/${lead() ? 'laukai' : 'komanda'}">${k('settings')}</a>` : '';
  const head = `<div class="row head"><h2 class="grow">${k('title')}</h2>${gear}</div>`;
  const tabs = reads() || medic() ? pageTabs('') : '';
  if (!st.open) return shell(`${top}${head}<section class="box"><h3>${k('closed')}</h3><p>${st.admin ? k('closedAdmin') : k('closedNote')}</p>${st.admin ? `<p style="margin-top:16px"><button class="b p" data-do="open">${k('open')}</button></p>` : ''}</section>`);
  const counts = `<div class="cnt">${Object.keys(K('counts')).map(c => `<div><b>${st.counts[c]}</b>${k('counts.' + c)}</div>`).join('')}</div>`;
  if (!st.role) return shell(`${top}${head}${counts}<p class="box">${k('numbersOnly')}</p>`);
  const list = s => st.queue.filter(v => v.status === s).sort((a, b) => (s === 'gydytojas' ? RANK[a.triage] - RANK[b.triage] : 0) || new Date(a.since) - new Date(b.since));
  const block = (s, note = '') => { const rows = list(s); return `<section class="box"><h3>${k('status.' + s)} <span class="mut">${rows.length}</span></h3>${note && rows.length > 1 ? `<p class="mut" style="margin:-6px 0 10px">${note}</p>` : ''}${rows.map(rowOf).join('') || `<p class="mut">${k('none.' + s)}</p>`}</section>`; };
  const gone = list('isejo'), over = list('baigtas');
  shell(`${top}${head}${tabs}<p class="tip warn" style="margin:0">${k('demo')}</p><p class="mut">${k('clock', { date: when(Date.now() + skew), zone: LAIKAS.label(st.mission.tz) })}</p>
    ${works() ? `<div class="act"><button class="b p" data-do="register" data-key="reg">${k('register')}</button><button class="b c" data-do="urgent" data-key="urg">${k('urgent')}</button></div>` : `<p class="mut">${k('viewOnly')}</p>`}
    ${block('gydytojas', k('order'))}${block('rusiavimas')}${block('vyksta')}
    ${gone.length ? `<section class="box"><h3>${k('counts.isejo')} <span class="mut">${gone.length}</span></h3>${gone.map(rowOf).join('')}</section>` : ''}
    ${over.length ? `<section class="box"><h3>${k('counts.baigtas')} <span class="mut">${over.length}</span></h3>${over.map(rowOf).join('')}</section>` : ''}${counts}`);
}

/* ---------- formos dalys ---------- */
/* gimimo data visada rodoma šalia amžiaus; ją įrašius, amžius apskaičiuojamas pats */
const BORN = 'gimimo_data';
function ageOf(born) {
  const [y, m, d] = born.split('-').map(Number), [ny, nm, nd] = LAIKAS.toField(Date.now() + skew, st.mission.tz).slice(0, 10).split('-').map(Number), n = ny - y - (nm < m || (nm === m && nd < d) ? 1 : 0);
  return y > 1889 && n >= 0 && n <= 130 ? n : null;
}
function linkAge() {
  const f = $('dform').elements, born = f['x_' + BORN]; if (!born) return;
  const sync = () => { const n = born.value ? ageOf(born.value) : null; if (n !== null) f.age.value = n; f.age.readOnly = n !== null; $('agenote').textContent = K(n === null ? 'ageBaby' : 'ageNote'); };
  born.addEventListener('input', () => { if (!born.value && f.age.readOnly) f.age.value = ''; sync(); }); sync();
}
const must = on => on ? ` <span class="must">${k('must')}</span>` : '';
const choice = (name, title, opts, v, req) => `<fieldset class="set all"><legend>${esc(title)}${must(req)}</legend>${Object.entries(opts).map(([key, text]) => `<label><input type="radio" name="${esc(name)}" value="${esc(key)}"${key === v ? ' checked' : ''}><span>${esc(text)}</span></label>`).join('')}</fieldset>`;
function fieldInput(f, v = '') {
  const n = 'x_' + f.id, name = nameOf(f), label = (input, all) => `<label${all ? ' class="all"' : ''}>${esc(name)}${must(f.req)}${input}</label>`;
  if (f.type === 'yn') return choice(n, name, { taip: K('yes'), ne: K('no') }, v, f.req);
  if (f.type === 'pick') return f.opts.length < 5 ? choice(n, name, Object.fromEntries(f.opts.map(o => [o, optOf(f, o)])), v, f.req)
    : label(`<select class="f" name="${n}"><option value="">${k('pickNone')}</option>${f.opts.map(o => `<option${o === v ? ' selected' : ''} value="${esc(o)}">${esc(optOf(f, o))}</option>`).join('')}</select>`);
  if (f.type === 'gks') { const p = v.split('/'); return `<fieldset class="set all" style="display:block"><legend>${esc(name)}${must(f.req)}</legend><div class="trio">${[4, 5, 6].map((max, i) => `<div><span class="mut">${esc(K('gks')[i])}</span><select class="f" name="${n}" aria-label="${esc(name)}: ${esc(K('gks')[i])}"><option value=""></option>${Array.from({ length: max }, (_, j) => max - j).map(o => `<option${String(o) === p[i] ? ' selected' : ''}>${o}</option>`).join('')}</select></div>`).join('')}</div></fieldset>`; }
  if (f.type === 'area') return label(`<textarea class="f" name="${n}" rows="3" maxlength="4000">${esc(v)}</textarea>`, true);
  if (f.type === 'date') return label(`<input class="f" type="date" name="${n}" value="${esc(v)}">`);
  return label(`<input class="f" name="${n}" autocomplete="off" maxlength="${f.type === 'text' ? 300 : 12}" ${f.type === 'num' ? 'inputmode="decimal"' : ''} ${f.type === 'bp' ? `placeholder="${k('bpHint')}"` : ''} value="${esc(f.type === 'num' ? String(v).replace('.', ',') : v)}">`);
}
/* užkrečiamųjų ligų atranka: arba bent vienas požymis, arba „Nieko iš šių“ */
const scrText = s => s ? s.yes.map(c => K('scr.codes')[c]).join('; ') || K('scr.noneText') : '';
const scrBody = s => `<fieldset class="set all" id="scr"><legend>${k('scr.ask')}${must(true)}</legend>${Object.entries(K('scr.codes')).map(([c, name]) => `<label><input type="checkbox" name="scr" value="${c}"${s?.yes.includes(c) ? ' checked' : ''}><span>${esc(name)}</span></label>`).join('')}<label><input type="checkbox" name="scr_none" value="1"${s && !s.yes.length ? ' checked' : ''}><span>${k('scr.none')}</span></label></fieldset><p class="tip warn" id="scract" role="status" style="margin:0" ${s?.yes.length ? '' : 'hidden'}>${k('scr.act')}</p>`;
const readScr = d => ({ yes: d.getAll('scr'), none: !!d.get('scr_none') });
function linkScr() {
  const f = $('dform'), none = f.elements.scr_none, all = [...f.querySelectorAll('[name=scr]')];
  $('scr').addEventListener('change', e => { if (e.target === none && none.checked) all.forEach(x => { x.checked = false; }); else if (e.target.checked) none.checked = false; $('scract').hidden = !all.some(x => x.checked); });
}
const fillable = (fields, s) => fields.filter(f => f.sec === s && f.on && f.type !== 'block');
const inputs = (fields, s, data) => { const list = fillable(fields, s).filter(f => f.id !== BORN); return list.length ? `<div class="two">${list.map(f => fieldInput(f, data[f.id] ?? '')).join('')}</div>` : ''; };
/* GKS įrašomas tik visas: dalinis įvertinimas perduodamas kaip neteisingas ir duomenų bazė jį atmeta */
const readFields = (d, fields, s) => Object.fromEntries(fillable(fields, s).map(f => { const v = d.getAll('x_' + f.id).map(x => x.trim()); return [f.id, f.type === 'gks' ? (v.some(Boolean) ? v.join('/') : '') : v[0] || '']; }).filter(([, v]) => v));
const regBody = (v, fields) => `<div class="two"><label class="all">${k('name')}${must(true)}<input class="f" name="name" maxlength="120" autocomplete="off" value="${esc(v.name)}"></label></div>
  <label class="tick"><input type="checkbox" name="unknown" ${v.unknown ? 'checked' : ''}><span>${k('unknown')}</span></label>
  <div class="two born">${fillable(fields, 'reg').filter(f => f.id === BORN).map(f => fieldInput(f, v.fields?.[BORN] ?? '')).join('')}<label>${k('age')}${must(true)}<input class="f" name="age" inputmode="numeric" maxlength="3" autocomplete="off" value="${esc(v.age)}"></label><span class="mut all" id="agenote" role="status">${k('ageBaby')}</span></div>
  ${choice('sex', K('sexQ'), K('sex'), v.sex, true)}${choice('why', K('whyQ'), K('why'), v.why, true)}${inputs(fields, 'reg', v.fields || {})}
  <label class="tick"><input type="checkbox" name="informed" ${v.informed ? 'checked' : ''}><span>${k('informed')}${must(true)}</span></label>`;
const readReg = (d, fields) => ({ name: d.get('unknown') ? '' : d.get('name').trim(), unknown: !!d.get('unknown'), age: d.get('age').trim(), sex: d.get('sex'), why: d.get('why'), informed: !!d.get('informed'), fields: readFields(d, fields, 'reg') });

function register(v = {}, key = newKey(), note = '') {
  const { version, fields } = st.template, id = st.mission.id;
  form(K('register'), (note ? `<p class="tip warn" style="margin:0">${esc(note)}</p>` : '') + scrBody(v.scr && (v.scr.none || v.scr.yes.length) ? v.scr : null) + regBody(v, fields), K(medic() ? 'registerTriage' : 'register'), async (d, only) => {
    const p = { ...readReg(d, fields), scr: readScr(d) }; let no; if (!p.scr.none && !p.scr.yes.length) return K('missing', { name: labelOf('scr').toLowerCase() });
    try { no = await api.clinic.register(id, key, version, p); }
    catch (e) {
      if (e.code !== 'template_changed') return errText(e, fields);
      /* kol pildyta, pakeisti laukai: langas perpiešiamas su naujais laukais, įvesti duomenys lieka */
      st = await api.clinic.state(id); register(p, key, K('templateChanged')); return true;
    }
    /* pacientas jau įrašytas: toliau arba rūšiavimas tame pačiame lange, arba grįžtama į eilę */
    const next = medic() && !only && await api.clinic.card(key).catch(e => { console.warn(e); return null; });
    if (next) editTriage(next, K('registered', { no })); else { dlg.close(); toast(p.scr.yes.length ? K('scr.toast', { no }) : K('registered', { no })); }
    await load().catch(e => toast(errText(e))); return true;
  }, { wide: true, alt: medic() && K('registerOnly') });
  linkAge(); linkUnknown(st.next_unknown); linkScr();
}
function screen() {
  const c = card;
  form(`${K('scr.title')}: ${titleOf(c.data.name, c.unknown_no)}`, scrBody(c.data.scr), T('save'), async d => {
    try { await api.clinic.screen(c.id, c.version, readScr(d)); } catch (e) { return errText(e, c.fields); }
    toast(K('scr.done')); await load();
  }, { wide: true });
  linkScr();
}
let urgentKey = '';
async function urgent(b) {
  b.disabled = true; urgentKey ||= newKey();
  try { const no = await api.clinic.urgent(st.mission.id, urgentKey); urgentKey = ''; toast(K('urgentDone', { no })); await load(); }
  catch (e) { console.warn(e); toast(errText(e)); b.disabled = false; }
}
function editReg() {
  const c = card, d = c.data;
  form(K('sec.reg'), regBody({ ...d, unknown: !d.name && !c.urgent, fields: d }, c.fields), T('save'), async x => {
    try { await api.clinic.saveReg(c.id, c.version, readReg(x, c.fields)); } catch (e) { return errText(e, c.fields); }
    dlg.close(); toast(T('saved')); await load(); return true;
  }, { wide: true });
  linkAge(); linkUnknown(c.unknown_no || st.next_unknown);
}
/* note – ką tik užregistruoto paciento numeris: rūšiuoti galima iškart arba vėliau */
function editTriage(c = card, note = '') {
  const d = c.data;
  form(`${K('sec.tri')}: ${titleOf(d.name, c.unknown_no)}`, `${note ? `<p class="tip good" role="status" style="margin:0">${esc(note)}</p>` : ''}${c.risk ? `<p class="tip warn" style="margin:0">${k('scr.triage', { list: scrText(d.scr).toLowerCase() })}</p>` : ''}<fieldset class="set"><legend>${k('colorQ')}${must(true)}</legend>${Object.entries(K('color')).map(([key, [name, note]]) => `<label class="hue ${{ raudona: 'r', geltona: 'y', zalia: 'g' }[key]}"><input type="radio" name="triage" value="${key}"${key === c.triage ? ' checked' : ''}><b>${esc(name)}</b><span>${esc(note)}</span></label>`).join('')}</fieldset>
    <p class="mut">${k('triageRed')}</p>${choice('allergy', K('allergyQ'), K('allergy'), d.allergy, true)}<label id="altext" ${d.allergy === 'yra' ? '' : 'hidden'}>${k('allergyText')}<input class="f" name="allergy_text" maxlength="300" autocomplete="off" value="${esc(d.allergy_text)}"></label>${inputs(c.fields, 'tri', d)}`, K('triageSave'), async x => {
    try { await api.clinic.saveTriage(c.id, c.version, { triage: x.get('triage'), allergy: x.get('allergy'), allergy_text: x.get('allergy_text'), fields: readFields(x, c.fields, 'tri') }); } catch (e) { return errText(e, c.fields); }
    dlg.close(); toast(K('triageDone', { no: c.no })); if (c.status === 'rusiavimas' && route().view === 'p') location.hash = st.mission.id; else await load(); return true;
  }, { wide: true, cancel: note && K('triageLater') });
  $('dform').addEventListener('change', () => { $('altext').hidden = $('dform').elements.allergy.value !== 'yra'; });
}

/* pažymėjus, kad vardas nežinomas, laukelyje iškart matyti „Nežinomas 3“; tikrasis numeris suteikiamas įrašant */
function linkUnknown(no) {
  const f = $('dform').elements; let typed = f.name.value;
  const sync = () => { f.name.readOnly = f.unknown.checked; f.name.value = f.unknown.checked ? K('unknownNo', { n: no }) : typed; };
  f.unknown.addEventListener('change', () => { if (f.unknown.checked) typed = f.name.value; sync(); }); if (f.unknown.checked) sync();
}

/* ---------- gydytojo dalis: apžiūra, matavimai, tyrimai, žaizdos ---------- */
const LISTS = { vital: 'vitals', test: 'tests', wound: 'wounds', rx: 'rx', given: 'given', vax: 'vax', ctrl: 'ctrls', slip: 'slips', death: 'deaths', birth: 'births', fluid: 'fluids' }, HEAD = { wound: 'z_vieta', vax: 'v_skiepas' };
const partTexts = what => what === 'vax' ? 'med.vax' : 'part.' + what;
const partText = (f, v) => f.type === 'many' ? (v || []).map(x => optOf(f, x)).join(', ') : valueText(f, v);
const docFields = c => fillable(c.fields, 'doc');
function docBox(c, edit) {
  const d = c.data, row = (name, v) => `<dt>${esc(name)}</dt><dd style="white-space:pre-line"${v ? '' : ' class="mut"'}>${esc(v || K('empty'))}</dd>`;
  return `<section class="box"><div class="row"><h3 class="grow">${k('part.doc')}</h3>${edit ? `<button class="b${d.exam ? '' : ' p'}" data-do="editDoc" aria-label="${k('edit', { what: K('part.doc') })}">${d.exam ? t('edit') : k('part.docAdd')}</button>` : ''}</div>
    ${d.exam ? `<dl style="margin-top:12px">${row(labelOf('exam'), d.exam)}${docFields(c).map(f => row(nameOf(f), valueText(f, d[f.id]))).join('')}${row(labelOf('care'), d.care)}</dl>` : `<p class="mut" style="margin-top:8px">${k('empty')}</p>`}</section>`;
}
function editDoc() {
  const c = card, d = c.data, area = (id, req) => `<label>${esc(labelOf(id))}${must(req)}<textarea class="f" name="${id}" rows="5" maxlength="4000">${esc(d[id])}</textarea></label>`;
  form(`${K('part.doc')}: ${titleOf(d.name, c.unknown_no)}`, `<p class="mut">${k('part.docNote')}</p>${area('exam', true)}${inputs(c.fields, 'doc', d)}${area('care')}`, T('save'), async x => {
    try { await api.clinic.saveDoc(c.id, c.version, { exam: x.get('exam'), care: x.get('care'), fields: readFields(x, c.fields, 'doc') }); } catch (e) { return errText(e, c.fields); }
    toast(K('part.docDone')); await load();
  }, { wide: true });
}
const voidNote = x => x.void ? `<span class="mut">${k('part.voided', { by: x.void.by, reason: x.void.reason })}</span>` : '';
const voidBtn = (what, x, on) => on && !x.void ? `<button class="b t" data-do="voidEntry" data-what="${what}" data-id="${esc(x.id)}">${k('part.void')}</button>` : '';
function listBox(c, what, edit) {
  const list = [...(c.data[LISTS[what]] || [])].sort((a, b) => new Date(b.at) - new Date(a.at)), P = c.parts[what], entry = x => P.filter(f => x.v[f.id] !== undefined).map(f => [nameOf(f), partText(f, x.v[f.id])]);
  let body = `<p class="mut" style="margin-top:8px">${k(partTexts(what) + '.none')}</p>`;
  if (what === 'vital') {
    /* pirmą kartą matuota rūšiuojant: tie laukai yra kortelėje, todėl lentelėje rodomi apatine eilute */
    const first = Object.fromEntries(P.filter(f => c.fields.some(y => y.id === f.id && y.on) && c.data[f.id] !== undefined).map(f => [f.id, c.data[f.id]])), rows = [...list, ...(Object.keys(first).length ? [{ v: first }] : [])], cols = P.filter(f => f.id !== 'pastaba' && rows.some(x => x.v[f.id] !== undefined));
    if (list.length) body = `<div class="tw"><table class="rt vit"><thead><tr><th scope="col">${k('part.time')}</th>${cols.map(f => `<th scope="col">${esc(K('part.cols')[f.id])}</th>`).join('')}</tr></thead><tbody>${rows.map(x => `<tr${x.void ? ' class="void"' : ''}><th scope="row">${x.at ? esc(when(x.at)) : k('part.triage')}</th>${cols.map(f => `<td>${esc(f.id === 'gks' ? valueText(f, x.v[f.id]).split(' ')[0] : partText(f, x.v[f.id])) || '–'}</td>`).join('')}</tr>${x.at ? `<tr class="sub"><td colspan="${cols.length + 1}"><span class="mut">${esc([x.by, x.v.pastaba].filter(Boolean).join(': '))}</span>${x.void ? '<br>' : ''}${voidNote(x)}${voidBtn(what, x, edit)}</td></tr>` : ''}`).join('')}</tbody></table></div>`;
  } else if (list.length) body = list.map(x => `<div class="ent${x.void ? ' void' : ''}"><div class="row"><b class="grow">${esc(HEAD[what] ? x.v[HEAD[what]] : when(x.at))}</b>${voidBtn(what, x, edit)}</div><p class="mut">${esc(HEAD[what] ? when(x.at) + ' · ' + x.by : x.by)}</p><dl>${entry(x).filter(([n]) => n !== K('fields')[HEAD[what]]).map(([n, v]) => `<dt>${esc(n)}</dt><dd>${esc(v)}</dd>`).join('')}</dl>${voidNote(x)}</div>`).join('');
  return `<section class="box"><div class="row"><h3 class="grow">${k(partTexts(what) + '.title')}</h3>${edit ? `<button class="b" data-do="${what === 'vax' ? 'addVax' : 'addEntry'}" data-what="${what}">${k(partTexts(what) + '.add')}</button>` : ''}</div>${body}</section>`;
}
function partInput(f) {
  return f.type === 'many' ? `<fieldset class="set all"><legend>${esc(nameOf(f))}</legend>${f.opts.map(o => `<label><input type="checkbox" name="x_${f.id}" value="${esc(o)}"><span>${esc(optOf(f, o))}</span></label>`).join('')}</fieldset>` : fieldInput(f);
}
function addEntry(b) {
  const c = card, what = b.dataset.what, P = c.parts[what], key = newKey(), tz = st.mission.tz, now = LAIKAS.toField(Date.now() + skew, tz), pick = ids => ids.map(id => P.find(f => f.id === id)).filter(Boolean);
  const kada = `<label>${esc(labelOf('kada'))}<input class="f" type="datetime-local" name="kada" value="${now}" max="${now}"></label>`, two = list => `<div class="two">${list.map(partInput).join('')}</div>`;
  const body = what === 'wound' ? K('part.woundSteps').map(([name, ids], i) => `<details class="defs"${i ? '' : ' open'}><summary>${esc(name)}</summary>${two(pick(ids))}${i ? '' : `<div class="two" style="margin-top:14px">${kada}</div>`}</details>`).join('') : `<div class="two">${kada}</div>${two(P)}`;
  form(`${K(`part.${what}.add`)}: ${titleOf(c.data.name, c.unknown_no)}`, `${body}<p class="mut">${k('part.lock')}</p>`, T('save'), async d => {
    const p = Object.fromEntries(P.map(f => { const v = d.getAll('x_' + f.id).map(x => x.trim()); return [f.id, f.type === 'many' ? v : f.type === 'gks' ? (v.some(Boolean) ? v.join('/') : '') : v[0] || '']; }).filter(([, v]) => v.length));
    /* nepakeistas laikas – dabar, kad ilgiau pildant įrašas neliktų senesnis */
    const at = d.get('kada') && d.get('kada') !== now ? LAIKAS.fromField(d.get('kada'), tz) : new Date(Date.now() + skew).toISOString();
    try { await api.clinic.add(c.id, c.version, what, key, at, p); } catch (e) { const [code, id] = String(e?.code || '').split(':'), box = id && $('dform').querySelector(`[name="x_${CSS.escape(id)}"]`)?.closest('details'); if (box) box.open = true; return errText(e, P); }
    toast(K(`part.${what}.done`)); await load();
  }, { wide: true });
}
function voidEntry(b) {
  const c = card, { what, id } = b.dataset;
  const stop = what === 'rx';
  form(K(stop ? 'med.stopSure' : 'part.voidSure'), `<p>${k(stop ? 'med.stopText' : 'part.voidText')}</p><label>${esc(labelOf('void_reason'))}${must(true)}<input class="f" name="reason" maxlength="300" autocomplete="off"></label>`, K(stop ? 'med.stopYes' : 'part.voidYes'), async d => {
    try { await api.clinic.void(c.id, c.version, what, id, d.get('reason')); } catch (e) { return errText(e); }
    toast(K(stop ? 'med.stopDone' : 'part.voidDone')); await load();
  });
}

/* ---------- vaistai ir skiepai ---------- */
const tagCd = v => v.v_kontr === 'taip' ? ` <span class="tag">${k('med.cd')}</span>` : '';
const secondText = v => v.v_antras ? K('med.second', { name: v.v_antras }) : v.v_be_antro ? K('med.alone', { why: v.v_be_antro }) : '';
const qty = v => v.v_kiekis ? `${v.v_kiekis.replace('.', ',')} ${K('opts').v_vienetas[v.v_vienetas] || ''}`.trim() : '';
const low = (id, v) => optOf({ id }, v).toLowerCase();
const dayTable = v => ['v_rytas', 'v_pietus', 'v_vakaras', 'v_naktis'].filter(id => v[id]).map(id => `${labelOf(id).toLowerCase()} ${v[id]}`).join(', ');
function medBox(c, edit) {
  const all = c.data.given || [], rx = [...(c.data.rx || [])].sort((a, b) => !!a.void - !!b.void || new Date(b.at) - new Date(a.at)), loose = all.filter(g => !g.v.v_rx);
  const gave = (g, name) => `<div class="gv${g.void ? ' void' : ''}"><div class="grow"><b>${esc(when(g.at))}</b> ${name ? `${esc(g.v.v_vaistas)}${tagCd(g.v)}, ` : ''}${k(g.v.v_kur === 'namo' ? 'med.gaveOut' : 'med.gave').toLowerCase()} ${esc(g.v.v_doze)}${name ? `, ${esc(low('v_kelias', g.v.v_kelias))}` : ''}<span class="mut" style="display:block">${esc([g.by, secondText(g.v), qty(g.v), g.v.v_partija && K('med.lot', { x: g.v.v_partija }), g.v.v_alergija && `${labelOf('v_alergija').toLowerCase()}: ${g.v.v_alergija}`, g.v.pastaba].filter(Boolean).join(' · '))}</span>${voidNote(g)}</div>${voidBtn('given', g, edit)}</div>`;
  const byTime = list => [...list].sort((a, b) => new Date(b.at) - new Date(a.at));
  const one = r => { const v = r.v, mine = byTime(all.filter(g => g.v.v_rx === r.id)), home = v.v_kur === 'namo';
    return `<div class="ent"><div class="row"><div class="grow${r.void ? ' void' : ''}"><b style="font-size:18px">${esc(v.v_vaistas)}</b>${tagCd(v)}${!r.void && allergic(c, v.v_vaistas) ? ` <span class="tag">${k('med.hitTag')}</span>` : ''}<div>${esc(K('med.order', { dose: v.v_doze, route: low('v_kelias', v.v_kelias), freq: v.v_daznis }))}${v.v_trukme ? ', ' + esc(v.v_trukme) : ''}${home ? `. ${k('med.namo', { n: v.v_dienos })}` : ''}</div>${dayTable(v) ? `<div>${esc(dayTable(v))}</div>` : ''}</div>${edit && !r.void ? `<button class="b" data-do="voidEntry" data-what="rx" data-id="${esc(r.id)}">${k('med.stop')}</button><button class="b p" data-do="give" data-id="${esc(r.id)}">${k(home ? 'med.out' : 'med.give')}</button>` : ''}</div>
      <p class="mut">${esc([K('med.by', { by: r.by, at: when(r.at) }), v.v_alergija && `${labelOf('v_alergija').toLowerCase()}: ${v.v_alergija}`, v.pastaba].filter(Boolean).join(' · '))}</p>${r.void ? `<p class="mut">${k('med.stopped', { by: r.void.by, reason: r.void.reason })}</p>` : ''}${mine.map(g => gave(g)).join('') || (r.void ? '' : `<p>${k('med.notYet')}</p>`)}</div>`; };
  return `<section class="box"><div class="row"><h3 class="grow">${k('med.title')}</h3>${edit ? `<button class="b" data-do="addRx">${k('med.rx')}</button>` : ''}</div>${rx.map(one).join('')}${loose.length ? `<div class="ent"><b>${k('med.loose')}</b>${byTime(loose).map(g => gave(g, true)).join('')}</div>` : ''}${rx.length || loose.length ? '' : `<p class="mut" style="margin-top:8px">${k('med.none')}</p>`}${edit ? `<p style="margin-top:12px"><button class="b t" data-do="give">${k('med.giveLoose')}</button></p>` : ''}</section>`;
}
/* ką tikrina duomenų bazė (private.clinic_med), čia parodoma iš anksto */
const allergyGroups = (c, text) => c.parts.groups.filter(g => new RegExp(`${g.text}|${g.drug}`).test(text.toLowerCase()));
/* '' – sutapimo nerasta (tai nereiškia, kad vaistas saugus), kitaip įspėjimo tekstas */
function allergic(c, drug) {
  const d = c.data, text = String(d.allergy_text || ''), low = drug.toLowerCase(); if (d.allergy !== 'yra' || !low) return '';
  const mine = allergyGroups(c, text), hit = c.parts.groups.filter(g => new RegExp(g.drug).test(low)), G = g => K('med.groups')[g.id], same = hit.find(g => mine.includes(g));
  if (same) return K('med.hitSame', { text, group: G(same) });
  for (const g of hit) { const near = mine.find(m => m.near.includes(g.id)); if (near) return K('med.hitNear', { text, group: G(g), near: G(near)[0].toUpperCase() + G(near).slice(1) }); }
  return text.toLowerCase().split(/[^\p{L}]+/u).some(w => w.length >= 5 && low.includes(w.slice(0, 5))) ? K('med.hitWord', { text }) : '';
}
function medForm(what, rxId) {
  const c = card, d = c.data, P = c.parts[what], f = id => P.find(x => x.id === id), key = newKey(), tz = st.mission.tz, now = LAIKAS.toField(Date.now() + skew, tz), rx = rxId && (d.rx || []).find(r => r.id === rxId), R = rx?.v, vax = what === 'vax', give = what !== 'rx', home = R?.v_kur === 'namo';
  const auto = new RegExp(c.parts.rx.find(x => x.auto).auto, 'i'), last = rx && (d.given || []).filter(g => g.v.v_rx === rxId && !g.void).map(g => g.at).sort().pop();
  const inp = (id, v, req) => f(id) ? fieldInput({ ...f(id), req: req || f(id).req }, v) : '', wrap = (id, body) => `<div id="m_${id}" class="mdsg" hidden>${body}</div>`;
  const allergy = d.allergy === 'yra' ? K('med.allergyIs', { text: d.allergy_text }) + ' ' + (allergyGroups(c, d.allergy_text).length ? K('med.known', { list: allergyGroups(c, d.allergy_text).map(g => K('med.groups')[g.id]).join(', ') }) : K('med.unknown')) : d.allergy === 'nera' ? '' : K('med.allergyUnknown');
  const team = `<label>${esc(labelOf('v_antras'))}${must(true)}<select class="f" name="x_v_antras"><option value="">${k('pickNone')}</option>${c.team.map(p => `<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('')}<option value="-">${k('med.none2')}</option></select></label>`;
  const title = vax ? K('med.vax.add') : !give ? K('med.rx') : K(rx ? (home ? 'med.outTitle' : 'med.giveTitle') : 'med.giveLoose');
  const body = `${allergy ? `<p class="tip warn" style="margin:0">${esc(allergy)}<br><b>${k('med.notSafe')}</b> ${k('med.draft')}</p>` : ''}${last ? `<p class="tip warn" style="margin:0">${k('med.last', { at: when(last) })}</p>` : ''}
    ${rx ? `<p class="tip" style="margin:0"><b>${esc(R.v_vaistas)}</b>${tagCd(R)}<br>${esc(K('med.order', { dose: R.v_doze, route: low('v_kelias', R.v_kelias), freq: R.v_daznis }))}</p>` : ''}
    ${vax ? `<div class="two">${inp('v_skiepas')}${inp('v_partija')}${inp('v_dozes_nr')}${inp('v_vieta')}</div>` : `${rx ? '' : `<div class="two">${inp('v_vaistas')}${inp('v_doze')}${inp('v_kelias')}${give ? '' : inp('v_daznis')}</div>${inp('v_kontr', 'ne')}${inp('v_kur', give ? 'klinikoje' : '')}`}`}
    ${wrap('allergy', `<p class="tip warn" style="margin:0"><b id="hit"></b></p>${inp('v_alergija', R?.v_alergija, true)}`)}
    ${wrap('home', `<div class="two">${inp('v_dienos', R?.v_dienos, true)}</div>${give ? '' : `<fieldset class="set all" style="display:block"><legend>${k('med.table')}</legend><div class="trio four">${['v_rytas', 'v_pietus', 'v_vakaras', 'v_naktis'].map(id => inp(id)).join('')}</div></fieldset>`}<p class="mut">${k('med.home')}</p>`)}
    ${give && !vax ? `<div class="two">${rx ? inp('v_doze', R.v_doze) : ''}${inp('v_partija')}</div>` : ''}
    ${give ? `<div class="two"><label>${esc(labelOf('kada'))}<input class="f" type="datetime-local" name="kada" value="${now}" max="${now}"></label></div>` : `<div class="two">${inp('v_trukme')}</div>`}
    ${give && !vax ? wrap('cd', `<p class="tip warn" style="margin:0">${k('med.cdNote')}</p><div class="two">${inp('v_kiekis', '', true)}<label>${esc(labelOf('v_vienetas'))}${must(true)}<select class="f" name="x_v_vienetas"><option value="">${k('pickNone')}</option>${f('v_vienetas').opts.map(o => `<option value="${esc(o)}">${esc(optOf(f('v_vienetas'), o))}</option>`).join('')}</select></label>${inp('v_likutis')}</div>${inp('v_registre', '', true)}`) + inp('v_skaiciuota', 'ne') : ''}
    ${give ? `<div class="mdsg"><h3>${k('med.rights')}</h3><ul class="six">${K('med.rightsList').map(x => `<li>${esc(x)}</li>`).join('')}</ul><label class="tick"><input type="checkbox" name="x_v_patikra" value="taip"><span>${esc(labelOf('v_patikra'))}${must(true)}</span></label></div>${wrap('two', `<p class="mut" style="margin:0">${k('med.two')}</p>${team}`)}${wrap('alone', inp('v_be_antro', '', true))}` : ''}
    <div class="two">${inp('pastaba')}</div><p class="mut">${k('part.lock')}</p>`;
  const val = id => { const e = $('dform').elements['x_' + id]; return e ? e.value : ''; }, drug = () => R?.v_vaistas || val(vax ? 'v_skiepas' : 'v_vaistas');
  const isCd = () => !vax && (R?.v_kontr === 'taip' || val('v_kontr') === 'taip' || auto.test(drug())), isHome = () => (R?.v_kur || val('v_kur')) === 'namo';
  const need2 = () => vax || isCd() || !(d.age >= 12) || ['iv', 'im', 'sc'].includes(R?.v_kelias || val('v_kelias')) || val('v_skaiciuota') === 'taip';
  const sync = () => {
    const show = (id, on) => { const e = $('m_' + id); if (e) e.hidden = !on; };
    if (!rx && !vax && auto.test(drug())) $('dform').elements.x_v_kontr.value = 'taip';
    const hit = allergic(c, drug()); show('allergy', !!hit); $('hit').textContent = hit; show('home', !vax && isHome()); show('cd', isCd()); show('two', need2()); show('alone', need2() && val('v_antras') === '-');
  };
  form(`${title}: ${titleOf(d.name, c.unknown_no)}`, body, T('save'), async x => {
    /* paslėptų laukų reikšmės nesiunčiamos */
    const p = Object.fromEntries(P.map(y => [y.id, $('dform').querySelector(`[name="x_${y.id}"]`)?.closest('[hidden]') ? '' : String(x.get('x_' + y.id) || '').trim()]).filter(([, v]) => v && v !== '-'));
    if (rx) Object.assign(p, { v_rx: rxId, v_vaistas: R.v_vaistas, v_kelias: R.v_kelias, v_kur: R.v_kur });
    if (val('v_antras') === '-' && need2() && give && !p.v_be_antro) return K('missing', { name: labelOf('v_be_antro').toLowerCase() });
    const at = give && x.get('kada') && x.get('kada') !== now ? LAIKAS.fromField(x.get('kada'), tz) : new Date(Date.now() + skew).toISOString();
    try { await api.clinic.add(c.id, c.version, what, key, at, p); } catch (e) { return errText(e, P); }
    toast(K(vax ? 'med.vax.done' : give ? 'med.given' : 'med.rxDone')); await load();
  }, { wide: true });
  $('dform').addEventListener('input', sync); $('dform').addEventListener('change', sync); sync();
}
/* visos misijos sąrašai: kontroliuojami vaistai ir skiepai */
const cdOpen = x => !x.rev || (x.void && new Date(x.void.at) > new Date(x.rev.at));
function drugSums(list) {
  const res = {}; for (const x of list) if (!x.void) { const key = `${x.v.v_vaistas.trim().toLowerCase()}|${x.v.v_vienetas}`, r = res[key] ||= { name: x.v.v_vaistas, unit: x.v.v_vienetas, n: 0, sum: 0 }; r.n++; r.sum += +x.v.v_kiekis; }
  return Object.values(res).sort((a, b) => a.name.localeCompare(b.name)).map(r => `<dt style="color:inherit">${esc(r.name)}</dt><dd>${esc(qty({ v_kiekis: String(+r.sum.toFixed(3)), v_vienetas: r.unit }))}, ${k('med.times', { n: r.n })}</dd>`).join('');
}
const patient = x => `<a href="#${esc(st.mission.id)}/p/${esc(x.visit)}">${esc(titleOf(x.name, x.unknown_no))}</a> <span class="mut">${esc(x.no)}</span>`;
const cdState = list => { const wait = list.filter(cdOpen).length, ask = list.filter(x => !cdOpen(x) && !x.rev.ok).length; return `${wait ? `<span class="tag soon">${k('med.cdWait', { n: wait })}</span> ` : ''}${ask ? `<span class="tag">${k('med.cdAskN', { n: ask })}</span>` : ''}${wait || ask ? '' : k('med.cdAll')}`; };
function drugDay() {
  const list = (meds?.cd || []).filter(x => LAIKAS.toField(new Date(x.at), st.mission.tz).slice(0, 10) === rep.day);
  return `<section class="box"><div class="row"><h3 class="grow">${k('med.cdDay')}</h3>${list.length ? `<a href="#${esc(st.mission.id)}/vaistai">${k('med.check')}</a>` : ''}</div>${list.length ? `<p style="margin:10px 0">${cdState(list)}</p><dl>${drugSums(list)}</dl>` : `<p style="margin-top:8px">${k('med.cdNone')}</p>`}<p class="mut" style="margin-top:10px">${k('med.cdDayNote')}</p></section>`;
}
function drawMeds() {
  const id = st.mission.id, cd = meds.cd && [...meds.cd].sort((a, b) => cdOpen(b) - cdOpen(a));
  const use = x => `<div class="ent"><div class="row"><div class="grow${x.void ? ' void' : ''}"><b>${esc(x.v.v_vaistas)}, ${esc(qty(x.v))}</b><div>${patient(x)}</div></div>${lead() ? `<button class="b${cdOpen(x) ? ' p' : ''}" data-do="checkDrug" data-id="${esc(x.id)}">${k(cdOpen(x) ? 'med.check' : 'med.checkAgain')}</button>` : ''}</div>
    <p class="mut">${esc([when(x.at), x.by, `${x.v.v_doze}, ${low('v_kelias', x.v.v_kelias)}`, secondText(x.v), K(x.v.v_registre === 'taip' ? 'med.inReg' : 'med.notReg'), x.v.v_likutis && K('med.left', { x: x.v.v_likutis }), x.v.pastaba].filter(Boolean).join(' · '))}</p>${voidNote(x)}
    ${x.rev ? `<p${x.rev.ok ? '' : ' style="font-weight:600"'}>${k(x.rev.ok ? 'med.okBy' : 'med.askBy', { by: x.rev.by, at: when(x.rev.at), note: x.rev.note })}${x.rev.ok && x.rev.note ? `: ${esc(x.rev.note)}` : ''}${x.rev.by === x.by ? ` <span class="mut">${k('med.self')}</span>` : ''}</p>` : ''}</div>`;
  shell(`${back('misijos.html#' + id, st.mission.name)}${drill()}<div class="row head"><h2 class="grow">${k('title')}</h2></div>${pageTabs('vaistai')}
    ${cd ? `<section class="box"><h3>${k('med.cdTitle')}</h3><p class="mut" style="margin:-6px 0 10px">${k('med.cdAbout')}</p>${cd.length ? `<p style="margin-bottom:12px">${cdState(cd)}</p>${cd.some(x => !x.void) ? `<h4 style="margin:0 0 8px">${k('med.cdSum')}</h4><dl style="margin-bottom:14px">${drugSums(cd)}</dl>` : ''}${cd.map(use).join('')}` : `<p>${k('med.cdNone')}</p>`}</section>` : ''}
    <section class="box"><h3>${k('med.vaxAll')} <span class="mut">${meds.vax.filter(x => !x.void).length}</span></h3>${meds.vax.map(x => `<div class="ent"><div class="${x.void ? 'void' : ''}"><b>${esc(x.v.v_skiepas)}</b><div>${patient(x)}</div></div><p class="mut">${esc([when(x.at), x.by, K('med.lot', { x: x.v.v_partija }), x.v.v_dozes_nr && `${labelOf('v_dozes_nr').toLowerCase()}: ${x.v.v_dozes_nr}`, secondText(x.v), x.v.pastaba].filter(Boolean).join(' · '))}</p>${voidNote(x)}</div>`).join('') || `<p>${k('med.vaxNone')}</p>`}</section>`);
}
function checkDrug(b) {
  const x = meds.cd.find(y => y.id === b.dataset.id);
  form(K('med.checkTitle'), `<p><b>${esc(x.v.v_vaistas)}, ${esc(qty(x.v))}</b><br>${esc(titleOf(x.name, x.unknown_no))}, ${esc(when(x.at))}</p>${choice('ok', K('med.checkOk'), K('med.checkOpts'), '', true)}<label>${k('med.checkNote')}<input class="f" name="note" maxlength="300" autocomplete="off"></label>`, T('save'), async d => {
    if (!d.get('ok')) return K('missing', { name: labelOf('cd_ok').toLowerCase() });
    try { await api.clinic.checkDrug(x.visit, x.version, x.id, d.get('ok') === 'ok', d.get('note')); } catch (e) { return errText(e); }
    toast(T('saved')); await load();
  });
}

/* ---------- siuntimas į kitą įstaigą ---------- */
const refFields = c => fillable(c.fields, 'ref').filter(f => f.id !== 'perd_isvyko'), today = () => LAIKAS.toField(Date.now() + skew, st.mission.tz).slice(0, 10);
/* laikas: nepakeistas reiškia „dabar“ */
const timeInput = now => `<label>${esc(labelOf('kada'))}<input class="f" type="datetime-local" name="kada" value="${now}" max="${now}"></label>`, nowField = () => LAIKAS.toField(Date.now() + skew, st.mission.tz);
const timeOf = (d, now) => d.get('kada') && d.get('kada') !== now ? LAIKAS.fromField(d.get('kada'), st.mission.tz) : new Date(Date.now() + skew).toISOString();
const lackList = list => `<ul class="six">${list.map(x => `<li>${k('out.lacks.' + x)}</li>`).join('')}</ul>`;
/* pasirinktos reikšmės; paslėpti laukai nesiunčiami */
const readParts = (d, P) => Object.fromEntries(P.map(f => { const e = $('dform').querySelector(`[name="x_${f.id}"]`), v = !e || e.closest('[hidden]') ? [] : d.getAll('x_' + f.id).map(x => x.trim()); return [f.id, f.type === 'many' ? v : v[0] || '']; }).filter(([, v]) => v.length));
function manyInput(f, v = [], opts = null) { return `<fieldset class="set all"><legend>${esc(nameOf(f))}${must(f.req)}</legend>${(opts || f.opts).map(o => `<label><input type="checkbox" name="x_${f.id}" value="${esc(o)}"${v.includes(o) ? ' checked' : ''}><span>${esc(optOf(f, o))}</span></label>`).join('')}</fieldset>`; }
function refBox(c, edit) {
  const d = c.data, r = d.ref, P = c.parts.ref, row = (n, v) => v ? `<dt>${esc(n)}</dt><dd style="white-space:pre-line">${esc(v)}</dd>` : '', go = r?.go, got = r?.got;
  const btn = (act, text, cls = '') => `<button class="b ${cls}" data-do="${act}">${k(text)}</button>`;
  return `<section class="box"><div class="row"><h3 class="grow">${k('out.ref')}</h3>${edit && !go ? `<button class="b" data-do="editRef"${r ? ` aria-label="${k('edit', { what: K('out.ref') })}"` : ''}>${r ? t('edit') : k('out.refAdd')}</button>` : ''}</div>
    ${!r ? `<p class="mut" style="margin-top:8px">${k('out.refNone')}</p>` : `<p style="margin-top:8px"><b style="font-size:18px">${esc(r.v.r_kam)}</b><br>${got ? k('out.gotBy', { at: when(got.at), who: got.who }) : go ? k('out.wentAt', { at: when(go.at), by: go.by }) : k('out.notGone')}</p>
    ${go ? (go.lack ? `<div class="tip warn"><b>${k('out.wentLack', { why: go.why })}</b>${lackList(go.lack)}</div>` : '') : c.ref_lack.length ? `<div class="tip warn"><b>${k('out.lack')}</b>${lackList(c.ref_lack)}</div>` : `<p class="tip good">${k('out.ready')}</p>`}
    <div class="act" style="margin-top:12px">${edit && !go ? btn('refGo', 'out.go', 'p') : ''}${edit && go && !got ? btn('refGot', 'out.got', 'p') + btn('refUndo', 'out.undo') : ''}${btn('refPrint', 'out.print')}</div>
    <details class="defs" style="margin-top:8px"><summary>${k('out.more')}</summary><dl>${P.filter(f => f.id !== 'r_kam').map(f => row(nameOf(f), partText(f, r.v[f.id]))).join('')}${refFields(c).map(f => row(nameOf(f), valueText(f, d[f.id]))).join('')}</dl><p class="mut">${esc(when(r.at))} · ${esc(r.by)}</p></details>`}</section>`;
}
function editRef() {
  const c = card, d = c.data, r = d.ref?.v, P = c.parts.ref, f = id => P.find(x => x.id === id), inp = id => f(id).type === 'many' ? manyInput(f(id), r?.[id]) : fieldInput(f(id), r?.[id] ?? { r_diagnoze: d.diagnoze, r_alergijos: d.allergy === 'yra' ? d.allergy_text : '' }[id] ?? ''), group = (name, ids, extra = '') => `<div class="mdsg"><h3>${k('out.' + name)}</h3><div class="two">${ids.map(inp).join('')}${extra}</div></div>`;
  form(`${K('out.ref')}: ${titleOf(d.name, c.unknown_no)}`, `<p class="tip" style="margin:0">${k('out.refLang')}</p>${group('where', ['r_kam', 'r_diagnoze', 'r_priezastis', 'r_alergijos', 'r_atsargumas'], refFields(c).map(x => fieldInput(x, d[x.id] ?? '')).join(''))}
    ${group('allow', ['r_sutikimas', 'r_valdzia', 'r_informuota', 'r_veza'])}<div class="two" id="own">${['r_vadovas', 'r_pavaduotojas'].map(inp).join('')}</div>${`<div class="two">${['r_lydi', 'r_deguonis', 'r_transportas', 'r_stebejimas'].map(inp).join('')}</div>`}
    ${group('before', ['r_patikra', 'pastaba'])}<p class="mut">${k('out.saveNote')}</p>`, T('save'), async x => {
    try { await api.clinic.saveRef(c.id, c.version, { v: readParts(x, P), fields: readFields(x, c.fields, 'ref') }); } catch (e) { return errText(e, [...P, ...c.fields]); }
    toast(K('out.refDone')); await load();
  }, { wide: true });
  const sync = () => { $('own').hidden = $('dform').elements.x_r_veza.value !== 'mes'; }; $('dform').addEventListener('change', sync); sync();
}
function refStep(step) {
  const c = card, lack = step === 'go' ? c.ref_lack : [], now = nowField(), id = { go: 'r_be', got: 'r_prieme', undo: 'void_reason' }[step];
  form(K('out.sure.' + step), `<p>${k('out.sureText.' + step, { who: titleOf(c.data.name, c.unknown_no), to: c.data.ref.v.r_kam })}</p>${lack.length ? `<div class="tip warn" style="margin:0"><b>${k('out.lack')}</b>${lackList(lack)}</div>` : ''}
    ${step === 'go' && !lack.length ? '' : `<label>${esc(labelOf(id))}${must(true)}<input class="f" name="text" maxlength="300" autocomplete="off"></label>`}${step === 'undo' ? '' : timeInput(now)}`, K('out.yes.' + step), async d => {
    try { await api.clinic.refStep(c.id, c.version, step, timeOf(d, now), d.get('text') || ''); } catch (e) { return errText(e); }
    toast(K('out.done.' + step)); await load();
  });
}

/* ---------- kontrolė ---------- */
const late = x => !x.rev && x.v.k_data < today(), ctrlState = x => x.rev ? `${K('opts').k_baigtis[x.rev.res]}${x.rev.note ? `: ${x.rev.note}` : ''} (${x.rev.by}, ${when(x.rev.at)})` : '';
function ctrlBox(c, edit) {
  const list = [...(c.data.ctrls || [])].sort((a, b) => !!a.void - !!b.void || (a.v.k_data < b.v.k_data ? 1 : -1));
  return `<section class="box"><div class="row"><h3 class="grow">${k('out.ctrl')}</h3>${edit ? `<button class="b" data-do="addCtrl">${k('out.ctrlAdd')}</button>` : ''}</div>${list.map(x => `<div class="ent${x.void ? ' void' : ''}"><div class="row"><div class="grow"><b>${esc(x.v.k_data)}</b>${!x.void && late(x) ? ` <span class="tag soon">${k('out.late')}</span>` : ''}<div>${esc([x.v.k_kodel, x.v.k_kur].filter(Boolean).join('. '))}</div></div>${edit && !x.void ? `<button class="b${x.rev ? '' : ' p'}" data-do="ctrlDone" data-id="${esc(x.id)}">${k(x.rev ? 'out.resAgain' : 'out.res')}</button>` : ''}</div>${x.rev ? `<p>${esc(ctrlState(x))}</p>` : ''}<p class="mut">${esc(when(x.at))} · ${esc(x.by)} ${voidBtn('ctrl', x, edit)}</p>${voidNote(x)}</div>`).join('') || `<p class="mut" style="margin-top:8px">${k('out.ctrlNone')}</p>`}</section>`;
}
function addCtrl() {
  const c = card, P = c.parts.ctrl, key = newKey();
  form(`${K('out.ctrl')}: ${titleOf(c.data.name, c.unknown_no)}`, `<div class="two">${P.map(f => fieldInput(f)).join('')}</div>`, T('save'), async d => {
    const p = readParts(d, P); if (p.k_data && p.k_data < today()) return K('out.past');
    try { await api.clinic.add(c.id, c.version, 'ctrl', key, new Date(Date.now() + skew).toISOString(), p); } catch (e) { return errText(e, P); }
    toast(K('out.ctrlDone')); await load();
  });
  $('dform').elements.x_k_data.min = today();
}
function ctrlDone(b) {
  const x = b.dataset.visit ? follow.ctrls.find(y => y.id === b.dataset.id) : { ...card.data.ctrls.find(y => y.id === b.dataset.id), visit: card.id, version: card.version, name: card.data.name, unknown_no: card.unknown_no };
  form(`${K('out.res')}: ${titleOf(x.name, x.unknown_no)}`, `<p>${esc([x.v.k_data, x.v.k_kodel].join(', '))}</p>${choice('res', labelOf('k_baigtis'), K('opts').k_baigtis, x.rev?.res, true)}<label>${esc(labelOf('k_pastaba'))}<input class="f" name="note" maxlength="300" autocomplete="off" value="${esc(x.rev?.note)}"></label>`, T('save'), async d => {
    try { await api.clinic.ctrlDone(x.visit, x.version, x.id, d.get('res') || '', d.get('note')); } catch (e) { return errText(e); }
    toast(T('saved')); await load();
  });
}
/* visos misijos kontrolės ir siuntimai */
function drawFollow() {
  const id = st.mission.id, day = today(), open = follow.ctrls.filter(x => !x.rev), groups = [['late', open.filter(x => x.v.k_data < day)], ['now', open.filter(x => x.v.k_data === day)], ['soon', open.filter(x => x.v.k_data > day)]], done = follow.ctrls.filter(x => x.rev).reverse();
  const one = x => `<div class="ent"><div class="row"><div class="grow"><b>${esc(x.v.k_data)}</b> ${patient(x)}<div>${esc([x.v.k_kodel, x.v.k_kur].filter(Boolean).join('. '))}</div></div>${medic() ? `<button class="b${x.rev ? '' : ' p'}" data-do="ctrlDone" data-visit="${esc(x.visit)}" data-id="${esc(x.id)}">${k(x.rev ? 'out.resAgain' : 'out.res')}</button>` : ''}</div>${x.rev ? `<p class="mut">${esc(ctrlState(x))}</p>` : ''}</div>`;
  const box = (name, rows, body) => `<section class="box"><h3>${k('out.groups.' + name)} <span class="mut">${rows.length}</span></h3>${body}</section>`;
  shell(`${back('misijos.html#' + id, st.mission.name)}${drill()}<div class="row head"><h2 class="grow">${k('title')}</h2></div>${pageTabs('kontrole')}
    ${groups.filter(([n, rows]) => rows.length || n === 'now').map(([n, rows]) => box(n, rows, rows.map(one).join('') || `<p class="mut">${k('out.nowNone')}</p>`)).join('')}
    ${follow.nodate.length ? box('nodate', follow.nodate, `<p class="mut" style="margin:-6px 0 10px">${k('out.nodateNote')}</p>${follow.nodate.map(x => `<div class="ent">${patient(x)} <span class="mut">${esc(when(x.at))}</span></div>`).join('')}`) : ''}
    ${box('refs', follow.refs, follow.refs.map(x => `<div class="ent"><b>${esc(x.ref.v.r_kam)}</b>${x.ref.go && !x.ref.got ? ` <span class="tag soon">${k('out.onWay')}</span>` : ''}<div>${patient(x)}</div><p class="mut">${x.ref.got ? k('out.gotBy', { at: when(x.ref.got.at), who: x.ref.got.who }) : x.ref.go ? k('out.wentAt', { at: when(x.ref.go.at), by: x.ref.go.by }) : k('out.notGone')}</p></div>`).join('') || `<p class="mut">${k('out.refsNone')}</p>`)}
    ${done.length ? box('done', done, done.map(one).join('')) : ''}`);
}

/* ---------- pacientui atiduodami lapai ---------- */
const slipName = v => `${v.sl_dalys.map(p => K('opts').sl_dalys[p]).join(', ')} (${LAPAI.langs[v.sl_kalba].toLowerCase()})`;
const slipBox = (c, edit) => `<section class="box"><div class="row"><h3 class="grow">${k('out.slip')}</h3>${edit ? `<button class="b" data-do="addSlip">${k('out.slipAdd')}</button>` : ''}</div>${[...(c.data.slips || [])].reverse().map(x => `<div class="ent${x.void ? ' void' : ''}"><div class="row"><b class="grow">${esc(slipName(x.v))}</b>${x.void ? '' : `<button class="b" data-do="slipPrint" data-id="${esc(x.id)}">${k('out.printAgain')}</button>`}</div><p class="mut">${esc(when(x.at))} · ${esc(x.by)} ${voidBtn('slip', x, edit)}</p>${voidNote(x)}</div>`).join('') || `<p class="mut" style="margin-top:8px">${k('out.slipNone')}</p>`}</section>`;
function addSlip() {
  const c = card, d = c.data, P = c.parts.slip, f = id => P.find(x => x.id === id), key = newKey(), home = [...(d.rx || []), ...(d.given || []).filter(g => !g.v.v_rx)].filter(x => !x.void && x.v.v_kur === 'namo'), bare = home.filter(x => !['v_rytas', 'v_pietus', 'v_vakaras', 'v_naktis'].some(y => x.v[y])).map(x => x.v.v_vaistas), wound = (d.wounds || []).some(x => !x.void);
  const start = ['nuorasas', ...(home.length ? ['vaistai', 'salutinis'] : []), ...(wound ? ['zaizda'] : [])], src = { sl_diagnoze: d.diagnoze, sl_pagalba: d.care, sl_rekomendacijos: d.rekomendacijos }, wrap = (id, body) => `<div class="mdsg" id="s_${id}">${body}</div>`;
  form(`${K('out.slip')}: ${titleOf(d.name, c.unknown_no)}`, `${choice('x_sl_kalba', labelOf('sl_kalba'), LAPAI.langs, 'lt', true)}${manyInput(f('sl_dalys'), start, f('sl_dalys').opts.filter(o => o !== 'vaistai' || home.length))}
    ${wrap('nuorasas', `<h3>${k('out.sum')}</h3><p class="mut">${k('out.sumNote')}</p>${Object.keys(src).map(id => fieldInput(f(id), src[id] ?? '')).join('')}`)}
    ${wrap('vaistai', bare.length ? `<p class="tip warn" style="margin:0">${k('out.bare', { list: bare.join(', ') })}</p>` : '')}
    ${wrap('zaizda', `<h3>${k('out.wound')}</h3><div class="two">${['sl_kartai', 'sl_dienos'].map(id => fieldInput(f(id))).join('')}${fieldInput(f('sl_kuo'))}</div>${manyInput(f('sl_rezimas'), ['sausa'])}${fieldInput(f('sl_zaizda'))}`)}
    ${wrap('kortele', `<p class="tip warn" style="margin:0">${k('out.full')}</p>`)}
    <div id="s_kalba" class="mdsg"><p class="tip warn" style="margin:0">${k('out.translate')}</p><label class="tick"><input type="checkbox" name="x_sl_isversta" value="taip"><span>${esc(labelOf('sl_isversta'))}${must(true)}</span></label></div><p class="mut">${k('out.slipNote')}</p>`, K('out.savePrint'), async x => {
    try { await api.clinic.add(c.id, c.version, 'slip', key, new Date(Date.now() + skew).toISOString(), readParts(x, P)); } catch (e) { return errText(e, P); }
    toast(K('out.slipDone')); await load(); const e = card?.id === c.id && card.data.slips.find(s => s.id === key); if (e) setTimeout(() => printSlip(e));
  }, { wide: true });
  const g = $('dform'), sync = () => {
    const on = [...g.querySelectorAll('[name=x_sl_dalys]:checked')].map(x => x.value); for (const id of ['nuorasas', 'vaistai', 'zaizda', 'kortele']) $('s_' + id).hidden = !on.includes(id);
    $('s_kalba').hidden = g.elements.x_sl_kalba.value === 'lt' || ![...g.querySelectorAll('textarea')].some(x => !x.closest('[hidden]') && x.value.trim());
  };
  g.addEventListener('input', sync); g.addEventListener('change', sync); sync();
}
const sheetTools = () => ({ when: x => LAIKAS.toField(new Date(x), st.mission.tz).replace('T', ' '), team: team.name });
function printSheet(html) { $('sheet').innerHTML = html; window.print(); }
/* visa kortelė spausdinama lietuviškai; pažeidžiamumo ir smurto žymų joje nėra, kad lapas namuose nesukeltų pavojaus */
function fullCard(c) {
  const d = c.data, rows = s => fillable(c.fields, s).map(f => [nameOf(f), valueText(f, d[f.id]) || null]), fixed = ids => ids.map(id => [fixedName(id), fixedText(id, d[id]) || null]);
  const entries = what => live(c, LISTS[what]).map(x => [when(x.at), c.parts[what].filter(f => x.v[f.id] !== undefined && !['v_rx', 'v_patikra', 'v_registre', 'v_be_antro', 'v_antras', 'v_kontr', 'v_skaiciuota'].includes(f.id)).map(f => `${nameOf(f)}: ${partText(f, x.v[f.id])}`).join('; ')]);
  return { title: K('card'), parts: [[K('sec.reg'), [[K('out.no'), c.no], ...fixed(['name', 'age', 'sex', 'why']), ...rows('reg'), [K('arrived'), when(c.arrived)]]], [K('sec.tri'), [...fixed(['triage', 'allergy', 'allergy_text']), ...rows('tri')]], [K('part.doc'), [[labelOf('exam'), d.exam || null], ...rows('doc'), [labelOf('care'), d.care || null]]],
    ...['vital', 'test', 'wound', 'rx', 'given', 'vax', 'fluid', 'birth', 'death'].map(w => [K(['fluid', 'birth', 'death'].includes(w) ? 'life.' + w : w === 'rx' ? 'out.rx' : w === 'given' ? 'out.given' : partTexts(w) + '.title'), entries(w)]), [K('mds.title'), d.mds ? [[K('mds.cond'), d.mds.filter(n => n < 47).map(n => mdsName(n, c.mds)).join('; ')]] : []], [K('out.ctrl'), live(c, 'ctrls').map(x => [x.v.k_data, [x.v.k_kodel, x.v.k_kur].filter(Boolean).join('. ')])], [K('out.ref'), d.ref ? [[labelOf('r_kam'), d.ref.v.r_kam], [labelOf('r_priezastis'), d.ref.v.r_priezastis]] : []]].map(([n, r]) => [n, r.filter(x => x[1])]).filter(([, r]) => r.length) };
}
const printSlip = e => printSheet(LAPAI.slip(card, e, { ...sheetTools(), full: fullCard(card) }));
const refPrint = () => form(K('out.print'), choice('lang', K('out.refSheet'), LAPAI.langs, 'en', true), K('out.printYes'), d => { const lang = d.get('lang'); setTimeout(() => printSheet(LAPAI.ref(card, lang, sheetTools()))); });

/* ---------- gimimai, mirtys, skysčiai ---------- */
const live = (c, key) => (c.data[key] || []).filter(x => !x.void), deathOf = c => live(c, 'deaths')[0];
/* amžius mirties metu: jaunesniam nei metų – mėnesiai ir dienos, jaunesniam nei paros – valandos ir minutės (jei žinomas gimimo laikas) */
function ageAtDeath(c, at) {
  const day = LAIKAS.toField(new Date(at), st.mission.tz).slice(0, 10), born = c.data.gimimo_data, exact = c.data.mother?.born, mins = exact ? Math.floor((new Date(at) - new Date(exact)) / 6e4) : null;
  if (mins !== null && mins >= 0 && mins < 1440) return { h: Math.floor(mins / 60), min: mins % 60 };
  if (!born || born > day) return { y: c.data.age };
  const [y, m, d] = born.split('-').map(Number), [Y, M, D] = day.split('-').map(Number); let months = (Y - y) * 12 + M - m, days = D - d; if (days < 0) { months--; days += new Date(Date.UTC(Y, M - 1, 0)).getUTCDate(); }
  return months >= 12 ? { y: Math.floor(months / 12) } : { m: months, d: days };
}
const lifeEntry = (c, what, x, edit, name, extra = '') => `<div class="ent${x.void ? ' void' : ''}"><div class="row"><b class="grow">${name}</b>${x.void ? '' : `<button class="b" data-do="lifePrint" data-what="${what}" data-id="${esc(x.id)}">${k('life.print.' + what)}</button>`}</div><dl>${c.parts[what].filter(f => x.v[f.id] !== undefined).map(f => `<dt>${esc(nameOf(f))}</dt><dd style="white-space:pre-line">${esc(partText(f, x.v[f.id]))}</dd>`).join('')}</dl>${extra}<p class="mut">${k('life.by', { by: x.by })} ${voidBtn(what, x, edit)}</p>${voidNote(x)}</div>`;
function birthBox(c, edit) {
  return `<section class="box"><div class="row"><h3 class="grow">${k('life.birth')}</h3>${edit ? `<button class="b" data-do="addLife" data-what="birth">${k('life.birthAdd')}</button>` : ''}</div>${(c.data.births || []).map(x => lifeEntry(c, 'birth', x, edit, esc(when(x.at)), x.void || x.v.g_gyvas !== 'taip' ? '' : x.baby ? `<p><a href="#${esc(st.mission.id)}/p/${esc(x.baby.visit)}">${k('life.babyCard', { no: x.baby.no })}</a></p>` : edit ? `<p><button class="b p" data-do="newborn" data-id="${esc(x.id)}">${k('life.newborn')}</button></p>` : '')).join('') || `<p class="mut" style="margin-top:8px">${k('life.birthNone')}</p>`}</section>`;
}
function deathBox(c, edit) {
  return `<section class="box"><div class="row"><h3 class="grow">${k('life.death')}</h3>${edit && !deathOf(c) ? `<button class="b" data-do="addLife" data-what="death">${k('life.deathAdd')}</button>` : ''}</div>${[...(c.data.deaths || [])].reverse().map(x => lifeEntry(c, 'death', x, edit, `${x.v.m_apytiksle === 'taip' ? k('life.about') + ' ' : ''}${esc(when(x.at))}`)).join('') || `<p class="mut" style="margin-top:8px">${k('life.deathNone')}</p>`}</section>`;
}
function addLife(b) {
  const c = card, what = b.dataset.what, P = c.parts[what].filter(f => f.id !== 'm_nestumas' || c.data.sex !== 'vyras' && (c.data.age === null || c.data.age >= 10)), key = newKey(), now = nowField(), birth = what === 'birth', at = f => P.find(x => x.id === f), start = { m_apytiksle: 'ne', g_gyvas: '', m_diagnoze: c.data.diagnoze || '', m_vieta: K('title'), g_vieta: K('title'), g_prieme: access.name };
  const two = ids => `<div class="two">${ids.map(at).filter(Boolean).map(f => fieldInput(f, start[f.id] ?? '')).join('')}</div>`;
  form(`${K(birth ? 'life.birth' : 'life.death')}: ${titleOf(c.data.name, c.unknown_no)}`, birth
    ? `<div class="two"><label>${k('life.birthTime')}${must(true)}<input class="f" type="datetime-local" name="kada" value="${now}" max="${now}"></label></div>${two(['g_gyvas', 'g_lytis', 'g_budas', 'g_svoris'])}<div class="mdsg"><h3>${k('life.apgar')}</h3><div class="two">${['g_apgar1', 'g_apgar5', 'g_apgar10'].map(id => fieldInput(at(id))).join('')}</div><details class="defs"><summary>${k('life.apgarHelp')}</summary><div class="tw"><table class="rt apg"><thead><tr><th scope="col"></th>${[0, 1, 2].map(n => `<th scope="col">${n}</th>`).join('')}</tr></thead><tbody>${K('life.apgarRows').map(([n, ...v]) => `<tr><th scope="row">${esc(n)}</th>${v.map(x => `<td>${esc(x)}</td>`).join('')}</tr>`).join('')}</tbody></table></div></details></div>${two(['g_vieta', 'g_prieme', 'g_vardas', 'pastaba'])}`
    : `<p class="tip" style="margin:0">${k('life.deathNote')}</p>${two(['m_kur'])}<div class="two"><label>${k('life.deathTime')}${must(true)}<input class="f" type="datetime-local" name="kada" value="${now}" max="${now}"></label>${fieldInput(at('m_apytiksle'), 'ne')}</div>${two(['m_vieta', 'm_diagnoze', 'm_priezastis', 'm_nestumas', 'pastaba'])}<p class="mut">${k('part.lock')}</p>`, K(birth ? 'life.birthSave' : 'life.deathSave'), async d => {
    if (!d.get('kada')) return K('missing', { name: K(birth ? 'life.birthTime' : 'life.deathTime').toLowerCase() });
    try { await api.clinic.add(c.id, c.version, what, key, timeOf(d, now), readParts(d, P)); } catch (e) { return errText(e, P); }
    toast(K(birth ? 'life.birthDone' : 'life.deathDone')); await load();
  }, { wide: true });
}
let babyKey = {};
const newborn = b => form(K('life.newbornSure'), `<p>${k('life.newbornText')}</p>`, K('life.newborn'), async () => {
  const c = card, id = b.dataset.id; let visit; babyKey[id] ||= newKey();
  try { visit = await api.clinic.newborn(c.id, c.version, id, babyKey[id]); } catch (e) { return errText(e); }
  dlg.close(); toast(K('life.newbornDone')); location.hash = `${st.mission.id}/p/${visit}`; return true;
});
/* skysčiai: gauta, netekta ir skirtumas */
const FL = { in: ['s_burna', 's_vena', 's_kita'], out: ['s_slapimas', 's_vemimas', 's_ismatos', 's_kiti'] };
const ml = (list, ids) => Math.round(sum(list.map(x => sum(ids.map(id => +x.v[id] || 0))))), signed = n => n > 0 ? '+' + n : String(n).replace('-', '−');
function fluidBox(c, edit) {
  const all = [...(c.data.fluids || [])].sort((a, b) => new Date(b.at) - new Date(a.at)), good = all.filter(x => !x.void), last = good.filter(x => Date.now() + skew - new Date(x.at) < 864e5), ids = [...FL.in, ...FL.out], total = (name, list) => { const a = ml(list, FL.in), b = ml(list, FL.out); return `<div><b>${esc(signed(a - b))} ml</b>${esc(name)}<span class="mut" style="display:block">${k('life.inOut', { a, b })}</span></div>`; };
  const cell = (x, id) => `<td>${x.v[id] === undefined ? '–' : esc(String(x.v[id]).replace('.', ','))}</td>`;
  return `<section class="box"><div class="row"><h3 class="grow">${k('life.fluid')}</h3>${edit ? `<button class="b" data-do="addFluid">${k('life.fluidAdd')}</button>` : ''}</div>${good.length ? `<div class="cnt" style="margin-top:12px">${total(K('life.day'), last)}${good.length > last.length ? total(K('life.allTime'), good) : ''}</div>` : ''}
    ${all.length ? `<div class="tw"><table class="rt vit"><thead><tr><th scope="col">${k('part.time')}</th>${ids.map(id => `<th scope="col">${esc(K('life.cols')[id])}</th>`).join('')}<th scope="col">${k('life.balance')}</th></tr></thead><tbody>${all.map(x => `<tr${x.void ? ' class="void"' : ''}><th scope="row">${esc(when(x.at))}</th>${ids.map(id => cell(x, id)).join('')}<td><b>${esc(signed(ml([x], FL.in) - ml([x], FL.out)))}</b></td></tr><tr class="sub"><td colspan="${ids.length + 2}"><span class="mut">${esc([x.by, x.v.pastaba].filter(Boolean).join(': '))}</span>${x.void ? '<br>' : ''}${voidNote(x)}${voidBtn('fluid', x, edit)}</td></tr>`).join('')}</tbody></table></div>` : `<p class="mut" style="margin-top:8px">${k('life.fluidNone')}</p>`}</section>`;
}
function addFluid() {
  const c = card, P = c.parts.fluid, key = newKey(), now = nowField(), two = ids => `<div class="two">${ids.map(id => fieldInput(P.find(f => f.id === id))).join('')}</div>`;
  form(`${K('life.fluid')}: ${titleOf(c.data.name, c.unknown_no)}`, `<div class="two">${timeInput(now)}</div><div class="mdsg"><h3>${k('life.got')}</h3>${two(FL.in)}</div><div class="mdsg"><h3>${k('life.lost')}</h3>${two(FL.out)}</div>${two(['pastaba'])}<p class="mut">${k('part.lock')}</p>`, T('save'), async d => {
    try { await api.clinic.add(c.id, c.version, 'fluid', key, timeOf(d, now), readParts(d, P)); } catch (e) { return errText(e, P); }
    toast(K('life.fluidDone')); await load();
  }, { wide: true });
}
/* registrai ir pažymos */
function drawLife() {
  const id = st.mission.id, one = (x, text) => `<div class="ent"><b>${esc(when(x.at))}</b> ${patient(x)}<p class="mut">${esc(text)}</p></div>`;
  const box = (name, rows, body, kind) => `<section class="box"><div class="row"><h3 class="grow">${k('life.' + name)} <span class="mut">${rows.length}</span></h3>${kind && rows.length ? `<button class="b" data-do="regPrint" data-what="${kind}">${k('life.printReg')}</button>` : ''}</div>${body}</section>`;
  shell(`${back('misijos.html#' + id, st.mission.name)}${drill()}<div class="row head"><h2 class="grow">${k('title')}</h2></div>${pageTabs('registrai')}
    ${regs.nodeath.length ? box('nodeath', regs.nodeath, `<p class="mut" style="margin:6px 0 10px">${k('life.nodeathNote')}</p>${regs.nodeath.map(x => one(x, '')).join('')}`) : ''}
    ${box('deaths', regs.deaths, regs.deaths.map(x => one(x, [K('opts').m_kur[x.v.m_kur], who(x), x.v.m_priezastis].join(' · '))).join('') || `<p class="mut">${k('life.deathsNone')}</p>`, 'deaths')}
    ${box('births', regs.births, regs.births.map(x => one(x, [K(x.v.g_gyvas === 'taip' ? 'life.live' : 'life.still'), K('opts').g_lytis[x.v.g_lytis].toLowerCase(), x.v.g_svoris && `${x.v.g_svoris.replace('.', ',')} kg`, x.baby?.no].filter(Boolean).join(' · '))).join('') || `<p class="mut">${k('life.birthsNone')}</p>`, 'births')}`);
}
const askLang = (title, note, go) => form(title, `${note ? `<p>${esc(note)}</p>` : ''}${choice('lang', labelOf('sl_kalba'), LAPAI.langs, 'en', true)}`, K('out.printYes'), d => { const lang = d.get('lang'); setTimeout(() => printSheet(go(lang))); });
const lifePrint = b => { const c = card, what = b.dataset.what, e = c.data[LISTS[what]].find(x => x.id === b.dataset.id); askLang(K('life.print.' + what), K('life.notOfficial'), lang => LAPAI[what](c, e, lang, { ...sheetTools(), age: what === 'death' && ageAtDeath(c, e.at) })); };
const regPrint = b => { const kind = b.dataset.what; askLang(K('life.printReg'), '', lang => LAPAI.register(kind, regs[kind], lang, sheetTools())); };

/* ---------- kortelė ---------- */
function drawCard() {
  const c = card, d = c.data, row = (name, v) => `<dt>${esc(name)}</dt><dd${v ? '' : ' class="mut"'}>${esc(v || K('empty'))}</dd>`;
  const fixed = ids => ids.map(id => row(fixedName(id), fixedText(id, d[id]))).join(''), rows = s => fillable(c.fields, s).map(f => row(nameOf(f), valueText(f, d[f.id]))).join('');
  const box = (s, act, body, edit = 'edit') => `<section class="box"><div class="row"><h3 class="grow">${k('sec.' + s)}</h3>${act ? `<button class="b" data-do="${act}" aria-label="${k('edit', { what: K('sec.' + s) })}">${t(edit)}</button>` : ''}</div><dl style="margin-top:12px">${body}</dl></section>`;
  const btn = (act, text, cls = '') => `<button class="b ${cls}" data-do="${act}">${k(text)}</button>`, s = c.status, sorted = c.triage && d.allergy;
  const acts = !c.edit ? '' : [c.medic && s === 'rusiavimas' && btn('triage', 'triage', 'p'), c.medic && s === 'gydytojas' && btn('take', 'take', 'p'), c.medic && s === 'vyksta' && btn('finish', 'finish', 'p') + btn('putBack', 'putBack'), c.medic && s === 'baigtas' && btn('reopen', 'reopen'), ['rusiavimas', 'gydytojas'].includes(s) && btn('leave', 'leave'), s === 'isejo' && btn('cameBack', 'cameBack', 'p')].filter(Boolean).join('');
  shell(`${back('#' + st.mission.id, K('toQueue'))}${drill()}
    <div class="row head"><div class="grow"><h2>${esc(titleOf(d.name, c.unknown_no))}</h2><p class="mut">${esc(c.no)} · ${esc(who(d))}${d.name && c.unknown_no ? ` · ${k('wasUnknown', { n: c.unknown_no })}` : ''}</p></div>${colorTag(c.triage)}</div>
    <section class="box row"><div class="grow"><b style="font-size:20px">${k('status.' + s)}</b><p class="mut">${k('arrived')} ${esc(when(c.arrived))}${['isejo', 'baigtas'].includes(s) ? '' : ` · ${k(s === 'vyksta' ? 'inCare' : 'waits', { t: span(c.since) })}`}</p></div><div class="act">${acts}</div></section>
    ${deathOf(c) ? `<p class="tip warn" style="margin:0"><b>${k('life.died', { at: when(deathOf(c).at) })}</b></p>` : ''}${d.mother ? `<p class="tip" style="margin:0">${k('life.mother')}: <a href="#${esc(st.mission.id)}/p/${esc(d.mother.visit)}">${esc([d.mother.name, d.mother.no].filter(Boolean).join(', '))}</a></p>` : ''}
    ${d.allergy === 'yra' ? `<p class="tip warn" style="margin:0">${k('allergyQ')}: ${esc(d.allergy_text)}</p>` : ''}
    ${c.missing.length ? `<p class="tip warn" style="margin:0">${esc(lackText(c.missing, c.fields))}</p>` : ''}
    ${c.risk && !d.izoliacija ? `<p class="tip warn" style="margin:0">${k('scr.act')}</p>` : ''}
    ${c.medic && d.mds ? mdsBox(c, s === 'baigtas') : ''}
    ${c.medic && (['vyksta', 'baigtas'].includes(s) || d.exam) ? docBox(c, c.edit && ['vyksta', 'baigtas'].includes(s)) : ''}
    ${c.medic ? ['vital', 'test', 'wound'].filter(x => s !== 'rusiavimas' || d[LISTS[x]]).map(x => listBox(c, x, c.edit && s !== 'isejo')).join('') : ''}
    ${c.medic && (s !== 'rusiavimas' || d.rx || d.given) ? medBox(c, c.edit && s !== 'isejo') : ''}${c.medic && (s !== 'rusiavimas' || d.vax) ? listBox(c, 'vax', c.edit && s !== 'isejo') : ''}
    ${c.medic && (['vyksta', 'baigtas'].includes(s) || d.ref || d.ctrls || d.slips || d.births || d.deaths || d.fluids) ? [(d.age === null || d.age < 18 || d.fluids) && fluidBox, (d.sex !== 'vyras' && (d.age === null || d.age >= 10) || d.births) && birthBox, refBox, ctrlBox, slipBox, deathBox].filter(Boolean).map(f => f(c, c.edit && ['vyksta', 'baigtas'].includes(s))).join('') : ''}
    <section class="box"><div class="row"><h3 class="grow">${k('scr.title')}</h3>${c.edit && !['isejo', 'baigtas'].includes(s) ? `<button class="b" data-do="screen" aria-label="${k('edit', { what: K('scr.title') })}">${t('edit')}</button>` : ''}</div><p style="margin-top:8px"${d.scr ? '' : ' class="mut"'}>${esc(scrText(d.scr) || K('empty'))}</p>${d.scr ? `<p class="mut">${esc(when(d.scr.at))} · ${esc(d.scr.by)}</p>` : ''}</section>
    ${c.medic ? box('tri', c.edit && !['rusiavimas', 'isejo', 'baigtas'].includes(s) ? 'triage' : '', sorted || c.triage ? fixed(['triage', 'allergy']) + (d.allergy === 'yra' ? fixed(['allergy_text']) : '') + rows('tri') : `<dd class="mut" style="grid-column:1/-1">${k('noTriage')}</dd>`) : ''}
    ${box('reg', c.edit ? 'editReg' : '', fixed(['name', 'age', 'sex', 'why']) + rows('reg') + fixed(['informed']))}
    <p class="mut">${k('cardVersion', { n: c.template })}</p>
    ${c.log ? `<section class="box"><h3>${k('tabLog')}</h3><p class="mut" style="margin:-6px 0 10px">${k('logNote')}</p>${c.log.map(r => logRow(r, c.fields)).join('')}</section>` : ''}`);
}
function logRow(r, fields) {
  const d = r.detail, role = x => x ? K('role')[x] : K('roleNone');
  let text = K('logs.' + r.action, { ...d, from: role(d.from), to: role(d.to) });
  if (d.status) text += `: „${K('status')[d.status.from]}“ → „${K('status')[d.status.to]}“`;
  const show = (id, v) => { const f = fields.find(f => f.id === id); return (id === 'mds' ? (v || []).map(n => mdsName(n, card?.mds)).join('; ') : id === 'scr' ? scrText(v) : id === 'ref' ? v?.v.r_kam : FIXED[id] ? fixedText(id, v) : valueText(f || {}, v)) || K('empty'); };
  const list = fields && d.fields ? Object.entries(d.fields).map(([id, x]) => `${id === 'mds' ? K('mds.title') : id === 'ref' ? K('out.ref') : labelOf(id, fields)}: ${show(id, x.from)} → ${show(id, x.to)}`) : [];
  return `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(r.by)}</b> ${r.no ? esc(r.no) + ': ' : ''}${esc(text)}${list.length ? `<span class="mut" style="display:block">${list.map(esc).join('<br>')}</span>` : ''}</span></div>`;
}
async function move(to, done) {
  try { await api.clinic.move(card.id, card.version, to); toast(K(done)); } catch (e) { console.warn(e); toast(errText(e)); }
  await load().catch(e => toast(errText(e)));
}

/* ---------- būklė ir baigtis: MDS žymos ---------- */
const MDS = { proc: [30, 31, 32, 33, 34, 35], rel: [44, 45, 46], out: [36, 37, 38, 39, 40, 41, 42], rehab: [43], vul: [47, 48, 49, 50] };
/* set – tą dieną galiojantis eilučių rinkinys; bendros PSO formos 19–22 be pavadinimo nenaudojamos */
const mdsName = (n, set) => set?.kind === 'std' ? (n >= 19 && n <= 22 ? set.extra[n - 19] : K('mds.std')[n] || K('mds.rows')[n]) : K('mds.rows')[n];
const mdsDef = (n, set) => set?.kind === 'std' ? (n >= 19 && n <= 22 ? K('mds.extraDef') : K('mds.stdDefs')[n] || K('mds.defs')[n]) : K('mds.defs')[n];
function mdsBox(c, edit) {
  const has = list => c.data.mds.filter(n => list.includes(n)).map(n => mdsName(n, c.mds)).join('; '), row = (name, v) => v ? `<dt>${esc(name)}</dt><dd>${esc(v)}</dd>` : '';
  return `<section class="box"><div class="row"><h3 class="grow">${k('mds.title')}</h3>${c.edit && edit ? `<button class="b" data-do="finish" aria-label="${k('edit', { what: K('mds.title') })}">${t('edit')}</button>` : ''}</div>
    <dl style="margin-top:12px">${row(K('mds.cond'), has(K('mds.groups').flatMap(g => g[1])))}${['proc', 'rel', 'out', 'rehab', 'vul'].map(x => row(K('mds.' + x).split(',')[0], has(MDS[x]))).join('')}</dl>${c.edit ? '' : `<p class="mut" style="margin-top:10px">${k('mds.vulHidden')}</p>`}</section>`;
}
function finish() {
  /* išvykusiam ar į kontrolę kviečiamam pacientui baigtis pažymima iš anksto, medikas gali pakeisti */
  const guess = card.data.mds ? 0 : deathOf(card) ? { atvezta: 41, klinikoje: 42 }[deathOf(card).v.m_kur] : card.data.ref?.go ? 39 : (card.data.ctrls || []).some(x => !x.void && !x.rev) ? 37 : 0;
  /* grąžinus apsilankymą, kai misijos eilučių rinkinys pakeistas, tas pats numeris gali reikšti kitą ligą, todėl kintamos eilutės žymimos iš naujo */
  const c = card, done = c.status === 'baigtas', on = (c.data.mds || []).filter(n => done || !c.mds.from || ![17, 19, 20, 21, 22].includes(n));
  const used = list => list.filter(n => mdsName(n, c.mds)), pills = (name, list, type, title, note = '', req = false) => `<fieldset class="set all"><legend>${title}${must(req)}${note ? ` <span class="mut">${esc(note)}</span>` : ''}</legend>${used(list).map(n => `<label><input type="${type}" name="${name}" value="${n}"${on.includes(n) || n === guess || !c.data.mds && live(c, 'births').some(x => ({ naturalus: 33, cezaris: 34 })[x.v.g_budas] === n) ? ' checked' : ''}><span>${esc(mdsName(n, c.mds))}</span></label>`).join('')}</fieldset>`;
  form(`${K(done ? 'mds.title' : 'finish')}: ${titleOf(c.data.name, c.unknown_no)}`, `${c.data.exam ? '' : `<p class="tip warn" style="margin:0">${k('part.docEmpty')}</p>`}<p class="mut">${k('mds.note')}</p>
    <details class="defs"><summary>${k('mds.help')}</summary><p class="mut">${k('mds.helpNote')}</p><dl>${used(Object.keys(K('mds.rows')).map(Number)).filter(n => mdsDef(n, c.mds)).map(n => `<dt>${esc(mdsName(n, c.mds))}</dt><dd>${esc(mdsDef(n, c.mds))}</dd>`).join('')}</dl></details>
    <div class="mdsg"><h3>${k('mds.cond')}${must(true)} <span class="mut">${k('mds.condNote')}</span></h3>${K('mds.groups').map(([name, list]) => pills('cond', list, 'checkbox', esc(name))).join('')}</div>
    ${pills('proc', MDS.proc, 'checkbox', k('mds.proc'))}${pills('rel', MDS.rel, 'radio', k('mds.rel'), '', true)}${pills('out', MDS.out, 'radio', k('mds.out'), '', true)}<p class="tip warn" id="outtip" role="status" style="margin:0" hidden></p>${pills('rehab', MDS.rehab, 'checkbox', k('mds.rehab'))}${pills('vul', MDS.vul, 'checkbox', k('mds.vul'), K('mds.vulNote'))}`, done ? T('save') : K('finishSave'), async d => {
    try { await api.clinic.finish(c.id, c.version, ['cond', 'proc', 'rel', 'out', 'rehab', 'vul'].flatMap(n => d.getAll(n).map(Number))); } catch (e) { return errText(e, c.fields); }
    dlg.close(); toast(done ? T('saved') : K('finishDone')); await load(); return true;
  }, { wide: true });
  const sync = () => { const n = +$('dform').elements.out.value, tip = n === 37 && !(c.data.ctrls || []).some(x => !x.void) ? 'out.tipCtrl' : n === 39 && !c.data.ref?.go ? 'out.tipRef' : [41, 42].includes(n) && !deathOf(c) ? 'life.tipDeath' : ''; $('outtip').hidden = !tip; $('outtip').textContent = tip && K(tip); };
  $('dform').addEventListener('change', sync); sync();
}

/* ---------- dienos ataskaita ---------- */
const pageTabs = on => `<nav class="tabs">${[['', 'report.now'], reads() && ['ataskaita', 'report.tab'], ['vaistai', 'med.tab'], ['kontrole', 'out.tab'], ['registrai', 'life.tab']].filter(Boolean).map(([v, name]) => `<a href="#${esc(st.mission.id)}${v && '/' + v}"${v === on ? ' aria-current="page"' : ''}>${k(name)}</a>`).join('')}</nav>`;
/* nelaukiant dienos pabaigos pranešama apie įtariamus tymus, meningitą, stabligę, paralyžių, hemoraginę karštligę ir mirtis */
const TELL = set => [13, 14, 15, 16, ...(set.kind === 'std' ? [17] : []), 41, 42];
const sum = a => a.reduce((x, y) => x + y, 0);
function drawReport() {
  const id = st.mission.id, y = rep.tally, last = rep.approved[0], stale = last && last.hash !== rep.hash, noAge = rep.lack.some(x => x.missing.includes('age')), R = (key, v) => k('report.' + key, v);
  const cols = noAge ? [0, 1, 2, 3, 4, 5] : [0, 1, 2, 3, 4], bySex = s => y.sex[s] || [0, 0, 0, 0, 0, 0], all = Object.values(y.sex), sexes = [...Object.keys(K('report.sexes')), ...(y.sex.nera ? ['nera'] : [])];
  const cells = a => cols.map(i => `<td>${a[i]}</td>`).join('') + `<td><b>${sum(a)}</b></td>`, lines = Object.keys(K('mds.rows')).filter(n => mdsName(n, rep.mds) && zeros || y.rows[n]);
  const three = a => `<td>${a[0]}</td><td>${a[1]}</td>${noAge || rep.event.all[2] ? `<td>${a[2]}</td>` : ''}<td><b>${sum(a)}</b></td>`, dayAll = [0, 1, 2].map(i => sum(Object.values(y.sex).map(a => i === 0 ? a[0] + a[1] : i === 1 ? a[2] + a[3] + a[4] : a[5]))), heads = `<th scope="col">${k('report.under')}</th><th scope="col">${k('report.over')}</th>${noAge || rep.event.all[2] ? `<th scope="col">${k('report.none')}</th>` : ''}<th scope="col">${k('report.sum')}</th>`;
  const tell = TELL(rep.mds).filter(n => y.rows[n]).map(n => `${mdsName(n, rep.mds).toLowerCase()} – ${sum(y.rows[n])}`);
  const act = lead() && (!last || stale) ? `<button class="b p" data-do="approve" ${rep.lack.length ? 'disabled' : ''}>${R(last ? 'again' : 'approve')}</button>` : '';
  shell(`${back('misijos.html#' + id, st.mission.name)}${drill()}<div class="row head"><h2 class="grow">${k('title')}</h2></div>${pageTabs('ataskaita')}
    <p class="tip warn" style="margin:0">${R('draft')}</p>
    <section class="box"><div class="row"><div class="grow"><h3 style="margin:0">${R('title', { date: rep.day })}</h3><p>${last ? R('ok', { by: last.by, at: when(last.at) }) : R('live')}</p></div>${act}</div>
      ${stale ? `<p class="tip warn">${R('changed')}</p>` : ''}
      <label class="dayp">${R('days')}<select class="f" id="repday" data-key="repday">${rep.days.map(x => `<option value="${esc(x.day)}"${x.day === rep.day ? ' selected' : ''}>${R('dayN', { day: x.day, n: x.n })}${x.ok ? `, ${R('dayOk')}` : ''}</option>`).join('')}</select></label>
      ${tell.length ? `<p class="tip warn"><b>${R('tell', { list: tell.join(', ') })}</b></p>` : ''}
      ${rep.lack.length ? `<div class="tip warn"><b>${R('lack')}</b> ${rep.lack.map(x => `<a href="#${esc(id)}/p/${esc(x.id)}">${esc(x.no)}</a> (${x.missing.map(m => esc(fixedName(m).toLowerCase())).join(', ')})`).join(', ')}</div>` : y.total ? `<p class="mut">${R('ready')}</p>` : ''}
      ${rep.inside ? `<p class="mut">${R('inside', { n: rep.inside })}</p>` : ''}${rep.gone ? `<p class="mut">${R('gone', { n: rep.gone })}</p>` : ''}</section>
    <section class="box"><h3>${R('total')} <span class="mut">${y.total}</span></h3>${y.total ? `<div class="tw"><table class="rt"><caption>${R('bySex')}</caption><thead><tr><th scope="col">${R('sex')}</th>${cols.map(i => `<th scope="col">${esc(K('report.ages')[i] || K('report.none'))}</th>`).join('')}<th scope="col">${R('sum')}</th></tr></thead>
      <tbody>${sexes.map(s => `<tr><th scope="row">${s === 'nera' ? R('noSex') : R('sexes.' + s)}</th>${cells(bySex(s))}</tr>`).join('')}<tr class="sum"><th scope="row">${R('sum')}</th>${cells([0, 1, 2, 3, 4, 5].map(i => sum(all.map(a => a[i]))))}</tr></tbody></table></div>` : `<p>${R('empty')}</p>`}</section>
    <section class="box"><div class="row"><h3 class="grow">${R('rowsTitle')}</h3><button class="b t" data-do="zeros" data-key="zeros">${R(zeros ? 'filled' : 'all')}</button></div>
      ${lines.length ? `<table class="rt"><thead><tr><th scope="col">${R('row')}</th><th scope="col">${R('under')}</th><th scope="col">${R('over')}</th>${noAge ? `<th scope="col">${R('none')}</th>` : ''}<th scope="col">${R('sum')}</th></tr></thead><tbody>${lines.map(n => { const a = y.rows[n] || [0, 0, 0]; return `<tr><th scope="row"><span class="mut">${n}</span> ${esc(mdsName(n, rep.mds) || K('mdsSet.row', { n }))}</th><td>${a[0]}</td><td>${a[1]}</td>${noAge ? `<td>${a[2]}</td>` : ''}<td><b>${sum(a)}</b></td></tr>`; }).join('')}</tbody></table>` : `<p>${R('empty')}</p>`}<p class="mut" style="margin-top:12px">${R('rowsNote', { set: K('mdsSet.kinds')[rep.mds.kind].toLowerCase().replace('lemt', 'LEMT').replace('pso', 'PSO') })}</p></section>
    <section class="box"><h3>${R('event')}</h3><p class="mut" style="margin:-6px 0 10px">${R('eventNote')}</p>${[['dayCol', x => x === 'all' ? dayAll : y.rows[x] || [0, 0, 0]], ['eventCol', x => rep.event[x]]].map(([name, get]) => `<table class="rt" style="margin-top:14px"><thead><tr><th scope="col">${R(name)}</th>${heads}</tr></thead><tbody>${['all', '41', '42'].map(x => `<tr><th scope="row">${R('eventRows.' + x)}</th>${three(get(x))}</tr>`).join('')}</tbody></table>`).join('')}</section>
    ${drugDay()}
    ${rep.approved.length ? `<section class="box"><h3>${R('history')}</h3>${rep.approved.map(x => `<div class="li"><span class="mut when">${esc(when(x.at))}</span><span class="grow"><b>${esc(x.by)}</b> ${R('histRow', { n: x.n })}${[[K('report.reason'), x.reason], [K('report.need'), x.note]].filter(([, v]) => v).map(([a, v]) => `<span class="mut" style="display:block;white-space:pre-line">${esc(a)}: ${esc(v)}</span>`).join('')}</span></div>`).join('')}</section>` : ''}`);
}
/* 15 formos punktų laikomi vienu tekstu, po eilutę kiekvienam: „1. Netikėta mirtis: paaiškinimas“ */
const NEED = /^(\d+)\. [^:]+: (.*)$/;
const readNeeds = text => { const res = {}; for (const line of String(text || '').split('\n').filter(Boolean)) { const m = NEED.exec(line), n = m ? +m[1] : 5; res[n] = [res[n], m ? m[2] : line].filter(Boolean).join(' '); } return res; };
const needText = d => Object.entries(K('report.needs')).map(([n, name]) => [n, name, String(d.get('need' + n) || '').trim()]).filter(x => x[2]).map(([n, name, v]) => `${n}. ${name}: ${v}`).join('\n');
function approve() {
  const r = rep, last = r.approved[0], was = readNeeds(last?.note);
  form(K('report.sure', { date: r.day }), `<p>${k('report.sureText', { n: r.tally.total })}</p>${r.day === r.today ? `<p class="tip warn" style="margin:0">${k('report.notOver')}</p>` : ''}
    <div class="mdsg"><h3>${k('report.need')}</h3><p class="mut" style="margin:0">${k('report.needAsk')} ${k('report.needNote')}</p>${K('report.needGroups').map(([name, list], i) => `<details class="defs"${i === 0 || list.some(n => was[n]) ? ' open' : ''}><summary>${esc(name)}</summary><div class="two">${list.map(n => `<label>${n}. ${esc(K('report.needs')[n])}<input class="f" name="need${n}" maxlength="400" autocomplete="off" value="${esc(was[n])}"></label>`).join('')}</div></details>`).join('')}</div>
    ${last ? `<label>${k('report.reason')}${must(true)}<input class="f" name="reason" maxlength="300" autocomplete="off"></label>` : ''}`, K('report.yes'), async d => {
    try { await api.clinic.approve(st.mission.id, r.day, r.hash, needText(d), d.get('reason') || ''); } catch (e) { return errText(e); }
    toast(K('report.done')); await load();
  }, { wide: true });
}

/* ---------- nustatymai ---------- */
function drawSettings(view) {
  const id = st.mission.id, tabs = [lead() && ['laukai', 'tabFields'], lead() && ['eilutes', 'mdsSet.tab'], ['komanda', 'tabStaff'], ['zurnalas', 'tabLog']].filter(Boolean);
  if (['laukai', 'eilutes'].includes(view) && !lead()) view = 'komanda';
  shell(`${back('#' + id, K('toQueue'))}${drill()}<div class="head"><h2>${k('settings')}</h2></div>
    <nav class="tabs">${tabs.map(([v, name]) => `<a href="#${esc(id)}/${v}"${v === view ? ' aria-current="page"' : ''}>${k(name)}</a>`).join('')}</nav>
    ${view === 'laukai' ? fieldsBox() : view === 'eilutes' ? mdsSetBox() : view === 'komanda' ? staffBox() : logBox()}`);
}
/* ataskaitos eilučių rinkinys */
const setName = s => K('mdsSet.kinds')[s.kind] + (s.extra.some(Boolean) ? ` (${s.extra.map((x, i) => x && `${19 + i} – ${x}`).filter(Boolean).join(', ')})` : '');
const mdsSetBox = () => `<section class="box"><div class="row"><h3 class="grow">${k('mdsSet.tab')}</h3><button class="b" data-do="mdsSet">${t('edit')}</button></div><p style="margin-top:12px">${k('mdsSet.note')}</p><p style="margin-top:12px"><b>${k('mdsSet.now', { name: setName(st.mds.now) })}</b>${st.mds.next ? `<br>${k('mdsSet.next', { date: st.mds.next.from, name: setName(st.mds.next) })}` : ''}</p>
  <dl style="margin:14px 0">${Object.keys(K('mdsSet.kinds')).map(x => `<dt>${k('mdsSet.kinds.' + x)}</dt><dd>${k('mdsSet.kindNote.' + x)}</dd>`).join('')}</dl></section>`;
function mdsSet() {
  const s = st.mds.next || st.mds.now;
  form(K('mdsSet.sure'), `${choice('kind', K('mdsSet.kind'), K('mdsSet.kinds'), s.kind, true)}<div class="two" id="exbox"${s.kind === 'std' ? '' : ' hidden'}>${[0, 1, 2, 3].map(i => `<label>${k('mdsSet.row', { n: 19 + i })}<input class="f" name="ex${i}" maxlength="60" autocomplete="off" placeholder="${k('mdsSet.hint')}" value="${esc(s.extra[i])}"></label>`).join('')}</div><p class="mut">${k('mdsSet.sureText')}</p>`, K('mdsSet.yes'), async d => {
    let from; try { from = await api.clinic.mds(st.mission.id, d.get('kind'), [0, 1, 2, 3].map(i => d.get('ex' + i))); } catch (e) { return errText(e); }
    toast(K('mdsSet.done', { date: from })); await load();
  });
  $('dform').addEventListener('change', () => { $('exbox').hidden = $('dform').elements.kind.value !== 'std'; });
}
const nowFields = () => draft || st.template.fields;
function fieldsBox() {
  const tpl = st.template, list = nowFields().filter(f => f.sec === sec);
  const tick = (f, key, off) => `<label class="tick"><input type="checkbox" data-set="${key}" data-id="${esc(f.id || f.tmp)}" data-key="${key}${esc(f.id || f.tmp)}" ${f[key] ? 'checked' : ''} ${off ? 'disabled' : ''} aria-label="${esc(nameOf(f))}: ${k(key === 'on' ? 'shown' : 'req')}"><span>${k(key === 'on' ? 'shown' : 'req')}</span></label>`;
  return `<section class="box"><h3>${k('tabFields')}</h3><p>${k('fieldsNote')}</p><p class="mut">${k('fieldsVersion', { n: tpl.version, date: when(tpl.at), by: tpl.by })}</p>
    <div class="set" role="group" style="margin:18px 0 14px">${SECS.map(s => `<label><input type="radio" name="sec" value="${s}" data-key="s${s}" ${s === sec ? 'checked' : ''}><span>${k('sec.' + s)}</span></label>`).join('')}</div>
    <p class="mut" style="margin-bottom:10px">${k('always', { list: K('fixed')[sec] })}${FILLED.includes(sec) ? '' : ' ' + k('laterSec')}</p>
    ${list.map((f, i) => { const id = esc(f.id || f.tmp), own = !!f.name; return `<div class="fl${f.on ? '' : ' off'}"><div><b>${esc(nameOf(f))}</b> <span class="mut">${esc(K('types')[f.type])}${own ? ', ' + k('own') : ''}${f.id === BORN ? ', ' + k('byAge') : ''}</span>${own ? ` <button class="b t" data-do="field" data-id="${id}" aria-label="${t('edit')}: ${esc(f.name)}">${t('edit')}</button>` : ''}</div>${tick(f, 'on')}${tick(f, 'req', !f.on || f.type === 'block')}
      <div class="mv"><button class="b" data-do="up" data-id="${id}" data-key="u${id}" aria-label="${esc(nameOf(f))}: ${k('up')}" ${i ? '' : 'disabled'}>↑</button><button class="b" data-do="down" data-id="${id}" data-key="d${id}" aria-label="${esc(nameOf(f))}: ${k('down')}" ${i < list.length - 1 ? '' : 'disabled'}>↓</button></div></div>`; }).join('')}
    <p style="margin-top:14px"><button class="b" data-do="field">${k('addField')}</button></p></section>
    ${draft ? `<div class="savebar" role="status"><b class="grow">${k('changed')}</b><button class="b" data-do="undo">${k('undo')}</button><button class="b p" data-do="saveFields">${k('saveFields')}</button></div>` : ''}`;
}
const same = (f, id) => (f.id || f.tmp) === id;
/* pakeitimai kaupiami naršyklėje, kol paspaudžiama „Išsaugoti laukus“ */
function change(run) { const next = structuredClone(nowFields()); draft = run(next) || next; if (JSON.stringify(draft) === JSON.stringify(st.template.fields)) draft = null; draw(); }
const setField = (id, key, on) => change(list => { const f = list.find(f => same(f, id)); f[key] = on; if (!f.on) f.req = false; });
const shift = (id, by) => change(list => { const mine = list.filter(f => f.sec === sec), i = mine.findIndex(f => same(f, id)), a = list.indexOf(mine[i]), b = list.indexOf(mine[i + by]); [list[a], list[b]] = [list[b], list[a]]; });
function editField(id) {
  const f = id && nowFields().find(f => same(f, id)), types = ['text', 'area', 'num', 'date', 'yn', 'pick'];
  form(f ? f.name : K('addField'), `<label>${k('fieldName')}<input class="f" name="name" maxlength="80" autocomplete="off" value="${esc(f?.name)}"></label>
    ${f ? '' : choice('type', K('fieldType'), Object.fromEntries(types.map(x => [x, K('types')[x]])), 'text')}<label id="optbox" ${f?.type === 'pick' ? '' : 'hidden'}>${k('fieldOpts')}<textarea class="f" name="opts" rows="4" maxlength="1800">${esc(f?.opts?.join('\n'))}</textarea></label>
    ${f ? `<button type="button" class="b t bad" data-do="unfield" data-id="${esc(id)}" style="justify-self:start">${k('removeField')}</button>` : ''}`, T('done'), async d => {
    const name = d.get('name').trim(), type = f?.type || d.get('type'), opts = [...new Set(d.get('opts').split('\n').map(x => x.trim()).filter(Boolean))];
    if (!name) return K('missing', { name: K('fieldName').toLowerCase() });
    if (type === 'pick' && (opts.length < 2 || opts.length > 20)) return K('errors.bad_opts');
    change(list => { if (f) Object.assign(list.find(x => same(x, id)), { name }, type === 'pick' ? { opts } : {}); else list.push({ tmp: 'n' + newKey(), sec, type, name, ...(type === 'pick' ? { opts } : {}), on: true, req: false }); });
  });
  if (!f) $('dform').addEventListener('change', () => { $('optbox').hidden = $('dform').elements.type.value !== 'pick'; });
}
function saveFields() {
  form(K('fieldsSure'), `<p>${k('fieldsSureText')}</p>`, K('fieldsYes'), async () => {
    try { await api.clinic.fields(st.mission.id, st.template.version, draft.map(({ tmp, ...f }) => f)); } catch (e) { return errText(e, draft); }
    draft = null; toast(T('saved')); await load();
  });
}
function staffBox() {
  const order = { vadovas: 0, valdymas: 1, medikas: 2, registracija: 3 }, list = [...st.people].sort((a, b) => (order[a.role] ?? 4) - (order[b.role] ?? 4));
  return `<section class="box"><h3>${k('tabStaff')}</h3><p>${k('staffNote')}${st.admin ? '' : ' ' + k('staffLead')}</p><dl style="margin:14px 0">${Object.keys(K('role')).map(r => `<dt>${k('role.' + r)}</dt><dd>${k('roleNote.' + r)}</dd>`).join('')}</dl>
    ${list.map(p => `<div class="li staff"><b class="grow">${esc(p.name)}</b><select class="f" data-staff="${esc(p.id)}" data-key="p${esc(p.id)}" aria-label="${esc(p.name)}" ${!st.admin && p.role === 'vadovas' ? 'disabled' : ''}><option value="">${k('roleNone')}</option>${Object.keys(K('role')).filter(r => st.admin || r !== 'vadovas' || p.role === r).map(r => `<option value="${r}"${r === p.role ? ' selected' : ''}>${k('role.' + r)}</option>`).join('')}</select></div>`).join('')}</section>`;
}
function setStaff(id, to) {
  const p = st.people.find(p => p.id === id), name = r => r ? K('role')[r] : K('roleNone');
  draw();
  form(K('roleSure'), `<p>${k('roleText', { name: p.name, from: name(p.role), to: name(to) })}</p>${to ? `<p class="tip" style="margin:0">${k('role.' + to)}: ${k('roleNote.' + to)}</p>` : ''}`, K('roleYes'), async () => {
    try { await api.clinic.staff(st.mission.id, id, p.role, to || null); } catch (e) { return errText(e); }
    toast(T('saved')); await load();
  });
}
const logBox = () => `<section class="box"><h3>${k('tabLog')}</h3><p class="mut" style="margin:-6px 0 10px">${k(lead() ? 'logNote' : 'logAdmin')}</p>${!hist ? `<p class="mut">${t('loading')}</p>` : hist.map(r => logRow(r)).join('') || `<p>${k('logNone')}</p>`}</section>`;

function openClinic() {
  form(K('open'), `<label>${k('code')}<input class="f" name="code" maxlength="3" autocomplete="off" autocapitalize="characters" style="text-transform:uppercase"><span class="mut">${k('codeNote', { no: 'LTP-261225-001' })}</span></label>
    <label>${k('lead')}<select class="f" name="lead"><option value="">${k('pickNone')}</option>${st.people.map(p => `<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('')}</select><span class="mut">${k('leadNote')}</span></label>`, K('open'), async d => {
    if (!d.get('lead')) return K('missing', { name: K('lead').toLowerCase() });
    try { await api.clinic.open(st.mission.id, d.get('code'), d.get('lead')); } catch (e) { return errText(e); }
    toast(K('opened')); await load();
  });
}

/* ---------- dialogai ---------- */
/* alt – antras išsaugojimo mygtukas, apie jį go sužino antru argumentu.
   go grąžina klaidos tekstą, true (langu jau pasirūpinta) arba nieko (langas užsidaro) */
function form(title, body, button, go, { wide = false, alt = '', cancel = '' } = {}) {
  dlg.className = wide ? 'wide' : '';
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:16px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${esc(cancel || T('cancel'))}</button>${alt ? `<button type="button" class="b" id="dalt">${esc(alt)}</button>` : ''}<button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  dlg.dataset.dirty = ''; if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0;
  $('dform').querySelector('input,textarea,select,button')?.focus();
  $('dform').oninput = () => { dlg.dataset.dirty = '1'; };
  let second = false; if (alt) $('dalt').onclick = () => { second = true; $('dform').requestSubmit(); };
  $('dform').onsubmit = async e => {
    e.preventDefault(); const lock = on => { for (const b of [$('dsend'), $('dalt')]) if (b) b.disabled = on; }, err = $('derr'), only = second; second = false; if ($('dsend').disabled) return; lock(true); err.hidden = true;
    let r; try { r = await go(new FormData(e.target), only); } catch (x) { console.warn(x); r = errText(x); }
    if (r === true) return;
    if (r) { lock(false); err.textContent = r; err.hidden = false; err.scrollIntoView({ block: 'nearest' }); } else dlg.close();
  };
}
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* „Esc“ netyčia neišmeta užpildytos kortelės */
dlg.addEventListener('cancel', e => { if (dlg.classList.contains('wide') && dlg.dataset.dirty) { e.preventDefault(); const err = $('derr'); err.textContent = K('unsaved'); err.hidden = false; } });

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  addLife, newborn, addFluid, lifePrint, regPrint,
  start, out: () => api.signOut(), close: () => dlg.close(), open: openClinic, register: () => register(), urgent, editReg, triage: () => editTriage(),
  take: () => move('vyksta', 'takeDone'), putBack: () => move('gydytojas', 'putBackDone'), cameBack: () => move('grizo', 'cameBackDone'),
  leave: () => form(K('leaveSure'), `<p>${k('leaveText', { no: card.no })}</p>`, K('leaveYes'), () => move('isejo', 'leaveDone')),
  screen, editDoc, addEntry, voidEntry, addRx: () => medForm('rx'), addVax: () => medForm('vax'), editRef, refGo: () => refStep('go'), refGot: () => refStep('got'), refUndo: () => refStep('undo'), refPrint, addCtrl, ctrlDone, addSlip, slipPrint: b => printSlip(card.data.slips.find(x => x.id === b.dataset.id)), give: b => medForm('given', b.dataset.id), checkDrug, finish, approve, mdsSet, zeros: () => { zeros = !zeros; draw(); }, reopen: () => form(K('reopenSure'), `<p>${k('reopenText', { no: card.no })}</p>`, K('reopenYes'), () => move('vyksta', 'reopenDone')),
  field: b => editField(b.dataset.id), unfield: b => { dlg.close(); change(list => list.filter(f => !same(f, b.dataset.id))); },
  up: b => shift(b.dataset.id, -1), down: b => shift(b.dataset.id, 1), undo: () => { draft = null; draw(); }, saveFields,
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('change', e => {
  const x = e.target;
  if (x.dataset.set) setField(x.dataset.id, x.dataset.set, x.checked);
  else if (x.dataset.staff) setStaff(x.dataset.staff, x.value);
  else if (x.id === 'repday') location.hash = `${st.mission.id}/ataskaita/${x.value}`;
  else if (x.name === 'sec' && !dlg.contains(x)) { sec = x.value; draw(); }
});
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; if (dlg.open) dlg.close(); scrollTo(0, 0); load().catch(failed); });
addEventListener('beforeunload', e => { if (draft || (dlg.open && dlg.dataset.dirty)) e.preventDefault(); });
addEventListener('focus', quiet); addEventListener('online', quiet); setInterval(quiet, 20000);
start();
})();
