#!/usr/bin/env bash
# Kai yra ryšys, siunčia dėžės pakeitimus į debesį ir pasiima, kas pasikeitė debesyje. Nesant ryšio pakeitimai lieka eilėje.
# raktai/debesis: URL, viešas raktas ir dėžės kodas, po vieną eilutėje.
# Be parametrų dirba nuolat. Vieną kartą: karta (išsiųsti), atnaujinti (pasiimti), perimti (perduoti misiją dėžei).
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
  case "$status" in 200 | 204) return 0 ;; esac
  klaida "$status $(head -c 150 /tmp/ats) $(head -c 100 /tmp/klaida)"
  # darbą perėmė atsarginė dėžė: ši užsirakina, kad žmonės nedirbtų dviejose vietose
  ! grep -q box_replaced /tmp/ats || sql -c "update deze.me set state = 'pakeista'"
  return 2
}
siusti() {
  [ -r /raktai/debesis ] || return 3
  local next n
  # po atkūrimo iš kopijos pirma sužinoma, ko trūksta
  next=$(sql -c "select deze.missed() from deze.me where state = 'misijoje'") || return 1
  if [ -n "$next" ]; then
    debesis base_missed "$next" || return 2
    su_ats "select deze.recover(:'p'::jsonb) \g /dev/null" | sql || { klaida 'nepavyko įrašyti trūkstamų įrašų'; return 1; }
  fi
  while :; do
    next=$(sql -c "select deze.next() from deze.me where state = 'misijoje'") || return 1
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
  local ask dabar ten
  dabar=$(sql -c 'select state from deze.me') || return 1
  case "$dabar" in '' | ruosiama | misijoje) ;; *) return 3 ;; esac
  ask=$(sql -c 'select deze.ask()') && debesis base_refresh "$ask" || return 2
  ten=$(su_ats "select :'p'::jsonb->>'state';" | sql) || return 1
  # Misija jau perduota, tik atsakymas buvo pasimetęs. Tuo metu dėžė turėjo tą patį, ką debesis, todėl galima dirbti.
  if [ "$dabar" = ruosiama ] && [ "$ten" = misijoje ]; then sql -c "update deze.me set state = 'misijoje', fresh_check = null"; return; fi
  if [ "$(su_ats "select :'p'::jsonb->>'same';" | sql)" = true ]; then sql -c "update deze.me set fresh_at = now()$([ "$dabar" = misijoje ] || echo ', error = null, error_at = null')"; return; fi
  if ! { paskyros && su_ats "select deze.$([ "$ten" = ruosiama ] && echo load || echo refresh)(:'p'::jsonb) \g /dev/null" | admin; } 2>/tmp/klaida; then
    klaida "nepavyko įrašyti debesies duomenų: $(head -c 150 /tmp/klaida)"; return 1
  fi
}
# Nuo šio veiksmo misiją keičia tik dėžė
perimti() {
  local k
  for k in 1 2 3; do
    atnaujinti || return
    [ "$(sql -c 'select state from deze.me')" = ruosiama ] || return 0
    debesis base_start "$(sql -c "select jsonb_build_object('p_check', fresh_check) from deze.me")" && { sql -c "update deze.me set state = 'misijoje', fresh_check = null, error = null, error_at = null"; return; }
    grep -q '"changed"' /tmp/ats || return 2   # ką tik kažkas pakeitė misiją: paimama dar kartą
  done
  return 2
}
# Vienu metu dirba tik vienas: nuolatinis siuntimas ir žmogaus paleista komanda nesusikerta
vienas() { (flock 9; "$@") 9>/tmp/uzraktas; }
case "${1:-}" in
  karta) vienas siusti; exit ;;
  atnaujinti | perimti) vienas "$1"; exit ;;
esac
while :; do vienas siusti; vienas atnaujinti; sleep "$KAS" & wait $!; done
