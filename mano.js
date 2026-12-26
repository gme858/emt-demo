/* Paties nario profilis: dokumentai, kontaktai, mokymai, pažymėjimas. Duomenų bazė atiduoda ir keičia tik su prisijungusiu žmogumi susietą kortelę. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const t = (key, v = {}) => esc(T(key, v)), p = (key, v) => t('prof.' + key, v), m = (key, v) => t('mine.' + key, v), errT = e => T('errors.' + e?.code) || T('errors.other');
const kindName = d => d.name || T('kom.kinds')[d.kind] || d.kind, roleName = r => T('mis.roles')[r] || r, day = at => L.show(at, L.HOME).slice(0, 10);
let me = null, badge = null, courses = [];

let toastTimer = 0;
function toast(text) { $('toast').textContent = text; $('toast').hidden = false; clearTimeout(toastTimer); toastTimer = setTimeout(() => { $('toast').hidden = true; }, 5000); }

async function start() {
  try {
    if (!await api.session() || await api.code.state() === 'ask') return location.replace('app');
    const access = await api.access(); if (!access || access.must_change || access.need_code) return location.replace('app');
    const lang = access.teams[0]?.lang; if (window.TEKSTAI[lang]) window.TKalba = document.documentElement.lang = lang;
    await load();
  } catch (e) {
    console.error(e);
    $('app').innerHTML = `<main class="login"><div><p>${t('errors.other')}</p><button class="b p" data-do="start">${t('retry')}</button></div></main>`;
  }
}
async function load() {
  /* pažymėjimas ir mokymai – priedas: jų negavus profilis veikia */
  const soft = x => x.catch(e => (console.warn(e), null));
  const [a, b, c] = await Promise.all([api.profile.mine(), soft(api.crew.myBadge(true)), soft(api.training.mine()), PAZYMEJIMAS.ready()]);
  if (!a) return location.replace('app');
  me = a; badge = b; courses = c || []; draw();
}
const quiet = () => { if (me && !dlg.open && !document.hidden) load().catch(e => console.warn(e)); };

/* bad – trukdo vykti, soon – greit baigsis arba reikia atnaujinti */
const tone = d => d.state === 'gerai' ? 'good' : d.state === 'neturi' ? 'none' : d.travel && !['baigiasi', 'laukiama'].includes(d.state) ? 'bad' : 'soon';
const stateText = d => T('kom.states.' + (d.state === 'gerai' && !d.until ? 'geraiBe' : d.state), { date: d.state === 'laukiama' ? d.from : d.until });
const sendOf = kind => me.sends.find(s => s.kind === kind);
const tag = (cls, text) => `<span class="tag ${cls}">${text}</span>`;
const sentText = s => p(s.until ? 'sentUntil' : 'sentAt', { date: day(s.at), until: s.until });
const sentButtons = (s, name) => `<button class="b" data-do="send" data-kind="${esc(s.kind)}" data-id="${s.id}" data-key="s${s.id}" aria-label="${p('change')}: ${esc(name)}">${p('change')}</button><button class="b t" data-do="takeBack" data-id="${s.id}" aria-label="${p(s.status === 'back' ? 'remove' : 'takeBack')}: ${esc(name)}">${p(s.status === 'back' ? 'remove' : 'takeBack')}</button>`;

function draw() {
  const key = document.activeElement?.dataset?.key, v = me.card, list = a => a.map(d => kindName(d)).join(', ');
  const bad = me.docs.filter(d => tone(d) === 'bad'), soon = me.docs.filter(d => d.state === 'baigiasi'), wait = me.sends.filter(s => s.status === 'sent');
  const rank = d => sendOf(d.kind)?.status === 'back' ? 0 : { bad: 1, soon: 2, good: 3, none: 4 }[tone(d)];
  const row = d => {
    const s = sendOf(d.kind), name = kindName(d), need = ['bad', 'soon'].includes(tone(d)), about = [d.checked && T('prof.checked', { date: d.checked }), d.files && T('prof.copies', { n: d.files })].filter(Boolean).join(' · ');
    const act = !d.filed ? (d.kind === 'kontaktai' ? `<button class="b${need ? ' p' : ''}" data-do="editKin" data-key="k${d.kind}">${p('kinConfirm')}</button>` : '')
      : s?.status === 'sent' ? sentButtons(s, name) : `<button class="b${need || s ? ' p' : ''}" data-do="send" data-kind="${esc(d.kind)}" data-key="k${esc(d.kind)}" aria-label="${p(d.checked ? 'renew' : 'send')}: ${esc(name)}">${p(d.checked ? 'renew' : 'send')}</button>`;
    return `<div class="li"><span class="grow"><b>${esc(name)}</b>${d.travel ? ` <span class="mut">${p('must')}</span>` : ''}<span class="mut sub">${esc(about)}</span>${s?.status === 'sent' ? `<span class="mut sub">${sentText(s)}</span>` : ''}</span>${tag({ good: 'good', soon: 'soon', bad: '', none: 'none' }[tone(d)], esc(stateText(d)))}${s?.status === 'sent' ? tag('soon', p('checking')) : ''}${act}${s?.status === 'back' ? `<span class="cm">${p('fix', { text: s.comment })}</span>` : ''}</div>`;
  };
  const other = me.sends.filter(s => !s.kind).map(s => `<div class="li"><span class="grow"><b>${esc(s.title)}</b><span class="mut sub">${sentText(s)}</span></span>${s.status === 'sent' ? tag('soon', p('checking')) : ''}${sentButtons(s, s.title)}${s.status === 'back' ? `<span class="cm">${p('fix', { text: s.comment })}</span>` : ''}</div>`)
    .concat(me.others.map(f => `<div class="li"><span class="grow"><b>${esc(f.title)}</b><span class="mut sub">${p('added', { date: day(f.at) })}</span></span></div>`));
  const field = f => `<dt>${esc(T('kom.fields')[f])}</dt><dd${v[f] ? '' : ' class="mut"'}>${v[f] ? esc(v[f]) : p('empty')}</dd>`;
  const medic = me.docs.some(d => d.kind === 'licencija') || v.licence_no;
  $('app').innerHTML = `<header class="top"><a class="b" style="text-decoration:none" href="app">${t('home')}</a><h1>${p('title')}</h1><button class="b" data-do="out">${t('signOut')}</button></header><main style="max-width:860px">
    <div class="row head">${badge?.photo ? `<div class="pic"><img src="data:image/jpeg;base64,${badge.photo}" alt="${t('kom.photo.alt', { name: me.name })}"></div>` : ''}<div class="grow"><h2>${esc(me.name)}</h2><p class="mut">${esc([[roleName(me.role), ...me.also.map(roleName)].join(', '), me.team].join(' · '))}</p></div></div>
    <section class="box can ${me.ok ? 'yes' : 'no'}"><h3>${p(me.ok ? 'ok' : 'cannot')}</h3>${bad.length ? `<p>${p('why', { list: list(bad) })}</p>` : ''}${soon.length ? `<p>${p('soon', { list: list(soon) })}</p>` : ''}${me.ok && !soon.length ? `<p>${p('fine')}</p>` : ''}${wait.length ? `<p>${p('waits', { list: wait.map(s => s.title || kindName(me.docs.find(d => d.kind === s.kind) || s)).join(', ') })}</p>` : ''}</section>
    <section class="box"><h3>${p('docs')}</h3><p class="mut" style="margin:-6px 0 8px">${p('docsNote')}</p>${[...me.docs].sort((a, b) => rank(a) - rank(b)).map(row).join('')}</section>
    <section class="box"><div class="row"><div class="grow"><h3 style="margin:0">${p('others')}</h3><p class="mut">${p('othersNote')}</p></div><button class="b" data-do="send" data-key="other">${p('othersAdd')}</button></div>${other.join('') ? `<div style="margin-top:12px">${other.join('')}</div>` : ''}</section>
    <section class="box"><div class="row"><h3 class="grow" style="margin:0">${p('contacts')}</h3><button class="b" data-do="editContacts" data-key="contacts">${t('edit')}</button></div><p class="mut" style="margin:4px 0 12px">${p('contactsNote')}</p><dl>${['phone', 'email', 'workplace', 'position', 'langs', ...medic ? ['licence_no'] : []].map(field).join('')}</dl></section>
    <section class="box"><div class="row"><h3 class="grow" style="margin:0">${p('kin')}</h3><button class="b" data-do="editKin" data-key="kin">${t('edit')}</button></div><p class="mut" style="margin:4px 0 12px">${p('kinNote')}</p><div class="kins">${[1, 2].map(n => n === 1 || v.kin2_name || v.kin2_phone ? `<dl>${['name', 'rel', 'phone'].map(f => field(`kin${n}_${f}`)).join('')}</dl>` : '').join('')}</div></section>
    ${window.MOKYMAI(courses, true)}
    ${!badge ? '' : `<section class="box"><h3>${p('badge')} ${tag(!badge.code ? 'none' : badge.valid ? 'good' : '', !badge.code ? m('soon') : m(badge.valid ? 'valid' : 'over', { date: badge.until }))}</h3>${!badge.code ? `<p class="mut">${m('noneText')}</p>` : `<div class="badges"><figure>${PAZYMEJIMAS.front(badge)}<figcaption>${m('front')}</figcaption></figure><figure>${PAZYMEJIMAS.back(badge)}<figcaption>${m('back')}</figcaption></figure></div>`}</section>`}</main>`;
  if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
}

/* ---------- dialogai ---------- */
const dlg = $('dlg');
dlg.addEventListener('close', () => { dlg.innerHTML = ''; });
/* go grąžina klaidos tekstą arba nieko (langas užsidaro) */
function form(title, body, button, go) {
  dlg.innerHTML = `<div class="in"><h2>${esc(title)}</h2><form id="dform" novalidate style="display:grid;gap:14px">${body}<p class="err" id="derr" role="alert" hidden></p><div class="ft"><button type="button" class="b" data-do="close">${t('cancel')}</button><button class="b p" id="dsend">${esc(button)}</button></div></form></div>`;
  dlg.showModal(); dlg.scrollTop = 0; $('dform').querySelector('input,button')?.focus();
  $('dform').onsubmit = async e => {
    e.preventDefault(); const b = $('dsend'), err = $('derr'); b.disabled = true; err.hidden = true;
    let r; try { r = await go(new FormData(e.target)); } catch (x) { console.warn(x); r = errT(x); if (x.code === 'conflict') { dlg.close(); toast(r); return quiet(); } }
    b.disabled = false; if (r) { err.textContent = r; err.hidden = false; } else dlg.close();
  };
}
/* be data-kind – kitas dokumentas su savo pavadinimu */
function send(b) {
  const d = me.docs.find(x => x.kind === b.dataset.kind), was = d ? sendOf(d.kind) : me.sends.find(s => s.id === b.dataset.id);
  form(d ? kindName(d) : T('prof.othersAdd'), `<p class="mut">${p('demo')}</p>${was?.status === 'back' ? `<p class="tip warn" style="margin:0">${p('fix', { text: was.comment })}</p>` : ''}${d?.health ? `<p class="tip" style="margin:0">${p('health')}</p>` : ''}
    ${d ? '' : `<label>${p('name')}<input class="f" name="title" maxlength="120" autocomplete="off" value="${esc(was?.title)}"></label>`}
    <label>${p('file')}<input class="f" style="padding-top:10px" type="file" name="file" accept="application/pdf,image/jpeg,image/png"></label>
    ${!d ? '' : d.yearly ? `<p class="mut">${p('yearly')}</p>` : `<label>${p(d.dated ? 'until' : 'untilOpt')}<input class="f" type="date" name="until" min="${me.today}" value="${esc(was?.until)}"></label>`}`, T('prof.send'), async data => {
    const file = data.get('file'), until = data.get('until') || '', title = (data.get('title') || '').trim();
    if (!d && !title) return T('errors.need_title'); if (!file?.size) return T('errors.need_file');
    if (d && !d.yearly && ((d.dated && !until) || $('dform').elements.until.validity.badInput)) return T('errors.need_date');
    if (until && until < me.today) return T('errors.old_until');
    await api.profile.send({ from: was?.id, kind: d?.kind, title, until, ...await FAILAS.read(file) });
    toast(T('prof.sent')); await load();
  });
}
function takeBack(b) {
  const s = me.sends.find(x => x.id === b.dataset.id), name = s.title || kindName(me.docs.find(d => d.kind === s.kind) || s);
  form(T('prof.' + (s.status === 'back' ? 'removeTitle' : 'takeTitle')), `<p>${p(s.status === 'back' ? 'removeText' : 'takeText', { name })}</p>`, T('prof.' + (s.status === 'back' ? 'remove' : 'takeBack')), async () => { await api.profile.takeBack(s.id); toast(T(s.status === 'back' ? 'saved' : 'prof.taken')); await load(); });
}
const input = (f, type = 'text') => `<label>${esc(T('kom.fields')[f])}<input class="f" name="${f}" type="${type}" maxlength="200" autocomplete="off" value="${esc(me.card[f])}"></label>`;
function saveCard(part) {
  const from = me.card;
  return async data => { await api.profile.save(from, part, Object.fromEntries([...data].map(([k, x]) => [k, x.trim()]))); toast(T('saved')); await load(); };
}
const editContacts = () => form(T('prof.contacts'), `<p class="mut">${p('demo')}</p>${input('phone', 'tel')}${input('email', 'email')}${input('workplace')}${input('position')}${input('langs')}`, T('save'), saveCard('contacts'));
const editKin = () => form(T('prof.kin'), `<p class="mut">${p('demo')} ${p('kinMust')}</p>${[1, 2].map(n => `<fieldset class="doc"><legend>${t('kom.kinN', { n })}</legend>${input(`kin${n}_name`)}${input(`kin${n}_rel`)}${input(`kin${n}_phone`, 'tel')}</fieldset>`).join('')}`, T('prof.kinSave'), saveCard('kin'));

const DO = { start, out: () => api.signOut(), close: () => dlg.close(), send, takeBack, editContacts, editKin };
addEventListener('click', e => { const b = e.target.closest('button[data-do]'); if (b) DO[b.dataset.do](b); });
addEventListener('focus', quiet); addEventListener('online', quiet);
start();
})();
