# EMT biudžeto programos DEMO

**Tai bandomoji versija: https://demo.emtmanager.com.** Čia kuriamos ir bandomos naujos funkcijos. Visi duomenys pramanyti. Tikroji programa ir jos duomenų bazė yra atskirai, DEMO prie jų nesijungia.

- **Nesujunkite šios šakos su tikrosios programos `main` ištisai.** Tarp jų visada skiriasi: `config.js`, `app.html` ir `biudzetas.html` eilutė su `connect-src` (leidžia jungtis tik prie DEMO bazės), `CNAME` (domenas) ir leidžiamas adresas faile `supabase/functions/team/index.ts`. Perkeliant patvirtintą funkciją, šių vietų nekeisti.
- **Pradinius pramanytus duomenis** įrašo `demo/pradiniai-duomenys.sql`. Paleidus dar kartą, visi DEMO įrašai ir istorija ištrinami ir įrašomi iš naujo, paskyros lieka.
- **Juosta „DEMO“** rodoma, kai `config.js` faile yra `demo: true` (`demo.js`).

Toliau – bendras programos aprašas.

# LEMT-NOR-projektas

EMT projekto biudžeto aplikacija.

Metų plano, detalizacijos ir tiekėjų pasiūlymų aplikacija. Puslapis veikia „GitHub Pages“, duomenys laikomi „Supabase“ duomenų bazėje ir matomi tik žmonėms, kuriems administratorius sukūrė paskyrą.

**Šioje repozitorijoje yra tik programos kodas. Nekelkite čia duomenų failų (JSON, Excel, CSV): repozitorija vieša.**

## Paleidimas (vieną kartą)

1. **Duomenų bazė.** „Supabase“ projekte paleiskite `setup.sql`, tada iš eilės visus `supabase/migrations` failus („SQL Editor“).
2. **Paskyrų funkcija.** Įdiekite `supabase/functions/team` pavadinimu `team`, išjungę „Verify JWT“ (funkcija prieigą tikrina pati).
3. **Raktai.** Į `config.js` įrašykite projekto adresą ir „publishable“ raktą. „secret“ ir „service_role“ raktų niekur nekelkite.
4. **Puslapis.** GitHub: „Settings“ → „Pages“ → „Deploy from a branch“ → `main`, `/ (root)`.
5. **Pirmasis administratorius.** Sugalvokite ilgą atsitiktinį kodą ir „SQL Editor“ įrašykite jo maišą: `insert into public.setup_codes values (encode(sha256('KODAS'), 'hex'));`. Tada atidarykite `/app#pradzia` ir sukurkite paskyrą. Kodas veikia vieną kartą.

## Prisijungimas ir teisės

Svetainės pradžia (`index.html`, `pristatymas.css`, `pristatymas.js`) yra viešas pristatymo puslapis anglų kalba. Prie duomenų bazės jis nesijungia, o mygtukas „Sign in“ veda į `/app`. Pasikeitus modulio būsenai, atnaujinkite sąrašą faile `pristatymas.js`.

Pradžios langas (`app.html`, adresas `/app`) – prisijungimas, aplikacijų perjungėjas, „Mano darbai“ ir administravimas. Biudžetas yra viena iš aplikacijų (`biudzetas.html`).

- Kiekvienas įrašas priklauso vienai komandai, teisės galioja tik jos viduje.
- Teisė suteikiama moduliui: nemato, mato, keičia, administruoja. Konkrečiam projektui ar sandėliui galima išimtis.
- **Sistemos administratorius** kviečia žmones ir keičia teises, bet modulių turinio savaime nemato. Jų turi būti bent du.
- **Modulio administratorius** keičia viską savo modulyje ir skirsto jo teises, bet kitų administratorių neskiria.
- Administratoriams privalomas kodas iš telefono. Be jo duomenų bazė neleidžia nieko. Pametus telefoną, kodą atstato kitas sistemos administratorius („Atstatyti telefono kodą“). Jei kito nėra – „Supabase“ skydelyje: „Authentication“ → „Users“ → žmogus → pašalinti „MFA“ įrenginį.
- Teisių pakeitimai įrašomi į žurnalą, jo įrašų ištrinti negalima. Pakeitus savo paties teises, kiti sistemos administratoriai gauna pranešimą.
- Misijos vadovo ir kitos misijos rolės atsiras su Misijų moduliu (`private.strong` funkcijoje jiems paliktas kodas iš telefono).

### „Mano darbai“

`app.html#darbai`: „Laukia mano sprendimo“ surenka tai, ką prisijungęs žmogus gali atlikti pats (funkcija `my_work`, vaizdas `WORK` faile `lemtis.js`). Kol kas tai kandidatų dokumentai ir anketos: juos mato turintys Atrankos teisę „Keičia“ arba „Administruoja“. Niekas nesaugoma atskirai, todėl patikrintas dokumentas dingsta iš visų sąrašų. Skaičius mygtuke „Mano darbai“ – laukiantys dokumentai, anketos ir pranešimai. Naujas modulis prideda savo dalį abiejose vietose.

„Mano užduotys“ – kelionės ir atvykimo darbai, kurių atsakingas yra pats žmogus. Juos jis mato ir pažymi padarytais (`home_tick`) net neturėdamas teisės į misiją, bet turinio nekeičia. Išbraukus iš rotacijos, užduotys dingsta.

### Pradžios langas „Situacija“

Prisijungus rodoma, kas trukdo išvykti ir ko laukia kiekvienas modulis. Personalas pavaizduotas žmonėmis, Inventorius dėžėmis, Misijos sunkvežimiu ir t. t., punktyru pažymėta, ko dar trūksta. Failai `pradzia.js`, `pradzia.css`, `pradzia.tekstai.js`, funkcijos `home_state` ir `save_home`, lentelė `home_layouts`.

- Skaičiai ateina tik iš modulių, kuriuos žmogus mato. Narių, kandidatų ir prekių vardų šioje dalyje nėra.
- Kai yra misija, į kurią dar neišvykta, skaičiuojami jai parinkti žmonės, be misijos – kiek standartinės sudėties pareigybių turi galintį vykti narį.
- „Redaguoti“: kiekvienas pasirenka, kas rodoma ir kokia tvarka, tik sau. Paslėpto modulio kliūtis vis tiek paminima antraštėje.
- Naujam moduliui: dalis funkcijoje `home_state`, jo kodas funkcijoje `save_home`, `READ` ir `ART` faile `pradzia.js`, tekstai.
- Kol migracija nepaleista, rodomos ankstesnės aplikacijų plytelės.

Vaizdas „Misija“ (skirtukas šalia): etapų kelias ir kas svarbu kiekviename etape (`PATH` faile `pradzia.js`). Skaičiai rodomi tik tie, kurie sistemoje jau yra, kitur – trumpas paaiškinimas. Kuris vaizdas atsidaro pirmas, kiekvienas pasirenka „Redaguoti“ (`home_layouts.first`). Kai vyksta kelios misijos ar pratybos, jos išvardytos viršuje ir pasirenkama, kurios skaičiai rodomi; nepasirinkus – tikra prieš pratybas, naujausia, dar ne etape „Po misijos“. „Diena“ rodo visų terminus kartu.

Vaizdas „Diena“: artimiausių 14 dienų juosta ir pasirinktos dienos darbai (`home_days`, `drawDay`). Rodomi kelionės ir atvykimo darbai su terminu „Atlikti iki“ (`trip_tasks.due`, įrašomas Vykimo lange), išvykimas, rotacijų datos, 72 valandų terminas, prekių ir dokumentų galiojimas. Narių ir prekių vardų nėra, tik skaičiai; savo dokumentus narys mato pavadinimais. Neatliktas praėjusios dienos darbas perkeliamas į šiandieną ir pažymimas vėluojančiu. Varnelę (`home_tick`) gali uždėti tas, kas gali keisti misiją. Įvykiai (išvykimas, rotacija, 72 val.) darbais neskaičiuojami. Pirmas vaizdas laikomas `home_layouts.opens`; senesnis `first` skaitomas tik kol `opens` tuščias.

Bandymai: `supabase/tests/pradzia.sql`.

### Išvaizda: tema, logotipas, spalvos

Šviesią, tamsią arba įrenginio temą kiekvienas pasirenka sau: vardas viršuje dešinėje → „Šviesi ar tamsi tema“ (`user_look`, `save_theme`). Komandos logotipą ir spalvas nustato sistemos administratorius: „Administravimas“ → „Išvaizda“ (`isvaizda.js`, lentelė `team_look`, `my_look`, `save_look`). Be įrašo galioja neutrali išvaizda, naujai komandai nieko pildyti nereikia.

- `tema.js` įkeliama kiekvieno lango `<head>` dalyje po stilių. Paskutinę išvaizdą ji prisimena naršyklėje, o prisijungus ją atnaujina `backend.js`.
- Organizacija renkasi dvi spalvas: pagrindinę ir juostos. Kitus atspalvius `TEMA.vars` apskaičiuoja taip, kad teksto kontrastas būtų bent 4,5 : 1 abiejose temose.
- **Stiliuose spalvų kodų nerašyti**, naudoti kintamuosius iš `lemtis.css` viršaus: `--card` (balta kortelė), `--brand` su `--onBrand` (mygtukas), `--green` (nuoroda, linija), `--pale` (pažymėta), `--dark` su `--onDark` (juosta). Reikšmės spalvos nuo organizacijos nepriklauso: `--ok`, `--okP`, `--warnP`, `--now`, `--crit`, `--badP`.
- Logotipas naršyklėje perpiešiamas į PNG, bazė kitokio nepriima. Nario pažymėjimo logotipas yra atskiras (`badge_setup.logo`).
- Spausdinama visada šviesiai. Misijos serveryje komandos spalvos ir logotipas nerodomi: ten jos nekeliauja.

Bandymai: `supabase/tests/isvaizda.sql`.

### Veiksmų žurnalas

„Administravimas“ → „Veiksmų žurnalas“ (`zurnalas.js`, `zurnalas.tekstai.js`) sistemos administratoriui rodo visų modulių veiksmus vienoje vietoje, su filtrais ir atsisiuntimu (CSV, skirtukas `;`). Moduliai savo žurnalus pildo patys, juos sujungia `private.all_log`, atiduoda `audit_list` ir `audit_export`.

- `action_log` laiko tai, ko modulių žurnaluose nėra: prisijungimus, atsijungimus, telefono kodus, slaptažodžio keitimą (trigeriai ant `auth` lentelių, jų klaida prisijungti netrukdo) ir modulių veiksmus per bendrą trigerį `private.trace('<veiksmas>', '<modulis>')`. Įrašomi pakeistų laukų vardai, ne reikšmės.
- Neteisingą slaptažodį praneša prisijungimo langas (`login_failed`, iki 20 per valandą vienam žmogui, 60 nežinomiems vardams). „Supabase“ šių bandymų duomenų bazei neperduoda (tam skirta funkcija yra tik „Team“ plane), todėl **bandymai, aplenkiantys langą, neįrašomi**. Įvestas nežinomas vardas nesaugomas.
- Administratorius mato kas, kada ir ką darė, o misijos ar žmogaus pavadinimą – tik turėdamas to modulio teisę.
- Visi žurnalai užrakinti `private.log_locked`. Jei užraktas dingsta, langas tai parodo (`private.logs_unlocked`). **Duomenų bazės savininkas užraktą gali išjungti**, nuo to apsaugotų tik nepriklausoma kopija kitur; jos dar nėra.
- Automatinio trynimo nėra. Saugojimo terminą asmens duomenims turi nustatyti įstaiga. Vienas įrašas užima apie 320 baitų.
- Naujas modulis: žurnalui uždėti abu užrakto trigerius, įrašyti jį į `private.logs_unlocked` ir `private.all_log`, veiksmų pavadinimus – į `zurnalas.tekstai.js`.
- Misijos serveryje užregistruoti prisijungimai lieka serveryje.

Bandymai: `supabase/tests/zurnalas.sql`.

### Mokymų grupės

Kandidatai, kurie kartu eina į įvadinius mokymus (vėliau ir į pratybas). Vienas įrašas (`train_groups`, `train_group_people`) rodomas Atrankoje ir Mokymuose, adresai abiejuose `#grupes` ir `#g/<grupė>`, langą piešia bendras `grupes.js`. Migracija `20270723120000_mokymu_grupes.sql`.

- Kurių etapų kandidatai renkami į grupes, pažymima Atrankos nustatymuose (`selection_setup`, `stages[].group`).
- Sudaro ir rezultatus žymi turintys teisę „Atranka“ arba „Mokymai“ (2), į kitą etapą perkelia tik vedantys atranką.
- Kandidatas vienu metu gali būti vienoje nebaigtoje grupėje. Savo puslapyje mato laiką, vietą ir savo rezultatą, bet ne kitus dalyvius ir ne pastabas.

- Jei grupės kursas turi praktinę dalį („meet“), rezultatas „Baigė“ per `private.training_give` įrašomas į `training_passes`, o pataisius atšaukiamas (`private.training_untake`). Migracija `20270729000000_grupiu_baigimas.sql`.
- Žymint rezultatus įrašoma, kiek valandų mokymai truko (`train_groups.hours`), jos patenka į `training_passes.hours`; neįrašius imamos kurso valandos. Migracija `20270731000000_grupiu_valandos.sql`.

Bandymai: `supabase/tests/grupes.sql`.

### Modulių jungikliai

„Administravimas“ → „Moduliai“ (`app#moduliai`, tik sistemos administratoriui): modulį arba misijos dalį (Klinika, Vykimas ir atvykimas, Misijos dokumentai) galima išjungti visai komandai. Migracija `20270712000000_moduliu_jungikliai.sql`, lentelės `module_switches` (kas jungiama ir nuo ko priklauso) ir `team_modules_off`, funkcijos `module_state`, `set_module`.

- Išjungus niekas netrinama. Prieigą uždaro duomenų bazė: `private.module_on(komanda, modulis)` tikrinama `private.my_level` ir `private.item_level` viduje, todėl moduliui papildomai nieko daryti nereikia.
- **Funkcija, kuri duomenis duoda be modulio teisės** (pavyzdžiui, pačiam nariui ar kandidatui) **arba priklauso misijos daliai, jungiklį turi patikrinti pati**: `private.need_part(<misija>, 'kli' | 'vyk' | 'dok')` arba `private.module_on`. Misijos dalių funkcijas tikrina bandymas.
- Lange: `ISJUNGTA(team, '<id>')` (`my_access` grąžina `off`).
- Personalo negalima išjungti, kol įjungtos Misijos arba Atranka. Misijų, Klinikos ir Personalo – kol misijos serveris jai ruošiamas arba misija jame. Narių sveikata ir kontroliuojami vaistai atskirai nejungiami, jie išsijungia kartu su savo moduliu.
- Naujas modulis be eilutės `module_switches` veikia, bet jo jungiklio nebus.
- Į misijos serverį jungikliai nekeliauja: ten veikia visos misijos dalys.

Bandymai: `supabase/tests/moduliai.sql`.

### Aplinkos

Kiekviena komanda dirba savo aplinkoje (`teams`). „Administravimas“ → „Aplinkos“ (`aplinkos.js`, `aplinkos.tekstai.js`, migracija `20270716000000_aplinkos.sql`) mato tik **platformos administratorius** (`platform_admins`). Juo tampama tik SQL komanda: `insert into public.platform_admins (user_id) select user_id from public.members where username = '<vardas>';`

- **Nauja aplinka** (`env_create`) gauna pradinius nustatymus (atrankos etapai, misijos aplankai, komandos sudėtis, pažymėjimas, inventorius) ir iškart atidaroma 24 val. pagalba, kad kūrėjas pakviestų pirmąjį administratorių.
- **Pagalba** (`help_start`, `team_help`): 24 val. leidžia tvarkyti kitos komandos paskyras ir teises bei matyti jos žurnalą. `private.is_sys` ir `private.my_teams` padedančiajam atsako „ne“, todėl nauja funkcija jam uždaryta savaime; atveria tik `private.runs`. Veiksmai žurnale pažymimi `help`, apie juos pranešama komandos administratoriams. **Žinoma riba:** kas tvarko paskyras, gali sukurti paskyrą su teisėmis arba pakeisti slaptažodį ir taip pamatyti turinį. Uždrausti to negalima, todėl tai visada matoma.
- **Užšaldyta** ir **archyvuota** aplinka tik skaitoma. Tai saugo trigeris `frozen_lock`, kurį `private.lock_teams()` uždeda kiekvienai lentelei su nuoroda į komandą. Naujos lentelės migracijos pabaigoje kviesti `select private.lock_teams();`. Žurnalai pildomi toliau.
- **Išjungti vartotojus** (`bulk_off`, `bulk_undo`): platformos administratoriai praleidžiami, o atšaukus įjungiami tik to veiksmo išjungti žmonės.
- **Organizacijos kortelė** yra `team_envs.org`; laukas pridedamas `aplinkos.js` sąraše `FIELDS` ir `aplinkos.tekstai.js`.
- Suėjus duomenų saugojimo terminui sistema tik primena, pati nieko netrina.
- Kitai komandai dar netinka: ne visi moduliai išversti (skyrius „Kalbos“), Lietuvos laikas, pažymėjimo spalvos, o biudžeto langas veikia tik `lt-nor` projektui.

Bandymai: `supabase/tests/aplinkos.sql`.

### Kalbos

Užrašai rodomi lietuvių, anglų arba vokiečių kalba. Pirmiausia galioja paties žmogaus pasirinkta kalba (`user_look.lang`, meniu prie vardo → „Kalba“), jos nesant – aplinkos (`teams.lang`): ji nurodoma kuriant aplinką, vėliau ją keičia tos aplinkos sistemos administratorius („Išvaizda“) arba platformos administratorius („Aplinkos“). Žmonių įrašytas turinys neverčiamas.

- Lietuviški užrašai yra `tekstai.js` ir `*.tekstai.js`, vertimai – `kalbos/en/` ir `kalbos/de/` tais pačiais vardais (`klinika.tekstai.js` → `kalbos/en/klinika.js`; `tekstai.js` → `bendra.js`). Ko vertime nėra, rodoma lietuviškai.
- **Naujas langas ar užrašas:** kode teksto nerašyti, tik `T('raktas')`; lietuviškas tekstas – į `*.tekstai.js`, vertimai – į abu `kalbos/` aplankus. Lange `kalba.js` įkeliama iškart po visų `*tekstai.js`, prieš kitus lango failus.
- Pakeitus vertimą, `?v=` skaičius didinamas prie to paties modulio `*tekstai.js` – vertimo failas įkeliamas su juo.
- Skaičiams ir datų žodžiams – `KALBA.locale` ir `KALBA.num`, užrašui sakinio viduryje – `KALBA.low` (vokiškai daiktavardis lieka didžiąja raide), pavadinimui kabutėse – `KALBA.q`. Datos skaičiais visomis kalbomis rašomos vienodai: 2026-12-26.
- Pakeitus kalbą langas perkraunamas. Paskutinė kalba prisimenama naršyklėje, todėl ir prisijungimo langas rodomas ja.

Patikra: `node kalbos/patikra.mjs` parodo trūkstamus ir likusius lietuviškus tekstus; `node kalbos/patikra.mjs klinika` – tik vieno modulio. Bandymai: `supabase/tests/kalbos.sql`.
## Sistemos lenta, klausimai ir pasiūlymai

„Administravimas“ → „Sistemos lenta“ (`#lenta`, `#lenta-klausimai`, `#lenta-pasiulymai`) mato tik platformos administratorius, „Pagalba“ (`#pagalba`) – komandos sistemos administratorius. Failai `lenta.js`, `lenta.css`, `lenta.tekstai.js`, migracija `20270810000000_platformos_lenta.sql`.

- **Naudojimas.** Kiekvienas langas atsidarydamas kviečia `use_note` (`backend.js`, vieną kartą per dieną skirtuke). Saugoma, kas naudojosi per savaitę (`use_people`, 26 savaitės), kiek kartų atidarytas modulis (`use_modules`, be žmogaus) ir didžiausias mėnesio paskyrų skaičius (`use_months`). Lenta (`platform_board`) atiduoda tik skaičius, be vardų. Naujas modulio puslapis įrašomas `backend.js` sąraše `MODULE`.
- **Klausimai** (`support_questions`, `support_msgs`): mato tik klausianti komanda ir platformos administratorius. Klausti galima ir užšaldytoje aplinkoje.
- **Pasiūlymai** (`ideas`, `idea_votes`): kitos komandos mato tik paviešintus ir niekada nemato, kas pasiūlė ar pritarė. Viena komanda – vienas balsas.
- Laukiantys klausimai ir atsakymai rodomi „Mano darbuose“ (`support_due`). Į misijos serverį tai nekeliauja.

Bandymai: `supabase/tests/lenta.sql`.

### Teisių bandymai

Teises tikrina duomenų bazė, ne tik puslapis. Taisyklių bandymai: `supabase/tests/teises.sql`. Keitus taisykles, juos būtina paleisti bandomojoje duomenų bazėje.

Savarankiškos registracijos nėra, el. paštas nenaudojamas: administratorius sukuria paskyrą ir perduoda laikiną slaptažodį, o žmogus prisijungęs susikuria savo.

## Misijos

`misijos.html` – misijų sąrašas ir misijos langas su etapų juosta. Misiją arba pratybas sukuria Misijų modulio administratorius, duomenis ir etapą keičia tie, kam suteikta teisė „Keičia“ (visame modulyje arba vienoje misijoje). Etapų eilė laikoma lentelėje `mission_stages`, pavadinimai – `tekstai.js`. Visi pakeitimai įrašomi į misijos žurnalą, jo įrašų ištrinti negalima. Taisyklių bandymai: `supabase/tests/misijos.sql`.

„Parengtis“ – visos komandos dokumentai (kiekvieno galiojimo taisyklė – lentelėje `doc_kinds`), įranga ir atsargos. Narių vardus ir dokumentus mato tik turintys teisę moduliui „Personalas“, kiti – skaičius; pačius narius tvarko Personalas. Misijoje „Kas gali vykti“ įrašomi atsakymai pirmai, antrai ir kitoms rotacijoms; „Siųsti apklausą“ yra tik parodomasis siuntimas (`demo_callout`, veikia tik DEMO bazėje): niekas neišsiunčiama, atsakymai sugalvojami. Pramanyti DEMO nariai: `demo/komanda.sql`. Bandymai: `supabase/tests/parengtis.sql`.

Komandos sudėtis: standartinė laikoma `team_comp` (keičia modulio administratorius lange „Parengtis“), nauja misija gauna jos kopiją (`missions.comp`), kurią laisvai keičia galintys keisti misiją. Skaičius neribojamas; `team_comp.least` tik įspėja misijose. Įrašius pagalbos prašymo laiką, rodomas 72 val. terminas.

Laikas: `missions.tz` – misijos vietos laiko juosta (pasirenkama kuriant misiją, pagal šalį parenkama pati, jei juosta viena), `missions.clocks` – kiti lange rodomi laikrodžiai. Misijos lange laikai rodomi Lietuvos laiku, klinikoje – misijos vietos laiku; klinikos diena prasideda vietos vidurnaktį (`private.mission_today`). Narių dokumentų galiojimas skaičiuojamas Lietuvos laiku (`private.today`).

### Personalas

`personalas.html` (`personalas.js`, `personalas.css`, `personalas.tekstai.js`, modulis `kom`) – narių sąrašas ir nario kortelė `#<narys>`: pareigos, kontaktai, artimieji, dokumentai, pakeitimų žurnalas. Tai vienintelis narių sąrašas: Misijos ima iš jo, savo nekuria. Matantys gauna vardus, pareigas ir dokumentų būseną, kontaktus – tik galintys keisti (`crew_card`). Nuotrauką (`crew_photos`, `crew_photo`, `save_crew_photo`) mato matantys kortelę, keičia galintys keisti; langas ją apkarpo į kvadratą (1000 × 1000 taškų JPG; rodoma apskrita, kaip LEMT gairių komandos pažymėjime) ir pašalina originale buvusius vietos duomenis, saugoma tik dabartinė. Dokumentų kopijos (`crew_files`, funkcijos `crew_file_list`, `crew_file`, `add_crew_file`, `drop_crew_file`): PDF arba nuotrauka iki 5 MB, atidaro galintys keisti, sveikatos dokumentus (`doc_kinds.health`) – tik turintys teisę `svk`; kiekvienas atidarymas įrašomas į `crew_log`. Galinčiam keisti Personalą privalomas kodas iš telefono. Dokumentų taisyklės yra `doc_kinds`: `travel` – be jo vykti negalima, `yearly` – atnaujinamas kasmet, `dated` – būtina galiojimo data, `optional` – gali ir nebūti. Žurnale (`crew_log`, pildo trigeriai) asmens duomenų reikšmių nėra. Pilnos nario anketos ir mokymų dar nėra. Pramanytos kortelės: `demo/korteles.sql`. Bandymai: `supabase/tests/personalas.sql`.

Nario pažymėjimas: `pazymejimas.js` piešia abi puses (SVG, 54 × 85,6 mm) pagal LEMT gaires 6.6, visi užrašai angliški, tą patį vaizdą naudoja nario kortelė, spausdinimas ir paties nario langas `mano.html`. Lentelės `badge_setup` (komandos tekstai, logotipas `lib/<logo>-en.svg`, grąžinimo adresas; be eilutės komanda pažymėjimų neturi) ir `crew_badges` (numeris, datos). Išduoda `issue_badge`, reikia nuotraukos; narys savo pažymėjimą gauna per `my_badge`, kai jo paskyra susieta (`crew.user_id`: tapus nariu per Atranką savaime, kitiems – `link_crew_account`, tik modulio administratorius, nes susieta paskyra laikoma nario ir misijose). Kandidatas pažymėjimo negauna. Misijos rolių kortelės (`personalas.html#roliu-korteles`): rolė ir kontaktai iš `badge_setup`, be asmens duomenų. Spausdinant pasirenkama kryptis (vertikali arba horizontali), visų narių pažymėjimai spausdinami lange `personalas.html#spausdinti` (`team_badges`).

Personalo langai: `personalas.html` – apžvalga (nariai ir, turint teisę „Atranka“, kandidatai), `#nariai` ir `#nariai/<dokumentas>` – sąrašas (tik kam to dokumento trūksta), `#administravimas` – visiems bendri nustatymai (tik modulio administratorius, `crew_setup`, `save_doc_rule`). Komandos dokumentų taisyklės: `doc_kinds` yra bendros visoms komandoms, `doc_rules` – kuo komandos taisyklė skiriasi, komandos pridėtas dokumentas turi `doc_kinds.team_id`. Kode naudoti `private.team_kinds(komanda)`, ne `doc_kinds` tiesiogiai. Iki `from_on` dokumento trūkumas tik primenamas (būsena `laukiama`). Kandidatams tas pats dokumentas pridedamas į `selection_setup` su lauku `from`.

### Paprasto žmogaus langai

Kandidato (`kandidatas.html`) ir nario (`mano.html`) langai skirti žmonėms, kurie sistemos nepažįsta. Bendros dalys – `zmogus.js` ir `zmogus.css` (meniu, eilutė, svarbiausias darbas, failo pasirinkimas), tekstai `zm.*` faile `mano.tekstai.js`.

- Viršuje visada vienas svarbiausias darbas su vienu mygtuku arba aiškus sakinys, kad daryti nieko nereikia. Sąraše spaudžiama visa eilutė, atskirų mygtukų joje nėra.
- Meniu telefone apačioje, kompiuteryje viršuje. Langas parenkamas adresu po `#`, todėl veikia ir naršyklės „Atgal“.
- Nariui be modulių teisių (`ZMOGUS.plain`) `mano` yra pradžios langas: `app` jį ten nukreipia. Kitiems pradžia nesikeičia. Kalba, tema ir slaptažodis – `app#nustatymai`.

### Mano profilis

`mano.html` (`mano.js`, `mano.tekstai.js`) – paties nario langas: ar gali vykti, dokumentai, kontaktai, artimieji, mokymai, pažymėjimas. Atsidaro iš pradžios lango ir vardo meniu, kai paskyra susieta su nario kortele (`crew.user_id`). Migracija `20270815000000_mano_profilis.sql`.

- Kontaktus ir artimuosius narys keičia pats (`save_my_card`), vardą, pareigas ir licencijos numerį – tik Personalas. Išsaugojus artimuosius, įrašoma, kad jie šiandien patvirtinti.
- Pradžioje – nuotrauka, vardas ir baigti mokymai (`my_results`), po jais svarbiausias darbas, užduotys pagal terminą, artimiausi įvykiai ir neprivalomi siūlymai (`offers`): kvietimai, į kuriuos neatsakyta, ir laisvai pasirenkami kursai. Migracija `20270819000000_nario_langas.sql`.
- „Facebook“, „LinkedIn“ ir „Instagram“ saugomi prie kitų kontaktų ir matomi tiems patiems. `private.social` priima nuorodą arba vardą, o saugo tik to tinklo `https` adresą.
- Nuotrauką (`nuotrauka.js`, `save_my_photo`) narys keičia pats, kol neišduotas pažymėjimas; vėliau – tik Personalas.
- Pateiktas dokumentas (`send_my_crew_doc`) laukia lentelėje `crew_doc_sends`, iki patikros galioja ankstesnis. Narys jo atidaryti nebegali, bet gali pakeisti arba atsiimti (`take_back_doc`).
- Tikrina galintis atidaryti kopiją (`private.can_open_file`; sveikatos dokumentus – su teise `svk`): `crew_sends`, `crew_sent_file`, `check_crew_send`. Priėmus dokumentas pereina į `crew_docs` ir `crew_files`, grąžinus failas ištrinamas ir lieka tik priežastis. Laukiantys rodomi Personalo apžvalgoje, nario kortelėje ir „Mano darbuose“ (`my_work`, dalis `kom`).
- Pateikus iš naujo pasikeičia pateikimo numeris, todėl tikrinantis negali priimti failo, kurio nematė.
- Į misijos serverį lentelė nekeliauja. Įjungiant pirma įdiegti funkciją `saugykla`, tada migraciją, tada langus.

Bandymai: `supabase/tests/profilis.sql`.

### Jautrių duomenų peržiūra

Dokumentų kopijos, pilnos anketos ir sveikatos duomenys atiduodami tik per 10 min. nuo kodo iš telefono įvedimo. Kiekviena tokia funkcija, patikrinusi teisę, kviečia `private.open_gate(komanda)`: ji tikrina kodo laiką (JWT `amr`), atidarymų ribą (30 per valandą, 100 per parą) ir pasiekus ribą praneša kitiems sistemos administratoriams. `private.crew_file_data` ją kviečia pati, todėl misijos aplankams jos kartoti nereikia, tačiau **teises turi patikrinti kviečianti funkcija**.

Lange: `kodas.js` paprašo kodo, `backend.js` funkcija `sure` po to užklausą pakartoja. Prieš atidarant naują skirtuką kodo laikas patikrinamas su `EMT.code.fresh()`. Pats narys ar kandidatas įkelto failo atidaryti negali, priimtos anketos atsakymų taip pat nebemato.

### Šifravimas

Dokumentų kopijos (`crew_files`, `candidate_docs`), kursų baigimo pažymėjimai (`training_proofs`), misijos aplankų failai (`mission_doc_files`) ir pilnos anketos atsakymai (`member_forms.sealed`, `sealed_health`) bazėje laikomi tik užšifruoti (AES-256-GCM). Raktą turi tik serverio funkcija `supabase/functions/saugykla`.

- **Įdiegimas:** 1) `raktas.html` sukurkite raktą ir padėkite atsargines kopijas, 2) įrašykite jį „Supabase“ → „Edge Functions“ → „Secrets“ vardu `LEMTIS_RAKTAS`, 3) įdiekite funkciją `saugykla`, išjungę „Verify JWT“, 4) paleiskite migraciją `20270402000000_sifravimas.sql`. **Praradus raktą, dokumentų atkurti neįmanoma.**
- Funkcija teisių nesprendžia: bazę kviečia prisijungusio žmogaus vardu, o teises, kodą ir ribas tikrina bazė. Kreipiantis tiesiai į bazę gaunamas tik šifruotas turinys.
- Naujas modulis: lentelės stulpeliui `check (private.sealed_type(data) is not null)`, tipą imti iš `private.sealed_type`, funkcijos vardą įrašyti į `DO` faile `saugykla/index.ts` (`file` arba `put`), naršyklėje kviesti per `safe`.
- **Nuo ko saugo:** nuo pavogtos bazės, jos atsarginės kopijos ar skaitymo prieigos. **Nuo ko nesaugo:** nuo perimtos „Supabase“ paskyros (ten ir raktas) arba įsilaužėlio, kuris bazę gali ir keisti: jis galėtų susikurti sau teises.
- Nešifruojama: vardai, pareigos, kontaktai, galiojimo datos, failų pavadinimai, nuotraukos, pasirašyti komandos sudėties lapai.
- Keičiant raktą, senas laikinai įrašomas `LEMTIS_RAKTAS_SENAS`. Senų įrašų peršifravimo dar nėra.
- Misijos serveryje funkcijos nėra, narių dokumentai į serverį nekeliauja.

### Atranka

`atranka.html` (modulis `atr`) – kandidatų sąrašas, kandidato kortelė ir nustatymai; `kandidatas.html` – paties kandidato puslapis. Teisė: mato (vardai ir etapai), keičia (veda atranką), administruoja (dar ir nustato etapus bei dokumentų sąrašą). Vedančiam atranką privalomas kodas iš telefono (`private.strong`).

Pokalbis (`pokalbis.js`, lentelė `interviews`): Atrankos nustatymuose parenkamas etapas (`talk_stage`) ir klausimų šablonas (`talk`). Pokalbis planuojamas (`plan_talk`), pažymimas nereikalingu (`skip_talk`) arba neįvykusiu (`miss_talk`), po jo įrašomas rezultatas (`save_talk`). Kandidatas mato tik laiką, vietą ir kas kalbins. Suplanuotas pokalbis rodomas pradžios lange „Diena“ (`private.home_days`) ir „Mano darbuose“ (`private.work_talks`). Užrašai duomenų bazėje nešifruojami. Nutraukus atranką jie ištrinami, lieka tik išvada.

- Etapai ir dokumentai yra komandos nustatymas (`selection_setup`), kode jų nėra. Lietuvos EMT komandos pradinis sąrašas įrašytas migracijoje.
- Prieiga: `invite_candidate` grąžina vienkartinį raktą (bazėje lieka tik maiša, galioja 7 dienas), nuoroda `kandidatas.html#k=…`. Paskyrą sukuria funkcija `team` (`join_info`, `join`); turinčiam paskyrą nauja nuoroda keičia tik slaptažodį ir neveikia, jei žmogus jau turi kitų teisių. Laiškų sistema nesiunčia.
- Kopija (PDF, JPG, PNG iki 5 MB) laikoma `candidate_docs.file` ir po patikros pašalinama, nebent komanda įjungė „Palikti priimtų dokumentų kopijas“. Kiekvienas atidarymas įrašomas į `candidate_log`.
- Pildomas prašymas: dokumentas su forma (`selection_setup.docs[].paper`, tekstas tik duomenų bazėje) kandidato puslapyje užpildomas, `prasymas.js` naršyklėje sukuria PDF (šriftas `lib/serif.js`), kandidatas jį pasirašo elektroniniu parašu arba ranka ir įkelia. Įrašyti duomenys į duomenų bazę nepatenka, saugomas tik įkeltas užšifruotas failas. Tikrinant rodoma, kas įrašyta PDF elektroninio parašo sertifikate (`PRASYMAS.signers`); paties parašo galiojimas netikrinamas.
- Iš paskutinio etapo `make_member` sukuria narį Personale: perkelia kontaktus, priimtus dokumentus ir jų kopijas (`private.member_files`), paskyra lieka ta pati (`crew.user_id`).

Kandidato langas (migracija `20270818000000_kandidato_langas.sql`): prie dokumento nustatymuose galima įrašyti `why` (kam reikia), `wher` (kur gauti), `fits` (kas tinka), o `selection_setup.help` – atranką vedančio žmogaus kontaktus, rodomus lange „Pagalba“.

#### Pilna nario anketa

Kandidatas ją pildo savo puslapyje nuo komandos pasirinkto etapo, dalis bet kuria tvarka (`kandidatas.html#anketa`), atsakymai išsaugomi pereinant tarp langų; vedantis atranką priima arba grąžina. Lentelė `member_forms`, funkcijos `my_form`, `check_my_form`, `store_form`, `candidate_form`, `check_form`, `crew_form`, `form_health`.

- Dalys ir klausimai yra komandos nustatymas (`selection_setup`: `form`, `form_stage`), kode jų nėra. Klausimas su `map` tapus nariu įrašomas į nario kortelę, su `when` rodomas tik nurodytai atsakius į kitą tos dalies klausimą, `prep` – ką pasiruošti.
- Sveikatos dalys (`health`) saugomos atskirame stulpelyje (`sealed_health`). Jas mato tik turintys teisę „Narių sveikata“ (modulis `svk`, lygiai tik nemato ir mato), kurią duoda tik sistemos administratorius ir kuriai būtinas kodas iš telefono. Vedantis atranką mato tik tai, kad jos užpildytos. Kiekvienas atidarymas įrašomas į `candidate_log`.
- Nutraukus atranką atsakymai ištrinami. Tapus nariu anketa lieka prie nario (`member_forms.crew_id`).
- Rodymas bendras: `anketa.js`, tekstai `anketa.tekstai.js`.

Pasikeitus `supabase/functions/team`, funkciją reikia įdiegti iš naujo. Bandymai: `supabase/tests/atranka.sql`.

### Misijos dalys ir rotacijos

Misijos lange dalys sugrupuotos: Administravimas, Veikla vietoje, Klinikos veikla, Logistika (sąrašas `PARTS` faile `misijos.js`, pavadinimai `mis.partGroups` ir `mis.partList`). Nauja dalis pridedama į vieną iš grupių. Visų rotacijų langas `misijos.html#<misija>/rotacijos`: būsenos, apklausa „Kas gali vykti“ ir komandos sudėtis.

Išvykusios rotacijos užraktas (migracija `20270701000000_rotaciju_uzraktas.sql`): lentelės `mission_leads`, `rotation_locks`, `team_changes`, funkcijos `mission_brief`, `set_mission_lead`, `team_depart`, `team_undepart`, `team_change`, `team_decide`.

- Misijos vadovą įrašo Misijų arba sistemos administratorius, vadovu gali būti tik galintis keisti tą misiją.
- Rotacija užsirakina pažymėjus, kad išvyko: jos lange arba pirmą kartą išvykus žmonių kelionės atkarpai. Vien krovinio atkarpa neužrakina. Kitos rotacijos lieka laisvos.
- Užrakintos rotacijos žmones prideda ar išbraukia misijos vadovas, kiti gali tik prašyti jo leidimo. Priežastis būtina.
- Pasirašytas nuorašas ir kopija nekeičiami, pakeitimai saugomi atskirai ir spausdinami po sudėtimi.

Bandymai: `supabase/tests/rotacijos.sql`.

### Bendri dokumentai

`bendri.html[#<dokumentas>]` (`bendri.js`, `bendri.css`, `bendri.tekstai.js`, modulis `bib`) – SOP, tvarkos, formos visai komandai ir prašymas su jais susipažinti iki termino. Migracija `20270717000000_bendri_dokumentai.sql` (pradžioje surašytos taisyklės), lentelės `lib_docs`, `lib_files`, `lib_reads`, funkcijos `lib_*`. Kiti dokumentai yra kitur: misijos aplankai – `dokumentai.html`, narių asmeniniai – Personale.

- Skaito visa komanda be jokios teisės (`private.lib_people`, lange `team.lib`), kandidatai – ne. Teisė `bib`: „Keičia“ kelia dokumentus ir mato skaičius, „Administruoja“ dar mato vardus, primena ir atsisiunčia ataskaitą. Lygio „Mato“ nėra.
- Susipažįstama su konkrečia versija. Įkeliant naują pasirenkama, ar prašyti visų iš naujo (`lib_docs.must_no`). „Susipažinau“ priimama tik atidarius naujausią versiją.
- Vėliau už prašymą atsiradęs žmogus turi bent 14 dienų.
- Laiškų ir SMS sistema nesiunčia: primenama pradžios lange ir „Mano darbuose“ (`private.work_reads`), o „Priminti“ paruošia laišką administratoriaus pašto programai.
- Failai šifruojami kaip kiti, todėl pakeitus sąrašą `DO` funkciją `saugykla` reikia įdiegti iš naujo. Kodo iš telefono skaitantiems nereikia, todėl asmens ir pacientų duomenų čia nekelti.
- Į misijos serverį nekeliauja.

Bandymai: `supabase/tests/bendri.sql`.

### Komandos sudarymas

Misijos dalis `sudarymas.html#<misija>/<rotacija>`: kas vyksta, kokiomis pareigomis ir kas tai patvirtino. Lentelės `team_sheets`, `team_picks`, `team_notices`, funkcijos `team_state`, `team_pick`, `team_unpick`, `team_answer`, `demo_team_notice`, `team_submit`, `team_approve`, `team_reopen`, `team_file`.

- Parinkti galima tik atsakiusį „gali“ ir tik į jo pagrindines arba papildomas pareigas. Vietų skaičius imamas iš misijos sudėties.
- Pateikti misijos sudėties negalima, jei bent vienas parinktas žmogus neturi galiojančių dokumentų. Pratybose tik įspėjama.
- Pateikta sudėtis užrakinama ir išsaugoma nuorašu, iš jo spausdinamas lapas pasirašyti. Atrakinus patvirtinimas nebegalioja.
- Vardus mato tik galintys keisti misiją, kiti mato tik skaičius. Žurnale vardų nėra.
- Pranešimas parinktiems yra parodomasis: niekas neišsiunčiama, veikia tik DEMO aplinkoje.

Bandymai: `supabase/tests/sudarymas.sql`.

### Vykimas ir atvykimas

Misijos dalis `vykimas.html#<misija>/<rotacija>/<skirtukas>[/<narys>]`. Lentelės `trip_*`, funkcijos `trip_state`, `trip_save_leg`, `trip_mark_leg`, `trip_save_info`, `trip_save_bag`, `trip_pack`, `trip_add`, `trip_save_item`, `trip_save_task`.

- Kelionė skaidoma atkarpomis (žmonės, krovinys arba kartu), laikas saugomas su išvykimo ir atvykimo vietos juosta. Vėlavimas skaičiuojamas lange.
- Vykstantieji imami iš komandos sudarymo. Nario misijos profilyje yra krepšiai su svoriu, ką turi pasiimti ir dokumentų būklė iš Personalo. Kopijos čia nelaikomos.
- Vardus, krepšius ir atsakingus mato tik galintys keisti misiją, kiti mato skaičius.
- Krovinio svoris imamas iš Inventoriaus siuntų, priskirtų misijai (`private.box_weight`), prie jo pridedami narių krepšiai.
- Siūlomi sąrašai („Ką pasiimti“, dokumentai, atvykimo darbai) yra tekstuose `vykimas.tekstai.js` ir į bazę patenka tik žmogui pažymėjus.
- Misijos serveryje šios dalies dar nėra.

Bandymai: `supabase/tests/vykimas.sql`.

### Misijos dokumentai

Misijos dalis `dokumentai.html#<misija>[/<aplankas>]`, be misijos rodomas žmogui prieinamų misijų sąrašas. Lentelės `folder_templates` (komandos aplankų struktūra), `mission_folders`, `folder_rights`, `mission_docs`, `mission_doc_files`, `folder_log`, funkcijos `folder_*` ir `doc_*`.

- Sukūrus misiją arba pratybas, aplankai atsiranda patys pagal komandos struktūrą. Kuriantysis mato visą struktūrą, gali atsisakyti aplankų, pridėti savų ir nustatyti teises (`create_mission_folders`), taip pat įsiminti tai kitoms misijoms. Kiekvienas turi pastovų raktą (`key`): pagal jį sistema žino, kur dėti dokumentą, net jei aplankas pervadintas.
- Lygiai: nemato, mato, papildo (taiso ir trina tik savo), taiso visus, trina visus. Aplankas turi teisę visiems misijos nariams ir atskiras teises žmonėms; poaplankis be savo nustatymo naudoja aukštesnio.
- Misijos narys yra patvirtinęs dalyvavimą arba esantis pateiktoje sudėtyje. Jam nereikia Misijų modulio teisės. Vien matantys misiją aplankų nemato, galintys ją keisti tvarko viską.
- Sistemos padedami dokumentai (`private.folder_auto`): pasirašyta komandos sudėtis, narių pasų ir vairuotojo pažymėjimų kopijos iš Personalo. Naujo modulio dokumentai pridedami čia. Sveikatos dokumentų aplankuose nėra.
- Narių dokumentų aplankai yra griežti (`strict`): numatytai prieinami tik galintiems keisti misiją, failams atidaryti būtinas ką tik (per 10 minučių) įvestas kodas iš telefono, galioja ta pati atidarymų riba (`private.open_gate`), atidarymas įrašomas į aplankų žurnalą.
- Failai iki 5 MB, tipas tikrinamas pagal turinį. Nauja versija senosios neištrina, ištrintą dokumentą gali grąžinti galintys keisti misiją.
- Pacientų duomenų į aplankus nekelti.

Bandymai: `supabase/tests/aplankai.sql`.

### Inventorius

Langas `inventorius.html`: dėžės, prekės, galiojimas, siuntos. Lentelės `inv_*`, funkcijos `inv_state` (visas matomas sąrašas), `inv_history`, `inv_save_product`, `inv_save_box`, `inv_save_lot`, `inv_move_lot`, `inv_set_norm`, `inv_check_box`, `inv_save_ship`, `inv_ship_boxes`, `inv_scan`, `inv_save_setup`.

- Sąrašas vienas visai komandai, prie partijos nurodomas savininkas. Savininkų sąrašas ir galiojimo įspėjimo riba yra komandos nustatymas (`inv_setup`).
- Teisė `inv`: mato, pildo ir skenuoja, administruoja (tvirtina supakuotas dėžes, keičia nustatymus).
- Kontroliuojami vaistai matomi tik turint atskirą teisę `kvs` (nemato arba mato, būtinas kodas iš telefono). Kitiems pranešama tik tai, kad siuntoje jų yra.
- Kiekis skaičiuojamas vienetais arba, pažymėjus, pakuotėmis. Jei pakuotės dydis nežinomas, su norma nelyginama.
- Pakeitus patikrintos dėžės turinį, patvirtinimas panaikinamas.
- QR kode yra dėžės adresas `inventorius.html#d/<dėžė>`: jį atidaro ir paprasta telefono kamera. Skenavimui programoje naudojama `lib/jsqr.js`, kodams piešti `lib/qrcode.js`. Skenuojant reikia interneto.
- Pramanyti pradiniai duomenys: `demo/inventorius.sql`. Tikrų sąrašų į saugyklą nekelti.

Bandymai: `supabase/tests/inventorius.sql`.

### Mokymai

Langas `mokymai.html`: nario kursai, kas ką baigė ir kursų kūrimas. Lentelės `trainings`, `training_parts`, `training_files`, `training_marks`, `training_going`, `training_passes`. Migracija `20270720000000_mokymai.sql`.

- Kursas sudarytas iš dalių: dokumentas (PDF, vaizdas, „Office“, iki 5 MB), vaizdo seminaras (data ir nuoroda), klausimai, vieta vaizdo įrašui. Pačių vaizdo įrašų dar nėra, ir kursui baigti šios dalies nereikia.
- Teisė `mok`: mato, kas baigė; kuria, skelbia ir primena; administruoja (dar nuima nuo skelbimo). Nariui ir kandidatui teisės nereikia: jie gauna tik paskelbtus savo komandos kursus (`my_training`), kandidatas – tik skirtus kandidatams.
- Teisingi atsakymai nariui nesiunčiami, juos tikrina `my_training_mark`.
- Baigimo įrašas nekeičiamas. Likus 60 dienų iki galiojimo pabaigos (trumpam galiojimui – ketvirčiui laiko) kursą galima baigti iš naujo.
- Priminimas rodomas nebaigusiųjų pradžios lange, laiškai nesiunčiami. Ne dažniau kaip kartą per dieną.
- Nebaigtas kursas išvykti į misiją netrukdo, baigti kursai matomi nario kortelėje (`member_training`).
- Mokymų failai nešifruojami, jiems skirta iki 150 MB komandai. Asmens duomenų ir pacientų nuotraukų nekelti.

**Programos ir tęstiniai mokymai** (migracija `20270724000000_mokymu_programos.sql`, lentelės `training_programs`, `training_program_items`):

- Kurso dalys dar gali būti tekstas, kursas kitoje svetainėje (žmogus pats pažymi, kad baigė) ir praktiniai mokymai (`meet`), kuriuos patvirtina tik instruktorius mygtuku „Pažymėti baigusius“ (`training_record`).
- Programa yra kursų rinkinys. Kam skirta programa, tam prieinami ir jos kursai, o privalomos programos kursai tampa privalomi. Tęstinė programa (`months`) savo žmonėms sutrumpina kursų galiojimą (`private.training_end`), taip pat seniau baigtiems.
- `training_passes` yra **vienintelis įrašas**, kad žmogus baigė mokymus. Jis siejamas su paskyra, nariu arba kandidatu, todėl paskyros nereikia, o kandidatui tapus nariu įrašai pereina į nario kortelę (`member_training`, `member_programs`).
- Kita dalis (pavyzdžiui, mokymų grupė) įrašą kuria per `private.training_give(..., p_ref)` ir atšaukia per `private.training_untake`. Su tuo pačiu `p_ref` antras įrašas nesukuriamas.

**Baigimo pažymėjimai** (migracija `20270813000000_kursu_pazymejimai.sql`, lentelė `training_proofs`):

- Kursui, kuriam reikia pažymėjimo (`trainings.proof`, naujam kursui kitoje svetainėje siūloma iš karto), žmogus prisega PDF ar nuotrauką (`my_proof_send`). Kursas baigtas tik instruktoriui jį patvirtinus (`training_proof_check`), baigimo data – nurodyta pažymėjime. Grąžinant būtina priežastis.
- Prie kito baigto kurso pažymėjimą prisegti galima, bet nebūtina. Instruktorius gali prisegti ir už žmogų (`training_proof_add`).
- Eilutė priklauso žmogui, kol kursas nebaigtas, o atsiradus įrašui `training_passes` pereina prie jo (trigeris `proof_joined`). Atšaukus įrašą, ištrinamas ir pažymėjimas.
- Failai šifruojami, todėl prieš migraciją iš naujo įdiekite funkciją `saugykla`. Atidaro (`training_proof`) keičiantys Mokymus arba Personalą, su kodu iš telefono. Dėl to teisei `mok` „Keičia“ kodas iš telefono privalomas (`private.strong`).
- Laukiantys patikrinimo rodomi „Mano darbuose“ (`private.work_proofs`).

**Kvietimai į mokymus** (migracija `20270816000000_mokymu_kvietimai.sql`, lentelės `training_calls`, `training_call_files`, `training_call_answers`, langas `kvietimai.js`):

- Kai kviečia kita organizacija, keičiantis Mokymus įrašo kvietimą (`training_call_save`) ir paskelbia. Narys, kuriam jis skirtas, pradžios lange ir Mokymuose atsako „Noriu“, „Galbūt“ arba „Negaliu“ (`my_call_answer`). Kandidatai kvietimų nemato.
- Po atsakymų termino galima tik atsisakyti. Pakeitus datą ar vietą (`moved_at`), atsakiusieji prašomi patvirtinti iš naujo.
- Atrinkti (`picked`) savo rezultatą mato tik pranešus (`told_at`). Kitų atsakymų narys nemato niekada, pastabas mato tik keičiantys Mokymus, dokumentų būklę – tik matantys Personalą.
- Po mokymų pažymimi dalyvavusieji (`training_call_done`): sukuriamas nepaskelbtas kursas be dalių ir įprasti `training_passes` įrašai su `ref = 'call:<id>'`. Pažymėjimą dalyvis prisega iš kvietimo.

**Mokymų svečiai** (migracija `20270817000000_mokymu_sveciai.sql`, lentelė `training_guests`, puslapis `svecias.html`): lektorius ar kita organizacija, siūlanti komandai mokymus.

- Svečias nėra komandos žmogus: `team_people` įrašo neturi, todėl visos kitos funkcijos jam atsako kaip pašaliniam. Savo mokymus gauna tik per `my_guest`, `guest_call_save`, `guest_call_to`, `guest_call_file`. Kuriant naują funkciją teisę visada tikrinti per komandą: bandymas `sveciai.sql` svečio vardu iškviečia visas viešas funkcijas ir skaito visas lenteles.
- Svečius prideda, kviečia ir išjungia administruojantis Mokymus (`training_guest_save`, `training_guest_invite`, `training_guest_active`). Prieiga galioja iki nurodytos dienos, ne ilgiau kaip metus. Nuoroda `svecias#k=…` vienkartinė, 7 dienų, kaip ir kandidato; paskyrą sukuria ta pati funkcija `team`.
- Svečio mokymai yra tas pats kvietimas (`training_calls.guest_id`): juodraštis, pateikta (`offered`), tada keičiantis Mokymus paskelbia arba grąžina su paaiškinimu (`training_call_back`). Svečio juodraščių komanda nemato, o paskelbto kvietimo svečias keisti nebegali.
- Norinčių ir vykstančių svečias mato tik skaičių. Vykstančių vardus – tik kai komanda leidžia (`training_call_share`) ir atranka jau pranešta.

Bandymai: `supabase/tests/mokymai.sql`, `supabase/tests/programos.sql`, `supabase/tests/pazymejimai.sql`, `supabase/tests/kvietimai.sql`, `supabase/tests/sveciai.sql`.

### Aktyvios misijos (nario langas)

`aktyvios.html` (`aktyvios.js`, `aktyvios.tekstai.js`), nuoroda atsiranda pradžios lange. Migracija `20270709000000_aktyvios_misijos.sql`, funkcijos `my_trips` ir `my_pack`.

- Narys be teisės į Misijas mato savo keliones: išvykimą, ko trūksta, ką pasiimti, savo krepšius ir informaciją vykstantiems. Kitų narių duomenų čia nėra.
- Kelionė atsiranda, kai dalyvavimas patvirtintas arba sudėtis pateikta tvirtinti (`private.trip_told`). Parinktas, bet nepaklaustas narys nieko nemato.
- „Pasiėmiau“ žymisi pats narys, ta pati žyma matoma lange „Vykimas ir atvykimas“.

Bandymai: `supabase/tests/aktyvios.sql`.

### Misijos uždarymas ir archyvas

Misijos lange (`misijos.js`), kai etapas yra „Po misijos“. Migracija `20270708000000_misijos_uzdarymas.sql`, lentelė `mission_closings`.

- Uždaro ir vėl atidaro misijos vadovas, Misijų arba sistemos administratorius. Atidarant būtina priežastis. Misijos, kuri yra misijos serveryje, uždaryti negalima.
- Uždarytos misijos duomenys tik skaitomi. Tai užtikrina trigeris `closed_lock` kiekvienoje misijos lentelėje. **Nauja lentelė su misijos duomenimis turi gauti šį trigerį**, tai tikrina bandymas.
- Nerakinama: žurnalai, teisės matyti misiją ir aplankus, inventorius.
- Archyvas (`misijos.html#archyvas`) – būsena, kai misija uždaryta ir nuo jos pabaigos praėjo 90 dienų. Niekas netrinama ir neperkeliama.
- Kitų misijos dalių languose uždarymą parodo `uzdaryta.js`.

Bandymai: `supabase/tests/uzdarymas.sql`.

### Klinika

`klinika.html#<misija>` (`klinika.js`, `klinika.css`, `klinika.tekstai.js`) – viena iš misijos dalių, atidaroma misijos lange iš sąrašo „Misijos dalys“ (kita dalis pridedama `tekstai.js` sąraše `mis.partList`). Dabar yra registracija, skubus pacientas, eilė, rūšiavimas, apsilankymo baigimas su žymomis ataskaitai, dienos ataskaita (juodraštis) ir kortelės laukų nustatymai; gydytojo apžiūros, vaistų, perdavimo ir nuorašo dar nėra.

- **Veikia tik DEMO bazėje** (`public.demo_aplinka`). Tikriems pacientams reikia įstaigos sprendimo, duomenų apsaugos įvertinimo, nepriklausomos saugumo patikros ir kodo iš telefono visai klinikos komandai.
- Kliniką atidaro ir jos vadovą skiria Misijų modulio administratorius. Pareigos: klinikos vadovas (medicinos grandies vadovas), valdymo grandis (komandos vadovas ir pavaduotojas, tik skaito), medikas, registracija (`clinic_staff`). Nepaskirti žmonės, ir administratoriai, mato tik skaičius.
- `clinic_*` lentelės tiesiogiai neskaitomos, tik funkcijomis. Žurnale (`clinic_log`) įrašomi pakeitimai ir kortelių atidarymai, jo įrašų ištrinti negalima.
- Kortelės laukai komandos (`clinic_templates`): kiekvienas pakeitimas yra nauja versija, pradėta kortelė lieka su savo versija. Laukų sąrašas pagal LEMT kortelę – `clinic_field_defs`.
- Paciento numeris: trys misijos raidės, diena, eilės numeris.
- Pacientas be vardo gauna numerį „Nežinomas 1, 2, 3…“, misijoje jis nesikartoja (`clinic_visits.unknown_no`).
- Įrašius gimimo datą, amžius apskaičiuojamas naršyklėje. Medikas po registracijos iškart pereina į rūšiavimą tame pačiame lange („Registruoti ir rūšiuoti“).
- Baigdamas apsilankymą medikas pažymi MDS eilutes (`clinic_finish`): bent vieną būklę, ryšį su įvykiu ir vieną baigtį. Žymos yra kortelės duomenyse (`clinic_visits.data`, raktas `mds`), todėl su kortele keliauja ir iš misijos serverio.
- Užkrečiamųjų ligų atranka (`scr`) privaloma registruojant, skubiam pacientui įrašoma vėliau (`clinic_screen`), ją gali pildyti ir registracija. Bent vienas požymis – eilėje žyma „galimai užkrečiamas“, kol medikas nurodo, ar izoliuoti.
- Gydytojo dalis: apžiūra (`clinic_save_doc`) ir įrašų sąrašai – matavimai, tyrimai, žaizdos (`clinic_add`). Laukų sąrašas tik vienas, `private.clinic_parts()`, iš jo sudaromas ir langas. Įrašas nekeičiamas ir netrinamas: klaidingas pažymimas su priežastimi (`clinic_void`). Viskas laikoma `clinic_visits.data`, registracija šios dalies nemato.
- Vaistai ir skiepai: sąrašai `rx`, `given`, `vax` rašomi ta pačia `clinic_add`, taisykles (namo iki 3 dienų, antras žmogus, alergija, kontroliuojamas vaistas) tikrina `private.clinic_med`. Langas `klinika.html#<misija>/vaistai` (`clinic_meds`): skiepus mato medikai, kontroliuojamų vaistų panaudojimus – klinikos vadovas ir valdymo grandis, patikrą žymi klinikos vadovas (`clinic_cd_check`). Popierinio registro tai nepakeičia. Alergijų grupės – `private.clinic_allergy_groups()` (**laukia gydytojo patikros, sąrašas nepilnas**); langas gauna tą patį sąrašą. Kontroliuojamų vaistų žodžiai – `private.clinic_med_parts()`, raktas `auto`.
- Siuntimas, kontrolė ir lapai pacientui: laukus nurodo `private.clinic_out_parts()`, viskas kortelės duomenyse (`ref`, `ctrls`, `slips`). Siuntimą rašo `clinic_save_ref`, išvykimą, priėmimą ir atšaukimą – `clinic_ref_step`; ko trūksta, skaičiuoja `private.clinic_ref_lack` (trūkstant išvykti galima, bet būtina priežastis). Kontrolės baigtis – `clinic_ctrl_done`, misijos sąrašas – `klinika.html#<misija>/kontrole` (`clinic_followup`). Pacientui atiduotas lapas (`slips`) įrašomas toks, koks buvo, todėl jį galima atspausdinti dar kartą. Spausdinamų lapų užrašai lietuvių, anglų ir ispanų kalbomis – `klinika.lapai.js` (**vertimas darbinis, laukia mediko patikros**); mediko tekstų sistema neverčia.
- Gimimai, mirtys ir skysčiai: laukus nurodo `private.clinic_life_parts()`, įrašai kortelės duomenyse (`births` motinos kortelėje, `deaths`, `fluids`), taisyklės `private.clinic_life`. Naujagimio kortelę iš gimimo įrašo sukuria `clinic_newborn` (susieta su motinos), registrus ir trūkstamus mirties įrašus grąžina `clinic_registers`. Pažymos ir registrai spausdinami iš `klinika.lapai.js` (SOP priedai 23–27 ir 80).
- Dienos ataskaita `klinika.html#<misija>/ataskaita/<diena>` (`clinic_report`) kaskart suskaičiuojama iš tą dieną misijos vietos laiku baigtų apsilankymų, vardų joje nėra. Mato klinikos vadovas ir valdymo grandis, tvirtina klinikos vadovas (`clinic_report_approve`); patvirtinti skaičiai lieka žurnale (`clinic_log`, `report`), pataisymas – naujas patvirtinimas su priežastimi. Eilutės sutikrintos su PSO apibrėžimais (SOP 16 priedas) ir LEMT dienos ataskaitos forma (13 priedas), vertimas darbinis.
- 17 ir 19–22 eilutės priklauso nuo misijos rinkinio (`set_clinic_mds`, žurnalo įrašas `mds_set` su diena, nuo kurios galioja): `ukr` – kaip LEMT kortelėje, `std` – bendra PSO forma, kur 17 yra hemoraginė karštligė, o 19–22 parenka EMTCC.
- Jei iš misijos serverio kortelės į debesį nesiunčiamos, debesyje ataskaita būtų nepilna: tada ją rodyti tik serveryje.

Bandymai: `supabase/tests/klinika.sql`.

### Išvykos į užduotis

`isvykos.html#<misija>[/<išvyka>]` – kas misijos metu išsiųstas iš bazės, kas leido ir kada grįš. Komandos kelionė iš Lietuvos yra atskirai („Vykimas ir atvykimas“). Taisyklės ir jų priežastys aprašytos migracijos `20270714000000_isvykos.sql` pradžioje.

- Būsenos: `plan` → `asked` → `allowed` → `out` → `done`; dar `refused` ir `cancelled`. Atšaukus jau išvykusius (`recall_at`), išvyka lieka `out`, kol budintis patvirtina grįžimą.
- Budintis – `mission_duty`: budėjimas galioja jį priėmus, perduodant ankstesnis budi, kol naujas priima.
- Vėlavimo laipsnį skaičiuoja `private.outing_alert` ir `alertOf` faile `isvykos.js`: keičiant vieną, keisti ir kitą. Langas duomenis atnaujina kas 20 s. Žinutės niekam nesiunčiamos.
- Laikai ir privalomų daiktų sąrašas – `outing_rules`, atskirai kiekvienai misijai. Kol neišsaugota, galioja reikšmės iš `private.outing_rule`; daiktų sąrašas jose yra pavyzdys.
- Vietas ir vardus mato budintis, galintys keisti misiją ir patys vykstantieji; kiti misijos nariai – tik suplanuotų išvykų vietą, laiką ir skaičių; stebėtojai – tik skaičius. Todėl į misijos žurnalą vieta ir priežastis nerašoma.
- Automobilio patikra (SOP ANNEX87) – `outing_events` įrašas `car`: galioja parą ir tik tam pačiam automobiliui; be jos išvykti neleidžia `outing_rules.car_check`, o radus trūkumų išvykimą pažymi budintis arba vadovas. Vietos vertinimas (ANNEX74) – įrašas `site`, neprivalomas. Punktų kodai: `private.car_items` ir `isvykos.tekstai.js`. Migracija `20270724000000_isvyku_patikros.sql`.
- Patikrą ir eismo įvykį pateikia bet kuris kelionės dalyvis: iš išvykos, iš komandos kelionės atkarpos (`vykimas.html`) ir iš nario lango (`aktyvios.html`). Dialogai bendri – `patikra.js`. Atkarpų patikros – `leg_checks`, įvykis siejamas per `mission_incidents.outing_id` arba `leg_id`, jį mato ir papildo visi kartu važiavę (`private.incident_on`). Migracija `20270726000000_patikros_kelioneje.sql`.
- Trumpi išėjimai („Išeinu trumpam“) ir darbas klinikoje – `away`, vietos ir laikai `away_rules` (migracija `20270715000000_trumpi_isejimai.sql`): be leidimo ir be grįžimo patvirtinimo, vienu metu žmogus yra vienoje vietoje, o išvykus į užduotį trumpas išėjimas užbaigiamas trigeriu. Įrašai netrinami, bet budintis mato tik pastarosios paros, narys – tik savo. Dalių tvarką kiekvienas keičia sau (`localStorage`).
- Į misijos serverį išvykos dar nekeliauja, todėl jame šis langas ir nuorodos į jį nerodomi (`EMT_CONFIG.base`).
- Bandymai: `supabase/tests/isvykos.sql`.

### Misijos užduotys

`uzduotys.html#<misija>` – vienkartiniai ir kasdien pasikartojantys darbai vietoje. Vykimo ir atvykimo darbai (`trip_tasks`) yra atskirai. Taisyklės aprašytos migracijos `20270721000000_misijos_uzduotys.sql` pradžioje.

- `mission_jobs` – užduotis, `mission_job_marks` – jos žymėjimas konkrečią dieną. Diena skaičiuojama misijos vietos laiku (`private.job_day`).
- Skiria galintis keisti misiją, jos vadovas ir budintis. Pažymi tas, kam skirta, arba galintis skirti. Kiti nariai svetimų užduočių nemato, stebėtojai mato, bet nežymi.
- Kasdienė užduotis, kurios šiandienos laikas jau praėjęs, prasideda rytoj. Atgal galima pažymėti tik vakarykštę.
- Niekas netrinama: išimta užduotis ir jos žymėjimai lieka bazėje su `active = false`, bet lange neberodomi. Kasdienių „atlikta“ į misijos žurnalą nerašoma.
- Pavyzdžiai lange („Pridėti iš pavyzdžių“) yra tik pasiūlymas, tai ne SOP sąrašas.
- Į misijos serverį užduotys dar nekeliauja, todėl jame šis langas nerodomas (`EMT_CONFIG.base`).
- Paruošti sąrašai (migracija `20270731000000_uzduociu_sarasai.sql`): `list` ir `step` stulpeliai, sąrašas pridedamas iš `job_templates` per `job_list`, išimamas per `job_list_off` (pažymėti darbai lieka). Sąrašų turinys laikomas tik duomenų bazėje, į saugyklą nekeliamas. Eilė tik rodoma. Visą sąrašą mato visi misijos nariai, „Mano darbuose“ – tik artimiausias savo darbas.
- Užduotis gali būti skirta kelioms rolėms ir keliems žmonėms (migracija `20270806000000_uzduotis_keliems.sql`, `roles` ir `crew_ids`). Žymėjimas vienas visiems. `role` ir `crew_id` lieka tik senesnėms užduotims.
- Bandymai: `supabase/tests/uzduotys.sql`.

### Įvykių registras ir incidentai

`registras.html#<misija>` – komandos veiklos registras: laiškai, skambučiai, vizitai, susitikimai su užrašais, ataskaitos, darbo dienos pradžia ir pabaiga, svarbūs įvykiai ir incidentai. Tai ne vartotojų veiksmų žurnalas. Taisyklės aprašytos migracijos `20270722000000_ivykiu_registras.sql` pradžioje.

- `mission_events` – ranka įrašyti įvykiai, `mission_event_old` – ankstesni jų variantai (nekeičiami). Išimtas įrašas lieka su `active = false`.
- Išvykos, budėjimas, kelionės atkarpos ir misijos etapai antrą kartą nerašomi: juos iš savo lentelių paima `private.event_auto`. Trumpi išėjimai neįtraukti.
- Visą registrą mato valdymo grupė, budintis, misijos vadovas ir galintys keisti misiją, kitas narys – savo įrašus, stebėtojai turinio nemato (`private.event_who`).
- `mission_incidents` ir `mission_incident_notes`: pirmas pranešimas nekeičiamas, tik papildomas. Visus incidentus mato misijos vadovas, pavaduotojas ir saugumo karininkas (jiems rodoma ir „Mano darbuose“), pranešęs narys – savo. Kol vadovas nepaskirtas, juos mato modulio administratorius. Uždarant misiją matomas tik neužbaigtų skaičius.
- `report = true` įrašai rodomi skyriuje „Dienos ataskaitai“, kol kas tik kopijavimui.
- Žinučių sistema nesiunčia. Į misijos serverį registras dar nekeliauja (`EMT_CONFIG.base`).
- Pagal SOP formas (migracija `20270723000000_registro_formos.sql`): laiškai numeruojami atskirai gauti ir išsiųsti (išimto numeris neatiduodamas), susitikimas turi vietą, trukmę, vedusį žmogų ir kito laiką. Incidento sužeistieji, žala ir liudytojai pildomi vėliau per `incident_form`, kiekvienas pakeitimas lieka eigoje (`what = 'form'`).
- Spausdinama: incidento ataskaita (ANNEX7), susitikimo protokolas (ANNEX55), visos misijos žurnalas (ANNEX53, `event_book`, tik matantiems visą registrą; incidentų jame nėra). Formų antraštės angliškos, turinys toks, koks įrašytas.
- Eismo įvykiui papildomai pildoma ir spausdinama ANNEX40 forma: `mission_incidents.crash`, laukus tikrina `private.crash_data`. Vairuotojo pažymėjimo numeris nesaugomas, jis įrašomas ranka popieriuje.
- Bandymai: `supabase/tests/registras.sql`.

#### Pacientų skundai ir blaivumo patikra

Tas pats langas, adresai `registras.html#<misija>/skundai` ir `registras.html#<misija>/blaivumas`. Taisyklės aprašytos migracijos `20270811000000_skundai_ir_blaivumas.sql` pradžioje.

- `mission_complaints` (ANNEX17 ir 18): pats skundas nekeičiamas, naujausias tyrimas laikomas `study`, visi variantai ir pastabos – `mission_complaint_notes` (nekeičiami). Tiria ir viską mato vadovas, pavaduotojas ir medicinos vadovas (`private.complaint_who`), užpildęs narys – savo skundą be tyrimo.
- `sobriety_checks` (ANNEX69): kiek žmonių vietoje ir kiek patikrinta. Kiekvienam pažeidimui `sober_add` sukuria incidentą (`kind = 'other'`), ryšys – `sobriety_breaches`. Įvykių registre eilutė be vardų atsiranda per `private.event_auto`. Tikslus rezultatas nesaugomas.
- Klaidinga patikra pažymima `sober_void`, neištrinama.
- Į misijos serverį šios keturios lentelės dar nekeliauja, todėl jame langai paslėpti (`EMT_CONFIG.base`).
- Bandymai: `supabase/tests/skundai.sql`.

### Vietų planai: operacijų bazė ir klinika

`planai.html#<misija>` – planų sąrašas ir žemėlapis, `#<misija>/<planas>` – planas: vieta, teritorija, išdėstymas, elektra, vanduo, gaisrinė sauga, evakuacija, klinikos pacientų srautas ir spausdinami ženklai. Taisyklės aprašytos migracijos `20270809000000_misijos_planai.sql` pradžioje.

- `mission_plans.doc` – brėžinys (sandara aprašyta `planai.skaiciai.js` pradžioje), `pub` – komandai matomas patvirtintas variantas, `mission_plan_old` – visi patvirtinti variantai (nekeičiami), `mission_plan_photos` – nuotraukos. Planas neištrinamas, tik perkeliamas į archyvą.
- Teisės (`private.plan_who`, `private.plan_can`): bazės planą keičia valdymo grupė, misijos vadovas ir galintys keisti misiją, klinikos – dar ir tos dienos išvykos vadovas (jo planas pažymimas neperžiūrėtu, kol jo nepamato valdymo grupė). Kiti nariai mato tik patvirtintus planus, stebėtojai – nieko. Ženklų kiekius keičia logistikos grandies vadovas, misijos vadovas ir galintys keisti misiją.
- `plan_kits` – komandos turimi daiktai, priemonių kiekiai ir pavyzdiniai planai. **Jų turinys laikomas tik duomenų bazėje, į saugyklą jo nekelti** (ji vieša). Be įrašo naudojamas bendras pavyzdinis rinkinys iš `planai.skaiciai.js`.
- Pakeitimai išsaugomi patys po poros sekundžių, su varianto numeriu: jei planą tuo metu pakeitė kitas, rodomas naujausias.
- `planai.skaiciai.js` – visi skaičiavimai be lango ir be tekstų. Atstumai, trukmės ir kiekiai, kurių nėra SOP, yra prielaidos.
- Žemėlapis (`planai.zemelapis.js`) kreipiasi į openstreetmap.org tik paspaudus „Rodyti žemėlapį“. Nuotraukos prieš siunčiant perpiešiamos, todėl vietos ir įrenginio duomenų jose nelieka.
- Brėžinio ir ženklų spalvos surašytos `planai.css`: jos turi reikšmę, spausdinamos ir nuo temos ar organizacijos spalvų nepriklauso, todėl čia spalvų kodai leidžiami.
- Į misijos serverį planai dar nekeliauja (`EMT_CONFIG.base`).
- Bandymai: `supabase/tests/planai.sql`.

## Misijos serveris (bazėje be interneto)

Įdiegimo rinkinys ir duomenų perdavimas tarp bazės serverio ir debesies: [`deze/README.md`](deze/README.md). DEMO bazėje įjungta 2026-12-26.

## Priežiūra

- Nemokamas „Supabase“ projektas po savaitės be naudojimo sustabdomas (duomenys lieka). Paleidžiama „Supabase“ skydelyje: „Resume project“.
- Nemokamame plane automatinių atsarginių kopijų nėra. Bent kartą per savaitę: „Failai“ → „Atsisiųsti atsarginę kopiją (JSON)“.
- Pamirštas slaptažodis: „Administravimas“ → žmogus → „Naujas slaptažodis“.

## Testavimo įrankiai

`/testavimas` (`testavimas.html`, `testavimas.js`, tekstai `testavimas.tekstai.js`) – pagalba testuotojams: pramanyti žmonės su visais anketos duomenimis, dokumentų pavyzdžiai (JPG, PNG, PDF), nuotraukos, QR kodai, klinikos pacientai ir tyčia netinkami failai. Nuoroda yra DEMO juostoje kiekviename lange (`demo.js`). Prisijungti nereikia: puslapis prie duomenų bazės nesijungia ir nieko nesiunčia, viskas sukuriama naršyklėje. **Į tikrąją programą nekelti.**

- `testavimas.asmenys.js`: žmogus skaičiuojamas iš numerio (1–9999), todėl tas pats numeris visiems duoda tą patį žmogų. Pavardės atpažįstamai netikros, asmens kodo kontrolinis skaitmuo tyčia klaidingas (**jei LEMTis pradės jį tikrinti, čia reikės sprendimo**), telefonai prasideda +370 0, paštas – example.com.
- `testavimas.piesiniai.js`: portretai ir dokumentai piešiami. Dokumentai tyčia nepanašūs į tikrus ir per visą plotą pažymėti „PAVYZDYS / SPECIMEN“, šios žymos nenuimti.
- Naujas dokumentas pridedamas `DOCS` sąraše, naujas anketos klausimas – funkcijoje `fields`. DEMO dėžių kodai (`BOXES`) atitinka `demo/inventorius.sql`.

## Projekto eiga

`/d4shboard` (`d4shboard.html`, `.css`, `.js`, žemėlapis `d4zemelapis.js`) rodo projekto darbus, planą ir maketus. Į jį nėra nuorodos iš perjungėjo, o turinį duomenų bazė atiduoda tik sistemos administratoriui su kodu iš telefono. Skirtukai: Apžvalga (esmė viename ekrane), Darbai, Planas, Moduliai, Maketai, Žemėlapis; kiekvienas turi savo adresą, pvz., `#planas`. Turinys yra lentelėje `project_board`, po vieną eilutę skilčiai (`wait`, `plan`, `modules`, `protos`, `docs`, `miles`, `works`, `gates`, minčių žemėlapio medis `map`), maketų vaizdai – eilutėse `img:…`. **Turinio į šią viešą saugyklą nekelti.** Atnaujinama SQL užklausa, puslapio kodo keisti nereikia.

## Instrukcija

Mygtukas „Instrukcija“ atidaro `instrukcija.pdf`. Atnaujinus PDF, `biudzetas.html` faile padidinkite `instrukcija.pdf?v=…` skaičių, kad naršyklės neberodytų senos versijos. PDF šaltinis: https://claude.ai/artifact/1BQ5bzLmy4NV6FKJfMuN7K.

## Apžvalga

„Pinigų kelias“ skirsto numatomas išlaidas į penkis etapus: liko detalizuoti, renkamos kainos, paruošta pirkti (prekė turi tris tiekėjų kainas), perkama (statusas „Pirkimas inicijuotas“) ir įsigyta. „Ką daryti dabar“ rodo laukiančius darbus, nuorodos atidaro tų pačių įrašų sąrašą. Pasirinkus visus metus rodoma lentelė pagal grupes ir metus, pasirinkus vienus – biudžetas pagal grupes.

## Kainos ir PVM

Įvedama kaina be PVM arba su PVM ir tarifas (21 % arba 0 %), kita kaina apskaičiuojama. Biudžetas, rezervas ir geriausias pasiūlymas skaičiuojami su PVM. Senesnių įrašų kainos laikomos kainomis su PVM, kol tarifas nenurodytas.

## Plano eilučių tvarka

„Planas“ → „Keisti tvarką“: eilutės tempiamos arba perkeliamos rodyklėmis tų pačių metų viduje. Tvarka bendra visai komandai ir naudojama visuose sąrašuose bei eksportuose. Eilučių numeriai (ID) nesikeičia.

## Prekės kopijavimas

„Kopijuoti“ prie prekės nukopijuoja ją į vieną ar kelias kitas plano eilutes, kiekvienoje galima nurodyti kitą kiekį. Kopijos statusas „Planuojama“. Kopijuojant tais pačiais metais užklausų būsenos išlieka, į kitus metus – pradedamos iš naujo. Vėliau kopijos viena nuo kitos nepriklauso.

## Kainos užklausa

Prie kiekvieno tiekėjo žymima užklausos būsena (nereikia, reikia susisiekti, laukiama atsakymo, atsakymas gautas), susisiekimo data (neprivaloma) ir pastabos. Prekių sąraše matomos visų prekės tiekėjų užklausos, jas galima keisti neatidarius prekės ir filtruoti. Kopijuojant į kitus metus užklausos pradedamos iš naujo.

## Excel importas

„Failai“ → „Įkelti Excel“. Tinka iš aplikacijos atsisiųstas failas ir ankstesnis plano bei detalizacijos Excel. Prieš įrašant parodoma, kas nauja, kas papildoma ir kas būtų perrašyta.

## Repozitorijos failai

`index.html`, `pristatymas.css`, `pristatymas.js` – pristatymo puslapis; `app.html`, `lemtis.css`, `lemtis.js`, `pradzia.*` – pradžios langas; `tekstai.js` – bendri tekstai; `kalba.js`, `kalbos/` – kalbos ir vertimai; `perjungejas.js` – aplikacijų perjungėjas; `biudzetas.html`, `app.css`, `app.js` – biudžetas; `misijos.html`, `misijos.css`, `misijos.js` – misijos; `laikas.js` – laiko juostos ir laikrodžiai; `klinika.html`, `klinika.css`, `klinika.js`, `klinika.tekstai.js` – klinika; `planai.*` – vietų planai; `zmogus.js`, `zmogus.css` – kandidato ir nario langų dalys; `backend.js` – ryšys su duomenų baze; `import.js` – Excel skaitymas ir palyginimas; `setup.sql` ir `supabase/migrations` – lentelės ir prieigos taisyklės; `supabase/functions/team` – paskyrų kūrimas; `lib/` – supabase-js 2.121.0, ExcelJS 4.4.0, fflate 0.8.4, Hanken Grotesk ir Sofia Sans šriftai (licencijos `lib/LICENSES.txt`).
