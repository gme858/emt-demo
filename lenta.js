/* „Sistemos lenta“ (platformos administratoriui) ir „Pagalba“ (komandos sistemos administratoriui).
   Lentoje tik skaičiai; ką kam rodyti, sprendžia duomenų bazė (platform_board, support_*, idea_*). */
window.LENTA = (() => {
  const $ = id => document.getElementById(id), esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const T_ = (k, v) => T('len.' + k, v), a = (k, v) => esc(T_(k, v));
  const when = x => new Date(x).toLocaleString('lt-LT', { dateStyle: 'short', timeStyle: 'short' }), mod = id => T('modules')[id]?.[0] || id;
  const day = (iso, n = 0) => { const d = new Date(iso + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };
  /* ctx – lemtis.js pagalbinės: api, shell, here, form, toast, failed, team ('' – platformos administratorius), refresh (atnaujina laukiančių skaičių) */
  let o = null, data = {}, view = 'board', turn = 0;

  async function draw(ctx, name) {
    const mine = ++turn; if (o?.team !== ctx.team) data = {};
    o = ctx; view = name;
    if (data[name] === undefined) o.shell(`<p class="mut">${esc(T('loading'))}</p>`);
    const next = await load(name); if (mine !== turn || !o.here()) return;
    data[name] = next; paint();
    /* atsakymai laikomi perskaitytais, kai langas juos parodė */
    if (name === 'help' && next?.asks.some(x => !x.seen)) { await o.api.seen(o.team); await o.refresh(); if (mine === turn && o.here()) paint(); }
  }
  async function load(name) {
    if (name === 'asks') return o.api.asks(null);
    if (name === 'ideas') return o.api.ideas(null);
    if (name === 'help') { const [asks, ideas] = await Promise.all([o.api.asks(o.team), o.api.ideas(o.team)]); return asks && { asks, ideas }; }
    const [use, envs, asks, ideas] = await Promise.all([o.api.board(), o.api.envs(), o.api.asks(null), o.api.ideas(null)]);
    return use && { ...use, asks, ideas, list: envs.map(x => ({ ...x, use: use.envs.find(y => y.id === x.id) })).filter(x => x.use) };
  }
  function paint() {
    const key = document.activeElement?.dataset?.key, y = scrollY, open = [...document.querySelectorAll('details[data-id][open]')].map(d => d.dataset.id);
    /* pradėtas rašyti atsakymas nedingsta perpiešus */
    const drafts = [...document.querySelectorAll('textarea[data-draft]')].filter(x => x.value).map(x => [x.dataset.draft, x.value]);
    o.shell(!data[view] ? `<section class="box"><p>${a('off')}</p></section>` : { board, asks, ideas, help }[view](data[view]));
    for (const id of open) { const d = document.querySelector(`details[data-id="${CSS.escape(id)}"]`); if (d) d.open = true; }
    for (const [id, v] of drafts) { const x = document.querySelector(`textarea[data-draft="${CSS.escape(id)}"]`); if (x) x.value = v; }
    if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
    scrollTo(0, y);
  }
  const redraw = () => draw(o, view).catch(o.failed);
  async function run(work, text) { try { await work(); o.toast(text); await o.refresh(); } catch (e) { o.failed(e); } await redraw(); }

  /* ---------- apžvalga ---------- */
  /* perpus rečiau: lyginamos paskutinės keturios pilnos savaitės su keturiomis prieš jas */
  const sum = l => l.reduce((n, x) => n + x, 0), less = w => sum(w.slice(3, 7)) >= 12 && sum(w.slice(7, 11)) * 2 < sum(w.slice(3, 7));
  function needs(d) {
    const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Vilnius' }), asks = d.asks.filter(x => x.state === 'new').length, fresh = d.ideas.filter(x => x.state === 'new' && x.team).length;
    return [asks && ['', T_('need.asks', { n: asks }), '#lenta-klausimai'], fresh && ['', T_('need.ideas', { n: fresh }), '#lenta-pasiulymai'],
      ...d.list.filter(x => x.state !== 'archived' || x.due).flatMap(x => [
        x.due && [x.name, T_('need.due', { date: x.keep_until }), '#aplinkos'],
        x.state === 'active' && x.contract && x.contract <= day(today, 60) && [x.name, T_(x.contract < today ? 'need.over' : 'need.ends', { date: x.contract }), '#aplinkos'],
        x.state === 'active' && !x.admins && [x.name, T_('need.noAdmin'), '#aplinkos'],
        x.state === 'active' && less(x.use.weeks) && [x.name, T_('need.less'), '']])].filter(Boolean);
  }
  function weeks(d, w) {
    const top = Math.max(1, ...w), from = i => day(d.week, (i - w.length + 1) * 7);
    return `<div class="lwk"><div class="lwb" role="img" aria-label="${a('weeksAll', { list: w.join(', ') })}">${w.map((n, i) => `<span title="${a('week', { date: from(i), n })}"><i style="height:${n ? Math.max(8, Math.round(n / top * 100)) : 0}%"></i></span>`).join('')}</div><span class="mut">${a('weeks')}, ${a('most', { n: Math.max(...w) })}</span></div>`;
  }
  function env(d, x) {
    const u = x.use, all = Object.entries(u.modules).sort((p, q) => q[1] - p[1]), top = all[0]?.[1] || 1;
    return `<div class="lenv"><div class="lhead"><h3>${esc(x.name)}${x.state === 'active' ? '' : ` <span class="tag env-${x.state}">${esc(T('apl.states.' + x.state))}</span>`}</h3><div>${a('used', { n: u.active, all: x.people })}</div><div class="lbar" aria-hidden="true"><i style="width:${x.people ? Math.min(100, u.active / x.people * 100) : 0}%"></i></div></div>${weeks(d, u.weeks)}
      <details data-id="env${esc(x.id)}"><summary>${a('more')}</summary><h4>${a('modules')}</h4>${all.length ? `<dl class="lmod">${all.map(([m, n]) => `<div><dt>${esc(mod(m))}</dt><dd><i style="width:${n / top * 100}%"></i><b>${n}</b></dd></div>`).join('')}</dl>` : `<p class="mut">${a('none')}</p>`}
        ${Object.keys(u.months).length ? `<h4>${a('months')}</h4><p>${Object.entries(u.months).sort().map(([m, n]) => `${esc(m)}: <b>${n}</b>`).join(', ')}</p>` : ''}</details></div>`;
  }
  function board(d) {
    const live = d.list.filter(x => x.state === 'active'), all = needs(d), fact = (n, k, more = '') => `<div class="box lfact"><b>${n}</b><span>${a('facts.' + k)}${more ? `<span class="mut">${more}</span>` : ''}</span></div>`;
    return `<section class="box"><h2>${a('attention')}</h2>${all.map(([name, text, href], i) => `<div class="li"><div class="grow">${name ? `<b>${esc(name)}</b><div>${esc(text)}</div>` : `<b>${esc(text)}</b>`}</div>${href ? `<a class="b go lone" href="${href}" data-key="n${i}" aria-label="${a('lookOf', { name: [name, text].filter(Boolean).join(', ') })}">${a('look')}</a>` : ''}</div>`).join('') || `<p class="mut">${a('calm')}</p>`}</section>
      <div class="lfacts">${fact(live.length, 'envs')}${fact(sum(live.map(x => x.use.active)), 'active', a('ofAll', { n: sum(live.map(x => x.people)) }))}${fact(d.asks.filter(x => x.state === 'new').length, 'asks')}${fact(d.ideas.filter(x => !['done', 'no'].includes(x.state)).length, 'ideas')}</div>
      <section class="box"><div class="row"><h2 class="grow">${a('envs')}</h2><a class="b go lone" href="#aplinkos">${a('manage')}</a></div><p class="mut">${a('note')}${d.since && d.since > day(d.week, -77) ? ' ' + a('since', { date: d.since }) : ''}</p>
        ${[...d.list].sort((x, y) => (x.state !== 'active') - (y.state !== 'active')).map(x => env(d, x)).join('')}</section>`;
  }

  /* ---------- klausimai ---------- */
  const text = s => `<p class="ltext">${esc(s)}</p>`;
  function question(x) {
    const mine = !!o.team, tag = mine && !x.seen ? `<span class="tag q-new">${a('fresh')}</span>` : `<span class="tag q-${mine && x.state === 'new' ? 'hold' : x.state}">${a((mine ? 'statesTeam.' : 'states.') + x.state)}</span>`;
    return `<details class="lq" data-id="q${x.id}"><summary><b>${esc(x.title)}</b> ${tag}<span class="mut">${esc([mine ? '' : x.team, x.module && mod(x.module), when(x.at)].filter(Boolean).join(', '))}</span></summary>
      ${x.msgs.map(m => `<div class="lmsg${m.platform === mine ? '' : ' own'}"><div class="mut">${esc(m.by)}${m.platform && mine ? ', ' + a('platform') : ''}, ${esc(when(m.at))}</div>${text(m.text)}</div>`).join('')}
      <label>${a('reply')}<textarea class="f" rows="3" maxlength="4000" data-draft="${x.id}" data-key="t${x.id}"></textarea></label>${mine ? `<p class="mut">${a('safe')}</p>` : ''}
      <div class="acts"><button class="b p" data-do="lenta" data-act="reply" data-id="${x.id}" data-key="r${x.id}">${a('send')}</button><button class="b" data-do="lenta" data-act="done" data-id="${x.id}" data-key="d${x.id}">${a(x.state === 'done' ? 'reopen' : 'solve')}</button>
        ${mine ? '' : x.idea ? `<span class="mut">${a('isIdea')}</span>` : `<button class="b" data-do="lenta" data-act="toIdea" data-id="${x.id}" data-key="i${x.id}">${a('toIdea')}</button>`}</div></details>`;
  }
  /* baigti lieka suskleisti apačioje */
  const split = (list, over, one, none, label, id) => {
    const now = list.filter(x => !over(x)), old = list.filter(over);
    return `${now.map(one).join('') || `<p class="mut">${a(none)}</p>`}${old.length ? `<details class="lold" data-id="${id}"><summary>${a(label, { n: old.length })}</summary>${old.map(one).join('')}</details>` : ''}`;
  };
  const askList = list => split(list, x => x.state === 'done', question, 'asksNone', 'solved', 'oldQ');
  const asks = list => `<section class="box"><h2>${a('asks')}</h2><p class="mut">${a('asksNote')}</p>${askList(list)}</section>`;

  /* ---------- pasiūlymai ---------- */
  function idea(x) {
    const mine = !!o.team, over = ['done', 'no'].includes(x.state);
    return `<article class="lidea"><div class="grow"><h3>${esc(x.title)}</h3> <span class="tag i-${x.state}">${a('idea.' + x.state)}</span>${mine ? '' : ` <span class="tag i-${x.public ? 'planned' : 'no'}">${a(x.public ? 'publicOn' : 'publicOff')}</span>`}
      ${x.text ? text(x.text) : ''}${x.note ? text(T_('answer', { text: x.note })) : ''}
      <div class="mut">${esc([x.module && mod(x.module), T_('votes', { n: x.votes }), mine && x.mine && T_('mine'), mine && !x.public && T_('hidden')].filter(Boolean).join(' · '))}</div>${mine ? '' : `<div class="mut">${esc(x.team ? T_('by', { team: x.team, name: x.by }) : T_('own'))}</div>${x.votes ? `<div class="mut">${a('voters', { list: x.teams.join(', ') })}</div>` : ''}`}</div>
      ${mine ? x.mine || over ? '' : `<button class="b${x.voted ? ' on' : ''}" data-do="lenta" data-act="vote" data-id="${x.id}" data-key="v${x.id}" aria-pressed="${x.voted}" aria-label="${a('voteOf', { name: x.title })}">${a(x.voted ? 'voted' : 'vote')}</button>` : `<button class="b" data-do="lenta" data-act="edit" data-id="${x.id}" data-key="e${x.id}" aria-label="${a('editOf', { name: x.title })}">${a('edit')}</button>`}</article>`;
  }
  const ideaList = list => split(list, x => ['done', 'no'].includes(x.state), idea, 'ideasNone', 'closed', 'oldI');
  const ideas = list => `<section class="box"><div class="row"><h2 class="grow">${a('ideas')}</h2><button class="b p" data-do="lenta" data-act="add" data-key="add">${a('add')}</button></div><p class="mut">${a('ideasNote')}</p>${ideaList(list)}</section>`;

  /* ---------- komandos langas ---------- */
  const help = d => `<div><h2>${a('helpTitle')}</h2><p class="mut">${a('helpNote')}</p></div>
    <section class="box"><div class="row"><h2 class="grow">${a('mineAsks')}</h2><button class="b p" data-do="lenta" data-act="ask" data-key="ask">${a('ask')}</button></div><p class="mut">${a('mineNote')}</p>${split(d.asks, x => x.state === 'done', question, 'mineNone', 'solved', 'oldQ')}</section>
    <section class="box"><div class="row"><h2 class="grow">${a('ideas')}</h2><button class="b" data-do="lenta" data-act="add" data-key="add">${a('suggest')}</button></div><p class="mut">${a('ideasTeam')}</p>${ideaList(d.ideas)}</section>`;

  /* ---------- formos ir veiksmai ---------- */
  const line = (v = '') => `<label>${a('subject')}<input class="f" name="title" maxlength="120" autocomplete="off" value="${esc(v)}"></label>`;
  const area = (name, label, v = '', max = 4000) => `<label>${a(label)}<textarea class="f" name="${name}" rows="5" maxlength="${max}">${esc(v)}</textarea></label>`;
  const pick = () => `<label>${a('module')}<select class="f" name="module"><option value="">${a('any')}</option>${Object.keys(T('modules')).map(m => `<option value="${m}">${esc(mod(m))}</option>`).join('')}</select></label>`;
  const read = () => Object.fromEntries(new FormData($('dform')));
  /* form() klaidą parodo pats; pavykus langas užsidaro ir sąrašas atnaujinamas */
  const save = (work, done) => async () => { await work(read()); o.toast(done); await o.refresh(); redraw(); };
  const ACT = {
    ask: () => o.form(T_('ask'), `${line()}${pick()}${area('text', 'question')}<p class="mut">${a('safe')}</p>`, T_('send'), save(v => o.api.ask(o.team, v.module || null, v.title, v.text), T_('asked')), true),
    add: () => o.form(T_('add'), `${line()}${pick()}${area('text', 'details')}<p class="mut">${a('safe')}</p>`, T_(o.team ? 'send' : 'add'), save(v => o.api.add(o.team || null, v.module || null, v.title, v.text), T_(o.team ? 'added' : 'add')), true),
    toIdea: x => o.form(T_('toIdea'), line(x.title) + area('text', 'details', x.msgs[0].text), T_('toIdea'), save(v => o.api.toIdea(x.id, v.title, v.text), T_('isIdea')), true),
    edit: x => o.form(T_('editTitle'), `${line(x.title)}${area('text', 'details', x.text)}<label>${a('state')}<select class="f" name="state">${Object.entries(T_('idea')).map(([k, n]) => `<option value="${k}"${k === x.state ? ' selected' : ''}>${esc(n)}</option>`).join('')}</select></label>
      ${area('note', 'answerLabel', x.note, 1000)}<label class="tip"><input type="checkbox" name="public"${x.public ? ' checked' : ''}><span><b>${a('public')}</b><span>${a('publicNote')}</span></span></label>`, T('save'), save(v => o.api.save(x.id, x.ver, v.title, v.text, v.state, !!v.public, v.note), T('saved')), true),
    reply: async (x, b) => {
      const box = document.querySelector(`textarea[data-draft="${x.id}"]`), v = box.value.trim(); if (!v) return box.focus();
      b.disabled = true; try { await o.api.reply(x.id, !o.team, v); box.value = ''; o.toast(T_('sent')); await o.refresh(); } catch (e) { b.disabled = false; return o.failed(e); }
      await redraw();
    },
    done: (x, b) => { b.disabled = true; return run(() => o.api.done(x.id, !o.team, x.state !== 'done'), T('saved')); },
    vote: (x, b) => { b.disabled = true; return run(() => o.api.vote(o.team, x.id, !x.voted), T('saved')); },
  };
  const act = b => {
    const id = +b.dataset.id, k = b.dataset.act, d = data[view], from = ['vote', 'edit'].includes(k) ? d.ideas || d : d.asks || d;
    ACT[k](id && from.find(x => x.id === id), b);
  };
  return { draw, DO: { lenta: act } };
})();
