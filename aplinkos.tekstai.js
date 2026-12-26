/* Aplinkų lango tekstai. Kita kalba pridedama kaip dar vienas toks pat rinkinys, kodo keisti nereikia. */
window.TEKSTAI.lt.apl = {
  tab: 'Aplinkos', title: 'Komandų aplinkos', note: 'Čia tvarkote aplinkas ir laikinai padedate jų administratoriams. Kitų komandų misijų, pacientų ir dokumentų nematote.', off: 'Šioje aplinkoje aplinkų tvarkymas dar neįjungtas.',
  add: 'Nauja aplinka', archive: 'Archyvas ({n})', mine: 'Jūsų komanda',
  states: { active: 'Veikia', frozen: 'Užšaldyta', archived: 'Archyvuota' }, since: '{state} nuo {at}, {by}.',
  people: 'Vartotojų: {n}', admins: 'administratorių: {n}', offN: 'išjungta: {n}', noAdmin: 'Aplinka dar neturi administratoriaus. Paspauskite „Padėti“, pakvieskite žmogų ir paskirkite jį sistemos administratoriumi.', oneAdmin: 'Administratorius tik vienas. Verta turėti ir pavaduojantį.',
  contract: 'Sutartis iki {date}', contractNone: 'Sutarties pabaiga nenurodyta', keep: 'asmens duomenys saugomi iki {date}', keepNone: 'duomenų saugojimo terminas nenustatytas', due: 'Asmens duomenų saugojimo terminas suėjo {date}. Nuspręskite, ką daryti: sistema pati nieko netrina.',
  helping: 'Dabar padeda {name}, iki {until}.', bulk: '{by} išjungė vartotojų: {n} ({at}).',
  help: 'Padėti', enter: 'Atidaryti aplinką', freeze: 'Užšaldyti', toArchive: 'Archyvuoti', open: 'Vėl atidaryti', bulkOff: 'Išjungti vartotojus', undo: 'Vėl įjungti išjungtus', edit: 'Redaguoti', of: '{what}: {name}',
  createTitle: 'Nauja aplinka', create: 'Sukurti aplinką', editTitle: 'Aplinkos duomenys', must: 'Būtina užpildyti tik pavadinimą, trumpinį ir šalį. Kitą galėsite papildyti vėliau.',
  name: 'Aplinkos pavadinimas', namePh: 'pvz., German EMT', short: 'Trumpinys', shortNote: '2–8 lotyniškos raidės ar skaitmenys, pvz., DEMT. Rodomas nario pažymėjimo numeryje, vėliau nesikeičia.',
  until: 'Sutartis galioja iki', keepLabel: 'Kiek mėnesių po sutarties pabaigos saugomi asmens duomenys', keepNote: 'Suėjus terminui sistema tik primins, pati nieko neištrins.',
  groups: { team: 'Komanda', org: 'Organizacijos rekvizitai', head: 'Vadovas', rep: 'Atstovas sistemos klausimais', contract: 'Sutartis ir duomenys' }, repNote: 'Paprastai tai aplinkos administratorius. Paskyrą jam sukursite atskirai.',
  /* organizacijos kortelės laukai; naujas laukas pridedamas čia ir FIELDS sąraše (aplinkos.js) */
  fields: { country: 'Šalis', type: 'Komandos tipas (galima keli)', class: 'Klasifikacija', class_by: 'Kas klasifikavo', class_until: 'Klasifikacija galioja iki', legal: 'Oficialus pavadinimas', code: 'Įmonės kodas', vat: 'PVM mokėtojo kodas', address: 'Adresas', email: 'El. paštas', phone: 'Telefonas',
    head_name: 'Vardas ir pavardė', head_post: 'Pareigos', rep_name: 'Vardas ir pavardė', rep_post: 'Pareigos', rep_email: 'El. paštas', rep_phone: 'Telefonas' },
  classPh: 'pvz., PSO, INSARAG, ES', pick: 'Nenurodyta',
  typeGroups: { med: 'Medicinos pagalba', sar: 'Paieška ir gelbėjimas', flood: 'Potvyniai ir vanduo', fire: 'Gaisrai ir pavojingos medžiagos', support: 'Parama' },
  types: {
    med: { emt1f: 'EMT 1 tipas, stacionari', emt1m: 'EMT 1 tipas, mobili', emt2: 'EMT 2 tipas', emt3: 'EMT 3 tipas', emts: 'EMT specializuota komanda', medevac: 'Medicininė evakuacija' },
    sar: { usarl: 'USAR lengvoji', usarm: 'USAR vidutinė', usarh: 'USAR sunkioji', mountain: 'Paieška kalnuose', cave: 'Paieška olose' },
    flood: { pump: 'Vandens siurbimas', water: 'Vandens valymas', dam: 'Užtvaros nuo potvynio', boats: 'Gelbėjimas valtimis' },
    fire: { fire: 'Miškų gaisrai, ant žemės', firecar: 'Miškų gaisrai, su automobiliais', fireair: 'Miškų gaisrai, iš oro', cbrn: 'CBRN', spill: 'Aplinkos tarša' },
    support: { shelter: 'Laikinas apgyvendinimas', power: 'Energija', transport: 'Transportas ir tiltai', heritage: 'Kultūros paveldas', tast: 'Techninė pagalba ir parama (TAST)', other: 'Kita' },
  },
  classes: { none: 'Neklasifikuota', going: 'Siekia klasifikacijos', done: 'Klasifikuota' },
  badName: 'Įrašykite pavadinimą, bent 3 ženklus.', badShort: 'Trumpinys: 2–8 lotyniškos raidės ar skaitmenys, pirma raidė.', badCountry: 'Įrašykite šalį.',
  created: 'Aplinka sukurta. 24 val. galite ją ruošti: pakvieskite pirmąjį administratorių.', first: 'Pakvieskite žmogų, atsidarykite jo eilutę ir pažymėkite „Sistemos administratorius“. Tada jis pats tvarkys savo komandą.',
  helpTitle: 'Padėti: {name}', helpText: '24 val. galėsite tvarkyti šios komandos paskyras ir teises bei matyti veiksmų žurnalą. Misijų, pacientų ir dokumentų nematysite. Apie kiekvieną Jūsų veiksmą bus pranešta tos komandos administratoriams.', reason: 'Kodėl reikia pagalbos', badReason: 'Įrašykite priežastį, bent 5 ženklus.', next: 'Toliau',
  band: 'Padedate komandai „{name}“ iki {until}.', bandNote: 'Komandos administratoriai mato kiekvieną Jūsų veiksmą.', end: 'Baigti pagalbą', back: 'Grįžti į savo komandą', ended: 'Pagalba baigta', over: 'Pagalbos laikas baigėsi arba ją nutraukė komandos administratorius.',
  helper: '{name} laikinai padeda Jūsų komandai iki {until}. Priežastis: {reason}', stop: 'Nutraukti pagalbą', mark: 'pagalba',
  bulkTitle: 'Išjungti vartotojus: {name}', bulkText: 'Išjungti vartotojai iškart nebemato jokių duomenų. Jų teisės ir įrašai lieka, o veiksmą galėsite atšaukti.', bulkAll: 'Visus', bulkKeep: 'Visus, išskyrus administratorius', bulkSelf: 'Platformos administratoriai, taip pat ir Jūs, neišjungiami.', bulkDone: 'Išjungta vartotojų: {n}', undone: 'Vėl įjungta vartotojų: {n}',
  whoAll: 'visi', whoKeep: 'visi, išskyrus administratorius',
  dueTitle: 'Asmens duomenų saugojimas', dueText: 'Terminas suėjo {date}. Nuspręskite, ką daryti su šios komandos asmens duomenimis.', dueOpen: 'Atidaryti',
  codeWhy: 'Kitos komandos aplinką keisti galima tik įvedus kodą. Kitas 10 minučių jo nebeprašysime.',
  notice: { help_start: '{who} laikinai padeda Jūsų komandai', help_end: 'Pagalba Jūsų komandai baigta', env_state: 'Pasikeitė aplinkos būsena', bulk_off: 'Išjungti komandos vartotojai', bulk_on: 'Vėl įjungti komandos vartotojai', help: 'Padedantis {who} atliko pakeitimą' },
};
Object.assign(window.TEKSTAI.lt.log, {
  help_start: 'pradėjo padėti komandai 24 val. ({reason})', help_end: 'pagalba baigta ({target})', env_new: 'sukurta aplinka „{name}“', env_edit: 'pakeisti aplinkos duomenys', env_state: 'aplinkos būsena: {from} → {to}', bulk_off: 'išjungta vartotojų: {n}', bulk_on: 'vėl įjungta vartotojų: {n}',
});
Object.assign(window.TEKSTAI.lt.ask, {
  helpGo: ['Ar tikrai atidaryti kitos komandos aplinką?', 'Aplinka „{name}“ bus atidaryta 24 val. Jos administratoriai iškart gaus pranešimą su Jūsų vardu ir priežastimi: „{reason}“.', 'Taip, padėti'],
  helpStop: ['Ar tikrai nutraukti pagalbą?', '{name} iškart nebegalės tvarkyti Jūsų komandos.', 'Taip, nutraukti'],
  envFreeze: ['Ar tikrai užšaldyti aplinką?', 'Aplinkoje „{name}“ niekas nebegalės nieko keisti, duomenis bus galima tik peržiūrėti. Niekas netrinama, aplinką galėsite vėl atidaryti.', 'Taip, užšaldyti'],
  envArchive: ['Ar tikrai archyvuoti aplinką?', 'Aplinka „{name}“ pereis į archyvą. Duomenys liks ir juos bus galima tik peržiūrėti. Vartotojai liks įjungti, juos išjungti galite atskirai.', 'Taip, archyvuoti'],
  envOpen: ['Ar tikrai vėl atidaryti aplinką?', 'Aplinkoje „{name}“ vėl bus galima keisti duomenis.', 'Taip, atidaryti'],
  bulkGo: ['Ar tikrai išjungti vartotojus?', 'Aplinka „{name}“, išjungiami {who}. Jie iškart nebematys jokių duomenų.', 'Taip, išjungti'],
  bulkBack: ['Ar tikrai vėl įjungti vartotojus?', 'Aplinka „{name}“. Bus įjungti tik tie vartotojai, kurie buvo išjungti kartu: {n}.', 'Taip, įjungti'],
});
