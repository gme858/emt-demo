/* Nario pažymėjimas pagal LEMT prekės ženklo gaires (6.6 „Komandos pažymėjimas“): priekinė ir nugarinė pusės.
   Naudoja Personalas (nario kortelė, spausdinimas) ir paties nario langas. Dydis – įprasta plastikinė kortelė, 54 × 85,6 mm; paskutinis parametras wide – gulsčia, 85,6 × 54 mm. */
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
/* dviguba pavardė per brūkšnį perkeliama tik tada, kai kitaip vardas būtų gerokai smulkesnis */
function fitName(name, size, max, rows) {
  const a = fit(name, size, 600, max, rows, 24), b = fit(name.replace(/-/g, '- '), size, 600, max, 3, 24);
  return b.size > a.size + 4 ? { size: b.size, l: b.l.map(x => x.replace(/- /g, '-')) } : a;
}
const text = (x, y, size, weight, color, value, more = '') => `<text x="${x}" y="${y}" font-size="${size}" font-weight="${weight}" fill="${color}" ${more}>${esc(value)}</text>`;
/* juosta 30° kampu, kaip logotipe; plotis – trečdalis trumposios kraštinės (gairių 5.2) */
const band = (x, y, angle, long, color, wide = 180) => `<rect width="${long}" height="${wide}" fill="${color}" transform="translate(${x} ${y}) rotate(${angle})"/>`;
const svg = (label, body, wide) => `<svg class="badge${wide ? ' wide' : ''}" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${wide ? H : W} ${wide ? W : H}" role="img" aria-label="${esc(label)}" font-family="Figtree, sans-serif"><rect width="${wide ? H : W}" height="${wide ? W : H}" fill="#fff"/>${body}</svg>`;
const logo = (b, x, y, w, h, at = 'xMin') => `<image href="lib/${esc(b.logo)}-en.svg" x="${x}" y="${y}" width="${w}" height="${h}" preserveAspectRatio="${at}YMid meet"/>`;
const portrait = (b, x, y, r) => {
  const clip = 'bphoto' + ++no;
  return `<circle cx="${x}" cy="${y}" r="${r}" fill="#e4e8e1"/>${b.photo ? `<clipPath id="${clip}"><circle cx="${x}" cy="${y}" r="${r}"/></clipPath><image href="data:image/jpeg;base64,${b.photo}" x="${x - r}" y="${y - r}" width="${2 * r}" height="${2 * r}" preserveAspectRatio="xMidYMid slice" clip-path="url(#${clip})"/>`
    : `<path fill="#87938c" transform="translate(${x} ${y}) scale(${r / 194})" d="M0-114a66 66 0 1 1 0 132 66 66 0 0 1 0-132zm0 156c70 0 118 34 132 90a193 193 0 0 1-264 0c14-56 62-90 132-90z"/>`}`;
};
/* pastraipa: grąžina vaizdą ir y, kur ji baigiasi */
const para = (x, y, value, size, weight, color, max, more = '') => { const l = String(value).split('\n').flatMap(v => lines(v, size, weight, max)); return [l.map((v, i) => text(x, y + i * size * 1.35, size, weight, color, v, more)).join(''), y + l.length * size * 1.35]; };

/* Vertikali kortelė atkartoja gairių pavyzdį. Gulsčios gairėse nėra: juostos sukryžiuotos kaip logotipe (geltona stačia, žalia kyla 30° kampu).
   b: name, role, photo (base64 JPG), logo, text, code, issued, until, contact, emergency */
let no = 0; /* tas pats vaizdas lange ir spaudai: apkarpymo vardas turi nesikartoti */
const WIDE_BANDS = `<rect x="122" width="180" height="540" fill="${YELLOW}"/>${band(-90, 402, -30, 470, GREEN)}`;
function front(b, wide) {
  const label = `${b.name}, ${role(b.role)}`;
  if (wide) {
    const n = fitName(b.name, 46, 372, 3), r = fit(role(b.role), 29, 400, 372, 2, 20), step = n.size * 1.12, top = 268 - (n.l.length - 1) * step / 2, y = top + (n.l.length - 1) * step + 46;
    return svg(label, `${WIDE_BANDS}${portrait(b, 212, 270, 178)}${n.l.map((l, i) => text(446, top + i * step, n.size, 600, GREEN, l)).join('')}${r.l.map((l, i) => text(446, y + i * r.size * 1.2, r.size, 400, INK, l)).join('')}${logo(b, 446, 424, 200, 78)}`, true);
  }
  const n = fitName(b.name, 42, 460, 2), top = [580, 556, 548][n.l.length - 1], y = top + (n.l.length - 1) * n.size * 1.12, r = fit(role(b.role), 28, 400, 460, 1, 20);
  return svg(label, `${band(-90, 200, -30, 860, YELLOW)}${band(316, 55, 30, 480, GREEN)}${portrait(b, 270, 302, 194)}
    ${n.l.map((l, i) => text(270, top + i * n.size * 1.12, n.size, 600, GREEN, l, MID)).join('')}${text(270, y + 44, r.size, 400, INK, r.l.join(' '), MID)}${logo(b, 42, 732, 200, 82)}`);
}
function back(b, wide) {
  const label = `Pažymėjimo nugarinė pusė. Numeris ${b.code || 'dar nesuteiktas'}`, right = wide ? 814 : 498, left = wide ? 452 : 42;
  const row = (y, name, v) => `${text(left, y, 21, 400, MUT, name)}${text(right, y + 2, 27, 600, INK, v, 'text-anchor="end"')}<path d="M${left} ${y + 22}H${right}" stroke="#dde1da" stroke-width="1.5"/>`;
  const rows = (y, step) => row(y, 'Member No.', b.code || '–') + row(y + step, 'Issued', b.issued || '–') + row(y + 2 * step, 'Valid until', b.until || '–');
  /* pagalbos numeris ir grąžinimo adresas centruoti, dydžiai kaip rolės kortelėje; mažinami tik tada, kai ilgas tekstas netelpa iki juostų */
  const help = (x, y, max, limit) => {
    for (let k = 1; ; k -= .04) {
      let out = '', at = y;
      for (const [name, value, size, weight, color] of [['In an emergency, call:', b.emergency, 40, 700, RED], ['If found, please return to:', b.contact, 24, 400, INK]]) {
        if (!value) continue;
        const l = value.split('\n').flatMap(v => lines(v, size * k, weight, max));
        out += text(x, at, 24 * k, 600, INK, name, MID) + l.map((v, i) => text(x, at + (12 + (i + 1) * size * 1.25) * k, size * k, weight, color, v, MID)).join('');
        at += (12 + l.length * size * 1.25 + 50) * k;
      }
      if (at - 50 * k <= limit || k < .6) return out;
    }
  };
  if (wide) return svg(label, `${band(560, 596, -30, 420, GREEN, 108)}${band(742, 400, 30, 300, RED, 108)}${logo(b, 42, 36, 232, 90)}${para(42, 164, b.text, 22, 600, INK, 370)[0]}${rows(64, 60)}${help(428, 288, 520, 500)}`, true);
  const [p1, y1] = para(270, 174, b.text, 23, 600, INK, 456, MID);
  return svg(label, `${band(-60, 948, -30, 500, GREEN, 108)}${band(296, 694, 30, 420, RED, 108)}${logo(b, 145, 40, 250, 97, 'xMid')}${p1}${rows(y1 + 20, 56)}${help(270, y1 + 208, 456, 680)}`);
}
/* misijos rolės kortelė: be nuotraukos, vardo ir numerio, todėl tinka bet kuriam tą rolę einančiam nariui.
   b: logo, contact, emergency */
function roleFront(r, b, wide) {
  const n = fit(role(r), 78, 700, wide ? 400 : 456, 3, 40), step = n.size * 1.08, x = wide ? 636 : 270, top = (wide ? 236 : 505) - (n.l.length - 1) * step / 2 + n.size * .35, name = n.l.map((l, i) => text(x, top + i * step, n.size, 700, GREEN, l, MID)).join('');
  return wide ? svg(role(r), `${WIDE_BANDS}${name}${logo(b, 511, 412, 250, 90, 'xMid')}`, true)
    : svg(role(r), `${band(-90, 200, -30, 860, YELLOW)}${band(316, 55, 30, 480, GREEN)}${name}${logo(b, 42, 706, 290, 108)}`);
}
function roleBack(b, wide) {
  const x = wide ? 428 : 270, max = wide ? 560 : 456;
  const part = (y, name, value, size, weight, color) => { const l = value.split('\n').flatMap(v => lines(v, size, weight, max)); return [value ? text(x, y, 24, 600, INK, name, MID) + l.map((v, i) => text(x, y + 14 + (i + 1) * size * 1.25, size, weight, color, v, MID)).join('') : '', value ? y + 14 + l.length * size * 1.25 + (wide ? 56 : 62) : y]; };
  const [p1, y1] = part(wide ? 186 : 232, 'In an emergency, call:', b.emergency, 40, 700, RED), [p2] = part(y1, 'If found, please contact:', b.contact, 24, 400, INK);
  return svg('Rolės kortelės nugarinė pusė', `${wide ? band(560, 596, -30, 420, GREEN, 108) + band(742, 400, 30, 300, RED, 108) : band(-60, 948, -30, 500, GREEN, 108) + band(296, 694, 30, 420, RED, 108)}${logo(b, x - 125, wide ? 40 : 52, 250, 97, 'xMid')}${p1}${p2}`, wide);
}
/* šriftas įkeliamas prieš piešiant, kad eilutės būtų išmatuotos teisingai */
const ready = () => Promise.all(['700', '600', '400'].map(w => document.fonts.load(`${w} 20px Figtree`, 'Aėšž'))).catch(() => {});
window.PAZYMEJIMAS = { front, back, roleFront, roleBack, ready };
})();
