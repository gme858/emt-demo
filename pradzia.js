/* Pradžios langas „Situacija“: kiekvienas modulis pavaizduotas savo daiktu, punktyru – ko dar trūksta.
   Skaičius pagal teises atiduoda duomenų bazės funkcija home_state, čia jie tik paverčiami vaizdu ir sakiniais.
   Naujas modulis: dalis READ (ką reiškia skaičiai), piešinys ART ir tekstai sit.<modulis>. */
window.PRADZIA = (() => {
const ORDER = ['kom', 'inv', 'mis', 'atr', 'proj', 'man'];
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const S = (key, v) => T('sit.' + key, v), lang = () => document.documentElement.lang || 'lt';
/* tekstas pagal skaičių */
const N = (key, n, v = {}) => { const all = T('sit.' + key), i = { one: 0, few: 1 }[new Intl.PluralRules(lang()).select(n)] ?? 2; return T(`sit.${key}.${Math.min(i, all.length - 1)}`, { n, ...v }); };
const num = n => new Intl.NumberFormat(lang()).format(n), eur = n => new Intl.NumberFormat(lang(), { style: 'currency', currency: 'EUR', maximumFractionDigits: 0 }).format(n);
const name = id => id === 'man' ? S('mine') : T('modules')[id][0];
const list = a => new Intl.ListFormat(lang(), { type: 'conjunction' }).format(a);

/* ---------- ką reiškia skaičiai ---------- */
/* dar neišvykta: misijos nėra arba ji ruošiama; išvykus trūkumai išvykti nebetrukdo */
const before = d => !d.mis?.stage || ['pranesimas', 'mobilizacija'].includes(d.mis.stage);
/* level: 0 – trukdo išvykti, 1 – yra ką sutvarkyti, 2 – tvarkoje; facts: [skaičius, tekstas, ar svarbu] */
const READ = {
  kom(x, d) {
    const block = before(d) ? 0 : 1, lack = x.need - x.have;
    const facts = [[`${num(x.have)} / ${num(x.need)}`, S(x.unfit === undefined ? 'kom.could' : 'kom.posts'), lack > 0]];
    if (x.unfit) facts.push([num(x.unfit), N('kom.unfitN', x.unfit), true]);
    if (x.silent && before(d)) facts.push([num(x.silent), N('kom.silentN', x.silent)]);
    if (x.soon) facts.push([num(x.soon), N('kom.soonN', x.soon), true]);
    facts.push([`${num(x.ok)} / ${num(x.all)}`, S('kom.okN')]);
    const roles = x.lack.map(r => (r.name || T('mis.roles')[r.role] || r.role).replace(/^./, c => c.toLowerCase()).replace('(wash)', '(WASH)') + (r.n > 1 ? ` (${r.n})` : ''));
    const [level, state, why] = !x.all ? [1, S('kom.none'), S('kom.noneWhy')] : !x.need ? [1, S('kom.noComp'), S('kom.noCompWhy')]
      : lack > 0 ? [block, N('kom.lack', lack), S('kom.lackWhy', { list: list(roles) })] : x.unfit ? [d.mis.kind === 'misija' ? block : 1, N('kom.unfit', x.unfit), S('kom.unfitWhy')]
      : x.soon ? [1, S('kom.soon'), S('kom.soonWhy')] : [2, S('kom.fine'), S('kom.fineWhy')];
    return { level, state, why, facts };
  },
  inv(x, d) {
    const left = x.boxes - x.checked, facts = [[`${num(x.checked)} / ${num(x.boxes)}`, S('inv.checked'), left > 0]];
    if (x.expired) facts.push([num(x.expired), N('inv.expiredN', x.expired), true]);
    if (x.soon) facts.push([num(x.soon), N('inv.soonN', x.soon, { warn: x.warn })]);
    if (x.short) facts.push([num(x.short), N('inv.shortN', x.short), true]);
    if (x.ships) facts.push([num(x.ships), N('inv.shipsN', x.ships)]);
    const [level, state, why] = !x.boxes ? [1, S('inv.none'), S('inv.noneWhy')] : left ? [before(d) ? 0 : 1, N('inv.check', left), S('inv.checkWhy', { done: num(x.checked), all: num(x.boxes) })]
      : x.expired ? [1, S('inv.expired'), S('inv.expiredWhy')] : x.short ? [1, S('inv.short'), S('inv.shortWhy')] : x.soon ? [1, S('inv.soon'), S('inv.soonWhy')] : [2, S('inv.fine'), S('inv.fineWhy')];
    return { level, state, why, facts, note: x.hidden ? S('inv.hidden') : '' };
  },
  mis(x, d) {
    if (!x.id) return { level: 2, state: S('mis.none'), why: S('mis.noneWhy'), facts: [] };
    /* dienos skaičiuojamos pagal Lietuvos kalendorių */
    const day = t => Date.parse(new Date(t).toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' })), left = x.depart && Math.round((day(x.depart) - day(Date.now())) / 864e5);
    const todo = x.tasks - x.done, stages = Object.keys(T('mis.stages')), late = before(d) && !!x.depart && left < 0, facts = [];
    if (before(d)) facts.push(!x.depart ? ['–', S('mis.noDate')] : left > 0 ? [num(left), N('mis.days', left)] : left === 0 ? [S('mis.todayGo'), S('mis.todayGoN')] : [num(-left), N('mis.lateN', -left), true]);
    if (x.tasks) facts.push([`${num(x.done)} / ${num(x.tasks)}`, S('mis.tasks')]);
    facts.push([`${stages.indexOf(x.stage) + 1} / ${stages.length}`, S('mis.stage')], [num(x.active), N('mis.activeN', x.active)]);
    const [level, state] = late ? [1, S('mis.late')] : !x.tasks ? [1, S('mis.noTasks')] : todo ? [1, N('mis.left', todo)] : [2, S('mis.going')];
    return { level, state, why: S('mis.why', { kind: T('mis.kinds')[x.kind], name: x.name, stage: T('mis.stages')[x.stage][0] }), facts };
  },
  atr(x) {
    const facts = [[num(x.sent), N('atr.sentN', x.sent), x.sent > 0]];
    if (x.people) facts.push([num(x.people), N('atr.peopleN', x.people)]);
    facts.push([num(x.active), N('atr.activeN', x.active)]);
    const [level, state, why] = !x.active ? [2, S('atr.none'), S('atr.noneWhy')] : x.sent ? [1, N('atr.wait', x.sent), S('atr.waitWhy')] : [2, S('atr.fine'), S('atr.fineWhy')];
    return { level, state, why, facts };
  },
  proj(x) {
    if (!x.plan) return { level: 1, state: S('proj.none'), why: S('proj.noneWhy'), facts: [] };
    const p = Math.floor(x.bought / x.plan * 100), over = x.given !== undefined && Math.max(x.plan, x.detailed) > x.given + .005;
    const [level, state, why] = over ? [1, S('proj.over'), S('proj.overWhy', { year: x.year })] : [2, S('proj.fine', { p }), S('proj.fineWhy', { year: x.year, plan: eur(x.plan) })];
    return { level, state, why, facts: [[p + ' %', S('proj.bought', { year: x.year })], [num(x.asking), N('proj.askN', x.asking)], [num(x.buying), N('proj.buyN', x.buying)], [num(x.done), N('proj.doneN', x.done)]] };
  },
  man(x) {
    const docs = list(x.kinds.map(k => T('sit.man.kinds')[k] || k)), facts = [];
    if (x.bad) facts.push([num(x.bad), N('man.badN', x.bad), true]);
    if (x.soon) facts.push([num(x.soon), N('man.soonN', x.soon)]);
    if (x.polls) facts.push([num(x.polls), N('man.pollN', x.polls), true]);
    facts.push([`${num(x.all - x.bad)} / ${num(x.all)}`, S('man.okN')]);
    const [level, state, why] = !x.ok ? [0, S('man.cannot'), S('man.cannotWhy', { list: docs })] : x.polls ? [1, S('man.poll'), S('man.pollWhy')] : x.bad ? [1, S('man.renew'), S('man.renewWhy', { list: docs })]
      : x.soon ? [1, S('man.soon'), S('man.renewWhy', { list: docs })] : [2, S('man.fine'), S('man.fineWhy')];
    return { level, state, why, facts };
  },
};
/* antraštė apie visą komandą: skaičiuojami ir paslėpti moduliai, kad paslėpus kliūtis nedingtų */
function headline(d, view, hidden) {
  const parts = ['kom', 'inv'].filter(id => d[id]), stop = parts.filter(id => view[id].level === 0), off = stop.filter(id => hidden.includes(id));
  if (!before(d)) return [S('away', { stage: T('mis.stages')[d.mis.stage][0] }), S('awayWhy', { name: d.mis.name })];
  if (stop.length) return [S('cannot'), [...stop.map(id => view[id].state + '.'), S('dashed'), off.length ? S('hiddenToo', { list: list(off.map(name)) }) : ''].filter(Boolean).join(' ')];
  if (parts.length === 2 && parts.every(id => d[id].boxes || d[id].need)) return [S('can'), S('canWhy')];
  return [S(parts.length ? 'partly' : 'today'), ''];
}

/* ---------- piešiniai ---------- */
/* tall – kiek aukščio piešinys užima: telefone tuščia vieta virš jo nerodoma */
const svg = (w, body, tall = 150) => `<svg style="--gap:${tall - 150}px" viewBox="0 0 ${w} 150" preserveAspectRatio="xMidYMax meet" aria-hidden="true">${body}</svg>`;
const LACK = 'fill="#fff" fill-opacity=".55" stroke="#a83a00" stroke-width="2" stroke-dasharray="4 3"', TRIM = 'stroke="#f6b903" stroke-width="3" fill="none"';
/* daug vienetų: vienas piešinėlis reiškia kelis; trūkumas apvalinamas į didesnę pusę, kad nedingtų */
const per = (all, most) => Math.max(1, Math.ceil(all / most));
function crowd(all, have, most, at, shape, trim) {
  const k = per(all, most), n = Math.ceil(all / k), full = n - Math.ceil((all - have) / k); let yes = '', no = '', line = '';
  for (let i = 0; i < n; i++) { const [x, y] = at(i, n); if (i < full) { yes += shape(x, y); line += trim(x, y); } else no += shape(x, y); }
  return [yes, no, line];
}
const PEOPLE = 24, BOXES = 40;
const ART = {
  kom(x) {
    const all = x.need || Math.min(x.all, PEOPLE), have = x.need ? x.have : 0, n = Math.ceil(all / per(all, PEOPLE)), cols = n > 6 ? Math.ceil(n / 2) : n;
    const [yes, no, line] = crowd(all, have, PEOPLE, i => [8 + (i % cols) * 24, n > 6 && i < cols ? 6 : 76],
      (a, b) => `M${a + 4} ${b + 9}a7 7 0 1 1 14 0a7 7 0 1 1 -14 0ZM${a + 5} ${b + 18}H${a + 17}Q${a + 22} ${b + 18} ${a + 22} ${b + 24}V${b + 43}H${a + 18}V${b + 68}H${a + 12}V${b + 48}H${a + 10}V${b + 68}H${a + 4}V${b + 43}H${a}V${b + 24}Q${a} ${b + 18} ${a + 5} ${b + 18}Z`, (a, b) => `M${a + 4} ${b + 33}H${a + 18}`);
    return svg(Math.max(80, cols * 24 + 14), `<path d="${yes}" fill="#0b5d4b" stroke="#cfe0e6" stroke-width="1.5"/><path d="${line}" ${TRIM}/><path d="${no}" ${LACK}/>`, n > 6 ? 150 : 80);
  },
  inv(x) {
    const all = x.boxes || 6, n = Math.ceil(all / per(all, BOXES)), cols = Math.min(8, Math.max(3, Math.ceil(Math.sqrt(n * 1.6))));
    const [yes, no, line] = crowd(all, x.checked, BOXES, i => [10 + (i % cols) * 30, 121 - Math.floor(i / cols) * 28], (a, b) => `M${a + 1} ${b + 1}H${a + 28}V${b + 26}H${a + 1}Z`, (a, b) => `M${a + 9} ${b + 11}H${a + 20}`);
    return svg(cols * 30 + 20, `<path d="${yes}" fill="#407153" stroke="#1e3a2a" stroke-width="1.5"/><path d="${line}" ${TRIM}/><path d="${no}" ${LACK}/>`, Math.ceil(n / cols) * 28 + 10);
  },
  mis(x) {
    /* kelias: viena atkarpa – vienas darbas arba lygi jų dalis */
    const n = Math.min(12, x.tasks || 0), full = n && Math.floor(x.done / x.tasks * n), w = 164 / (n || 1), road = (from, to) => { let p = ''; for (let i = from; i < to; i++) p += `M${(4 + i * w).toFixed(1)} 136h${(w - 4).toFixed(1)}v10h-${(w - 4).toFixed(1)}Z`; return p; };
    return svg(172, `<path d="M12 52H112V116H12Z" fill="#f3f1e6"/><path d="M12 52H112V64H12Z" fill="#407153"/><path d="M112 72H142L160 94V116H112Z" fill="#407153"/><path d="M120 79H139L150 94H120Z" fill="#cfe0e6"/><path d="M55 78H69V84H75V98H69V104H55V98H49V84H55Z" fill="#0b5d4b"/><circle cx="40" cy="118" r="13" fill="#17201c"/><circle cx="40" cy="118" r="5" fill="#cfe0e6"/><circle cx="136" cy="118" r="13" fill="#17201c"/><circle cx="136" cy="118" r="5" fill="#cfe0e6"/>
      ${n ? `<path d="${road(0, full)}" fill="#0b5d4b"/><path d="${road(full, n)}" fill="#fff" stroke="#a83a00" stroke-width="1.5"/>` : '<path d="M4 141H168" stroke="#56625c" stroke-width="3"/>'}`);
  },
  atr(x) {
    const wait = Math.min(3, x.sent), rows = [0, 1, 2].map(i => i < wait ? `<path d="M38 ${52 + i * 28}h16v16h-16Z" fill="#fff" stroke="#a83a00" stroke-width="2.5" stroke-dasharray="4 3"/>` : x.active ? `<path d="M38 ${52 + i * 28}h16v16h-16Z" fill="#0b5d4b"/><path d="M41 ${60 + i * 28}l4 4l7 -8" fill="none" stroke="#fff" stroke-width="2.5"/>` : '').join('');
    return svg(140, `<path d="M24 26H116Q122 26 122 32V142Q122 148 116 148H24Q18 148 18 142V32Q18 26 24 26Z" fill="#8a5a2b"/><path d="M28 38H112V138H28Z" fill="#fff"/><path d="M50 18H62Q62 8 70 8T78 18H90V34H50Z" fill="#56625c"/>${rows}${x.active ? '<path d="M63 56H102M63 65H90M63 84H102M63 93H94M63 112H102M63 121H86" stroke="#87938c" stroke-width="4"/>' : ''}`);
  },
  proj(x) {
    const p = x.plan ? Math.min(1, x.bought / x.plan) : 0, a = p * 2 * Math.PI, ring = p >= .999 ? '<circle cx="70" cy="86" r="60" fill="#f6b903" stroke="#17201c" stroke-width="2"/>'
      : `<circle cx="70" cy="86" r="60" fill="#fff" stroke="#17201c" stroke-width="2"/>${p > .005 ? `<path d="M70 86V26A60 60 0 ${p > .5 ? 1 : 0} 1 ${(70 + 60 * Math.sin(a)).toFixed(1)} ${(86 - 60 * Math.cos(a)).toFixed(1)}Z" fill="#f6b903" stroke="#17201c" stroke-width="2"/>` : ''}`;
    return svg(140, `${ring}<circle cx="70" cy="86" r="37" fill="#0b5d4b"/><path d="M84 71A19 19 0 1 0 84 101M45 81H72M45 91H70" fill="none" stroke="#fff" stroke-width="6"/>`);
  },
  man(x, level) {
    return svg(140, `<path d="M52 0L66 34M88 0L74 34" stroke="#0b5d4b" stroke-width="7"/><path d="M28 32H112Q120 32 120 40V140Q120 148 112 148H28Q20 148 20 140V40Q20 32 28 32Z" fill="#fff" stroke="#17201c" stroke-width="2"/><path d="M58 40H82V46H58Z" fill="#17201c"/><circle cx="70" cy="72" r="13" fill="#407153"/><path d="M44 110Q44 89 70 89T96 110Z" fill="#407153"/><path d="M36 121H86M36 133H74" stroke="#87938c" stroke-width="5"/>
      ${level < 2 ? '<circle cx="110" cy="124" r="18" fill="#a83a00"/><path d="M110 113V127M110 131V136" stroke="#fff" stroke-width="5"/>' : ''}`);
  },
};
const each = (id, x) => { const k = id === 'kom' ? per(x.need, PEOPLE) : id === 'inv' ? per(x.boxes, BOXES) : 1; return k > 1 ? S('each', { n: N(id === 'kom' ? 'people' : 'boxesOf', k) }) : ''; };

/* ---------- langas ---------- */
let picked = '', editing = false;
/* visi žmogaus moduliai jo tvarka; nauji modulis prisideda gale ir yra matomas */
const mine = d => { const have = ORDER.filter(id => d[id]), saved = (d.layout?.order || []).filter(id => have.includes(id)); return [...saved, ...have.filter(id => !saved.includes(id))]; };
const shown = d => mine(d).filter(id => !(d.layout?.hidden || []).includes(id));
/* links – modulių nuorodos; grąžina juostą per visą plotį ir pasirinkto modulio aprašymą */
function draw(d, links) {
  const all = mine(d), see = shown(d), hidden = d.layout?.hidden || [], view = Object.fromEntries(all.map(id => [id, READ[id](d[id], d)]));
  if (!see.includes(picked)) picked = see.find(id => view[id].level === 0) || see[0] || '';
  const [title, why] = headline(d, view, hidden), arrow = p => `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" aria-hidden="true"><path d="${p}"/></svg>`;
  const move = (id, by, off) => `<button class="b i" data-do="homeMove" data-id="${id}" data-by="${by}" data-key="m${by}${id}" aria-label="${esc(S(by < 0 ? 'up' : 'down', { name: name(id) }))}"${off ? ' disabled' : ''}>${arrow(by < 0 ? 'M3 11l6-6 6 6' : 'M3 7l6 6 6-6')}</button>`;
  const edit = editing ? `<div class="edit"><h3>${esc(S('editTitle'))}</h3><p class="mut">${esc(S('editNote'))}</p>${all.map((id, i) => `<div class="li"><label><input type="checkbox" data-do="homeShow" data-id="${id}" data-key="s${id}"${hidden.includes(id) ? '' : ' checked'}>${esc(name(id))}</label>${move(id, -1, !i)}${move(id, 1, i === all.length - 1)}</div>`).join('')}<div><button class="b t" data-do="homeReset" data-key="reset">${esc(S('reset'))}</button></div></div>` : '';
  const top = `<section class="sit"><div class="w"><div class="say"><h2>${esc(title)}</h2>${all.length > 1 ? `<button class="b" data-do="homeEdit" data-key="edit" aria-expanded="${editing}">${esc(S(editing ? 'done' : 'edit'))}</button>` : ''}${why ? `<p>${esc(why)}</p>` : ''}</div>${edit}</div>
    <div class="scene"><div class="w">${see.map(id => `<button class="thing${['kom', 'inv'].includes(id) ? ' big' : ''}" data-do="homePick" data-id="${id}" data-key="t${id}" aria-pressed="${id === picked}">${ART[id](d[id], view[id].level)}<span class="tagged l${view[id].level}"><b>${esc(name(id))}</b><span>${esc(view[id].state)}</span></span></button>`).join('')}</div></div></section>`;
  const x = view[picked], href = picked === 'mis' && d.mis.id ? 'misijos.html#' + encodeURIComponent(d.mis.id) : links[picked];
  const notes = x ? [x.note, each(picked, d[picked])].filter(Boolean) : [];
  const about = !x ? `<p class="box">${esc(S('allHidden'))}</p>` : `<section class="about" id="about" aria-live="polite"><div><h2>${esc(name(picked))}</h2><p>${esc(x.why)}</p>${notes.map(n => `<p class="mut">${esc(n)}</p>`).join('')}${href ? `<a class="b p" href="${esc(href)}">${esc(S(picked === 'man' ? 'openBadge' : picked === 'mis' && d.mis.id ? 'openMission' : 'open'))}</a>` : ''}</div>
    ${x.facts.length ? `<dl>${x.facts.map(([n, text, risk]) => `<div><dt${risk ? ' class="risk"' : ''}>${esc(n)}</dt><dd>${esc(text)}</dd></div>`).join('')}</dl>` : ''}</section>`;
  return { top, about, shown: see };
}
/* ką daro mygtukai; grąžina naują išdėstymą, jei jis pakeistas */
const pick = id => { picked = id; }, toggle = () => { editing = !editing; };
function move(d, id, by) { const order = mine(d), i = order.indexOf(id); order.splice(i, 1); order.splice(i + by, 0, id); return { order, hidden: d.layout?.hidden || [] }; }
const show = (d, id, on) => ({ order: mine(d), hidden: [...(d.layout?.hidden || []).filter(x => x !== id), ...(on ? [] : [id])] });
return { draw, pick, toggle, move, show, any: d => ORDER.some(id => d[id]) };
})();
