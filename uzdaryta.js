/* Juosta misijos dalių languose, kai misija uždaryta: duomenys tik skaitomi.
   Keisti neleidžia duomenų bazė, juosta tik paaiškina kodėl. Pačiame misijos lange tą patį sako uždarymo skiltis. */
(() => {
  const api = window.EMT, bar = document.createElement('div'); bar.className = 'baze'; bar.setAttribute('role', 'status'); bar.hidden = true;
  const mission = () => { try { return decodeURIComponent(location.hash.slice(1).split('/')[0]); } catch { return ''; } };
  async function load() {
    const id = mission(); if (document.hidden || !id) { bar.hidden = !id || bar.hidden; return; }
    try {
      if (!await api.session()) return;
      const c = await api.missions.closing(id); if (id !== mission()) return;
      bar.hidden = !c.closed_at; if (c.closed_at) bar.textContent = T('mis.close.bar', { at: LAIKAS.show(c.closed_at, LAIKAS.HOME) });
    } catch (e) { console.warn(e); }
  }
  const first = document.querySelector('.demo'); if (first) first.after(bar); else document.body.prepend(bar);
  addEventListener('hashchange', () => { bar.hidden = true; load(); }); document.addEventListener('visibilitychange', load); load();
})();
