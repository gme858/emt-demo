/* Išvaizdos lango tekstai. Kita kalba pridedama kaip dar vienas toks pat rinkinys, kodo keisti nereikia. */
window.TEKSTAI.lt.isv = {
  tab: 'Išvaizda', title: 'Komandos išvaizda', note: 'Logotipas ir spalvos galioja visiems komandos žmonėms ir visuose moduliuose.', off: 'Šioje aplinkoje išvaizdos keitimas dar neįjungtas.',
  logo: 'Logotipas', logoNote: 'Rodomas viršutinėje juostoje ir prisijungimo lange. Tinka PNG, SVG, JPG arba WebP iki 5 MB, tuščias kraštas nukerpamas.', upload: 'Įkelti logotipą', replace: 'Įkelti kitą', remove: 'Pašalinti', noLogo: 'Logotipo nėra', logoAlt: 'Įkeltas logotipas',
  plate: 'Baltas fonas po logotipu', plateNote: 'Išjunkite, jei logotipas šviesus ir pritaikytas tamsiam fonui.',
  colors: 'Spalvos', brand: 'Pagrindinė spalva', brandNote: 'Mygtukai, nuorodos, pažymėti dalykai.', bar: 'Juostos spalva', barNote: 'Viršutinė juosta ir prisijungimo langas.', hex: 'Spalvos kodas', neutral: 'Neutrali', fromLogo: 'Iš logotipo', use: 'Pasirinkti spalvą {c}',
  semantic: 'Įspėjimų spalvos (raudona, geltona, žalia) visada lieka tos pačios.',
  shifted: 'Ant balto fono ši spalva sunkiai įskaitoma, todėl nuorodoms ir linijoms bus naudojamas tamsesnis jos atspalvis. Mygtukai liks tikslios spalvos.', dangerous: 'Raudoni mygtukai panašūs į įspėjimus ir trynimo mygtukus. Apsvarstykite kitą pagrindinę spalvą, o raudoną palikite juostai.',
  preview: 'Kaip atrodys', light: 'Šviesi tema', dark: 'Tamsi tema', sample: { title: 'Misijos', main: 'Nauja misija', other: 'Redaguoti', name: 'Pratybos „Audra“', text: 'Rugsėjo 14 d., 24 žmonės', link: 'Atidaryti misiją', good: 'Galioja', soon: 'Baigiasi', bad: 'Trūksta 2', chosen: 'Pasirinkta diena' },
  save: 'Išsaugoti visai komandai', reset: 'Grąžinti neutralią', undo: 'Atmesti pakeitimus', unsaved: 'Yra neišsaugotų pakeitimų.', saved: 'Komandos išvaizda pakeista.',
  badFile: 'Šio failo atidaryti nepavyko. Įkelkite PNG, SVG, JPG arba WebP paveikslą.', bigFile: 'Failas per didelis. Įkelkite iki 5 MB.', badHex: 'Spalvos kodas turi būti toks: #1f7fbf.', parts: { colors: 'spalvos', logo: 'logotipas' },
  theme: 'Šviesi ar tamsi tema', themeNote: 'Galioja tik Jums, visuose Jūsų įrenginiuose.', themes: { light: ['Šviesi', 'Patogiausia dieną ir lauke.'], dark: ['Tamsi', 'Mažiau akina naktį.'], auto: ['Kaip įrenginio', 'Keičiasi kartu su telefono ar kompiuterio nustatymu.'] },
};
Object.assign(window.TEKSTAI.lt.ask, { look: ['Ar tikrai pakeisti komandos išvaizdą?', 'Naują logotipą ir spalvas iškart matys visi komandos žmonės.', 'Taip, pakeisti'], lookOff: ['Ar tikrai grąžinti neutralią išvaizdą?', 'Komandos spalvos ir logotipas bus pašalinti visiems. Logotipą vėliau reikėtų įkelti iš naujo.', 'Taip, grąžinti'] });
Object.assign(window.TEKSTAI.lt.log, { look: 'pakeista komandos išvaizda ({parts})' });
Object.assign(window.TEKSTAI.lt.errors, { bad_look: 'Logotipas arba spalva netinka. Pasirinkite kitą.' });
