#!/usr/bin/env bash
# Siunčia dėžės pakeitimus į debesį. Veikia nuolat; nesant ryšio pakeitimai lieka eilėje.
# raktai/debesis: URL, viešas raktas ir dėžės kodas, po vieną eilutėje. Su parametru „karta“ siunčia, kol eilė ištuštėja, ir baigia.
set -o pipefail
sql() { psql -qAtX -v ON_ERROR_STOP=1 "$@"; }
klaida() { sql -v e="$1" <<<"update deze.me set error = left(:'e', 200), error_at = now()"; }

# Kreipiasi į debesį: funkcijos pavadinimas ir užklausa be dėžės kodo; atsakymas lieka faile /tmp/ats
debesis() {
  local status
  : >/tmp/ats
  status=$(printf '{"p_code":"%s",%s' "$code" "${2#\{}" |
    curl -sS -m 90 --connect-timeout 15 -o /tmp/ats -w '%{http_code}' -H "apikey: $key" -H 'Content-Type: application/json' --data-binary @- "$url/rest/v1/rpc/$1" 2>/tmp/klaida)
  [ "$status" = 200 ] || { klaida "$status $(head -c 150 /tmp/ats) $(head -c 100 /tmp/klaida)"
    # darbą perėmė atsarginė dėžė: ši užsirakina, kad žmonės nedirbtų dviejose vietose
    ! grep -q box_replaced /tmp/ats || sql -c "update deze.me set state = 'pakeista'"
    return 2; }
}
siusti() {
  [ -r /raktai/debesis ] || return 3
  { read -r url; read -r key; read -r code; } </raktai/debesis
  local next
  # po atkūrimo iš kopijos pirma sužinoma, ko trūksta
  next=$(sql -c "select deze.missed() from deze.me where state = 'misijoje'") || return 1
  if [ -n "$next" ]; then
    debesis base_missed "$next" || return 2
    printf '%s\n' '\set p `cat /tmp/ats`' "select deze.recover(:'p'::jsonb) \g /dev/null" | sql || { klaida 'nepavyko įrašyti trūkstamų įrašų'; return 1; }
  fi
  while :; do
    next=$(sql -c "select deze.next() from deze.me where state = 'misijoje'") || return 1
    [ -n "$next" ] || return 3
    debesis base_receive "$next" || return 2
    n=$(printf '%s\n' '\set p `cat /tmp/ats`' "select deze.done(:'p'::jsonb);" | sql) || return 1
    [ "$n" -gt 0 ] || return 0
  done
}
if [ "$1" = karta ]; then siusti; exit; fi
while :; do siusti; sleep "$KAS" & wait $!; done
