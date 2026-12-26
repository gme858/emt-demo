/* LEMTis pradžios langas: prisijungimas, aplikacijos, „Mano darbai“, administravimas.
   Teises tikrina duomenų bazė; šis langas tik parodo, ką ji leidžia. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
/* t – tekstas į HTML, reikšmės visada apsaugomos */
const t = (key, v = {}) => esc(T(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const when = x => new Date(x).toLocaleString('lt-LT', { dateStyle: 'short', timeStyle: 'short' });
const modName = id => (T('modules')[id] || T('parts')[id])?.[0] || id, LEVELS = T('levels');
/* teisė, kuri turi tik du lygius: nemato ir mato */
/* bendrus dokumentus skaito visi, todėl lygio „Mato“ ten nėra (null) */
const levelsOf = m => ['svk', 'kvs'].includes(m) ? LEVELS.slice(0, 2) : m === 'bib' ? [LEVELS[1], null, LEVELS[2], LEVELS[3]] : LEVELS;

let access = null, team = null, notices = [], people = [], items = [], picked = '', logRows = [], logMore = false, badge = null, profile = null;

/* biudžeto nuorodos, išsaugotos iki pradžios lango atsiradimo */
if (['#apzvalga', '#planas', '#prekes', '#istorija'].includes(location.hash)) return location.replace('biudzetas.html' + location.hash);


let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

/* ---------- prisijungimas ---------- */
const field = (id, label, type, more = '') => `<label>${esc(label)}<input class="f" id="${id}" type="${type}" ${more}></label>`;
const userField = () => field('user', T('username'), 'text', 'autocomplete="username" autocapitalize="none" spellcheck="false"');
const codeField = () => `<label>${t('code')}<input class="f code" id="code" inputmode="numeric" autocomplete="one-time-code" maxlength="7"></label>`;
/* go grąžina klaidos tekstą arba nieko */
function card(html, button, go, after = '', focus = true) {
  $('app').innerHTML = `<main class="login"><div>${html[0]}<form id="form" novalidate>${html[1]}<p class="err" id="err" role="alert" hidden></p><button class="b p" id="send">${esc(button)}</button></form>${after}</div></main>`;
  const form = $('form'), send = $('send'), err = $('err');
  form.onsubmit = async e => {
    e.preventDefault(); send.disabled = true; err.hidden = true;
    let text; try { text = await go(); } catch (x) { console.warn(x); text = errT(x); }
    send.disabled = false; if (text) { err.textContent = text; err.hidden = false; }
  };
  if (focus) form.querySelector('input').focus();
}
const outButton = `<button class="b t" data-do="out">${t('back')}</button>`;

function drawLogin() {
  if (location.hash === '#pradzia') return card([`<h1 class="s">${t('setupTitle')}</h1><p>${t('setupText')}</p>`,
    field('setup', T('setupCode'), 'text', 'autocomplete="off" spellcheck="false"') + field('name', T('fullName'), 'text', 'autocomplete="name"') + userField() + field('pw', T('newPassword'), 'password', 'autocomplete="new-password"')], T('create'), async () => {
    const pw = $('pw').value, r = await api.team('setup', { code: $('setup').value.trim(), name: $('name').value, username: $('user').value, password: pw });
    await api.signIn(r.username, pw); history.replaceState(null, '', location.pathname); await start();
  });
  card([`<div><h1>${t('system')}</h1><p>${t('systemAbout')}</p></div>`, userField() + field('pw', T('password'), 'password', 'autocomplete="current-password"')], T('signIn'), async () => {
    if (!$('user').value.trim() || !$('pw').value) return T('fillLogin');
    await api.signIn($('user').value, $('pw').value); await start();
  }, `<p>${t('accountHelp')}</p><div class="langs" role="group" aria-label="${t('lang.title')}">${Object.entries(KALBA.NAMES).map(([k, n]) => `<button class="b t" lang="${k}" data-do="langPick" data-id="${k}"${k === KALBA.now ? ' aria-current="true"' : ''}>${n}</button>`).join('')}</div>`);
}
function drawFirstPassword() {
  card([`<h1 class="s">${t('firstTitle')}</h1><p>${t('firstText', { name: access.name })}</p>`, field('pw', T('newPassword'), 'password', 'autocomplete="new-password"') + field('pw2', T('repeat'), 'password', 'autocomplete="new-password"')], T('save'), async () => {
    const bad = badPassword(); if (bad) return bad;
    await api.password($('pw').value); await start();
  }, outButton);
}
const badPassword = () => $('pw').value.length < 10 ? T('pwShort') : $('pw').value !== $('pw2').value ? T('pwDiffer') : '';
const readCode = () => $('code').value.replace(/\s/g, '');
function drawCode() {
  card([`<h1 class="s">${t('codeTitle')}</h1><p>${t('codeText')}</p>`, codeField()], T('confirm'), async () => { await api.code.verify(readCode()); await start(); }, `<p>${t('codeLost')}</p>${outButton}`);
}
async function drawEnroll() {
  const f = await api.code.enroll('LEMTis' + (window.EMT_CONFIG.demo ? ' DEMO' : ''));
  card([`<h1 class="s">${t('enrollTitle')}</h1><p>${t('enrollText')}</p><ol><li>${t('enroll1')}</li><li>${t('enroll2')}<img src="${esc(f.qr)}" alt="${t('qrAlt')}"><br>${t('enrollKey')}<span class="key">${esc(f.key)}</span></li><li>${t('enroll3')}</li></ol>`, codeField()], T('confirm'),
    async () => { await api.code.verify(readCode(), f.id); await start(); }, outButton, false);
}
function drawOff() { $('app').innerHTML = `<main class="login"><div><h1 class="s">${t('offTitle')}</h1><p>${t('offText')}</p><button class="b p" data-do="out">${t('signOut')}</button></div></main>`; }

/* ---------- paleidimas ---------- */
let again = 0, missions = [], trips = [], courses = [], calls = [];
/* kuriai komandai padedama šiame skirtuke. Teisę tikrina duomenų bazė: pasibaigus ar nutraukus pagalbą, komandos sąraše nebėra ir grįžtama į savo */
const HELP = 'lemtis-pagalba';
let helpTimer = 0;
function pickTeam() {
  const id = sessionStorage.getItem(HELP), h = id && access.helping?.find(x => x.id === id);
  clearTimeout(helpTimer);
  if (h) { helpTimer = setTimeout(() => refresh(), Math.max(0, new Date(h.until) - Date.now()) + 2000); return team = { ...h, sys: true, levels: {}, items: [], helper: true }; }
  if (id) { sessionStorage.removeItem(HELP); toast(T('apl.over')); }
  /* platformos administratorius gali ir nebūti nė vienoje komandoje: tada jam lieka tik langas „Aplinkos“ */
  team = access.teams[0] || (access.platform ? { id: '', name: '', levels: {}, items: [], none: true } : null);
}
/* padedant kitai komandai arba neturint savos, modulių langai nerodomi */
const foreign = () => team.helper || team.none, frozen = () => !!team.state && team.state !== 'active';
function goTeam(id) { if (id) sessionStorage.setItem(HELP, id); else sessionStorage.removeItem(HELP); picked = ''; people = []; items = []; home = null; work = null; boxes = null; switches = null; location.hash = id ? 'administravimas' : 'aplinkos'; start(); }
async function start() {
  clearTimeout(again);
  try {
    if (!await api.session()) return drawLogin();
    if (await api.code.state() === 'ask') return drawCode();
    access = await api.access();
    if (!access) { await api.signOut(); return; }
    if (access.must_change) return drawFirstPassword();
    if (access.need_code) return await drawEnroll();
    pickTeam();
    /* svečias komandos neturi: jo vieta – savo mokymų puslapis */
    if (!team) return await api.guest.mine().catch(e => (console.warn(e), null)) ? location.replace('svecias') : drawOff();
    /* prisijungus iš projekto eigos lango, grįžtama į jį */
    if (location.hash === '#d4shboard' && team.sys && !team.helper) return location.replace('d4shboard');
    if (foreign()) { notices = await api.notices(); badge = null; profile = null; missions = []; trips = []; return route(); }
    /* narys iš pradžios lango atsidaro savo pažymėjimą; nepavykus jo gauti, langas veikia kaip įprasta */
    [badge, profile] = await Promise.all([api.crew.myBadge(false), api.profile.mine()].map(x => x.catch(e => (console.warn(e), null))));
    if (toMine()) return;
    /* kandidatas teisių dar neturi, jo vieta – savo atrankos puslapis */
    if (!APLIKACIJOS(team).length && !badge && !profile && await api.selection.mine()) return location.replace('kandidatas.html');
    [notices] = await Promise.all([api.notices(), loadWork()]);
    /* misijos, kuriose žmogus dalyvauja; jei jų sužinoti nepavyksta, pradžios langas vis tiek atsidaro */
    missions = (await api.folders.mine().catch(e => { console.warn(e); return []; })).filter(m => m.member || !APLIKACIJOS(team).some(a => a.id === 'mis'));
    [trips, courses, calls] = await Promise.all([api.trip, api.training, api.calls].map(x => x.mine().catch(e => (console.warn(e), []))));
    route();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button><button class="b t" data-do="out">${t('signOut')}</button></div></main>`;
  }
}

/* kas laukia sprendimo: null – šioje aplinkoje dar neįjungta, false – sužinoti nepavyko */
let work = null, dues = [], asks = null;
const loadWork = async () => { try { [work, dues, asks] = await Promise.all([team.none || team.helper ? {} : api.work(team.id), access.platform ? api.env.due() : [], canAsk() || access.platform ? api.lenta.due().catch(e => (console.warn(e), null)) : null]); } catch (e) { console.warn(e); work = false; } };
/* darbai pagal modulį: kiek jų, kas laukia ir kur atidaryti */
const WORK = {
  kom: x => ({ n: x.docs.length, name: x.who, what: x.docs.map(d => d.title || d.name || T('mis.ready.kinds')[d.kind] || d.kind), since: x.since, href: 'personalas.html#' + encodeURIComponent(x.crew) }),
  atr: x => ({ n: x.docs.length + x.form, name: x.name, what: [...x.docs, ...(x.form ? [t('workForm')] : [])], since: x.since, href: 'atranka.html#' + encodeURIComponent(x.id) }),
  mok: x => ({ n: x.n, name: x.name, what: [T('workProofs', { n: x.n })], since: x.since, href: 'mokymai#r/' + encodeURIComponent(x.id) }),
};
const toApprove = () => Object.entries(WORK).flatMap(([id, read]) => (work?.[id] || []).map(x => ({ module: id, ...read(x) })));

/* pokalbiai su kandidatais: skaičiuojami tik tie, kur dabar reikia ką nors padaryti */
const talks = () => work?.talks || [], talksDue = () => talks().filter(x => x.plan || x.due);
const talkAt = x => new Intl.DateTimeFormat('lt-LT', { timeZone: 'Europe/Vilnius', dateStyle: 'short', timeStyle: 'short' }).format(new Date(x));
/* mokymų grupės: due – įvyko, bet nepažymėta, kas baigė; wait – kiek kandidatų laukia grupės */
const groups = () => [...(work?.groups?.due || []).map(x => ({ name: x.name, text: t('groupDue'), href: `${team.levels.atr >= 1 ? 'atranka' : 'mokymai'}.html#g/${encodeURIComponent(x.id)}` })), ...work?.groups?.wait ? [{ name: T('groupWait', { n: work.groups.wait }), text: t('groupMake'), href: 'atranka.html#grupes' }] : []];
/* kvietimai į mokymus, kuriuose laikas atrinkti arba pažymėti dalyvavusius */
const callsDue = () => (work?.calls || []).map(x => ({ name: x.name, text: t({ done: 'callDone', check: 'callCheck' }[x.do] || 'callPick'), href: 'mokymai#v/' + encodeURIComponent(x.id) }));
/* misijos užduoties laikas rodomas misijos vietos laiku */
const jobAt = x => new Intl.DateTimeFormat('lt-LT', { timeZone: x.tz || 'Europe/Vilnius', dateStyle: 'short', timeStyle: 'short' }).format(new Date(x.due));
/* dokumentai, su kuriais dar nesusipažinta; pirmas – anksčiausio termino */
const reads = () => work?.reads || [], readText = x => T(x.late ? 'readLate' : 'readDue', { name: x.title, date: x.due });
const openTasks = () => [...(work?.tasks || []).filter(x => !x.done), ...(work?.jobs || []), ...(work?.incidents || []), ...(work?.complaints || [])], waitCount = () => toApprove().reduce((n, x) => n + x.n, 0);
/* varnelė rodoma iškart, po to sąrašas paimamas iš bazės */
async function workTick(id, on) {
  const x = work.tasks.find(x => x.id === id); x.done = on; paintWork();
  try { await api.home.tick(id, x.ver, on); } catch (e) { toast(errT(e)); }
  await loadWork(); if (page() === 'work') paintWork();
}

/* ---------- langai ---------- */
const canAdmin = id => team.sys || team.levels[id] === 3;
const isAdmin = () => !team.none && team.sys || Object.values(team.levels).includes(3);
/* serverius ir modulių jungiklius tvarko sistemos administratorius ir tik debesyje */
const hasBoxes = () => team.sys && !team.helper && !window.EMT_CONFIG?.base;
/* klausimus ir pasiūlymus teikia komandos sistemos administratorius; į misijos serverį jie nekeliauja */
const canAsk = () => team.sys && !team.helper && !team.none && !window.EMT_CONFIG?.base;
/* sistemos lentos dalys: adresas → langas */
const BOARD = { lenta: 'board', 'lenta-klausimai': 'asks', 'lenta-pasiulymai': 'ideas' };
/* laukiantys klausimai, atsakymai ir pasiūlymai */
const asked = () => !asks ? [] : [...asks.questions.map(x => ({ name: x.title, text: T('len.workAsk', { team: x.team }), href: '#lenta-klausimai' })), ...asks.answers.map(x => ({ name: x.title, text: T('len.workAnswer'), href: '#pagalba' })), ...asks.ideas ? [{ name: T('len.workIdeas', { n: asks.ideas }), text: '', href: '#lenta-pasiulymai' }] : []];
const page = () => { const h = location.hash.slice(1); return access.platform && BOARD[h] ? 'board' : canAsk() && h === 'pagalba' ? 'ask' : access.platform && (h === 'aplinkos' || team.none) ? 'envs' : team.helper ? (h === 'zurnalas' ? 'log' : 'people') : h === 'darbai' ? 'work' : h === 'nustatymai' ? 'set' : isAdmin() && h === 'administravimas' ? 'people' : isAdmin() && h === 'zurnalas' ? 'log' : hasBoxes() && h === 'dezes' ? 'boxes' : hasBoxes() && h === 'moduliai' ? 'modules' : hasBoxes() && h === 'isvaizda' ? 'look' : 'home'; };

/* wide – juosta per visą lango plotį virš turinio */
function shell(title, body, wide = '') {
  const here = page(), n = notices.length + waitCount() + openTasks().length + talksDue().length + groups().length + callsDue().length + dues.length + reads().length + asked().length, cur = on => on ? ' aria-current="page"' : '';
  const link = (href, name, on, note = '') => `<a href="${esc(href)}"${cur(on)}>${esc(name)}<span class="mut">${esc(note)}</span></a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${foreign() ? '' : link('#', T('home'), here === 'home') + link('#darbai', T('work'), here === 'work')}${team.none ? link('#lenta', T('len.tab'), here === 'board') + link('#aplinkos', T('apl.tab'), here === 'envs') : ''}${APLIKACIJOS(team).filter(a => a.href).map(a => link(a.href, a.name, a.id === 'admin' && ['people', 'log', 'boxes', 'modules', 'look', 'envs', 'board', 'ask'].includes(here))).join('')}</nav></div></div>
    <h1>${esc(title)}</h1>
    ${foreign() ? '' : `<button class="b" data-do="work">${t('work')} <span class="n ${n ? 'on' : ''}">${n}</span></button>`}
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden>${profile ? `<a href="mano">${t('prof.title')}</a>` : ''}<button data-do="lang">${t('lang.menu')}</button><button data-do="theme">${t('isv.theme')}</button><button data-do="password">${t('changePw')}</button><button data-do="out">${t('signOut')}</button></div></div>
  </header>${team.helper ? `<div class="helpb" role="status"><div class="grow"><strong>${t('apl.band', { name: team.name, until: when(team.until) })}</strong> ${t('apl.bandNote')}${frozen() ? ` <strong>${t('frozenBand.' + team.state)}</strong> ${t('frozenNote')}` : ''}</div><button class="b" data-do="helpBack">${t('apl.back')}</button><button class="b" data-do="helpEnd">${t('apl.end')}</button></div>` : ''}${wide}<main>${body}</main>`;
}
function tiles(list, live) {
  return `<div class="tiles">${list.map(a => {
    const inner = `<span><b>${esc(a.name)}</b><span class="mut">${esc(a.about)}</span></span><strong>${esc(a.can)}${a.href ? '' : `<span class="mut">${t('building')}</span>`}</strong>`, cls = 'tile' + (a.id === 'admin' ? ' adm' : a.href ? '' : ' soon');
    return a.href && live ? `<a class="${cls}" href="${esc(a.href)}">${inner}</a>` : `<div class="${cls}">${inner}</div>`;
  }).join('')}</div>`;
}
/* „Situacija“: moduliai pavaizduoti savo daiktais (pradzia.js). home: null – dar negauta, false – šioje aplinkoje neįjungta arba nepavyko */
let home = null;
/* kelios misijos: pasirinkta prisimenama, kol atidarytas naršyklės skirtukas; bazė pati grįžta prie įprastos, jei pasirinktos nebėra */
const tripKey = () => 'lemtis-misija:' + team.id, loadHome = async () => { const x = await api.home.load(team.id, sessionStorage.getItem(tripKey())); return x && { ...x, off: team.off || [] }; };
/* nariui be modulių teisių pradžia yra jo paties langas; „Mano darbai“ ir nustatymai lieka čia */
const toMine = () => { const go = !!profile && !foreign() && ZMOGUS.plain(team) && page() === 'home'; if (go) location.replace('mano'); return go; };
async function drawHome() {
  if (toMine()) return;
  if (!home) shell(T('system'), `<p class="mut">${t('loading')}</p>`); else paintHome();
  try { await saving; const [next] = await Promise.all([loadHome(), loadWork()]); home = next && PRADZIA.any(next) ? next : false; }
  catch (e) { console.warn(e); if (home) toast(T('sit.old')); else home = false; }
  if (page() === 'home') paintHome();
}
function paintHome() {
  const list = APLIKACIJOS(team), links = { ...Object.fromEntries(list.map(a => [a.id, a.href])), man: badge || profile ? 'mano' : null }, key = document.activeElement?.dataset?.key;
  const scene = home ? PRADZIA.draw(home, links) : null, rest = scene ? list.filter(a => !scene.shown.includes(a.id)) : list;
  const checks = waitCount(), tasks = openTasks().length, waits = [checks && t('waitingChecks', { n: checks }), tasks && t('waitingTasks', { n: tasks }), talksDue().length && t('waitingTalks', { n: talksDue().length }), groups().length && t('waitingGroups', { n: groups().length }), callsDue().length && t('waitingCalls', { n: callsDue().length }), dues.length && t('apl.dueTitle'), asked().length && t('len.workAsks'), notices.length && t('waitingCount', { n: notices.length })].filter(Boolean);
  const wait = waits.length ? `<a class="wait" href="#darbai"><b>${t('waiting')}</b><span>${waits.join(', ')}</span></a>` : '';
  const due = reads(), learn = due.length ? `<a class="wait${due.some(x => x.late) ? ' late' : due.some(x => x.soon) ? ' soon' : ''}" href="bendri.html${due.length > 1 ? '' : '#' + esc(encodeURIComponent(due[0].id))}"><b>${t('reads')}</b><span>${due.slice(0, 3).map(x => esc(readText(x))).join('<br>')}${due.length > 3 ? `<br>${t('readMore', { n: due.length - 3 })}` : ''}</span></a>` : '';
  const back = profile?.sends.filter(s => s.status === 'back').length, fix = profile?.docs.filter(d => !['gerai', 'neturi', 'laukiama'].includes(d.state) && !profile.sends.some(s => s.kind === d.kind)).length;
  const mine = profile ? `<a class="wait${back || !profile.ok ? ' soon' : ''}" href="mano"><b>${t('prof.title')}</b><span>${[back && t('prof.tileBack', { n: back }), fix && t('prof.tileFix', { n: fix })].filter(Boolean).join(', ') || t('prof.tile')}</span></a>` : badge ? `<a class="wait" href="mano"><b>${t('mine.title')}</b><span>${t(!badge.code ? 'mine.soon' : badge.valid ? 'mine.valid' : 'mine.over', { date: badge.until })}</span></a>` : '';
  /* aktyvios kelionės savo lange; dokumentų nuoroda lieka misijoms, kurių ten nebėra */
  const go = trips.map(x => { const g = x.legs.find(y => !y.came_at), n = x.kind === 'pratybos' ? 0 : x.docs.filter(d => d.travel && !['gerai', 'baigiasi'].includes(d.state)).length;
    return [T(window.EMT_CONFIG?.base ? 'trips.going' : !x.legs.length || g && !g.left_at && !g.depart_at ? 'trips.soon' : g && !g.left_at ? 'trips.leave' : 'trips.going', { name: x.name, at: g?.depart_at ? LAIKAS.show(g.depart_at, g.depart_tz) : '' }), n && T('trips.lack', { n })].filter(Boolean).join(', '); });
  const study = MOKYMAI(courses, !team.levels.mok) + KVIETIMAS(calls);
  const trip = go.length ? `<a class="wait" href="aktyvios"><b>${t('trips.title')}</b><span>${go.map(esc).join('<br>')}</span></a>` : '', papers = window.EMT_CONFIG?.base ? [] : missions.filter(m => !trips.some(x => x.id === m.id));
  const own = papers.length ? `<h2>${t('yourMissions')}</h2><div class="tiles">${papers.map(m => `<a class="tile" href="dokumentai.html#${esc(encodeURIComponent(m.id))}"><span><b>${esc(m.name)}</b><span class="mut">${esc([T('mis.kinds')[m.kind], m.country].join(', '))}</span></span><strong>${t('missionDocs')}</strong></a>`).join('')}</div>` : '';
  const slid = document.querySelector('.path,.strip')?.scrollLeft;
  if (scene) shell(T('system'), `${trip}${learn}${study}${wait}${scene.about}${scene.shown.includes('man') && !back ? '' : mine}${own}${rest.length ? `<h2>${t('sit.others')}</h2>${tiles(rest, true)}` : ''}`, scene.top);
  else shell(T('system'), `${trip}${learn}${study}${wait}${mine}<h2>${t('yourApps')}</h2>${list.length ? tiles(list, true) + `<p class="mut">${t('onlyYours')}</p>` : missions.length ? '' : `<p class="box">${t('noApps')}</p>`}${own}`);
  /* siaurame ekrane etapų kelias slenkamas: rodomas dabartinis etapas, perpiešus lieka ta pati vieta */
  const path = document.querySelector('.path,.strip'), now = path?.querySelector('.now');
  if (path) path.scrollLeft = slid ?? (now ? now.offsetLeft - path.clientWidth / 2 : 0);
  if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}
function chooseTrip(id) {
  sessionStorage.setItem(tripKey(), id); PRADZIA.pickTrip(home, id); paintHome();
  /* skubiai paspaudus kelias, rodoma tik paskutinės atsakymas */
  saving = saving.then(async () => { if (sessionStorage.getItem(tripKey()) !== id) return; const next = await loadHome(); if (sessionStorage.getItem(tripKey()) !== id) return; home = next; if (page() === 'home') paintHome(); }).catch(e => { console.warn(e); PRADZIA.pickTrip(home, ''); sessionStorage.setItem(tripKey(), home.mis?.id || ''); if (page() === 'home') paintHome(); toast(T('sit.old')); });
}
/* varnelė rodoma iškart; po to skaičiai ir kiti vaizdai paimami iš bazės */
function tick(id, on) {
  const x = PRADZIA.tick(home, id, on); paintHome();
  saving = saving.then(() => api.home.tick(id, x.ver, on)).catch(e => toast(errT(e))).then(() => Promise.all([loadHome(), loadWork()])).then(([next]) => { home = next; if (page() === 'home') paintHome(); }, () => toast(T('sit.old')));
}
/* išdėstymas rodomas iškart, o saugomas iš eilės; nepavykus grįžtama prie to, kas įrašyta bazėje */
let saving = Promise.resolve();
function arrange(layout) {
  home.layout = layout; paintHome();
  saving = saving.then(() => api.home.save(team.id, layout)).catch(e => { toast(errT(e)); return loadHome().then(next => { home = next; if (page() === 'home') paintHome(); }, () => {}); });
}
const noticeTitle = r => T(T('apl.notice')[r.action] ? 'apl.notice.' + r.action : r.detail.help ? 'apl.notice.help' : r.action === 'view_limit' ? 'viewLimit' : 'ownChange', { who: r.by_name });
async function drawWork() { paintWork(); await loadWork(); if (page() === 'work') paintWork(); }
function paintWork() {
  const list = toApprove(), key = document.activeElement?.dataset?.key;
  shell(T('work'), `<div><h2>${t('workTitle')}</h2><p class="mut">${t('workText')}</p></div>
    <section class="box"><h3>${t('approvals')}</h3>${work === false ? `<p class="tip warn">${t('workFailed')}</p>` : list.map(x => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${t('workCheck', { list: x.what.join(', ') })}</div><div class="mut">${esc([T('modules')[x.module][0], x.since && T('workSince', { date: when(x.since) })].filter(Boolean).join(', '))}</div></div><a class="b p lone" href="${esc(x.href)}" data-key="w${esc(x.href)}" aria-label="${t('workOpenOf', { name: x.name })}">${t('workOpen')}</a></div>`).join('') || `<p class="mut">${t('approvalsNone')}</p>`}</section>
    ${talks().length ? `<section class="box"><h3>${t('talks')}</h3>${talks().map(x => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${t(x.missed ? 'talkMissed' : x.plan ? 'talkPlan' : x.due ? 'talkDue' : 'talkAt', { at: x.at && talkAt(x.at) })}</div>${x.plan ? '' : `<div class="mut">${esc([x.due ? T('talkAt', { at: talkAt(x.at) }) : '', x.remote ? T('talkRemote') : x.place].filter(Boolean).join(', '))}</div>`}</div><a class="b${x.plan || x.due ? ' p' : ''} go lone" href="atranka.html#${esc(encodeURIComponent(x.id))}" data-key="t${esc(x.id)}" aria-label="${t('workOpenOf', { name: x.name })}">${t('talkOpen')}</a></div>`).join('')}</section>` : ''}
    ${groups().length ? `<section class="box"><h3>${t('groups')}</h3>${groups().map((x, i) => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${x.text}</div></div><a class="b p go lone" href="${esc(x.href)}" data-key="gr${i}" aria-label="${t('workOpenOf', { name: x.name })}">${t('talkOpen')}</a></div>`).join('')}</section>` : ''}
    ${callsDue().length ? `<section class="box"><h3>${t('callsWork')}</h3>${callsDue().map((x, i) => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${x.text}</div></div><a class="b p go lone" href="${esc(x.href)}" data-key="cl${i}" aria-label="${t('workOpenOf', { name: x.name })}">${t('talkOpen')}</a></div>`).join('')}</section>` : ''}
    ${dues.length ? `<section class="box"><h3>${t('apl.dueTitle')}</h3>${dues.map(x => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${t('apl.dueText', { date: x.until })}</div></div><a class="b p lone" href="#aplinkos" data-key="d${esc(x.id)}">${t('apl.dueOpen')}</a></div>`).join('')}</section>` : ''}
    ${asked().length ? `<section class="box"><h3>${t('len.workAsks')}</h3>${asked().map((x, i) => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div>${esc(x.text)}</div></div><a class="b p go lone" href="${x.href}" data-key="q${i}" aria-label="${t('workOpenOf', { name: x.name })}">${t('len.open')}</a></div>`).join('')}</section>` : ''}
    ${reads().length ? `<section class="box"><h3>${t('reads')}</h3>${reads().map(x => `<div class="li"><div class="grow"><b>${esc(x.title)}</b><div class="mut">${x.late ? `<strong class="crit">${t('readWas', { date: x.due })}</strong>` : t('readBy', { date: x.due })}</div></div><a class="b p go lone" href="bendri.html#${esc(encodeURIComponent(x.id))}" data-key="r${esc(x.id)}" aria-label="${t('readOpen')}: ${esc(x.title)}">${t('readOpen')}</a></div>`).join('')}</section>` : ''}
    <section class="box"><h3>${t('tasks')}</h3>${work === false ? `<p class="tip warn">${t('workFailed')}</p>` : (work?.incidents || []).map(x => `<div class="li"><div class="grow"><b>${t('incidentOf')}</b><div class="mut">${esc([T('incidentAt', { at: jobAt({ due: x.at, tz: x.tz }) }), x.mission].join(', '))}</div></div><a class="b p go lone" href="registras.html#${esc(encodeURIComponent(x.ref))}" data-key="i${esc(x.id)}" aria-label="${t('taskOpenOf', { name: x.mission })}">${t('incidentOpen')}</a></div>`).join('') + (work?.complaints || []).map(x => `<div class="li"><div class="grow"><b>${t('complaintOf', { no: x.no })}</b><div class="mut">${esc(x.mission)}</div></div><a class="b p go lone" href="registras.html#${esc(encodeURIComponent(x.ref))}/skundai" data-key="q${esc(x.id)}" aria-label="${t('taskOpenOf', { name: x.mission })}">${t('incidentOpen')}</a></div>`).join('') + (work?.tasks || []).map(x => `<div class="todo mine${x.done ? ' done' : ''}"><label><input type="checkbox" data-do="workTick" data-id="${esc(x.id)}" data-key="k${esc(x.id)}"${x.done ? ' checked' : ''}><span class="what"><b>${esc(x.name)}</b>${x.note ? `<span>${esc(x.note)}</span>` : ''}<span class="mut">${x.late ? `<strong>${t('taskLate', { date: x.due })}</strong>, ` : x.due ? t('taskDue', { date: x.due }) + ', ' : ''}${esc(x.mission)}</span></span></label>${x.ref ? `<a class="go" href="vykimas.html#${esc(encodeURIComponent(x.ref))}/${x.no}/darbai" aria-label="${t('taskOpenOf', { name: x.mission })}">${t('taskOpen')}</a>` : ''}</div>`).join('') + (work?.jobs || []).map(x => `<div class="li"><div class="grow"><b>${esc(x.name)}</b><div class="mut">${x.late ? `<strong>${t('taskLate', { date: jobAt(x) })}</strong>, ` : x.due ? t('taskDue', { date: jobAt(x) }) + ', ' : ''}${esc(x.mission)}</div></div><a class="b go lone" href="uzduotys.html#${esc(encodeURIComponent(x.ref))}" data-key="j${esc(x.id)}" aria-label="${t('taskOpenOf', { name: x.mission })}">${t('taskOpen')}</a></div>`).join('') || `<p class="mut">${t('tasksNone')}</p>`}</section>
    <section class="box"><h3>${t('notices')}</h3>${notices.map(n => `<div class="li"><div class="grow"><b>${esc(noticeTitle(n.audit_log))}</b><div class="mut">${esc(logText(n.audit_log))}, ${esc(when(n.audit_log.at))}</div></div><button class="b" data-do="read" data-id="${n.id}">${t('ok')}</button></div>`).join('') || `<p class="mut">${t('noticesNone')}</p>`}</section>`);
  if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}

/* ---------- administravimas ---------- */
const nameOf = p => p.name || p.username;
function titleOf(p) {
  if (!p.active) return T('isOff');
  const mods = Object.keys(T('modules')).filter(m => p.levels[m] === 3).map(modName);
  return [p.sys && T('adminsSystem'), mods.length && T('adminsModule', { list: mods.join(', ') })].filter(Boolean).join('. ') || T('noAdmin');
}
const tabs = here => `<nav class="tabs">${isAdmin() ? `<a href="#administravimas"${here === 'people' ? ' aria-current="page"' : ''}>${t('tabPeople')}</a><a href="#zurnalas"${here === 'log' ? ' aria-current="page"' : ''}>${t('tabLog')}</a>` : ''}${access.platform ? `<a href="#lenta"${here === 'board' ? ' aria-current="page"' : ''}>${t('len.tab')}</a><a href="#aplinkos"${here === 'envs' ? ' aria-current="page"' : ''}>${t('apl.tab')}</a>` : ''}${hasBoxes() ? `<a href="#moduliai"${here === 'modules' ? ' aria-current="page"' : ''}>${t('tabModules')}</a><a href="#dezes"${here === 'boxes' ? ' aria-current="page"' : ''}>${t('tabBoxes')}</a><a href="#isvaizda"${here === 'look' ? ' aria-current="page"' : ''}>${t('isv.tab')}</a>` : ''}${canAsk() ? `<a href="#pagalba"${here === 'ask' ? ' aria-current="page"' : ''}>${t('len.helpTab')}</a>` : ''}</nav>`;

let helpers = [];
async function drawPeople(fresh = true) {
  if (fresh) {
    if (!people.length) shell(T('admin'), tabs('people') + `<p class="mut">${t('loading')}</p>`);
    [{ people, items }, helpers] = await Promise.all([api.admin.load(team.id), team.sys && !team.helper ? api.admin.helpers(team.id).catch(e => (console.warn(e), [])) : []]);
    if (page() !== 'people') return;
    people.sort((a, b) => b.active - a.active || nameOf(a).localeCompare(nameOf(b), team.lang));
  }
  if (!people.length) return shell(T('admin'), `${tabs('people')}<section class="box"><h2>${t('people')}</h2><p style="margin:8px 0 16px">${t('apl.first')}</p>${frozen() ? '' : `<button class="b p" data-do="invite" data-key="invite">${t('newPerson')}</button>`}</section>`);
  const p = people.find(x => x.user_id === picked) || people.find(x => x.user_id === access.user_id) || people[0];
  picked = p.user_id;
  /* perpiešus grąžinamas klaviatūros žymeklis į tą pačią vietą */
  const focus = document.activeElement?.dataset?.key, y = scrollY;
  const oneSys = team.sys && people.filter(x => x.sys && x.active).length < 2;
  shell(T('admin'), `${tabs('people')}${helpers.map(h => `<div class="tip row" style="margin:0;background:var(--warnP)"><span class="grow">${t('apl.helper', { name: h.name, until: when(h.until), reason: h.reason })}</span><button class="b" data-do="helpStop" data-id="${h.id}">${t('apl.stop')}</button></div>`).join('')}${team.helper && !frozen() && !people.some(x => x.sys && x.active) ? `<p class="tip" style="margin:0">${t('apl.first')}</p>` : ''}${oneSys && !foreign() && !frozen() ? `<p class="tip warn" style="margin:0">${t('sysOne')}</p>` : ''}<div class="adm2">
    <section class="box pl"><h2>${t('people')}</h2>${people.map(x => `<button class="pp" data-do="pick" data-id="${x.user_id}" data-key="p${x.user_id}" aria-pressed="${x === p}"><b>${esc(nameOf(x))}${x.user_id === access.user_id ? ' ' + t('you') : ''}</b><span>${esc(titleOf(x))}</span></button>`).join('')}
      ${team.sys && !frozen() ? `<div><button class="b p" data-do="invite" data-key="invite">${t('newPerson')}</button><p class="mut" style="margin-top:8px">${t('newPersonHelp')}</p></div>` : ''}</section>
    <section class="box">${person(p)}</section></div>`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
  scrollTo(0, y);
}
function person(p) {
  const self = p.user_id === access.user_id, act = (k, cls = '') => `<button class="b ${cls}" data-do="${k}" data-key="${k}">${t({ view: 'viewAs', pw: 'resetPw', code: 'resetCode', del: 'remove', toggle: p.active ? 'turnOff' : 'turnOn' }[k])}</button>`;
  return `<div class="row"><div class="grow"><h2 style="font-size:26px">${esc(nameOf(p))}</h2><div class="mut">${esc([p.username, p.org || T('noOrg'), p.must_change && T('tempPw')].filter(Boolean).join(' · '))}</div></div>${team.sys && !frozen() ? `<button class="b" data-do="edit" data-key="edit">${t('edit')}</button>` : ''}</div>
    ${team.sys ? `<div class="acts">${p.active ? act('view') : ''}${self ? '' : act('pw') + act('code') + (frozen() && !p.active ? '' : act('toggle')) + (frozen() ? '' : act('del', 'bad'))}</div>
    <label class="tip"><input type="checkbox" data-do="sys" data-key="sys" ${p.sys ? 'checked' : ''} ${self || frozen() || (!p.active && !p.sys) ? 'disabled' : ''}><span><b>${t('sys')}</b><span>${t(self ? 'sysSelf' : 'sysNote')}</span></span></label>` : `<p class="tip">${t('moduleOnly')}</p>`}
    ${Object.keys(T('modules')).filter(m => canAdmin(m) && !ISJUNGTA(team, m)).map(m => {
      const level = p.levels[m] || 0, mine = items.filter(i => i.module === m);
      return `<div class="mod"><div class="row"><h3>${esc(modName(m))}</h3><div class="lv" role="group" aria-label="${esc(modName(m))}">${levelsOf(m).map((name, l) => name === null ? '' : `<button data-do="level" data-m="${m}" data-l="${l}" data-key="l${m}${l}" aria-pressed="${l === level}" ${frozen() || !team.sys && (l === 3 || level === 3) ? 'disabled' : ''}>${esc(name)}</button>`).join('')}</div></div>
        ${mine.length && level < 3 ? `<div class="ex">${mine.map(i => { const v = p.exceptions[i.id]; return `<label>${esc(i.name)}<select class="f ${v === undefined ? '' : 'on'}" data-do="item" data-id="${esc(i.id)}" data-key="i${esc(i.id)}"${frozen() ? ' disabled' : ''}><option value="">${t('asModule')}</option>${LEVELS.slice(0, 3).map((n, l) => `<option value="${l}" ${l === v ? 'selected' : ''}>${esc(n)}</option>`).join('')}</select></label>`; }).join('')}</div>` : ''}</div>`;
    }).join('')}
    ${team.sys && Object.keys(T('modules')).some(m => ISJUNGTA(team, m)) ? `<p class="tip">${t('switches.hidden', { list: Object.keys(T('modules')).filter(m => ISJUNGTA(team, m)).map(modName).join(', ') })}</p>` : ''}
    <p class="mut" style="margin-top:14px">${t('instantly')}</p>`;
}
/* pakeitimas ir naujausių duomenų parodymas; nepavykus rodoma, kas iš tikrųjų galioja */
async function change(run, text = T('saved')) {
  try { await run(); toast(text); } catch (e) { console.warn(e); toast(errT(e)); }
  await refresh();
}
async function refresh() {
  try {
    /* pasikeitus paties prisijungusiojo teisėms, atnaujinamas visas langas */
    access = await api.access(); if (!access) return start(); const was = team?.id; pickTeam(); if (!team || team.id !== was) return start();
    if (page() === 'people') await drawPeople(); else route();
  } catch (e) { console.error(e); toast(errT(e)); }
}
const current = () => people.find(p => p.user_id === picked);

function setLevel(m, l) {
  const p = current(), old = p.levels[m] || 0, run = () => change(() => api.admin.setRight(team.id, p.user_id, m, l)), v = { name: nameOf(p), module: modName(m), level: levelsOf(m)[l] };
  if (l === old) return;
  if (l === 3) confirmed('modOn', v, run, true); else if (old === 3) confirmed('modOff', v, run, true); else run();
}
function setSys(on) { const p = current(); confirmed(on ? 'sysOn' : 'sysOff', { name: nameOf(p) }, () => change(() => api.admin.setSys(team.id, p.user_id, on)), true); }

const newPassword = () => { const a = 'abcdefghjkmnpqrstuvwxyz23456789', r = crypto.getRandomValues(new Uint32Array(12)); return [...r].map((x, i) => (i && i % 4 === 0 ? '-' : '') + a[x % a.length]).join(''); };
const plain = s => s.trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '.').replace(/^\.|\.$/g, '');

function editPerson(p) {
  const own = { user: false };
  form(p ? T('edit') : T('newPerson'), field('name', T('fullName'), 'text', `autocomplete="off" maxlength="100" value="${esc(p?.name)}"`) + (p ? '' : userField()) + field('org', T('org'), 'text', `autocomplete="off" maxlength="120" value="${esc(p?.org)}"`), p ? T('save') : T('create'), async () => {
    const name = $('name').value.trim(), org = $('org').value.trim(); if (!name) return T('errors.bad_name');
    if (p) { await api.admin.setPerson(team.id, p.user_id, name, org); toast(T('saved')); return void await refresh(); }
    const pw = newPassword(), r = await api.team('create', { team_id: team.id, name, org, username: $('user').value, password: pw });
    picked = r.user_id; await refresh(); handOver(name, r.username, pw); return false;
  });
  if (!p) { $('user').autocomplete = 'off'; $('user').oninput = () => { own.user = true; }; $('name').oninput = () => { if (!own.user) $('user').value = plain($('name').value); }; }
}
/* laikinas slaptažodis rodomas vieną kartą, kad administratorius jį perduotų */
function handOver(name, user, pw) {
  const text = T('handBody', { url: location.origin + location.pathname, user, pw });
  open(`<h2>${t('handTitle')}</h2><p>${t('handText', { name })}</p><pre>${esc(text)}</pre><div class="ft"><button class="b" id="copy">${t('copy')}</button><button class="b p" data-do="close">${t('done')}</button></div>`);
  $('copy').onclick = () => navigator.clipboard.writeText(text).then(() => { $('copy').textContent = T('copied'); }, () => { $('copy').textContent = T('copyFail'); });
}
const view = p => {
  const list = Object.fromEntries(Object.entries(p.levels).filter(([m]) => !ISJUNGTA(team, m))), see = items.filter(i => !ISJUNGTA(team, i.module)).map(i => ({ ...i, level: list[i.module] === 3 ? 3 : p.exceptions[i.id] ?? list[i.module] ?? 0 })).filter(i => i.level > 0), apps = APLIKACIJOS({ sys: p.sys, levels: list, items: see, lib: team.lib && (p.sys || see.length > 0 || Object.keys(list).length > 0) });
  open(`<h2>${t('viewAsTitle', { name: nameOf(p) })}</h2><p class="mut">${t('viewAsText')}</p>${apps.length ? tiles(apps, false) : `<p>${t('noAppsHe')}</p>`}<div class="ft"><button class="b p" data-do="close">${t('done')}</button></div>`, true);
};

/* ---------- žurnalas ---------- */
function logText(r) {
  const d = r.detail, env = r.action === 'env_state' ? T('apl.states') : r.action === 'lang' && KALBA.NAMES, lv = l => l == null ? KALBA.low(T('asModule')) : levelsOf(r.module)[l] || LEVELS[l], q = x => x || T('empty');
  const change = [d.name_from !== d.name_to && T('logName', { from: q(d.name_from), to: q(d.name_to) }), d.org_from !== d.org_to && T('logOrg', { from: q(d.org_from), to: q(d.org_to) })].filter(Boolean).join(', ');
  return T('log.' + (['sys', 'active', 'module'].includes(r.action) ? r.action + '_' + d.to : r.action), { target: r.target_name, module: modName(r.module), item: d.item, name: d.name, n: d.n, reason: d.reason, from: env ? env[d.from] : lv(d.from), to: env ? env[d.to] : lv(d.to), change, parts: (d.parts || []).map(p => T('isv.parts')[p]).join(', ') });
}
/* visi veiksmai – sistemos administratoriui; modulio administratorius mato tik savo modulio teisių pakeitimus */
const journal = () => ({ api: api.admin, team: team.id, here: () => page() === 'log', shell: body => shell(T('admin'), tabs('log') + body), rights: logText, noSave: team.helper, redraw: () => drawLog().catch(e => toast(errT(e))) });
async function drawLog(more) {
  if (team.sys) {
    if (!more && !$('zform')) shell(T('admin'), tabs('log') + `<p class="mut">${t('loading')}</p>`);
    const y = scrollY; if (await ZURNALAS.draw(journal(), more)) { if (more) scrollTo(0, y); return; }
  }
  if (!more) { logRows = []; shell(T('admin'), tabs('log') + `<p class="mut">${t('loading')}</p>`); }
  const rows = await api.admin.log(team.id, more ? logRows.at(-1)?.id : null);
  if (page() !== 'log') return;
  logRows.push(...rows); logMore = rows.length === 100;
  shell(T('admin'), `${tabs('log')}<section class="box"><h2>${t('logTitle')}</h2><p class="mut" style="margin:4px 0 14px">${t('logText')}</p>${logRows.map(r => `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(r.by_name)}</b>: ${esc(logText(r))}${r.by_user && r.by_user === r.target && ['right', 'item_right'].includes(r.action) ? ` <span class="tag">${t('ownMark')}</span>` : ''}</span></div>`).join('') || `<p class="mut">${t('logNone')}</p>`}${logMore ? `<button class="b" data-do="older">${t('older')}</button>` : ''}</section>`);
}

/* ---------- modulių jungikliai ---------- */
let switches = null;
async function drawModules(fresh = true) {
  if (fresh) {
    if (!switches) shell(T('admin'), tabs('modules') + `<p class="mut">${t('loading')}</p>`);
    switches = await api.admin.modules(team.id); if (page() !== 'modules') return;
  }
  const w = (k, v) => t('switches.' + k, v), focus = document.activeElement?.dataset?.key, list = switches?.list || [], names = ids => ids.map(modName).join(', ');
  const row = x => {
    const part = T('parts')[x.id], [name, about] = part || T('modules')[x.id], lack = x.needs.filter(id => list.some(y => y.id === id && !y.on)), users = part ? [] : list.filter(y => y.on && y.needs.includes(x.id) && !T('parts')[y.id]).map(y => y.id);
    const stop = !x.on ? lack.length && w('stopOn', { list: names(lack) }) : lack.length ? w('stopOn', { list: names(lack) }) : users.length ? w('stopOff', { list: names(users) }) : switches.at_base && ['mis', 'kli', 'kom'].includes(x.id) ? w('atBase') : '';
    const facts = [!part && !APLIKACIJOS({ levels: { [x.id]: 3 }, items: [{ module: x.id, level: 3 }] })[0]?.href && T('building') + '.', x.people !== null && T('switches.people', { n: x.people }), x.use !== null && T('switches.use.' + x.id, { n: x.use })].filter(Boolean).join(' ');
    return `<div class="li jung${part ? ' part' : ''}${x.on && !lack.length ? '' : ' off'}"><div class="grow"><b>${esc(name)}</b>${x.on ? '' : ` <span class="tag">${w(part ? 'partOff' : 'off')}</span>`}<div>${esc(about)}</div><div class="mut">${esc(facts)}${x.on ? '' : ' ' + w('offBy', { by: x.by, at: when(x.at) })}</div>${stop ? `<div class="mut" id="stop-${x.id}">${stop}</div>` : ''}</div>
      <button class="b${x.on ? '' : ' p'}" data-do="switch" data-id="${x.id}" data-key="w${x.id}" aria-label="${w(x.on ? 'turnOffOf' : 'turnOnOf', { name })}"${stop ? ` disabled aria-describedby="stop-${x.id}"` : ''}>${w(x.on ? 'turnOff' : 'turnOn')}</button></div>`;
  };
  shell(T('admin'), `${tabs('modules')}<section class="box"><h2>${w('title')}</h2><p class="mut" style="margin:4px 0 14px">${w(switches ? 'note' : 'none')}</p>${list.map(row).join('')}</section>`);
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function flip(id) {
  const x = switches.list.find(y => y.id === id), name = modName(id), now = [x.use && T('switches.use.' + id, { n: x.use }), T('switches.with')[id]].filter(Boolean).join(' ');
  confirmed(x.on ? 'switchOff' : 'switchOn', { name, now }, () => change(() => api.admin.setModule(team.id, id, !x.on)), x.on);
}

/* ---------- aplinkos ---------- */
const drawEnvs = () => APLINKOS.draw({ api: api.env, saveLang: api.lang.team, here: () => page() === 'envs', shell: body => shell(T('admin'), tabs('envs') + body), form, confirmed, toast, failed: e => { console.warn(e); toast(errT(e)); }, enter: goTeam,
  reload: async () => { access = await api.access(); if (!access) return start(); const was = team.id; pickTeam(); if (team?.id !== was) await start(); else await loadWork(); } });

/* ---------- sistemos lenta ir pagalba ---------- */
const boardCtx = more => ({ api: { ...api.lenta, envs: api.env.list }, form, toast, failed: e => { console.warn(e); toast(errT(e)); }, refresh: loadWork, ...more });
function drawBoard() {
  const at = location.hash.slice(1), count = v => v === 'asks' ? asks?.questions.length : v === 'ideas' ? asks?.ideas : 0;
  const subs = () => `<nav class="subs" aria-label="${t('len.title')}">${Object.entries(BOARD).map(([h, v]) => `<a href="#${h}"${h === at ? ' aria-current="page"' : ''}>${t('len.views.' + v)}${count(v) ? ` (${count(v)})` : ''}</a>`).join('')}</nav>`;
  return LENTA.draw(boardCtx({ team: '', here: () => location.hash.slice(1) === at, shell: body => shell(T('admin'), tabs('board') + subs() + body) }), BOARD[at]);
}
const drawAsk = () => LENTA.draw(boardCtx({ team: team.id, here: () => page() === 'ask', shell: body => shell(T('admin'), tabs('ask') + body) }), 'help');

/* ---------- išvaizda ---------- */
const drawLook = () => ISVAIZDA.draw({ team: team.id, lang: () => team.lang, askLang: askTeamLang, load: () => api.look.load(team.id), save: (version, p) => api.look.save(team.id, version, p), here: () => page() === 'look', shell: body => shell(T('admin'), tabs('look') + body), toast, failed: e => toast(errT(e)), confirm: (key, run) => confirmed(key, {}, run) });
/* tema pritaikoma iškart; nepavykus įrašyti lieka šiame įrenginyje iki kito prisijungimo */
function pickTheme() {
  closeMenus();
  open(`<h2>${t('isv.theme')}</h2>${ISVAIZDA.themes()}<div class="ft"><button class="b p" data-do="close">${t('done')}</button></div>`);
  dlg.querySelector('.themes').onchange = async e => { TEMA.setTheme(e.target.value); try { await api.look.theme(e.target.value); } catch (x) { console.warn(x); toast(errT(x)); } };
}

/* ---------- kalba ---------- */
/* asmeninė kalba: '' – kaip aplinkoje. Pakeitus langas perkraunamas, jei užrašai turi pasikeisti */
function pickLang() {
  closeMenus();
  const mine = KALBA.own(access) || '', env = KALBA.env(access), item = (v, name, note = '') => `<label><input type="radio" name="lang" value="${v}"${v === mine ? ' checked' : ''}><span><b${v ? ` lang="${v}"` : ''}>${esc(name)}</b>${note ? `<span class="mut">${esc(note)}</span>` : ''}</span></label>`;
  open(`<h2>${t('lang.title')}</h2><fieldset class="themes"><legend class="mut">${t('lang.note')}</legend>${item('', T('lang.env'), KALBA.NAMES[env])}${Object.entries(KALBA.NAMES).map(([k, n]) => item(k, n)).join('')}</fieldset><p class="mut">${t('lang.content')}</p><div class="ft"><button class="b p" data-do="close">${t('done')}</button></div>`);
  dlg.querySelector('.themes').onchange = async e => {
    const v = e.target.value || null, all = dlg.querySelectorAll('[name=lang]'); for (const x of all) x.disabled = true;
    try { await api.lang.mine(v); access.lang = v; if (KALBA.set(v || env)) return; } catch (x) { console.warn(x); toast(errT(x)); for (const y of all) y.checked = y.value === (KALBA.own(access) || ''); }
    for (const x of all) x.disabled = false;
  };
}
/* aplinkos kalba: ją mato visi, kas savos nepasirinko, todėl prašoma patvirtinti */
const askTeamLang = lang => confirmed('teamLang', { lang: KALBA.NAMES[lang] }, async () => {
  try { await api.lang.team(team.id, lang); access = await api.access(); pickTeam(); toast(T('saved')); } catch (e) { console.warn(e); toast(errT(e)); }
  if (page() === 'look') drawLook().catch(e => toast(errT(e)));
});

/* ---------- „Misijos serveriai“ ---------- */
let boxes = null, oldSyncs = {};   /* oldSyncs: serveris → { rows, more } – senesni įrašai, atverti paspaudus „Rodyti daugiau“ */
async function drawBoxes() {
  if (!boxes) shell(T('admin'), tabs('boxes') + `<p class="mut">${t('loading')}</p>`);
  const [list, syncs] = await Promise.all([api.admin.boxes(team.id), api.admin.boxSyncs(team.id)]); boxes = list;
  if (page() !== 'boxes') return;
  const b = (k, v) => t('boxes.' + k, v);
  /* kiek kokios rūšies įrašų keliavo; žurnalas minimas tik tada, kai daugiau nieko nebuvo */
  const what = s => {
    if (s.first) return b('syncFirst');
    const all = Object.entries(T('boxes.kinds')).map(([k, [name, from]]) => [k, name, from.reduce((n, f) => n + (s.items[f] || 0), 0)]).filter(x => x[2]), main = all.filter(x => x[0] !== 'log');
    return esc((main.length ? main : all).map(x => `${x[1]} ${x[2]}`).join(', '));
  };
  const sync = x => {
    const top = syncs[x.id]; if (!top?.length) return '';
    const old = oldSyncs[x.id], l = [...top, ...(old?.rows || []).filter(s => s.id < top.at(-1).id)], more = old ? old.more : top.length === 20 && top[0].id;
    const line = s => `<b>${b('dirs.' + s.dir)}</b> ${what(s)}`;
    return `<div class="sync">${b('syncLast', { at: when(l[0].at) })} ${line(l[0])}${l.length > 1 ? `<details data-box="${x.id}"${openSync.has(String(x.id)) ? ' open' : ''}><summary>${b('syncAll')}</summary>${l.slice(1).map(s => `<div><span class="mut">${esc(when(s.at))}</span> ${line(s)}</div>`).join('')}${more ? `<button class="b" data-do="syncsOlder" data-id="${x.id}" data-before="${l.at(-1).id}">${b('syncMore')}</button>` : ''}</details>` : ''}</div>`;
  };
  const openSync = new Set([...document.querySelectorAll('details[data-box][open]')].map(d => d.dataset.box));
  const row = x => {
    const ready = x.state === 'ruosiama' && x.seen_at, shown = ready ? 'parengta' : x.state;
    const quiet = (x.state === 'misijoje' || ready) && new Date(boxes.now) - new Date(x.seen_at) > 6e5, seen = x.seen_at ? when(x.seen_at) : T('boxes.never');
    const text = x.state === 'ruosiama' ? (ready ? b('ready', { at: x.fresh_at ? when(x.fresh_at) : T('boxes.never') }) : b('waitingFor', { at: when(x.made_at) })) : x.state === 'grizo' ? b('back', { at: when(x.back_at) }) : x.state === 'prarasta' ? b('lostAt', { at: when(x.back_at), seen })
      : `${b('seen', { at: seen })} ${x.waiting ? b('waiting', { n: x.waiting }) : quiet ? '' : b('synced')}${x.fresh_at ? ' ' + b('fresh', { at: when(x.fresh_at) }) : ''}`;
    const z = (k, v) => t('baze.' + k, v), live = ['misijoje', 'ruosiama'].includes(x.state), free = live && (x.state === 'misijoje' || ready) ? DALYS.free(x) : [];
    const asked = x.want ? `<div class="tip">${z({ perimti: 'wantTake', grazinti: 'wantGive' }[x.want] || 'wantKeep', { by: x.want_by, parts: DALYS.names(x.want_parts) })}</div>` : x.want_error === 'not_same' ? `<div class="tip"><b>${z('notSame')}</b></div>` : live && x.seen_at && x.can_ask === false ? `<div class="mut">${b('oldKit')}</div>` : '';
    const split = x.clash?.length ? `<div class="tip"><b>${z('clash', { parts: DALYS.names(x.clash) })}</b> <a href="misijos.html#${esc(encodeURIComponent(x.mission))}">${z('decide')}</a></div>` : '', soon = x.soon ? `<div class="tip"><b>${z('soon', { date: x.leave_on, name: x.name })}</b></div>` : '';
    const held = x.state === 'misijoje' && x.parts?.length ? `<div>${b('held', { parts: DALYS.names(x.parts) })}</div>` : '';
    const ask = (k, on) => on ? `<button class="b p" data-do="boxAsk" data-id="${x.id}" data-act="${k}">${z(k)}</button>` : '';
    const buttons = !live ? '' : x.want ? `<button class="b" data-do="boxAsk" data-id="${x.id}" data-act="undo">${z('undo')}</button>` : x.can_ask ? ask('take', free.length) + ask('give', x.parts?.length) : '';
    const clean = x.state === 'ruosiama' && x.back_at;
    const who = (x.left_by ? ' ' + b('leftBy', { by: x.left_by }) : '') + (x.back_by ? ' ' + b('backBy', { by: x.back_by }) : '');
    return `<div class="li"><div class="grow"><b>${esc(x.name)}</b> <span class="tag st-${shown}">${b('states.' + shown)}</span>${x.spare && x.state === 'misijoje' ? ` <span class="mut">${b('spare')}</span>` : ''}
      <div>${b('mission', { name: x.mission_name })}</div>${held}<div class="mut">${text}${x.patients ? ' ' + b('patients', { n: x.patients }) : ''}${who}</div>${soon}${split}${asked}${sync(x)}
      ${quiet ? `<div class="tip"><b>${b('quiet')}</b> ${b('quietNote')}</div>` : ''}</div>
      ${buttons}${['misijoje', 'ruosiama'].includes(x.state) ? `<button class="b" data-do="boxLost" data-id="${x.id}">${b(clean ? 'drop' : 'lost')}</button>` : ''}</div>`;
  };
  shell(T('admin'), `${tabs('boxes')}<section class="box"><div class="row"><h2 class="grow">${b('title')}</h2>${boxes ? `<button class="b p" data-do="boxAdd">${b('add')}</button>` : ''}</div><p class="mut" style="margin:4px 0 14px">${b('note')}</p>
    ${!boxes ? `<p>${b('off')}</p>` : boxes.boxes.map(row).join('') || `<p>${b('none')}</p>`}</section>`);
}
function boxAsk(id, act) {
  const x = boxes.boxes.find(y => y.id === id), send = async (want, parts) => { try { await api.baseAsk(x.mission, want, parts); } catch (e) { toast(errT(e)); } await drawBoxes().catch(e => toast(errT(e))); };
  if (act === 'undo') return send(null, null);
  const parts = act === 'take' ? DALYS.free(x) : x.parts;
  DALYS.ask(act, { name: x.name, mission: x.mission_name }, parts, parts, p => send(act === 'take' ? 'perimti' : 'grazinti', p));
}
/* kol serveris prašymo neįvykdė, sąrašas pats atsinaujina */
setInterval(() => { if (!document.hidden && page() === 'boxes' && !dlg.open && boxes?.boxes.some(x => x.want)) drawBoxes().catch(e => console.warn(e)); }, 1e4);
async function syncsOlder(id, before) {
  const rows = await api.admin.boxSyncsOlder(team.id, id, before);
  oldSyncs[id] = { rows: [...(oldSyncs[id]?.rows || []), ...rows], more: rows.length === 50 };
  await drawBoxes();
}
function addBox() {
  if (!boxes.missions.length) return toast(T('boxes.noMissions'));
  let code = '';
  onClose = () => { drawBoxes().catch(e => toast(errT(e))); };
  form(T('boxes.addTitle'), field('bname', T('boxes.name'), 'text', 'maxlength="60" autocomplete="off"') + `<label>${t('boxes.pick')}<select class="f" id="bmis"><option value="">${t('boxes.pickOne')}</option>${boxes.missions.map(m => `<option value="${esc(m.id)}">${esc(m.name)}</option>`).join('')}</select></label>${window.EMT_CONFIG.demo ? `<p class="mut">${t('boxes.cards')}</p>` : ''}`, T('boxes.make'), async () => {
    const name = $('bname').value.trim(), id = $('bmis').value;
    if (!name || !id) return T('boxes.bad');
    code = await api.admin.boxPrepare(id, name);
    open(`<h2>${t('boxes.codeTitle')}</h2><p>${t('boxes.codeText')}</p><pre>${esc(code)}</pre><div class="ft"><button class="b" id="copy">${t('copy')}</button><button class="b p" data-do="close">${t('done')}</button></div>`);
    $('copy').onclick = () => navigator.clipboard.writeText(code).then(() => { $('copy').textContent = T('copied'); }, () => { $('copy').textContent = T('copyFail'); });
    return false;
  });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg'); let onClose = null;
function open(html, wide = false) { dlg.className = wide ? 'wide' : ''; dlg.innerHTML = `<div class="in">${html}</div>`; if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; }
dlg.addEventListener('close', () => { dlg.innerHTML = ''; const f = onClose; onClose = null; f?.(); });
/* save grąžina klaidos tekstą, false (langas lieka) arba nieko (langas užsidaro) */
function form(title, body, button, save, wide) {
  open(`<h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form>`, wide);
  $('dform').querySelector('input').focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await save(); } catch (x) { console.warn(x); r = errT(x); }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else if (r !== false) dlg.close();
  };
}
/* svarbus veiksmas patvirtinamas vieną kartą, kritinis – du: antrą kartą įrašomas žodis */
function confirmed(key, v, run, critical = false) {
  const [title, text, yes] = T('ask.' + key).map((_, i) => T(`ask.${key}.${i}`, v)), step = n => critical ? `<div class="crit">${t('critical', { n })}</div>` : '';
  let sure = false; onClose = () => { if (!sure && page() === 'people') drawPeople(false); };
  const finish = () => { sure = true; dlg.close(); run(); };
  open(`${step(1)}<h2>${esc(title)}</h2><p>${esc(text)}</p><div class="ft"><button class="b" data-do="close" autofocus>${t('cancel')}</button><button class="b ${critical ? 'c' : 'p'}" id="yes">${critical ? t('go') : esc(yes)}</button></div>`);
  $('yes').onclick = !critical ? finish : () => {
    open(`${step(2)}<h2>${t('again')}</h2><p>${esc(text)}</p><form id="wform" style="display:grid;gap:14px"><label>${t('typeWord')} <b>${t('word')}</b><input class="f" id="word" autocomplete="off"></label><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b c" id="yes" disabled>${esc(yes)}</button></div></form>`);
    const good = () => $('word').value.trim().toUpperCase() === T('word');
    $('word').focus(); $('word').oninput = () => { $('yes').disabled = !good(); };
    $('wform').onsubmit = e => { e.preventDefault(); if (good()) finish(); };
  };
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const m of document.querySelectorAll('.menu')) if (m !== except) { m.lastElementChild.hidden = true; m.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const account = (action, done) => { const p = current(); return async () => { await api.team(action, { team_id: team.id, user_id: p.user_id }); if (done) done(); }; };
const DO = {
  ...ISVAIZDA.DO, ...APLINKOS.DO, ...LENTA.DO, theme: pickTheme, lang: pickLang, langPick: b => KALBA.pick(b.dataset.id),
  helpBack: () => goTeam(''), helpEnd: async b => { b.disabled = true; try { await api.env.end(team.help); sessionStorage.removeItem(HELP); toast(T('apl.ended')); goTeam(''); } catch (e) { b.disabled = false; toast(errT(e)); } },
  helpStop: b => { const h = helpers.find(x => x.id === +b.dataset.id); confirmed('helpStop', { name: h.name }, () => change(() => api.env.end(h.id), T('apl.ended'))); },
  homePick: b => { PRADZIA.pick(b.dataset.id); paintHome(); if (innerWidth <= 1000) $('about').scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' }); },
  homeEdit: () => { PRADZIA.toggle(); paintHome(); },
  homeMove: b => arrange(PRADZIA.move(home, b.dataset.id, +b.dataset.by)),
  homeReset: () => arrange({ order: [], hidden: [], first: 'sit' }),
  homeDay: b => { PRADZIA.pickDay(b.dataset.id); paintHome(); },
  homeView: b => { PRADZIA.turn(b.dataset.id); paintHome(); },
  homeTrip: b => chooseTrip(b.dataset.id),
  homeStop: b => { PRADZIA.stopAt(b.dataset.id); paintHome(); },
  start, out: () => api.signOut(), close: () => dlg.close(), work: () => { location.hash = 'darbai'; }, older: () => drawLog(true).catch(e => toast(errT(e))),
  switch: b => flip(b.dataset.id),
  boxAsk: b => boxAsk(+b.dataset.id, b.dataset.act),
  syncsOlder: b => { b.disabled = true; syncsOlder(+b.dataset.id, +b.dataset.before).catch(e => { b.disabled = false; toast(errT(e)); }); },
  logClear: () => { ZURNALAS.clear(); drawLog().catch(e => toast(errT(e))); },
  logSave: async b => { b.disabled = true; b.textContent = T('zur.saving'); try { toast(T('zur.saved', { n: await ZURNALAS.save(journal()) })); await drawLog(); } catch (e) { console.warn(e); toast(errT(e)); b.disabled = false; b.textContent = T('zur.save'); } },
  boxAdd: addBox, boxLost: b => { const x = boxes.boxes.find(y => y.id === +b.dataset.id); confirmed(x.state === 'ruosiama' && x.back_at ? 'boxDrop' : 'boxLost', { name: x.name, mission: x.mission_name }, async () => { try { await api.admin.boxLost(x.mission); toast(T('saved')); } catch (e) { toast(errT(e)); } await drawBoxes().catch(e => toast(errT(e))); }, true); },
  menu: b => { const m = b.parentElement, on = m.lastElementChild.hidden; closeMenus(m); m.lastElementChild.hidden = !on; b.setAttribute('aria-expanded', on); },
  password: () => form(T('changePw'), field('pw', T('newPassword'), 'password', 'autocomplete="new-password"') + field('pw2', T('repeat'), 'password', 'autocomplete="new-password"'), T('save'), async () => { const bad = badPassword(); if (bad) return bad; await api.password($('pw').value); toast(T('pwDone')); }),
  read: async b => { b.disabled = true; try { await api.noticeRead(+b.dataset.id); notices = await api.notices(); paintWork(); } catch (e) { b.disabled = false; toast(errT(e)); } },
  pick: b => { picked = b.dataset.id; drawPeople(false); }, invite: () => editPerson(), edit: () => editPerson(current()), view: () => view(current()),
  level: b => setLevel(b.dataset.m, +b.dataset.l),
  toggle: () => { const p = current(); confirmed(p.active ? 'off' : 'on', { name: nameOf(p) }, () => change(() => api.admin.setActive(team.id, p.user_id, !p.active)), p.active); },
  code: () => confirmed('code', { name: nameOf(current()) }, () => change(account('code_reset')), true),
  del: () => confirmed('del', { name: nameOf(current()) }, () => change(account('delete', () => { picked = ''; })), true),
  pw: () => { const p = current(), pw = newPassword(); confirmed('pw', { name: nameOf(p) }, async () => { try { await api.team('reset', { team_id: team.id, user_id: p.user_id, password: pw }); } catch (e) { return toast(errT(e)); } await refresh(); handOver(nameOf(p), p.username, pw); }); },
};
addEventListener('click', e => {
  const b = e.target.closest('[data-do]'), m = e.target.closest('.menu');
  if (!m || e.target.closest('a')) closeMenus();
  if (b && b.tagName === 'BUTTON') DO[b.dataset.do](b);
});
addEventListener('change', e => {
  const x = e.target;
  if (x.dataset.do === 'homeShow') arrange(PRADZIA.show(home, x.dataset.id, x.checked));
  if (x.dataset.do === 'homeTripList') chooseTrip(x.value);
  if (x.dataset.do === 'homeFirst') arrange(PRADZIA.keep(home, { first: x.value }));
  if (x.dataset.do === 'workTick') workTick(x.dataset.id, x.checked);
  if (x.dataset.do === 'homeTick') tick(x.dataset.id, x.checked);
  if (x.dataset.do === 'sys') setSys(x.checked);
  if (x.dataset.do === 'item') { const p = current(); change(() => api.admin.setItem(x.dataset.id, p.user_id, x.value === '' ? null : +x.value)); }
});
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
/* nustatymai atskirame lange, kad juos rastų ir tas, kas vardo meniu neatsidaro */
function drawSet() {
  shell(T('prof.set'), `<div class="head"><a class="b" style="display:inline-flex;align-items:center;margin-bottom:12px;color:inherit;text-decoration:none" href="${profile ? 'mano#duomenys' : '#'}">← ${t('back')}</a><h2>${t('prof.set')}</h2></div><section class="box">${[['lang', 'lang.menu'], ['theme', 'isv.theme'], ['password', 'changePw']].map(([k, name]) => `<div class="li"><b class="grow">${t(name)}</b><button class="b" data-do="${k}" aria-label="${t('edit')}: ${t(name)}">${t('edit')}</button></div>`).join('')}</section>`);
}
function route() { Promise.resolve(({ home: drawHome, set: drawSet, work: drawWork, people: drawPeople, log: drawLog, boxes: drawBoxes, modules: drawModules, look: drawLook, envs: drawEnvs, board: drawBoard, ask: drawAsk })[page()]()).catch(e => { console.error(e); toast(errT(e)); }); }
addEventListener('hashchange', () => { if (!team) return start(); route(); scrollTo(0, 0); });
if (window.KODAS) KODAS.why = 'apl.codeWhy';
start();
})();
