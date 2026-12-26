/* Testavimo įrankių lango tekstai. Kita kalba pridedama kaip dar vienas toks pat rinkinys. */
window.TESTAVIMO_TEKSTAI = { lt: {
  title: 'Testavimo įrankiai', toApp: 'Į LEMTis', onlyDemo: 'Šis langas veikia tik DEMO aplinkoje.',
  intro: 'Čia viskas pramanyta: žmonės, numeriai, dokumentai. Viskas sukuriama Jūsų įrenginyje ir niekur nesiunčiama.',
  tabs: { zmones: 'Žmonės', dokumentai: 'Dokumentai', nuotraukos: 'Nuotraukos', qr: 'QR kodai', pacientai: 'Pacientai' },
  copy: 'Kopijuoti', copied: 'Nukopijuota: {what}', copyFail: 'Nukopijuoti nepavyko. Pažymėkite tekstą ir kopijuokite ranka.', copyAll: 'Kopijuoti viską', copyValue: 'Kopijuoti: {what}',
  nextPerson: 'Kitas žmogus', nextPatient: 'Kitas pacientas', number: 'Žmogaus numeris', patientNo: 'Paciento numeris', role: 'Pareigos', anyRole: 'Bet kokios pareigos', numberNote: 'Tas pats numeris visada duoda tą patį žmogų. Pasakykite jį kolegai, ir abu matysite vienodus duomenis.',
  photo: 'Nuotrauka', portraitOf: 'Piešta nuotrauka: {name}', allFiles: 'Visi failai (ZIP)', making: 'Ruošiama…', failed: 'Failo paruošti nepavyko. Bandykite dar kartą.', person: 'Žmogus', ownCode: 'Asmens kodas netikras: jo paskutinis skaitmuo tyčia klaidingas, todėl tikram žmogui jis priklausyti negali.',
  doc: 'Dokumentas', format: 'Failo tipas', formats: { jpg: 'JPG nuotrauka', png: 'PNG paveikslėlis', pdf: 'PDF dokumentas' }, state: 'Galiojimas', states: { galioja: 'Galioja', baigiasi: 'Baigiasi po 20 dienų', baigesi: 'Baigėsi prieš 30 dienų' },
  until: 'Įkeldami nurodykite „Galioja iki“', download: 'Atsisiųsti', preview: 'Dokumento vaizdas: {name}', freeTitle: 'Antraštė', freeText: 'Tekstas', freeTitleV: 'Pavyzdinis dokumentas', freeTextV: 'Čia galite įrašyti bet kokį tekstą.\nPavyzdžiui, važtaraščio, čekio ar posėdžio užrašų turinį.',
  request: 'Prašymo tapti komandos nariu čia nėra: jį kandidatas užpildo ir atsisiunčia savo puslapyje.',
  badTitle: 'Netinkami failai', badText: 'Jais patikrinama, ar LEMTis juos atmeta ir aiškiai pasako kodėl.', bad: { didelis: 'Per didelis (6 MB JPG)', tipas: 'Ne tas tipas (tekstas, pavadintas .jpg)', maza: 'Per maža nuotrauka (200 × 250 taškų)' },
  scene: 'Kas nuotraukoje', scenes: { stovykla: 'Stovykla', dezes: 'Dėžės sandėlyje', pazeista: 'Pažeista dėžė', automobilis: 'Automobilis kelyje' }, caption: 'Užrašas nuotraukoje', captionV: 'Bandomoji nuotrauka 1', size: 'Dydis', sizes: { gulscia: 'Gulsčia, 1600 × 1200', stacia: 'Stačia, 1200 × 1600', telefono: 'Kaip iš telefono, 4000 × 3000' },
  qrList: 'QR kodų tekstai, kiekvienas naujoje eilutėje', qrHelp: 'Užrašą po kodu pridėkite po brūkšnio: tekstas | užrašas. Vienu metu iki 60 kodų.', qrV: 'Bandomasis tekstas | Bandymas 1', qrBoxes: 'Įrašyti DEMO dėžes', qrWrong: 'Įrašyti netinkamą kodą', qrWrongLine: 'Tai ne dėžės kodas | Netinkamas kodas', qrBoxesNote: 'DEMO dėžių kodus galima skenuoti Inventoriuje arba paprasta telefono kamera. Netinkamas kodas parodo, ką LEMTis atsako nuskaičius ne dėžę.',
  print: 'Spausdinti', qrZip: 'Atsisiųsti visus (ZIP)', qrLong: 'Per ilgas tekstas: „{text}“', qrMany: 'Rodomi tik pirmi 60 kodų.', qrAlt: 'QR kodas: {text}',
  patientNote: 'Pramanyti pacientai Misijų dalies „Klinika“ registracijai ir rūšiavimui bandyti.',
  yes: 'Taip', no: 'Ne',
} };
window.TT = (key, v = {}) => { const s = key.split('.').reduce((o, k) => o?.[k], window.TESTAVIMO_TEKSTAI.lt); return typeof s === 'string' ? s.replace(/\{(\w+)\}/g, (_, k) => v[k] ?? '') : s; };
