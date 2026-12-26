/* Juosta misijos languose, kai misija yra „LEMTis dėžėje“: iš kur ir kurio laiko duomenys rodomi.
   Bazėje sako, kada gauta iš debesies ir kada išsiųsta, debesyje – kada paskutinį kartą atsiliepė bazė. Kai dėžės nėra, nerodoma. */
(() => {
  const OLD = 5 * 6e4, api = window.EMT, bar = document.createElement('div'), b = (k, v) => T('baze.' + k, v);
  const say = document.createElement('span'), press = document.createElement('button'), ask = document.createElement('dialog');
  bar.className = 'baze'; say.setAttribute('role', 'status'); press.className = 'b'; press.type = 'button'; bar.hidden = press.hidden = true; bar.append(say, press); document.body.append(ask);
  let s = null, at = 0, off = false;
  const mission = () => { try { return decodeURIComponent(location.hash.slice(1).split('/')[0]); } catch { return ''; } };
  /* laiko skirtumas skaičiuojamas pagal serverio laikrodį, nes telefono laikas gali būti neteisingas */
  const age = x => new Date(s.now) - new Date(x) + Date.now() - at;
  const ago = x => { if (!x) return b('never'); const m = Math.floor(age(x) / 6e4); return m < 1 ? b('now') : m < 60 ? b('min', { n: m }) : b('hours', { n: Math.floor(m / 60), when: LAIKAS.show(x, LAIKAS.HOME) }); };
  const old = x => !x || age(x) > OLD;
  function text() {
    const asked = s.want === 'perimti' ? 'wantTake' : s.want === 'grazinti' ? 'wantGive' : '';
    if (asked && (s.here || s.may)) return [false, b(asked, { by: s.want_by })];
    if (s.want_error === 'not_same' && s.may && s.state === 'misijoje') return [true, b('notSame')];
    if (!s.here) {
      if (s.state === 'ruosiama' && s.may && s.can_ask) return [false, b('cloudReady', { name: s.name })];
      if (s.state !== 'misijoje') return null;
      const more = s.waiting ? ' ' + b('more', { n: s.waiting }) : '';
      return old(s.seen_at) ? [true, b('cloud') + ' ' + b('cloudOff', { at: ago(s.seen_at) }) + more] : [false, b('cloud') + ' ' + b('at', { at: ago(s.seen_at) }) + more];
    }
    const here = b('here', { name: s.name }) + ' ';
    if (!s.linked) return [false, here + b('alone')];
    if (s.state === 'grizo') return s.back_at ? [false, here + b('back')] : [true, here + b('returning')];
    if (s.state === 'pakeista') return [true, here + b('replaced')];
    const rest = s.waiting ? ' ' + b('waiting', { n: s.waiting }) : '';
    if (s.state === 'ruosiama') return [old(s.fresh_at), here + b('ready') + ' ' + b('got', { at: ago(s.fresh_at) })];
    return old(s.fresh_at) ? [true, here + b('off', { at: ago(s.fresh_at) }) + rest] : [false, here + b('got', { at: ago(s.fresh_at) }) + ' ' + b('sent', { at: ago(s.sent_at) }) + rest];
  }
  /* perduoti ir grąžinti gali misijos vadovas ir sistemos administratorius; mygtukas tik misijos puslapyje */
  const action = () => !s?.may || !s.can_ask || !/^\/misijos/.test(location.pathname) ? '' : s.want ? 'undo' : s.state === 'ruosiama' ? 'take' : s.state === 'misijoje' ? 'give' : '';
  function draw() {
    const x = s && text(), a = action(); bar.hidden = !x; if (!x) return;
    bar.classList.toggle('warn', x[0]); if (say.textContent !== x[1]) say.textContent = x[1];
    press.hidden = !a; if (a) press.textContent = b(a);
  }
  async function send(id, want) {
    press.disabled = true;
    try { await api.baseAsk(id, want); } catch (e) { alert(T('errors.' + e?.code) || T('errors.other')); }
    press.disabled = false; await load();
  }
  /* du patvirtinimai: mygtukas ir įrašytas žodis */
  press.onclick = () => {
    const id = mission(), a = action(); if (!a) return;
    if (a === 'undo') return send(id, null);
    const v = { name: s.name, mission: document.querySelector('main h1, h1')?.textContent.trim() || '' }, [title, body, yes] = T('ask.' + (a === 'take' ? 'boxTake' : 'boxGive')).map((_, i) => T(`ask.${a === 'take' ? 'boxTake' : 'boxGive'}.${i}`, v));
    const node = (tag, text, cls) => { const e = document.createElement(tag); if (text) e.textContent = text; if (cls) e.className = cls; return e; };
    const step = n => {
      const form = node('form', '', 'in'), foot = node('div', '', 'ft'), no = node('button', T('cancel'), 'b'), go = node('button', n === 1 ? T('go') : yes, 'b c');
      no.type = 'button'; no.onclick = () => ask.close(); foot.append(no, go);
      form.append(node('div', T('critical', { n }), 'crit'), node('h2', n === 1 ? title : T('again')), node('p', body));
      let word; if (n === 2) { const l = node('label', T('typeWord') + ' '); l.append(node('b', T('word'))); word = node('input', '', 'f'); word.autocomplete = 'off'; l.append(word); form.append(l); go.disabled = true; word.oninput = () => { go.disabled = word.value.trim().toUpperCase() !== T('word'); }; }
      form.append(foot); form.onsubmit = e => { e.preventDefault(); if (n === 1) return step(2); if (!go.disabled) { ask.close(); send(id, a === 'take' ? 'perimti' : 'grazinti'); } };
      ask.replaceChildren(form); if (!ask.open) ask.showModal(); (word || no).focus();
    };
    step(1);
  };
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
  setInterval(load, 3e4); setInterval(() => { if (s?.want || s?.here && s.state === 'grizo' && !s.back_at) load(); }, 5e3); load();
})();
