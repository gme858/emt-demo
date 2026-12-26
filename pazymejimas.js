/* Nario pažymėjimas pagal LEMT prekės ženklo gaires (6.6 „Komandos pažymėjimas“): priekinė ir nugarinė pusės.
   Naudoja Personalas (nario kortelė, spausdinimas) ir paties nario langas. Dydis – įprasta plastikinė kortelė, 54 × 85,6 mm. */
(() => {
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const W = 540, H = 856, YELLOW = '#f6b903', GREEN = '#007150', RED = '#c61a2b', INK = '#1d1d1b', MUT = '#55605a';
/* visi pažymėjimo užrašai angliški (Giedriaus sprendimas); pareigų vertimai – Claude, dar nepatvirtinti */
const ROLES = { vadovas: 'Team Leader', pavaduotojas: 'Deputy Team Leader', med_vadovas: 'Medical Lead', log_vadovas: 'Logistics Lead', rysiai: 'Communications Officer', saugumas: 'Safety and Security Officer', gydytojas: 'Doctor', slaugytojas: 'Nurse', paramedikas: 'Paramedic', logistas: 'Logistician', wash: 'Logistician (WASH)', med_logistas: 'Medical Logistician' };
const role = r => ROLES[r] || r;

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
const MID = 'text-anchor="middle"';
const text = (x, y, size, weight, color, value, more = '') => `<text x="${x}" y="${y}" font-size="${size}" font-weight="${weight}" fill="${color}" ${more}>${esc(value)}</text>`;
/* juosta 30° kampu, kaip logotipe; plotis – trečdalis trumposios kraštinės (gairių 5.2) */
const band = (x, y, angle, long, color, wide = 180) => `<rect width="${long}" height="${wide}" fill="${color}" transform="translate(${x} ${y}) rotate(${angle})"/>`;
const svg = (label, body) => `<svg class="badge" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(label)}" font-family="Figtree, sans-serif"><rect width="${W}" height="${H}" fill="#fff"/>${body}</svg>`;

/* b: name, role, photo (base64 JPG), logo, text, code, no, issued, until, contact */
let no = 0; /* tas pats vaizdas lange ir spaudai: apkarpymo vardas turi nesikartoti */
function front(b) {
  const clip = 'bphoto' + ++no;
  const n = fit(b.name, 42, 600, 460, 2, 24), top = n.l.length > 1 ? 556 : 580, y = top + (n.l.length - 1) * n.size * 1.12, r = fit(role(b.role), 28, 400, 460, 1, 20);
  return svg(`${b.name}, ${role(b.role)}`, `${band(-90, 200, -30, 860, YELLOW)}${band(316, 55, 30, 480, GREEN)}
    <circle cx="270" cy="302" r="194" fill="#e4e8e1"/>${b.photo ? `<clipPath id="${clip}"><circle cx="270" cy="302" r="194"/></clipPath><image href="data:image/jpeg;base64,${b.photo}" x="76" y="108" width="388" height="388" preserveAspectRatio="xMidYMid slice" clip-path="url(#${clip})"/>` : `<path fill="#87938c" d="M270 188a66 66 0 1 1 0 132 66 66 0 0 1 0-132zm0 156c70 0 118 34 132 90a193 193 0 0 1-264 0c14-56 62-90 132-90z"/>`}
    ${n.l.map((l, i) => text(270, top + i * n.size * 1.12, n.size, 600, GREEN, l, MID)).join('')}
    ${text(270, y + 44, r.size, 400, INK, r.l.join(' '), MID)}
    <image href="lib/${esc(b.logo)}-en.svg" x="42" y="732" width="200" height="82" preserveAspectRatio="xMinYMid meet"/>`);
}
function back(b) {
  const row = (y, name, v) => `${text(42, y, 21, 400, MUT, name)}${text(498, y + 2, 27, 600, INK, v, 'text-anchor="end"')}<path d="M42 ${y + 26}H498" stroke="#dde1da" stroke-width="1.5"/>`;
  const para = (y, value, size, weight, color) => { const l = value.split('\n').flatMap(v => lines(v, size, weight, 456)); return [l.map((x, i) => text(42, y + i * size * 1.35, size, weight, color, x)).join(''), y + l.length * size * 1.35]; };
  const [p1, y1] = para(212, b.text, 23, 600, INK), y2 = y1 + 40;
  return svg(`Pažymėjimo nugarinė pusė. Numeris ${b.code || 'dar nesuteiktas'}`, `${band(-60, 948, -30, 500, GREEN, 108)}${band(296, 694, 30, 420, RED, 108)}
    <image href="lib/${esc(b.logo)}-en.svg" x="42" y="52" width="250" height="97" preserveAspectRatio="xMinYMid meet"/>
    ${p1}${row(y2, 'Member No.', b.code || '–')}${row(y2 + 66, 'Issued', b.issued || '–')}${row(y2 + 132, 'Valid until', b.until || '–')}
    ${b.contact ? text(42, y2 + 212, 20, 600, INK, 'If found, please return to:') + para(y2 + 241, b.contact, 20, 400, INK)[0] : ''}`);
}
/* misijos rolės kortelė: be nuotraukos, vardo ir numerio, todėl tinka bet kuriam tą rolę einančiam nariui.
   b: logo, contact, emergency */
function roleFront(r, b) {
  const n = fit(role(r), 78, 700, 456, 3, 40), step = n.size * 1.08, top = 505 - (n.l.length - 1) * step / 2 + n.size * .35;
  return svg(role(r), `${band(-90, 200, -30, 860, YELLOW)}${band(316, 55, 30, 480, GREEN)}
    ${n.l.map((l, i) => text(270, top + i * step, n.size, 700, GREEN, l, MID)).join('')}
    <image href="lib/${esc(b.logo)}-en.svg" x="42" y="706" width="290" height="108" preserveAspectRatio="xMinYMid meet"/>`);
}
function roleBack(b) {
  const part = (y, name, value, size, weight, color) => { const l = value.split('\n').flatMap(v => lines(v, size, weight, 456)); return [value ? text(270, y, 24, 600, INK, name, MID) + l.map((x, i) => text(270, y + 14 + (i + 1) * size * 1.25, size, weight, color, x, MID)).join('') : '', value ? y + 14 + l.length * size * 1.25 + 62 : y]; };
  const [p1, y1] = part(232, 'In an emergency, call:', b.emergency, 40, 700, RED), [p2] = part(y1, 'If found, please contact:', b.contact, 24, 400, INK);
  return svg('Rolės kortelės nugarinė pusė', `${band(-60, 948, -30, 500, GREEN, 108)}${band(296, 694, 30, 420, RED, 108)}
    <image href="lib/${esc(b.logo)}-en.svg" x="145" y="52" width="250" height="97" preserveAspectRatio="xMidYMid meet"/>${p1}${p2}`);
}
/* šriftas įkeliamas prieš piešiant, kad eilutės būtų išmatuotos teisingai */
const ready = () => Promise.all(['700', '600', '400'].map(w => document.fonts.load(`${w} 20px Figtree`, 'Aėšž'))).catch(() => {});
window.PAZYMEJIMAS = { front, back, roleFront, roleBack, ready };
})();
