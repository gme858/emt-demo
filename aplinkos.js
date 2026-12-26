/* „Administravimas“ → „Aplinkos“: komandų aplinkos, laikina pagalba, užšaldymas, vartotojų išjungimas.
   Matomas tik platformos administratoriui; ką jam leisti, sprendžia duomenų bazė (env_*, help_*, bulk_*). */
window.APLINKOS = (() => {
  const $ = id => document.getElementById(id), esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const T_ = (k, v) => T('apl.' + k, v), a = (k, v) => esc(T_(k, v));
  const when = x => new Date(x).toLocaleString('lt-LT', { dateStyle: 'short', timeStyle: 'short' });
  /* organizacijos kortelė: [laukas, rūšis]; pavadinimai – apl.fields. Laukui pridėti ar išimti bazės keisti nereikia */
  const FIELDS = {
    team: [['country', 'text', 'required'], ['type', 'types'], ['class', 'classes'], ['class_by', 'text'], ['class_until', 'date']],
    org: [['legal', 'text'], ['code', 'text'], ['vat', 'text'], ['address', 'text'], ['email', 'email'], ['phone', 'tel']],
    head: [['head_name', 'text'], ['head_post', 'text']],
    rep: [['rep_name', 'text'], ['rep_post', 'text'], ['rep_email', 'email'], ['rep_phone', 'tel']],
  };
  let list = null, o = null;

  const find = id => list.find(x => x.id === id);
  const btn = (x, act, key, cls = '') => `<button class="b ${cls}" data-do="env" data-act="${act}" data-id="${esc(x.id)}" data-key="${act}${esc(x.id)}" aria-label="${a('of', { what: T_(key), name: x.name })}">${a(key)}</button>`;
  /* tipai saugomi vienoje eilutėje, atskirti kableliu */
  const typeName = ids => (ids || '').split(',').map(id => Object.values(T_('types')).map(g => g[id]).find(Boolean)).filter(Boolean).join(', ');
  function row(x) {
    const help = x.help?.find(h => h.mine), g = x.org, facts = [
      [g.country, typeName(g.type), [T_('classes')[g.class], g.class_by].filter(Boolean).join(', ')].filter(Boolean).join(' · '),
      [T_('people', { n: x.people }), T_('admins', { n: x.admins }), x.off && T_('offN', { n: x.off })].filter(Boolean).join(', '),
      [T('lang.is', { lang: KALBA.NAMES[x.lang] || KALBA.NAMES.lt }), x.contract ? T_('contract', { date: x.contract }) : T_('contractNone'), x.keep_until ? T_('keep', { date: x.keep_until }) : x.keep === null && T_('keepNone')].filter(Boolean).join(', '),
      x.state !== 'active' && T_('since', { state: T_('states')[x.state], at: when(x.state_at), by: x.state_by }),
      x.bulk && T_('bulk', { by: x.bulk.by, n: x.bulk.n, at: when(x.bulk.at) }),
      ...(x.help || []).filter(h => !h.mine).map(h => T_('helping', { name: h.name, until: when(h.until) })),
    ].filter(Boolean);
    return `<section class="box env"><div class="row"><h2 class="grow">${esc(x.name)} <span class="tag env-${x.state}">${a('states.' + x.state)}</span></h2>${btn(x, 'edit', 'edit')}</div>
      ${facts.map(f => `<div class="mut">${esc(f)}</div>`).join('')}${x.member ? `<div class="mut">${a('mine')}</div>` : ''}
      ${x.due ? `<p class="tip warn">${a('due', { date: x.keep_until })}</p>` : ''}${x.state !== 'active' ? '' : !x.admins ? `<p class="tip warn">${a('noAdmin')}</p>` : x.admins < 2 ? `<p class="tip">${a('oneAdmin')}</p>` : ''}
      <div class="acts">${x.member ? '' : help ? btn(x, 'enter', 'enter', 'p') + btn(x, 'end', 'end') : btn(x, 'help', 'help', 'p')}
        ${x.state === 'active' ? btn(x, 'frozen', 'freeze') : btn(x, 'active', 'open')}${x.state === 'archived' ? '' : btn(x, 'archived', 'toArchive')}
        ${x.bulk ? btn(x, 'undo', 'undo') : ''}${x.people ? btn(x, 'off', 'bulkOff', 'bad') : ''}</div></section>`;
  }
  /* ctx – lemtis.js pagalbinės: api, shell, here, form, confirmed, toast, failed, reload (iš naujo paima teises), enter(id), leave() */
  async function draw(ctx) {
    o = ctx;
    if (!list) o.shell(`<p class="mut">${esc(T('loading'))}</p>`);
    const next = await o.api.list(); if (!o.here()) return;
    list = next; paint();
  }
  function paint() {
    if (!list) return o.shell(`<section class="box"><p>${a('off')}</p></section>`);
    const key = document.activeElement?.dataset?.key, open = $('envArch')?.open, y = scrollY, old = list.filter(x => x.state === 'archived');
    o.shell(`<div class="row"><div class="grow"><h2>${a('title')}</h2><p class="mut">${a('note')}</p></div><button class="b p" data-do="env" data-act="add" data-key="add">${a('add')}</button></div>
      ${list.filter(x => x.state !== 'archived').map(row).join('')}${old.length ? `<details id="envArch"${open ? ' open' : ''}><summary>${a('archive', { n: old.length })}</summary>${old.map(row).join('')}</details>` : ''}`);
    if (key) document.querySelector(`[data-key="${CSS.escape(key)}"]`)?.focus({ preventScroll: true });
    scrollTo(0, y);
  }
  const redraw = () => draw(o).catch(o.failed);
  /* veiksmas, pranešimas ir naujausių duomenų parodymas; nepavykus rodoma, kas iš tikrųjų galioja */
  const run = (work, text) => async () => { try { const r = await work(); o.toast(typeof text === 'function' ? text(r) : text); await o.reload(); } catch (e) { o.failed(e); } await redraw(); };

  /* ---------- aplinkos duomenys ---------- */
  const options = (all, v) => Object.entries(all).map(([k, n]) => `<option value="${k}"${k === v ? ' selected' : ''}>${esc(n)}</option>`).join('');
  function input([k, kind, must], g) {
    const v = g[k] || '', name = `${a('fields.' + k)}`;
    if (kind === 'classes') return `<label>${name}<select class="f" name="${k}"><option value="">${a('pick')}</option>${options(T_('classes'), v)}</select></label>`;
    if (kind === 'types') { const on = v.split(','); return `<details class="envt"><summary><span>${name}</span><span class="f" id="typeN">${esc(typeName(v) || T_('pick'))}</span></summary>${Object.entries(T_('types')).map(([n, all]) => `<div role="group" aria-label="${a('typeGroups.' + n)}"><b>${a('typeGroups.' + n)}</b>${Object.entries(all).map(([id, t]) => `<label><input type="checkbox" name="${k}" value="${id}"${on.includes(id) ? ' checked' : ''}> ${esc(t)}</label>`).join('')}</div>`).join('')}</details>`; }
    return `<label>${name}${must ? ' *' : ''}<input class="f" type="${kind}" name="${k}" maxlength="300" autocomplete="off" value="${esc(v)}"${k === 'class_by' ? ` placeholder="${a('classPh')}"` : ''}></label>`;
  }
  function edit(x) {
    const g = x?.org || {}, group = (k, body, note = '') => `<fieldset class="envf"><legend>${a('groups.' + k)}</legend>${note ? `<p class="mut">${note}</p>` : ''}<div>${body}</div></fieldset>`, fields = k => FIELDS[k].map(f => input(f, g)).join('');
    o.form(T_(x ? 'editTitle' : 'createTitle'), `${x ? '' : `<p class="mut">${a('must')}</p>`}
      ${group('team', `<label>${a('name')} *<input class="f" name="_name" maxlength="80" autocomplete="off" placeholder="${a('namePh')}" value="${esc(x?.name)}"></label>${x ? '' : `<label>${a('short')} *<input class="f" name="_short" maxlength="8" autocomplete="off" aria-describedby="shortN"><span class="mut" id="shortN">${a('shortNote')}</span></label>`}${fields('team')}<label>${esc(T('lang.team'))}<select class="f" name="_lang">${options(KALBA.NAMES, x?.lang || 'lt')}</select><span class="mut">${esc(T('lang.teamNote'))}</span></label>`)}
      ${group('org', fields('org'))}${group('head', fields('head'))}${group('rep', fields('rep'), a('repNote'))}
      ${group('contract', `<label>${a('until')}<input class="f" type="date" name="_until" value="${esc(x?.contract)}"></label><label>${a('keepLabel')}<input class="f" type="number" name="_keep" min="0" max="600" step="1" inputmode="numeric" value="${esc(x?.keep)}"><span class="mut">${a('keepNote')}</span></label>`)}`, T(x ? 'save' : 'apl.create'), async () => {
      const all = new FormData($('dform')), v = { ...Object.fromEntries(all), type: all.getAll('type').join(',') }, org = { ...g };
      for (const [k] of Object.values(FIELDS).flat()) org[k] = v[k].trim();
      if (v._name.trim().length < 3) return T_('badName');
      if (!x && !/^[a-z][a-z0-9]{1,7}$/i.test(v._short.trim())) return T_('badShort');
      if (!org.country) return T_('badCountry');
      const keep = v._keep === '' ? null : +v._keep;
      if (keep !== null && !(Number.isInteger(keep) && keep >= 0 && keep <= 600)) return T('errors.bad_keep');
      if (x) { await o.api.save(x.id, v._name, v._until || null, keep, org); if (v._lang !== (x.lang || 'lt')) await o.saveLang(x.id, v._lang); o.toast(T('saved')); await o.reload(); return void redraw(); }
      const id = await o.api.create(v._name, v._short, v._until || null, keep, org, v._lang);
      await o.reload(); o.toast(T_('created')); o.enter(id);
    }, true);
    $('dform').querySelector('.envt').onchange = () => { $('typeN').textContent = typeName(new FormData($('dform')).getAll('type').join(',')) || T_('pick'); };
  }

  /* ---------- veiksmai ---------- */
  const STATE = { frozen: 'envFreeze', archived: 'envArchive', active: 'envOpen' };
  const ACT = {
    add: () => edit(), edit,
    enter: x => o.enter(x.id),
    end: x => run(() => o.api.end(x.help.find(h => h.mine).id), T_('ended'))(),
    help: x => o.form(T_('helpTitle', { name: x.name }), `<p>${a('helpText')}</p><label>${a('reason')}<input class="f" id="why" maxlength="300" autocomplete="off"></label>`, T_('next'), async () => {
      const reason = $('why').value.trim(); if (reason.length < 5) return T_('badReason');
      o.confirmed('helpGo', { name: x.name, reason }, async () => { try { await o.api.help(x.id, reason); await o.reload(); o.enter(x.id); } catch (e) { o.failed(e); await redraw(); } }, true);
      return false;
    }),
    state: (x, to) => o.confirmed(STATE[to], { name: x.name }, run(() => o.api.state(x.id, x.state, to), T('saved')), true),
    off: x => o.form(T_('bulkTitle', { name: x.name }), `<p>${a('bulkText')}</p>${[['', 'bulkAll'], ['1', 'bulkKeep']].map(([v, k], i) => `<label class="tip"><input type="radio" name="keep" value="${v}"${i ? '' : ' checked'}><span><b>${a(k)}</b></span></label>`).join('')}<p class="mut">${a('bulkSelf')}</p>`, T_('next'), async () => {
      const keep = !!new FormData($('dform')).get('keep');
      o.confirmed('bulkGo', { name: x.name, who: T_(keep ? 'whoKeep' : 'whoAll') }, run(() => o.api.bulkOff(x.id, keep), n => T_('bulkDone', { n })), true);
      return false;
    }),
    undo: x => o.confirmed('bulkBack', { name: x.name, n: x.bulk.n }, run(() => o.api.bulkUndo(x.bulk.id), n => T_('undone', { n })), true),
  };
  const act = b => { const x = b.dataset.id && find(b.dataset.id), k = b.dataset.act; if (STATE[k]) ACT.state(x, k); else ACT[k](x); };
  return { draw, DO: { env: act } };
})();
