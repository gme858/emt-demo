# „LEMTis dėžė“

LEMTis serveris misijos bazėje, veikiantis be interneto. Žmonės prie jo jungiasi per bazės „Wi-Fi“, o atsiradus ryšiui misijos pakeitimai patys nukeliauja į debesį.

**Būsena: bandomoji.** Tik su pramanytais duomenimis. DEMO aplinkoje debesies pusė įjungta 2026-12-26 (`sql/bendra.sql` ir `sql/debesis.sql`). Keičiant lenteles, kurias tikrina `deze.version()`, veikiančią dėžę reikės įdiegti iš naujo.

## Kaip tai veikia

Kiekvienu metu misiją keičia tik viena pusė:

1. **Parengta.** Sistemos administratorius debesyje („Administravimas“ → „LEMTis dėžės“) paruošia dėžę misijai ir gauna kodą. `./lemtis.sh paimti` įrašo misiją į dėžę. Misija toliau keičiama debesyje, o dėžė kas minutę pati pasiima naujausią versiją.
2. **Misijoje.** Išvykstant misijos lange spaudžiama „Perduoti dėžei“ (arba paleidžiama `./lemtis.sh perimti`). Nuo tada misija keičiama tik dėžėje. Debesyje ji matoma, bet neredaguojama.
3. **Grąžinta.** Mygtukas „Grąžinti į debesį“ (arba `./lemtis.sh grazinti`) išsiunčia likusius įrašus ir sulygina abi puses. Tik joms sutapus debesyje vėl galima dirbti, o dėžė užsirakina.

Mygtukus mato misijos vadovas ir sistemos administratorius: misijos lange svetainėje ir dėžėje, administratorius dar ir sąraše „LEMTis dėžės“. Kiekvienam reikia dviejų patvirtinimų. Mygtukas tik įrašo prašymą, o įvykdo jį pati dėžė, kai kitą kartą susisiekia (paprastai per 1–2 min.), todėl prašymą dar galima atšaukti. Dėžė, įdiegta su ankstesne versija, mygtukų nesupranta. Grąžintą misiją tai pačiai dėžei perduoti iš naujo mygtuku negalima: reikia naujo kodo ir iš naujo įdiegtos dėžės.

Misijos metu, kai yra ryšys, duomenys kas minutę keliauja abiem kryptimis, bet kiekvieną jų rūšį keičia tik viena pusė:

| Kas | Kur keičiama | Kryptis |
|---|---|---|
| Misijos eiga, žurnalas, rotacijos, komandos sudarymas, klinika | Dėžėje | Dėžė → debesis |
| Nariai, dokumentų galiojimas, paskyros ir teisės, įranga, standartinė sudėtis, kortelės laukai | Debesyje | Debesis → dėžė |

Be ryšio abi pusės rodo paskutinius gautus duomenis. Misijos, klinikos ir komandos sudarymo languose juosta parašo, kurio laiko jie yra. Žmogui, kuriam debesyje atimta prieiga, ji dingsta ir dėžėje, kai tik ši pasiekia debesį. Slaptažodžio keitimas debesyje dėžės nepasiekia.

Nurodymų iš Lietuvos į bazę su patvirtinimu, kad jie gauti, dar nėra.

Tame pačiame lange matyti visų dėžių būsena, paskutinis atsiliepimas, dar neišsiųstų įrašų skaičius ir kiek kokios rūšies įrašų keliavo į dėžę ar iš jos (be vardų ir turinio). Pametus dėžę, ji ten pažymima prarasta: kodas nustoja galioti, misija vėl keičiama debesyje.

**Kelios dėžės** gali dirbti vienu metu, jei kiekviena turi savo misiją. Dvi dėžės toje pačioje misijoje negalimos (atsarginė tik perima darbą). Komandai bendri dalykai – nariai, standartinė sudėtis, klinikos kortelės laukai – keičiami tik debesyje, todėl dėžės viena kitai netrukdo. Pakeisti kortelės laukai misijos metu galioja naujoms kortelėms, kai tik pasiekia dėžę.

**Kas nekeliauja į dėžę:** slaptažodžiai, telefono kodai, narių kortelės (kontaktai, sveikata), biudžetas. Žmonės gauna laikinus slaptažodžius, o administratoriai dėžėje telefoną susieja iš naujo.

**Pacientų kortelės į debesį nesiunčiamos.** Siunčiami tik pacientų skaičiai pagal dieną. Siųsti korteles galima leisti tik DEMO aplinkoje; tikrai misijai pirma reikia įstaigos sprendimo.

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
| `idiegti [adresas]` | Įdiegia tuščią dėžę |
| `pramanyti` | Sukuria pramanytą misiją be debesies |
| `paimti <debesies adresas> <viešas raktas>` | Paklausia dėžės kodo, paima misiją ir toliau ją atnaujina |
| `perimti` | Išvykstant: misiją nuo šiol keičia tik dėžė |
| `paskyros` | Išrašo naujų žmonių laikinus slaptažodžius |
| `sertifikatas` | Išsaugo sertifikatą telefonams |
| `busena`, `siusti` | Ar viskas veikia; išsiųsti dabar |
| `saugoti <aplankas>` | Kas minutę daro užšifruotą kopiją (60 naujausių) |
| `kopija [aplankas]`, `atkurti <failas>` | Viena kopija; darbo perėmimas atsarginėje dėžėje |
| `grazinti` | Baigia misiją ir grąžina ją į debesį |
| `isjungti`, `ijungti`, `pasalinti` | Sustabdo, paleidžia, ištrina dėžę |

## Atsarginė dėžė

Joje iš anksto paleidžiamas tik `idiegti`. Sugedus pagrindinei: ją išjunkite, atsarginėje paleiskite `./lemtis.sh atkurti <naujausia kopija>` ir įrašykite kopijų slaptažodį. Naudotojų slaptažodžiai ir sertifikatas lieka tie patys; atsarginei turi atitekti tas pats tinklo adresas.

- Įrašai po paskutinės kopijos (iki minutės) gali dingti. Tuos, kuriuos debesis jau spėjo gauti, atsarginė susigrąžina pati. Pacientų kortelės be leidimo į debesį nesiunčiamos, todėl jų taip susigrąžinti negalima.
- Jei tas pats dienos numeris duotas dviem pacientams, susigrąžintas gauna kitą numerį.
- Įsijungusi senoji dėžė, pasiekusi debesį, užsirakina. **Be interneto ji apie pakeitimą nežino**, todėl abiejų vienu metu nejunkite.

## Ribos

- Dėžėje viena misija. Kitai reikia `pasalinti` ir `idiegti`.
- LEMTis versija debesyje ir dėžėje turi sutapti (tikrinamos lentelės). Misijos metu debesies lentelių nekeisti.
- Kompiuterio diską būtina užšifruoti („FileVault“, „LUKS“): duomenų bazė pačiame diske nešifruojama.
- Neišbandyta: tikras „Wi-Fi“ ir telefonai, elektros dingimas, kelių dienų darbas.
- Prieš tikrus duomenis būtina saugumo patikra ir atsakingas IT žmogus.

## Bandymai

`bandymai/bandymas.sh` šiame kompiuteryje paleidžia pramanytą „debesį“ ir tris dėžes ir pereina visą kelią: parengtį, perdavimą, darbą, atnaujinimą abiem kryptimis, nutrūkusį ryšį, gedimą, grąžinimą. Keitus `sql`, `siusti.sh`, `lemtis.sh` arba misijų ir klinikos lenteles, paleisti būtina.
