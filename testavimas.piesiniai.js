/* Testavimo paveikslėliai: piešti portretai, dokumentų pavyzdžiai ir nuotraukos. Viskas piešiama naršyklėje.
   Dokumentai tyčia nepanašūs į tikrus: išgalvota šalis ir įstaigos, jokių herbų, per visą plotą „PAVYZDYS / SPECIMEN“. Šios žymos nenuimti. */
window.PIESINIAI = (() => {
const { rnd, pick, int, day } = ASMENYS, FONT = '"Sofia Sans",sans-serif', INK = '#17201c', GREEN = '#0b5d4b';
const ready = () => Promise.all([400, 700, 800].map(w => document.fonts.load(`${w} 40px "Sofia Sans"`, 'AĄČĘĖĮŠŲŪŽ')));
const make = (w, h, bg = '#fff') => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d'); g.fillStyle = bg; g.fillRect(0, 0, w, h); g.textBaseline = 'alphabetic'; return [c, g]; };
const oval = (g, x, y, rx, ry, color, a = 0, b = Math.PI * 2) => { g.fillStyle = color; g.beginPath(); g.ellipse(x, y, rx, ry, 0, a, b); g.fill(); };
const block = (g, x, y, w, h, color, r = 0) => { g.fillStyle = color; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); };
const line = (g, pts, color, w) => { g.strokeStyle = color; g.lineWidth = w; g.lineCap = g.lineJoin = 'round'; g.beginPath(); pts.forEach((p, i) => i ? g.lineTo(...p) : g.moveTo(...p)); g.stroke(); };
/* tekstas mažinamas, kol telpa; grąžina užimtą plotį */
const text = (g, s, x, y, size, { bold = 400, color = INK, max = 1e4, align = 'left' } = {}) => { s = String(s); do g.font = `${bold} ${size}px ${FONT}`; while (g.measureText(s).width > max && (size -= 1) > 10); g.fillStyle = color; g.textAlign = align; g.fillText(s, x, y); return g.measureText(s).width; };
function wrap(g, s, x, y, max, size, gap = 1.45, end = 1e5) {
  g.font = `400 ${size}px ${FONT}`; g.fillStyle = INK; g.textAlign = 'left';
  for (const part of String(s).split('\n')) { let now = ''; const out = [];
    for (let w of part.split(/\s+/)) { while (g.measureText(w).width > max) { let k = w.length; while (g.measureText(w.slice(0, k)).width > max) k--; if (now) out.push(now); now = ''; out.push(w.slice(0, k)); w = w.slice(k); } const next = now ? now + ' ' + w : w; if (now && g.measureText(next).width > max) { out.push(now); now = w; } else now = next; }
    for (const l of [...out, now]) { if (y > end) return y; g.fillText(l, x, y); y += size * gap; } }
  return y;
}

/* ---------- portretas: 100 × 125 vienetų ---------- */
function portrait(g, p, x, y, w) {
  const n = p.n, skin = pick(n, 'skin', ['#f3cfb3', '#eabf9f', '#f6d8c2', '#dba984']), shade = 'rgba(120,60,30,.16)', hair = pick(n, 'hair', ['#3a2a20', '#6b4a2f', '#a9794a', '#d6b176', '#20201f', '#8a8a88', '#8c4a2b']), top = pick(n, 'top', ['#0b5d4b', '#2f4a68', '#6d4b5e', '#4b5a3c', '#33383c']), style = int(n, 'style', 0, 2);
  g.save(); g.translate(x, y); g.scale(w / 100, w / 100); g.beginPath(); g.rect(0, 0, 100, 125); g.clip();
  block(g, 0, 0, 100, 125, pick(n, 'back', ['#dfe6e2', '#dde4ec', '#ebe5da', '#e6e1ea']));
  if (!p.man && style) block(g, 26, 38, 48, style === 1 ? 52 : 66, hair, 16);
  oval(g, 50, 132, 41, 38, top); block(g, 41, 76, 18, 24, skin, 6); oval(g, 50, 97, 10, 8, skin); g.fillStyle = shade; g.beginPath(); g.ellipse(50, 80, 9, 7, 0, 0, Math.PI); g.fill();
  line(g, [[39, 95], [50, 107], [61, 95]], 'rgba(255,255,255,.55)', 1.6);
  oval(g, 28.5, 57, 4, 6, skin); oval(g, 71.5, 57, 4, 6, skin); oval(g, 50, 54, 21, 27, skin);
  if (p.man && rnd(n, 'beard') < .45) { g.save(); g.beginPath(); g.ellipse(50, 54, 21, 27, 0, 0, Math.PI * 2); g.clip(); g.fillStyle = hair; g.globalAlpha = .85; g.beginPath(); g.moveTo(28, 58); g.quadraticCurveTo(36, 66, 50, 64); g.quadraticCurveTo(64, 66, 72, 58); g.lineTo(72, 84); g.lineTo(28, 84); g.fill(); g.restore(); oval(g, 50, 70, 7, 4, skin); }
  /* plaukai */
  g.fillStyle = hair; g.beginPath(); g.moveTo(28, 52); g.quadraticCurveTo(24, 22, 50, 22); g.quadraticCurveTo(77, 22, 72, 52);
  if (p.man) { g.quadraticCurveTo(69, 42, 64, 38); g.quadraticCurveTo(50, style ? 32 : 42, 36, 38); g.quadraticCurveTo(31, 42, 28, 52); } else { g.quadraticCurveTo(68, 44, 58, 34); g.quadraticCurveTo(44, 44, 31, 45); g.quadraticCurveTo(29, 47, 28, 52); }
  g.fill(); if (!p.man && !style) oval(g, 50, 19, 10, 9, hair);
  for (const e of [41, 59]) { line(g, [[e - 4, 47.5], [e, 46.2], [e + 4, 47.5]], hair, 1.5); oval(g, e, 54, 3.6, 2.4, '#fff'); oval(g, e, 54, 1.9, 1.9, pick(n, 'eyes', ['#4a6b7c', '#5b4632', '#55703f'])); oval(g, e, 54, .9, .9, '#111'); }
  if (p.glasses) { g.strokeStyle = '#2a2f2d'; g.lineWidth = 1.2; for (const e of [41, 59]) { g.beginPath(); g.roundRect(e - 7, 49.5, 14, 10, 4); g.stroke(); } line(g, [[48, 53], [52, 53]], '#2a2f2d', 1.2); }
  line(g, [[50, 55], [48, 63], [51, 64]], 'rgba(120,60,30,.4)', 1.1);
  g.strokeStyle = '#a3524a'; g.lineWidth = 1.5; g.beginPath(); g.arc(50, 66, 6.5, .45, Math.PI - .45); g.stroke();
  g.restore();
}
const photo = (p, w = 1200) => { const [c, g] = make(w, Math.round(w * 1.25)); portrait(g, p, 0, 0, w); return c; };

/* ---------- dokumentai ---------- */
function stamp(c, g) {
  const { width: w, height: h } = c, s = Math.round(w / 17);
  g.save(); g.translate(w / 2, h / 2); g.rotate(-.5); g.font = `800 ${s}px ${FONT}`; g.textAlign = 'center'; g.fillStyle = 'rgba(190,60,0,.17)';
  for (let y = -w; y <= w; y += s * 2.7) g.fillText('PAVYZDYS · SPECIMEN · PAVYZDYS · SPECIMEN', (y / s % 2) * 40, y);
  g.restore(); const b = Math.round(w / 21); block(g, 0, h - b, w, b, '#a83a00');
  text(g, 'PAVYZDYS / SPECIMEN. Netikras dokumentas, skirtas tik LEMTis testavimui', w / 2, h - b * .3, b * .5, { bold: 700, color: '#fff', align: 'center', max: w - 40 });
}
function qr(g, s, x, y, size) {
  const q = qrcode(0, 'M'); q.addData(s, 'Byte'); q.make(); const k = q.getModuleCount(), at = i => Math.round(i * size / k);
  g.fillStyle = '#000'; for (let r = 0; r < k; r++) for (let c = 0; c < k; c++) if (q.isDark(r, c)) g.fillRect(x + at(c), y + at(r), at(c + 1) - at(c), at(r + 1) - at(r));
}
/* kortelė su nuotrauka: pasas ir vairuotojo pažymėjimas */
function card(p, title, sub, color, rows) {
  const [c, g] = make(1600, 1120, '#f4f3ec'); block(g, 0, 0, 1600, 150, color);
  text(g, title, 60, 76, 58, { bold: 800, color: '#fff', max: 1000 }); text(g, sub, 60, 122, 32, { color: '#fff', max: 1000 }); text(g, 'Pramanytoji šalis', 1540, 95, 36, { bold: 700, color: '#fff', align: 'right' });
  portrait(g, p, 60, 210, 460);
  let y = 240; for (const [k, v] of rows) { text(g, k, 590, y, 28, { color: '#56625c' }); text(g, v, 590, y + 50, 46, { bold: 700, max: 940 }); y += 112; }
  stamp(c, g); return c;
}
/* pažyma: antraštė, pastraipos, laukai */
function sheet(title, issuer, rows, body, more) {
  const [c, g] = make(1240, 1754); block(g, 0, 0, 1240, 14, GREEN);
  text(g, issuer, 110, 130, 34, { bold: 700, max: 1020 }); text(g, 'Pramanyta įstaiga, tokios nėra', 110, 172, 26, { color: '#56625c' });
  g.font = `800 58px ${FONT}`; let y = 320; const words = title.split(' '); let now = '';
  for (const w of [...words, null]) { const next = w === null ? null : now ? now + ' ' + w : w; if (next === null || g.measureText(next).width > 1020) { text(g, now, 110, y, 58, { bold: 800, max: 1020 }); y += 68; now = w || ''; } else now = next; }
  y += 30; for (const [k, v] of rows) { text(g, k, 110, y, 30, { color: '#56625c', max: 350 }); text(g, v, 480, y, 34, { bold: 700, max: 650 }); line(g, [[110, y + 22], [1130, y + 22]], '#dde1da', 2); y += 68; }
  if (body) y = wrap(g, body, 110, y + 30, 1020, 34, 1.45, 1560);
  more?.(g, y); if (rows.length) { line(g, [[110, 1580], [470, 1580]], INK, 2); text(g, 'Pramanytas parašas', 110, 1620, 26, { color: '#56625c' }); }
  stamp(c, g); return c;
}
const who = p => [['Vardas ir pavardė', p.name], ['Gimimo data', p.born]];
/* dated: dokumentas turi galiojimo datą. draw(žmogus, galioja iki, laisvas tekstas) */
const DOCS = {
  pasas: { name: 'Pasas', dated: true, draw: (p, u) => card(p, 'PAVYZDINIS PASAS', 'Specimen passport', '#5b3a55', [['Pavardė / Surname', p.last], ['Vardas / Given name', p.first], ['Numeris / No.', p.passport], ['Gimimo data / Date of birth', p.born], ['Asmens kodas / Personal code (netikras)', p.code], ['Galioja iki / Valid until', u]]) },
  vairuotojo: { name: 'Vairuotojo pažymėjimas', dated: true, draw: (p, u) => card(p, 'PAVYZDINIS VAIRUOTOJO PAŽYMĖJIMAS', 'Specimen driving licence', '#2f4a68', [['Pavardė ir vardas', `${p.last} ${p.first}`], ['Gimimo data', p.born], ['Numeris', p.driving], ['Kategorijos', p.cats], ['Galioja iki', u]]) },
  licencija: { name: 'Medicinos licencija', draw: p => sheet('Licencijos pavyzdys', 'Pramanyta licencijų tarnyba', [...who(p), ['Kvalifikacija', p.medic ? p.roleName : 'Ne medikas (licencijos nereikia)'], ['Licencijos numeris', p.licence || 'DEMO-0000'], ['Išduota', p.licDate]], 'Šis lapas skirtas patikrinti, kaip LEMTis priima ir rodo įkeltą medicinos licenciją.') },
  sveikata: { name: 'Sveikatos pažyma', dated: true, health: true, draw: (p, u) => sheet('Sveikatos pažymos pavyzdys', 'Pramanyta poliklinika', [...who(p), ['Kraujo grupė', p.blood], ['Alergijos', p.allergy], ['Išvada', 'Tinkamas darbui'], ['Galioja iki', u]], 'Pramanyti duomenys. Joks žmogus nebuvo tikrintas.') },
  skiepai: { name: 'Skiepų pažyma', health: true, draw: p => sheet('Skiepų pažymos pavyzdys', 'Pramanyta poliklinika', [...who(p), ...[['Stabligė ir difterija', 900], ['Hepatitas A', 700], ['Hepatitas B', 650], ['Vidurių šiltinė', 300], ['Gripas', 60]].map(([s, d]) => [s, day(-d - int(p.n, s, 0, 50))])], '') },
  vaikai: { name: 'QR kodas darbui su vaikais', dated: true, draw: (p, u) => sheet('Leidimo dirbti su vaikais pavyzdys', 'Pramanytas registras', [...who(p), ['Galioja iki', u]], '', (g, y) => { qr(g, `LEMTis PAVYZDYS. Netikras kodas darbui su vaikais. ${p.name}, galioja iki ${u}`, 370, y + 40, 500); text(g, 'Kode tik pavyzdinis tekstas, jokio registro jis neatidaro', 620, y + 600, 28, { color: '#56625c', align: 'center' }); }) },
  cv: { name: 'CV', draw: p => sheet(`${p.name}, CV pavyzdys`, p.work, [['Pareigos', p.roleName], ['Telefonas', p.phone], ['El. paštas', p.email], ['Kalbos', `Anglų ${p.english[0]}, ${p.langs}`]], `Patirtis\n2021–dabar: ${p.roleName}, ${p.work}\n2016–2021: ${p.medic ? 'Pramanytas priėmimo skyrius' : 'Pramanytas sandėlis'}, ${p.city}\n\nMokymai\n2025: Pramanytos lauko pratybos, 3 dienos\n2024: Pramanytas pirmosios pagalbos kursas\n\nPomėgiai\nŽygiai, orientavimosi sportas`) },
  anglu: { name: 'Anglų kalbos pažyma', draw: p => sheet('Anglų kalbos lygio pažymos pavyzdys', 'Pramanyta kalbų mokykla', [...who(p), ['Kalbėjimas', p.english[0]], ['Skaitymas', p.english[1]], ['Rašymas', p.english[2]], ['Išduota', day(-int(p.n, 'eng', 60, 900))]], '') },
  neteistumas: { name: 'Neteistumo pažyma', draw: p => sheet('Neteistumo pažymos pavyzdys', 'Pramanytas registras', [...who(p), ['Išduota', day(-int(p.n, 'crim', 5, 60))]], 'Pramanytame registre įrašų apie šį pramanytą žmogų nėra.') },
  patirtis: { name: 'Darbo patirties pažyma', draw: p => sheet('Darbo patirties pažymos pavyzdys', p.work, [...who(p), ['Pareigos', p.roleName], ['Dirba nuo', `${int(p.n, 'since', 2015, 2022)}-09-01`], ['Išduota', day(-int(p.n, 'exp', 5, 60))]], 'Pažymą pasirašo pramanytas darbdavys.') },
  laisvas: { name: 'Laisvas dokumentas', free: true, draw: (p, u, f) => sheet(f.title || ' ', 'Pavyzdinis lapas', [], f.text) },
};

/* ---------- nuotraukos: 1600 × 1200 vienetų, kraštai nupjaunami ---------- */
const crate = (g, x, y, w, h, color, s) => { block(g, x, y, w, h, color, 8); block(g, x, y, w, h * .2, 'rgba(0,0,0,.18)', 8); block(g, x + w * .4, y + h * .13, w * .2, h * .13, '#d9d4c4', 4); block(g, x + w * .12, y + h * .4, w * .5, h * .34, '#fff', 4); text(g, s, x + w * .37, y + h * .64, h * .2, { bold: 800, align: 'center' }); };
const SCENES = {
  stovykla: g => { block(g, -800, 0, 3200, 760, '#bcd6e2'); oval(g, 1250, 230, 80, 80, '#fff3c9'); g.fillStyle = '#8fa58f'; g.beginPath(); g.moveTo(-800, 760); g.lineTo(100, 480); g.lineTo(600, 700); g.lineTo(1100, 430); g.lineTo(2400, 760); g.fill(); block(g, -800, 740, 3200, 1500, '#c2ad84');
    for (const [x, y, s] of [[180, 830, .8], [1130, 850, .85], [560, 960, 1.15]]) { g.fillStyle = '#e9e4d3'; g.beginPath(); g.moveTo(x, y); g.lineTo(x + 40 * s, y - 210 * s); g.lineTo(x + 210 * s, y - 330 * s); g.lineTo(x + 380 * s, y - 210 * s); g.lineTo(x + 420 * s, y); g.fill(); g.fillStyle = '#cfc7ae'; g.beginPath(); g.moveTo(x + 40 * s, y - 210 * s); g.lineTo(x + 210 * s, y - 330 * s); g.lineTo(x + 380 * s, y - 210 * s); g.fill(); g.fillStyle = '#54665d'; g.beginPath(); g.moveTo(x + 150 * s, y); g.lineTo(x + 210 * s, y - 180 * s); g.lineTo(x + 270 * s, y); g.fill(); } },
  dezes: g => { block(g, -800, 0, 3200, 860, '#d4d8d6'); for (let x = -760; x < 2400; x += 320) block(g, x, 60, 18, 800, '#a9b1ad'); block(g, -800, 860, 3200, 1500, '#8f9793'); block(g, 230, 990, 1140, 50, '#a27a4b', 6); ['M-90', 'M-91', 'L-90'].forEach((s, i) => crate(g, 250 + i * 370, 700, 350, 290, ['#4b6a5c', '#4b6a5c', '#6a5a42'][i], s)); ['M-92', 'L-91'].forEach((s, i) => crate(g, 430 + i * 370, 405, 350, 290, ['#6a5a42', '#4b6a5c'][i], s)); },
  pazeista: g => { block(g, -800, 0, 3200, 700, '#d4d8d6'); block(g, -800, 700, 3200, 1600, '#8f9793'); crate(g, 380, 330, 840, 620, '#4b6a5c', 'M-99'); g.fillStyle = '#1d2521'; g.beginPath(); [[1010, 560], [1080, 610], [1060, 670], [1150, 700], [1220, 690], [1220, 950], [1090, 950], [1110, 860], [1000, 800], [1040, 720], [980, 650]].forEach((p, i) => i ? g.lineTo(...p) : g.moveTo(...p)); g.fill(); line(g, [[980, 650], [900, 610], [860, 640], [790, 560]], '#1d2521', 8); for (const [x, y] of [[1240, 960], [1300, 990], [1180, 985]]) block(g, x, y, 60, 26, '#4b6a5c', 3); },
  automobilis: g => { block(g, -800, 0, 3200, 720, '#c7dbe3'); block(g, -800, 640, 3200, 140, '#8ea37f'); block(g, -800, 760, 3200, 1500, '#6c726f'); for (let x = -760; x < 2400; x += 300) block(g, x, 1010, 170, 18, '#f0eee4'); block(g, 260, 470, 720, 400, '#eef0ec', 16); block(g, 990, 580, 300, 290, '#0b5d4b', 24); block(g, 1100, 620, 160, 110, '#bcd6e2', 10); block(g, 250, 850, 1050, 34, '#2a2f2d', 8); for (const x of [450, 640, 1140]) { oval(g, x, 890, 72, 72, '#20201f'); oval(g, x, 890, 32, 32, '#b8beba'); } text(g, 'DEMO', 620, 710, 110, { bold: 800, color: GREEN, align: 'center' }); },
};
const SHAPES = { gulscia: [1600, 1200], stacia: [1200, 1600], telefono: [4000, 3000] };
function scene(id, shape, note) {
  const [w, h] = SHAPES[shape], [c, g] = make(w, h, '#8f9793'), s = Math.max(w / 1600, h / 1600), z = w / 1600;
  g.save(); g.translate((w - 1600 * (w > h ? z : s)) / 2, w > h ? 0 : (h - 1200 * s) / 2 + 100 * s); g.scale(w > h ? z : s, w > h ? z : s); if (w < h) { g.fillStyle = { stovykla: '#bcd6e2', automobilis: '#c7dbe3' }[id] || '#d4d8d6'; g.fillRect(-800, -1000, 3200, 1001); } SCENES[id](g); g.restore();
  const b = Math.round(w / 14); g.fillStyle = 'rgba(20,33,28,.86)'; g.fillRect(0, h - b, w, b);
  const tag = text(g, 'PAVYZDYS', w - b * .4, h - b * .34, b * .42, { bold: 800, color: '#ffb08a', align: 'right' }); text(g, note, b * .4, h - b * .34, b * .46, { bold: 700, color: '#fff', max: w - tag - b * 1.4 });
  return c;
}

/* ---------- failai ---------- */
/* toDataURL, ne toBlob: šis laukia, kol naršyklė bus laisva, todėl ZIP ruošiamas kelis kartus ilgiau */
const blob = async (c, type = 'jpg') => { const mime = type === 'png' ? 'image/png' : 'image/jpeg', url = c.toDataURL(mime, .88); if (!url.startsWith('data:' + mime)) throw new Error('blob'); return new Blob([Uint8Array.from(atob(url.slice(url.indexOf(',') + 1)), x => x.charCodeAt(0))], { type: mime }); };
const bytes = async b => new Uint8Array(await b.arrayBuffer());
/* vieno puslapio PDF su JPG viduje, A4 pagal paveikslėlio kryptį */
async function pdf(c) {
  const jpg = await bytes(await blob(c)), wide = c.width > c.height, [W, H] = wide ? [842, 595] : [595, 842], k = Math.min(W / c.width, H / c.height), w = c.width * k, h = c.height * k, enc = new TextEncoder(), parts = [], at = []; let size = 0;
  const put = x => { x = typeof x === 'string' ? enc.encode(x) : x; parts.push(x); size += x.length; }, draw = `q ${w.toFixed(2)} 0 0 ${h.toFixed(2)} ${((W - w) / 2).toFixed(2)} ${((H - h) / 2).toFixed(2)} cm /I Do Q`;
  const obj = (dict, data) => { at.push(size); put(`${at.length} 0 obj\n${dict}\n`); if (data) { put('stream\n'); put(data); put('\nendstream\n'); } put('endobj\n'); };
  put('%PDF-1.4\n'); obj('<</Type /Catalog /Pages 2 0 R>>'); obj('<</Type /Pages /Count 1 /Kids [3 0 R]>>'); obj(`<</Type /Page /Parent 2 0 R /MediaBox [0 0 ${W} ${H}] /Resources <</XObject <</I 4 0 R>>>> /Contents 5 0 R>>`);
  obj(`<</Type /XObject /Subtype /Image /Width ${c.width} /Height ${c.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${jpg.length}>>`, jpg); obj(`<</Length ${draw.length}>>`, draw);
  const xref = size; put(`xref\n0 6\n0000000000 65535 f \n${at.map(x => String(x).padStart(10, '0') + ' 00000 n \n').join('')}trailer\n<</Size 6 /Root 1 0 R>>\nstartxref\n${xref}\n%%EOF\n`);
  return new Blob(parts, { type: 'application/pdf' });
}
const file = (c, type) => type === 'pdf' ? pdf(c) : blob(c, type);
return { ready, make, text, wrap, qr, portrait, photo, DOCS, SCENES, SHAPES, scene, file, blob, bytes };
})();
