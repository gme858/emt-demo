/* Pildomas prašymas: PDF sukuriamas pačioje naršyklėje, todėl įrašyti duomenys niekur nesiunčiami.
   build(forma, reikšmės | null) – PDF baitai (null – tuščia forma pildyti ranka); signers(baitai) – kas PDF pasirašė elektroniniu parašu. */
window.PRASYMAS = (() => {
const W = 595.28, H = 841.89, L = 51, R = W - 51, n = x => +x.toFixed(2);
let ready = null;
/* šriftas didelis, todėl įkeliamas tik prireikus */
const load = () => ready ||= new Promise((yes, no) => { const s = document.createElement('script'); s.src = 'lib/serif.js?v=1'; s.onload = yes; s.onerror = () => { ready = null; s.remove(); no(new Error('serif')); }; document.head.append(s); });
const hex = (x, len = 4) => x.toString(16).padStart(len, '0');
const glyph = (f, c) => window.SERIF[f].glyphs[c.codePointAt(0)] || window.SERIF[f].glyphs[63];
const width = (f, size, text) => [...text].reduce((s, c) => s + glyph(f, c)[1], 0) * size / 1000;

function pages(form, v) {
  const out = [[]]; let y = 62;
  const add = s => out[out.length - 1].push(s), room = h => { if (y + h > H - 48) { out.push([]); y = 62; } };
  /* gap: papildomas tarpas tarp žodžių, kad eilutė užpildytų visą plotį */
  const show = (f, size, x, at, text, gap = 0) => add(`BT /${f} ${n(size)} Tf 1 0 0 1 ${n(x)} ${n(H - at)} Tm [${text.split(' ').map((w, i, all) => `<${[...w + (i < all.length - 1 ? ' ' : '')].map(c => hex(glyph(f, c)[0])).join('')}>`).join(gap ? ` ${n(-gap * 1000 / size)} ` : ' ')}] TJ ET`);
  const line = (x1, y1, x2, y2) => add(`0.6 w ${n(x1)} ${n(H - y1)} m ${n(x2)} ${n(H - y2)} l S`);
  const cut = (f, size, text, max, first = 0) => {
    const lines = []; let now = '';
    for (const w of text.split(/\s+/).filter(Boolean)) { const next = now ? now + ' ' + w : w; if (now && width(f, size, next) > max - (lines.length ? 0 : first)) { lines.push(now); now = w; } else now = next; }
    return now ? [...lines, now] : lines;
  };
  const center = (f, size, text) => { for (const s of cut(f, size, text, R - L)) { room(size * 1.25); show(f, size, (W - width(f, size, s)) / 2, y, s); y += size * 1.25; } };
  const para = (text, first = 34, size = 11) => {
    const lines = cut('r', size, text, R - L, first);
    lines.forEach((s, i) => { room(size * 1.17); const x = L + (i ? 0 : first), gaps = s.split(' ').length - 1; show('r', size, x, y, s, i < lines.length - 1 && gaps ? (R - x - width('r', size, s)) / gaps : 0); y += size * 1.17; });
  };
  const small = (text, max, size = 11) => { while (size > 6 && width('r', size, text) > max) size -= .5; return size; };
  const rule = (value, note) => { const w = 190, x = (W - w) / 2; y += 6; if (value) { const s = small(value, w); show('r', s, (W - width('r', s, value)) / 2, y, value); } line(x, y + 3, x + w, y + 3); y += 14; show('r', 10, (W - width('r', 10, note)) / 2, y, note); y += 14; };

  if (form.to) center('b', 12, form.to);
  y += 12; for (const s of form.title.split('\n')) center('b', 12, s);
  y += 14; rule(v?.date, form.date); rule(v?.place, form.place);
  y += 8; para(form.ask, 0); y += 10; show('r', 11, L + 34, y, form.mine); y += 6;
  /* eilutės aukštesnės tuščioje formoje: jas pildys ranka */
  const row = v ? 18 : 22, side = L + 150;
  for (const q of form.fields) {
    room(row); line(L, y, R, y); show('r', small(q.label, 140), L + 5, y + row - 5.5, q.label);
    const value = v?.[q.id] || ''; if (value) show('r', small(value, R - side - 10), side + 5, y + row - 5.5, value);
    for (const x of [L, side, R]) line(x, y, x, y + row); y += row; line(L, y, R, y);
  }
  y += 20; for (const s of form.text.split('\n')) if (s.trim()) para(s.trim(), 34, 10.5);
  room(80); y += 46; if (v?.name) show('r', 11, L + 5, y - 3, v.name); line(L, y, R, y); y += 13; center('r', 10, form.sign);
  return out.map(p => p.join('\n'));
}

async function build(form, v) {
  await load();
  const enc = new TextEncoder(), parts = [], at = []; let size = 0;
  const put = b => { b = typeof b === 'string' ? enc.encode(b) : b; parts.push(b); size += b.length; };
  const obj = (no, dict, data) => { at[no] = size; put(`${no} 0 obj\n`); if (data) { put(`${dict.replace(/>>$/, ` /Length ${data.length}>>`)}\nstream\n`); put(data); put('\nendstream'); } else put(dict); put('\nendobj\n'); };
  const utf16 = s => `<feff${[...Array(s.length).keys()].map(i => hex(s.charCodeAt(i))).join('')}>`;
  const texts = pages(form, v), first = 13, name = 'LEMTisSerif';
  put('%PDF-1.7\n'); put(new Uint8Array([37, 226, 227, 207, 211, 10]));
  obj(1, '<</Type /Catalog /Pages 2 0 R /Lang (lt-LT) /ViewerPreferences <</DisplayDocTitle true>>>>');
  obj(2, `<</Type /Pages /Count ${texts.length} /Kids [${texts.map((_, i) => `${first + i * 2} 0 R`).join(' ')}]>>`);
  ['r', 'b'].forEach((f, i) => {
    const F = window.SERIF[f], no = 3 + i * 5, font = name + (f === 'b' ? '-Bold' : ''), list = Object.entries(F.glyphs), widths = new Map(list.map(([, g]) => g));
    obj(no, `<</Type /Font /Subtype /Type0 /BaseFont /${font} /Encoding /Identity-H /DescendantFonts [${no + 1} 0 R] /ToUnicode ${no + 4} 0 R>>`);
    obj(no + 1, `<</Type /Font /Subtype /CIDFontType2 /BaseFont /${font} /CIDSystemInfo <</Registry (Adobe) /Ordering (Identity) /Supplement 0>> /FontDescriptor ${no + 2} 0 R /CIDToGIDMap /Identity /DW 500 /W [${[...widths].map(([g, w]) => `${g} [${w}]`).join(' ')}]>>`);
    obj(no + 2, `<</Type /FontDescriptor /FontName /${font} /Flags 6 /FontBBox [-200 ${F.desc} 1100 ${F.asc}] /ItalicAngle 0 /Ascent ${F.asc} /Descent ${F.desc} /CapHeight 662 /StemV ${f === 'b' ? 140 : 80} /FontFile2 ${no + 3} 0 R>>`);
    obj(no + 3, `<</Filter /FlateDecode /Length1 ${F.len}>>`, Uint8Array.from(atob(F.z), c => c.charCodeAt(0)));
    /* kad tekstą iš PDF būtų galima ieškoti ir kopijuoti */
    const map = []; for (let k = 0; k < list.length; k += 100) { const part = list.slice(k, k + 100); map.push(`${part.length} beginbfchar\n${part.map(([c, [g]]) => `<${hex(g)}> <${hex(+c)}>`).join('\n')}\nendbfchar`); }
    obj(no + 4, '<<>>', enc.encode(`/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CMapName /${font} def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <ffff>\nendcodespacerange\n${map.join('\n')}\nendcmap\nend\nend`));
  });
  texts.forEach((s, i) => {
    obj(first + i * 2, `<</Type /Page /Parent 2 0 R /MediaBox [0 0 ${W} ${H}] /Resources <</Font <</r 3 0 R /b 8 0 R>>>> /Contents ${first + i * 2 + 1} 0 R>>`);
    obj(first + i * 2 + 1, '<<>>', enc.encode(s));
  });
  const info = first + texts.length * 2; obj(info, `<</Title ${utf16(form.title.replace(/\n/g, ' '))} /Producer (LEMTis)>>`);
  const xref = size, id = [...crypto.getRandomValues(new Uint8Array(16))].map(x => hex(x, 2)).join('');
  put(`xref\n0 ${info + 1}\n0000000000 65535 f \n${at.slice(1).map(x => String(x).padStart(10, '0') + ' 00000 n \n').join('')}trailer\n<</Size ${info + 1} /Root 1 0 R /Info ${info} 0 R /ID [<${id}> <${id}>]>>\nstartxref\n${xref}\n%%EOF\n`);
  const all = new Uint8Array(size); let i = 0; for (const p of parts) { all.set(p, i); i += p.length; } return all;
}

/* ---------- kas pasirašė ----------
   Perskaitomas tik parašo sertifikate įrašytas vardas ir laikas. Ar parašas galioja, čia NEtikrinama: tam yra oficialios tikrinimo priemonės. */
function der(b, i) {
  const tag = b[i]; let len = b[i + 1], at = i + 2;
  if (len === 128) throw new Error('der'); if (len > 128) { let k = len - 128; if (k > 4) throw new Error('der'); for (len = 0; k--;) len = len * 256 + b[at++]; }
  if (at + len > b.length) throw new Error('der'); return { tag, at, end: at + len, from: i };
}
const kids = (b, x) => { const l = []; for (let i = x.at; i < x.end;) { const k = der(b, i); l.push(k); i = k.end; } return l; };
const raw = (b, x) => [...b.subarray(x.at, x.end)].map(c => hex(c, 2)).join('');
const string = (b, x) => x.tag === 30 ? new TextDecoder('utf-16be').decode(b.subarray(x.at, x.end)) : new TextDecoder().decode(b.subarray(x.at, x.end));
function signer(cms) {
  const data = kids(cms, kids(cms, kids(cms, der(cms, 0))[1])[0]), certs = data.find(x => x.tag === 0xa0), info = kids(cms, kids(cms, data[data.length - 1])[0]);
  const serial = raw(cms, kids(cms, info[1]).at(-1)), byKey = info[1].tag !== 48;
  const list = (certs ? kids(cms, certs) : []).map(c => { const t = kids(cms, kids(cms, c)[0]), k = t[0].tag === 0xa0 ? 1 : 0; return { serial: raw(cms, t[k]), subject: t[k + 4] }; });
  const cert = byKey ? list[0] : list.find(c => c.serial === serial); if (!cert) return { name: '', at: null };
  const dn = {}; for (const set of kids(cms, cert.subject)) for (const pair of kids(cms, set)) { const [k, x] = kids(cms, pair); dn[raw(cms, k)] = string(cms, x); }
  /* bendrajame varde (CN) būna ir asmens kodas, todėl imami vardas ir pavardė, o iš CN skaitmenys pašalinami */
  const name = dn['55042a'] && dn['550404'] ? `${dn['55042a']} ${dn['550404']}` : (dn['550403'] || '').split(',').filter(s => !/\d/.test(s)).reverse().join(' ').trim();
  let when = null; const attrs = info.find(x => x.tag === 0xa0);
  for (const a of attrs ? kids(cms, attrs) : []) { const [k, x] = kids(cms, a); if (raw(cms, k) === '2a864886f70d010905') { const t = kids(cms, x)[0], s = string(cms, t), m = (t.tag === 23 ? (s < '5' ? '20' : '19') + s : s).match(/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)?Z$/); if (m) when = `${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${m[6] || '00'}Z`; } }
  return { name, at: when };
}
function signers(bytes) {
  const s = new TextDecoder('latin1').decode(bytes), list = [];
  for (const m of s.matchAll(/\/ByteRange\s*\[\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*\]/g)) {
    const from = +m[1] + +m[2], to = +m[3], text = s.slice(from, to).replace(/[<>\s]/g, ''); if (to <= from || !/^[0-9a-f]+$/i.test(text)) continue;
    /* laiko žyma nėra žmogaus parašas */
    const near = s.slice(Math.max(s.lastIndexOf(' obj', m.index), 0), from) + s.slice(to, s.indexOf('endobj', to));
    if (/ETSI\.RFC3161/.test(near)) continue;
    const b = Uint8Array.from(text.slice(0, text.length & ~1).match(/../g), x => parseInt(x, 16));
    let who = { name: '', at: null }; try { who = signer(b); } catch (e) { console.warn(e); }
    const t = !who.at && near.match(/\/M\s*\(D(?::|\\072)(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)([Z+-])(?:(\d\d)'?(\d\d))?/);
    if (t) who.at = new Date(`${t[1]}-${t[2]}-${t[3]}T${t[4]}:${t[5]}:${t[6]}${t[7] === 'Z' || !t[8] ? 'Z' : `${t[7]}${t[8]}:${t[9]}`}`).toISOString();
    list.push(who);
  }
  return list;
}
return { load, build, signers };
})();
