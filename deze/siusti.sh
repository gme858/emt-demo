#!/usr/bin/env bash
# Kai yra ryšys, siunčia dėžės pakeitimus į debesį ir pasiima, kas pasikeitė debesyje. Nesant ryšio pakeitimai lieka eilėje.
# raktai/debesis: URL, viešas raktas ir dėžės kodas, po vieną eilutėje.
# Be parametrų dirba nuolat. Vieną kartą: karta (išsiųsti), atnaujinti (pasiimti), perimti (perduoti dalis serveriui), grazinti (grąžinti debesiui).
set -o pipefail
sql() { psql -qAtX -v ON_ERROR_STOP=1 "$@"; }
admin() { PGUSER=supabase_admin sql "$@"; }
# SQL su debesies atsakymu: jis perduodamas kintamuoju p
su_ats() { printf '%s\n' '\set p `cat /tmp/ats`' "$1"; }
klaida() { printf '%s\n' "$1" >&2; sql -v e="$1" <<<"update deze.me set error = left(:'e', 200), error_at = now()"; }

# Kreipiasi į debesį: funkcijos pavadinimas ir užklausa be dėžės kodo; atsakymas lieka faile /tmp/ats
debesis() {
  local status url key code
  { read -r url; read -r key; read -r code; } </raktai/debesis
  : >/tmp/ats
  status=$(printf '{"p_code":"%s",%s' "$code" "${2#\{}" |
    curl -sS -m 90 --connect-timeout 15 -o /tmp/ats -w '%{http_code}' -H "apikey: $key" -H 'Content-Type: application/json' --data-binary @- "$url/rest/v1/rpc/$1" 2>/tmp/klaida)
  case "$status" in 200 | 204) sql -c 'update deze.me set seen_at = now(), error = null, error_at = null'; return ;; esac
  klaida "$status $(head -c 150 /tmp/ats) $(head -c 100 /tmp/klaida)"
  # darbą perėmė atsarginė dėžė: ši užsirakina, kad žmonės nedirbtų dviejose vietose
  ! grep -q box_replaced /tmp/ats || sql -c "update deze.me set state = 'pakeista' where gen > 0"
  return 2
}
siusti() {
  [ -r /raktai/debesis ] || return 3
  local next n
  # po atkūrimo iš kopijos pirma sužinoma, ko trūksta
  next=$(sql -c "select deze.missed() from deze.me where state <> 'pakeista'") || return 1
  if [ -n "$next" ]; then
    debesis base_missed "$next" || return 2
    su_ats "select deze.recover(:'p'::jsonb) \g /dev/null" | sql || { klaida 'nepavyko įrašyti trūkstamų įrašų'; return 1; }
  fi
  while :; do
    next=$(sql -c "select deze.next() from deze.me where state = 'misijoje' or state = 'ruosiama' and exists (select 1 from deze.sendable)") || return 1
    [ -n "$next" ] || return 3
    debesis base_receive "$next" || return 2
    n=$(su_ats "select deze.done(:'p'::jsonb);" | sql) || return 1
    [ "$n" -gt 0 ] || return 0
  done
}
# Naujiems žmonėms sukuriamos paskyros su laikinais slaptažodžiais; numeris tas pats kaip debesyje
paskyros() {
  local id vardas pw
  su_ats "select deze.invite(:'p'::jsonb) \g /dev/null" | admin || return 1
  su_ats "select x->'user'->>'user_id', x->'user'->>'username' from jsonb_array_elements(:'p'::jsonb->'people') x where not exists (select 1 from public.members m where m.user_id = (x->'user'->>'user_id')::uuid);" | admin >/tmp/zmones || return 1
  while IFS='|' read -r id vardas <&3; do
    pw=$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')
    sql -v u="$vardas" -v w="$pw" <<<"insert into deze.passwords values (:'u', :'w') on conflict (username) do update set pw = excluded.pw" || return 1
    printf '{"id":"%s","email":"%s@emt.invalid","password":"%s","email_confirm":true}' "$id" "$vardas" "$pw" |
      curl -sS -m 30 --fail-with-body -o /dev/null -H "Authorization: Bearer $SERVICE_KEY" -H 'Content-Type: application/json' --data-binary @- http://auth:9999/admin/users || return 1
  done 3</tmp/zmones
}
atnaujinti() {
  [ -r /raktai/debesis ] || return 3
  local ask
  [ "$(sql -c 'select state from deze.me')" != pakeista ] || return 3
  ask=$(sql -c 'select deze.ask()') && debesis base_refresh "$ask" || return 2
  if ! { { [ "$(su_ats "select :'p'::jsonb->>'same';" | sql)" = true ] || paskyros; } && su_ats "select deze.refresh(:'p'::jsonb) \g /dev/null" | admin; } 2>/tmp/klaida; then
    klaida "nepavyko įrašyti debesies duomenų: $(head -c 150 /tmp/klaida)"; return 1
  fi
}
# Kurias dalis perduoti ar grąžinti: mygtuku pažymėtas arba, paleidus komandą, visas tinkamas
dalys() { sql -v k="$1" <<<"select nullif(case when want = :'k' then want_parts when :'k' = 'grazinti' then parts else deze.minus(deze.all_parts(), parts || back || array(select part from deze.claims) || case when clinic_out then '{kli}' else '{}'::text[] end) end, '{}') from deze.me"; }
# Nuo šio veiksmo pasirinktas dalis keičia tik šis serveris
perimti() {
  local k p
  for k in 1 2 3; do
    atnaujinti || return
    p=$(dalys perimti) || return 1
    [ -n "$p" ] || return 0
    debesis base_start "$(sql -v d="$p" <<<"select deze.start_ask(:'d')")" && { sql -v d="$p" <<<"update deze.me set parts = deze.plus(parts, :'d'), want = null, want_by = null, want_parts = '{}', want_error = null, error = null, error_at = null"; return; }
    grep -q '"changed"' /tmp/ats || return 2   # ką tik kažkas pakeitė misiją: paimama dar kartą
  done
  return 2
}
# Be ryšio pradėtos dalys: debesis jas perduoda arba, jei jos tuo metu keistos ir debesyje, laukia žmogaus sprendimo
sutarti() {
  local d
  for d in $(sql -c 'select part from deze.claims order by part'); do
    debesis base_claim "$(sql -v d="$d" <<<"select deze.claim_ask(:'d')")" || return 2
    su_ats "select deze.settled(:'p'::jsonb) \g /dev/null" | sql 2>/tmp/klaida || { klaida "nepavyko sujungti dalies $d: $(head -c 150 /tmp/klaida)"; return 1; }
  done
}
# Išsiunčia viską, užrakina grąžinamas dalis ir paprašo debesies sutikrinti. 4 – duomenys nesutampa, dalys lieka serveryje.
grazinti() {
  local k p
  [ -r /raktai/debesis ] || return 3
  back() { [ "$(sql -c "select back <> '{}' from deze.me")" = t ]; }
  for k in 1 2 3; do
    ! back || break
    p=$(dalys grazinti) || return 1
    [ -n "$p" ] || return 3
    siusti || return
    sql -v d="$p" <<<"select deze.finish_lock(:'d') \g /dev/null"
  done
  back || return 2
  if debesis base_finish "$(sql -c 'select deze.finish_ask()')"; then sql -c 'select deze.finished(true)' >/dev/null; return; fi
  # be aiškaus atsakymo dalys lieka užrakintos: nežinia, ar debesis spėjo priimti, o abi pusės vienu metu keisti negali
  grep -q '"not_same"' /tmp/ats || return 2
  sql -c 'select deze.finished(false)' >/dev/null; return 4
}
pranesti() {
  local zinia
  [ -r /raktai/debesis ] || return 3
  zinia=$(sql -c 'select deze.note()') || return 1
  [ -n "$zinia" ] || return 0
  debesis base_note "$zinia" || return 2
  sql -v z="$zinia" <<<"update deze.me set want_told = true where deze.note() = :'z'::jsonb"
}
# Vienas nuolatinio darbo ratas. Mygtukų prašymai ateina iš debesies arba iš pačios dėžės langų.
ratas() {
  siusti; pranesti
  if atnaujinti; then sutarti; siusti; fi
  case "$(sql -c "select case when back <> '{}' then 'grazinti' when want in ('perimti', 'grazinti') then want end from deze.me")" in
    # mygtukas galėjo būti paspaustas jau po pirmo pranešimo: debesis turi žinoti, kas prašė
    perimti) pranesti; perimti ;;
    grazinti) pranesti; grazinti; pranesti ;;
  esac
}
# Laukia kito rato, bet dėžėje paspaudus mygtuką pradeda per 5 s
laukti() {
  local liko=$KAS buvo dabar zyma='select deze.note()'
  buvo=$(sql -c "$zyma")
  while [ "$liko" -gt 0 ]; do
    sleep $((liko < 5 ? liko : 5)) & wait $!
    liko=$((liko - 5)); dabar=$(sql -c "$zyma"); [ "$dabar" = "$buvo" ] || return 0
  done
}
# Vienu metu dirba tik vienas: nuolatinis siuntimas ir žmogaus paleista komanda nesusikerta
vienas() { (flock 9; "$@") 9>/tmp/uzraktas; }
case "${1:-}" in
  karta) vienas siusti; exit ;;
  atnaujinti | perimti | grazinti) vienas "$1"; exit ;;
esac
while :; do vienas ratas; laukti; done
