/* Vertimų patikra: node kalbos/patikra.mjs. Lygina kalbos/<kalba>/*.js su lietuviškais *tekstai.js ir html failais.
   Klaida – nežinomas ar trūkstamas raktas, kitokios {reikšmės}, lietuviškos raidės vertime arba langas be kalba.js. */
import fs from 'node:fs'; import path from 'node:path'; import vm from 'node:vm'; import { fileURLToPath } from 'node:url';
const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..'), read = f => fs.readFileSync(path.join(root, f), 'utf8'), bad = [];
const files = fs.readdirSync(root).filter(f => /^([\w-]+\.)?tekstai\.js$/.test(f) && f !== 'testavimas.tekstai.js').sort((a, b) => (b === 'tekstai.js') - (a === 'tekstai.js'));
const plain = x => x && typeof x === 'object' && !Array.isArray(x);
const flat = (o, at = '', out = {}) => { for (const [k, v] of Object.entries(o)) { const p = at ? at + '.' + k : k; if (plain(v) && Object.keys(v).length) flat(v, p, out); else out[p] = v; } return out; };
const vars = s => [...new Set([...String(s).matchAll(/\{(\w+)\}/g)].map(m => m[1]))].sort().join();
/* spausdinamos SOP formos visomis kalbomis angliškos, o įstaigoje liekantys lapai – lietuviški; vietos ženklai jau įrašyti keliomis kalbomis */
const fixed = k => /^(reg\.(paper|slip)|plan\.sign\.(tx|names))\./.test(k);
/* vieno failo raktai: kas atsirado jį įkėlus */
const own = {}, every = {}, load = list => { const box = vm.createContext({}); box.window = box; for (const f of list) vm.runInContext(read(f), box, { filename: f }); return flat(box.TEKSTAI.lt); }, base = load(['tekstai.js']);
for (const f of files) { every[f] = f === 'tekstai.js' ? base : load(['tekstai.js', f]); own[f] = f === 'tekstai.js' ? base : Object.fromEntries(Object.entries(every[f]).filter(([k, v]) => JSON.stringify(base[k]) !== JSON.stringify(v))); }
const langs = fs.readdirSync(path.join(root, 'kalbos'), { withFileTypes: true }).filter(d => d.isDirectory()).map(d => d.name);
for (const lang of langs) for (const f of files) {
  const name = `kalbos/${lang}/${f === 'tekstai.js' ? 'bendra' : f.replace('.tekstai.js', '')}.js`, words = {};
  if (!fs.existsSync(path.join(root, name))) { bad.push(`${name}: failo nėra`); continue; }
  const join = (to, from) => { for (const [k, v] of Object.entries(from)) if (plain(v) && plain(to[k])) join(to[k], v); else to[k] = v; };
  vm.runInNewContext(read(name), { KALBA: { add: (l, part) => { if (l !== lang) bad.push(`${name}: nurodyta kalba ${l}`); join(words, part); } } }, { filename: name });
  const lt = own[f], got = flat(words);
  for (const [k, v] of Object.entries(lt)) {
    const x = got[k]; if (x === undefined) { if (!fixed(k) && /\p{L}{2,}/u.test(JSON.stringify(v).replace(/\{\w+\}/g, ''))) bad.push(`${name}: trūksta ${k}`); continue; }
    if (Array.isArray(v) !== Array.isArray(x)) { bad.push(`${name}: ${k} turi būti ${Array.isArray(v) ? 'sąrašas' : 'tekstas'}`); continue; }
    const a = [v].flat().filter(s => typeof s === 'string'), b = [x].flat().filter(s => typeof s === 'string');
    /* trumpesnis gali būti tik daugiskaitos sąrašas: [1, 2, 10] → [1, daugiau] */
    if (a.length !== b.length && !(a.length === 3 && b.length === 2)) bad.push(`${name}: ${k} turi ${b.length} tekst., lietuviškai ${a.length}`);
    b.forEach((s, i) => { if (vars(s) !== vars(a[i])) bad.push(`${name}: ${k} reikšmės {${vars(s)}}, lietuviškai {${vars(a[i])}}`); if (/[ąčęėįšųūž]/i.test(s) && !/LEMT/.test(s)) bad.push(`${name}: ${k} liko lietuviškai: ${s.slice(0, 60)}`); });
  }
  for (const k of Object.keys(got)) if (!(k in every[f])) bad.push(`${name}: nežinomas raktas ${k}`);
}
for (const f of fs.readdirSync(root).filter(f => f.endsWith('.html'))) {
  const all = [...read(f).matchAll(/<script src="([^"?]+)/g)].map(m => m[1]), at = all.indexOf('kalba.js'); if (!all.includes('tekstai.js')) continue;
  if (at < 0) bad.push(`${f}: nėra kalba.js`); else all.forEach((s, i) => { if (/tekstai\.js$/.test(s) && i > at) bad.push(`${f}: ${s} turi būti prieš kalba.js`); });
}
const only = process.argv[2]; const list = only ? bad.filter(x => x.includes(only)) : bad;
console.log(list.join('\n') || 'Vertimai tvarkingi: ' + langs.join(', ')); process.exitCode = list.length ? 1 : 0;
