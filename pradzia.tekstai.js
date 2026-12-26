/* Pradžios lango „Situacija“ tekstai. Daugiskaita: [1 dėžė, 2 dėžės, 10 dėžių]. */
Object.assign(window.TEKSTAI.lt, {
  sit: {
    edit: 'Redaguoti', done: 'Baigti', editTitle: 'Kas rodoma ir kokia tvarka', editNote: 'Keičiate tik savo langą. Kitiems niekas nepasikeis.', up: 'Aukščiau: {name}', down: 'Žemiau: {name}', reset: 'Grąžinti pradinę tvarką',
    open: 'Atidaryti modulį', openMission: 'Atidaryti misiją', openBadge: 'Atidaryti pažymėjimą', others: 'Kitos aplikacijos', allHidden: 'Visi moduliai paslėpti. Juos įjungsite mygtuku „Redaguoti“.',
    views: { sit: 'Situacija', mis: 'Misija', day: 'Diena' }, viewsAria: 'Pradžios lango vaizdas', tripsAria: 'Kurios misijos ar pratybų duomenys rodomi', tripsQ: 'Vyksta {n}. Rodoma:', firstQ: 'Kas atsidaro prisijungus',
    mine: 'Mano informacija', old: 'Naujausių duomenų gauti nepavyko, rodomi ankstesni.',
    /* antraštė */
    cannot: 'Šiandien išvykti dar negalėtume', can: 'Šiandien galėtume išvykti', canWhy: 'Pagal sistemos duomenis žmonių pakanka, dėžės patikrintos.', partly: 'Jūsų matomuose moduliuose kliūčių nėra', away: '{stage}', awayWhy: '„{name}“ jau vyksta.', today: 'Kas šiandien svarbu',
    dashed: 'Punktyru pažymėta, ko dar trūksta.', hiddenToo: 'Paslėpti moduliai: {list}.',
    each: 'Vienas piešinėlis reiškia {n}.',
    people: ['{n} žmogų', '{n} žmones', '{n} žmonių'], boxesOf: ['{n} dėžę', '{n} dėžes', '{n} dėžių'],
    /* vaizdas „Misija“: [trumpas etapo pavadinimas, kas jame svarbu] */
    path: {
      stages: { pranesimas: ['Pranešimas', 'Ar galime vykti'], mobilizacija: ['Mobilizacija', 'Ko dar trūksta, kad išvyktume'], vykimas: ['Vykimas', 'Kas svarbu kelyje'], atvykimas: ['Atvykimas', 'Kas svarbu atvykus'], veikla: ['Veikla', 'Kas svarbu dirbant'], perdavimas: ['Perdavimas', 'Kas svarbu perduodant'], grizimas: ['Grįžimas', 'Kas svarbu grįžtant'], po: ['Po misijos', 'Kas svarbu namuose'] },
      none: 'Misijų šiuo metu nėra', noneText: 'Atsiradus misijai ar pratyboms, čia matysite jų kelią nuo pranešimo iki grįžimo.', all: 'Visos misijos', aria: 'Misijos etapai',
      now: 'Dabartinis etapas', nowFrom: 'Dabartinis etapas, prasidėjo {date}', past: 'Etapas baigtas', next: 'Etapas dar neprasidėjo', go: 'Išvykimas {date}', noGo: 'Išvykimo laikas dar nenurodytas.',
      left: ['Liko {n} diena', 'Liko {n} dienos', 'Liko {n} dienų'], today: 'Išvykimas šiandien', late: 'Išvykimas vėluoja', of: '{n} iš {all}', stageOf: '{n} etapas iš {all}', open: 'Atidaryti', openOf: 'Atidaryti: {name}',
      hidden: 'Šio etapo moduliai paslėpti arba jų nematote.', side: 'Ne misijos reikalai', noSide: 'Čia nieko nerodoma.',
      answered: 'Nariai atsakė, ar gali vykti.', notice: 'Žinia gauta {date}', docs: 'Atlikti kelionės dokumentų darbai.', noDocs: 'Kelionės dokumentų darbų sąrašas dar tuščias.', arrival: 'Atlikti darbai atvykus.', noArrival: 'Darbų atvykus sąrašas dar tuščias.',
      legs: 'Įveiktos kelionės atkarpos.', noLegs: 'Kelionės planas dar neįrašytas.', cargo: 'Misijos dėžės priimtos vietoje.', noCargo: 'Misijai dėžių dar nepriskirta.', ok: 'Parinktų žmonių dokumentai tinka vykti.', noPicks: 'Žmonių dar neparinkta.',
      work: 'Klinika, išvykos ir dienos darbai misijos lange.', hand: 'Pacientų ir darbų perdavimas vietos tarnyboms.', back: 'Grįžimo kelionė ir žmonių priežiūra.', check: 'Sutikrinkite grįžtančias dėžes ir trūkumus.', leave: 'Nuspręskite, kas paliekama vietoje, o kas grįžta.', report: 'Ataskaitos ir pamokos.', costs: 'Misijos išlaidos ir pirkimai.',
    },
    /* vaizdas „Diena“ */
    day: {
      wait: ['Šiandien laukia {n} darbas', 'Šiandien laukia {n} darbai', 'Šiandien laukia {n} darbų'], allDone: 'Šiandien viskas padaryta', nothing: 'Šiandien darbų nėra', note: 'Pasirinkite dieną. Kvadratėlis reiškia vieną darbą, raudonas – vėluojantį.', lateN: ['{n} vėluoja', '{n} vėluoja', '{n} vėluoja'], aria: 'Artimiausios 14 dienų',
      today: 'Šiandien', tomorrow: 'Rytoj', goTag: 'Išvykstame', cargoTag: 'Krovinys', limitTag: '72 val.', rotTag: 'Rotacija', talkTag: 'Pokalbis', group: '{time} prasideda {name}', groupTag: 'mokymai', talk: 'Pokalbis {time}: {name}', talkMe: 'kalbinate Jūs', remote: 'nuotoliu', count: ['{n} darbas', '{n} darbai', '{n} darbų'], free: 'Darbų nėra', left: ['Liko {n} darbas', 'Liko {n} darbai', 'Liko {n} darbų'], done: 'Visi darbai atlikti',
      soon: 'Artimiausios dienos', soonNone: 'Artimiausiomis dienomis terminų nėra.', undated: 'Be termino', undatedN: ['{n} misijos darbas neturi termino', '{n} misijos darbai neturi termino', '{n} misijos darbų neturi termino'], late: ['Vėluoja {n} dieną', 'Vėluoja {n} dienas', 'Vėluoja {n} dienų'], over: ['Baigėsi prieš {n} dieną', 'Baigėsi prieš {n} dienas', 'Baigėsi prieš {n} dienų'], me: 'Jūsų darbas',
      goPeople: 'Išvykimas {time}', goCargo: 'Krovinio išvykimas {time}', from: 'Prasideda {no} rotacija', to: 'Baigiasi {no} rotacija', limit: 'Baigiasi 72 valandų terminas ({time})',
      docs: ['Baigia galioti {n} nario dokumentas', 'Baigia galioti {n} narių dokumentai', 'Baigia galioti {n} narių dokumentų'], docsLate: ['Nebegalioja {n} nario dokumentas', 'Nebegalioja {n} narių dokumentai', 'Nebegalioja {n} narių dokumentų'],
      lots: ['Baigia galioti {n} prekių partija', 'Baigia galioti {n} prekių partijos', 'Baigia galioti {n} prekių partijų'], lotsLate: ['Nebegalioja {n} prekių partija', 'Nebegalioja {n} prekių partijos', 'Nebegalioja {n} prekių partijų'],
      own: 'Jūsų dokumentas baigia galioti: {name}', ownLate: 'Jūsų dokumentas nebegalioja: {name}', need: 'Pateikite dokumentą: {name}',
    },
    kom: {
      none: 'Narių dar nėra', noneWhy: 'Pridėkite komandos narius Personalo modulyje.', noComp: 'Nenustatyta sudėtis', noCompWhy: 'Nurodykite, kiek ir kokių žmonių reikia.',
      lack: ['Trūksta {n} žmogaus', 'Trūksta {n} žmonių', 'Trūksta {n} žmonių'], lackWhy: 'Dar trūksta: {list}.', unfit: ['{n} vykti negali', '{n} vykti negali', '{n} vykti negali'], unfitWhy: 'Yra parinktų žmonių, kurių dokumentai vykti neleidžia.',
      soon: 'Baigiasi dokumentai', soonWhy: 'Žmonių pakanka, bet kai kurių narių dokumentai netrukus nustos galioti.', fine: 'Žmonių pakanka', fineWhy: 'Visos pareigybės turi žmogų, dokumentai galioja.',
      posts: 'pareigybių jau turi žmogų', could: 'pareigybių turi galintį vykti narį', silentN: ['narys dar neatsakė, ar gali vykti', 'nariai dar neatsakė, ar gali vykti', 'narių dar neatsakė, ar gali vykti'],
      unfitN: ['parinkto žmogaus dokumentai netinkami', 'parinktų žmonių dokumentai netinkami', 'parinktų žmonių dokumentai netinkami'], soonN: ['nario dokumentai baigia galioti', 'narių dokumentai baigia galioti', 'narių dokumentai baigia galioti'], okN: 'narių dokumentai leidžia vykti jau dabar',
    },
    inv: {
      none: 'Dėžių dar nėra', noneWhy: 'Pridėkite dėžes ir prekes Inventoriaus modulyje.', check: ['Nepatikrinta {n} dėžė', 'Nepatikrintos {n} dėžės', 'Nepatikrinta {n} dėžių'], checkWhy: 'Patikrinta dėžių: {done} iš {all}.',
      expired: 'Yra pasibaigusių prekių', expiredWhy: 'Dėžės patikrintos, bet dalį prekių reikia pakeisti.', short: 'Trūksta prekių', shortWhy: 'Dėžės patikrintos, bet kai kuriose prekių mažiau, nei turi būti.', soon: 'Baigiasi prekių galiojimas', soonWhy: 'Dėžės patikrintos ir pilnos, bet kai kurių prekių galiojimas netrukus baigsis.', fine: 'Dėžės paruoštos', fineWhy: 'Visos dėžės patikrintos ir pilnos.',
      checked: 'dėžių patikrinta', expiredN: ['prekės partija nebegalioja', 'prekių partijos nebegalioja', 'prekių partijų nebegalioja'], soonN: ['partijos galiojimas baigiasi per {warn} d.', 'partijų galiojimas baigiasi per {warn} d.', 'partijų galiojimas baigiasi per {warn} d.'],
      shortN: ['vietoje prekių mažiau, nei turi būti dėžėje', 'vietose prekių mažiau, nei turi būti dėžėje', 'vietų prekių mažiau, nei turi būti dėžėje'], shipsN: ['siunta ruošiama arba kelyje', 'siuntos ruošiamos arba kelyje', 'siuntų ruošiama arba kelyje'], hidden: 'Kontroliuojamos prekės čia neįskaičiuotos, nes jų nematote.',
    },
    mis: {
      none: 'Misijų nėra', noneWhy: 'Atsiradus misijai ar pratyboms, čia matysite jų eigą.', left: ['Liko {n} darbas', 'Liko {n} darbai', 'Liko {n} darbų'], why: '{kind} „{name}“, etapas „{stage}“.', late: 'Išvykimas vėluoja', going: 'Darbai atlikti', noTasks: 'Darbų sąrašo dar nėra',
      days: ['diena liko iki išvykimo', 'dienos liko iki išvykimo', 'dienų liko iki išvykimo'], todayGo: 'Šiandien', todayGoN: 'numatytas išvykimas', lateN: ['diena praėjo nuo numatyto išvykimo', 'dienos praėjo nuo numatyto išvykimo', 'dienų praėjo nuo numatyto išvykimo'], noDate: 'išvykimo laikas dar nenurodytas', tasks: 'kelionės ir atvykimo darbų atlikta', stage: 'misijos etapas', activeN: ['nebaigta misija ar pratybos iš viso', 'nebaigtos misijos ir pratybos iš viso', 'nebaigtų misijų ir pratybų iš viso'],
    },
    atr: {
      none: 'Kandidatų nėra', noneWhy: 'Šiuo metu atrankoje nieko nėra.', wait: ['Laukia {n} dokumentas', 'Laukia {n} dokumentai', 'Laukia {n} dokumentų'], waitWhy: 'Kandidatų atsiųstus dokumentus reikia patikrinti.', fine: 'Niekas nelaukia', fineWhy: 'Visi atsiųsti dokumentai patikrinti.',
      sentN: ['dokumentas laukia patikrinimo', 'dokumentai laukia patikrinimo', 'dokumentų laukia patikrinimo'], peopleN: ['kandidatas laukia Jūsų atsakymo', 'kandidatai laukia Jūsų atsakymo', 'kandidatų laukia Jūsų atsakymo'], activeN: ['kandidatas atrankoje', 'kandidatai atrankoje', 'kandidatų atrankoje'],
    },
    proj: {
      none: 'Plano dar nėra', noneWhy: 'Įrašykite biudžeto planą Projektų modulyje.', over: 'Viršijama suma', overWhy: '{year} m. suplanuota arba detalizuota daugiau, nei skirta.', fine: 'Nupirkta už {p} %', fineWhy: '{year} m. planas: {plan}.',
      bought: '{year} m. plano sumos jau nupirkta', askN: ['prekei renkamos kainos', 'prekėms renkamos kainos', 'prekių renkamos kainos'], buyN: ['pirkimas pradėtas', 'pirkimai pradėti', 'pirkimų pradėta'], doneN: ['prekė įsigyta', 'prekės įsigytos', 'prekių įsigyta'],
    },
    man: {
      cannot: 'Vykti negalite', cannotWhy: 'Netinka vykti: {list}. Naujus dokumentus įrašo Personalo modulį tvarkantys žmonės.', renew: 'Atnaujinkite dokumentus', renewWhy: 'Reikia atnaujinti: {list}. Naujus dokumentus įrašo Personalo modulį tvarkantys žmonės.', poll: 'Laukia Jūsų atsakymo', pollWhy: 'Komanda klausia, ar galite vykti.', soon: 'Baigiasi dokumentai', fine: 'Viskas tvarkoje', fineWhy: 'Jūsų dokumentai galioja.',
      badN: ['dokumentą reikia sutvarkyti dabar', 'dokumentus reikia sutvarkyti dabar', 'dokumentų reikia sutvarkyti dabar'], soonN: ['dokumentas baigia galioti', 'dokumentai baigia galioti', 'dokumentų baigia galioti'], pollN: ['apklausa laukia atsakymo', 'apklausos laukia atsakymo', 'apklausų laukia atsakymo'], okN: 'dokumentų galioja',
      kinds: { pasas: 'pasas', skiepai: 'skiepai', licencija: 'medicinos licencija', sveikata: 'sveikatos pažyma', vaikai: 'leidimas dirbti su vaikais', vairuotojo: 'vairuotojo pažymėjimas', kontaktai: 'kontaktai', cv: 'CV' },
    },
  },
});
