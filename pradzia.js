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
    const left = x.depart && daysTo(x.depart);
    const todo = x.tasks - x.done, stages = Object.keys(T('mis.stages')), late = before(d) && !!x.depart && left < 0, facts = [];
    if (before(d) && !d.off.includes('vyk')) facts.push(!x.depart ? ['–', S('mis.noDate')] : left > 0 ? [num(left), N('mis.days', left)] : left === 0 ? [S('mis.todayGo'), S('mis.todayGoN')] : [num(-left), N('mis.lateN', -left), true]);
    if (x.tasks) facts.push([`${num(x.done)} / ${num(x.tasks)}`, S('mis.tasks')]);
    facts.push([`${stages.indexOf(x.stage) + 1} / ${stages.length}`, S('mis.stage')], [num(x.active), N('mis.activeN', x.active)]);
    const [level, state] = late ? [1, S('mis.late')] : !x.tasks && !d.off.includes('vyk') ? [1, S('mis.noTasks')] : todo ? [1, N('mis.left', todo)] : [2, S('mis.going')];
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
/* dienos skaičiuojamos pagal Lietuvos kalendorių */
const day = t => Date.parse(new Date(t).toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' })), daysTo = t => Math.round((day(t) - day(Date.now())) / 864e5);
const date = t => new Date(t).toLocaleDateString(lang(), { timeZone: 'Europe/Vilnius', month: 'long', day: 'numeric' });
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

/* ---------- „Misija“: kas svarbu kiekviename etape ---------- */
const P = (key, v) => S('path.' + key, v);
/* eilutė: { text, done, all, href }; be done ir all – tik tekstas. Skaičiai rodomi tik tie, kurie sistemoje jau yra */
const bar = (text, done, all, none) => all ? { text, done, all } : { text: none };
const PATH = {
  pranesimas: { kom: x => x.silent === undefined ? null : bar(P('answered'), x.all - x.silent, x.all, S('kom.none')), mis: x => ({ text: P('notice', { date: date(x.since.pranesimas) }) }), inv: (x, d) => { const r = READ.inv(x, d); return { text: r.state + '. ' + r.why }; } },
  mobilizacija: { kom: (x, d) => bar(READ.kom(x, d).why, x.have, x.need, S('kom.noCompWhy')), inv: x => bar(S('inv.checked').replace(/^./, c => c.toUpperCase()) + '.', x.checked, x.boxes, S('inv.none') + '.'), mis: (x, d, trip) => trip && ({ ...bar(P('docs'), ...(x.areas.docs || [0, 0]), P('noDocs')), href: trip }) },
  vykimas: { mis: (x, d, trip) => trip && ({ ...bar(P('legs'), x.came, x.legs, P('noLegs')), href: trip }), kom: x => x.unfit === undefined ? null : bar(P('ok'), x.have - Math.min(x.have, x.unfit), x.have, P('noPicks')), inv: (x, d) => d.cargo && bar(P('cargo'), d.cargo.got, d.cargo.boxes, P('noCargo')) },
  atvykimas: { mis: (x, d, trip) => trip && ({ ...bar(P('arrival'), ...(x.areas.arrival || [0, 0]), P('noArrival')), href: trip }), inv: (x, d) => d.cargo && bar(P('cargo'), d.cargo.got, d.cargo.boxes, P('noCargo')) },
  veikla: { mis: () => ({ text: P('work') }), inv: x => { const n = [x.expired && `${num(x.expired)} ${N('inv.expiredN', x.expired)}`, x.short && `${num(x.short)} ${N('inv.shortN', x.short)}`].filter(Boolean); return { text: (n.length ? n.join(', ') : S('inv.fine')) + '.' }; } },
  perdavimas: { mis: () => ({ text: P('hand') }), inv: () => ({ text: P('leave') }) },
  grizimas: { mis: () => ({ text: P('back') }), inv: () => ({ text: P('check') }) },
  po: { mis: () => ({ text: P('report') }), proj: () => ({ text: P('costs') }), inv: () => ({ text: P('check') }) },
};
const STOPS = [96, 48, 92, 40, 84, 36, 90, 60], X = i => 6.2 + i * 12.5;
/* kelias pro stoteles; iki dabartinio etapo – ištisinis */
const road = n => STOPS.slice(1, n + 1).reduce((p, y, i) => { const a = X(i) * 10, b = X(i + 1) * 10, m = (a + b) / 2; return p + `C${m} ${STOPS[i]} ${m} ${y} ${b} ${y}`; }, `M${X(0) * 10} ${STOPS[0]}`);
function drawPath(d, links, see, view) {
  const m = d.mis;
  if (!m.id) return { say: [P('none'), P('noneText')], scene: '', about: links.mis ? `<p><a class="b p lone" href="${esc(links.mis)}">${esc(P('all'))}</a></p>` : '' };
  const ids = Object.keys(T('sit.path.stages')), now = ids.indexOf(m.stage), at = ids.includes(stop) ? ids.indexOf(stop) : now, id = ids[at], left = m.depart && daysTo(m.depart), names = T('sit.path.stages');
  const flag = !before(d) ? P('stageOf', { n: now + 1, all: ids.length }) : !m.depart ? '' : left > 0 ? N('path.left', left) : left === 0 ? P('today') : P('late');
  const say = [`${T('mis.kinds')[m.kind]} „${m.name}“`, before(d) ? m.depart ? P('go', { date: date(m.depart) }) : d.off.includes('vyk') ? '' : P('noGo') : T('mis.stages')[m.stage][1], flag];
  const scene = `<div class="path" tabindex="-1"><nav aria-label="${esc(P('aria'))}"><svg viewBox="0 0 1000 178" preserveAspectRatio="none" aria-hidden="true"><path d="${road(ids.length - 1)}" fill="none" stroke="#7fb5a4" stroke-width="4" stroke-dasharray="3 9" stroke-linecap="round" vector-effect="non-scaling-stroke"/>${now ? `<path d="${road(now)}" fill="none" stroke="#f6b903" stroke-width="6" stroke-linecap="round" vector-effect="non-scaling-stroke"/>` : ''}</svg>
    ${ids.map((s, i) => `<button class="stop${i < now ? ' was' : i === now ? ' now' : ''}" style="left:${X(i)}%;top:${STOPS[i]}px" data-do="homeStop" data-id="${s}" data-key="e${s}" aria-pressed="${i === at}"${i === now ? ' aria-current="step"' : ''}><i></i><span>${esc(names[s][0])}</span></button>`).join('')}</nav></div>`;
  /* išjungus dalį „Vykimas ir atvykimas“, jos eilučių nėra */
  const trip = d.off.includes('vyk') ? '' : `vykimas.html#${encodeURIComponent(m.id)}`, own = { ...links, mis: 'misijos.html#' + encodeURIComponent(m.id) };
  const go = (k, href) => href ? `<a class="go" href="${esc(href)}" aria-label="${esc(P('openOf', { name: name(k) }))}">${esc(P('open'))}</a>` : '';
  const rows = see.map(k => [k, PATH[id][k]?.(d[k], d, trip)]).filter(([, r]) => r).map(([k, r]) => `<div class="leg"><h3>${esc(name(k))}</h3><div class="t"><p>${esc(r.text)}</p>${r.all ? `<div class="bar${r.done >= r.all ? ' full' : ''}" aria-hidden="true"><i style="width:${Math.round(r.done / r.all * 100)}%"></i></div>` : ''}</div>${r.all ? `<b class="${r.done >= r.all ? 'full' : ''}">${esc(P('of', { n: num(r.done), all: num(r.all) }))}</b>` : ''}${go(k, r.href || own[k])}</div>`).join('');
  const since = m.since[id], when = at < now ? P('past') : at > now ? P('next') : since ? P('nowFrom', { date: date(since) }) : P('now');
  const rest = see.filter(k => ['man', 'atr', 'proj'].includes(k) && !PATH[id][k]);
  const about = `<div class="legs"><section><h2>${esc(names[id][1])}</h2><p class="mut">${esc(when)}</p>${rows || `<p class="box">${esc(P('hidden'))}</p>`}</section>
    ${rest.length ? `<aside class="box"><h3>${esc(P('side'))}</h3>${rest.map(k => `<div><b>${esc(name(k))}</b><p>${esc(view[k].state)}. ${esc(view[k].why)}</p>${go(k, links[k])}</div>`).join('')}</aside>` : ''}</div>`;
  return { say, scene, about };
}

/* ---------- „Diena“: artimiausių 14 dienų terminai ---------- */
const Y = (key, v) => S('day.' + key, v), next = (iso, n) => new Date(Date.parse(iso) + n * 864e5).toISOString().slice(0, 10), gap = (from, to) => Math.round((Date.parse(to) - Date.parse(from)) / 864e5);
const say = (iso, o) => new Date(iso).toLocaleDateString(lang(), { timeZone: 'UTC', ...o }), cap = x => x.replace(/^./, c => c.toUpperCase());
const long = (iso, today) => gap(today, iso) < 2 ? Y(gap(today, iso) ? 'tomorrow' : 'today') : cap(say(iso, { weekday: 'long' })) + ', ' + say(iso, { month: 'long', day: 'numeric' });
/* įvykiai (išvykimas, rotacija, 72 val.) rodomi, bet darbais neskaičiuojami */
const EVENTS = ['go', 'from', 'to', 'limit', 'talk', 'group'], work = x => !EVENTS.includes(x.k), open = x => work(x) && !x.done;
const hour = t => new Date(t).toLocaleTimeString(lang(), { timeZone: 'Europe/Vilnius', hour: '2-digit', minute: '2-digit' });
/* eilutė: [kas, paaiškinimas] */
const LINE = {
  task: x => [x.text, [x.me && Y('me'), x.place]],
  go: x => [`${Y(x.what === 'cargo' ? 'goCargo' : 'goPeople', { time: hour(x.at) })}: ${x.text}`, [x.place]],
  from: x => [Y('from', { no: x.no }), [x.place]], to: x => [Y('to', { no: x.no }), [x.place]],
  limit: x => [Y('limit', { time: hour(x.at) }), [x.place]],
  talk: x => [Y('talk', { time: hour(x.at), name: x.text }), [x.me && Y('talkMe'), x.remote ? Y('remote') : x.place]],
  group: x => [x.at ? Y('group', { time: hour(x.at), name: x.text }) : x.text, [x.place]],
  docs: x => [N(x.late ? 'day.docsLate' : 'day.docs', x.n), []], lots: x => [N(x.late ? 'day.lotsLate' : 'day.lots', x.n), []],
  own: x => [Y(x.late ? 'ownLate' : 'own', { name: x.text || T('sit.man.kinds')[x.kind] || x.kind }), []], need: x => [Y('need', { name: x.text || T('sit.man.kinds')[x.kind] || x.kind }), []],
};
const goTo = (x, links) => x.mod === 'mis' && !x.ref ? '' : ['task', 'go'].includes(x.k) ? `vykimas.html#${encodeURIComponent(x.ref)}/${x.no}/${x.k === 'go' ? 'kelias' : 'darbai'}` : x.mod === 'mis' ? 'misijos.html#' + encodeURIComponent(x.ref) : x.k === 'group' ? 'atranka.html#g/' + encodeURIComponent(x.ref) : x.k === 'talk' ? 'atranka.html#' + encodeURIComponent(x.ref) : links[x.mod];
function drawDay(d, links, see) {
  const { today, undated } = d.days, all = d.days.items.filter(x => see.includes(x.mod) || x.me), of = iso => all.filter(x => x.d === iso), days = Array.from({ length: 14 }, (_, i) => next(today, i));
  if (!days.includes(chosen)) chosen = today;
  const now = of(today), n = now.filter(open).length, late = now.filter(x => x.late).length;
  const head = [n ? N('day.wait', n) : Y(now.some(work) ? 'allDone' : 'nothing'), Y('note'), late ? N('day.lateN', late) : ''];
  const strip = `<div class="strip"><div role="group" aria-label="${esc(Y('aria'))}">${days.map(iso => {
    const l = of(iso), left = l.filter(open), go = l.find(x => x.k === 'go'), tag = go ? Y(go.what === 'cargo' ? 'cargoTag' : 'goTag') : iso === today ? Y('today') : l.some(x => x.k === 'limit') ? Y('limitTag') : l.some(x => x.k === 'from' || x.k === 'to') ? Y('rotTag') : l.some(x => x.k === 'talk') ? Y('talkTag') : l.some(x => x.k === 'group') ? Y('groupTag') : '';
    return `<button class="day${go ? ' out' : ''}" data-do="homeDay" data-id="${iso}" data-key="d${iso}" aria-pressed="${iso === chosen}" aria-label="${esc([long(iso, today), left.length ? N('day.count', left.length) : Y('free'), iso === today ? '' : tag].filter(Boolean).join('. '))}"><span>${esc(cap(say(iso, { weekday: 'short' })))}</span><b>${+iso.slice(8)}</b><span class="marks">${left.slice(0, 8).map(x => `<i${x.late ? ' class="late"' : ''}></i>`).join('')}${left.length > 8 ? `<em>+${left.length - 8}</em>` : ''}</span><span class="tag1">${esc(tag)}</span></button>`;
  }).join('')}</div></div>`;
  /* pirma vėluojantys, tada įvykiai ir paties žmogaus darbai, tada kiti jo modulių tvarka */
  const rank = x => (x.late && !x.done ? 0 : x.done ? 4 : work(x) ? x.me || x.mod === 'man' ? 2 : 3 : 1), sel = of(chosen).sort((a, b) => rank(a) - rank(b) || see.indexOf(a.mod) - see.indexOf(b.mod)), left = sel.filter(open).length;
  const rows = sel.map(x => {
    const [text, more] = LINE[x.k](x), sub = [x.late && !x.done && N(x.k === 'task' ? 'day.late' : 'day.over', gap(x.late, today)), ...more].filter(Boolean), href = goTo(x, links), body = `<span class="what"><b>${esc(text)}</b>${sub.length ? `<span class="mut">${x.late && !x.done ? `<strong>${esc(sub.shift())}</strong>${sub.length ? ', ' : ''}` : ''}${esc(sub.join(', '))}</span>` : ''}</span>`;
    return `<div class="todo${x.done ? ' done' : ''}${work(x) ? '' : ' event'}">${x.edit ? `<label><input type="checkbox" data-do="homeTick" data-id="${esc(x.id)}" data-key="k${esc(x.id)}"${x.done ? ' checked' : ''}>${body}</label>` : `<div class="flat">${body}</div>`}${href ? `<a class="go" href="${esc(href)}" aria-label="${esc(P('openOf', { name: name(x.mod) }))}">${esc(name(x.mod))}</a>` : ''}</div>`;
  }).join('');
  /* darbai be termino skaičiuojami iš visų misijų, todėl, kai jų kelios, vedama į jų sąrašą */
  const undatedLink = (d.trips || []).length > 1 ? links.mis : d.mis?.id && `vykimas.html#${encodeURIComponent(d.mis.id)}`;
  const later = days.slice(1).filter(iso => iso !== chosen && of(iso).some(x => !x.done)).slice(0, 4);
  const about = `<div class="legs"><section><h2>${esc(long(chosen, today))}</h2><p class="mut">${esc(!sel.some(work) ? (sel.length ? '' : Y('free')) : left ? N('day.left', left) : Y('done'))}</p>${rows}</section>
    <aside><h3>${esc(Y('soon'))}</h3>${later.length ? later.map(iso => `<div class="soon"><b>${esc(gap(today, iso) === 1 ? Y('tomorrow') : cap(say(iso, { weekday: 'short' })) + ', ' + +iso.slice(8) + ' d.')}</b><div>${of(iso).filter(x => !x.done).slice(0, 4).map(x => `<p>${esc(LINE[x.k](x)[0])}</p>`).join('')}</div></div>`).join('') : `<p>${esc(Y('soonNone'))}</p>`}
    ${undated && see.includes('mis') ? `<div class="soon"><b>${esc(Y('undated'))}</b><div><p>${esc(N('day.undatedN', undated))}</p>${undatedLink ? `<a class="go" href="${esc(undatedLink)}">${esc(P('open'))}</a>` : ''}</div></div>` : ''}</aside></div>`;
  return { say: head, scene: strip, about };
}
function tick(d, id, on) { const x = d.days.items.find(x => x.id === id); x.done = on; return x; }

/* ---------- kelios misijos ar pratybos ---------- */
/* iki MANY rodomos mygtukais, daugiau – sąrašu; wanted – paspausta, bet jos skaičiai dar negauti */
const MANY = 4; let wanted = '';
function drawTrips(d) {
  const all = d.trips || []; if (all.length < 2) return '';
  const now = wanted || d.mis?.id, sub = x => [T('mis.kinds')[x.kind], T('mis.stages')[x.stage][0]].join(', ');
  const body = all.length > MANY ? `<label>${esc(S('tripsQ', { n: all.length }))}<select class="f" data-do="homeTripList" data-key="trips">${all.map(x => `<option value="${esc(x.id)}"${x.id === now ? ' selected' : ''}>${esc(`${x.name} (${sub(x)})`)}</option>`).join('')}</select></label>`
    : all.map(x => `<button data-do="homeTrip" data-id="${esc(x.id)}" data-key="h${esc(x.id)}" aria-pressed="${x.id === now}"><b>${esc(x.name)}</b><span>${esc(sub(x))}</span></button>`).join('');
  return `<div class="trips" role="group" aria-label="${esc(S('tripsAria'))}"${wanted && wanted !== d.mis?.id ? ' aria-busy="true"' : ''}>${body}</div>`;
}
const pickTrip = (d, id) => { wanted = id; stop = ''; };

/* ---------- langas ---------- */
let picked = '', editing = false, look = '', stop = '', chosen = '';
/* visi žmogaus moduliai jo tvarka; nauji modulis prisideda gale ir yra matomas */
const mine = d => { const have = ORDER.filter(id => d[id]), saved = (d.layout?.order || []).filter(id => have.includes(id)); return [...saved, ...have.filter(id => !saved.includes(id))]; };
const shown = d => mine(d).filter(id => !(d.layout?.hidden || []).includes(id));
/* links – modulių nuorodos; grąžina juostą per visą plotį ir pasirinkto modulio aprašymą */
function draw(d, links) {
  if (wanted === d.mis?.id || !(d.trips || []).some(x => x.id === wanted)) wanted = '';
  const all = mine(d), see = shown(d), hidden = d.layout?.hidden || [], view = Object.fromEntries(all.map(id => [id, READ[id](d[id], d)]));
  if (!see.includes(picked)) picked = see.find(id => view[id].level === 0) || see[0] || '';
  const views = ['sit', ...(d.mis ? ['mis'] : []), ...(d.days ? ['day'] : [])], wish = look || d.layout?.first, mode = views.includes(wish) ? wish : 'sit';
  const arrow = p => `<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="2.2" aria-hidden="true"><path d="${p}"/></svg>`;
  const move = (id, by, off) => `<button class="b i" data-do="homeMove" data-id="${id}" data-by="${by}" data-key="m${by}${id}" aria-label="${esc(S(by < 0 ? 'up' : 'down', { name: name(id) }))}"${off ? ' disabled' : ''}>${arrow(by < 0 ? 'M3 11l6-6 6 6' : 'M3 7l6 6 6-6')}</button>`;
  const edit = editing ? `<div class="edit"><h3>${esc(S('editTitle'))}</h3><p class="mut">${esc(S('editNote'))}</p>${all.map((id, i) => `<div class="li"><label><input type="checkbox" data-do="homeShow" data-id="${id}" data-key="s${id}"${hidden.includes(id) ? '' : ' checked'}>${esc(name(id))}</label>${move(id, -1, !i)}${move(id, 1, i === all.length - 1)}</div>`).join('')}${views.length > 1 ? `<label class="first">${esc(S('firstQ'))}<select class="f" data-do="homeFirst" data-key="first">${views.map(v => `<option value="${v}"${(d.layout?.first || 'sit') === v ? ' selected' : ''}>${esc(S('views.' + v))}</option>`).join('')}</select></label>` : ''}<div><button class="b t" data-do="homeReset" data-key="reset">${esc(S('reset'))}</button></div></div>` : '';
  const path = mode === 'mis' ? drawPath(d, links, see, view) : mode === 'day' ? drawDay(d, links, see) : null;
  const say = path ? path.say : headline(d, view, hidden);
  const tabs = views.length > 1 ? `<div class="views" role="group" aria-label="${esc(S('viewsAria'))}">${views.map(v => `<button data-do="homeView" data-id="${v}" data-key="v${v}" aria-pressed="${v === mode}">${esc(S('views.' + v))}</button>`).join('')}</div>` : '';
  const things = `<div class="scene"><div class="w">${see.map(id => `<button class="thing${['kom', 'inv'].includes(id) ? ' big' : ''}" data-do="homePick" data-id="${id}" data-key="t${id}" aria-pressed="${id === picked}">${ART[id](d[id], view[id].level)}<span class="tagged l${view[id].level}"><b>${esc(name(id))}</b><span>${esc(view[id].state)}</span></span></button>`).join('')}</div></div>`;
  const top = `<section class="sit${{ mis: ' onpath', day: ' onday' }[mode] || ''}"><div class="w"><div class="bar1">${tabs}${all.length > 1 ? `<button class="b" data-do="homeEdit" data-key="edit" aria-expanded="${editing}">${esc(S(editing ? 'done' : 'edit'))}</button>` : ''}</div>${mode === 'day' ? '' : drawTrips(d)}<div class="say"><h2>${esc(say[0])}</h2>${say[2] ? `<strong>${esc(say[2])}</strong>` : ''}${say[1] ? `<p>${esc(say[1])}</p>` : ''}</div>${edit}</div>${path ? path.scene : things}</section>`;
  if (path) return { top, about: path.about, shown: see };
  const x = view[picked], href = picked === 'mis' && d.mis.id ? 'misijos.html#' + encodeURIComponent(d.mis.id) : links[picked];
  const notes = x ? [x.note, each(picked, d[picked])].filter(Boolean) : [];
  const about = !x ? `<p class="box">${esc(S('allHidden'))}</p>` : `<section class="about" id="about" aria-live="polite"><div><h2>${esc(name(picked))}</h2><p>${esc(x.why)}</p>${notes.map(n => `<p class="mut">${esc(n)}</p>`).join('')}${href ? `<a class="b p" href="${esc(href)}">${esc(S(picked === 'man' ? 'openBadge' : picked === 'mis' && d.mis.id ? 'openMission' : 'open'))}</a>` : ''}</div>
    ${x.facts.length ? `<dl>${x.facts.map(([n, text, risk]) => `<div><dt${risk ? ' class="risk"' : ''}>${esc(n)}</dt><dd>${esc(text)}</dd></div>`).join('')}</dl>` : ''}</section>`;
  return { top, about, shown: see };
}
/* ką daro mygtukai; keep grąžina išdėstymą su pakeista dalimi */
const pick = id => { picked = id; }, toggle = () => { editing = !editing; }, turn = v => { look = v; stop = ''; }, stopAt = id => { stop = id; }, pickDay = iso => { chosen = iso; };
const keep = (d, part) => ({ order: mine(d), hidden: d.layout?.hidden || [], first: d.layout?.first || 'sit', ...part });
function move(d, id, by) { const order = mine(d), i = order.indexOf(id); order.splice(i, 1); order.splice(i + by, 0, id); return keep(d, { order }); }
const show = (d, id, on) => keep(d, { hidden: [...(d.layout?.hidden || []).filter(x => x !== id), ...(on ? [] : [id])] });
return { draw, pickTrip, pick, toggle, turn, stopAt, pickDay, tick, keep, move, show, any: d => ORDER.some(id => d[id]) };
})();
