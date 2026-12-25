/* Projekto eiga: kas padaryta, ko laukiama, planas ir maketai. Turinys ateina iš duomenų bazės (project_board),
   ji jį atiduoda tik sistemos administratoriui. Čia tik piešiama. */
(() => {
const $ = id => document.getElementById(id), api = window.EMT, dlg = $('dlg');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const STATUS = { done: 'Padaryta', doing: 'Daroma dabar', wait: 'Laukia Jūsų', plan: 'Suplanuota', later: 'Atidėta' };
const CELL = { done: 'done', doing: 'doing', wait: 'wait', part: 'plan', none: 'later' };
const DAY = 864e5, day = s => Date.parse(s + 'T00:00:00Z');
const dd = s => new Date(day(s)).toLocaleDateString('lt-LT', { month: 'long', day: 'numeric', timeZone: 'UTC' });
/* „wait“ klasė lemtis.css jau užimta */
const css = s => s === 'wait' ? 'todo' : esc(s);
const dot = s => `<span class="dot ${css(s)}" aria-hidden="true"></span>`;
const href = u => /^(https:\/\/|\.\/)/.test(u || '') ? esc(u) : '';
const link = (u, text, cls = 'act') => href(u) ? `<a class="${cls}" href="${href(u)}"${u.startsWith('http') ? ' target="_blank" rel="noopener"' : ''}>${esc(text)}</a>` : '';

let board = null, updated = '', images = null;
const onMap = () => !!board.map && /^#zemelapis/.test(location.hash);
const head = here => `<header class="top"><h1>Projekto eiga</h1><span class="mut">Atnaujinta ${esc(new Date(updated).toLocaleString('lt-LT', { dateStyle: 'short', timeStyle: 'short' }))}</span><nav aria-label="Langai"><a class="b" href="#"${here ? '' : ' aria-current="page"'}>Eiga</a>${board.map ? `<a class="b" href="#zemelapis"${here ? ' aria-current="page"' : ''}>Žemėlapis</a>` : ''}<a class="b" href="app">LEMTis</a></nav></header>`;
function show() {
  document.body.classList.toggle('map', onMap());
  if (!onMap()) { draw(board); if (images) pictures(images); return; }
  $('app').innerHTML = head(true) + '<main class="mm"></main>';
  ZEMELAPIS(document.querySelector('.mm'), board.map, decodeURIComponent(location.hash.split('/')[1] || ''));
}
/* pereinant tarp skilčių tame pačiame lange, jis neperpiešiamas */
addEventListener('hashchange', () => { if (board && (onMap() || document.body.classList.contains('map') || !location.hash)) { show(); if (!location.hash) scrollTo(0, 0); } });

const message = (title, text, button) => { $('app').innerHTML = `<main class="login"><div><h1 class="s">${esc(title)}</h1><p>${esc(text)}</p>${button}</div></main>`; };
const button = (id, text) => `<button class="b p" id="${id}">${esc(text)}</button>`;

async function start() {
  try {
    const signIn = () => { message('Projekto eiga', 'Šį langą mato tik sistemos administratorius.', button('in', 'Prisijungti')); $('in').onclick = () => { location.href = 'app#d4shboard'; }; };
    if (!await api.session() || await api.code.state() === 'ask') return signIn();
    const a = await api.access();
    if (!a || a.must_change || a.need_code) return signIn();
    const team = a.teams.find(t => t.sys);
    if (!team) { message('Neturite teisės', 'Projekto eigą mato tik sistemos administratorius.', button('home', 'Į pradžią')); $('home').onclick = () => { location.href = 'app'; }; return; }
    const rows = await api.board(team.id), d = Object.fromEntries(rows.map(r => [r.key, r.data]));
    board = d; updated = rows.map(r => r.updated_at).sort().at(-1); show();
    images = await api.board(team.id, true); if (!onMap()) pictures(images);
  } catch (e) {
    console.error(e);
    if ($('app').querySelector('.pro')) return; /* langas jau rodomas, nepavyko tik vaizdai */
    message('Nepavyko atidaryti', 'Patikrinkite interneto ryšį ir bandykite dar kartą.', button('again', 'Bandyti dar kartą')); $('again').onclick = start;
  }
}

/* ---------- planas ---------- */
function gantt(p) {
  const a = day(p.from), b = day(p.to), at = t => (t - a) / (b - a) * 100, now = Math.floor(Date.now() / DAY) * DAY, seen = now >= a && now <= b;
  const months = []; for (let d = new Date(a); +d < b; d = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1))) months.push(+d);
  const weeks = []; for (let d = a; d < b; d += 7 * DAY) weeks.push(d);
  const name = d => new Date(d).toLocaleDateString('lt-LT', { month: 'long', timeZone: 'UTC' });
  const grid = weeks.map(w => `<i style="left:${at(w)}%"></i>`).join('') + (seen ? `<i class="now" style="left:${at(now)}%"></i>` : '');
  const range = r => r.from === r.to ? dd(r.from) : `${dd(r.from)} – ${dd(r.to)}`;
  /* mėnesio pavadinimas nerodomas, jei iki kito mėnesio jam per mažai vietos */
  return `<div class="gantt"><div class="ax" aria-hidden="true"><span></span><div>${months.filter((m, i) => (months[i + 1] || b) - m > 12 * DAY).map(m => `<span style="left:${at(m)}%">${esc(name(m))}</span>`).join('')}</div></div>
    ${p.rows.map(r => `<div class="g"><div><b>${esc(r.name)}</b><span class="mut">${esc(r.kind === 'doing' ? `Pradėta ${dd(r.from)}, siūloma pabaiga ${dd(r.to)}` : (r.kind === 'done' ? '' : 'Siūloma: ') + range(r))}</span></div><div class="tr" aria-hidden="true">${grid}<u class="${esc(r.kind)}" style="left:${at(day(r.from))}%;width:${at(day(r.to) + DAY) - at(day(r.from))}%"></u></div></div>`).join('')}
    <div class="key"><span><span class="tr"><u></u></span>Padaryta</span><span><span class="tr"><u class="doing"></u></span>Daroma dabar</span><span><span class="tr"><u class="plan"></u></span>Siūloma</span>${seen ? '<span><span class="ln"></span>Šiandien</span>' : ''}</div></div>`;
}

/* ---------- langas ---------- */
const section = (id, title, note, body, cls = 'box') => `<section class="${cls}" id="${id}"><div class="sec"><h2>${esc(title)}</h2>${note ? `<span class="mut">${esc(note)}</span>` : ''}</div>${body}</section>`;
function functions(map) {
  const all = ZEMELAPIO_LAPAI(map), kinds = Object.entries(ZEMELAPIO_BUSENOS), most = Math.max(...map[3].map(m => ZEMELAPIO_LAPAI(m).length));
  const count = (list, s) => list.filter(x => x[1] === s).length;
  return `<div class="key" style="margin:0 0 14px">${kinds.map(([s, [name, cls]]) => `<span><span class="dot ${cls}"></span>${name}: ${count(all, s)}</span>`).join('')}</div>
    ${map[3].filter(m => m[0] !== 'Tikslai').map(m => { const l = ZEMELAPIO_LAPAI(m), parts = kinds.filter(([s]) => count(l, s)); return `<a class="fn" href="#zemelapis/${encodeURIComponent(m[0])}" title="${esc(parts.map(([s, [n]]) => `${n}: ${count(l, s)}`).join(', '))}"><b>${esc(m[0])}</b><span class="bar" style="width:${l.length / most * 100}%">${parts.map(([s, [, cls]]) => `<span class="${cls}" style="flex:${count(l, s)}"></span>`).join('')}</span><span>${l.length}</span></a>`; }).join('')}`;
}
function draw(d) {
  const groups = Object.keys(STATUS).map(s => [s, (d.works || []).filter(w => w.status === s)]).filter(([, w]) => w.length);
  $('app').innerHTML = `${head(false)}
  <main>
    <section class="box sum"><p class="lead">${esc(d.lead)}</p>
      <nav class="links" aria-label="Skiltys"><a href="#reikia">Reikia Jūsų</a><a href="#planas">Planas</a><a href="#moduliai">Moduliai</a>${d.map ? '<a href="#funkcijos">Funkcijos</a>' : ''}<a href="#maketai">Maketai</a><a href="#etapai">Svarbiausi etapai</a></nav>
      <div class="bar" aria-hidden="true">${groups.map(([s, w]) => `<span class="${css(s)}" style="flex:${w.length}"></span>`).join('')}</div>
      <div class="works">${groups.map(([s, w]) => `<div><h3>${dot(s)}<span>${STATUS[s]}</span><span>${w.length}</span></h3><ul>${w.map(x => `<li>${esc(x.name)}${x.note ? `<div class="mut">${esc(x.note)}</div>` : ''}</li>`).join('')}</ul></div>`).join('')}</div></section>
    ${section('reikia', 'Reikia Jūsų', '', `<ol>${(d.wait || []).map(w => `<li><div class="grow"><b>${esc(w.name)}</b><div class="mut">${esc(w.why)}</div></div>${link(w.url, w.go)}</li>`).join('')}</ol>`, 'need')}
    ${d.plan ? section('planas', 'Planas', d.plan.note, gantt(d.plan)) : ''}
    ${section('moduliai', 'Kiek pažengęs kiekvienas modulis', '', `<div class="scroll" tabindex="0" role="region" aria-label="Modulių lentelė"><table><thead><tr><th>Modulis</th><th>Poreikiai</th><th>Maketas</th><th>DEMO</th><th>Tikroji versija</th></tr></thead><tbody>${(d.modules || []).map(m => `<tr><th scope="row">${esc(m.name)}</th>${m.steps.map(([s, text]) => `<td>${dot(CELL[s])}${esc(text)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`)}
    ${d.map ? section('funkcijos', 'Funkcijos pagal modulį', 'Paspauskite modulį, kad pamatytumėte jo funkcijas žemėlapyje.', functions(d.map)) : ''}
    <section id="maketai"><div class="sec"><h2>Maketai</h2><span class="mut">Paspauskite vaizdą, kad padidintumėte. Pats maketas atsidaro tik prisijungus prie Jūsų „Claude“ paskyros.</span></div>
      <div class="pro">${(d.protos || []).map(p => `<article class="card"><button class="pic" data-img="${esc(p.img)}" data-name="${esc(p.name)}" data-url="${esc(p.url)}" aria-label="Padidinti: ${esc(p.name)}" disabled>Kraunamas vaizdas…</button><div><h3>${esc(p.name)}</h3><p class="mut">${esc(p.about)}</p><span class="st">${dot(p.status)}${esc(p.state)}</span>${link(p.url, 'Atidaryti maketą')}</div></article>`).join('')}</div></section>
    <div class="two">
      ${section('etapai', 'Svarbiausi etapai', '', `<ul>${(d.miles || []).map(m => `<li>${dot(m.done ? 'done' : 'plan')}<time>${m.date ? esc(dd(m.date)) : 'Be datos'}</time><span>${esc(m.name)}${m.done ? '' : ' <span class="mut">(siūloma)</span>'}</span></li>`).join('')}</ul>`)}
      <div style="display:grid;gap:20px">
        ${section('salygos', 'Prieš tikrus duomenis', '', `<ul>${(d.gates || []).map(g => `<li>${dot('later')}<span>${esc(g)}</span></li>`).join('')}</ul>`)}
        ${section('dokumentai', 'Dokumentai ir schemos', '', `<ul>${(d.docs || []).map(x => `<li>${link(x.url, x.name)}</li>`).join('')}</ul>`)}
      </div></div>
  </main>`;
  if (location.hash.length > 1) document.getElementById(location.hash.slice(1))?.scrollIntoView();
}
function pictures(rows) {
  const src = Object.fromEntries(rows.map(r => [r.key.slice(4), r.data]));
  for (const b of document.querySelectorAll('.pic')) {
    const s = src[b.dataset.img]; if (!s || !s.startsWith('data:image/')) { b.textContent = 'Vaizdo nėra'; continue; }
    const img = new Image(); img.alt = ''; img.src = s; b.replaceChildren(img); b.disabled = false;
    b.onclick = () => {
      dlg.className = 'wide'; dlg.innerHTML = `<div class="in"><h2>${esc(b.dataset.name)}</h2><img alt="${esc(b.dataset.name)}" src="${esc(s)}"><div class="ft"><button class="b" id="shut">Uždaryti</button>${link(b.dataset.url, 'Atidaryti maketą', 'act')}</div></div>`;
      dlg.showModal(); $('shut').onclick = () => dlg.close();
    };
  }
}
start();
})();
