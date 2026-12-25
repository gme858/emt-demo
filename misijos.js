/* Misijos: sąrašas, misijos langas su etapais, žurnalas.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, M = 'mis';
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), m = (key, v) => t('mis.' + key, v);
const errT = e => T('errors.' + e?.code) || T('errors.other');
const when = x => new Date(x).toLocaleString('lt-LT', { dateStyle: 'short', timeStyle: 'short' });
const stageName = s => T('mis.stages')[s]?.[0] || s;

let access = null, team = null, stages = [], list = [], log = [], logOf = '';
const isAdmin = () => team.levels[M] === 3, open1 = () => list.find(x => x.id === location.hash.slice(1));

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

/* ---------- paleidimas ---------- */
async function start() {
  try {
    /* prisijungiama, slaptažodis ir telefono kodas tvarkomi pradžios lange */
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !APLIKACIJOS(team).some(a => a.id === M)) return location.replace('app');
    if (window.TEKSTAI[team.lang]) window.TKalba = document.documentElement.lang = team.lang;
    stages = await api.missions.stages(); await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}
async function load() {
  list = await api.missions.list(team.id);
  const x = open1(), rows = x ? await api.missions.log(x.id) : [];
  if (open1() !== x) return;
  log = rows; logOf = x?.id || ''; draw();
}
/* grįžus į langą parodomi kitų žmonių pakeitimai; atidarytas dialogas netrikdomas */
const quiet = () => { if (team && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- langai ---------- */
function shell(body) {
  const link = (href, name, on) => `<a href="${esc(href)}"${on ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${link('app', T('home'))}${link('app#darbai', T('work'))}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === M)).join('')}</nav></div></div>
    <h1>${m('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
const at = x => stages.indexOf(x.stage), state = (x, i) => i < at(x) ? 'was' : i === at(x) ? 'now' : '';
const stageOf = x => m('stageOf', { n: at(x) + 1, all: stages.length, name: stageName(x.stage) });

function draw() {
  const x = open1();
  if (x) return drawMission(x);
  shell(`<div class="row head"><h2 class="grow">${m('all')}</h2>${isAdmin() ? `<button class="b p" data-do="create">${m('create')}</button>` : ''}</div>
    ${location.hash.length > 1 ? `<p class="tip warn">${m('gone')}</p>` : ''}
    ${list.length ? `<div class="ms">${list.map(x => `<a class="m" href="#${esc(x.id)}"><span>${x.kind === 'pratybos' ? `<span class="tag">${m('drill')}</span> ` : ''}<b>${esc(x.name)}</b><span class="mut">${esc([x.country, x.place, x.notified_on].filter(Boolean).join(' · '))}</span></span>
      <span>${stageOf(x)}<span class="bar" aria-hidden="true">${stages.map((_, i) => `<i class="${state(x, i)}"></i>`).join('')}</span></span></a>`).join('')}</div>`
      : `<p class="box">${isAdmin() ? m('noneAdmin') : `${m('none')} ${m('noneSee')}`}</p>`}`);
}
function drawMission(x) {
  const edit = x.level >= 2, row = (name, value, none) => `<dt>${esc(name)}</dt><dd${value ? '' : ' class="mut"'}>${esc(value || none)}</dd>`;
  shell(`<a class="back" href="#">← ${m('all')}</a>
    ${x.kind === 'pratybos' ? `<p class="drill"><b>${m('drill')}.</b> ${m('drillNote')}</p>` : ''}
    <div class="row head"><h2 class="grow">${esc(x.name)}</h2>${edit ? `<button class="b" data-do="edit">${t('edit')}</button>` : ''}</div>
    <section class="box"><ol class="st">${stages.map((s, i) => `<li class="${state(x, i)}"${s === x.stage ? ' aria-current="step"' : ''}><span>${i + 1}</span>${esc(stageName(s))}</li>`).join('')}</ol>
      <div class="row cur"><div class="grow"><span class="mut">${m('now')}</span><h3>${esc(stageName(x.stage))}</h3><p>${esc(T('mis.stages')[x.stage]?.[1])}</p><p class="mut">${m('building')}</p></div>${edit ? `<button class="b p" data-do="stage">${m('changeStage')}</button>` : ''}</div></section>
    <section class="box"><h3>${m('about')}</h3><dl>${row(T('mis.country'), x.country)}${row(T('mis.place'), x.place, T('mis.noPlace'))}${row(T('mis.notified'), x.notified_on)}${row(T('mis.situation'), x.situation, T('mis.noSituation'))}</dl></section>
    <section class="box"><h3>${m('log')}</h3><p class="mut" style="margin:-6px 0 10px">${m('logNote')}</p>${logOf === x.id ? log.map(r => `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(r.by_name)}</b> ${esc(logText(r))}</span></div>`).join('') : `<p class="mut">${t('loading')}</p>`}</section>`);
}
function logText({ action, detail: d }) {
  return T('mis.logs.' + action, { from: stageName(d.from), to: stageName(d.to), what: action === 'edited' ? Object.keys(d).map(k => {
    const change = k === 'situation' ? '' : ` „${d[k].from || T('empty')}“ → „${d[k].to || T('empty')}“`; return T('mis.fields')[k] + change;
  }).join(', ') : '' });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą, true (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0;
  $('dform').querySelector('input:checked,input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    if (r === true) return;
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const today = () => new Date().toLocaleDateString('sv-SE');
function editMission(x) {
  const f = (name, label, type, more = '') => `<label>${esc(label)}<input class="f" name="${name}" type="${type}" ${more} value="${esc(x ? x[name] : name === 'notified_on' ? today() : '')}"></label>`;
  form(x ? T('edit') : T('mis.create'), `${x ? '' : `<fieldset class="pick"><legend>${m('kind')} <span class="mut">${m('kindNote')}</span></legend>${Object.entries(T('mis.kinds')).map(([k, name], i) => `<label><input type="radio" name="kind" value="${k}" ${i ? '' : 'checked'}>${esc(name)}</label>`).join('')}</fieldset>`}
    ${f('name', T('mis.name'), 'text', 'maxlength="120" autocomplete="off"')}${f('country', T('mis.country'), 'text', 'maxlength="100" autocomplete="off"')}${f('place', T('mis.place'), 'text', 'maxlength="200" autocomplete="off"')}${f('notified_on', T('mis.notified'), 'date')}
    <label>${m('situation')}<textarea class="f" name="situation" maxlength="4000" rows="4">${esc(x?.situation)}</textarea></label>`, x ? T('save') : T('create'), async data => {
    const v = Object.fromEntries(data);
    if (!v.name.trim() || !v.country.trim() || !v.notified_on) return T('errors.bad_mission');
    if (x) await api.missions.edit(x.id, x.version, v);
    else { const id = await api.missions.create(team.id, v); history.pushState(null, '', '#' + id); scrollTo(0, 0); }
    toast(T('saved')); await load();
  });
}
/* pirmiausia pasirenkamas etapas, tada perklausiama */
function changeStage(x) {
  const now = at(x);
  form(T('mis.pickStage'), `<fieldset class="pick">${stages.map((s, i) => i === now ? '' : `<label><input type="radio" name="to" value="${s}" ${i === Math.min(now + 1, stages.length - 1) || (now === stages.length - 1 && i === now - 1) ? 'checked' : ''}>${i + 1}. ${esc(stageName(s))}${i === now + 1 ? `<span class="mut">${m('next')}</span>` : ''}</label>`).join('')}</fieldset>`, T('mis.next2'), async data => {
    const to = data.get('to'), i = stages.indexOf(to), skipped = stages.slice(now + 1, i).map(stageName);
    form(T('mis.sure'), `<p>${m('sureText', { name: x.name, from: stageName(x.stage), to: stageName(to) })}</p>${i < now ? `<p class="tip warn">${m('sureBack')}</p>` : skipped.length ? `<p class="tip warn">${m('sureSkip', { list: skipped.join(', ') })}</p>` : ''}`, T('mis.yes'), async () => {
      await api.missions.stage(x.id, x.stage, to); toast(T('mis.stageDone')); await load();
    });
    return true;
  });
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), create: () => editMission(), edit: () => editMission(open1()), stage: () => changeStage(open1()),
  menu: b => { const e = b.parentElement, on = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!team) return; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
