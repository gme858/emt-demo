/* Personalo modulio tekstai: papildo tekstai.js */
Object.assign(window.TEKSTAI.lt, { kom: {
  title: 'Personalas', add: 'Pridėti narį', all: 'Visi nariai', gone: 'Šio nario nebėra arba jo nematote.', none: 'Narių dar nėra.', notFound: 'Tokių narių nėra.',
  search: 'Ieškoti pagal vardą', role: 'Pareigos', anyRole: 'Visos pareigos', also: 'Gali eiti ir kitas pareigas', alsoShort: 'gali eiti ir: {list}', off: 'Nebe komandoje', offTag: 'nebe komandoje',
  members: 'Komandos nariai', ready: 'Gali vykti', notReady: 'Negali vykti', attention: 'Kitų priminimų', attentionNote: 'vykti netrukdo', of: '{n} iš {all}',
  can: 'Gali vykti į misiją', cannot: 'Vykti negali', why: 'Reikia sutvarkyti: {list}.', soon: 'Greit baigsis: {list}.',
  contacts: 'Kontaktai ir darbas', kin: 'Artimieji', kinNote: 'Kam skambinti nelaimės atveju.', hidden: 'Kontaktus mato tik galintys keisti Personalo duomenis.', kinN: '{n} artimasis',
  fields: { phone: 'Telefonas', email: 'El. paštas', workplace: 'Darbovietė', position: 'Pareigos darbovietėje', langs: 'Kalbos', licence_no: 'Licencijos numeris', kin1_name: 'Vardas ir pavardė', kin1_rel: 'Kas jis nariui', kin1_phone: 'Telefonas', kin2_name: 'Vardas ir pavardė', kin2_rel: 'Kas jis nariui', kin2_phone: 'Telefonas' },
  logFields: { phone: 'telefoną', email: 'el. paštą', workplace: 'darbovietę', position: 'pareigas darbovietėje', langs: 'kalbas', licence_no: 'licencijos numerį', kin1_name: 'artimuosius', kin1_rel: 'artimuosius', kin1_phone: 'artimuosius', kin2_name: 'artimuosius', kin2_rel: 'artimuosius', kin2_phone: 'artimuosius' },
  empty: 'neįrašyta', docs: 'Dokumentai', docsNote: 'Be paso, skiepų, sveikatos pažymos ir (medikams) licencijos narys vykti negali. Kiti dokumentai tik primenami.', must: 'būtina vykstant',
  kinds: { pasas: 'Pasas', skiepai: 'Skiepai', licencija: 'Medicinos licencija', sveikata: 'Sveikatos pažyma', vaikai: 'QR kodas darbui su vaikais', vairuotojo: 'Vairuotojo pažymėjimas', kontaktai: 'Artimųjų kontaktai', cv: 'CV' },
  states: { nera: 'nepateikta', neturi: 'neturi arba nepateikta', pasibaiges: 'nebegalioja, galiojo iki {date}', atnaujinti: 'reikia atnaujinti šiemet', baigiasi: 'galioja iki {date}', trumpas: 'galioja iki {date}, mažiau nei 6 mėn.', be_datos: 'nenurodyta, iki kada galioja', gerai: 'galioja iki {date}', geraiBe: 'patikrinta' },
  checked: 'Patikrinta {date}, {by}', mark: 'Pažymėti', until: 'Galioja iki', untilOpt: 'Galioja iki (jei yra data)', needDate: 'Įrašykite, iki kada galioja.', yearly: 'Atnaujinama kasmet. Išsaugojus bus įrašyta, kad patikrinta šiandien.', docSave: 'Patikrinta, išsaugoti',
  log: 'Pakeitimų žurnalas', logNote: 'Kas ir kada pakeitė. Pačių asmens duomenų žurnale nėra.', system: 'Sistema',
  logs: { created: 'įtraukė į narių sąrašą', edited: 'pakeitė: {what}', doc: 'patikrino dokumentą „{kind}“', docUntil: 'patikrino dokumentą „{kind}“, galioja iki {date}' },
  logWhat: { name: 'vardą', role: 'pareigas „{from}“ → „{to}“', also: 'kitas galimas pareigas', on: 'grąžino į komandą', off: 'pažymėjo, kad nebe komandoje', photo: 'įkėlė nuotrauką', photoOff: 'pašalino nuotrauką' }, demo: 'DEMO: rašykite tik pramanytus duomenis.',
  photo: { alt: 'Nuotrauka: {name}', none: 'Nuotraukos nėra', add: 'Pridėti nuotrauką', change: 'Keisti nuotrauką', title: 'Nario nuotrauka', demo: 'DEMO: naudokite tik pramanyto žmogaus nuotrauką.',
    file: 'Pasirinkite arba nufotografuokite', tips: 'Tinka pažymėjimui: veidas iš priekio, šviesus vientisas fonas, be kepurės ir akinių nuo saulės.',
    move: 'Nuotrauką traukite pirštu ar pele, kad veidas būtų apskritimo viduryje. Pažymėjime matysis tik tai, kas apskritime. Klaviatūra: rodyklių klavišai.', area: 'Nuotraukos apkarpymas', zoom: 'Priartinti',
    small: 'Šioje vietoje nuotrauka per smulki: atspausdinta pažymėjime gali būti neryški. Mažiau priartinkite arba pasirinkite didesnę.',
    remove: 'Pašalinti nuotrauką', sure: 'Ar tikrai pašalinti nuotrauką?', sureText: 'Nario {name} nuotrauka bus ištrinta. Atkurti jos nebus galima, reikės įkelti iš naujo.' },
} });
Object.assign(window.TEKSTAI.lt.errors, { bad_phone: 'Telefono numerį rašykite skaičiais, pavyzdžiui, +370 600 00000.', bad_email: 'Patikrinkite el. pašto adresą.', need_photo: 'Pirmiausia pasirinkite nuotrauką.', bad_photo: 'Šio failo atidaryti nepavyko. Pasirinkite JPG arba PNG nuotrauką.', big_photo: 'Nuotrauka per didelė. Pasirinkite kitą.' });
