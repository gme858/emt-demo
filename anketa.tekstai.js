/* Pilnos nario anketos tekstai (Atranka, Personalas ir kandidato puslapis): papildo tekstai.js */
Object.assign(window.TEKSTAI.lt, { ank: {
  title: 'Nario anketa', open: 'Atidaryti anketą', empty: 'neatsakyta',
  states: { draft: 'pildoma', sent: 'laukia patikros', back: 'grąžinta pataisyti', ok: 'priimta' }, notYet: 'Anketa pildoma nuo etapo „{name}“.', waiting: 'Laukia patikros: anketa', fillsNow: 'Kandidatas anketą dar pildo savo puslapyje. Atsakymus matysite, kai jis ją pateiks.',
  checked: 'Priimta {date}', health: 'Sveikatos duomenys', healthHidden: 'Šią dalį mato tik turintys teisę „Narių sveikata“.', healthShow: 'Rodyti sveikatos duomenis', healthLog: 'Atidarymas bus įrašytas į žurnalą.', none: 'Šis narys pilnos anketos sistemoje nepildė.',
  accept: 'Priimti anketą', acceptBack: 'Grąžinti', comment: 'Pastaba kandidatui (grąžinant būtina)',

  me: {
    any: 'Dalys: {n}. Pildykite bet kuria tvarka, bet kada galite sustoti: atsakymai išsaugomi.', ready1: 'Užpildyta {n} iš {all}', prep: 'Pasiruoškite iš anksto', partOk: 'Užpildyta, galite keisti', partBad: 'Reikia pataisyti atsakymą', partLeft: 'Dar neatsakyta: {n}', partNone: 'Dar nepildyta', partFree: 'Nebūtina, bet peržiūrėkite', unsent: 'Anketos pakeitimai dar nepateikti.',
    states: { draft: 'dar nepateikta', sent: 'tikrinama', back: 'reikia pataisyti', ok: 'priimta' }, about: 'Klausimų dalys: {n}. Galite pildyti ne iš karto, atsakymai išsaugomi.', fill: 'Pildyti anketą', change: 'Pakeisti anketą',
    step: '{n} dalis iš {all}', next: 'Išsaugoti ir tęsti', nextSent: 'Toliau', choose: 'Pasirinkite', optional: 'nebūtina',
    healthNote: 'Atsakymus šioje dalyje mato tik medicinos grupės vadovas, komandos vadovas ir pavaduotojas. Atranką vedantis žmogus jų nemato.', sentNote: 'Anketa jau pateikta. Pakeitimai įsigalios tik paspaudus „Pateikti anketą“ paskutinėje dalyje.',
    last: 'Patikrinkite ir pateikite', lack: 'Dar reikia atsakyti arba pataisyti:', ready: 'Atsakyti visi būtini klausimai.', agree: 'Patvirtinu', send: 'Pateikti anketą', needAgree: 'Kad pateiktumėte, pažymėkite patvirtinimą.', sent: 'Anketa pateikta',
  },
  set: {
    prep: 'Ką pasiruošti prieš pildant (mato kandidatas)', when: 'Kada rodyti klausimą', always: 'Visada', whenIs: 'Kai „{q}“ atsakyta „{v}“',
    title: 'Nario anketa', text: 'Klausimai, kuriuos kandidatas atsako savo puslapyje. Sveikatos dalių atsakymus mato tik turintys teisę „Narių sveikata“.', stage: 'Nuo kurio etapo pildoma', off: 'Anketos neprašoma', consent: 'Patvirtinimas, kurį pažymi kandidatas', part: 'Dalies pavadinimas', health: 'Sveikatos duomenys', questions: 'Klausimai: {n}', addPart: 'Pridėti dalį', addQuestion: 'Pridėti klausimą',
    label: 'Klausimas', note: 'Paaiškinimas', type: 'Atsakymo rūšis', types: { text: 'Trumpas tekstas', long: 'Ilgas tekstas', date: 'Data', number: 'Skaičius', select: 'Vienas iš sąrašo', multi: 'Keli iš sąrašo' }, options: 'Galimi atsakymai, po vieną eilutėje', must: 'Būtina', map: 'Tapus nariu įrašoma į kortelę kaip', noMap: 'Lieka tik anketoje', stageBusy: 'Nuo šio etapo pildoma nario anketa. Pirmiausia parinkite jai kitą etapą.',
  },
} });
Object.assign(window.TEKSTAI.lt.errors, {
  too_long: 'Atsakymas per ilgas.', bad_date: 'Patikrinkite datą.', bad_number: 'Įrašykite skaičių, pavyzdžiui, 180.', form_lack: 'Atsakykite į visus būtinus klausimus.', no_form: 'Anketa dar nepateikta.', need_field: 'Atsakykite į šį klausimą.',
  bad_form: 'Įrašykite visų anketos dalių ir klausimų pavadinimus, o sąrašams bent vieną galimą atsakymą.', bad_map: 'Tą patį nario kortelės įrašą gali pildyti tik vienas klausimas.',
});
