/* Kvietimai į mokymus: kita organizacija kviečia, nariai atsako, instruktorius atrenka. Piešiama Mokymų lange (mokymai.js perduoda savo įrankius).
   Adresai: #i/<kvietimas> (narys), #kvietimai, #v/<kvietimas> (instruktorius), #sveciai (Mokymų administratorius). Svečio puslapis (svecias.js) naudoja
   tą pačią formą ir aprašymą. Kas ką mato, sprendžia duomenų bazė. */
window.KVIETIMAI = ({ esc, t, btn, tag, head, form, field, help, options, read, certFile, sendCert, errT, toast, reload, edit, kept }) => {
  const api = window.EMT.calls, I = (key, v) => T('kv.' + key, v), k = (key, v) => esc(I(key, v)), who = x => T('mok.who')[x];
  let mine = [], list = null, guests = [];
  const load = async (team, level) => { [mine, list, guests] = await Promise.all([api.mine(), level >= 1 ? api.state(team) : null, level >= 3 ? api.guests(team) : []]); };
  const when = c => I(c.from === c.to ? 'date' : 'dates', { from: c.from, to: c.to }), sure = x => x.answer === 'yes' || x.answer === 'maybe';
  const back = (href, name) => `<a class="back" href="#${href}">← ${esc(name)}</a>`;
  const go = async (text, what, ...args) => { const r = await api[what](...args); await reload(); if (text) toast(text); return r; };
  const facts = (c, more = '') => `<section class="box"><h3>${k('facts')}</h3>${c.about ? `<p style="white-space:pre-line;overflow-wrap:anywhere">${esc(c.about)}</p>` : ''}<dl style="margin-top:14px">${[['org', c.org], ['when', when(c)], ['place', c.place], ['by', c.by], ['places', c.places], ['hours', c.hours], ['cost', I('pays')[c.pays]]].filter(x => x[1]).map(([id, v]) => `<dt>${k(id)}</dt><dd>${esc(v)}</dd>`).join('')}${more}</dl>
    ${c.file || c.url ? `<div class="row" style="margin-top:14px">${c.file ? btn('callFile', I('file'), '', c.id, c.file) : ''}${/^https:\/\//.test(c.url) ? `<a class="b go" href="${esc(c.url)}" target="_blank" rel="noopener noreferrer">${k('linkOpen')}</a>` : ''}</div>` : ''}</section>`;

  /* ---------- narys ---------- */
  const myTag = c => c.state === 'cancelled' ? tag(I('cancelled')) : c.went ? tag(I('went'), 'good') : c.can && c.stale ? tag(I('confirm'), 'soon') : c.picked === true ? tag(I('picked'), 'good') : c.picked === false ? tag(I('notPicked'), 'none')
    : c.answer ? tag(I('answers')[c.answer], c.answer === 'no' ? 'none' : 'good') : c.can ? tag(I('toAnswer'), 'soon') : '';
  const mineBox = () => mine.length ? `<section class="box"><h3>${k('mine')}</h3>${mine.map(c => `<a class="li go" href="#i/${esc(c.id)}" data-key="i${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${esc([I('from', { org: c.org }), when(c), c.can && I('answerBy', { date: c.by })].filter(Boolean).join(' · '))}</span></span>${myTag(c)}</a>`).join('')}</section>` : '';
  const answerBtns = c => `<div class="row">${Object.entries(I('answers')).map(([id, name]) => btn('callAnswer', name, id === 'yes' ? 'p' : '', id, c.title)).join('')}</div>`;
  const note = c => c.note ? `<p class="mut">${k('myNote', { note: c.note })}</p>` : '';
  function myState(c) {
    const box = (name, text, cls = '') => `<section class="box hero ${cls}"><h2>${k(name)}</h2><p>${text}</p>`;
    if (c.state === 'cancelled') return `<p class="box">${k('cancelledText')}</p>`;
    if (c.went) { const s = c.cert?.status; return `<section class="box part2"><div class="row"><h3 class="grow">${k('cert')}</h3>${s ? tag(T('mok.' + { ok: 'certOk', sent: 'certSentTag', back: 'certBackTag' }[s]), { ok: 'good', sent: 'soon', back: '' }[s]) : ''}</div>${s ? `${s === 'back' ? `<p class="tip warn" style="margin:0">${esc(T('mok.certBack', { note: c.cert.note }))}</p>` : ''}<p class="mut">${esc(T('mok.certFile', { name: c.cert.name }))}</p>` : `<p>${k('certMay')}</p>`}${s === 'ok' ? '' : `<div class="row">${btn('callCert', T('mok.' + (s === 'sent' ? 'certSwap' : 'certAdd')), s ? '' : 'p', c.id)}</div>`}</section>`; }
    if (c.can && (!c.answer || c.stale)) return `${box('wanted', k(c.stale ? 'moved' : 'wantedText', { date: c.by }))}${c.answer ? `<p>${k('my', { answer: I('answers')[c.answer] })}</p>${note(c)}` : ''}<div style="margin-top:16px">${answerBtns(c)}</div></section>`;
    if (!c.answer) return `<p class="box">${k('late', { date: c.by })}</p>`;
    const told = c.picked === true ? box('picked', k('pickedText')) : c.picked === false ? box('notPicked', k('notPickedText')) : `<section class="box">`;
    return `${told}<p><b>${k('my', { answer: I('answers')[c.answer] })}</b></p>${note(c)}${c.picked === null && sure(c) ? `<p class="mut">${k('waitPick')}</p>` : ''}${c.can ? `<div class="row" style="margin-top:14px">${btn('callChange', I('change'), '', c.id)}</div>` : c.quit ? `<div class="row" style="margin-top:14px">${btn('callAnswer', I('quit'), 'bad', 'no')}</div>` : ''}</section>`;
  }
  let open = ''; /* kvietimas, kurio langas atidarytas */
  const myPage = id => { const c = mine.find(x => x.id === id); open = id; return `<div class="narrow">${back('mano', T('mok.all').mano)}${c ? `${head(c.title, myTag(c), I('from', { org: c.org }))}${myState(c)}${facts(c)}` : `<p class="box">${k('gone')}</p>`}</div>`; };
  const answer = (c, a) => form(I('answers')[a], `<p>${esc(c.title)}, ${esc(when(c))}</p><label>${k('note')}<textarea class="f" name="note" maxlength="500">${esc(c.note)}</textarea></label>${help(I('noteHelp'))}`, I('send'), async d => { await go(I('sent'), 'answer', c.id, a, d.get('note').trim()); }, a === 'no' ? 'c' : 'p');

  /* ---------- instruktorius ---------- */
  const one = id => list.find(c => c.id === id), stTag = c => { const s = c.state === 'open' && c.told ? 'told' : c.state; return tag(I('states')[s], { draft: 'soon', offered: 'soon', open: 'good', told: 'good' }[s] || 'none'); };
  const by = (c, a) => c.people.filter(x => a === 'none' ? !x.answer && x.own : x.answer === a), sum = c => I('sum', { yes: by(c, 'yes').length, maybe: by(c, 'maybe').length, no: by(c, 'no').length, none: by(c, 'none').length });
  const pickedN = c => c.people.filter(x => x.picked).length, pickText = c => c.places ? I('pickedOf', { n: pickedN(c), all: c.places }) : I('pickedN', { n: pickedN(c) });
  const listPage = () => `${head(I('title'), edit() ? btn('callNew', I('new'), 'p') : '')}${list.length ? `<section class="box">${list.map(c => `<a class="li go" href="#v/${esc(c.id)}" data-key="${esc(c.id)}"><span class="grow"><b>${esc(c.title)}</b><span class="mut">${esc([c.org, when(c), c.state === 'open' && I('answerBy', { date: c.by })].filter(Boolean).join(' · '))}</span>${c.state === 'open' ? `<span class="mut">${esc(sum(c))}</span>` : ''}</span>${stTag(c)}</a>`).join('')}</section>` : `<p class="box">${k(edit() ? 'none' : 'noneSee')}</p>`}`;
  const role = x => T('mis.roles')[x.role] || x.role || '';
  function row(c, x) {
    const on = edit() && c.state === 'open' && (sure(x) || x.picked);
    return `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc([role(x), x.note].filter(Boolean).join(' · '))}</span></span>${x.stale && c.state === 'open' ? tag(I('stale'), 'soon') : ''}${'docs' in x ? tag(I(x.docs ? 'docsOk' : 'docsBad'), x.docs ? 'good' : 'soon') : ''}${!x.answer && !x.account ? tag(I('noAccount'), 'none') : ''}${x.picked && c.state === 'open' ? tag(I('pickedTag'), 'good') : ''}${on ? btn(x.picked ? 'callUnpick' : 'callPick', I(x.picked ? 'unpick' : 'pick'), '', x.id, x.name) : ''}</div>`;
  }
  function onePage(id) {
    const c = one(id), top = back('kvietimai', I('all')); open = id; if (!c) return `${top}<p class="box">${k('gone')}</p>`;
    const on = edit(), live = c.state === 'open', offer = c.state === 'offered', began = c.from <= c.today, went = c.people.filter(x => x.went);
    return `${top}${head(c.title, `${stTag(c)}${on && ['draft', 'offered', 'open'].includes(c.state) ? btn('callEdit', I('edit'), '', c.id) : ''}`, I('from', { org: c.org }))}
      ${offer ? `<section class="box hero"><h3>${k('offer', { name: c.guest })}</h3><p>${k('offerText')}</p></section>` : ''}
      ${on ? `<div class="row">${c.state === 'draft' || offer ? btn('callPublish', I('publish'), 'p', c.id) : ''}${offer ? btn('callBack', I('back'), 'bad', c.id) : ''}${live && !c.told && !began ? btn('callTell', I('tell'), pickedN(c) ? 'p' : '', c.id) : ''}${live && began || c.state === 'done' ? btn('callDone', I(live ? 'done' : 'doneFix'), live ? 'p' : '', c.id) : ''}${c.training ? `<a class="b go" href="#r/${esc(c.training)}">${k('certs')}</a>` : ''}</div>${live && c.told ? `<p class="mut">${k('toldText')}</p>` : ''}` : ''}
      ${c.state === 'done' ? `<section class="box"><h3>${k('wentList')}: ${went.length}</h3>${went.map(x => `<div class="li"><span class="grow"><b>${esc(x.name)}</b><span class="mut">${esc(role(x))}</span></span></div>`).join('')}</section>` : ''}
      ${c.state === 'draft' || offer ? '' : `<section class="box"><div class="row"><h3 class="grow">${k('people')}</h3><b>${esc(pickText(c))}</b></div><p class="mut">${esc(sum(c))}</p>${Object.entries(I('groups')).map(([a, name]) => by(c, a).length ? `<h4>${esc(name)}: ${by(c, a).length}</h4>${by(c, a).map(x => row(c, x)).join('')}` : '').join('')}</section>`}
      ${facts(c, `<dt>${k('who')}</dt><dd>${esc(who(c.who))}</dd>${c.guest ? `<dt>${k('guest')}</dt><dd>${esc(c.guest)}</dd>` : ''}`)}${c.guest && on && !offer && c.state !== 'cancelled' ? `<section class="box"><div class="row"><span class="grow"><b>${k(c.share ? 'shareOn' : 'shareOff')}</b><span class="mut" style="display:block">${k('shareText')}</span></span>${btn('callShare', I(c.share ? 'shareStop' : 'shareGo'), '', c.id)}</div></section>` : ''}${on && live ? `<div>${btn('callCancel', I('cancel'), 'bad', c.id)}</div>` : ''}`;
  }
  /* mokymai kelioms dienoms: pabaigos neįrašius, laikoma viena diena */
  /* guest – pildo svečias: organizacija jau žinoma, o kam mokymai skirti, nusprendžia komanda */
  function callForm(c, team, guest) {
    const { cand, ...people } = T('mok.who');
    form(guest ? T(c ? 'sv.edit' : 'sv.new') : I(c ? 'edit' : 'new'), `${guest || c?.guest ? '' : field('org', I('orgIn'), c?.org, 'maxlength="120"') + help(I('orgHelp'))}${field('title', I('name'), c?.title, 'maxlength="120"')}<div class="row" style="align-items:flex-end">${field('from', I('start'), c?.from, 'type="date"')}${field('to', I('end'), c?.to, 'type="date"')}</div>${field('by', I('byIn'), c?.by, 'type="date"')}${c?.state === 'open' ? help(I('movedHelp')) : ''}
      ${field('place', I('place'), c?.place, 'maxlength="200"')}${guest ? '' : `<label>${k('who')}<select class="f" name="who">${options(people, c?.who || 'all')}</select></label>`}<label>${k('cost')}<select class="f" name="pays">${options(guest ? T('sv.pays') : I('pays'), c?.pays || 'ask')}</select></label>${field('places', guest ? T('sv.placesIn') : I('placesIn'), c?.places, 'type="number" inputmode="numeric" min="1" max="500"')}${field('hours', I('hoursIn'), c?.hours, 'type="number" inputmode="decimal" min="0.5" max="999" step="0.5"')}
      <label>${k('about')}<textarea class="f" name="about" rows="5" maxlength="3000">${esc(c?.about)}</textarea></label>${help(I('aboutHelp'))}${field('url', I('urlIn'), c?.url, 'type="url" inputmode="url" maxlength="500" placeholder="https://"')}<label>${guest ? esc(T(c?.file ? 'sv.fileNew' : 'sv.fileIn')) : k(c?.file ? 'fileNew' : 'fileIn')}<input class="f" style="padding-top:10px" type="file" name="file" accept=".pdf,.jpg,.jpeg,.png,.docx,.xlsx,.pptx"></label>${help(I('fileHelp'))}`, T('save'), async d => {
      const v = n => (d.get(n) ?? '').trim(), p = { org: v('org'), title: v('title'), from: v('from'), to: v('to') || v('from'), by: v('by'), place: v('place'), who: v('who'), pays: v('pays'), places: +v('places') || null, hours: +v('hours') || null, about: v('about'), url: v('url') }, f = d.get('file');
      if (!p.org && !guest && !c?.guest) return T('errors.need_org'); if (!p.title) return T('errors.need_title'); if (!p.from || !p.by) return T('errors.need_call_dates'); if (f?.size > 5242880) return T('errors.big_file');
      if (guest) return guest(p, f?.size ? f.name : '', f?.size ? await read(f) : '');
      const id = await go(c ? T('saved') : I('made'), 'save', team, c?.id ?? null, c?.version ?? null, p, f?.size ? f.name : '', f?.size ? await read(f) : ''); if (!c) location.hash = 'v/' + id;
    }, 'p', true);
  }
  function doneForm(c) {
    const fix = c.state === 'done', on = x => fix ? x.went : x.picked, rows = [...c.people.filter(on), ...c.people.filter(x => !on(x))];
    form(I(fix ? 'doneFix' : 'done'), `<p>${k('doneText')}</p>${fix ? `<p class="tip">${k('doneFixText')}</p>` : ''}${field('hours', I('hoursIn'), c.hours, 'type="number" inputmode="decimal" min="0.5" max="999" step="0.5"')}<div class="ticks">${rows.map(x => `<label class="switch"><input type="checkbox" name="who" value="${esc(x.id)}"${on(x) ? ' checked' : ''}><span>${esc(x.name)}<span class="mut">${esc(role(x))}</span></span></label>`).join('')}</div>`, T('save'), async d => {
      const ids = d.getAll('who'); if (!ids.length) return T('errors.record_who'); await go(I('doneSaved', { n: ids.length }), 'done', c.id, c.version, ids, +d.get('hours') || null);
    });
  }
  const pick = (id, on, b) => { b.disabled = true; return go('', 'pick', open, id, on).catch(e => { console.warn(e); toast(errT(e)); return reload(); }); };
  const DO = {
    callAnswer: a => answer(mine.find(c => c.id === open), a), callChange: id => { const c = mine.find(x => x.id === id); form(I('change'), `<div class="pick">${Object.entries(I('answers')).map(([a, name]) => `<label><input type="radio" name="a" value="${a}"${c.answer === a ? ' checked' : ''}><span>${esc(name)}</span></label>`).join('')}</div><label>${k('note')}<textarea class="f" name="note" maxlength="500">${esc(c.note)}</textarea></label>${help(I('noteHelp'))}`, I('send'), async d => { await go(I('sent'), 'answer', c.id, d.get('a'), d.get('note').trim()); }); },
    callFile: (id, b) => kept(b, (mine.find(c => c.id === id) || one(id)).type, () => api.file(id)),
    callCert: id => { const c = mine.find(x => x.id === id); form(T('mok.certAdd'), certFile(), T('mok.certGo'), d => sendCert(d, async (name, data) => { await window.EMT.training.proofSend(c.training, null, name, data); await reload(); toast(T('mok.certGone')); })); },
    callNew: () => callForm(null, team()), callEdit: id => callForm(one(id), team()), callPick: (id, b) => pick(id, true, b), callUnpick: (id, b) => pick(id, false, b), callDone: id => doneForm(one(id)),
    callPublish: id => { const c = one(id); form(I('publishSure', { name: c.title }), `<p>${k('publishText', { who: KALBA.low(who(c.who)) })}</p>`, I('publish'), async () => { await go(I('published'), 'to', c.id, c.version, 'open'); }); },
    callCancel: id => { const c = one(id); form(I('cancelSure', { name: c.title }), `<p>${k('cancelText')}</p>`, I('cancel'), async () => { await go(I('cancelDone'), 'to', c.id, c.version, 'cancelled'); }, 'c'); },
    callTell: id => { const c = one(id); if (!pickedN(c)) return toast(T('errors.call_nobody')); form(I('tellSure'), `<p>${k('tellText', { n: pickedN(c) })}</p>`, I('tell'), async () => { await go(I('tellDone'), 'tell', c.id, c.version); }); },
  };
  Object.assign(DO, {
    callBack: id => { const c = one(id); form(I('backSure', { name: c.title }), `<label>${k('backWhy')}<textarea class="f" name="note" maxlength="500"></textarea></label>${help(I('backHelp'))}`, I('back'), async d => { const n = d.get('note').trim(); if (!n) return T('errors.proof_note'); await go(I('backDone'), 'back', c.id, c.version, n); location.hash = 'kvietimai'; }, 'c'); },
    callShare: (id, b) => { const c = one(id), send = () => go(T('saved'), 'share', c.id, c.version, !c.share); if (c.share) { b.disabled = true; return send().catch(e => { console.warn(e); toast(errT(e)); return reload(); }); } form(I('shareSure'), `<p>${k('shareSureText', { org: c.org })}</p>`, I('shareGo'), async () => { await send(); }); },
    guestNew: () => guestForm(), guestEdit: id => guestForm(guests.find(g => g.id === id)),
    guestInvite: id => { const g = guests.find(x => x.id === id); form(I(g.joined ? 'linkNewSure' : 'linkSure'), `<p>${k(g.joined ? 'linkNewText' : 'linkText', { name: g.name })}</p>`, I('linkGo'), async () => { showLink(g, await go('', 'guestInvite', id)); return ''; }); },
    guestOff: id => { const g = guests.find(x => x.id === id); form(I('offSure', { name: g.name }), `<p>${k('offText')}</p>`, I('off'), async () => { await go(I('offDone'), 'guestActive', g.id, g.version, false); }, 'c'); },
    guestOn: (id, b) => { const g = guests.find(x => x.id === id); b.disabled = true; return go(I('onDone'), 'guestActive', g.id, g.version, true).catch(e => { console.warn(e); toast(errT(e)); return reload(); }); },
    guestCopy: async () => { try { await navigator.clipboard.writeText(link); toast(I('linkCopied')); } catch { document.getElementById('glink')?.select(); } },
  });

  /* ---------- svečiai ---------- */
  let link = '';
  const guestTag = g => g.over ? tag(I('guestStates').over) : !g.active ? tag(I('guestStates').off, 'none') : g.joined ? tag(I('guestStates').on, 'good') : tag(I('guestStates')[g.invited ? 'sent' : 'new'], 'soon');
  const guestPage = () => `${head(I('guests'), btn('guestNew', I('guestNew'), 'p'), I('guestsText'))}${guests.length ? `<section class="box">${guests.map(g => `<div class="li"><span class="grow"><b>${esc(g.name)}</b><span class="mut">${esc([g.org, I('until', { date: g.until }), g.username && I('login', { name: g.username }), I('callsN', { n: g.calls })].filter(Boolean).join(' · '))}</span></span>${guestTag(g)}${g.active && !g.over ? btn('guestInvite', I(g.joined ? 'linkNew' : 'linkMake'), g.joined || g.invited ? '' : 'p', g.id, g.name) : ''}${btn('guestEdit', I('edit'), '', g.id, g.name)}${g.active ? btn('guestOff', I('off'), 'bad', g.id, g.name) : btn('guestOn', I('on'), '', g.id, g.name)}</div>`).join('')}</section>` : `<p class="box">${k('guestsNone')}</p>`}`;
  function guestForm(g) {
    form(I(g ? 'guestEdit' : 'guestNew'), `${field('name', I('guestName'), g?.name, 'maxlength="100"')}${field('org', I('guestOrg'), g?.org, 'maxlength="120"')}${field('until', I('guestUntil'), g?.until, 'type="date"')}${help(I('guestUntilHelp'))}`, T('save'), async d => {
      const p = { name: d.get('name').trim(), org: d.get('org').trim(), until: d.get('until') || null };
      if (!p.name) return T('errors.bad_name'); if (!p.org) return T('errors.need_guest_org'); if (!p.until) return T('errors.guest_until');
      await go(g ? T('saved') : I('guestMade'), 'guestSave', team(), g?.id ?? null, g?.version ?? null, p);
    });
  }
  /* raktas rodomas vieną kartą: duomenų bazėje lieka tik jo maiša */
  function showLink(g, key) {
    link = new URL('svecias#k=' + key, location.href).href;
    /* naujas langas atveriamas tik užsidarius ankstesniam, kitaip jo turinys būtų išvalytas */
    document.getElementById('dlg').addEventListener('close', () => form(I('linkReady'), `<p>${k('linkReadyText', { name: g.name })}</p><input class="f" id="glink" readonly aria-label="${k('linkReady')}" value="${esc(link)}"><div><button type="button" class="b p" data-do="guestCopy">${k('linkCopy')}</button></div>`, T('done'), async () => { link = ''; }, ''), { once: true });
  }
  let team = () => '';
  return { DO, load: (id, level) => { team = () => id; return load(id, level); }, guestPage, callForm, facts, stTag, when, mineBox, myPage, listPage, onePage, any: () => mine.length > 0 };
};
