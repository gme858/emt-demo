/* Juosta misijos languose, kai misija yra misijos serveryje: iš kur ir kurio laiko duomenys rodomi.
   Bazėje sako, kada gauta iš debesies ir kada išsiųsta, debesyje – kada paskutinį kartą atsiliepė bazė. Kai serverio nėra, nerodoma.
   Misija perduodama dalimis, todėl kiekviename lange juosta kalba apie jo dalį, o misijos puslapyje – apie visas. */
(() => {
  const OLD = 5 * 6e4, api = window.EMT, bar = document.createElement('div'), b = (k, v) => T('baze.' + k, v);
  const say = document.createElement('span'), acts = document.createElement('span');
  const here = location.pathname.split('/').pop().replace('.html', ''), HOME = here === 'misijos';
  const part = { sudarymas: 'mis', isvykos: 'vei', uzduotys: 'vei', registras: 'vei', klinika: 'kli' }[here];   /* kiti langai į serverį nekeliauja */
  bar.className = 'baze'; say.setAttribute('role', 'status'); acts.className = 'acts'; bar.hidden = true; bar.append(say, acts);
  let s = null, at = 0, off = false;
  const mission = () => { try { return decodeURIComponent(location.hash.slice(1).split('/')[0]); } catch { return ''; } };
  /* laiko skirtumas skaičiuojamas pagal serverio laikrodį, nes telefono laikas gali būti neteisingas */
  const age = x => new Date(s.now) - new Date(x) + Date.now() - at;
  const ago = x => { if (!x) return b('never'); const m = Math.floor(age(x) / 6e4); return m < 1 ? b('now') : m < 60 ? b('min', { n: m }) : b('hours', { n: Math.floor(m / 60), when: LAIKAS.show(x, LAIKAS.HOME) }); };
  const old = x => !x || age(x) > OLD;
  const names = DALYS.names, has = (l, p) => (l || []).some(x => (x.part || x) === p);
  function text() {
    const asked = { perimti: 'wantTake', grazinti: 'wantGive', serveris: 'wantKeep', debesis: 'wantKeep' }[s.want];
    if (!s.here && !HOME && !part) return null;
    if (s.here && s.cut) return [true, b('here', { name: s.name }) + ' ' + b('cut')];
    if (asked && (s.here || s.may)) return [false, b(asked, { by: s.want_by, parts: names(s.want_parts) })];
    const split = (s.clash || []).filter(x => HOME || x.part === part);
    if (split.length) return [true, b(s.may ? 'clash' : 'clashWait', { parts: names(split.map(x => x.part)) })];
    if (s.want_error === 'not_same' && s.may && s.state === 'misijoje') return [true, b('notSame')];
    if (!s.here) {
      if (s.state === 'ruosiama') return !s.may || !HOME ? null : s.soon ? [true, b('soon', { date: s.leave_on, name: s.name })] : s.can_ask ? [false, b('cloudReady', { name: s.name })] : null;
      if (s.state !== 'misijoje' || !HOME && !has(s.parts, part)) return null;
      const all = s.parts.length === DALYS.ALL.length, what = !HOME ? b('cloudPart') : all ? b('cloud') : b('cloudSome', { parts: names(s.parts), rest: names(DALYS.ALL.filter(x => !has(s.parts, x))) }), more = s.waiting ? ' ' + b('more', { n: s.waiting }) : '';
      return old(s.seen_at) ? [true, what + ' ' + b('cloudOff', { at: ago(s.seen_at) }) + more] : [false, what + ' ' + b('at', { at: ago(s.seen_at) }) + more];
    }
    const me = b('here', { name: s.name }) + ' ', rest = s.waiting ? ' ' + b('waiting', { n: s.waiting }) : '';
    if (!s.linked) return [false, me + b('single')];
    if (s.state === 'pakeista') return [true, me + b('replaced')];
    const back = HOME ? s.back : (s.back || []).filter(x => x === part); if (back?.length) return [true, me + b('returning', { parts: names(back) })];
    const own = [...s.parts, ...s.alone.map(x => x.part)], mine = part ? own.includes(part) : own.length > 0, first = s.alone.find(x => HOME || x.part === part);
    if (first) return [true, me + b('started', { parts: names(s.alone.map(x => x.part)), by: first.by, at: ago(first.at) }) + rest];
    if (!mine) return s.offline ? [true, me + b(HOME ? 'offReady' : 'offPart', { at: ago(s.fresh_at) })] : s.soon && HOME ? [true, me + b('soon', { date: s.leave_on, name: s.name })] : [false, me + b(own.length ? 'readPart' : 'ready') + ' ' + b('got', { at: ago(s.fresh_at) })];
    const some = HOME && own.length < DALYS.ALL.length ? b('hereSome', { parts: names(own) }) + ' ' : '';
    return old(s.fresh_at) ? [true, me + some + b('off', { at: ago(s.fresh_at) }) + rest] : [false, me + some + b('got', { at: ago(s.fresh_at) }) + ' ' + b('sent', { at: ago(s.sent_at) }) + rest];
  }
  /* sprendžia misijos vadovas ir sistemos administratorius. Perduoti ir grąžinti – tik misijos puslapyje, pradėti be ryšio – ir dalies lange */
  function actions() {
    if (!s?.may || !s.can_ask || s.cut || s.state === 'pakeista' || !['ruosiama', 'misijoje'].includes(s.state)) return [];
    if (s.want) return HOME ? ['undo'] : [];
    const free = DALYS.free(s), a = [];
    if ((s.clash || []).some(x => x.rows && (HOME || x.part === part))) a.push('decide');
    if (s.here && s.offline) { if (HOME ? free.length : free.includes(part)) a.push('alone'); }
    else if (HOME && free.length) a.push('take');
    if (HOME && s.parts?.length) a.push('give');
    return a;
  }
  function draw() {
    const x = s && text(), a = actions(); bar.hidden = !x; if (!x) return;
    x[1] = x[1].replace(/\.\.(?= |$)/g, '.');   /* „prieš 7 min.“ sakinio gale */
    bar.classList.toggle('warn', x[0]); if (say.textContent !== x[1]) say.textContent = x[1];
    if (acts.dataset.now === a.join()) return;
    acts.dataset.now = a.join(); acts.replaceChildren(...a.map(k => { const e = document.createElement('button'); e.className = 'b'; e.type = 'button'; e.textContent = b(k); e.onclick = () => press(k); return e; }));
  }
  async function send(run) {
    for (const e of acts.children) e.disabled = true;
    try { await run(); } catch (e) { alert(T('errors.' + e?.code) || T('errors.other')); }
    for (const e of acts.children) e.disabled = false;
    await load();
  }
  function press(k) {
    const id = mission(), v = { name: s.name, mission: s.mission }, free = DALYS.free(s);
    if (k === 'undo') send(() => api.baseAsk(id, null, null));
    else if (k === 'decide') DALYS.decide(s.clash.find(x => x.rows && (HOME || x.part === part)), (keep, parts) => send(() => api.baseAsk(id, keep, parts)));
    else if (k === 'alone') DALYS.ask(k, v, free, HOME ? free : [part], parts => send(() => api.baseAlone(id, parts)));
    else if (k === 'take') DALYS.ask(k, v, free, free, parts => send(() => api.baseAsk(id, 'perimti', parts)));
    else DALYS.ask(k, v, s.parts, s.parts, parts => send(() => api.baseAsk(id, 'grazinti', parts)));
  }
  async function load() {
    const id = mission();
    if (off || document.hidden || !id || id === 'parengtis') { if (!id || id === 'parengtis') { s = null; draw(); } return; }
    try {
      if (!await api.session()) return;
      const next = await api.base(id); if (id !== mission()) return;
      if (next === undefined) { off = true; return; }   /* šioje aplinkoje serverių nėra */
      s = next; at = Date.now();
    } catch (e) { if (s === null || e.code === 'mission_not_found') s = null; console.warn(e); }   /* dingus ryšiui paskutinė žinoma būsena sensta toliau */
    draw();
  }
  const first = document.querySelector('.demo'); if (first) first.after(bar); else document.body.prepend(bar);
  addEventListener('hashchange', () => { s = null; draw(); load(); }); document.addEventListener('visibilitychange', load);
  setInterval(load, 3e4); setInterval(() => { if (s?.want || s?.here && s.back?.length) load(); }, 5e3); load();
})();
