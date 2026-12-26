/* Bendri dokumentai: skaito visa komanda, o keliantieji gali prašyti susipažinti iki termino ir matyti, kas tai padarė.
   Teises ir taisykles tikrina duomenų bazė. Adresas: #<dokumentas>, be jo – sąrašas. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), V = (key, v) => T('bib.' + key, v), s = (key, v) => esc(V(key, v));
const errT = e => T('errors.' + e?.code) || T('errors.other');
const MAX = 5242880, ACCEPT = '.pdf,.jpg,.jpeg,.png,.docx,.xlsx,.pptx';
let access = null, team = null, D = null, report = null, show = 'no';
const here = () => { let id = ''; try { id = decodeURIComponent(location.hash.slice(1)); } catch {} return D.docs.find(d => d.id === id); };
const link = d => '#' + encodeURIComponent(d.id);

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 6000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    access = await api.access(); team = access?.teams[0];
    if (!team || access.must_change || access.need_code || !team.lib) return location.replace('app');
    if (window.TEKSTAI[team.lang]?.bib) window.TKalba = document.documentElement.lang = team.lang;
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`;
  }
}
async function load() {
  D = await api.lib.state(team.id);
  const d = here(), next = d?.ask && d.active && D.level === 3 ? { id: d.id, ...await api.lib.report(d.id) } : null;
  /* kol kraunama ataskaita, žmogus gali atidaryti kitą dokumentą */
  if (here()?.id === d?.id) { report = next; draw(); }
}
const quiet = () => { if (D && !$('dlg').open && !document.hidden) load().catch(e => console.warn(e)); };

/* ---------- skaičiavimai ---------- */
const size = n => n < 1048576 ? `${Math.max(1, Math.round(n / 1024))} KB` : `${new Intl.NumberFormat('lt-LT', { maximumFractionDigits: 1 }).format(n / 1048576)} MB`;
const when = x => L.show(x, L.HOME), day = x => when(x).slice(0, 10), shown = type => /pdf|image/.test(type);
const ver = f => f.label || V('version', { n: f.no });
const todo = d => d.active && d.ask && !d.done, plus = n => new Date(Date.parse(D.today) + n * 864e5).toISOString().slice(0, 10);
/* spalvos kaip pradžios lange: likus savaitei įspėjama */
const tone = d => d.due < D.today ? 'late' : d.due <= plus(7) ? 'soon' : '';

/* ---------- langas ---------- */
const btn = (what, name, cls = '', id = '', extra = '') => `<button class="b ${cls}" data-do="${what}" data-id="${esc(id)}" data-key="${esc(what + id)}"${extra}>${esc(name)}</button>`;
const tag = (text, cls = '') => `<span class="tag ${cls}">${esc(text)}</span>`;
function shell(body) {
  const a = (href, name, cur) => `<a href="${esc(href)}"${cur ? ' aria-current="page"' : ''}>${esc(name)}</a>`;
  $('app').innerHTML = `<header class="top">
    <div class="menu"><button class="b" data-do="menu" aria-expanded="false"><svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M1 1h6v6H1zM11 1h6v6h-6zM1 11h6v6H1zM11 11h6v6h-6z"/></svg>${t('apps')}</button>
      <div hidden><nav aria-label="${t('apps')}">${a('app', T('home'))}${a('app#darbai', T('work'))}${APLIKACIJOS(team).filter(x => x.href).map(x => a(x.href, x.name, x.id === 'bib')).join('')}</nav></div></div>
    <h1>${s('title')}</h1>
    <div class="menu r"><button class="b" data-do="menu" aria-expanded="false">${esc(access.name)}</button><div hidden><button data-do="out">${t('signOut')}</button></div></div>
  </header><main>${body}</main>`;
}
function draw() {
  const focus = document.activeElement?.dataset?.key, d = here();
  shell(d ? page(d) : list());
  if (focus) document.querySelector(`[data-key="${CSS.escape(focus)}"]`)?.focus({ preventScroll: true });
}
function list() {
  const need = D.docs.filter(todo).sort((a, b) => a.due < b.due ? -1 : 1), live = D.docs.filter(d => d.active), gone = D.docs.filter(d => !d.active);
  const row = d => `<a class="li" href="${link(d)}" data-key="d${esc(d.id)}"><span class="grow"><b>${esc(d.title)}</b><span class="mut">${esc([ver(d.files[0]), day(d.files[0].at)].join(' · '))}</span></span>
    ${!d.active ? tag(V('goneTag'), 'none') : `${D.level >= 2 && d.ask ? tag(V('teamTag', { n: d.read, all: D.people }), d.late ? 'late' : d.read < D.people ? 'none' : 'good') : ''}${!d.ask ? '' : d.done ? tag(V('doneTag', { date: day(d.done) }), 'good') : tag(tone(d) === 'late' ? V('lateTag') : V('todoTag', { date: d.due }), tone(d) || 'none')}`}</a>`;
  return `<div class="head row"><div class="grow"><h2>${s('title')}</h2><p class="mut">${s('about')}</p></div>${D.level >= 2 ? btn('add', V('add'), 'p') : ''}</div>
    ${need.length ? `<section class="need"><h2>${s('need')}</h2>${need.map(d => `<a class="dn ${tone(d)}" href="${link(d)}" data-key="n${esc(d.id)}"><span><b>${esc(d.title)}</b><span class="mut">${esc([ver(d.files[0]), d.files[0].changes].filter(Boolean).join(' · ').slice(0, 160))}</span></span><strong>${s(tone(d) === 'late' ? 'late' : 'until', { date: d.due })}</strong></a>`).join('')}</section>` : D.docs.some(d => d.active && d.ask) ? `<p class="tip" style="margin:0">${s('needNone')}</p>` : ''}
    ${live.length ? Object.entries(V('kinds')).map(([k, name]) => { const all = live.filter(d => d.kind === k); return all.length ? `<section class="box"><h3>${esc(name)}</h3>${all.map(row).join('')}</section>` : ''; }).join('') : `<p class="box">${s('none')}</p>`}
    ${gone.length ? `<section class="box"><h3>${s('gone')}</h3>${gone.map(row).join('')}</section>` : ''}`;
}
function page(d) {
  const [f, ...old] = d.files, open = (x, cls = '') => btn('open', V(shown(x.type) ? 'open' : 'download'), cls, String(x.no), ` aria-label="${s(shown(x.type) ? 'open' : 'download')}: ${esc(d.title)}, ${esc(ver(x))}"`);
  const about = x => [V('by', { by: x.by, date: when(x.at) }), size(x.size)].join(' · '), wait = todo(d);
  return `<a class="back" href="#">← ${s('back')}</a>
    <div class="head row"><div class="grow"><h2>${esc(d.title)}</h2><p class="mut">${esc(V('kinds')[d.kind])}</p></div>${D.level < 2 ? '' : d.active ? btn('version', V('newVersion')) + btn('edit', V('edit')) : tag(V('goneTag'), 'none') + btn('restore', V('restore'), 'p')}</div>
    ${d.note ? `<p class="pre">${esc(d.note)}</p>` : ''}
    ${wait ? `<div class="dn ${tone(d)}"><b>${s(tone(d) === 'late' ? 'late' : 'until', { date: d.due })}</b></div>` : ''}
    <section class="box read"><div><h3>${esc(ver(f))}</h3><p class="mut">${esc(about(f))}</p></div>${f.changes ? `<div><b>${s('changes')}</b><p class="pre">${esc(f.changes)}</p></div>` : ''}
      <div class="ft2">${open(f, d.opened && wait ? '' : 'p')}${wait ? btn('read', V('read'), 'p', '', d.opened ? '' : ' disabled aria-describedby="how"') : ''}</div>
      ${d.active ? `<p class="${d.done ? '' : 'mut'}" id="how">${wait ? s(d.opened ? 'readNow' : 'readFirst') : d.ask ? s('readDone', { date: when(d.done) }) : s('notAsked')}</p>` : ''}</section>
    ${D.level >= 2 && d.ask && d.active ? people(d) : ''}
    ${old.length ? `<section class="box"><h3>${s('versions')}</h3>${old.map(x => `<div class="li"><span class="grow"><b>${esc(ver(x))}</b><span class="mut">${esc([about(x), x.changes].filter(Boolean).join(' · '))}</span></span>${open(x)}</div>`).join('')}</section>` : ''}`;
}
const post = r => T('mis.roles')?.[r.role] || r.org || '', state = r => r.at ? V('rowDone', { date: when(r.at) }) : V(!r.account ? 'noAccount' : r.opened ? 'rowOpened' : 'rowNone');
function people(d) {
  const left = D.people - d.read, num = (n, name, cls = '') => `<div class="${cls}"><strong>${n}</strong>${esc(name)}</div>`;
  const rows = report?.rows, groups = rows && { no: rows.filter(r => r.account && !r.at), yes: rows.filter(r => r.at), off: rows.filter(r => !r.account) }, pick = groups?.[show] || [];
  return `<section class="box"><div class="row"><h3 class="grow" style="margin:0">${s('report')}</h3>${rows ? `${left ? btn('remind', V('remind'), 'p') : ''}${btn('save', V('save'))}` : ''}</div>
    <p class="mut" style="margin:6px 0 14px">${s('noteDue', { date: d.team_due })}${report?.reminded ? ' ' + s('reminded', { date: when(report.reminded.at), n: report.reminded.n }) : ''}</p>
    <div class="nums3">${num(d.read, V('yes'), 'good')}${num(left, V('no'))}${num(d.late, V('lateN'), d.late ? 'late' : '')}${D.no_account ? num(D.no_account, V('noAccount')) : ''}</div>
    <div class="gauge" aria-hidden="true"><i style="width:${D.people ? Math.round(d.read / D.people * 100) : 0}%"></i></div>
    ${rows ? `<div class="tabs">${[['no', 'no'], ['yes', 'yes'], ...(groups.off.length ? [['off', 'noAccount']] : [])].map(([k, name]) => `<button data-do="show" data-id="${k}" data-key="s${k}" aria-pressed="${k === show}">${s(name)}: ${groups[k].length}</button>`).join('')}</div>
      ${show === 'off' ? `<p class="mut">${s('noAccountNote')}</p>` : ''}${pick.map(r => `<div class="li"><span class="grow"><b>${esc(r.name)}</b><span class="mut">${esc([post(r), r.account && state(r)].filter(Boolean).join(' · '))}</span></span>${r.at || !r.account ? '' : tag(r.late ? V('rowLate') : V('rowDue', { date: r.due }), r.late ? 'late' : 'none')}</div>`).join('') || `<p class="mut">${s(show === 'no' ? 'allDone' : 'nobody')}</p>`}` : `<p class="mut">${s('namesFor')}</p>`}</section>`;
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go, cls = 'p') {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b ${cls}" id="dsend">${esc(button)}</button></div></form></div>`;
  if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,select,textarea,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const send = $('dsend'), err = $('derr'); send.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); quiet(); return; } }
    send.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
const field = (name, label, value, extra = '') => `<label>${esc(label)}<input class="f" name="${name}" value="${esc(value)}" autocomplete="off" ${extra}></label>`;
const area = (name, label, value) => `<label>${esc(label)}<textarea class="f" name="${name}" maxlength="1000">${esc(value)}</textarea></label>`;
const upload = () => `<label>${s('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="${ACCEPT}"><span class="mut">${s('fileNote')}</span></label>`;
const kinds = value => `<label>${s('kind')}<select class="f" name="kind">${Object.entries(V('kinds')).map(([v, x]) => `<option value="${v}"${v === value ? ' selected' : ''}>${esc(x)}</option>`).join('')}</select></label>`;
/* terminas rodomas tik pažymėjus, kad prašoma; offNote – ką reiškia jau galiojančio prašymo atžymėjimas */
const asking = (on, due, name, note, offNote = '') => `<label class="tip" style="margin:0"><input type="checkbox" name="ask"${on ? ' checked' : ''}><span><b>${esc(name)}</b><span>${esc(note)}</span></span></label><label id="duebox"${on ? '' : ' hidden'}>${s('due')}<input class="f" type="date" name="due" value="${esc(due)}"></label>${offNote ? `<p class="mut" id="offnote" hidden>${esc(offNote)}</p>` : ''}`;
function wireAsk() { $('dform').ask.onchange = e => { $('duebox').hidden = !e.target.checked; if ($('offnote')) $('offnote').hidden = e.target.checked; }; }
const read = file => new Promise((yes, no) => { const r = new FileReader(); r.onload = () => yes(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = no; r.readAsDataURL(file); });
/* patikrinama prieš siunčiant, kad didelis failas nebūtų keliamas veltui */
const wrong = (d, file) => file && !file.size ? T('errors.need_file') : file?.size > MAX ? T('errors.big_file') : d.has('title') && !d.get('title').trim() ? T('errors.need_title') : d.get('ask') && !d.get('due') ? T('errors.lib_due') : '';
const values = d => ({ ...Object.fromEntries([...d].filter(([k]) => !['file', 'ask', 'due'].includes(k))), ask: !!d.get('ask'), due: d.get('due') || null });

function add() {
  form(V('add'), `${upload()}${field('title', V('name'), '', 'maxlength="200"')}${kinds('sop')}${field('label', V('label'), '', 'maxlength="40"')}${area('note', V('note'), '')}${asking(true, plus(30), V('ask'), V('askNote', { n: D.people }))}`, V('add'), async d => {
    const file = d.get('file'), bad = wrong(d, file); if (bad) return bad;
    const id = await api.lib.add(team.id, values(d), file.name, await read(file)); toast(T('saved')); location.hash = link({ id }); await load();
  });
  wireAsk();
  $('dform').file.onchange = e => { const x = $('dform').title; if (!x.value && e.target.files[0]) x.value = e.target.files[0].name.replace(/\.[^.]+$/, '').slice(0, 200); };
}
function version() {
  const d = here();
  form(V('newVersion'), `${upload()}${field('label', V('label'), '', 'maxlength="40"')}${area('changes', V('changes'), '')}${asking(d.ask, plus(30), V(d.ask ? 'askAgain' : 'ask'), d.ask ? V('askAgainNote') : V('askNote', { n: D.people }))}`, V('add'), async x => {
    const file = x.get('file'), bad = wrong(x, file); if (bad) return bad;
    await api.lib.version(d.id, d.version, values(x), file.name, await read(file)); toast(T('saved')); await load();
  });
  wireAsk();
}
function edit() {
  const d = here();
  form(V('edit'), `${field('title', V('name'), d.title, 'maxlength="200"')}${kinds(d.kind)}${area('note', V('note'), d.note)}${asking(d.ask, d.team_due || plus(30), V('ask'), V('askNote', { n: D.people }), d.ask ? V('askOff') : '')}<button type="button" class="b bad" data-do="drop">${s('remove')}</button>`, T('save'), async x => {
    const bad = wrong(x); if (bad) return bad;
    await api.lib.save(d.id, d.version, values(x)); toast(T('saved')); await load();
  });
  wireAsk();
}
function drop() { const d = here(); form(V('removeSure', { name: d.title }), `<p>${s('removeText')}</p>`, V('remove'), async () => { await api.lib.active(d.id, d.version, false); toast(V('removed')); location.hash = ''; await load(); }, 'c'); }
function confirmRead() {
  const d = here(), f = d.files[0];
  form(V('sureTitle'), `<p>${s('sureText', { name: d.title, version: ver(f) })}</p><p class="mut">${s('sureNote')}</p>`, V('sureYes'), async () => { await api.lib.read(d.id, f.no); toast(V('thanks')); await load(); });
}
async function open(b) {
  const d = here(), no = +b.dataset.id, inTab = shown(d.files.find(f => f.no === no).type), tab = inTab ? window.open('', '_blank') : null; b.disabled = true;
  try {
    const f = await api.lib.file(d.id, no), url = URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data), x => x.charCodeAt(0))], { type: f.type }));
    if (tab) tab.location = url; else { const a = document.createElement('a'); a.href = url; a.download = f.name; a.click(); }
    setTimeout(() => URL.revokeObjectURL(url), 60000); await load();
  } catch (e) { tab?.close(); console.warn(e); toast(errT(e)); }
  b.disabled = false;
}

/* ---------- priminimas ir ataskaita ---------- */
function remind() {
  const d = here(), left = report.rows.filter(r => r.account && !r.at), to = left.filter(r => r.email), none = left.filter(r => !r.email), late = d.team_due < D.today;
  const v = { name: d.title, date: d.team_due, version: ver(d.files[0]), url: location.href.split('#')[0] + link(d) }, mail = body => `mailto:?bcc=${to.map(r => encodeURIComponent(r.email)).join(',')}&subject=${encodeURIComponent(V('subject', v))}&body=${encodeURIComponent(body)}`;
  dlg.innerHTML = `<div class="in"><h2>${s('remindTitle')}</h2><p class="mut">${s('remindAuto')}</p><p>${s(report.mail ? 'remindTo' : 'remindMail', { n: to.length, all: left.length })}</p>${report.mail && none.length ? `<p class="tip warn" style="margin:0">${s('remindNo', { list: none.map(r => r.name).join(', ') })}</p>` : ''}
    <label>${s('text')}<textarea class="f" id="rtext" style="min-height:230px">${s(late ? 'bodyLate' : 'body', v)}</textarea></label><p class="err" id="derr" role="alert" hidden></p>
    <div class="ft">${to.length ? `<button class="b p" id="rmail">${s('mail')}</button><button class="b" id="rto">${s('copyTo')}</button>` : ''}<button class="b" id="rcopy">${s('copyText')}</button><button class="b" data-do="close">${t('done')}</button></div></div>`;
  dlg.showModal();
  /* vienas atidarytas langas – vienas įrašas, kad ir kelis mygtukus paspaustų */
  let noted = false; const note = async () => { if (noted || !to.length) return; noted = true; try { await api.lib.remind(d.id, to.length); } catch (e) { noted = false; console.warn(e); } };
  const copy = async (b, text) => { try { await navigator.clipboard.writeText(text); b.textContent = V('copied'); } catch { toast(T('copyFail')); return false; } return true; };
  if (to.length) {
    $('rmail').onclick = () => { const href = mail($('rtext').value); /* „Windows“ ir kai kurios pašto programos ilgesnę nuorodą nukerpa */
      if (href.length > 2000) { $('derr').textContent = V('long'); $('derr').hidden = false; return; } location.href = href; note(); };
    $('rto').onclick = async e => { if (await copy(e.target, to.map(r => r.email).join('; '))) note(); };
  }
  $('rcopy').onclick = e => copy(e.target, $('rtext').value);
  dlg.addEventListener('close', quiet, { once: true });
}
/* „Excel“ langelį, prasidedantį šiais ženklais, laikytų formule */
const cell = x => { x = String(x ?? ''); if (/^[=+\-@\t\r]/.test(x)) x = "'" + x; return '"' + x.replace(/"/g, '""') + '"'; };
function save() {
  const d = here(), f = d.files[0], lines = [[d.title, ver(f), V('noteDue', { date: d.team_due })], [], V('head'), ...report.rows.map(r => [r.name, post(r), r.at ? V('yes') : state(r) + (r.late ? `, ${V('rowLate')}` : ''), r.at && when(r.at), r.due])];
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(['\ufeff' + lines.map(x => x.map(cell).join(';')).join('\r\n')], { type: 'text/csv' })); a.download = `${V('fileName')}-${D.today}.csv`; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
}

/* ---------- veiksmai ---------- */
function closeMenus(except) { for (const e of document.querySelectorAll('.menu')) if (e !== except) { e.lastElementChild.hidden = true; e.firstElementChild.setAttribute('aria-expanded', 'false'); } }
const DO = {
  start, out: () => api.signOut(), close: () => dlg.close(), add, version, edit, drop, read: confirmRead, open, remind, save, show: b => { show = b.dataset.id; draw(); },
  restore: async b => { const d = here(); b.disabled = true; try { await api.lib.active(d.id, d.version, true); toast(T('saved')); } catch (e) { toast(errT(e)); } await load().catch(e => toast(errT(e))); },
  menu: b => { const e = b.parentElement, hide = e.lastElementChild.hidden; closeMenus(e); e.lastElementChild.hidden = !hide; b.setAttribute('aria-expanded', hide); },
};
addEventListener('click', e => { const b = e.target.closest('button[data-do]'), menu = e.target.closest('.menu'); if (!menu) closeMenus(); if (b) DO[b.dataset.do](b); });
addEventListener('keydown', e => { if (e.key === 'Escape') { const b = document.querySelector('.menu [aria-expanded=true]'); closeMenus(); b?.focus(); } });
addEventListener('hashchange', () => { if (!D) return; report = null; show = 'no'; draw(); scrollTo(0, 0); load().catch(e => toast(errT(e))); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
