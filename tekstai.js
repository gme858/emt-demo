/* Visi LEMTis lango tekstai. Kita kalba pridedama kaip dar vienas toks pat rinkinys (pvz., en), kodo keisti nereikia. */
window.TEKSTAI = {
  lt: {
    system: 'LEMTis', systemAbout: 'Lietuvos EMT komandos informacinė sistema',
    modules: {
      proj: ['Projektai', 'Biudžetas, pirkimai, vykdymas'], inv: ['Inventorius', 'Prekės, dėžės, galiojimas, siuntos'], kvs: ['Kontroliuojami vaistai', 'Jų pavadinimai, kiekiai ir vietos inventoriuje'],
      kom: ['Personalas', 'Nariai, pareigos, dokumentai'], mis: ['Misijos', 'Pasirengimas, eiga, ataskaitos'], atr: ['Atranka', 'Kandidatai, jų dokumentai, kelias iki nario'], mok: ['Mokymai', 'Kursai, vaizdo seminarai, kas ką baigė'],
      svk: ['Narių sveikata', 'Kraujo grupė, skiepai, vaistai, alergijos'], rys: ['Ryšiai', 'Kitos komandos ir kontaktai'], bib: ['Bendri dokumentai', 'SOP, tvarkos, formos visai komandai'],
    },
    levels: ['Nemato', 'Mato', 'Keičia', 'Administruoja'],

    /* mokymų kortelė pradžios lange ir kandidato puslapyje */
    train: { title: 'Mokymai', calls: 'Kvietimai į mokymus', callAsk: 'Ar norite dalyvauti? „{name}“, atsakykite iki {date}', callMoved: 'Pasikeitė data arba vieta, patvirtinkite: „{name}“', callGo: 'Vykstate į mokymus „{name}“, pradžia {date}', due: 'Iki {date} baikite „{name}“', late: 'Terminas praėjo {date}: „{name}“', renew: 'Nebegalioja nuo {date}, baikite iš naujo: „{name}“', reminded: 'Instruktorius primena.', back: 'Pažymėjimas grąžintas, prisekite kitą: „{name}“', fine: 'Privalomus kursus baigėte', free: 'Kursai, kuriuos galite peržiūrėti' },

    /* kalba */
    demo: { note: 'Duomenys pramanyti, tikrų čia neveskite.', tools: 'Testavimo įrankiai' },
    lang: { menu: 'Kalba', title: 'Užrašų kalba', note: 'Galioja tik Jums, visuose Jūsų įrenginiuose.', env: 'Kaip aplinkoje', content: 'Verčiami sistemos užrašai. Žmonių įrašytas turinys lieka ta kalba, kuria parašytas.',
      team: 'Aplinkos kalba', teamNote: 'Ją mato visi, kas nepasirinko savo kalbos.', change: 'Keisti kalbą', is: 'Kalba: {lang}' },

    /* prisijungimas */
    username: 'Vartotojo vardas', password: 'Slaptažodis', signIn: 'Prisijungti', signOut: 'Atsijungti', back: 'Grįžti',
    accountHelp: 'Paskyrą sukuria administratorius. Pamiršus slaptažodį, naują taip pat suteikia administratorius.',
    fillLogin: 'Įrašykite vartotojo vardą ir slaptažodį.',
    firstTitle: 'Susikurkite savo slaptažodį', firstText: 'Sveiki, {name}. Laikiną slaptažodį pakeiskite savo.',
    newPassword: 'Naujas slaptažodis (bent 10 simbolių)', repeat: 'Pakartokite', pwShort: 'Slaptažodis turi būti bent 10 simbolių.', pwDiffer: 'Slaptažodžiai nesutampa.', pwDone: 'Slaptažodis pakeistas',
    codeTitle: 'Patvirtinkite, kad tai Jūs', codeText: 'Įveskite 6 skaitmenų kodą iš telefono programėlės.', code: '6 skaitmenų kodas', confirm: 'Patvirtinti',
    codeWhy: 'Asmens dokumentai ir anketos atidaromi tik įvedus kodą. Kitas 10 minučių jo nebeprašysime.',
    codeLost: 'Neturite telefono? Kitas sistemos administratorius gali atstatyti Jūsų kodą.',
    enrollTitle: 'Susiekite savo telefoną', enrollText: 'Galite keisti kitų žmonių teises arba matyti jų dokumentus, todėl prisijungiant reikės ir kodo iš telefono. Tai padaroma vieną kartą.',
    enroll1: 'Telefone įsidiekite kodų programėlę, pvz., „Google Authenticator“ arba „Microsoft Authenticator“.',
    enroll2: 'Programėlėje pasirinkite „Pridėti paskyrą“ ir nuskaitykite šį kodą.', enrollKey: 'Negalite nuskaityti? Įrašykite raktą ranka:',
    enroll3: 'Įrašykite 6 skaitmenis, kuriuos rodo programėlė.', qrAlt: 'QR kodas telefono programėlei',
    setupTitle: 'Pirmasis administratorius', setupText: 'Šis langas veikia vieną kartą. Kitas paskyras kursite administravimo lange.', setupCode: 'Vienkartinis kodas', fullName: 'Vardas ir pavardė', create: 'Sukurti',
    offTitle: 'Prieiga išjungta', offText: 'Jei prieigos reikia, kreipkitės į sistemos administratorių.',

    /* bendra */
    apps: 'Aplikacijos', home: 'Pradžia', work: 'Mano darbai', admin: 'Administravimas', changePw: 'Keisti slaptažodį', save: 'Išsaugoti', cancel: 'Atšaukti', done: 'Baigta', loading: 'Kraunama…', retry: 'Bandyti dar kartą',
    trips: { title: 'Aktyvios misijos', leave: '{name}: išvykimas {at}', soon: '{name}: išvykimo laikas dar nenurodytas', going: '{name}', lack: 'trūksta dokumentų: {n}' },
    mine: { title: 'Mano pažymėjimas', none: 'Pažymėjimas dar neišduotas', noneText: 'Kai komandos administratorius jį išduos, čia matysite abi puses.', soon: 'dar neišduotas', valid: 'Galioja iki {date}', over: 'Nebegalioja, galiojo iki {date}', front: 'Priekinė pusė', back: 'Nugarinė pusė' },
    yourApps: 'Jūsų aplikacijos', yourMissions: 'Mano misijos', missionDocs: 'Atidaryti dokumentus', onlyYours: 'Rodomos tik tos aplikacijos, kuriomis Jums leista naudotis.', building: 'Dar kuriama',
    noApps: 'Jums dar nesuteikta prieiga prie jokios aplikacijos. Kreipkitės į sistemos administratorių.',
    adminAbout: 'Žmonės, teisės, pakeitimų žurnalas', allModules: 'Visi moduliai', onlyModules: 'Tik: {list}',
    canAdmin: 'Administruojate', canSee: 'Matote', canEdit: 'Matote ir keičiate', canSome: 'Matote: {see}', canSeeAllEdit: 'Matote viską, keičiate: {edit}', canOnlyEdit: 'Matote ir keičiate: {edit}', canSeeEdit: 'Matote: {see}. Keičiate: {edit}',
    waiting: 'Laukia Jūsų', waitingCount: 'Pranešimų: {n}', waitingChecks: 'Reikia patikrinti: {n}',
    workTitle: 'Kas laukia Jūsų', workText: 'Čia susirenka patvirtinimai, užduotys ir pranešimai iš visų aplikacijų.',
    approvals: 'Laukia mano sprendimo', approvalsNone: 'Šiuo metu niekas nelaukia.', workCheck: 'Patikrinkite: {list}', workForm: 'pilna nario anketa', workProofs: 'kurso baigimo pažymėjimai ({n})', workSince: 'laukia nuo {date}', workOpen: 'Tikrinti', workOpenOf: 'Tikrinti: {name}', workFailed: 'Nepavyko sužinoti, kas laukia. Atnaujinkite puslapį.', talks: 'Pokalbiai su kandidatais', talkPlan: 'Nuspręskite, ar pokalbis bus, ir suplanuokite jo laiką.', talkMissed: 'Pokalbis neįvyko. Suplanuokite kitą laiką.', talkDue: 'Įrašykite pokalbio rezultatą.', talkAt: 'Pokalbis {at}', talkRemote: 'nuotoliu', talkOpen: 'Atidaryti', waitingTalks: 'Pokalbių: {n}', waitingGroups: 'mokymų grupių darbai: {n}', callCheck: 'Svečias pasiūlė mokymus. Patikrinkite ir paskelbkite arba grąžinkite.', callPick: 'Atsakymų laikas baigėsi. Atrinkite, kas vyksta, ir praneškite nariams.', callDone: 'Mokymai įvyko. Pažymėkite, kas dalyvavo.', waitingCalls: 'kvietimų į mokymus: {n}', callsWork: 'Kvietimai į mokymus', groups: 'Mokymų grupės', groupDue: 'Mokymai įvyko. Pažymėkite, kas juos baigė.', groupWait: 'Mokymų grupės laukia kandidatų: {n}', groupMake: 'Sudarykite jiems grupę.', tasks: 'Mano užduotys', incidentOf: 'Neužbaigtas incidentas', complaintOf: 'Neištirtas skundas {no}', incidentAt: 'Įvyko {at}', incidentOpen: 'Atidaryti', tasksNone: 'Jums paskirtų misijos darbų nėra.', taskDue: 'Atlikti iki {date}', taskLate: 'Vėluoja, iki {date}', taskOpen: 'Misija', taskOpenOf: 'Atidaryti misiją: {name}', waitingTasks: 'Užduočių: {n}',
    reads: 'Susipažinkite su dokumentais', readDue: '{name}, iki {date}', readLate: '{name}, terminas buvo {date}', readBy: 'Susipažinti iki {date}', readWas: 'Terminas buvo {date}', readMore: 'ir dar {n}', readOpen: 'Skaityti',
    notices: 'Pranešimai', noticesNone: 'Naujų pranešimų nėra.', ownChange: '{who} pakeitė savo paties teises', viewLimit: 'Neįprastai daug atidarytų dokumentų: {who}', ok: 'Susipažinau',

    /* modulių jungikliai; parts – misijos dalys, kurias galima išjungti atskirai */
    parts: { kli: ['Klinika', 'Pacientų registracija, eilė, rūšiavimas'], vyk: ['Vykimas ir atvykimas', 'Kelionė, krepšiai, darbai atvykus'], dok: ['Misijos dokumentai', 'Misijos aplankai ir failai'] },
    switches: {
      title: 'Moduliai', note: 'Išjungto modulio komandoje nemato niekas, taip pat ir administratoriai. Duomenys ir teisės neištrinami: įjungus viskas grįžta, kaip buvo.', none: 'Šioje aplinkoje modulių jungti dar negalima.',
      off: 'Išjungtas', partOff: 'Išjungta', offBy: 'Išjungė {by}, {at}.', turnOff: 'Išjungti', turnOn: 'Įjungti', turnOffOf: 'Išjungti: {name}', turnOnOf: 'Įjungti: {name}',
      stopOff: 'Pirmiausia išjunkite: {list}. Be šio modulio jie neveikia.', stopOn: 'Pirmiausia įjunkite: {list}.', atBase: 'Misija susieta su misijos serveriu. Išjungti bus galima, kai ji bus grąžinta arba serveris pažymėtas prarastu.',
      with: { mis: 'Kartu išsijungia Klinika, Vykimas ir atvykimas bei Misijos dokumentai.', kom: 'Kartu išsijungia nario pažymėjimai ir narių sveikatos duomenys.', inv: 'Kartu išsijungia kontroliuojamų vaistų sąrašas.', atr: 'Kandidatai nebegalės atidaryti savo puslapio, neveiks ir išsiųstos nuorodos.', mok: 'Nariai ir kandidatai nebematys savo kursų.' },
      people: 'Teisę turi žmonių: {n}.', use: { mis: 'Nebaigtų misijų ir pratybų: {n}.', kli: 'Neišvykusių pacientų: {n}.', vyk: 'Neatliktų užduočių: {n}.', dok: 'Įkeltų dokumentų: {n}.', kom: 'Aktyvių narių: {n}.', atr: 'Vykstančių atrankų: {n}.', inv: 'Neužbaigtų siuntų: {n}.', bib: 'Įkeltų dokumentų: {n}.' },
      hidden: 'Išjungti moduliai čia nerodomi: {list}. Jų teisės išsaugotos.',
    },

    /* administravimas */
    tabPeople: 'Žmonės ir teisės', tabLog: 'Veiksmų žurnalas', tabModules: 'Moduliai', tabBoxes: 'Misijos serveriai', people: 'Žmonės', you: '(Jūs)', newPerson: 'Pakviesti žmogų', newPersonHelp: 'Naujas žmogus nemato nieko, kol nesuteikiate teisių.',
    edit: 'Redaguoti', org: 'Organizacija, kuriai atstovauja', noOrg: 'organizacija nenurodyta', viewAs: 'Žiūrėti šio žmogaus akimis', viewAsTitle: 'Ką mato {name}', viewAsText: 'Taip atrodo šio žmogaus pradžios langas. Pats žmogus apie tai nesužino, nieko pakeisti čia negalima.', noAppsHe: 'Šis žmogus nemato jokios aplikacijos.',
    resetPw: 'Naujas slaptažodis', resetCode: 'Atstatyti telefono kodą', turnOff: 'Išjungti prieigą', turnOn: 'Įjungti prieigą', remove: 'Ištrinti paskyrą',
    isOff: 'Prieiga išjungta', tempPw: 'Dar nesusikūrė savo slaptažodžio', adminsSystem: 'Administruoja sistemą', adminsModule: 'Administruoja: {list}', noAdmin: 'Be administratoriaus teisių',
    sys: 'Sistemos administratorius', sysNote: 'Kviečia žmones ir keičia teises visuose moduliuose.', sysSelf: 'Savo administratoriaus teisių atsiimti negalite.',
    sysOne: 'Dabar sistemos administratorius tik vienas. Turi būti bent du, kad vienas galėtų padėti kitam. Paskirkite dar vieną.',
    moduleOnly: 'Matote tik modulį, kurį administruojate. Modulio administratorių skiria sistemos administratorius.',
    asModule: 'Kaip visame modulyje', instantly: 'Pakeitimai įsigalioja iškart ir įrašomi į žurnalą.', saved: 'Išsaugota',
    logTitle: 'Kas, kada ir kam pakeitė teises', logText: 'Įrašų ištrinti negali niekas, net sistemos administratorius.', logNone: 'Pakeitimų dar nebuvo.', older: 'Rodyti senesnius', ownMark: 'savo teisės',
    log: {
      right: '{target}, {module}: {from} → {to}', item_right: '{target}, {item}: {from} → {to}', sys_true: '{target}: paskirtas sistemos administratoriumi', sys_false: '{target}: nebe sistemos administratorius',
      active_true: '{target}: prieiga įjungta', active_false: '{target}: prieiga išjungta', person: '{target}: pakeisti duomenys ({change})', account_created: '{target}: sukurta paskyra', module_true: 'įjungta: {module}', module_false: 'išjungta: {module}', account_deleted: '{target}: ištrinta paskyra',
      password_reset: '{target}: suteiktas naujas laikinas slaptažodis', code_reset: '{target}: atstatytas telefono kodas', view_limit: '{target} pasiekė asmens dokumentų peržiūros ribą. Įsitikinkite, kad tai tikrai šis žmogus, o jei ne, išjunkite jo prieigą', lang: 'aplinkos kalba: {from} → {to}', crew_setup: 'pakeisti Personalo dokumentų reikalavimai', selection_setup: 'pakeisti atrankos etapai arba dokumentų sąrašas',
    },
    boxes: {
      title: 'Misijos serveriai', note: 'Serveriai, kurie misijoje veikia be interneto. Serveriui galima perduoti visą misiją arba tik jos dalį, pavyzdžiui, kliniką. Perduotas dalis keičia tik serveris, čia jas galima tik peržiūrėti.', none: 'Serverių dar nėra.', off: 'Šioje aplinkoje misijos serveriai dar neįjungti.',
      states: { ruosiama: 'Ruošiamas', parengta: 'Parengtas', misijoje: 'Misijoje', grizo: 'Misija grąžinta', prarasta: 'Prarastas' }, spare: 'dirba atsarginis', mission: 'Misija: {name}',
      ready: 'Parengtas: serveris pats atsinaujina, misija dar keičiama čia. Naujausi duomenys serveryje {at}.', fresh: 'Komandos duomenys serveryje atnaujinti {at}.',
      syncLast: 'Paskutiniai pakeitimai {at}:', syncAll: 'Ankstesni', syncMore: 'Rodyti daugiau', syncFirst: 'įrašyta visa misija', dirs: { is_dezes: 'iš serverio', i_deze: 'į serverį' },
      /* rūšis: [pavadinimas, lentelės]; žurnalo įrašai atskirai nerodomi, nes jie lydi kitus pakeitimus */
      kinds: { patients: ['nauji pacientai', ['patients']], visits: ['pacientų kortelės', ['clinic_visits']], mission: ['misijos duomenys', ['missions', 'module_items']], rotations: ['rotacijos', ['rotations']], answers: ['narių atsakymai', ['rotation_answers']], roster: ['komandos sudarymas', ['team_sheets', 'team_picks', 'team_changes', 'rotation_locks']],
        notices: ['pranešimai', ['callouts', 'team_notices']], clinic: ['klinikos pareigos', ['clinics', 'clinic_staff']], outings: ['išvykos ir budėjimas', ['outings', 'outing_people', 'outing_rules', 'mission_duty']], away: ['trumpi išėjimai', ['away', 'away_rules']], jobs: ['užduotys', ['mission_jobs', 'mission_job_marks']], events: ['įvykių registras', ['mission_events']], incidents: ['incidentai', ['mission_incidents', 'mission_incident_notes']], crew: ['nariai', ['crew']], docs: ['dokumentų galiojimas', ['docs']], people: ['paskyros ir teisės', ['people']], stock: ['įrangos patikra', ['stock']], fields: ['kortelės laukai', ['templates']], comp: ['standartinė sudėtis', ['comp']], log: ['žurnalas', ['mission_log', 'clinic_log', 'outing_events', 'mission_event_old']] },
      waitingFor: 'Laukia, kol serveryje bus įvestas kodas. Paruoštas {at}.', seen: 'Paskutinį kartą atsiliepė {at}.', quiet: 'Neatsiliepia ilgiau nei 10 min.', quietNote: 'Dažniausiai tai reiškia, kad bazėje nėra interneto. Serveris gali veikti toliau.',
      synced: 'Viskas išsiųsta.', waiting: 'Dar neišsiųsta įrašų: {n}.', patients: 'Pacientų: {n}.', back: 'Grąžinta {at}, duomenys sutapo.', lostAt: 'Pažymėtas prarastu {at}. Paskutinį kartą atsiliepė: {seen}.', never: 'niekada',
      oldKit: 'Serveris įdiegtas su ankstesne versija, todėl perduoti ir grąžinti mygtukais dar negalima.', leftBy: 'Perdavė {by}.', backBy: 'Grąžino {by}.',
      add: 'Paruošti serverį', addTitle: 'Naujas misijos serveris', cards: 'DEMO aplinkoje iš serverio į debesį keliauja ir pacientų kortelės, todėl įveskite tik pramanytus pacientus.', name: 'Serverio pavadinimas', pick: 'Misija', pickOne: 'Pasirinkite misiją', noMissions: 'Nėra misijos, kurią būtų galima perduoti.', make: 'Gauti kodą', bad: 'Įrašykite pavadinimą ir pasirinkite misiją.',
      codeTitle: 'Serverio kodas', codeText: 'Kodas rodomas tik dabar. Įveskite jį serveryje, kai jis paprašys (./lemtis.sh paimti). Nuo tada serveris pats atsinaujina, o misiją perima tik išvykstant, paspaudus „Perduoti misijos serveriui“. Kas turi šį kodą, gali paimti misijos duomenis.', lost: 'Pažymėti prarastu', drop: 'Atsieti serverį', held: 'Serveryje keičiama: {parts}.',
    },
    /* juosta misijos languose: iš kur ir kurio laiko duomenys */
    baze: {
      here: 'Misijos serveris „{name}“.', single: 'Serveris veikia atskirai, su debesimi nesusietas.', ready: 'Misija dar keičiama svetainėje. Čia ją galima tik peržiūrėti.', got: 'Duomenys iš Lietuvos: {at}.', sent: 'Į Lietuvą išsiųsta: {at}.', waiting: 'Laukia siuntimo: {n}.',
      off: 'Ryšio su debesimi nėra. Bazės duomenys naujausi, o iš Lietuvos gauti {at}.', replaced: 'Darbą perėmė atsarginis serveris. Šiame dirbti nebegalima.',
      cloud: 'Misija bazėje, čia ji tik rodoma.', at: 'Bazės duomenys: {at}.', cloudOff: 'Bazė neatsiliepia. Rodomi {at} duomenys, naujesnių gali būti bazėje.', more: 'Bazėje dar neišsiųsta įrašų: {n}.',
      cloudReady: 'Serveris „{name}“ parengtas. Kol misija neperduota, ji keičiama čia.', returning: 'Grąžinama: {parts}. Laukiama debesies patvirtinimo, kol kas keisti negalima.',
      /* misijos dalys: pavadinimas ir kas į ją įeina */
      parts: { mis: ['Administravimas', 'Misijos duomenys ir eiga, rotacijos, komandos sudarymas'], vei: ['Veikla vietoje', 'Išvykos ir budėjimas, trumpi išėjimai, užduotys, įvykių registras ir incidentai'], kli: ['Klinika', 'Pacientų kortelės, klinikos pareigos, dienos ataskaita'] },
      pick: { take: 'Ką perduoti serveriui', give: 'Ką grąžinti į debesį', alone: 'Ką pradėti keisti čia' }, chosen: 'Pasirinkta: {parts}.',
      cloudPart: 'Ši dalis keičiama misijos serveryje, čia ji tik rodoma.', cloudSome: 'Misijos serveryje keičiama: {parts}. Čia keičiama: {rest}.', hereSome: 'Čia keičiama: {parts}. Kita keičiama svetainėje.', readPart: 'Ši dalis keičiama svetainėje. Čia ją galima tik peržiūrėti.',
      soon: 'Išvykimas {date}, o misija serveriui „{name}“ dar neperduota. Perduokite, kol yra ryšys, kad bazėje galėtumėte dirbti be interneto.',
      offReady: 'Ryšio su debesimi nėra, o misija serveriui neperduota, todėl čia ji tik rodoma. Duomenys gauti {at}. Misijos vadovas gali pradėti dirbti be ryšio.', offPart: 'Ryšio su debesimi nėra, o ši dalis serveriui neperduota, todėl ji tik rodoma. Duomenys gauti {at}. Misijos vadovas gali pradėti dirbti be ryšio.',
      started: 'Dirbama be ryšio: {parts}. Pradėjo {by}, {at}. Grįžus ryšiui serveris susijungs su debesimi pats.', cut: 'Šis serveris nuo misijos atsietas arba pažymėtas prarastu. Nauji įrašai į debesį nebekeliauja, kreipkitės į IT.',
      clash: 'Dingus ryšiui tos pačios dalys keistos ir serveryje, ir svetainėje: {parts}. Reikia Jūsų sprendimo. Serveryje dirbti galima toliau, svetainėje šios dalys užrakintos.', clashWait: 'Dingus ryšiui ši dalis keista ir serveryje, ir svetainėje: {parts}. Laukiama misijos vadovo sprendimo.',
      clashTitle: '{part}: keista abiejose pusėse', clashText: 'Be ryšio dalį „{part}“ serveryje pradėjo keisti {by}, {at}. Nuo tada serveryje pakeista įrašų: {mine}, svetainėje: {theirs}.', clashMore: 'Ir dar įrašų: {n}.', ops: { N: 'naujas', W: 'pakeistas', D: 'ištrintas' }, mineOp: 'serveryje {op}', theirsOp: 'svetainėje {op}',
      keep: 'Kurį variantą palikti ten, kur tas pats įrašas pakeistas abiejose pusėse ({n})?', keeps: { serveris: 'Palikti serverio variantą', debesis: 'Palikti svetainės variantą' }, keepNote: 'Visi kiti abiejų pusių pakeitimai ir nauji įrašai lieka. Nepasirinktas variantas neištrinamas, jis išsaugomas atskirai.', merge: 'Tas pats įrašas niekur nepakeistas dviejose pusėse, todėl išliks viskas. Patvirtinus abiejų pusių įrašai bus sujungti.',
      alone: 'Pradėti be ryšio', decide: 'Peržiūrėti ir nuspręsti', decided: 'Taip, sujungti', wantKeep: 'Sprendimas priimtas ({by}). Serveris įrašus sujungs, kai susisieks, paprastai per 1–2 min.',
      take: 'Perduoti misijos serveriui', give: 'Grąžinti į debesį', undo: 'Atšaukti', wantTake: 'Prašoma perduoti misijos serveriui: {parts} ({by}). Serveris tai atliks, kai susisieks, paprastai per 1–2 min.', wantGive: 'Prašoma grąžinti į debesį: {parts} ({by}). Serveris tai atliks, kai susisieks, paprastai per 1–2 min.',
      notSame: 'Grąžinti nepavyko: misijos serverio ir debesies duomenys nesutampa. Dalys lieka serveryje, kreipkitės į IT.',
      now: 'ką tik', min: 'prieš {n} min.', hours: 'prieš {n} val. ({when})', never: 'dar negauta',
    },
    logName: 'vardas „{from}“ → „{to}“', logOrg: 'organizacija „{from}“ → „{to}“', empty: 'nenurodyta',

    handTitle: 'Perduokite prisijungimo duomenis', handText: '{name} prisijungs šiais duomenimis ir iškart susikurs savo slaptažodį. Vėliau laikino slaptažodžio čia nebematysite.', handBody: '{url}\nVartotojo vardas: {user}\nLaikinas slaptažodis: {pw}', copy: 'Kopijuoti', copied: 'Nukopijuota', copyFail: 'Pažymėkite ir nukopijuokite tekstą',

    /* patvirtinimai */
    critical: 'Kritinis veiksmas, {n} patvirtinimas iš 2', again: 'Patvirtinkite dar kartą', typeWord: 'Kad patvirtintumėte antrą kartą, įrašykite', word: 'TIKRAI', go: 'Tęsti',
    ask: {
      teamLang: ['Ar tikrai keisti aplinkos kalbą?', 'Nauja kalba: {lang}. Užrašus ja matys visi komandos žmonės, kurie nepasirinko savo kalbos.', 'Taip, keisti'],
      switchOff: ['Ar tikrai išjungti „{name}“?', 'To iškart nebematys niekas komandoje. {now} Duomenys ir teisės liks, įjungus viskas grįš.', 'Taip, išjungti'],
      switchOn: ['Ar tikrai įjungti „{name}“?', 'Tai vėl matys visi, kuriems suteikta teisė, su ankstesniais duomenimis.', 'Taip, įjungti'],
      sysOn: ['Ar tikrai skirti sistemos administratoriumi?', '{name} galės kviesti žmones ir keisti teises visuose moduliuose, taip pat ir Jūsų. Prisijungiant reikės kodo iš telefono.', 'Taip, skirti'],
      boxLost: ['Ar tikrai pažymėti serverį prarastu?', '„{name}“, misija „{mission}“. Serverio kodas nustos galioti ir jis nieko nebeatsiųs. Dar neišsiųsti įrašai liks tik jame ir jo kopijose. Misiją vėl bus galima keisti čia.', 'Taip, serveris prarastas'],
      boxTake: ['Ar tikrai perduoti misijos serveriui?', 'Misijos „{mission}“ pažymėtas dalis nuo tada keis tik serveris „{name}“, ir be interneto. Svetainėje jas bus galima tik peržiūrėti, kol negrąžinsite. Kitos dalys lieka keičiamos svetainėje.', 'Taip, perduoti'],
      boxAlone: ['Ar tikrai pradėti be ryšio?', 'Pažymėtas misijos „{mission}“ dalis bus galima keisti šiame serveryje. Jei tuo pačiu metu jas kas nors keis svetainėje, grįžus ryšiui reikės nuspręsti, kurį variantą palikti. Jei galite, paskambinkite ir susitarkite, kad svetainėje jų niekas nekeistų.', 'Taip, pradėti be ryšio'],
      boxDrop: ['Ar tikrai atsieti serverį?', '„{name}“, misija „{mission}“. Viskas iš jo jau grąžinta. Serverio kodas nustos galioti, ir jam ką nors perduoti galėsite tik su nauju kodu.', 'Taip, atsieti'],
      boxGive: ['Ar tikrai grąžinti į debesį?', 'Misijos „{mission}“ pažymėtas dalis vėl bus galima keisti svetainėje, o serveryje „{name}“ jos užsirakins. Grąžinama tik tada, kai visi duomenys sutampa. Vėliau tam pačiam serveriui galėsite perduoti iš naujo.', 'Taip, grąžinti'],
      sysOff: ['Ar tikrai atimti sistemos administratoriaus teises?', '{name} nebegalės kviesti žmonių ir keisti teisių.', 'Taip, atimti teises'],
      modOn: ['Ar tikrai skirti modulio administratoriumi?', '{name} galės viską keisti modulyje „{module}“ ir suteikti jo teises kitiems. Prisijungiant reikės kodo iš telefono.', 'Taip, skirti'],
      modOff: ['Ar tikrai atimti modulio administratoriaus teises?', '{name} nebeadministruos modulio „{module}“. Nauja teisė: {level}.', 'Taip, atimti teises'],
      off: ['Ar tikrai išjungti prieigą?', '{name} iškart nebematys jokių duomenų. Teisės ir įrašai išliks.', 'Taip, išjungti prieigą'],
      on: ['Ar tikrai įjungti prieigą?', '{name} vėl galės naudotis sistema su ankstesnėmis teisėmis.', 'Taip, įjungti'],
      pw: ['Sukurti naują slaptažodį?', '{name} galės prisijungti tik nauju laikinu slaptažodžiu. Senasis nustos galioti.', 'Sukurti'],
      code: ['Atstatyti telefono kodą?', '{name} kitą kartą prisijungiant turės iš naujo susieti telefoną. Pirmiausia įsitikinkite, kad to prašo pats žmogus.', 'Atstatyti'],
      del: ['Ar tikrai ištrinti paskyrą?', '{name} nebegalės prisijungti. Įrašai ir žurnalas liks, bet paskyros atkurti nebus galima. Jei žmogus gali grįžti, geriau išjunkite prieigą.', 'Taip, ištrinti paskyrą'],
    },

    /* misijos */
    mis: {
      folders: { title: 'Kokie aplankai bus sukurti', note: 'Nuimkite varnelę nuo nereikalingų arba pridėkite savų. Vėliau viską galės keisti misijos vadovas.', next: 'Toliau: aplankai', back: 'Grįžti', add: 'Naujas aplankas', addIn: 'Pridėti poaplankį: {name}', name: 'Naujo aplanko pavadinimas', needName: 'Įrašykite naujo aplanko pavadinimą arba nuimkite varnelę.', count: 'Pasirinkta aplankų: {n}',
        level: 'Ką gali misijos nariai', like: 'Kaip aukščiau', levels: ['Nemato', 'Mato', 'Mato ir papildo', 'Taiso visus', 'Taiso ir trina visus'], levelNote: 'Šalia aplanko nurodyta, ką jame gali visi misijos nariai. Galintys keisti misiją visada mato ir tvarko viską.', remember: 'Siūlyti šią struktūrą ir kitoms misijoms', rememberNote: 'Kitą kartą aplankai ir teisės jau bus tokie.' },
      title: 'Misijos', create: 'Nauja misija', none: 'Misijų dar nėra.', noneAdmin: 'Misijų dar nėra. Pirmą sukursite mygtuku „Nauja misija“.', noneSee: 'Naują misiją sukuria Misijų modulio administratorius.', all: 'Visos misijos', gone: 'Šios misijos nebėra arba jos nematote.',
      kind: 'Kas tai', kinds: { misija: 'Misija', pratybos: 'Pratybos' }, kindNote: 'Vėliau pakeisti negalėsite.', drill: 'PRATYBOS', drillNote: 'Tai ne tikra misija.',
      name: 'Pavadinimas', country: 'Šalis', place: 'Vieta (jei žinoma)', notified: 'Kada gauta žinia', situation: 'Kas įvyko (trumpai)', about: 'Apie misiją', noPlace: 'dar nežinoma', noSituation: 'Neaprašyta',
      stage: 'Etapas', stageOf: '{n} etapas iš {all}: {name}', now: 'Dabar', changeStage: 'Keisti etapą', pickStage: 'Į kurį etapą pereinama?', next: 'kitas', next2: 'Toliau', building: 'Šio etapo darbai ir sąrašai dar kuriami.',
      sure: 'Ar tikrai keisti etapą?', sureText: '„{name}“: iš etapo „{from}“ į „{to}“. Tai matys visi, kas mato šią misiją.', sureSkip: 'Praleidžiami etapai: {list}.', sureBack: 'Grįžtama į ankstesnį etapą.', yes: 'Taip, keisti etapą', stageDone: 'Etapas pakeistas',
      stages: {
        pranesimas: ['Pranešimas ir sprendimas', 'Gauta žinia, tikslinama padėtis, sprendžiama, ar vykti.'],
        mobilizacija: ['Mobilizacija', 'Iškvietimas, komandos sudėtis, dokumentai, įranga.'],
        vykimas: ['Vykimas', 'Kelionė, sienos kirtimas, muitinė, kroviniai.'],
        atvykimas: ['Atvykimas', 'Registracija, licencijos, užduoties vieta, bazės įrengimas.'],
        veikla: ['Veikla vietoje', 'Klinika, dalies komandos išvykos į užduotis, dienos darbai, ataskaitos, saugumas.'],
        perdavimas: ['Perdavimas ir pasitraukimas', 'Perdavimas vietos tarnyboms, baigiamoji ataskaita.'],
        grizimas: ['Grįžimas', 'Kelionė namo, įrangos sutikrinimas, žmonių priežiūra.'],
        po: ['Po misijos', 'Išlaidos, kompensavimas, pamokos, atsargų papildymas.'],
      },
      partGroups: { administravimas: 'Administravimas', veikla: 'Veikla vietoje', klinika: 'Klinikos veikla', logistika: 'Logistika' }, partList: { planai: ['Vietų planai', 'Operacijų bazė ir klinika: išdėstymas, elektra, vanduo, sauga, evakuacija, ženklai'], uzduotys: ['Užduotys', 'Kas ką turi padaryti ir iki kada, kasdieniai darbai'], registras: ['Įvykių registras', 'Laiškai, skambučiai, vizitai, susitikimų užrašai, incidentai'], blaivumas: ['Blaivumo patikra', 'Kiek narių patikrinta, pažeidimai ir jų ataskaitos'], skundai: ['Pacientų skundai', 'Skundo forma, tyrimas, skundų žurnalas'], isvykos: ['Išvykos į užduotis', 'Kas išvykęs ar trumpam išėjęs, kada grįš, kas budi ir kas vėluoja'], rotacijos: ['Rotacijos', 'Kas gali vykti, komandos sudėtis, žmonių parinkimas ir tvirtinimas'], dokumentai: ['Dokumentai', 'Misijos aplankai, failai ir teisės juos matyti ar taisyti'], klinika: ['Klinika', 'Pacientų registracija, eilė, rūšiavimas, dienos ataskaita'], inventorius: ['Krovinys', 'Dėžės, padėklai, siuntos, krovinio sąrašas'], vykimas: ['Vykimas ir atvykimas', 'Kelionė, krepšiai, ką pasiimti, dokumentai, darbai atvykus'] },
      lead: 'Misijos vadovas', noLead: 'neįrašytas', setLead: 'Keisti vadovą', addLead: 'Įrašyti vadovą', leadNote: 'Vadovas leidžia keisti jau išvykusios rotacijos sudėtį. Sąraše yra tik tie, kas gali keisti šią misiją.', leadNone: 'Vadovas neįrašytas', leadSure: 'Ar tikrai keisti misijos vadovą?', leadSureText: 'Dabar vadovas: {from}. Naujas vadovas: {to}.', leadYes: 'Taip, keisti',
      rots: { title: 'Rotacijos', back: 'Į misiją „{name}“', open: 'Atidaryti', forming: 'formuojama, parinkta {n} iš {all}', empty: 'dar neformuojama', sent: 'laukia patvirtinimo, žmonių: {n}', approved: 'patvirtinta, žmonių: {n}', gone: 'išvyko {date}, žmonių: {n}', asks: 'laukia vadovo leidimo: {n}', noLead: 'Misijos vadovas neįrašytas. Kol jo nėra, išvykusios rotacijos sudėties pakeisti negalima.' },
      close: { title: 'Misijos uždarymas', how: 'Misija baigta {date}. Kai viskas sutvarkyta, ją uždarykite: duomenys liks matomi, bet jų nebebus galima keisti. Į archyvą misija pereis {archive}, ne anksčiau kaip po 90 dienų nuo pabaigos.', later: 'Uždaro misijos vadovas arba Misijų administratorius.', atBase: 'Misija perduota misijos serveriui. Uždaryti bus galima, kai ji bus grąžinta.',
        open: 'Dar nebaigta', opens: { patients: 'klinikoje dar yra pacientų: {n}', changes: 'laukia vadovo sprendimo dėl rotacijos: {n}', tasks: 'neatliktų vykimo darbų: {n}', jobs: 'neatliktų misijos užduočių: {n}', incidents: 'neužbaigtų incidentų: {n}', complaints: 'skundų be išvados: {n}', ships: 'neužbaigtų siuntų: {n}' }, openNote: 'Uždaryti galima, bet vėliau šių darbų misijoje užbaigti nepavyks. Siuntas inventoriuje tvarkyti galėsite.', none: 'Nebaigtų darbų nerasta.',
        go: 'Uždaryti misiją', note: 'Pastaba (nebūtina)', next: 'Toliau', sure: 'Ar tikrai uždaryti misiją?', sureText: '„{name}“ duomenų nebegalės keisti niekas, kol misija nebus vėl atidaryta.', yes: 'Taip, uždaryti', done: 'Misija uždaryta',
        closed: 'Misija uždaryta', archived: 'Misija archyve', by: 'Uždarė {name}, {at}.', until: 'Duomenys tik skaitomi. Į archyvą pereis {archive}.', kept: 'Duomenys tik skaitomi ir netrinami. Archyve nuo {archive}.',
        reopen: 'Vėl atidaryti', reopenText: 'Atidarius misijos duomenis vėl bus galima keisti. Baigus ją reikės uždaryti iš naujo.', reason: 'Kodėl atidaroma', needReason: 'Įrašykite priežastį.', reopenYes: 'Taip, atidaryti', reopened: 'Misija vėl atidaryta',
        tag: 'Uždaryta', archive: 'Archyvas', archiveNone: 'Archyve misijų dar nėra. Čia atsiranda uždarytos misijos, kai nuo jų pabaigos praeina 90 dienų.', archiveNote: 'Uždarytos misijos. Jų duomenys tik skaitomi ir netrinami.', bar: 'Misija uždaryta {at}. Duomenys tik skaitomi.', logs: { closed: 'uždarė misiją', reopened: 'vėl atidarė misiją' } },
      log: 'Misijos žurnalas', logNote: 'Kas ir kada pakeitė, Lietuvos laiku. Įrašų ištrinti negali niekas.',
      roles: { vadovas: 'Komandos vadovas', pavaduotojas: 'Vadovo pavaduotojas', med_vadovas: 'Medicinos vadovas', log_vadovas: 'Logistikos vadovas', rysiai: 'Ryšių karininkas', saugumas: 'Saugumo karininkas', gydytojas: 'Gydytojas', slaugytojas: 'Slaugytojas', paramedikas: 'Paramedikas', logistas: 'Logistas', wash: 'Logistas (WASH)', med_logistas: 'Medicinos logistas' },
      groups: { valdymo: 'Valdymo grupė', klinikine: 'Klinikinė grupė', logistikos: 'Logistikos grupė', kita: 'Kitos pareigos' },
      requested: 'Kada gautas pagalbos prašymas', requestedNote: 'Lietuvos laiku. Nuo jo skaičiuojamos 72 val. pagalbai pradėti.', deadline: 'Pagalbą pradėti teikti iki {date} Lietuvos laiku (72 val. nuo prašymo).', left: 'Liko {n} val.', late: 'Terminas praėjo.',
      deadlineHere: 'Misijos vietos laiku: {date}.', tz: 'Misijos vietos laiko juosta', pickZone: 'Pasirinkite', tzNote: 'Pagal ją rodomas vietos laikas ir prasideda klinikos diena.', tzMany: 'Šioje šalyje yra kelios laiko juostos. Pasirinkite tą, kurioje dirbs komanda.',
      clocks: {
        title: 'Laikrodžiai', here: 'Misijos vieta: {name}', names: { 'Europe/Vilnius': 'Lietuva', 'Europe/Brussels': 'Briuselis (ERCC)' }, gap: '{n} val. nuo Lietuvos', same: 'kaip Lietuvoje',
        note: 'Misijos vietos laikas ({name}) rodomas visada, jis keičiamas redaguojant misiją. Čia pasirinkite kitus laikrodžius, juos matys visi, kas mato šią misiją.', one: 'Laikrodis', add: 'Pridėti laikrodį', remove: 'Pašalinti', many: 'Galima pridėti iki 6 laikrodžių.',
      },
      comp: {
        title: 'Komandos sudėtis', note: 'Pradžioje siūloma standartinė sudėtis. Ją galima laisvai keisti, žmonių skaičius neribojamas.', team: 'Standartinė sudėtis', teamNote: 'Siūloma kiekvienai naujai misijai ir pratyboms. Jau sukurtų nekeičia.', total: 'Iš viso žmonių: {n}', none: 'Sudėtis dar nenurodyta.',
        add: 'Pridėti kitas pareigas', name: 'Pareigos', n: 'Žmonių', low: 'Mažiau, nei reikalauja įsakymas V-933: {list}.', lowOne: '{name} {n}, reikia bent {min}', all: 'iš viso',
      },
      ready: {
        title: 'Parengtis', about: 'Ar komanda galėtų šiandien išvykti iš Lietuvos į misiją. Tai galioja nuolat, ne vienai misijai.', people: 'Tvarkingi dokumentai', of: '{n} iš {all}', none: 'nėra įrašų',
        need: 'Trūksta: {n}', allOk: 'Viskas tvarkoje', byRole: 'Pagal pareigas', docs: 'Dokumentai ir skiepai', docsNote: 'Tikrinama pagal galiojimo datą. Pasas turi galioti dar bent 6 mėn., kitaip narys vykti negali. Apie besibaigiantį pasą perspėjama likus 12 mėn.', openCrew: 'Tvarkyti Personale', openCard: 'Kortelė', docsHidden: 'Vardus ir dokumentus mato tik turintys teisę moduliui „Personalas“.',
        stockNote: 'Žymima ranka, kol nėra Inventoriaus modulio.', iranga: 'Įranga', atsargos: 'Vaistai ir atsargos', add: 'Pridėti', offTag: 'nebe komandoje',
        kinds: { pasas: 'Pasas', skiepai: 'Skiepai', licencija: 'Medicinos licencija', sveikata: 'Sveikatos pažyma', vaikai: 'QR kodas darbui su vaikais', vairuotojo: 'Vairuotojo pažymėjimas', kontaktai: 'Artimųjų kontaktai', cv: 'CV' },
        states: { nera: 'nepateikta', pasibaiges: 'nebegalioja', atnaujinti: 'reikia atnaujinti', baigiasi: 'galioja iki {date}', trumpas: 'galioja iki {date}, mažiau nei 6 mėn.', laukiama: 'reikės nuo {date}', be_datos: 'nenurodyta, iki kada galioja', gerai: 'gerai' }, item: 'Kas turi būti paruošta', note: 'Pastaba', done: 'Paruošta', remove: 'Pašalinti', removeSure: 'Ar tikrai pašalinti „{name}“?', by: '{by}, {date}',
      },
      poll: {
        title: 'Kas gali vykti', note: 'Klauskite iš karto kelioms rotacijoms. Atsakymą, gautą kitaip, įrašykite patys.', hidden: 'Vardus mato tik galintys keisti šią misiją.', rot: '{n} rotacija', noDates: 'datos nenurodytos', dates: 'Datos', add: 'Pridėti rotaciją', from: 'Nuo', to: 'Iki', can: 'Gali: {n}', canOf: '{name}: {n} iš {all}', canExtra: '{name}: {n}', lack: 'Dar trūksta', full: 'Visoms pareigoms žmonių užtenka.', rest: 'Negali: {no}, nežino: {maybe}, neatsakė: {wait}',
        send: 'Siųsti apklausą', sendDemo: 'Parodomasis siuntimas: niekas iš tikrųjų neišsiunčiama, o atsakymai sugalvojami.', ways: 'Kaip klausti', message: 'Žinutė', sendGo: 'Siųsti parodomąją', sent: 'Parodomoji apklausa paruošta', pickWay: 'Pasirinkite bent vieną būdą ir parašykite žinutę.',
        channels: { sms: 'SMS', pastas: 'El. paštas', skambutis: 'Skambutis, tekstą perskaito balsas', whatsapp: 'WhatsApp (planuojama vėliau)' }, short: { sms: 'SMS', pastas: 'el. paštas', whatsapp: 'WhatsApp', skambutis: 'skambutis', ranka: 'įrašyta ranka' },
        text: '{drill}LEMT: {name}, {country}. Ar galite vykti? {rots}. Atsakykite kiekvienai rotacijai: galiu, negaliu arba dar nežinau.', last: 'Paskutinė apklausa: {date}, {by}. {ways}. Žmonių: {n}.',
        now: 'Apklausos dabar', nowNote: 'Misijos, į kurias dar neišvykta.', nowNone: 'Dabar apklausų nėra. Jos atsiras sukūrus misiją.',
        answers: { gali: 'Gali', nezino: 'Dar nežino', negali: 'Negali' }, wait: 'Neatsakė', noDocs: 'dokumentai netvarkingi', empty: 'Narių dar nėra. Juos pridėsite modulyje „Personalas“.',
      },
      jobsNow: 'Dabar laukia: {n}', eventsNow: 'Šiandien įrašų: {n}', incidentsNow: 'neužbaigtų incidentų: {n}', soberToday: 'Šiandien patikrinta {tested} iš {present}', soberNone: 'šiandien dar neįrašyta', complaintsNow: 'laukia išvados: {n}', outNow: 'Išvykę grupės: {n}', outLate: 'vėluoja: {n}', outHelp: 'prašo pagalbos: {n}', outAsked: 'laukia leidimo: {n}',
      outingLogs: { planned: 'suplanavo išvyką į užduotį, žmonių: {n}', asked: 'paprašė leidimo išvykti į užduotį, žmonių: {n}', allow: 'leido išvyką, žmonių: {n}', refuse: 'neleido išvykos', left: 'pažymėjo, kad grupė išvyko, žmonių: {n}', later: 'pratęsė išvykos grįžimo laiką', help: 'išvykoje paprašė pagalbos', helped: 'pažymėjo, kad išvykai suteikta pagalba', report: 'pranešė, kad grįžo iš išvykos', recall: 'atšaukė išvyką, išvykę žmonės turi grįžti: {n}', recalled: 'patvirtino, kad grįžta iš atšauktos išvykos', returned: 'patvirtino, kad visi grįžo iš išvykos, žmonių: {n}', cancel: 'atšaukė išvyką', rules: 'pakeitė išvykų taisykles' },
      jobLogs: { added: 'skyrė užduotį „{name}“', changed: 'pakeitė užduotį „{name}“', removed: 'išėmė užduotį „{name}“', done: 'atliko užduotį „{name}“', not: 'pažymėjo, kad užduotis neatlikta: „{name}“', open: 'grąžino užduotį į laukiančias: „{name}“', list: 'pridėjo užduočių sąrašą „{name}“', list_off: 'išėmė užduočių sąrašą „{name}“' },
      eventLogs: { changed: 'pataisė įvykių registro įrašą', removed: 'išėmė įvykių registro įrašą' },
      plansNow: 'Planų: {n}', plansUnseen: 'neperžiūrėta: {n}', planLogs: { base: { made: 'sukūrė operacijų bazės planą', confirm: 'patvirtino operacijų bazės planą', archive: 'perkėlė operacijų bazės planą į archyvą', restore: 'grąžino operacijų bazės planą iš archyvo' }, clinic: { made: 'sukūrė klinikos planą', confirm: 'patvirtino klinikos planą', archive: 'perkėlė klinikos planą į archyvą', restore: 'grąžino klinikos planą iš archyvo' } },
      awayLog: 'pakeitė trumpų išėjimų taisykles',
      dutyLogs: { start: 'pradėjo budėti', ask: 'paskyrė budėti: {name}', hand: 'perduoda budėjimą: {name}', accept: 'priėmė budėjimą', declined: 'atšaukė budėjimo perdavimą: {name}', end: 'baigė budėjimą: {name}' },
      tripLogs: {
        leg_new: '{no} rotacija: pridėjo atkarpą „{from} → {to}“', leg_edit: '{no} rotacija: pakeitė atkarpą „{from} → {to}“', leg_left: '{no} rotacija: pažymėjo, kad išvyko „{from} → {to}“', leg_came: '{no} rotacija: pažymėjo, kad atvyko „{from} → {to}“', leg_undo: '{no} rotacija: atšaukė atkarpos „{from} → {to}“ žymą', leg_off: '{no} rotacija: atšaukė atkarpą „{from} → {to}“', leg_on: '{no} rotacija: grąžino atkarpą „{from} → {to}“',
        info: '{no} rotacija: pakeitė informaciją vykstantiems', bag: '{no} rotacija: pakeitė nario krepšius', list_item: '{no} rotacija: papildė sąrašą „Ką pasiimti“ ({n})', list_docs: '{no} rotacija: papildė dokumentų sąrašą ({n})', list_arrival: '{no} rotacija: papildė atvykimo darbus ({n})', item_edit: '{no} rotacija: pakeitė „Ką pasiimti“ įrašą „{name}“', item_off: '{no} rotacija: pašalino „Ką pasiimti“ įrašą „{name}“',
        task_todo: '{no} rotacija: pažymėjo nepadarytą darbą „{name}“', task_doing: '{no} rotacija: pradėjo darbą „{name}“', task_done: '{no} rotacija: užbaigė darbą „{name}“', task_skip: '{no} rotacija: pažymėjo nereikalingą darbą „{name}“', task_edit: '{no} rotacija: pakeitė darbą „{name}“', task_off: '{no} rotacija: pašalino darbą „{name}“',
      },
      teamLogs: { picked: '{no} rotacija: parinko žmonių: {n}', unpicked: '{no} rotacija: pašalino parinktą žmogų', answer: '{no} rotacija: įrašė parinkto žmogaus atsakymą', notice: '{no} rotacija: parodomai pranešė parinktiems ({n}), kitiems ({rest})', sent: '{no} rotacija: pateikė sudėtį tvirtinti, žmonių: {n}', approved: '{no} rotacija: įrašė sudėties patvirtinimą. Patvirtino: {by}, {on}. Dokumentas: {doc}', reopened: '{no} rotacija: atrakino sudėtį, ankstesnis patvirtinimas nebegalioja', gone: '{no} rotacija: pažymėjo, kad išvyko', back: '{no} rotacija: atšaukė išvykimo žymą ir nuėmė užraktą', change_asked: '{no} rotacija: paprašė misijos vadovo leisti pakeisti sudėtį', change_done: '{no} rotacija: pakeitė išvykusios rotacijos sudėtį', change_refused: '{no} rotacija: atmetė arba atsiėmė sudėties pakeitimą' },
      logs: { base_prepared: 'paruošė perdavimą į misijos serverį', base_lost: 'pažymėjo, kad misijos serveris prarastas', callout: 'išsiuntė parodomąją apklausą ({what}), žmonių: {n}', rotationNew: 'pridėjo {n} rotaciją ({from} – {to})', rotation: 'pakeitė {n} rotacijos datas ({from} – {to})', created: 'sukūrė misiją', edited: 'pakeitė: {what}', stage: 'pakeitė etapą: „{from}“ → „{to}“' }, fields: { name: 'pavadinimą', country: 'šalį', place: 'vietą', notified_on: 'žinios datą', situation: 'aprašymą', requested_at: 'prašymo gavimo laiką', comp: 'komandos sudėtį', lead: 'misijos vadovą', tz: 'laiko juostą', clocks: 'laikrodžius' },
    },

    frozenBand: { frozen: 'Aplinka užšaldyta.', archived: 'Aplinka archyvuota.' }, frozenNote: 'Duomenis galima tik peržiūrėti, keisti negalima.',

    errors: {
      team_frozen: 'Aplinka užšaldyta arba archyvuota, todėl duomenis galima tik peržiūrėti.', bad_reason: 'Įrašykite priežastį, bent 5 ženklus.', own_team: 'Tai Jūsų komanda, pagalbos jai atidaryti nereikia.', bad_env_name: 'Įrašykite pavadinimą, 3–80 ženklų.', env_taken: 'Tokia aplinka jau yra.',
      bad_short: 'Trumpinys: 2–8 lotyniškos raidės ar skaitmenys, pirma raidė.', bad_keep: 'Saugojimo terminas turi būti nuo 0 iki 600 mėnesių.', env_at_base: 'Komandos misija dabar misijos serveryje. Pirmiausia ją grąžinkite į debesį.', nobody: 'Nėra ką išjungti: visi vartotojai jau išjungti.',
      module_off: 'Ši dalis komandai išjungta. Įjungti gali sistemos administratorius.', module_needs: 'Pirmiausia įjunkite modulį, be kurio ši dalis neveikia.', module_needed: 'Pirmiausia išjunkite Misijas ir Atranką: be Personalo jos neveikia.', module_at_base: 'Misija susieta su misijos serveriu. Išjungti bus galima, kai ji bus grąžinta arba serveris pažymėtas prarastu.',
      box_state: 'Serverio būsena ką tik pasikeitė. Atnaujinkite puslapį.', box_old: 'Serveris įdiegtas su ankstesne versija. Pirma jį reikia atnaujinti.',
      lead_rights: 'Misijos vadovu gali būti tik tas, kas gali keisti šią misiją.',
      bad_zone: 'Pasirinkite misijos vietos laiko juostą.', bad_dates: 'Pabaiga negali būti ankstesnė už pradžią.', bad_comp: 'Įrašykite pareigų pavadinimus ir žmonių skaičius nuo 0 iki 999.', bad_stock: 'Įrašykite, kas turi būti paruošta.', member_not_found: 'Šio nario nebėra.', stock_not_found: 'Šio įrašo nebėra.',
      mission_closed: 'Misija uždaryta, jos duomenys tik skaitomi. Vėl atidaryti gali misijos vadovas arba Misijų administratorius.', not_ended: 'Uždaryti galima tik misiją, kurios etapas yra „Po misijos“.', closing_at_base: 'Misija susieta su misijos serveriu. Uždaryti bus galima, kai viskas bus grąžinta arba serveris atsietas.',
      mission_at_base: 'Ši misijos dalis dabar keičiama misijos serveryje. Čia ją galima tik peržiūrėti.', part_in_cloud: 'Ši misijos dalis keičiama svetainėje. Serveryje ją galima tik peržiūrėti.',
      clinic_out: 'Klinika iš šio serverio jau grąžinta, o pacientų kortelės liko jame. Perduoti ją iš naujo galima tik kitam serveriui.', still_online: 'Ryšys su debesimi yra. Naudokite „Perduoti misijos serveriui“.', box_replaced: 'Darbą perėmė atsarginis serveris. Šiame nieko keisti nebegalima.', not_started: 'Misija keičiama svetainėje, serveriui ji neperduota. Čia ją galima tik peržiūrėti.', other_mission: 'Bazėje galima keisti tik šią misiją.', only_in_cloud: 'Tai keičiama tik debesyje, ne bazėje.',
      bad_mission: 'Įrašykite pavadinimą, šalį ir datą.', conflict: 'Ką tik pakeitė kitas žmogus. Peržiūrėkite naujausius duomenis ir bandykite dar kartą.', mission_not_found: 'Šios misijos nebėra arba jos nematote.',
      invalid_credentials: 'Neteisingas vartotojo vardas arba slaptažodis.', weak_password: 'Slaptažodis per silpnas. Sugalvokite ilgesnį.', same_password: 'Naujas slaptažodis turi skirtis nuo dabartinio.',
      over_request_rate_limit: 'Per daug bandymų. Palaukite kelias minutes.', rejected: 'Serveris užklausą atmetė. Perkraukite puslapį ir bandykite dar kartą.', mfa_verification_failed: 'Kodas netinka. Įrašykite naujausią programėlės rodomą kodą.', mfa_challenge_expired: 'Kodas nebegalioja. Įrašykite naują.',
      bad_username: 'Vartotojo vardas: 3–40 mažųjų lotyniškų raidžių, skaičių, taškų ar brūkšnelių.', bad_name: 'Įrašykite vardą ir pavardę.', bad_password: 'Slaptažodis turi būti 10–72 simbolių ir sunkiau atspėjamas.', taken: 'Toks vartotojo vardas jau yra.',
      bad_code: 'Neteisingas arba jau panaudotas kodas.', setup_done: 'Administratorius jau sukurtas. Prisijunkite.', denied: 'Šiam veiksmui teisės neturite.', self: 'Savo paskyros taip keisti negalima.', not_found: 'Tokios paskyros nebėra.',
      two_admins: 'Turi likti bent du sistemos administratoriai. Pirmiausia paskirkite kitą.', inactive: 'Pirmiausia įjunkite šio žmogaus prieigą.', is_sys: 'Pirmiausia atimkite sistemos administratoriaus teises.', other_team: 'Šis žmogus priklauso ir kitai komandai, todėl čia to padaryti negalima.', is_module_admin: 'Modulio administratoriui išimtys netaikomos.',
      no_key: 'Šifravimo raktas neįrašytas arba netinka, todėl dokumentų dabar įkelti ir atidaryti negalima. Praneškite sistemos administratoriui.', sealed_bad: 'Šios kopijos iššifruoti nepavyko. Įkelkite ją iš naujo.',
      cancelled: 'Kodas neįvestas, todėl neatidaryta.', fresh_code: 'Įveskite kodą iš telefono ir bandykite dar kartą.', view_limit: 'Atidarėte neįprastai daug dokumentų, todėl peržiūra laikinai sustabdyta. Bandykite po valandos. Apie tai pranešta sistemos administratoriui.',
      other: 'Nepavyko. Patikrinkite ryšį ir bandykite dar kartą.',
    },
  },
};
/* T('raktas', {name}) grąžina tekstą; sudėtinis raktas rašomas su tašku: 'ask.del.0' */
window.TKalba = 'lt';
window.T = (key, v = {}) => {
  const get = l => key.split('.').reduce((o, k) => o?.[k], window.TEKSTAI[l]);
  const t = get(window.TKalba) ?? get('lt');
  return typeof t === 'string' ? t.replace(/\{(\w+)\}/g, (_, k) => v[k] ?? '') : t;
};
