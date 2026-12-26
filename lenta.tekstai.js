/* Sistemos lentos ir pagalbos lango tekstai. Kita kalba pridedama kaip dar vienas toks pat rinkinys, kodo keisti nereikia. */
window.TEKSTAI.lt.len = {
  tab: 'Sistemos lenta', views: { board: 'Apžvalga', asks: 'Klausimai', ideas: 'Pasiūlymai' }, off: 'Šioje aplinkoje sistemos lenta dar neįjungta.',
  title: 'Sistemos lenta', note: 'Matote tik suvestinius skaičius. Kas konkrečiai jungėsi ir ką darė, čia nerodoma.',
  attention: 'Kam reikia dėmesio', calm: 'Dabar niekas nelaukia.', look: 'Peržiūrėti', lookOf: 'Peržiūrėti: {name}',
  need: { asks: 'Neatsakytų klausimų: {n}', ideas: 'Naujų pasiūlymų: {n}', over: 'Sutartis baigėsi {date}', ends: 'Sutartis baigsis {date}', due: 'Asmens duomenų saugojimo terminas suėjo {date}', noAdmin: 'Nėra administratoriaus', less: 'Naudojama perpus rečiau nei prieš mėnesį' },
  facts: { envs: 'Veikiančios aplinkos', active: 'Naudojosi per 4 savaites', asks: 'Laukia atsakymo', ideas: 'Atviri pasiūlymai' }, ofAll: 'iš {n} paskyrų',
  envs: 'Aplinkų naudojimas', manage: 'Tvarkyti aplinkas', since: 'Skaičiuojama nuo {date}, todėl ankstesnės savaitės tuščios.',
  used: 'Naudojosi {n} iš {all} paskyrų per 4 savaites', weeks: 'Žmonės per savaitę, 12 savaičių', weeksAll: 'Žmonės per savaitę, nuo seniausios: {list}', week: 'Savaitė nuo {date}: {n}', most: 'daugiausia {n}',
  more: 'Moduliai ir paskyros', modules: 'Kiek kartų atidaryti moduliai per 4 savaites', none: 'Modulių dar niekas neatidarė.', months: 'Daugiausia įjungtų paskyrų per mėnesį',
  asks: 'Klausimai', asksNote: 'Klausimus užduoda komandų sistemos administratoriai. Kitos komandos jų nemato.', asksNone: 'Klausimų nėra.', solved: 'Išspręsti ({n})',
  states: { new: 'Laukia Jūsų atsakymo', wait: 'Atsakyta', done: 'Išspręsta' }, statesTeam: { new: 'Laukia atsakymo', wait: 'Atsakyta', done: 'Išspręsta' }, fresh: 'Naujas atsakymas',
  platform: 'sistemos administratorius', reply: 'Atsakymas', send: 'Siųsti', solve: 'Išspręsta', reopen: 'Vėl atidaryti', toIdea: 'Perkelti į pasiūlymus', isIdea: 'Perkelta į pasiūlymus', sent: 'Išsiųsta',
  ideas: 'Pasiūlymai', ideasNote: 'Kitos komandos pasiūlymą mato tik paviešintą ir nemato, kas pasiūlė. Aukščiau tie, kuriems pritaria daugiau komandų.', ideasNone: 'Pasiūlymų dar nėra.', closed: 'Padaryti ir atmesti ({n})',
  idea: { new: 'Naujas', thinking: 'Svarstomas', planned: 'Suplanuotas', done: 'Padarytas', no: 'Nedarysime' }, publicOn: 'Mato visi', publicOff: 'Nepaviešintas', votes: 'Pritaria komandų: {n}', voters: 'Pritaria: {list}', by: '{team}, {name}', own: 'Įrašyta sistemos administratoriaus', answer: 'Atsakymas: {text}', edit: 'Redaguoti', editOf: 'Redaguoti: {name}',
  add: 'Naujas pasiūlymas', editTitle: 'Pasiūlymas', state: 'Būsena', public: 'Rodyti visoms komandoms', publicNote: 'Prieš tai pašalinkite iš teksto viską, iš ko galima atpažinti komandą ar žmogų.', answerLabel: 'Atsakymas komandoms (neprivaloma)',
  helpTab: 'Pagalba', helpTitle: 'Pagalba ir pasiūlymai', helpNote: 'Čia galite paklausti sistemos administratoriaus ir pasiūlyti, ko sistemoje trūksta.', ask: 'Užduoti klausimą', suggest: 'Siūlyti',
  mineAsks: 'Komandos klausimai', mineNote: 'Mato visi Jūsų komandos sistemos administratoriai.', mineNone: 'Klausimų dar neuždavėte.', ideasTeam: 'Pritarkite tiems, kurių reikia ir Jūsų komandai. Kitos komandos nemato, kas pasiūlė ar pritarė.',
  mine: 'Jūsų komandos', vote: 'Pritarti', voted: 'Pritarėte', voteOf: 'Pritarti: {name}', hidden: 'Kitos komandos dar nemato',
  subject: 'Trumpai, apie ką', module: 'Apie kurią dalį', any: 'Bendras klausimas arba nežinau', question: 'Klausimas', details: 'Ko reikia ir kam tai padėtų', safe: 'Nerašykite pacientų ir narių asmens duomenų.',
  asked: 'Klausimas išsiųstas', added: 'Pasiūlymas išsiųstas', workAsks: 'Klausimai ir pasiūlymai', workAsk: 'Laukia atsakymo, {team}', workAnswer: 'Gavote atsakymą į klausimą', workIdeas: 'Nauji pasiūlymai: {n}', open: 'Atidaryti',
};
Object.assign(window.TEKSTAI.lt.errors, { bad_title: 'Įrašykite trumpą pavadinimą, 3–120 ženklų.', bad_text: 'Įrašykite tekstą, ne ilgesnį kaip 4000 ženklų.' });
Object.assign(window.TEKSTAI.lt.log, {
  sup_ask: 'užduotas klausimas sistemos administratoriui: „{name}“', sup_reply: 'parašyta prie klausimo „{name}“', sup_done: 'klausimas išspręstas: „{name}“', sup_open: 'klausimas vėl atidarytas: „{name}“',
  idea_new: 'pateiktas pasiūlymas „{name}“', idea_from: 'klausimas perkeltas į pasiūlymus: „{name}“', idea_state: 'pakeista pasiūlymo būsena: „{name}“',
});
