/* Bendras veiksmų žurnalas sistemos administratoriui: filtrai, sąrašas, kopija failui.
   Ką rodyti, sprendžia duomenų bazė (audit_list), čia tik parenkami tekstai. */
window.ZURNALAS = (() => {
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const z = (k, v) => T('zur.' + k, v), when = x => new Date(x).toLocaleString('lt-LT', { timeZone: 'Europe/Vilnius', dateStyle: 'short', timeStyle: 'medium' });
  /* į kuriuos bandymus verta atkreipti dėmesį */
  const BAD = ['login_failed', 'code_asked'];
  let q = { area: '', who: '', from: '', to: '' }, rows = [], more = false, unlocked = [], turn = 0;

  /* „Chrome, Windows“ iš ilgo naršyklės aprašymo */
  function device(s) {
    if (!s) return '';
    const app = [['Edg', 'Edge'], ['OPR', 'Opera'], ['SamsungBrowser', 'Samsung Internet'], ['Firefox', 'Firefox'], ['FxiOS', 'Firefox'], ['CriOS', 'Chrome'], ['Chrome', 'Chrome'], ['Safari', 'Safari']].find(x => s.includes(x[0] + '/'));
    const os = [['iPhone', 'iPhone'], ['iPad', 'iPad'], ['Android', 'Android'], ['Windows', 'Windows'], ['Macintosh', 'Mac'], ['CrOS', 'ChromeOS'], ['Linux', 'Linux']].find(x => s.includes(x[0]));
    return [app?.[1], os?.[1]].filter(Boolean).join(', ') || s.slice(0, 40);
  }
  function text(r, rights) {
    if (r.src === 'audit') return rights({ action: r.action, detail: r.detail, module: r.detail.module, target_name: r.target });
    const acts = T('zur.acts')[r.src] || {}, d = r.detail, part = r.part?.map(p => acts[r.action + '_' + p]).find(Boolean);
    const name = part || acts[d.op ? r.action + '_' + d.op : r.action] || z('other', { action: r.action });
    return name + (d.limit ? ` (${z('limit')})` : '') + (r.action === 'log_export' && (d.from || d.to) ? ` (${z('period', { from: d.from || z('start'), to: d.to || z('end') })})` : '');
  }
  /* nežinomo vardo bandymas vardo neturi; kiti be vardo – sistemos veiksmai */
  const who = r => r.by || z(r.action === 'login_failed' ? 'nobody' : 'system');
  const ask = before => [q.area || null, q.who.trim() || null, q.from || null, q.to || null, before ? { at: before.at, src: before.src, id: before.id } : null];

  function line(r, rights) {
    const where = [r.about, r.detail.title, r.detail.ip, device(r.detail.device)].filter(Boolean).join(' · ');
    return `<div class="li"><span class="mut when">${esc(when(r.at))}</span><span class="grow"><b>${esc(who(r))}</b>: ${BAD.includes(r.action) && r.src === 'action' ? `<span class="tag">${esc(text(r, rights))}</span>` : esc(text(r, rights))}${r.detail.help ? ` <span class="tag">${esc(T('apl.mark'))}</span>` : ''}${where ? `<span class="mut zw">${esc(where)}</span>` : ''}</span><span class="mut za">${esc(T('zur.areas')[r.area] || r.area)}</span></div>`;
  }
  /* shell – lango rėmas; pradinis užkrovimas arba tęsinys (next). Grąžina false, jei bazėje žurnalo dar nėra */
  async function draw(o, next) {
    const mine = ++turn, got = await o.api.audit(o.team, ...ask(next && rows.at(-1)));
    if (!got) return false;
    if (mine !== turn || !o.here()) return true;
    rows = next ? rows.concat(got.rows) : got.rows; more = got.rows.length === 100; unlocked = got.unlocked;
    const opt = (v, n) => `<option value="${esc(v)}"${v === q.area ? ' selected' : ''}>${esc(n)}</option>`, day = k => `<label>${esc(z(k))}<input class="f" type="date" name="${k}" value="${esc(q[k])}"></label>`;
    o.shell(`<section class="box zur"><div class="row"><h2 class="grow">${esc(z('title'))}</h2>${o.noSave ? '' : `<button class="b" data-do="logSave" data-key="logSave">${esc(z('save'))}</button>`}</div>
      <p class="mut" style="margin:4px 0 14px">${esc(z('note'))} ${esc(z('noteNames'))}</p>
      ${unlocked.length ? `<p class="tip warn">${esc(z('unlocked', { list: unlocked.join(', ') }))}</p>` : ''}
      <form id="zform" class="zf"><label>${esc(z('area'))}<select class="f" name="area">${opt('', z('all'))}${Object.entries(T('zur.areas')).map(x => opt(...x)).join('')}</select></label>
        <label>${esc(z('who'))}<input class="f" name="who" type="search" maxlength="100" autocomplete="off" placeholder="${esc(z('whoHint'))}" value="${esc(q.who)}"></label>${day('from')}${day('to')}
        <div class="zb"><button class="b p">${esc(z('search'))}</button>${Object.values(q).some(Boolean) ? `<button type="button" class="b t" data-do="logClear">${esc(z('clear'))}</button>` : ''}</div></form>
      <div aria-live="polite">${rows.map(r => line(r, o.rights)).join('') || `<p class="mut">${esc(z('none'))}</p>`}</div>${more ? `<button class="b" data-do="older" data-key="older">${esc(T('older'))}</button>` : ''}</section>`);
    const f = document.getElementById('zform');
    const go = () => { q = Object.fromEntries(new FormData(f)); o.redraw(); };
    f.onsubmit = e => { e.preventDefault(); go(); };
    f.elements.area.onchange = go;
    return true;
  }
  /* „Excel“ langelį, prasidedantį šiais ženklais, laikytų formule */
  const cell = s => { s = String(s ?? ''); if (/^[=+\-@\t\r]/.test(s)) s = "'" + s; return '"' + s.replace(/"/g, '""') + '"'; };
  async function save(o) {
    const all = [];
    for (let last = null; ;) {
      const part = await o.api.auditExport(o.team, ...ask(last)); all.push(...part);
      if (part.length < 5000) break;
      last = part.at(-1);
    }
    const lines = [T('zur.head'), ...all.map(r => [when(r.at), who(r), T('zur.areas')[r.area] || r.area, text(r, o.rights), r.about || r.detail.title, r.detail.ip, r.detail.device])];
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob(['\ufeff' + lines.map(l => l.map(cell).join(';')).join('\r\n')], { type: 'text/csv;charset=utf-8' }));
    a.download = `${z('file')}-${new Date().toLocaleDateString('lt-LT', { timeZone: 'Europe/Vilnius' })}.csv`;
    document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 20000);
    return all.length;
  }
  return { draw, save, clear: () => { q = { area: '', who: '', from: '', to: '' }; } };
})();
