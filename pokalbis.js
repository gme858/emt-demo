/* Pokalbis su kandidatu: planavimas, klausimų šablonas, rezultatas. Naudoja Atranka (atranka.js) ir kandidato puslapis (kandidatas.js).
   Teises ir sutampančius laikus tikrina duomenų bazė. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, L = window.LAIKAS;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const p = (key, v = {}) => esc(T('atr.talk.' + key, v)), P = (key, v) => T('atr.talk.' + key, v);
const cap = s => s.replace(/^./, c => c.toUpperCase());

/* „Antradienis, sausio 5 d., 14:00–14:45“ */
const when = x => `${cap(L.day(new Date(x.at), L.HOME))}, ${L.time(new Date(x.at), L.HOME)}–${L.time(new Date(+new Date(x.at) + x.minutes * 6e4), L.HOME)}`;
const who = x => [...x.names || [], x.others].filter(Boolean).join(', ');
const link = s => /^https:\/\/\S+$/.test(s) ? `<a class="lnk" href="${esc(s)}" target="_blank" rel="noopener noreferrer">${esc(s)}</a>` : esc(s);
const facts = x => `<dl><dt>${p('when')}</dt><dd><b>${esc(when(x))}</b></dd><dt>${p('how')}</dt><dd>${p(x.remote ? 'remote' : 'live')}</dd><dt>${p('place')}</dt><dd${x.place ? '' : ' class="mut"'}>${x.place ? link(x.place) : p('noPlace')}</dd><dt>${p('who')}</dt><dd>${esc(who(x))}</dd></dl>`;

/* failas asmeniniam kalendoriui; vėlesnė versija tą patį įrašą pakeičia */
function ics(x, title) {
  const file = x.file || 'pokalbis';
  const at = d => new Date(d).toISOString().replace(/[-:]|\.\d+/g, ''), text = s => s.replace(/[\\;,]/g, '\\$&').replace(/\r?\n/g, '\\n');
  /* ilgesnė nei 75 baitų eilutė perkeliama */
  const fold = s => { const out = []; let line = '', n = 0; for (const c of s) { const b = new TextEncoder().encode(c).length; if (n + b > 73) { out.push(line); line = ' '; n = 1; } line += c; n += b; } return [...out, line].join('\r\n'); };
  const body = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//LEMTis//Pokalbis//LT', 'BEGIN:VEVENT', `UID:${file}-${x.uid}@lemtis`, `SEQUENCE:${x.version || 0}`, `DTSTAMP:${at(Date.now())}`, `DTSTART:${at(x.at)}`, `DTEND:${at(+new Date(x.at) + x.minutes * 6e4)}`, `SUMMARY:${text(title)}`, ...x.place ? [`LOCATION:${text(x.place)}`] : [], 'END:VEVENT', 'END:VCALENDAR'];
  const url = URL.createObjectURL(new Blob([body.map(fold).join('\r\n') + '\r\n'], { type: 'text/calendar' })), a = document.createElement('a');
  a.href = url; a.download = file + '.ics'; document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(url), 60000);
}

/* ---------- Atrankos lange ---------- */
const settled = x => ['skip', 'done'].includes(x?.status);
const outcome = x => `<span class="tag ${{ yes: 'good', maybe: 'soon', no: '' }[x.outcome]}">${p('outcomes.' + x.outcome)}</span>`;
const markTag = m => m ? `<span class="tag ${{ good: 'good', doubt: 'soon', bad: '' }[m]}">${p('marks.' + m)}</span>` : `<span class="tag none">${p('noMark')}</span>`;
/* now – kandidatas dabar yra pokalbio etape: tada sprendimas dėl pokalbio yra pagrindinis veiksmas */
function section(x, now, stageName) {
  const b = (act, name, cls = '') => `<button class="b ${cls}" data-do="${act}" data-key="${act}">${p(name)}</button>`, row = l => `<div class="row" style="margin-top:14px">${l.join('')}</div>`;
  const past = x?.at && Date.parse(x.at) <= Date.now(), s = x?.status;
  const body = !x ? `<p>${p(now ? 'decide' : 'notYet', { name: stageName })}</p>${row([b('talkPlan', 'yes', now ? 'p' : ''), b('talkSkip', 'no')])}`
    : s === 'skip' ? `<p><b>${p('skipped')}</b> ${esc(x.reason)}</p>${row([b('talkPlan', 'yesAfter')])}`
    : s === 'missed' ? `<p><b>${p('missed')}</b> ${p('missedText')}</p>${row([b('talkPlan', 'again', 'p'), b('talkSkip', 'no')])}`
    : s === 'planned' ? `${facts(x)}${x.marks.length || x.summary ? `<p class="mut">${p('started')}</p>` : ''}${row([b('talkMark', past || x.marks.length ? 'result' : 'open', past ? 'p' : ''), b('talkPlan', 'move'), ...past ? [b('talkMiss', 'miss')] : [], b('talkIcs', 'ics'), b('talkSkip', 'no')])}`
    : `<p>${outcome(x)} <span class="mut">${p('doneBy', { date: L.show(x.done_at, L.HOME), by: x.done_by })}</span></p><p class="pre">${esc(x.summary)}</p>${x.clarify ? `<p class="tip warn pre" style="margin:0"><b>${p('clarify')}:</b> ${esc(x.clarify)}</p>` : ''}
      <details data-part="talk"><summary>${p('topics')}</summary>${x.marks.map(m => `<div class="li"><span class="grow"><b>${esc(m.name)}</b><span class="mut sub">${esc(m.note)}</span></span>${markTag(m.mark)}</div>`).join('')}<p class="mut">${esc(when(x))}. ${esc(who(x))}</p></details>
      ${row([b('talkMark', 'change'), ...x.outcome === 'maybe' ? [b('talkPlan', 'second')] : []])}`;
  return `<section class="box" id="talk"><h3>${p('title')}</h3>${body}</section>`;
}

/* ctx: { form, saved, id, name, talk, people, topics, move, lack } – langas atranka.js */
function plan(c) {
  const x = c.talk, on = x?.people?.length ? x.people : c.people.filter(y => y.me).map(y => y.id), again = x?.status === 'done' || x?.status === 'missed';
  const tick = y => `<label class="tick"><input type="checkbox" name="people" value="${esc(y.id)}"${on.includes(y.id) ? ' checked' : ''}><span>${esc(y.name)}</span></label>`, len = x?.minutes || 45;
  c.form(T('atr.talk.planTitle', { name: c.name }), `<div class="two2"><label>${p('at')}<input class="f" type="datetime-local" name="at" value="${x?.at && !again ? L.toField(x.at, L.HOME) : ''}"></label>
      <label>${p('length')}<select class="f" name="minutes">${[...new Set([30, 45, 60, 90, len])].sort((a, b) => a - b).map(n => `<option value="${n}"${n === len ? ' selected' : ''}>${p('min', { n })}</option>`).join('')}</select></label></div>
    <fieldset class="pick"><legend>${p('how')}</legend>${['live', 'remote'].map(k => `<label><input type="radio" name="how" value="${k}"${(k === 'remote') === !!x?.remote ? ' checked' : ''}>${p(k)}</label>`).join('')}</fieldset>
    <label>${p('placeField')}<input class="f" name="place" maxlength="500" autocomplete="off" value="${esc(x?.place)}"></label>
    <fieldset class="pick many"><legend>${p('who')}</legend>${c.people.map(tick).join('')}</fieldset>
    <label>${p('others')}<input class="f" name="others" maxlength="200" autocomplete="off" value="${esc(x?.others)}"></label><p class="mut">${p('planNote')}</p>`, [[T('save'), 'p', async d => {
    if (!d.get('at')) return T('errors.need_time'); if (!d.getAll('people').length) return T('errors.need_people');
    await api.selection.talk.plan(c.id, x?.version || 0, { at: L.fromField(d.get('at'), L.HOME), minutes: +d.get('minutes'), remote: d.get('how') === 'remote', place: d.get('place'), others: d.get('others'), people: d.getAll('people') }); await c.saved();
  }]]);
}
/* nusprendus, kad pokalbio nereikia, iš jo etapo iškart einama toliau */
function skip(c) {
  c.form(P('skipTitle'), `<p>${c.next ? p('skipNext', { name: c.next.name }) : p('skipText')}</p>${c.lack}<label>${p('reason')}<textarea class="f" name="reason" maxlength="500"></textarea></label>`, [[P(c.next ? 'skipGo' : 'skipYes'), 'p', async d => {
    if (!d.get('reason').trim()) return T('errors.need_reason');
    await api.selection.talk.skip(c.id, c.talk?.version || 0, d.get('reason')); if (c.next) await c.move(c.next.id); await c.saved();
  }]]);
}
const miss = c => c.form(P('missTitle'), `<p>${p('missText')}</p>`, [[P('missYes'), 'p', async () => { await api.selection.talk.miss(c.id, c.talk.version); await c.saved(); }]]);
/* temos iš šablono; anksčiau įvertintos, bet iš šablono pašalintos temos lieka gale */
function mark(c) {
  const x = c.talk, done = x.status === 'done', of = id => x.marks.find(m => m.id === id), list = [...done && x.marks.length ? [] : c.topics, ...x.marks.filter(m => done || !c.topics.some(q => q.id === m.id))].map(q => ({ ask: c.topics.find(y => y.id === q.id)?.ask, ...q, ...of(q.id) || { mark: null, note: '' }, name: of(q.id)?.name || q.name }));
  const radio = (name, group, value, now) => `<label><input type="radio" name="${name}" value="${value}"${value === now ? ' checked' : ''}><span>${p(group + '.' + value)}</span></label>`;
  const send = end => async d => {
    if (end && !d.get('summary').trim()) return T('errors.need_summary'); if (end && !d.get('outcome')) return T('errors.need_outcome');
    try { x.version = await api.selection.talk.save(c.id, x.version, { marks: list.map(q => ({ id: q.id, name: q.name, mark: d.get('m_' + q.id) || null, note: d.get('n_' + q.id) })), summary: d.get('summary'), clarify: d.get('clarify'), outcome: d.get('outcome') || null }, end); }
    /* tuo pačiu metu rašė kitas žmogus: langas paliekamas atidarytas, kad užrašai nedingtų */
    catch (e) { if (e.code !== 'conflict') throw e; return P('clash'); }
    c.clean(); await c.saved();
  };
  c.form(T('atr.talk.markTitle', { name: c.name }), `<p class="mut">${p('markNote')}</p>${list.map((q, i) => `<fieldset class="topic"><legend>${i + 1}. ${esc(q.name)}</legend>${q.ask ? `<p>${esc(q.ask)}</p>` : ''}<div class="segs">${['good', 'doubt', 'bad'].map(v => radio('m_' + esc(q.id), 'marks', v, q.mark)).join('')}</div><label>${p('note')}<input class="f" name="n_${esc(q.id)}" maxlength="1000" autocomplete="off" value="${esc(q.note)}"></label></fieldset>`).join('')}
    <label>${p('summary')}<textarea class="f" name="summary" maxlength="4000">${esc(x.summary)}</textarea></label><label>${p('clarifyField')}<textarea class="f" style="min-height:64px" name="clarify" maxlength="2000">${esc(x.clarify)}</textarea></label>
    <fieldset class="topic"><legend>${p('outcome')}</legend><div class="segs">${['yes', 'maybe', 'no'].map(v => radio('outcome', 'outcomes', v, x.outcome)).join('')}</div></fieldset>`,
  [...done ? [] : [[P('saveLater'), '', send(false)]], [done ? T('save') : P('finish'), 'p', send(true)]], true);
  c.guard();
}

/* ---------- kandidato puslapyje ---------- */
const mine = x => x.status === 'planned' ? `<section class="box" id="talk"><h3>${p('me.title')}</h3>${facts(x)}<div class="row" style="margin-top:14px"><button class="b" data-do="talkIcs">${p('ics')}</button></div><p class="mut">${p('me.change')}</p></section>`
  : `<section class="box" id="talk"><h3>${p('me.title')}</h3><p>${p(x.status === 'done' ? 'me.done' : 'me.missed')}</p></section>`;
window.POKALBIS = { when, settled, section, plan, skip, miss, mark, mine, ics };
})();
