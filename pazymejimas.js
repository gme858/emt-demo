/* Nario pažymėjimas pagal LEMT prekės ženklo gaires (6.6 „Komandos pažymėjimas“): priekinė ir nugarinė pusės.
   Naudoja Personalas (nario kortelė, spausdinimas) ir paties nario langas. Dydis – įprasta plastikinė kortelė, 54 × 85,6 mm. */
(() => {
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const W = 540, H = 856, YELLOW = '#f6b903', GREEN = '#007150', RED = '#c61a2b', INK = '#1d1d1b', MUT = '#55605a';
/* Claude vertimas, komandos dar nepatvirtintas */
const EN = { vadovas: 'Team Leader', pavaduotojas: 'Deputy Team Leader', med_vadovas: 'Medical Lead', log_vadovas: 'Logistics Lead', rysiai: 'Communications Officer', saugumas: 'Safety and Security Officer', gydytojas: 'Doctor', slaugytojas: 'Nurse', paramedikas: 'Paramedic', logistas: 'Logistician', wash: 'Logistician (WASH)', med_logistas: 'Medical Logistician' };
const role = (r, lang) => lang === 'en' ? EN[r] || '' : T('mis.roles')[r] || r;

const pen = document.createElement('canvas').getContext('2d');
const width = (text, size, weight) => { pen.font = `${weight} ${size}px Figtree, sans-serif`; return pen.measureText(text).width; };
/* žodžiai skirstomi į eilutes; per ilgas žodis nelaužomas, jam mažinamas šriftas */
function lines(text, size, weight, max) {
  const out = [];
  for (const w of String(text).trim().split(/\s+/)) { const last = out[out.length - 1]; if (out.length && width(`${last} ${w}`, size, weight) <= max) out[out.length - 1] = `${last} ${w}`; else out.push(w); }
  return out;
}
function fit(text, size, weight, max, rows, min) {
  for (;; size--) { const l = lines(text, size, weight, max); if (size <= min || (l.length <= rows && l.every(x => width(x, size, weight) <= max))) return { size, l }; }
}
const text = (x, y, size, weight, color, value, more = '') => `<text x="${x}" y="${y}" font-size="${size}" font-weight="${weight}" fill="${color}" ${more}>${esc(value)}</text>`;
/* juosta 30° kampu, kaip logotipe; plotis – trečdalis trumposios kraštinės (gairių 5.2) */
const band = (x, y, angle, long, color, wide = 180) => `<rect width="${long}" height="${wide}" fill="${color}" transform="translate(${x} ${y}) rotate(${angle})"/>`;
const svg = (label, body) => `<svg class="badge" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(label)}" font-family="Figtree, sans-serif"><rect width="${W}" height="${H}" fill="#fff"/>${body}</svg>`;

/* b: name, role, photo (base64 JPG), logo, text_lt, text_en, code, no, issued, until, contact */
let no = 0; /* tas pats vaizdas lange ir spaudai: apkarpymo vardas turi nesikartoti */
function front(b) {
  const clip = 'bphoto' + ++no;
  const n = fit(b.name, 42, 600, 460, 2, 24), mid = 'text-anchor="middle"', top = n.l.length > 1 ? 552 : 574, y = top + (n.l.length - 1) * n.size * 1.12, lt = fit(role(b.role, 'lt'), 28, 400, 460, 1, 20), en = role(b.role, 'en');
  return svg(`${b.name}, ${role(b.role, 'lt')}`, `${band(-90, 200, -30, 860, YELLOW)}${band(316, 55, 30, 480, GREEN)}
    <circle cx="270" cy="302" r="194" fill="#e4e8e1"/>${b.photo ? `<clipPath id="${clip}"><circle cx="270" cy="302" r="194"/></clipPath><image href="data:image/jpeg;base64,${b.photo}" x="76" y="108" width="388" height="388" preserveAspectRatio="xMidYMid slice" clip-path="url(#${clip})"/>` : `<path fill="#87938c" d="M270 188a66 66 0 1 1 0 132 66 66 0 0 1 0-132zm0 156c70 0 118 34 132 90a193 193 0 0 1-264 0c14-56 62-90 132-90z"/>`}
    ${n.l.map((l, i) => text(270, top + i * n.size * 1.12, n.size, 600, GREEN, l, mid)).join('')}
    ${text(270, y + 42, lt.size, 400, INK, lt.l.join(' '), mid)}${text(270, y + 74, 21, 400, MUT, en, `${mid} lang="en"`)}
    <image href="lib/${esc(b.logo)}-en.svg" x="42" y="732" width="200" height="82" preserveAspectRatio="xMinYMid meet"/>`);
}
function back(b) {
  const row = (y, lt, en, v) => `${text(42, y, 19, 400, MUT, lt)}${text(42, y + 23, 16, 400, MUT, en, 'lang="en"')}${text(498, y + 14, 27, 600, INK, v, 'text-anchor="end"')}<path d="M42 ${y + 42}H498" stroke="#dde1da" stroke-width="1.5"/>`;
  const para = (y, value, size, weight, color, more = '', step = 1.3) => { const l = value.split('\n').flatMap(v => lines(v, size, weight, 456)); return [l.map((x, i) => text(42, y + i * size * step, size, weight, color, x, more)).join(''), y + l.length * size * step]; };
  const [p1, y1] = para(200, b.text_lt, 21, 600, INK), [p2, y2] = para(y1 + 4, b.text_en, 17, 400, MUT, 'lang="en"');
  const y3 = y2 + 34, [p3, y4] = b.contact ? para(y3 + 212, `Radus prašome grąžinti:\n${b.contact}`, 18, 400, INK) : ['', 0], p4 = b.contact ? para(y4 + 2, 'If found, please return to the address above.', 15, 400, MUT, 'lang="en"')[0] : '';
  return svg(`Pažymėjimo nugarinė pusė. Numeris ${b.code || 'dar nesuteiktas'}`, `${band(-60, 948, -30, 500, GREEN, 108)}${band(296, 694, 30, 420, RED, 108)}
    <image href="lib/${esc(b.logo)}-lt.svg" x="42" y="52" width="220" height="100" preserveAspectRatio="xMinYMid meet"/>
    ${p1}${p2}${row(y3, 'Nario numeris', 'Member number', b.code || '–')}${row(y3 + 68, 'Išduotas', 'Issued', b.issued || '–')}${row(y3 + 136, 'Galioja iki', 'Valid until', b.until || '–')}${p3}${p4}`);
}
/* šriftas įkeliamas prieš piešiant, kad eilutės būtų išmatuotos teisingai */
const ready = () => Promise.all(['600', '400'].map(w => document.fonts.load(`${w} 20px Figtree`, 'Aėšž'))).catch(() => {});
window.PAZYMEJIMAS = { front, back, ready };
})();
