# Misijos serveris

LEMTis serveris misijos bazėje, veikiantis be interneto. Žmonės prie jo jungiasi per bazės „Wi-Fi“, o atsiradus ryšiui misijos pakeitimai patys nukeliauja į debesį.

**Būsena: bandomoji.** Tik su pramanytais duomenimis. DEMO aplinkoje debesies pusė įjungta 2026-12-26 (`sql/bendra.sql` ir `sql/debesis.sql`). Keičiant lenteles, kurias tikrina `deze.version()`, veikiantį serverį reikės įdiegti iš naujo.

## Kaip tai veikia

Kiekvienu metu misiją keičia tik viena pusė:

1. **Parengta.** Sistemos administratorius debesyje („Administravimas“ → „Misijos serveriai“) paruošia serverį misijai ir gauna kodą. `./lemtis.sh paimti` įrašo misiją į serverį. Misija toliau keičiama debesyje, o serveris kas minutę pats pasiima naujausią versiją.
2. **Misijoje.** Išvykstant misijos lange spaudžiama „Perduoti misijos serveriui“ (arba paleidžiama `./lemtis.sh perimti`). Nuo tada misija keičiama tik serveryje. Debesyje ji matoma, bet neredaguojama.
3. **Grąžinta.** Mygtukas „Grąžinti į debesį“ (arba `./lemtis.sh grazinti`) išsiunčia likusius įrašus ir sulygina abi puses. Tik joms sutapus debesyje vėl galima dirbti, o serveris užsirakina.

Mygtukus mato misijos vadovas ir sistemos administratorius: misijos lange svetainėje ir serveryje, administratorius dar ir sąraše „Misijos serveriai“. Kiekvienam reikia dviejų patvirtinimų. Mygtukas tik įrašo prašymą, o įvykdo jį pats serveris, kai kitą kartą susisiekia (paprastai per 1–2 min.), todėl prašymą dar galima atšaukti. Serveris, įdiegtas su ankstesne versija, mygtukų nesupranta. Grąžintą misiją tam pačiam serveriui perduoti iš naujo mygtuku negalima: reikia naujo kodo ir iš naujo įdiegto serverio.

Misijos metu, kai yra ryšys, duomenys kas minutę keliauja abiem kryptimis, bet kiekvieną jų rūšį keičia tik viena pusė:

| Kas | Kur keičiama | Kryptis |
|---|---|---|
| Misijos eiga, žurnalas, rotacijos, komandos sudarymas, klinika, išvykos ir budėjimas, trumpi išėjimai, užduotys, įvykių registras ir incidentai | Serveryje | Serveris → debesis |
| Nariai, dokumentų galiojimas, paskyros ir teisės, įranga, standartinė sudėtis, kortelės laukai | Debesyje | Debesis → serveris |

Be ryšio abi pusės rodo paskutinius gautus duomenis. Misijos, klinikos ir komandos sudarymo languose juosta parašo, kurio laiko jie yra. Žmogui, kuriam debesyje atimta prieiga, ji dingsta ir serveryje, kai tik šis pasiekia debesį. Slaptažodžio keitimas debesyje serverio nepasiekia.

Nurodymų iš Lietuvos į bazę su patvirtinimu, kad jie gauti, dar nėra.

Tame pačiame lange matyti visų serverių būsena, paskutinis atsiliepimas, dar neišsiųstų įrašų skaičius ir kiek kokios rūšies įrašų keliavo į serverį ar iš jo (be vardų ir turinio). Pametus serverį, jis ten pažymimas prarastu: kodas nustoja galioti, misija vėl keičiama debesyje.

**Keli serveriai** gali dirbti vienu metu, jei kiekvienas turi savo misiją. Du serveriai toje pačioje misijoje negalimi (atsarginis tik perima darbą). Komandai bendri dalykai – nariai, standartinė sudėtis, klinikos kortelės laukai – keičiami tik debesyje, todėl serveriai vienas kitam netrukdo. Pakeisti kortelės laukai misijos metu galioja naujoms kortelėms, kai tik pasiekia serverį.

**Kas nekeliauja į serverį:** slaptažodžiai, telefono kodai, narių kortelės (kontaktai, sveikata), biudžetas, misijos dokumentai, inventorius ir „Vykimas ir atvykimas“ (kelionės atkarpos, daiktai). Žmonės gauna laikinus slaptažodžius, o administratoriai serveryje telefoną susieja iš naujo.

**Kas serveryje gauna paskyrą:** sistemos administratoriai, turintys Misijų ar Personalo teisę ir visi į misiją paskirti nariai, kad galėtų pasižymėti išeidami ir matyti savo užduotis.

## Išbandyti savo „Mac“ kompiuteryje

Nieko trinti nereikia. Reikia apie 20 GB laisvos vietos, 8 GB atminties ir „macOS 13“ ar naujesnės. Išbandyta su „macOS 13.6.9“, „Intel“ procesoriumi ir „Rancher Desktop 1.25“.

1. Įdiekite nemokamą [„Rancher Desktop“](https://rancherdesktop.io). Pirmą kartą paleidę išjunkite „Kubernetes“, pasirinkite „dockerd (moby)“ ir palaukite, kol programa pasileis.
2. Atsisiųskite šios šakos kodą („Code“ → „Download ZIP“) ir išskleiskite.
3. Atidarykite „Terminal“, parašykite `cd ` (su tarpu), įtempkite aplanką `deze` ir paspauskite „Enter“. Tada įklijuokite:

   ```
   HTTPS_PORT=8443 HTTP_PORT=8080 ./lemtis.sh idiegti localhost && ./lemtis.sh pramanyti
   ```
4. Naršyklėje atidarykite https://localhost:8443. Naršyklė perspės apie nežinomą sertifikatą: šiam bandymui savo kompiuteryje galite tęsti. Prisijunkite `registracija` arba `medikas` su parodytu slaptažodžiu.
5. Išjunkite „Wi-Fi“ ir toliau dirbkite: viskas turi veikti.
6. Baigę paleiskite `./lemtis.sh pasalinti`. Ištrinama tik tai, ką sukūrė rinkinys; „Rancher Desktop“ pašalinama kaip įprasta programa.

Kad prisijungtų telefonai, vietoj `localhost` nurodykite kompiuterio vardą tinkle (pvz., `mano-mac.local`), paleiskite `./lemtis.sh sertifikatas` ir gautą failą įdiekite telefonuose. Kompiuteris neturi užmigti: `caffeinate -s`.

## Įdiegti serveryje („Linux“)

Reikia „Docker Engine“ su „compose“ ir interneto pirmam įdiegimui. `./lemtis.sh idiegti lemtis.local` (galima kelis adresus per kablelį). Įsijungus kompiuteriui viskas pasileidžia savaime.

Debesyje vieną kartą paleidžiami `sql/bendra.sql`, `sql/debesis.sql`, `sql/debesis-istorija.sql`, `sql/debesis-istorija-visa.sql` ir `sql/debesis-mygtukai.sql`. Sinchronizavimo istorija netrinama.

| Komanda | Ką daro |
|---|---|
| `idiegti [adresas]` | Įdiegia tuščią serverį |
| `pramanyti` | Sukuria pramanytą misiją be debesies |
| `paimti <debesies adresas> <viešas raktas>` | Paklausia serverio kodo, paima misiją ir toliau ją atnaujina |
| `perimti` | Išvykstant: misiją nuo šiol keičia tik misijos serveris |
| `paskyros` | Išrašo naujų žmonių laikinus slaptažodžius |
| `sertifikatas` | Išsaugo sertifikatą telefonams |
| `busena`, `siusti` | Ar viskas veikia; išsiųsti dabar |
| `saugoti <aplankas>` | Kas minutę daro užšifruotą kopiją (60 naujausių) |
| `kopija [aplankas]`, `atkurti <failas>` | Viena kopija; darbo perėmimas atsarginiame serveryje |
| `grazinti` | Baigia misiją ir grąžina ją į debesį |
| `isjungti`, `ijungti`, `pasalinti` | Sustabdo, paleidžia, ištrina serverį |

**Pacientų kortelės.** DEMO aplinkoje jos keliauja į debesį kaip ir kiti misijos įrašai ir matomos Klinikos lange (Giedriaus sprendimas 2026-12-26, tik pramanyti pacientai). Kitur `base_prepare` tai atmeta, kol nėra įstaigos sprendimo: debesį pasiekia tik dienos skaičiai.

## Atsarginis serveris

Joje iš anksto paleidžiamas tik `idiegti`. Sugedus pagrindinei: ją išjunkite, atsarginėje paleiskite `./lemtis.sh atkurti <naujausia kopija>` ir įrašykite kopijų slaptažodį. Naudotojų slaptažodžiai ir sertifikatas lieka tie patys; atsarginei turi atitekti tas pats tinklo adresas.

- Įrašai po paskutinės kopijos (iki minutės) gali dingti. Tuos, kuriuos debesis jau spėjo gauti, atsarginė susigrąžina pati. Pacientų kortelės be leidimo į debesį nesiunčiamos, todėl jų taip susigrąžinti negalima.
- Jei tas pats numeris duotas dviem pacientams ar dviem laiškams, susigrąžintas gauna kitą numerį. Jei tas pats žmogus pažymėtas dviejose vietose, lieka naujesnis įrašas.
- Įsijungęs senasis serveris, pasiekęs debesį, užsirakina. **Be interneto jis apie pakeitimą nežino**, todėl abiejų vienu metu nejunkite.

## Ribos

- Serveryje viena misija. Kitai reikia `pasalinti` ir `idiegti`.
- LEMTis versija debesyje ir serveryje turi sutapti (tikrinamos lentelės). Misijos metu debesies lentelių nekeisti.
- Kompiuterio diską būtina užšifruoti („FileVault“, „LUKS“): duomenų bazė pačiame diske nešifruojama.
- Neišbandyta: tikras „Wi-Fi“ ir telefonai, elektros dingimas, kelių dienų darbas.
- Prieš tikrus duomenis būtina saugumo patikra ir atsakingas IT žmogus.

## Bandymai

`bandymai/bandymas.sh` šiame kompiuteryje paleidžia pramanytą „debesį“ ir tris misijos serverius ir pereina visą kelią: parengtį, perdavimą, darbą, atnaujinimą abiem kryptimis, nutrūkusį ryšį, gedimą, grąžinimą. Keitus `sql`, `siusti.sh`, `lemtis.sh` arba misijų ir klinikos lenteles, paleisti būtina.
