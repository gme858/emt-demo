/* Pramanyti žmonės ir pacientai. Tas pats numeris visada duoda tą patį žmogų: atsitiktinumas skaičiuojamas iš numerio ir lauko vardo,
   todėl pridėjus naują lauką kiti nepasikeičia. Pavardės atpažįstamai netikros, asmens kodo kontrolinis skaitmuo tyčia klaidingas,
   telefonai prasideda 0 (tokių Lietuvoje nėra), el. paštas – example.com. */
window.ASMENYS = (() => {
const rnd = (n, key) => {
  let h = 2166136261 ^ n; for (const c of key) h = Math.imul(h ^ c.charCodeAt(0), 16777619);
  h = Math.imul(h ^ h >>> 15, h | 1); h ^= h + Math.imul(h ^ h >>> 7, h | 61); return ((h ^ h >>> 14) >>> 0) / 4294967296;
};
const int = (n, key, a, b) => a + Math.floor(rnd(n, key) * (b - a + 1)), pick = (n, key, list) => list[int(n, key, 0, list.length - 1)];
const pad = (x, k = 2) => String(x).padStart(k, '0');
const today = () => new Date(new Date().toLocaleDateString('sv', { timeZone: 'Europe/Vilnius' }) + 'T12:00:00Z');
const day = shift => { const d = today(); d.setUTCDate(d.getUTCDate() + shift); return d.toISOString().slice(0, 10); };
const plain = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

const MEN = ['Jonas', 'Petras', 'Tomas', 'Marius', 'Karolis', 'Saulius', 'Vytas', 'Andrius', 'Darius', 'Lukas', 'Mantas', 'Rokas', 'Paulius', 'Giedrius', 'Justas', 'Šarūnas', 'Žygimantas', 'Domas', 'Arnas', 'Ąžuolas'];
const WOMEN = ['Ona', 'Rasa', 'Lina', 'Eglė', 'Asta', 'Jurgita', 'Milda', 'Ieva', 'Agnė', 'Rūta', 'Greta', 'Austėja', 'Živilė', 'Simona', 'Monika', 'Gabija', 'Inga', 'Laura', 'Ugnė', 'Šarlotė'];
const SUR = [['Pavyzdenis', 'Pavyzdytė'], ['Bandomasis', 'Bandomoji'], ['Pramanytis', 'Pramanytė'], ['Išgalvotis', 'Išgalvotė'], ['Testauskas', 'Testauskaitė'], ['Netikrauskas', 'Netikrauskaitė'], ['Pavyzdauskas', 'Pavyzdauskienė'], ['Bandomauskas', 'Bandomauskienė'], ['Pramanauskas', 'Pramanauskaitė'], ['Išgalvočius', 'Išgalvočiūtė']];
const ROLES = { vadovas: 'Komandos vadovas', gydytojas: 'Gydytojas', slaugytojas: 'Slaugytojas', paramedikas: 'Paramedikas', logistas: 'Logistas', wash: 'Logistas (WASH)', rysiai: 'Ryšių karininkas', saugumas: 'Saugumo karininkas' };
const MEDIC = ['gydytojas', 'slaugytojas', 'paramedikas'];
const CITIES = [['Vilnius', '00001'], ['Kaunas', '00002'], ['Klaipėda', '00003'], ['Šiauliai', '00004'], ['Panevėžys', '00005']];
const SIZES = ['S', 'M', 'L', 'XL', 'XXL'];

function code(man, born, n) {
  const d = (born < '2000' ? (man ? 3 : 4) : man ? 5 : 6) + born.slice(2).replaceAll('-', '') + pad(int(n, 'code', 0, 999), 3);
  const sum = w => [...d].reduce((s, c, i) => s + c * w[i], 0) % 11;
  let k = sum([1, 2, 3, 4, 5, 6, 7, 8, 9, 1]); if (k === 10) k = sum([3, 4, 5, 6, 7, 8, 9, 1, 2, 3]); if (k === 10) k = 0;
  return d + (k + 1) % 10;
}
const phone = (n, key) => `+370 000 ${pad(int(n, key, 0, 99999), 5)}`;

function person(n) {
  const man = rnd(n, 'sex') < .5, first = pick(n, 'first', man ? MEN : WOMEN), last = pick(n, 'last', SUR)[man ? 0 : 1], name = `${first} ${last}`;
  const born = `${int(n, 'year', 1968, 2001)}-${pad(int(n, 'month', 1, 12))}-${pad(int(n, 'day', 1, 28))}`, role = pick(n, 'role', Object.keys(ROLES)), medic = MEDIC.includes(role);
  const [city, post] = pick(n, 'city', CITIES), tall = man ? int(n, 'tall', 170, 196) : int(n, 'tall', 158, 182), size = Math.min(4, Math.max(0, Math.round((tall - 162) / 9) + int(n, 'wide', 0, 1)));
  const kin = i => { const m = rnd(n, 'kin' + i) < .5; return { name: `${pick(n, 'kinf' + i, m ? MEN : WOMEN)} ${pick(n, 'kinl' + i, SUR)[m ? 0 : 1]}`, rel: i === 1 ? (m ? 'sutuoktinis' : 'sutuoktinė') : (m ? 'brolis' : 'sesuo'), phone: phone(n, 'kinp' + i) }; };
  return { n, man, first, last, name, born, code: code(man, born, n), role, roleName: ROLES[role], medic, city, phone: phone(n, 'phone'), email: `${plain(first)}.${plain(last)}.${n}@example.com`,
    address: `Pramanytoji g. ${int(n, 'house', 1, 99)}-${int(n, 'flat', 1, 60)}, LT-${post} ${city}`, work: `Pramanyta ${medic ? 'ligoninė' : 'įstaiga'} Nr. ${int(n, 'work', 1, 9)}`, family: pick(n, 'fam', man ? ['vedęs', 'nevedęs'] : ['ištekėjusi', 'netekėjusi']),
    passport: `PVZ${pad(int(n, 'pass', 0, 99999), 5)}`, driving: `PVZ-V${pad(int(n, 'drive', 0, 9999), 4)}`, cats: pick(n, 'cats', ['B', 'B, C', 'B, BE', 'A, B']), licence: medic ? `DEMO-${pad(int(n, 'lic', 0, 9999), 4)}` : '',
    licDate: `${Math.min(2024, +born.slice(0, 4) + int(n, 'licy', 25, 29))}-0${int(n, 'licm', 1, 9)}-15`, kin1: kin(1), kin2: kin(2), tall, weight: Math.round((tall - 100) * (.85 + rnd(n, 'kg') * .25)), size: SIZES[size], glove: SIZES[Math.min(3, size)], head: int(n, 'head', 54, 61), shoes: man ? int(n, 'shoes', 41, 47) : int(n, 'shoes', 36, 41),
    english: ['B1', 'B2', 'C1'].map((_, i) => pick(n, 'en' + i, ['B1', 'B2', 'C1'])), langs: pick(n, 'langs', ['Rusų B1', 'Ispanų A2', 'Lenkų B2', 'Vokiečių A2', 'Prancūzų B1']), blood: pick(n, 'blood', ['0 Rh−', '0 Rh+', 'A Rh−', 'A Rh+', 'B Rh+', 'AB Rh+']),
    allergy: pick(n, 'all', ['nebuvo', 'nebuvo', 'Penicilinas: bėrimas', 'Riešutai: tinimas', 'Bičių įgėlimai']), drugs: pick(n, 'drugs', ['nevartoju', 'nevartoju', 'Pramanytas vaistas A, 1 kartą per dieną']), glasses: rnd(n, 'glasses') < .3, food: pick(n, 'food', ['nėra', 'nėra', 'Nevalgau mėsos', 'Netoleruoju laktozės', 'Nevalgau kiaulienos']) };
}

/* nario anketos klausimai tokia pat tvarka ir pavadinimais, kaip kandidato puslapyje */
const fields = p => [
  ['Pagrindiniai duomenys', [['Vardas ir pavardė', p.name], ['Pareigos', p.roleName], ['Gimimo data', p.born], ['Lytis', p.man ? 'Vyras' : 'Moteris'], ['Asmens kodas', p.code], ['Mobilusis telefonas', p.phone], ['El. paštas', p.email], ['Namų adresas', p.address], ['Šeiminė padėtis', p.family], ['Pagrindinė darbovietė', p.work]]],
  ['Dokumentai', [['Paso serija ir numeris', p.passport], ['Vairuotojo pažymėjimo kategorijos', p.cats], ...(p.medic ? [['Medicinos licencijos numeris', p.licence], ['Licencijos išdavimo data', p.licDate]] : [])]],
  ['Artimieji', [1, 2].flatMap(i => { const k = p['kin' + i], w = i === 1 ? 'Pirmo' : 'Antro'; return [[`${w} artimojo vardas ir pavardė`, k.name], ['Kas jis Jums', k.rel], [`${w} artimojo telefonas`, k.phone]]; })],
  ['Kalbos ir kvalifikacija', [['Anglų: kalbėjimas', p.english[0]], ['Anglų: skaitymas', p.english[1]], ['Anglų: rašymas', p.english[2]], ['Kitos kalbos ir jų lygis', p.langs], ['Kvalifikacija', p.roleName], ['Kursai, seminarai, pratybos', `Pramanytos pratybos, ${p.city}, 2025-05-12, 3 dienos`]]],
  ['Dydžiai ir mityba', [['Ūgis (cm)', p.tall], ['Svoris (kg)', p.weight], ['Marškinėlių, striukės ir kelnių dydis', p.size], ['Pirštinių dydis', p.glove], ['Galvos apimtis (cm)', p.head], ['Batų dydis', p.shoes], ['Mitybos poreikiai', p.food]]],
  ['Sveikata', [['Kraujo grupė', p.blood], ['Visi turimi skiepai', 'Stabligė, hepatitas A ir B, vidurių šiltinė'], ['Vartojami vaistai', p.drugs], ['Buvusios alerginės reakcijos', p.allergy], ['Akiniai arba lęšiai', p.glasses ? 'Akiniai, −1,5' : 'nenešioju'], ['Paskutinio privalomo sveikatos tikrinimo data', day(-int(p.n, 'check', 30, 300))], ['Tikrinimo išvados', 'Tinkamas darbui, pastabų nėra']]],
];

const PM = ['José', 'Carlos', 'Luis', 'Miguel', 'Pedro', 'Diego', 'Rafael', 'Andrés'], PW = ['María', 'Ana', 'Carmen', 'Lucía', 'Rosa', 'Elena', 'Sofía', 'Isabel'], PS = ['Ejemplo', 'Prueba', 'Muestra', 'Ficticio', 'Inventado', 'Simulado'];
const WHY = { trauma: ['Trauma', ['Krito, skauda kairį riešą', 'Pjautinė blauzdos žaizda', 'Sumušta krūtinės ląsta, skauda kvėpuojant']], infekcija: ['Karščiavimas ar infekcija', ['Karščiuoja 3 dienas, kosti', 'Viduriuoja nuo vakar, silpna', 'Pūliuojanti žaizda pėdoje']], liga: ['Skausmas ar kita liga', ['Skauda galvą, aukštas kraujospūdis', 'Skauda pilvą nuo ryto', 'Baigėsi vaistai nuo diabeto']], nestumas: ['Nėštumas', ['Nėštumo patikra, 28 savaitė', 'Nėščia, maudžia pilvą']], kontrole: ['Kontrolė ar perrišimas', ['Perrišti žaizdą po 3 dienų', 'Kontrolė po gydymo']] };
function patient(n) {
  const man = rnd(n, 'psex') < .5, group = rnd(n, 'pgrp'), days = group < .08 ? int(n, 'pdays', 20, 350) : group < .33 ? int(n, 'pdays', 366, 6500) : int(n, 'pdays', 6600, 31000), born = day(-days);
  const t = today(), b = new Date(born), age = t.getUTCFullYear() - b.getUTCFullYear() - (t.toISOString().slice(5, 10) < born.slice(5)), mother = !man && age >= 18 && age <= 42;
  const why = mother && rnd(n, 'preg') < .35 ? 'nestumas' : pick(n, 'pwhy', ['trauma', 'infekcija', 'liga', 'kontrole']), c = why === 'kontrole' ? 1 : rnd(n, 'pcol'), color = c < .15 ? 'Raudona' : c < .5 ? 'Geltona' : 'Žalia', red = color === 'Raudona', hot = why === 'infekcija';
  const [pulse, breath, top, kg] = age < 1 ? [130, 36, 85, 7] : age < 6 ? [105, 25, 95, 10 + age * 2] : age < 13 ? [90, 20, 105, 12 + age * 3] : [76, 15, 122, int(n, 'kg', 52, 94)], add = (key, x) => int(n, key, 0, x);
  const allergic = rnd(n, 'pall') < .2, high = top + add('bp', 14) - (red ? 25 : 0);
  return { n, name: `${pick(n, 'pfirst', man ? PM : PW)} ${pick(n, 'plast', PS)}`, fields: [
    ['Registracija', [['Vardas ir pavardė', `${pick(n, 'pfirst', man ? PM : PW)} ${pick(n, 'plast', PS)}`], ['Gimimo data', born], ['Amžius metais', age], ['Lytis', man ? 'Vyras' : why === 'nestumas' ? 'Nėščia moteris' : 'Moteris'], ['Kodėl atvyko', WHY[why][0]], ['Gyvenamoji vieta', `Pramanytas rajonas ${int(n, 'parea', 1, 12)}`], ['Lydintis asmuo ar telefonas', age < 18 ? `${pick(n, 'pmom', PW)} ${pick(n, 'plast', PS)}, mama` : 'nėra']]],
    ['Rūšiavimas', [['Nusiskundimai', pick(n, 'pcomp', WHY[why][1])], ['Alergijos', allergic ? 'Yra' : 'Nėra žinomų'], ...(allergic ? [['Kam alergiškas', 'Penicilinas']] : []), ['Nuolat vartojami vaistai', age > 45 ? 'Pramanytas vaistas B' : 'nevartoja'], ['Reikia izoliuoti', hot && rnd(n, 'iso') < .3 ? 'Taip' : 'Ne'], ['Sąmonė pagal GKS (akys, kalba, judesiai)', red ? '3, 4, 6' : '4, 5, 6'],
      ['SpO2, %', red ? int(n, 'spo', 86, 91) : int(n, 'spo', 95, 99)], ['Kvėpavimas, k./min.', breath + add('br', 3) + (red ? 10 : 0)], ['Pulsas, k./min.', pulse + add('pu', 12) + (red ? 35 : 0)], ...(age >= 3 ? [['Kraujospūdis, mmHg', `${high}/${Math.round(high * .63)}`]] : []), ['Temperatūra, °C', String(hot ? int(n, 'temp', 382, 396) / 10 : int(n, 'temp', 362, 370) / 10).replace('.', ',')], ['Skausmas, 0–10', why === 'kontrole' ? 1 : red ? int(n, 'pain', 7, 9) : int(n, 'pain', 2, 6)], ['Svoris, kg', kg], ['Spalva', color]]],
  ] };
}
return { person, patient, fields, ROLES, day, plain, rnd, pick, int };
})();
