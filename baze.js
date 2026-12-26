/* Juosta misijos languose, kai misija yra „LEMTis dėžėje“: iš kur ir kurio laiko duomenys rodomi.
   Bazėje sako, kada gauta iš debesies ir kada išsiųsta, debesyje – kada paskutinį kartą atsiliepė bazė. Kai dėžės nėra, nerodoma. */
(() => {
  const OLD = 5 * 6e4, api = window.EMT, bar = document.createElement('div'), b = (k, v) => T('baze.' + k, v);
  bar.className = 'baze'; bar.setAttribute('role', 'status'); bar.hidden = true;
  let s = null, at = 0, off = false;
  const mission = () => { try { return decodeURIComponent(location.hash.slice(1).split('/')[0]); } catch { return ''; } };
  /* laiko skirtumas skaičiuojamas pagal serverio laikrodį, nes telefono laikas gali būti neteisingas */
  const age = x => new Date(s.now) - new Date(x) + Date.now() - at;
  const ago = x => { if (!x) return b('never'); const m = Math.floor(age(x) / 6e4); return m < 1 ? b('now') : m < 60 ? b('min', { n: m }) : b('hours', { n: Math.floor(m / 60), when: LAIKAS.show(x, LAIKAS.HOME) }); };
  const old = x => !x || age(x) > OLD;
  function text() {
    if (!s.here) {
      if (s.state !== 'misijoje') return null;
      const more = s.waiting ? ' ' + b('more', { n: s.waiting }) : '';
      return old(s.seen_at) ? [true, b('cloud') + ' ' + b('cloudOff', { at: ago(s.seen_at) }) + more] : [false, b('cloud') + ' ' + b('at', { at: ago(s.seen_at) }) + more];
    }
    const here = b('here', { name: s.name }) + ' ';
    if (!s.linked) return [false, here + b('alone')];
    if (s.state === 'grizo') return [false, here + b('back')];
    if (s.state === 'pakeista') return [true, here + b('replaced')];
    const rest = s.waiting ? ' ' + b('waiting', { n: s.waiting }) : '';
    if (s.state === 'ruosiama') return [old(s.fresh_at), here + b('ready') + ' ' + b('got', { at: ago(s.fresh_at) })];
    return old(s.fresh_at) ? [true, here + b('off', { at: ago(s.fresh_at) }) + rest] : [false, here + b('got', { at: ago(s.fresh_at) }) + ' ' + b('sent', { at: ago(s.sent_at) }) + rest];
  }
  function draw() { const x = s && text(); bar.hidden = !x; if (!x) return; bar.classList.toggle('warn', x[0]); if (bar.textContent !== x[1]) bar.textContent = x[1]; }
  async function load() {
    const id = mission();
    if (off || document.hidden || !id || id === 'parengtis') { if (!id || id === 'parengtis') { s = null; draw(); } return; }
    try {
      if (!await api.session()) return;
      const next = await api.base(id); if (id !== mission()) return;
      if (next === undefined) { off = true; return; }   /* šioje aplinkoje dėžių nėra */
      s = next; at = Date.now();
    } catch (e) { if (s === null || e.code === 'mission_not_found') s = null; console.warn(e); }   /* dingus ryšiui paskutinė žinoma būsena sensta toliau */
    draw();
  }
  const first = document.querySelector('.demo'); if (first) first.after(bar); else document.body.prepend(bar);
  addEventListener('hashchange', () => { s = null; draw(); load(); }); document.addEventListener('visibilitychange', load);
  setInterval(load, 3e4); load();
})();
