/* Misijos dalys, kurias galima perduoti misijos serveriui: jų pavadinimai ir patvirtinimo langai.
   Naudoja juosta misijos languose (baze.js) ir sąrašas „Misijos serveriai“ (lemtis.js). Kritinį veiksmą reikia patvirtinti du kartus. */
window.DALYS = (() => {
  const ALL = ['mis', 'vei', 'kli'], b = (k, v) => T('baze.' + k, v);
  const node = (tag, text, cls) => { const e = document.createElement(tag); if (text) e.textContent = text; if (cls) e.className = cls; return e; };
  const names = p => (p || []).map(x => b('parts.' + x + '.0')).join(', ');
  /* dalys, kurias dar galima perduoti */
  const free = s => { const busy = [...s.parts || [], ...s.back || [], ...[...s.clash || [], ...s.alone || []].map(x => x.part || x)]; return ALL.filter(x => !busy.includes(x) && !(x === 'kli' && s.clinic_out)); };
  /* rūšies pavadinimas pagal lentelę, tas pats kaip sinchronizavimo istorijoje */
  const kind = table => Object.values(T('boxes.kinds')).find(x => x[1].includes(table))?.[0] || table;
  let dlg = null;
  function show(form, focus) { if (!dlg) { dlg = node('dialog'); document.body.append(dlg); } dlg.replaceChildren(form); if (!dlg.open) dlg.showModal(); focus?.focus(); }
  /* n – kelintas patvirtinimas; antrą kartą įrašomas žodis */
  function step(n, title, body, yes, next) {
    const form = node('form', '', 'in'), foot = node('div', '', 'ft'), no = node('button', T('cancel'), 'b'), go = node('button', n === 1 ? T('go') : yes, 'b c');
    no.type = 'button'; no.onclick = () => dlg.close(); foot.append(no, go);
    form.append(node('div', T('critical', { n }), 'crit'), node('h2', title), ...body);
    let word = null;
    if (n === 2) { const l = node('label', T('typeWord') + ' '); l.append(node('b', T('word'))); word = node('input', '', 'f'); word.autocomplete = 'off'; l.append(word); form.append(l); go.disabled = true; word.oninput = () => { go.disabled = word.value.trim().toUpperCase() !== T('word'); }; }
    form.append(foot); form.onsubmit = e => { e.preventDefault(); if (!go.disabled) next(form); };
    show(form, word || no); return go;
  }
  /* act: take, give arba alone. parts – galimos dalys, picked – pažymėtos iš anksto */
  function ask(act, v, parts, picked, send) {
    const key = { take: 'boxTake', give: 'boxGive', alone: 'boxAlone' }[act], tx = (i, x) => T(`ask.${key}.${i}`, { ...v, ...x });
    const set = node('fieldset', '', 'dalys'); set.append(node('legend', b('pick.' + act)));
    for (const p of parts) { const l = node('label'), i = node('input'), s = node('span'); i.type = 'checkbox'; i.value = p; i.checked = picked.includes(p); s.append(node('b', b(`parts.${p}.0`)), node('span', b(`parts.${p}.1`), 'mut')); l.append(i, s); set.append(l); }
    const chosen = () => [...set.querySelectorAll('input:checked')].map(x => x.value);
    const go = step(1, tx(0), [set, node('p', tx(1))], '', () => { const p = chosen(); step(2, T('again'), [node('p', b('chosen', { parts: names(p) })), node('p', tx(1))], tx(2), () => { dlg.close(); send(p); }); });
    set.onchange = () => { go.disabled = !chosen().length; }; set.onchange();
  }
  /* c – dalis, keista ir serveryje, ir svetainėje */
  function decide(c, send) {
    const op = x => b('ops.' + x), list = node('ul', '', 'skirt');
    for (const r of c.rows) {
      const li = node('li'); if (r.mine && r.theirs) li.className = 'both';
      li.append(node('b', kind(r.table) + (r.title ? ': ' + r.title : '')), node('span', [r.mine && b('mineOp', { op: op(r.mine) }), r.theirs && b('theirsOp', { op: op(r.theirs) })].filter(Boolean).join(', '), 'mut')); list.append(li);
    }
    const all = c.mine + c.theirs - c.both, body = [node('p', b('clashText', { part: names([c.part]), by: c.by || '', at: LAIKAS.show(c.at, LAIKAS.HOME), mine: c.mine, theirs: c.theirs })), list];
    if (all > c.rows.length) body.push(node('p', b('clashMore', { n: all - c.rows.length }), 'mut'));
    let set = null;
    if (c.both) {
      set = node('fieldset', '', 'dalys'); set.append(node('legend', b('keep', { n: c.both })));
      for (const k of ['serveris', 'debesis']) { const l = node('label'), i = node('input'), s = node('span'); i.type = 'radio'; i.name = 'keep'; i.value = k; s.append(node('b', b('keeps.' + k))); l.append(i, s); set.append(l); }
      body.push(set, node('p', b('keepNote')));
    } else body.push(node('p', b('merge')));
    const keep = () => c.both ? set.querySelector('input:checked')?.value : 'serveris';
    const go = step(1, b('clashTitle', { part: names([c.part]) }), body, '', () => { const k = keep(); step(2, T('again'), [node('p', c.both ? b('keeps.' + k) + '. ' + b('keepNote') : b('merge'))], b('decided'), () => { dlg.close(); send(k, [c.part]); }); });
    if (set) { go.disabled = true; set.onchange = () => { go.disabled = !keep(); }; }
  }
  return { ALL, names, free, ask, decide };
})();
