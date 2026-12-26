/* Testavimo įrankiai: pramanyti žmonės, dokumentų pavyzdžiai, nuotraukos, QR kodai, pacientai.
   Prie duomenų bazės nesijungia (tai draudžia ir puslapio taisyklės), todėl prisijungti nereikia.
   Adresai: #zmones/<nr>, #dokumentai/<nr>, #nuotraukos, #qr, #pacientai/<nr>. */
(() => {
const $ = id => document.getElementById(id), A = window.ASMENYS, P = window.PIESINIAI, MAX = 9999;
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])), t = (k, v) => esc(TT(k, v));
const random = () => 1 + crypto.getRandomValues(new Uint32Array(1))[0] % MAX;
const own = random(); let role = '';
const doc = { kind: 'pasas', type: 'jpg', state: 'galioja', title: TT('freeTitleV'), text: TT('freeTextV') }, pic = { scene: 'stovykla', size: 'gulscia', note: TT('captionV') }; let codes = TT('qrV');
/* DEMO dėžės iš demo/inventorius.sql; adresas toks pat, kokį lipduke spausdina Inventorius */
const BOXES = [['M-01', 1], ['M-02', 2], ['M-03', 3], ['M-04', 4], ['L-01', 5], ['L-02', 6]].map(([c, i]) => `${new URL(`inventorius.html#d/00000000-0000-4000-8000-00000000000${i}`, location.href).href} | ${c}`);
qrcode.stringToBytes = qrcode.stringToBytesFuncs['UTF-8'];

const route = () => { const [tab, n] = location.hash.slice(1).split('/'); return { tab: TT('tabs')[tab] ? tab : 'zmones', n: /^\d{1,4}$/.test(n) && +n ? +n : null }; };
let last = null;
const number = () => last = route().n || last || own;
const go = (tab, n) => { location.hash = `${tab}/${n}`; };

let timer; const toast = s => { const o = $('toast'); o.textContent = s; o.hidden = false; clearTimeout(timer); timer = setTimeout(() => { o.hidden = true; }, 3500); };
const copy = (s, what) => navigator.clipboard.writeText(s).then(() => toast(TT('copied', { what })), () => toast(TT('copyFail')));
function save(b, name) { const url = URL.createObjectURL(b), a = document.createElement('a'); a.href = url; a.download = name; document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(url), 60000); }
const zip = async list => { const out = {}; for (const [name, b] of list) out[name] = await P.bytes(b); return new Blob([fflate.zipSync(out, { level: 0 })], { type: 'application/zip' }); };

const pick = (id, label, map, now) => `<label>${t(label)}<select class="f" id="${id}">${Object.entries(map).map(([k, v]) => `<option value="${k}"${k === now ? ' selected' : ''}>${esc(v)}</option>`).join('')}</select></label>`;
const values = sections => `<div class="cols">${sections.map(([name, rows]) => `<section class="box sec"><h3>${esc(name)}</h3><dl>${rows.map(([k, v]) => `<div class="val"><dt>${esc(k)}</dt><dd>${esc(v)}</dd><button class="b" data-do="copy" data-what="${esc(k)}" data-v="${esc(v)}" aria-label="${t('copyValue', { what: k })}">${t('copy')}</button></div>`).join('')}</dl></section>`).join('')}</div>`;
const asText = (name, sections) => `${name}\n\n` + sections.map(([s, rows]) => `${s}\n${rows.map(([k, v]) => `${k}: ${v}`).join('\n')}`).join('\n\n');
const slug = p => A.plain(p.name), until = () => A.day({ galioja: 730, baigiasi: 20, baigesi: -30 }[doc.state]);

/* ---------- langai ---------- */
const head = (p, sub, more, patient) => `<section class="box who">${patient ? '' : `<canvas id="face" width="360" height="450" role="img" aria-label="${t('portraitOf', { name: p.name })}"></canvas>`}<div class="grow"><h2>${esc(p.name)}</h2><p class="mut">${esc(sub)}</p><div class="acts">${more}</div></div>
  <div class="opts"><label>${t(patient ? 'patientNo' : 'number')}<input class="f no" id="no" inputmode="numeric" maxlength="4" autocomplete="off" value="${p.n}" style="display:block"></label></div><p class="mut" style="flex:1 1 100%">${t('numberNote')}</p></section>`;
const roles = () => `<select class="f rolef" id="role" aria-label="${t('role')}"><option value="">${t('anyRole')}</option>${Object.entries(A.ROLES).map(([k, v]) => `<option value="${k}"${k === role ? ' selected' : ''}>${esc(v)}</option>`).join('')}</select>`;
const face = p => P.portrait($('face').getContext('2d'), p, 0, 0, 360);
const btn = (act, label, cls = '') => `<button class="b ${cls}" data-do="${act}">${t(label)}</button>`;

const VIEW = {
  zmones: { html: n => { const p = A.person(n); return head(p, p.roleName, `${btn('next', 'nextPerson', 'p')}${roles()}${btn('all', 'allFiles')}${btn('face', 'photo')}${btn('copyAll', 'copyAll')}`) + values(A.fields(p)) + `<p class="mut">${t('ownCode')}</p>`; }, after: n => face(A.person(n)) },
  dokumentai: {
    html: n => { const p = A.person(n), d = P.DOCS[doc.kind]; return head(p, p.roleName, `${btn('next', 'nextPerson')}${roles()}${btn('all', 'allFiles')}`) + `<div class="pair"><section class="box opts">
      ${pick('kind', 'doc', Object.fromEntries(Object.entries(P.DOCS).map(([k, x]) => [k, x.name])), doc.kind)}${d.dated ? pick('state', 'state', TT('states'), doc.state) : ''}${d.free ? `<label>${t('freeTitle')}<input class="f" id="ftitle" maxlength="120" value="${esc(doc.title)}"></label><label>${t('freeText')}<textarea class="f" id="ftext" maxlength="4000">${esc(doc.text)}</textarea></label>` : ''}${pick('type', 'format', TT('formats'), doc.type)}
      <button class="b p" data-do="doc">${t('download')}</button>${d.dated ? `<p class="tip" style="margin:0">${t('until')}: <b>${until()}</b> <button class="b t" data-do="copy" data-what="${t('states.galioja')}" data-v="${until()}">${t('copy')}</button></p>` : ''}<p class="mut">${t('request')}</p></section>
      <section class="box view" id="view"></section></div>
      <section class="box"><h3 style="margin-bottom:4px">${t('badTitle')}</h3><p class="mut">${t('badText')}</p><div class="acts">${Object.keys(TT('bad')).map(k => `<button class="b" data-do="bad" data-k="${k}">${t('bad.' + k)}</button>`).join('')}</div></section>`; },
    after: n => { face(A.person(n)); preview(); },
  },
  nuotraukos: { html: () => `<div class="pair"><section class="box opts">${pick('scene', 'scene', TT('scenes'), pic.scene)}<label>${t('caption')}<input class="f" id="note" maxlength="80" value="${esc(pic.note)}"></label>${pick('size', 'size', TT('sizes'), pic.size)}<button class="b p" data-do="pic">${t('download')}</button></section><section class="box view" id="view"></section></div>`, after: preview },
  qr: { html: () => `<section class="box opts hide"><label>${t('qrList')}<textarea class="f" id="codes" spellcheck="false">${esc(codes)}</textarea></label><p class="mut">${t('qrHelp')}</p><div class="acts" style="margin:0">${btn('boxes', 'qrBoxes')}${btn('wrong', 'qrWrong')}</div><p class="mut">${t('qrBoxesNote')}</p><div class="acts" style="margin:0">${btn('print', 'print', 'p')}${btn('qrZip', 'qrZip')}</div></section><p class="tip warn hide" id="qerr" role="status" style="margin:0" hidden></p><div class="qrs" id="qrs"></div>`, after: drawCodes },
  pacientai: { html: n => { const p = A.patient(n); return head(p, TT('patientNote'), `${btn('next', 'nextPatient', 'p')}${btn('copyAll', 'copyAll')}`, true) + values(p.fields); } },
};
function draw() {
  const { tab } = route(), n = number(), at = scrollY;
  $('app').innerHTML = `<header class="top"><h1>${t('title')}</h1><a class="b" href="app">${t('toApp')}</a></header><main><p class="hide">${t('intro')}</p><nav class="tabs" aria-label="${t('title')}">${Object.keys(TT('tabs')).map(k => `<a href="#${k}/${n}"${k === tab ? ' aria-current="page"' : ''}>${t('tabs.' + k)}</a>`).join('')}</nav>${VIEW[tab].html(n)}</main>`;
  VIEW[tab].after?.(n); scrollTo(0, at);
}
const drawDoc = (kind = doc.kind) => P.DOCS[kind].draw(A.person(number()), until(), doc);
function preview() {
  const isDoc = route().tab === 'dokumentai', c = isDoc ? drawDoc() : P.scene(pic.scene, pic.size === 'telefono' ? 'gulscia' : pic.size, pic.note);
  c.setAttribute('role', 'img'); c.setAttribute('aria-label', isDoc ? TT('preview', { name: P.DOCS[doc.kind].name }) : pic.note || TT('scenes')[pic.scene]); $('view').replaceChildren(c);
}

/* ---------- QR kodai ---------- */
const parse = () => codes.split('\n').map(x => x.trim()).filter(Boolean).map(x => { const i = x.lastIndexOf(' | '); return i > 0 ? { s: x.slice(0, i).trim(), note: x.slice(i + 3).trim() } : { s: x, note: x }; });
function codeImage({ s, note }) {
  const [c, g] = P.make(600, 690); P.qr(g, s, 50, 50, 500);
  g.font = '700 48px "Sofia Sans",sans-serif'; if (g.measureText(note).width <= 540) P.text(g, note, 300, 630, 48, { bold: 700, align: 'center' }); else P.wrap(g, note, 40, 595, 520, 28, 1.2, 680);
  return c;
}
let images = [];
function drawCodes() {
  const list = parse(), box = $('qrs'), bad = []; images = []; box.replaceChildren();
  for (const x of list.slice(0, 60)) {
    let c; try { c = codeImage(x); } catch (e) { console.warn(e); bad.push(TT('qrLong', { text: x.s.slice(0, 40) + '…' })); continue; }
    c.setAttribute('role', 'img'); c.setAttribute('aria-label', TT('qrAlt', { text: x.s })); const f = document.createElement('figure'), b = document.createElement('button'); b.className = 'b'; b.dataset.do = 'qrOne'; b.dataset.i = images.length; b.textContent = TT('download'); f.append(c, b); box.append(f);
    images.push({ c, name: `qr-${String(images.length + 1).padStart(2, '0')}-${A.plain(x.note).slice(0, 40) || 'kodas'}.png` });
  }
  if (list.length > 60) bad.push(TT('qrMany')); $('qerr').textContent = bad.join(' '); $('qerr').hidden = !bad.length;
}
const addCodes = lines => { codes = [codes.trim(), ...lines.filter(x => !codes.includes(x))].filter(Boolean).join('\n'); $('codes').value = codes; drawCodes(); };

/* ---------- veiksmai ---------- */
const BAD = {
  /* tikras JPG, papildytas tuščiais baitais: paveikslėlį rodo, bet failas per didelis */
  didelis: async () => save(new Blob([await P.blob(P.scene('dezes', 'gulscia', TT('bad.didelis'))), new Uint8Array(6 * 1024 * 1024)], { type: 'image/jpeg' }), 'pavyzdys-per-didelis.jpg'),
  tipas: () => save(new Blob(['LEMTis PAVYZDYS. Tai tekstas, ne nuotrauka.\n'], { type: 'image/jpeg' }), 'pavyzdys-ne-nuotrauka.jpg'),
  maza: async () => save(await P.blob(P.photo(A.person(number()), 200)), 'pavyzdys-maza-nuotrauka.jpg'),
};
const DO = {
  copy: b => copy(b.dataset.v, b.dataset.what),
  copyAll: () => { const n = number(), p = route().tab === 'pacientai' ? A.patient(n) : A.person(n); return copy(asText(p.name, p.fields || A.fields(p)), p.name); },
  next: () => { const { tab } = route(); let n = random(); while (n === number() || (tab !== 'pacientai' && role && A.person(n).role !== role)) n = random(); go(tab, n); },
  face: async () => { const p = A.person(number()); save(await P.blob(P.photo(p)), `nuotrauka-${slug(p)}.jpg`); },
  doc: async () => { const p = A.person(number()), k = doc.kind; save(await P.file(drawDoc(), doc.type), `pavyzdys-${k}${P.DOCS[k].free ? '' : '-' + slug(p)}.${doc.type}`); },
  all: async () => {
    const p = A.person(number()), list = [[`nuotrauka-${slug(p)}.jpg`, await P.blob(P.photo(p))]];
    for (const [k, d] of Object.entries(P.DOCS)) if (!d.free && (k !== 'licencija' || p.medic)) list.push([`pavyzdys-${k}-${slug(p)}.${doc.type}`, await P.file(drawDoc(k), doc.type)]);
    list.push([`duomenys-${slug(p)}.txt`, new Blob(['\ufeff' + asText(`${p.name} (${TT('number')}: ${p.n})`, A.fields(p))])]);
    save(await zip(list), `zmogus-${p.n}-${slug(p)}.zip`);
  },
  bad: b => BAD[b.dataset.k](), pic: async () => save(await P.blob(P.scene(pic.scene, pic.size, pic.note)), `nuotrauka-${pic.scene}-${A.plain(pic.note).slice(0, 40) || 'pavyzdys'}.jpg`),
  boxes: () => addCodes(BOXES), wrong: () => addCodes([TT('qrWrongLine')]), print: () => print(),
  qrOne: async b => { const x = images[b.dataset.i]; save(await P.blob(x.c, 'png'), x.name); },
  qrZip: async () => { if (!images.length) return; const list = []; for (const x of images) list.push([x.name, await P.blob(x.c, 'png')]); save(await zip(list), 'qr-kodai.zip'); },
};
addEventListener('click', async e => {
  const b = e.target.closest('button[data-do]'); if (!b) return; const heavy = b.dataset.do === 'all'; if (heavy) { b.disabled = true; b.textContent = TT('making'); await new Promise(r => setTimeout(r, 30)); }
  try { await DO[b.dataset.do](b); } catch (x) { console.error(x); toast(TT('failed')); }
  if (heavy) { b.disabled = false; b.textContent = TT('allFiles'); }
});
addEventListener('change', e => {
  const { id, value } = e.target;
  if (id === 'no') { const n = +value; if (Number.isInteger(n) && n > 0 && n <= MAX) { role = ''; go(route().tab, n); } else e.target.value = number(); }
  else if (id === 'role') { role = value; if (role && A.person(number()).role !== role) DO.next(); }
  else if (['kind', 'state', 'type'].includes(id)) { doc[id] = value; if (id !== 'type') { draw(); $(id).focus(); } }
  else if (['scene', 'size'].includes(id)) { pic[id] = value; preview(); }
});
let wait; addEventListener('input', e => {
  const { id, value } = e.target, later = f => { clearTimeout(wait); wait = setTimeout(() => { if (e.target.isConnected) f(); }, 250); };
  if (id === 'ftitle') { doc.title = value; later(preview); } else if (id === 'ftext') { doc.text = value; later(preview); } else if (id === 'note') { pic.note = value; later(preview); } else if (id === 'codes') { codes = value; later(drawCodes); }
});
if (!window.EMT_CONFIG?.demo) { $('app').innerHTML = `<main><p>${t('onlyDemo')}</p></main>`; return; }
P.ready().catch(console.warn).then(() => { addEventListener('hashchange', draw); draw(); });
})();
