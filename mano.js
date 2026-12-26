/* Paties nario langas: ką dabar padaryti, dokumentai, misijos, kontaktai, pažymėjimas. Nariui be modulių teisių tai pradžios langas (lemtis.js). Duomenų bazė atiduoda ir keičia tik su prisijungusiu žmogumi susietą kortelę. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), p = (key, v) => t('prof.' + key, v), m = (key, v) => t('mine.' + key, v), z = (key, v) => t('zm.' + key, v), Z = window.ZMOGUS, errT = e => T('errors.' + e?.code) || T('errors.other');
const kindName = d => d.name || T('kom.kinds')[d.kind] || d.kind, roleName = r => T('mis.roles')[r] || r, day = at => L.show(at, L.HOME).slice(0, 10);
let me = null, team = null, badge = null, courses = [], calls = [], trips = [], missions = [], work = null, photo = null, results = null;

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    const access = await api.access(); if (!access || access.must_change || access.need_code) return location.replace('app');
    team = access.teams[0]; await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`;
  }
}
async function fetchAll() {
  /* viskas, išskyrus profilį, – priedas: jo negavus langas veikia */
  const soft = (x, none = []) => x.catch(e => (console.warn(e), none));
  const [a, ...rest] = await Promise.all([api.profile.mine(), soft(api.crew.myBadge(false), null), soft(api.training.mine()), soft(api.calls.mine()), soft(api.trip.mine()), soft(api.folders.mine()), soft(api.work(team.id), null), soft(api.profile.photo(photo?.version ?? null), photo), soft(api.profile.results(), results), PAZYMEJIMAS.ready()]);
  if (!a) { location.replace('app'); return false; }
  me = a; const was = photo; [badge, courses, calls, trips, missions, work, photo, results] = rest; if (photo?.has && !photo.data) photo.data = was?.data; missions = missions.filter(x => x.member); return true;
}
const load = async () => { if (await fetchAll()) draw(); };
/* pradėtas dokumento pateikimas neliečiamas: failo pasirinkimas irgi grąžina į langą */
const quiet = () => { if (me && !dlg.open && !document.hidden && !pick && !/^#(d|s|naujas)\b/.test(location.hash)) load().catch(e => console.warn(e)); };

/* bad – trukdo vykti, soon – greit baigsis arba reikia atnaujinti */
const tone = d => d.state === 'gerai' ? 'good' : d.state === 'neturi' ? 'none' : d.travel && !['baigiasi', 'laukiama'].includes(d.state) ? 'bad' : 'soon';
const stateText = d => T('kom.states.' + (d.state === 'gerai' && !d.until ? 'geraiBe' : d.state), { date: d.state === 'laukiama' ? d.from : d.until });
const sendOf = kind => me.sends.find(s => s.kind === kind);
const sentText = s => p(s.until ? 'sentUntil' : 'sentAt', { date: day(s.at), until: s.until });

/* ---------- langai: adresas po # parenka langą, todėl veikia ir naršyklės „Atgal“ ---------- */
const enc = x => esc(encodeURIComponent(x)), nameOf = s => s.title || kindName(me.docs.find(d => d.kind === s.kind) || s);
const MENU = () => [['', 'home', p('nav.home')], ['dokumentai', 'docs', p('nav.docs')], ['misijos', 'trips', p('nav.trips')], ['duomenys', 'me', p('nav.me')]];
/* paprastam nariui tai pradžios langas; turintis modulių teisių iš čia grįžta į savo aplikacijas */
function shell(body, { here, title = T(mine() ? 'system' : 'prof.title'), one = false, back } = {}) {
  $('app').innerHTML = `<header class="top zt">${back === undefined ? mine() ? '' : `<a class="b go" href="app">${t('apps')}</a>` : `<a class="b go" href="#${back}">← ${z('back')}</a>`}<h1>${esc(title)}</h1>${back === undefined ? `<button class="b" data-do="out">${t('signOut')}</button>` : ''}</header>${here === undefined ? '' : Z.nav(MENU(), here, p('nav.name'))}<main class="z${one ? ' one' : ''}">${body}</main>`;
}
const mine = () => Z.plain(team), titled = (text, more = '') => `<div class="head"><h2 tabindex="-1" id="ftop">${text}</h2>${more}</div>`, box = (title, body) => `<section class="box"><h3>${title}</h3>${body}</section>`;
/* kol dokumentas tikrinamas, žmogui daryti nieko nereikia; „laukiama“ – reikės vėliau */
const due = d => { const s = sendOf(d.kind); return s ? s.status === 'back' : ['bad', 'soon'].includes(tone(d)); };
/* pirmiausia – kas neleidžia vykti, tada kiti grąžinti */
const rank = d => due(d) && tone(d) === 'bad' ? sendOf(d.kind) ? 0 : 1 : sendOf(d.kind)?.status === 'back' ? 1.5 : due(d) ? d.state === 'laukiama' ? 3 : 2 : sendOf(d.kind) ? 4 : tone(d) === 'good' ? 5 : 6;
/* dokumentas, kitas pateiktas dokumentas arba įkelta kopija – viena eilutė */
const items = () => [...me.docs.map(d => ({ d, s: sendOf(d.kind), name: kindName(d), r: rank(d), href: d.kind === 'kontaktai' ? 'duomenys' : 'd/' + encodeURIComponent(d.kind) })), ...me.sends.filter(s => !s.kind).map(s => ({ s, name: s.title, r: s.status === 'back' ? 1.5 : 4, href: 's/' + s.id }))].sort((a, b) => a.r - b.r);
const itemText = ({ d, s }) => s?.status === 'back' ? esc(s.comment) : s ? sentText(s) : d.state === 'neturi' ? p('extra') : esc(stateText(d));
const itemRow = x => Z.row({ href: esc(x.href), name: esc(x.name), text: itemText(x), kind: x.r < 2 ? 'fix' : x.r === 2 ? 'soon' : x.r === 3 ? 'need' : x.r === 4 ? 'wait' : x.r === 5 ? 'ok' : 'extra' });
function nowCard(x) {
  const sent = me.sends.filter(s => s.status === 'sent').map(nameOf).join(', ');
  if (!x) return Z.now({ calm: true, title: p(me.ok ? 'ok' : 'cannot'), text: sent ? `${p('waits', { list: sent })} ${p('allSent')}` : p('fine') });
  const back = x.s?.status === 'back', kin = x.d?.kind === 'kontaktai', stops = !me.ok && x.r <= 1;
  return Z.now({ bad: stops, kick: stops ? p('noGo') : z('now'), title: back ? z('fixIt', { name: x.name }) : p(x.d.checked ? 'renewIt' : 'lackIt', { name: x.name }), text: back ? esc(x.s.comment) : esc(stateText(x.d)), href: '#' + esc(x.href), button: back ? z('fixGo') : p(kin ? 'kinConfirm' : x.d.checked ? 'renew' : 'send') });
}
const dateOf = at => at && (at.length > 10 ? day(at) : at);
function tripRow(x) {
  const g = x.legs.find(y => !y.came_at), n = x.kind === 'pratybos' ? 0 : x.docs.filter(d => d.travel && !['gerai', 'baigiasi'].includes(d.state)).length;
  const at = !x.legs.length || g && !g.left_at && !g.depart_at ? p('leaveNo') : g && !g.left_at ? p('leaveAt', { at: L.show(g.depart_at, g.depart_tz) }) : p('going');
  return Z.row({ url: 'aktyvios#' + enc(`${x.id}/${x.no}`), name: esc(x.name), text: at + (n ? ', ' + p('lackDocs', { n }) : ''), lead: Z.tile(g && !g.left_at && g.depart_at ? L.show(g.depart_at, g.depart_tz).slice(0, 10) : '', false, 'trips') });
}
const jobAt = x => L.show(x.due, x.tz || L.HOME), by = (late, date) => !date ? '' : late ? `<b class="crit">${p('wasDate', { date })}</b>` : p('byDate', { date });
/* viskas, ką žmogui paskyrė kiti, viename sąraše pagal terminą; be termino – gale */
function tasks() {
  const rows = [
    ...(work?.tasks || []).map(x => ({ at: x.due, html: `<label class="tick ztask">${Z.tile(x.due, x.late)}<span class="grow"><b>${esc(x.name)}</b>${x.note ? `<span>${esc(x.note)}</span>` : ''}<span class="mut">${Z.days([by(x.late, x.due), esc(x.mission)].filter(Boolean).join(', '))}</span></span><input type="checkbox" data-task="${esc(x.id)}" data-key="t${esc(x.id)}"${x.done ? ' checked' : ''}></label>` })),
    ...(work?.jobs || []).map(x => ({ at: dateOf(x.due), html: Z.row({ url: 'uzduotys.html#' + enc(x.ref), name: esc(x.name), text: [by(x.late, x.due && jobAt(x)), esc(x.mission)].filter(Boolean).join(', '), lead: Z.tile(x.due && jobAt(x), x.late) }) })),
    ...(work?.reads || []).map(x => ({ at: x.due, html: Z.row({ url: 'bendri.html#' + enc(x.id), name: `${t('readOpen')}: ${esc(x.title)}`, text: x.late ? `<b class="crit">${t('readWas', { date: x.due })}</b>` : t('readBy', { date: x.due }), lead: Z.tile(x.due, x.late, 'docs') }) })),
    ...MOKYMAI.todo(courses).map(c => {
      const back = c.cert?.status === 'back', date = MOKYMAI.due(c), late = !back && !!date && MOKYMAI.late(c);
      return { at: date, html: Z.row({ url: 'mokymai#k/' + enc(c.id), name: p(back ? 'courseBack' : 'courseDo', { name: c.title }), text: back || !date ? '' : late ? `<b class="crit">${p(c.pass ? 'courseOver' : 'courseWas', { date })}</b>` : p('courseBy', { date }), lead: Z.tile(back ? '' : date, late, 'book') }) };
    }),
  ];
  return rows.length ? box(p('myTasks'), rows.sort((a, b) => (a.at || '9').localeCompare(b.at || '9')).map(x => x.html).join('')) : '';
}
/* kas laukia pagal datą: misijos, pratybos ir mokymai, į kuriuos žmogus atrinktas */
const coming = () => [...trips.map(tripRow), ...calls.filter(KVIETIMAS.go).sort((a, b) => a.from.localeCompare(b.from)).map(c => Z.row({ url: 'mokymai#i/' + enc(c.id), name: esc(c.title), text: `${p('callGo')}. ${p('callFrom', { date: c.from })}`, lead: Z.tile(c.from) }))].join('');
/* neprivalomi dalykai: kvietimai, į kuriuos neatsakyta, ir dar nebaigti laisvai pasirenkami kursai */
function offers() {
  const card = (href, name, title, text, act) => `<a class="zcard" href="${href}"><span class="zct"><span class="ztile" aria-hidden="true">${Z.icon(name, 26)}</span><b>${title}</b></span><span class="mut">${Z.days(text.filter(Boolean).join(' · '))}</span><span class="act">${act}${Z.icon('go', 18)}</span></a>`;
  const short = s => esc(s?.length > 90 ? s.slice(0, 88).trimEnd() + '…' : s);
  const all = [...calls.filter(KVIETIMAS.ask).map(c => card('mokymai#i/' + enc(c.id), 'people', esc(c.title), [p('callFrom', { date: c.from }), esc(c.place), p(c.stale ? 'callMoved' : 'callAsk', { date: c.by })], p('reply'))),
    ...courses.filter(c => c.open && !c.must && !c.pass && !c.cert).map(c => card('mokymai#k/' + enc(c.id), 'book', esc(c.title), [c.hours && p('hours', { n: KALBA.num(c.hours) }), short(c.about)], p('begin')))];
  return all.length ? `<section class="zoffer"><div><h3>${p('offer')}</h3><p class="mut">${p('offerNote')}</p></div><div class="zcards">${all.slice(0, 3).join('')}</div>${all.length > 3 ? `<a class="zmore" href="mokymai">${p('allCourses')}</a>` : ''}</section>` : '';
}
/* ---------- kas žmogus yra ir ką pasiekė ---------- */
const initials = () => me.name.split(/\s+/).map(x => x[0]).filter(Boolean).slice(0, 2).join('').toUpperCase();
/* kol pažymėjimo nėra, nuotrauką įkelia pats narys, todėl ji kartu ir mygtukas */
function face() {
  const pic = photo?.has ? `<img src="data:image/jpeg;base64,${photo.data}" alt="${t('kom.photo.alt', { name: me.name })}">` : `<span aria-hidden="true">${esc(initials())}</span>`;
  return photo?.mine ? `<button class="zface" data-do="photo" data-key="photo" aria-label="${p(photo.has ? 'photoChange' : 'photoAdd')}">${pic}<i>${Z.icon('photo', 20)}</i></button>` : `<div class="zface">${pic}</div>`;
}
const stats = () => [[results.list.length, 'stCourses'], [KALBA.num(results.hours), 'stHours'], [results.programs.filter(g => g.n >= g.all).length, 'stProgs']].map(([x, key]) => `<span><b>${x}</b>${p(key)}</span>`).join('');
const who = () => esc([[roleName(me.role), ...me.also.map(roleName)].join(', '), me.team].join(' · '));
const hero = (title, more = '') => `<section class="zhero">${face()}<div class="grow"><h2 tabindex="-1" id="ftop">${title}</h2><p class="mut">${who()}</p></div>${more}</section>`;
function resultRow(x) {
  const over = x.until && x.until < results.today, lead = `<span class="ztile medal${over ? ' over' : ''}" aria-hidden="true">${Z.icon('medal', 28)}</span>`;
  const text = [p('doneAt', { date: x.at }), x.hours && p('hours', { n: KALBA.num(x.hours) }), x.until && (over ? `<b class="crit">${p('over', { date: x.until })}</b>` : p('doneUntil', { date: x.until }))].filter(Boolean).join(', ');
  /* uždaryto kurso atidaryti nebėra kur */
  return x.open ? Z.row({ url: 'mokymai#k/' + enc(x.id), name: esc(x.title), text, lead }) : `<div class="zrow">${lead}<span class="grow"><b>${esc(x.title)}</b><span class="s">${Z.days(text)}</span></span></div>`;
}
function drawResults() {
  shell(titled(p('results'), `<p class="mut">${p('resultsNote')}</p>`) + `<div class="zhero"><div class="zstats">${stats()}</div></div>
    ${results.programs.length ? box(p('progs'), results.programs.map(g => `<div class="zprog"><b>${esc(g.title)}</b><p class="mut">${p('progN', { n: g.n, all: g.all })}</p><progress max="${g.all}" value="${Math.min(g.n, g.all)}" aria-label="${esc(g.title)}"></progress></div>`).join('')) : ''}
    ${box(p('done'), results.list.map(resultRow).join('') || `<p class="mut">${p('noResults')}</p>`)}<a class="zmore" href="mokymai">${p('allCourses')}</a>`, { title: T('prof.results'), back: '', one: true });
}
function drawHome() {
  const list = items(), todo = list.filter(x => x.r < 3), waits = list.filter(x => x.r === 4), won = results?.list.length;
  shell(hero(p('hello', { name: me.name }), won ? `<a class="zstats" href="#pasiekimai">${stats()}</a>` : '') + `<div class="zcols"><div class="zcol">${nowCard(todo[0])}${todo.length > 1 ? box(p('then'), todo.slice(1).map(itemRow).join('')) : ''}${tasks()}</div>
    <div class="zcol">${box(p('coming'), coming() || `<p class="mut">${p('nothing')}</p>`)}${waits.length ? box(p('waiting'), waits.map(itemRow).join('')) : ''}${results ? box(p('results'), won ? results.list.slice(0, 3).map(resultRow).join('') + `<a class="zmore" href="#pasiekimai">${p('allResults')}</a>` : `<p class="mut">${p('noResults')}</p>`) : ''}</div></div>${offers()}`, { here: '' });
}
function drawDocs() {
  shell(titled(p('docs'), `<p class="mut">${p('docsHint')}</p>`) + `<section class="box">${items().map(itemRow).join('')}</section>
    <section class="box"><h3>${p('others1')}</h3><p class="mut">${p('othersNote')}</p>${me.others.map(f => `<div class="li"><span class="grow"><b>${esc(f.title)}</b><span class="mut sub">${p('added', { date: day(f.at) })}</span></span></div>`).join('')}<a class="b go" style="margin-top:12px" href="#naujas">${p('othersAdd')}</a></section>`, { here: 'dokumentai', one: true });
}
function drawTrips() {
  const papers = missions.filter(x => !trips.some(y => y.id === x.id)), study = window.KVIETIMAS(calls) + window.MOKYMAI(courses, true);
  shell(titled(p('trips'), `<p class="mut">${p(trips.length ? 'tripsNote' : 'tripsNone')}</p>`) + (trips.length ? `<section class="box">${trips.map(tripRow).join('')}</section>` : '')
    + (papers.length ? box(p('tripDocs'), papers.map(x => Z.row({ url: 'dokumentai.html#' + enc(x.id), name: esc(x.name), text: esc([T('mis.kinds')[x.kind], x.country].filter(Boolean).join(', ')), kind: 'trip', sign: Z.icon('docs', 20) })).join('')) : '')
    + (study ? `<h3 class="zsub">${p('train')}</h3>${study}` : ''), { here: 'misijos', one: true });
}
/* nuorodas sutvarko duomenų bazė (private.social): tik to tinklo https adresas */
const SOCIAL = ['facebook', 'linkedin', 'instagram'];
function drawMe() {
  const v = me.card, medic = me.docs.some(d => d.kind === 'licencija') || v.licence_no, kinDue = me.docs.some(d => d.kind === 'kontaktai' && due(d));
  const shown = f => SOCIAL.includes(f) ? `<a href="${esc(v[f])}" target="_blank" rel="noopener noreferrer">${esc(v[f].replace(/^https:\/\/www\.\w+\.com\/(in\/)?/, ''))}</a>` : esc(v[f]);
  const field = f => `<dt>${esc(T('kom.fields')[f])}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? shown(f) : p('empty')}</dd>`;
  shell(`${hero(esc(me.name))}${photo?.has && !photo.mine ? `<p class="mut">${p('photoLock')}</p>` : ''}
    <div class="zcols"><div class="zcol">
    <section class="box"><h3>${p('contacts')}</h3><dl>${['phone', 'email', 'workplace', 'position', 'langs', ...medic ? ['licence_no'] : [], ...SOCIAL].map(field).join('')}</dl><p class="mut" style="margin:12px 0">${p('contactsNote')}</p><button class="b" data-do="editContacts" data-key="contacts" aria-label="${t('edit')}: ${p('contacts')}">${t('edit')}</button></section>
    <section class="box"><h3>${p('kin')}</h3><p class="mut">${p('kinNote')}</p><div class="kins">${[1, 2].map(n => n === 1 || v.kin2_name || v.kin2_phone ? `<dl>${['name', 'rel', 'phone'].map(f => field(`kin${n}_${f}`)).join('')}</dl>` : '').join('')}</div><button class="b${kinDue ? ' p' : ''}" style="margin-top:12px" data-do="editKin" data-key="kin">${kinDue ? p('kinConfirm') : `${t('edit')}<span class="hid">: ${p('kin')}</span>`}</button></section></div>
    <div class="zcol">${badge ? box(p('badge'), `<p>${!badge.code ? m('noneText') : m(badge.valid ? 'valid' : 'over', { date: badge.until })}</p>${badge.code ? `<p class="mut" style="margin:6px 0 12px">${p('badgeNote')}</p><a class="b p go" href="#pazymejimas">${p('badgeShow')}</a>` : ''}`) : ''}
    <section class="box">${Z.row({ url: 'app#nustatymai', name: p('set'), text: p('setText'), kind: 'trip', sign: Z.icon('set', 20) })}</section></div></div>`, { here: 'duomenys' });
}
const drawBadge = () => shell(titled(p('badge'), `<p class="mut">${m(badge.valid ? 'valid' : 'over', { date: badge.until })}</p>`) + `<div class="badges"><figure>${PAZYMEJIMAS.front({ ...badge, photo: photo?.data })}<figcaption>${m('front')}</figcaption></figure><figure>${PAZYMEJIMAS.back(badge)}<figcaption>${m('back')}</figcaption></figure></div>`, { back: 'duomenys', one: true });

/* ---------- vienas dokumentas: d – rūšis iš sąrašo, s – jau pateiktas, nė vieno – naujas kitas dokumentas ---------- */
let pick = null, change = false, shown = null, doneName = '';
function drawDoc(d, s) {
  const back = s?.status === 'back', sent = s?.status === 'sent', upload = (!d || d.filed) && (!sent || change), name = d ? kindName(d) : s?.title || T('prof.othersAdd'), state = d && stateText(d), cap = x => x.charAt(0).toUpperCase() + x.slice(1);
  const facts = d ? `<p><b>${esc(d.checked ? T('prof.checkedAt', { date: d.checked, state: cap(state) }) : cap(state))}</b></p>${d.travel ? `<p class="mut">${esc(cap(T('prof.must')))}</p>` : ''}${d.health ? `<p class="mut">${p('health')}</p>` : ''}` : s ? '' : `<p class="mut">${p('othersNote')}</p>`;
  const act = !upload ? sent ? `<button class="b big" type="button" data-do="again">${p('another')}</button><button class="b t" type="button" data-do="takeBack" data-id="${s.id}">${p('takeBack')}</button>` : `<p class="tip">${p('noFile')}</p>`
    : pick ? `<form id="dform" class="zdo" novalidate>${Z.chosen(pick)}${d ? d.yearly ? `<p class="mut">${p('yearly')}</p>` : `<label>${p(d.dated ? 'until' : 'untilOpt')}<input class="f" type="date" id="until" min="${me.today}" value="${esc(pick.until ?? s?.until)}"></label>` : `<label>${p('name')}<input class="f" id="title" maxlength="120" autocomplete="off" value="${esc(pick.title ?? s?.title)}"></label>`}<p class="mut">${p('demo')}</p><p class="err" id="derr" role="alert" hidden></p><button class="b p big" id="dsend">${p('send')}</button><button class="b t" type="button" data-do="unpick">${z('other1')}</button></form>`
    : `<div class="zdo">${Z.choose(true)}<p class="err" id="derr" role="alert" hidden></p>${back ? `<button class="b t" type="button" data-do="takeBack" data-id="${s.id}">${p('remove')}</button>` : ''}</div>`;
  shell(titled(esc(name)) + `<div class="zdoc"><div class="zl">${back ? `<section class="zfix"><b>${z('whatFix')}</b>${esc(s.comment)}</section>` : ''}${sent ? `<section class="box"><p><b>${sentText(s)}</b></p><p class="mut">${p('sentBody')}</p></section>` : ''}<div class="zact zdo">${act}</div></div>
    ${facts || upload ? `<section class="box zfacts">${facts}${upload ? `<h4 class="zrule">${p('rules')}</h4><p class="mut">${p('docsNote')}</p>` : ''}</section>` : ''}</div>`, { title: T('prof.doc'), back: 'dokumentai' });
  Z.onFile(f => choose(d, s, f));
  if ($('dform')) $('dform').onsubmit = e => { e.preventDefault(); sendDoc(d, s); };
}
const docErr = text => { const e = $('derr'); if (e) { e.textContent = text; e.hidden = false; e.scrollIntoView({ block: 'nearest' }); } else toast(text); };
async function choose(d, s, f) {
  if (!f) return; const at = location.hash; $('derr').hidden = true;
  try { const x = await Z.read(f); if (location.hash !== at) return; pick = x; drawDoc(d, s); $('dsend').scrollIntoView({ block: 'nearest' }); $('dsend').focus({ preventScroll: true }); } catch (e) { console.warn(e); docErr(errT(e)); }
}
async function sendDoc(d, s) {
  const until = $('until')?.value || '', title = $('title')?.value.trim() || '', b = $('dsend');
  const code = !d && !title ? 'need_title' : d && !d.yearly && (d.dated && !until || $('until').validity.badInput) ? 'need_date' : until && until < me.today ? 'old_until' : '';
  if (code) { docErr(errT({ code })); return $(d ? 'until' : 'title').focus(); }
  b.disabled = true; b.textContent = T('zm.sending'); Object.assign(pick, { until, title });
  try { await api.profile.send({ from: s?.id, kind: d?.kind, title, until, name: pick.name, data: pick.data }); }
  catch (e) { console.warn(e); if (e.code === 'conflict') { toast(errT(e)); pick = null; return load(); } b.disabled = false; b.textContent = T('prof.send'); return docErr(errT(e)); }
  pick = null; change = false; doneName = d ? kindName(d) : title; await fetchAll().catch(e => console.warn(e)); location.replace('#pateikta');
}
function drawDone() {
  const next = items().filter(x => x.r < 3)[0];
  shell(`<div class="zdone"><span>${Z.icon('ok', 56)}</span><h2 tabindex="-1" id="ftop">${p('sentTitle')}</h2><p><b>${esc(doneName)}</b></p><p class="mut">${p('sentBody')}</p></div><div class="zdo">${next ? `<a class="b p big" href="#${esc(next.href)}">${z('nextOne', { name: next.name })}</a>` : ''}<a class="b${next ? '' : ' p'} big" href="#">${z('toHome')}</a></div>`, { one: true });
}
function draw() {
  const key = document.activeElement?.dataset?.key, h = location.hash.slice(1), [what, raw = ''] = h.split('/'), move = shown !== null && shown !== h; shown = h; let id = ''; try { id = decodeURIComponent(raw); } catch { /* sugadintas adresas – pradžia */ }
  if (move) { pick = null; change = false; }
  const d = what === 'd' && me.docs.find(x => x.kind === id && x.kind !== 'kontaktai'), s = what === 's' && me.sends.find(x => x.id === id && !x.kind);
  if (d) drawDoc(d, sendOf(d.kind)); else if (s) drawDoc(null, s); else if (what === 'naujas') drawDoc();
  else if (what === 'pateikta' && doneName) drawDone(); else if (what === 'pasiekimai' && results) drawResults(); else if (what === 'pazymejimas' && badge?.code) drawBadge();
  else (({ dokumentai: drawDocs, misijos: drawTrips, duomenys: drawMe })[what] || drawHome)();
  if (move) { scrollTo(0, 0); $('ftop')?.focus({ preventScroll: true }); } else if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const b = $('dsend'), err = $('derr'); b.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); return quiet(); } }
    b.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
function takeBack(b) {
  const s = me.sends.find(x => x.id === b.dataset.id), name = nameOf(s);
  form(T('prof.' + (s.status === 'back' ? 'removeTitle' : 'takeTitle')), `<p>${p(s.status === 'back' ? 'removeText' : 'takeText', { name })}</p>`, T('prof.' + (s.status === 'back' ? 'remove' : 'takeBack')), async () => { await api.profile.takeBack(s.id); toast(T(s.status === 'back' ? 'saved' : 'prof.taken')); pick = null; change = false; await fetchAll(); if (s.kind) draw(); else location.replace('#dokumentai'); });
}
const input = (f, type = 'text') => `<label>${esc(T('kom.fields')[f])}<input class="f" name="${f}" type="${type}" maxlength="200" autocomplete="off" value="${esc(me.card[f])}"></label>`;
function saveCard(part) {
  const from = me.card;
  return async data => { await api.profile.save(from, part, Object.fromEntries([...data].map(([k, x]) => [k, x.trim()]))); toast(T('saved')); await load(); };
}
const editContacts = () => form(T('prof.contacts'), `<p class="mut">${p('demo')}</p>${input('phone', 'tel')}${input('email', 'email')}${input('workplace')}${input('position')}${input('langs')}<fieldset class="doc"><legend>${p('social')}</legend><p class="mut">${p('socialHint')}</p>${SOCIAL.map(f => input(f)).join('')}</fieldset>`, T('save'), saveCard('contacts'));
const editKin = () => form(T('prof.kin'), `<p class="mut">${p('demo')} ${p('kinMust')}</p>${[1, 2].map(n => `<fieldset class="doc"><legend>${t('kom.kinN', { n })}</legend>${input(`kin${n}_name`)}${input(`kin${n}_rel`)}${input(`kin${n}_phone`, 'tel')}</fieldset>`).join('')}`, T('prof.kinSave'), saveCard('kin'));

function editPhoto() {
  const { version, has } = photo; window.NUOTRAUKA({ form, has, save: async x => { await api.profile.savePhoto(version, x); toast(T('saved')); await load(); } });
}
function photoOff() {
  const { version } = photo;
  form(T('kom.photo.sure'), `<p>${p('photoSure')}</p>`, T('kom.photo.remove'), async () => { await api.profile.savePhoto(version, null); toast(T('saved')); await load(); });
}

const DO = { start, photo: editPhoto, photoOff, out: () => api.signOut(), close: () => dlg.close(), takeBack, editContacts, editKin, again: () => { change = true; draw(); }, unpick: () => { pick = null; draw(); } };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
/* varnelė rodoma iškart, po to sąrašas paimamas iš bazės */
addEventListener('change', async e => {
  const id = e.target.dataset?.task; if (!id) return; const x = work.tasks.find(y => y.id === id); x.done = e.target.checked;
  try { await api.home.tick(id, x.ver, x.done); } catch (err) { console.warn(err); toast(errT(err)); }
  work = await api.work(team.id).catch(err => (console.warn(err), work)); draw();
});
addEventListener('hashchange', () => { if (me) draw(); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
