#!/usr/bin/env bash
# „LEMTis dėžės“ valdymas. Veikia „Linux“ ir „macOS“. Aprašymas: README.md
set -euo pipefail
cd "$(dirname "$0")"
umask 077
sakyti() { printf '%s\n' "$*"; }
stop() { printf 'KLAIDA: %s\n' "$*" >&2; exit 1; }
dc() { docker compose "$@"; }
# Su -c įvesties neskaito, kad nesurytų to, ką žmogus įrašo į kitą klausimą
kaip() { local u=$1; shift; if [ "${1:-}" = -c ]; then dc exec -T db psql -qAtX -U "$u" -v ON_ERROR_STOP=1 "$@" </dev/null; else dc exec -T db psql -qAtX -U "$u" -v ON_ERROR_STOP=1; fi; }
sql() { kaip postgres "$@"; }
admin() { kaip supabase_admin "$@"; }
yra() { [ -f .env ] || stop 'dėžė dar neįdiegta. Paleiskite: ./lemtis.sh idiegti'; }
adresas() { local p; p=$(reiksme HTTPS_PORT); [ "$p" = 443 ] && p='' || p=":$p"; printf 'https://%s%s' "$(reiksme PIRMAS_ADRESAS)" "$p"; }
reiksme() { sed -n "s/^$1=//p" .env; }
atsitiktinis() { openssl rand -hex "$1"; }
b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
jwt() { # rolė, paslaptis
  local h p
  h=$(printf '{"alg":"HS256","typ":"JWT"}' | b64)
  p=$(printf '{"role":"%s","iss":"lemtis","iat":%s,"exp":%s}' "$1" "$(date +%s)" "$(($(date +%s) + 315360000))" | b64)
  printf '%s.%s.%s' "$h" "$p" "$(printf '%s.%s' "$h" "$p" | openssl dgst -sha256 -hmac "$2" -binary | b64)"
}
laukti() { dc up -d --wait --wait-timeout 180 "$@" >/dev/null 2>&1 || { dc ps; stop 'nepavyko paleisti, žr. docker compose logs'; }; }

# Failai, kurių prašo langai
reikia() { grep -hoE '(src|href)="[^"?:#]+[?"]' svetaine/*.html | sed -e 's/^[a-z]*="//' -e 's/[?"]$//' | sort -u; }
svetaine() {
  # Tik misijai reikalingi langai. Narių kortelės ir biudžetas lieka debesyje.
  rm -rf svetaine; mkdir svetaine; cp -R ../lib svetaine/
  local f
  for f in app.html misijos.html sudarymas.html klinika.html; do
    sed 's#connect-src [^;"]*#connect-src '"'self'"'#' "../$f" >"svetaine/$f"
    grep -q "connect-src 'self'" "svetaine/$f" || stop "$f: neradau connect-src"
  done
  for f in $(reikia); do case "$f" in lib/* | config.js) ;; *) [ ! -f "../$f" ] || cp "../$f" svetaine/ ;; esac; done
  # aplikacijų sąraše lieka tik Misijos
  sed "s#const PAGES = {.*};#const PAGES = { mis: 'misijos.html' };#" ../perjungejas.js >svetaine/perjungejas.js
  [ "$(grep -c "const PAGES = { mis: 'misijos.html' };" svetaine/perjungejas.js)" = 1 ] || stop 'perjungejas.js: pasikeitė aplikacijų sąrašas'
  printf "window.EMT_CONFIG = { demo: true, base: true, url: location.origin, key: '%s' };\n" "$(reiksme ANON_KEY)" >svetaine/config.js
  # visi langai turi rasti savo failus
  for f in $(reikia); do [ -e "svetaine/$f" ] || stop "svetainei trūksta failo $f"; done
  chmod -R a+rX svetaine
}

idiegti() {
  [ ! -f .env ] || stop 'dėžė jau įdiegta (.env yra)'
  docker info >/dev/null 2>&1 || stop 'neveikia Docker. Įdiekite arba paleiskite jį ir kartokite.'
  echo x | KS=x openssl enc -aes-256-cbc -pbkdf2 -iter 1000 -salt -pass env:KS >/dev/null 2>&1 || stop 'per sena openssl versija, atsarginės kopijos neveiktų'
  local adresai=${1:-lemtis.local} s; s=$(atsitiktinis 32)
  cat >.env <<X
ADRESAI=$adresai
PIRMAS_ADRESAS=${adresai%%[, ]*}
HTTPS_PORT=${HTTPS_PORT:-443}
HTTP_PORT=${HTTP_PORT:-80}
SIUSTI_KAS=${SIUSTI_KAS:-60}
POSTGRES_PASSWORD=$(atsitiktinis 24)
JWT_SECRET=$s
ANON_KEY=$(jwt anon "$s")
SERVICE_KEY=$(jwt service_role "$s")
KOPIJOS_SLAPTAZODIS=$(atsitiktinis 16)
X
  mkdir -p raktai; svetaine
  sakyti 'Atsiunčiamos programos (pirmą kartą apie 3,5 GB)...'; dc pull -q 2>/dev/null || stop 'nepavyko atsisiųsti: patikrinkite internetą, tada ./lemtis.sh pasalinti ir ./lemtis.sh idiegti'
  laukti db auth
  sakyti 'Kuriama duomenų bazė...'
  local f
  for f in ../setup.sql ../supabase/migrations/*.sql ../demo/zyma.sql sql/bendra.sql sql/baze.sql; do sql <"$f" >/dev/null || stop "nepavyko: $f. Prieš kartodami paleiskite ./lemtis.sh pasalinti"; done
  laukti
  sakyti "Įdiegta. Adresas: $(adresas)"
  sakyti "Atsarginių kopijų slaptažodis (užsirašykite ant popieriaus): $(reiksme KOPIJOS_SLAPTAZODIS)"
}

debesis() { # funkcija; užklausos turinys iš stdin
  { read -r u; read -r k; read -r _; } <raktai/debesis
  dc exec -T db curl -sS -m 90 --fail-with-body -H "apikey: $k" -H 'Content-Type: application/json' --data-binary @- "$u/rest/v1/rpc/$1"
}
kodas() { sed -n 3p raktai/debesis; }

paskyra() { # vardas; laikinas slaptažodis lieka dėžėje, kol išrašomas komanda paskyros
  local pw; pw=$(atsitiktinis 6)
  printf '{"email":"%s@emt.invalid","password":"%s","email_confirm":true}' "$1" "$pw" |
    dc exec -T db curl -sS --fail-with-body -o /dev/null -H "Authorization: Bearer $(reiksme SERVICE_KEY)" -H 'Content-Type: application/json' --data-binary @- http://auth:9999/admin/users || stop "nepavyko sukurti paskyros: $1"
  sql -c "insert into deze.passwords values ('$1', '$pw')"
}
# Naujų žmonių laikini slaptažodžiai išrašomi į failą ir iš dėžės ištrinami
paskyros() {
  yra; sql -c "with x as (delete from deze.passwords returning username, pw) select username || E'\t' || pw from x order by 1" >>paskyros.txt
  sakyti 'Laikini slaptažodžiai: paskyros.txt. Išdalinkite ir ištrinkite failą.'
}
# Išbandyti dėžę be debesies: pramanyta misija su klinika ir trys pramanyti žmonės
pramanyti() {
  yra; laukti
  [ "$(sql -c 'select (select count(*) from public.members) + (select count(*) from deze.me)')" = 0 ] || stop 'dėžėje jau yra duomenų'
  local u
  for u in vadovas:'Pramanytas Vadovas' medikas:'Pramanytas Medikas' registracija:'Pramanyta Registratorė'; do
    sql -c "insert into public.invites (username, name, team_id, sys, must_change) values ('${u%%:*}', '${u#*:}', 'lt-emt', false, true) on conflict do nothing"
    paskyra "${u%%:*}"
  done
  sql <sql/pramanyta.sql >/dev/null
  sakyti "Atidarykite $(adresas). Paskyros ir laikini slaptažodžiai:"; paskyros >/dev/null; cat paskyros.txt
}

# Įrašo misiją į dėžę. Kol ji neperduota, keičiama debesyje, o dėžė kas minutę pati pasiima naujausią versiją.
paimti() {
  yra; laukti
  [ $# = 2 ] || stop 'naudojimas: ./lemtis.sh paimti <debesies adresas> <viešas raktas>'
  case "$(sql -c 'select state from deze.me')" in '' | ruosiama) ;; *) stop 'šioje dėžėje jau yra misija' ;; esac
  local kodas; read -rsp 'Dėžės kodas (parodytas ruošiant misiją): ' kodas; echo
  [[ $kodas =~ ^[0-9a-f]{64}$ ]] || stop 'kodas netinkamas'
  printf '%s\n%s\n%s\n' "${1%/}" "$2" "$kodas" >raktai/debesis
  sakyti 'Imama misija iš debesies...'
  dc exec -T siuntejas bash /siusti.sh atnaujinti || stop 'misijos paimti nepavyko'
  paskyros
  sakyti 'Dėžė parengta ir kas minutę atsinaujina iš debesies. Išvykstant paleiskite ./lemtis.sh perimti'
}
# Išvykstant: nuo šio veiksmo misiją keičia tik dėžė
perimti() {
  yra; laukti
  dc exec -T siuntejas bash /siusti.sh perimti || stop 'misija dar neperduota. Patikrinkite internetą ir paleiskite ./lemtis.sh perimti dar kartą.'
  [ "$(sql -c 'select state from deze.me')" = misijoje ] || stop 'šioje dėžėje perduotinos misijos nėra'
  sakyti 'Misija dėžėje. Nuo dabar ją keičia tik bazė, debesyje ji tik skaitoma.'
}

busena() {
  yra; dc ps --format '{{.Service}}: {{.Status}}'
  sql -c "select concat_ws(E'\n', 'Misija: '||coalesce((select name from public.module_items where id = mission_id), '?')||' ('||state||')', 'Paskutinį kartą išsiųsta: '||coalesce(to_char(sent_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI')||' UTC', 'dar ne'), 'Naujausi debesies duomenys turėti: '||to_char(fresh_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI')||' UTC', 'Neišdalinti laikini slaptažodžiai (./lemtis.sh paskyros): '||(select nullif(count(*), 0) from deze.passwords), 'Laukia siuntimo: '||(select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl where o.sent_at is null and (m.patients or not t.patient)), case when not patients then 'Pacientų kortelių, esančių tik dėžėje: '||(select count(*) from public.clinic_visits) end, 'Klaida: '||error) from deze.me m"
}
siusti() { yra; dc exec -T siuntejas bash /siusti.sh karta && sakyti 'Išsiųsta.' || stop "neišsiųsta: $(sql -c 'select error from deze.me')"; }

kopija() {
  yra; local kur=${1:-kopijos} t f; mkdir -p "$kur"; t=$(mktemp -d); f="$kur/lemtis-$(date -u +%Y%m%d-%H%M%S).kopija"
  dc exec -T db pg_dump -U supabase_admin -Fc --data-only -n public -n auth -n deze -T auth.schema_migrations postgres >"$t/db.dump" 2>/dev/null || { rm -rf "$t"; stop 'kopija nepadaryta'; }
  grep -vE '^(POSTGRES_PASSWORD|HTTPS?_PORT)=' .env >"$t/env"; cp -R raktai "$t/"
  dc exec -T web tar -C /data/caddy -cf - pki >"$t/pki.tar"
  tar -C "$t" -cf - . | KS=$(reiksme KOPIJOS_SLAPTAZODIS) openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:KS -out "$f.dalis"
  rm -rf "$t"; mv "$f.dalis" "$f"; sakyti "$f"
}
# Nuolat: kas minutę į nurodytą aplanką (atsarginio kompiuterio ar USB), paliekamos 60 naujausių
saugoti() {
  yra; [ $# = 1 ] || stop 'naudojimas: ./lemtis.sh saugoti <aplankas>'
  while :; do
    (kopija "$1") || true
    ls -1 "$1"/lemtis-*.kopija 2>/dev/null | sort -r | tail -n +61 | while read -r f; do rm -f "$f"; done
    sleep 60
  done
}

# Atsarginėje dėžėje: perima darbą iš kopijos. Pagrindinė dėžė turi būti išjungta.
atkurti() {
  yra; [ -f "${1:-}" ] || stop 'naudojimas: ./lemtis.sh atkurti <kopijos failas>'
  laukti
  [ -z "$(sql -c 'select 1 from deze.me')" ] || stop 'šioje dėžėje jau yra misija'
  local t s; t=$(mktemp -d); read -rsp 'Atsarginių kopijų slaptažodis: ' s; echo
  KS=$s openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:KS -in "$1" 2>/dev/null | tar -C "$t" -xf - 2>/dev/null || { rm -rf "$t"; stop 'kopijos atidaryti nepavyko: neteisingas slaptažodis arba sugadintas failas'; }
  dc stop siuntejas auth rest functions >/dev/null 2>&1
  admin -c "do \$\$ declare l text; begin select string_agg(format('%I.%I', schemaname, tablename), ', ') into l from pg_tables where schemaname in ('public','auth','deze','private') and tablename <> 'schema_migrations'; set local session_replication_role = replica; execute 'truncate '||l; end \$\$"
  dc exec -T db pg_restore -U supabase_admin -d postgres --data-only --disable-triggers --single-transaction --exit-on-error <"$t/db.dump" || { rm -rf "$t"; stop 'duomenys neatkurti'; }
  admin -c 'select deze.restored()' >/dev/null
  { grep -E '^(POSTGRES_PASSWORD|HTTPS?_PORT)=' .env; cat "$t/env"; } >.env.naujas; mv .env.naujas .env
  rm -rf raktai; cp -R "$t/raktai" raktai
  dc exec -T web sh -c 'rm -rf /data/caddy/pki /data/caddy/certificates; tar -C /data/caddy -xf -' <"$t/pki.tar"
  rm -rf "$t"; svetaine
  dc up -d --force-recreate web auth rest functions siuntejas >/dev/null 2>&1; laukti
  sakyti "Darbą perėmė ši dėžė. Pacientų įrašų: $(sql -c 'select count(*) from public.clinic_visits')"
}

grazinti() {
  yra; local a ats
  if [ "$(sql -c 'select state from deze.me')" = misijoje ]; then
    sakyti 'Po šio veiksmo dėžėje misijos keisti nebebus galima.'
    read -rp 'Įrašykite GRAZINTI: ' a; [ "$a" = GRAZINTI ] || stop 'nutraukta'
    siusti
    sql -c "update deze.me set state = 'grizo'"
    # kol buvo užrakinama, galėjo atsirasti dar vienas įrašas
    a=$(sql -c "select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl, deze.me m where o.sent_at is null and (m.patients or not t.patient)")
    if [ "$a" != 0 ]; then sql -c "update deze.me set state = 'misijoje'"; stop 'kažkas ką tik įrašė naują pakeitimą. Bandykite dar kartą.'; fi
  fi
  [ "$(sql -c 'select state from deze.me')" = grizo ] || stop 'šioje dėžėje grąžintinos misijos nėra'
  if ! ats=$(printf '{"p_code":"%s","p_sums":%s}' "$(kodas)" "$(sql -c 'select deze.sums(mission_id, patients) from deze.me')" | debesis base_finish 2>&1); then
    case "$ats" in
      *not_same*) sql -c "update deze.me set state = 'misijoje'"; stop 'dėžės ir debesies duomenys nesutampa. Misija lieka dėžėje, kreipkitės į IT.' ;;
      # nežinia, ar debesis spėjo priimti, todėl dėžė lieka užrakinta: abi pusės vienu metu keisti negali
      *) sakyti "$ats"; stop 'nėra atsakymo iš debesies. Dėžė lieka užrakinta. Atsiradus ryšiui paleiskite ./lemtis.sh grazinti dar kartą.' ;;
    esac
  fi
  sakyti 'Misija grąžinta, abiejų pusių duomenys sutampa. Dabar ją vėl galima keisti debesyje.'
  [ "$(sql -c 'select patients from deze.me')" = t ] || sakyti 'DĖMESIO: pacientų kortelės liko tik dėžėje ir jos kopijose. Dėžės nevalykite, kol nenuspręsta, kur jas saugoti.'
}

# Į telefonus ir kompiuterius įdiegiamas vieną kartą, kad naršyklė pasitikėtų dėže
sertifikatas() { yra; dc exec -T web cat /data/caddy/pki/authorities/local/root.crt >lemtis-sertifikatas.crt; sakyti 'lemtis-sertifikatas.crt'; }

isjungti() { yra; dc stop; }
ijungti() { yra; laukti; sakyti "Veikia: $(adresas)"; }
# Pašalina viską, ką sukūrė šis rinkinys. Kiti kompiuterio failai neliečiami.
pasalinti() {
  yra; local s; s=$(sql -c 'select state from deze.me' 2>/dev/null || true)
  [ "$s" != misijoje ] || sakyti 'DĖMESIO: misija dar negrąžinta į debesį, neišsiųsti įrašai dings.'
  local a; read -rp 'Visi dėžės duomenys bus ištrinti. Įrašykite ISTRINTI: ' a; [ "$a" = ISTRINTI ] || stop 'nutraukta'
  dc down -v --remove-orphans; rm -rf .env raktai svetaine paskyros.txt lemtis-sertifikatas.crt; sakyti 'Pašalinta.'
}

case "${1:-}" in
  idiegti|pramanyti|paimti|perimti|paskyros|sertifikatas|busena|siusti|kopija|saugoti|atkurti|grazinti|isjungti|ijungti|pasalinti) k=$1; shift; "$k" "$@" ;;
  *) sakyti 'Naudojimas: ./lemtis.sh idiegti | pramanyti | paimti | perimti | paskyros | sertifikatas | busena | siusti | kopija | saugoti | atkurti | grazinti | isjungti | ijungti | pasalinti'; exit 1 ;;
esac
