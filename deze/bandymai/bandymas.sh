#!/usr/bin/env bash
# Visas dėžės kelias su pramanytais duomenimis: „debesis“ ir trys dėžės šiame kompiuteryje. Tikro debesies neliečia.
# Trunka apie 2 min. Aplankas ir konteineriai pašalinami pabaigoje, nebent PALIKTI=1.
# PAPILDOMAI – papildomas compose failas visoms trims (pvz., jei tinklui reikia savo sertifikato).
set -uo pipefail
src=$(cd "$(dirname "$0")/../.." && pwd); W=${APLANKAS:-$(mktemp -d)}; gerai=0; blogai=0
ok() { if [ "$1" = "$2" ]; then gerai=$((gerai + 1)); echo "gerai: $3"; else blogai=$((blogai + 1)); echo "BLOGAI: $3 (yra: ${1:0:500}; turi būti: ${2:0:200})"; fi; }
yra() { case "$1" in *"$2"*) ok 1 1 "$3" ;; *) ok "$1" "...$2..." "$3" ;; esac; }
i() { local n=$1; shift; (cd "$W/$n/deze" && COMPOSE_PROJECT_NAME=dz-$n "$@"); }
q() { local n=$1; shift; i "$n" docker compose exec -T db psql -qAtX -U postgres -v ON_ERROR_STOP=1 "$@" 2>&1; }
# veiksmas žmogaus vardu: serveris, žmogus, SQL. safeupdate – kaip per PostgREST: keisti be „where“ neleidžiama
v() { q "$1" -U supabase_admin -c "load 'safeupdate'" -c "select set_config('request.jwt.claims', json_build_object('sub', user_id, 'role', 'authenticated', 'aal', 'aal2')::text, false) from members where username = '$2'" -c 'set role authenticated' -c "$3" | tail -n +2; }
paruosti() { # vardas, https, http
  local d=$W/$1; mkdir -p "$d"; tar -C "$src" --exclude=.git --exclude=node_modules --exclude=deze/.env --exclude=deze/raktai -cf - . | tar -C "$d" -xf -
  if [ -n "${PAPILDOMAI:-}" ]; then cp "$PAPILDOMAI" "$d/deze/docker-compose.override.yml"; fi
  if [ "$1" = debesis ]; then # tie patys konteineriai, tik su debesies puse ir atviru http prievadu
    cat "$d/deze/sql/debesis.sql" "$d/deze/sql/debesis-istorija.sql" "$d/deze/sql/debesis-istorija-visa.sql" "$d/deze/sql/debesis-mygtukai.sql" "$d/deze/sql/debesis-veikla.sql" "$d/deze/sql/bendra-dalys.sql" "$d/deze/sql/debesis-dalys.sql" >"$d/deze/sql/baze.sql"; : >"$d/deze/sql/bendra-dalys.sql"; sed -i.b 's#^http://web:8000#:8000#' "$d/deze/Caddyfile"
    sed -i.b 's#^    ports: \[\(.*\)\]#    ports: [\1, "8000:8000"]#' "$d/deze/docker-compose.yml"
  fi
  i "$1" env HTTPS_PORT="$2" HTTP_PORT="$3" SIUSTI_KAS=2 ./lemtis.sh idiegti lemtis.local >"$W/$1.log" 2>&1 || { cat "$W/$1.log"; echo "neįdiegta: $1"; }
}
valyti() { for n in debesis deze1 deze2 deze3; do [ ! -d "$W/$n" ] || i $n docker compose down -v >/dev/null 2>&1; done; rm -rf "$W"; }
[ -n "${PALIKTI:-}" ] || trap valyti EXIT
sulaukti() { local k; for k in $(seq 1 30); do [ "$(q "$1" -c "$2")" != "$3" ] || return 0; sleep 1; done; return 1; }
issiusta() { sulaukti "$1" "select count(*) from deze.outbox where sent_at is null" 0; }
vienodi() { # dėžė, aprašymas: visi įrašai abiejose pusėse vienodi
  local a b; a=$(q "$1" -c "select deze.sums(mission_id, patients) from deze.me"); b=$(q debesis -c "select deze.sums('$M', $P)"); ok "$a" "$b" "$2"; }

paruosti debesis 14431 10801 & paruosti deze1 14432 10802 & paruosti deze2 14433 10803 & paruosti deze3 14434 10804 & wait

echo '== Debesis: pramanyti žmonės ir misija'
for u in vadovas reg med kandidatas; do
  q debesis -c "insert into invites (username, name, team_id, sys, must_change) values ('$u', 'Pramanytas $u', 'lt-emt', '$u' = 'vadovas', false)"
  i debesis docker compose exec -T db curl -sS -o /dev/null -H "Authorization: Bearer $(sed -n 's/^SERVICE_KEY=//p' "$W/debesis/deze/.env")" -H 'Content-Type: application/json' -d "{\"email\":\"$u@emt.invalid\",\"password\":\"Pramanytas-123\",\"email_confirm\":true}" http://auth:9999/admin/users
done
q debesis -c "insert into rights select 'lt-emt', user_id, 'mis', case username when 'vadovas' then 3 else 1 end from members where username <> 'kandidatas' on conflict do nothing" -c "insert into crew (id, team_id, name, role) values ('b-1', 'lt-emt', 'Pramanytas Narys', 'gydytojas')"
nauja() { M=$(v debesis vadovas "select create_mission('lt-emt', 'pratybos', '$1', 'Šalis', '', '2026-12-20', '', 'America/Caracas')"); v debesis vadovas "select clinic_open('$M', '$2', (select auth.uid()))" >/dev/null
  for u in med:medikas reg:registracija; do v debesis vadovas "select set_clinic_staff('$M', '$(q debesis -c "select user_id from members where username = '${u%%:*}'")', null, '${u##*:}')" >/dev/null; done; }
nauja 'Dėžės bandymas' BAZ; P=true
# eismo įvykis kelionėje: pačios atkarpos į dėžę nekeliauja, bet incidentas su nuoroda į ją turi keliauti abiem kryptimis
q debesis -c "insert into trip_legs (id, mission_id, no, what, way, origin, target, depart_tz, arrive_tz) values ('atk-1', '$M', 1, 'people', 'car', 'Vilnius', 'Bazė', 'UTC', 'UTC')" -c "insert into mission_incidents (id, mission_id, at, kind, what, leg_id, made_name) values ('eismo-1', '$M', now(), 'traffic', 'Pramanytas eismo įvykis', 'atk-1', 'Pramanytas')"
URL="http://$(docker network inspect bridge -f '{{(index .IPAM.Config 0).Gateway}}'):8000"; KEY=$(sed -n 's/^ANON_KEY=//p' "$W/debesis/deze/.env")
paimti() { local n=$1; printf '%s\n' "$2" | i "$n" ./lemtis.sh paimti "$URL" "$KEY" 2>&1; }

echo '== Perdavimas į dėžę'
yra "$(v debesis reg "select base_prepare('$M', 'Dėžė 1', true)")" denied 'dėžę ruošia tik sistemos administratorius'
yra "$(q deze1 -c "insert into missions (id) values ('x')")" not_started 'tuščioje dėžėje nieko įrašyti negalima'
K=$(v debesis vadovas "select base_prepare('$M', 'Dėžė 1', true)")
yra "$(paimti deze1 "$(printf 'a%.0s' $(seq 64))")" bad_box 'su neteisingu kodu misija neatiduodama'
yra "$(paimti deze1 "$K")" 'Serveris parengtas' 'misija paimta'

echo '== Parengtis: misija dar keičiama debesyje, dėžė pati atsinaujina'
yra "$(v deze1 vadovas "select save_rotation('$M', 1, '2026-12-20', '2027-01-03')")" ERROR 'parengties būsenoje dėžėje keisti negalima'
sulaukti debesis "select count(*) from deze.syncs" 1   # dėžė patvirtino pirmą įrašymą
v debesis vadovas "select save_rotation('$M', 2, '2027-01-04', '2027-01-18')" >/dev/null
zmogus() { q debesis -c "insert into invites (username, name, team_id, must_change) values ('$1', 'Pramanytas $1', 'lt-emt', false)"
  i debesis docker compose exec -T db curl -sS -o /dev/null -H "Authorization: Bearer $(sed -n 's/^SERVICE_KEY=//p' "$W/debesis/deze/.env")" -H 'Content-Type: application/json' -d "{\"email\":\"$1@emt.invalid\",\"password\":\"Pramanytas-123\",\"email_confirm\":true}" http://auth:9999/admin/users
  v debesis vadovas "select set_right('lt-emt', '$(q debesis -c "select user_id from members where username = '$1'")', 'mis', 1)" >/dev/null; }
zmogus naujas
sulaukti deze1 "select count(*) from members where username = 'naujas'" 1 && sulaukti deze1 "select count(*) from rotations" 2
ok "$(q deze1 -c "select (select count(*) from rotations), (select state from deze.me), (select count(*) from deze.passwords)")" '2|ruosiama|1' 'nauja rotacija ir naujas žmogus dėžę pasiekė patys'
sulaukti debesis "select fresh_at is not null from deze.boxes where state = 'ruosiama'" t; ok $? 0 'debesis žino, kad dėžė turi naujausius duomenis'
prasyti() { v "$1" "$2" "select base_ask('$M', $3, ${4:-null})"; }
bukle() { v "$1" "${3:-vadovas}" "select concat_ws('|', $2) from base_state('$M') s"; }
sulaukti debesis "select can_ask from deze.boxes where mission_id = '$M'" t; ok $? 0 'debesis žino, kad dėžė supranta mygtukus'
yra "$(prasyti debesis reg "'perimti'")$(prasyti deze1 reg "'perimti'")" denied 'be teisių perduoti misijos negalima'
yra "$(prasyti debesis vadovas "'grazinti'")" box_state 'neperduotos misijos grąžinti negalima'
i deze1 docker compose stop siuntejas >/dev/null 2>&1; prasyti debesis vadovas "'perimti'" >/dev/null
ok "$(bukle debesis "s ->> 'want', s ->> 'want_by', s ->> 'may'")|$(bukle debesis "s ->> 'may'" reg)" 'perimti|Pramanytas vadovas|true|false' 'prašymas matomas, kol dėžė nepasiekiama'
prasyti debesis vadovas null >/dev/null; i deze1 docker compose start siuntejas >/dev/null 2>&1; sleep 6
ok "$(q deze1 -c "select state, want is null from deze.me")" 'ruosiama|t' 'atšauktas prašymas nevykdomas'
yra "$(prasyti deze1 vadovas "'perimti'")" denied 'kol laikinas slaptažodis nepakeistas, dėžėje perduoti negalima'
q deze1 -c "update members set must_change = false"; prasyti deze1 vadovas "'perimti'"; sulaukti deze1 "select state from deze.me" misijoje; ok $? 0 'misija perduota mygtuku pačioje dėžėje'
ok "$(q debesis -c "select left_by, want is null from deze.boxes where mission_id = '$M'")" 'Pramanytas vadovas|t' 'debesis žino, kas perdavė'
vienodi deze1 'po perdavimo abi pusės vienodos'
yra "$(v debesis vadovas "select set_mission_stage('$M', (select stage from missions where id = '$M'), 'veikla')")" mission_at_base 'debesyje misijos keisti nebegalima'
ok "$(q debesis -c "select state from deze.boxes")" misijoje 'debesis žino, kad dėžė misijoje'
q deze1 -c "update members set must_change = false"
yra "$(v deze1 vadovas "select create_mission('lt-emt', 'pratybos', 'Kita', 'Šalis', '', '2026-12-20', '', 'UTC')")" other_mission 'dėžėje kitos misijos sukurti negalima'
yra "$(v deze1 vadovas "select save_crew('lt-emt', 'b-1', null, '{\"name\":\"Kitas\"}')")" ERROR 'narių dėžėje keisti negalima'

ok "$(q deze1 -c "select string_agg(username, ',' order by username) from members")" med,naujas,reg,vadovas 'žmogus be teisių misijose paskyros dėžėje negauna'
laukai() { v "$1" vadovas "select save_clinic_fields('$M', (s ->> 'version')::int, (select jsonb_agg(x.value || jsonb_build_object('on', x.value ->> 'id' <> 'gyvena' and (x.value ->> 'on')::boolean)) from jsonb_array_elements(s -> 'fields') x)) from (select clinic_state('$M') -> 'template' s) y"; }
yra "$(laukai deze1)" only_in_cloud 'kortelės laukų dėžėje keisti negalima'

echo '== Antra dėžė kitoje tos pačios komandos misijoje'
M1=$M; nauja 'Antras bandymas' ANT; M2=$M; K2=$(v debesis vadovas "select base_prepare('$M2', 'Dėžė 3', false)"); M=$M1
v debesis vadovas "select set_right('lt-emt', '$(q debesis -c "select user_id from members where username = 'med'")', 'mis', 2)" >/dev/null
q debesis -c "insert into mission_leads (mission_id, user_id, by_name) select '$M2', user_id, name from members where username = 'med' on conflict (mission_id) do update set user_id = excluded.user_id"
paimti deze3 "$K2" >/dev/null; sulaukti debesis "select can_ask from deze.boxes where mission_id = '$M2'" t; M=$M2
prasyti debesis med "'perimti'"; sulaukti deze3 "select state from deze.me" misijoje; ok $? 0 'antra dėžė savo misiją paėmė misijos vadovui paspaudus svetainėje'
q deze3 -c "update members set must_change = false"; ok "$(bukle deze3 "s ->> 'may'" med)$(bukle deze3 "s ->> 'may'" reg)" truefalse 'misijos vadovas ir dėžėje turi mygtuką, kiti ne'; M=$M1
q deze3 -c "update members set must_change = false"
antra() { M=$M2; P=false; "$@"; M=$M1; P=true; }

echo '== Prisijungimas dėžėje per HTTPS'
w() { curl -sk --noproxy '*' --resolve lemtis.local:14432:127.0.0.1 -o /dev/null -w '%{http_code}' "$@"; }
A=$(sed -n 's/^ANON_KEY=//p' "$W/deze1/deze/.env"); pw=$(sed -n 's/^reg	//p' "$W/deze1/deze/paskyros.txt")
ok "$(w -H "apikey: $A" -H 'Content-Type: application/json' -d "{\"email\":\"reg@emt.invalid\",\"password\":\"$pw\"}" 'https://lemtis.local:14432/auth/v1/token?grant_type=password')" 200 'laikinas slaptažodis tinka'
ok "$(w https://lemtis.local:14432/app)$(w https://lemtis.local:14432/klinika)$(w https://lemtis.local:14432/config.js)$(w https://lemtis.local:14432/kalbos/de/bendra.js)" 200200200200 'langai ir vertimai atsidaro'
ok "$(w -H "Authorization: Bearer $(sed -n 's/^SERVICE_KEY=//p' "$W/deze1/deze/.env")" https://lemtis.local:14432/auth/v1/admin/users)" 403 'paskyrų administravimas per tinklą uždarytas'
ok "$(w https://lemtis.local:14432/personalas)$(w https://lemtis.local:14432/biudzetas)" 404404 'narių kortelių ir biudžeto dėžėje nėra'

echo '== Darbas ir siuntimas'
skubus() { v "$1" reg "select clinic_urgent('$M', gen_random_uuid())" >/dev/null; }
for k in $(seq 1 24); do skubus deze1 & [ $((k % 8)) != 0 ] || wait; [ $k -gt 9 ] || antra skubus deze3 & done; wait
v deze1 vadovas "select save_rotation('$M', 1, '2026-12-20', '2027-01-03')" >/dev/null
v deze1 vadovas "select set_answer('$M', 1, 'b-1', 'taip')" >/dev/null
v deze1 vadovas "select set_clinic_staff('$M', (select user_id from clinic_staff where role = 'medikas'), 'medikas', null)" >/dev/null
q deze1 -c "update missions set comp = jsonb_set(comp, '{extra}', '[\"bandymas\"]')"
v deze1 vadovas "select set_answer('$M', 1, 'b-1', 'gali')" >/dev/null
v deze1 vadovas "select team_pick('$M', 1, 0, '[{\"crew\": \"b-1\", \"post\": \"gydytojas\"}]')" >/dev/null
q deze1 -c "update team_sheets set file = convert_to(repeat('a', 5000000), 'UTF8'), file_name = 'didelis.pdf'"
v deze3 vadovas "select save_rotation('$M2', 1, '2026-12-20', '2027-01-03')" >/dev/null
nauja 'Trečias bandymas' TRE; yra "$(laukai debesis | tr '\n' ' '; q debesis -c "select 'versija '||max(version) from clinic_templates")" 'versija 2' 'debesyje laukus keisti galima ir dėžėms esant misijose'; M=$M1
issiusta deze1; ok "$(q debesis -c "select count(*), count(distinct no) from clinic_visits")" '24|24' '24 pacientai, registruoti vienu metu, debesyje be pasikartojimų'
vienodi deze1 'po darbo abi pusės vienodos (kūrimas, keitimas, trynimas)'
V=$(q deze1 -c "select id from clinic_visits where seq = 3"); v deze1 vadovas "select clinic_move('$V', 1, 'vyksta')" >/dev/null; v deze1 vadovas "select clinic_finish('$V', 2, '{8,36,44}')" >/dev/null
q deze1 -c "update clinic_visits set age = 30, sex = 'vyras' where id = '$V'"; ataskaita() { v "$1" vadovas "select clinic_report('$M', null) $2"; }
v deze1 vadovas "select clinic_report_approve('$M', (r ->> 'day')::date, r ->> 'hash', '', '') from clinic_report('$M', null) r" >/dev/null; issiusta deze1
ok "$(ataskaita debesis "#>> '{tally,rows}'")|$(ataskaita debesis "#>> '{approved,0,n}'")" '{"8": [0, 1, 0], "36": [0, 1, 0], "44": [0, 1, 0]}|1' 'serveryje baigtas apsilankymas ir patvirtinta dienos ataskaita matomi debesyje'
vienodi deze1 'po dienos ataskaitos abi pusės vienodos'
yra "$(v debesis vadovas "select clinic_report_approve('$M', current_date - 1, '', '', '')")" mission_at_base 'kol misija serveryje, debesyje ataskaitos tvirtinti negalima'
dienos() { v "$1" vadovas "select clinic_state('$M') -> 'counts'"; }
ok "$(dienos debesis)|$(dienos debesis | grep -c 24)" "$(dienos deze1)|1" 'serverio pacientai įskaičiuoti į debesies klinikos dienos skaičius'
ok "$(q debesis -c "select (select count(*) from team_picks), (select length(file) from team_sheets)")" '1|5000000' 'komandos sudėtis ir didelis failas nukeliavo'
sulaukti deze3 "select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl where sent_at is null and not patient" 0
antra vienodi deze3 'antra dėžė dirbo tuo pačiu metu, jos misija irgi vienoda'
ok "$(v debesis vadovas "select string_agg(x ->> 'name'||' '||(x ->> 'state')||' '||(x ->> 'patients'), ', ' order by x ->> 'name') from jsonb_array_elements(base_boxes('lt-emt') -> 'boxes') x")" 'Dėžė 1 misijoje 24, Dėžė 3 misijoje 9' 'administratorius mato abi dėžes'
yra "$(v debesis reg "select base_boxes('lt-emt')")" denied 'kiti dėžių sąrašo nemato'

echo '== Misijos metu Lietuva keičia narius, teises ir laukus'
uid() { q debesis -c "select user_id from members where username = '$1'"; }
zmogus velyvas; v debesis vadovas "select set_active('lt-emt', '$(uid naujas)', false)" >/dev/null
q debesis -c "insert into crew (id, team_id, name, role) values ('b-2', 'lt-emt', 'Vėlesnis Narys', 'gydytojas')" -c "update crew set name = 'Pervadintas Narys' where id = 'b-1'" -c "insert into crew_docs (crew_id, kind, valid_until, checked_on, checked_by) select 'b-1', id, '2030-01-01', '2026-12-26', 'Pramanytas' from doc_kinds limit 1"
for n in deze1 deze3; do sulaukti $n "select (select count(*) from crew) + (select count(*) from members where username = 'velyvas') + (select count(*) from team_people where not active)" 4
  ok "$(q $n -c "select (select string_agg(name, ', ' order by id) from crew), (select count(*) from crew_docs), (select max(version) from clinic_templates), (select active from team_people join members using (user_id) where username = 'naujas')")" 'Pervadintas Narys, Vėlesnis Narys|1|2|f' "$n: narys, dokumentas, kortelės laukai ir atimta prieiga atėjo iš debesies"; done
yra "$(v deze1 vadovas "select set_right('lt-emt', '$(uid reg)', 'mis', 2)")" only_in_cloud 'teisių dėžėje keisti negalima'
yra "$(q deze1 -c "insert into invites (username, name, team_id, by_user) values ('vietinis', 'Vietinis', 'lt-emt', '$(uid vadovas)')")" only_in_cloud 'žmonių dėžėje kviesti negalima'
v deze1 vadovas "select set_answer('$M', 1, 'b-2', 'gali')" >/dev/null; issiusta deze1; vienodi deze1 'naujas narys bazėje iškart naudojamas, abi pusės vienodos'
ok "$(v deze1 vadovas "select (s ->> 'here') || (s ->> 'linked') || ((s ->> 'now')::timestamptz - (s ->> 'fresh_at')::timestamptz < '1 min') from base_state('$M') s")" truetruetrue 'dėžė rodo, kurio laiko debesies duomenis turi'

echo '== Sinchronizavimo istorija'
syncs() { q debesis -c "select count(*) from deze.syncs s join deze.boxes b on b.id = s.box where b.mission_id = '$1' and $2"; }
ok "$(syncs "$M1" "dir = 'i_deze' and first and (items ->> 'missions')::int = 1")" 1 'pirmas misijos įrašymas matomas istorijoje'
ok "$(syncs "$M1" "dir = 'i_deze' and not first and items ? 'rotations' and not items ? 'missions'")|$(syncs "$M1" "dir = 'i_deze' and items ? 'crew' and items ? 'docs'")" '1|1' 'istorija rodo tik tai, kas pasikeitė'
ok "$(q debesis -c "select sum((items ->> 'patients')::int) from deze.syncs s join deze.boxes b on b.id = s.box where b.mission_id = '$M2'")|$(syncs "$M2" "items ? 'clinic_visits'")" '9|0' 'be leidimo istorijoje tik pacientų skaičius'
yra "$(v debesis reg "select base_syncs('lt-emt')")" denied 'kiti istorijos nemato'
ok "$(v debesis vadovas "select count(*) from jsonb_object_keys(base_syncs('lt-emt'))")" 2 'administratorius mato abiejų dėžių istoriją'
q debesis -c "insert into deze.syncs (box, at, dir, items) overriding system value select b.id, now() - interval '1 day', 'i_deze', '{\"crew\": 1}' from deze.boxes b, generate_series(1, 260) where b.mission_id = '$M2'"
B=$(q debesis -c "select id from deze.boxes where mission_id = '$M2'"); L=$(v debesis vadovas "select base_syncs('lt-emt') -> '$B' -> -1 ->> 'id'")
ok "$(v debesis vadovas "select jsonb_array_length(base_syncs('lt-emt') -> '$B') || '|' || jsonb_array_length(x) || '|' || bool_and((y ->> 'id')::bigint < $L) from base_syncs_older('lt-emt', $B, $L) x, jsonb_array_elements(x) y group by x")" '20|50|true' 'senesni įrašai rodomi dalimis'
q debesis -c "select deze.sync_note($B, 'is_dezes', '{\"crew\": 1}')" >/dev/null; ok "$(q debesis -c "select count(*) > 260 from deze.syncs where box = $B")" t 'istorija netrinama'
yra "$(v debesis reg "select base_syncs_older('lt-emt', $B, 999999)")" denied 'kiti senesnių įrašų nemato'

echo '== Misijos veikla: išvykos, trumpi išėjimai, užduotys, įvykių registras'
nario_id() { q "$1" -c "select user_id from members where username = 'eilinis'"; }
q debesis -c "insert into invites (username, name, team_id, must_change) values ('eilinis', 'Pramanytas eilinis', 'lt-emt', false)"
i debesis docker compose exec -T db curl -sS -o /dev/null -H "Authorization: Bearer $(sed -n 's/^SERVICE_KEY=//p' "$W/debesis/deze/.env")" -H 'Content-Type: application/json' -d '{"email":"eilinis@emt.invalid","password":"Pramanytas-123","email_confirm":true}' http://auth:9999/admin/users
q debesis -c "insert into crew (id, team_id, name, role, user_id) values ('b-3', 'lt-emt', 'Eilinis Narys', 'slaugytojas', '$(nario_id debesis)')"
sulaukti deze1 "select count(*) from crew where id = 'b-3'" 1; sleep 3; ok "$(nario_id deze1)" '' 'į misiją nepaskirtas narys be Misijų teisės paskyros serveryje negauna'
q deze1 -c "insert into team_picks (mission_id, no, crew_id, post, state, by_name) values ('$M', 1, 'b-3', 'slaugytojas', 'confirmed', 'Pramanytas')" -c "update team_picks set state = 'confirmed' where crew_id = 'b-1'"
sulaukti deze1 "select count(*) from members where username = 'eilinis'" 1; ok "$?$(nario_id deze3)" 0 'į misiją paskirtas narys paskyrą gauna savaime, kitos misijos serveryje jos nėra'
q deze1 -c "update members set must_change = false where username = 'eilinis'"
v deze1 vadovas "select duty_act('$M', 'start')" >/dev/null
v deze1 eilinis "select away_start('$M', null, 'short', 'Dušas', '', 20)" >/dev/null; ok "$(v deze1 vadovas "select away_state('$M') ->> 'short'")" 1 'eilinis narys serveryje pažymi, kad išeina trumpam'
O=$(v deze1 vadovas "select outing_save('$M', null, null, jsonb_build_object('people', '[\"b-1\", \"b-3\"]'::jsonb, 'leader', 'b-1', 'origin', 'Bazė', 'place', 'Ligoninė', 'place_lat', 10.5, 'place_lng', -66.9, 'purpose', 'Susitikimas', 'way', 'car', 'leave_at', now(), 'back_at', now() + interval '2 hours'), true)")
veiksmas() { v deze1 "$1" "select outing_act('$O', '$2', $3)"; }
veiksmas vadovas allow "jsonb_build_object('version', (select (x ->> 'version')::int from jsonb_array_elements(outing_state('$M') -> 'outings') x))" >/dev/null
for c in b-1 b-3; do veiksmas vadovas kit "'{\"crew\":\"$c\"}'" >/dev/null; done; veiksmas eilinis car "'{\"way\":\"car\",\"vehicle\":\"\"}'" >/dev/null; veiksmas vadovas left "'{}'" >/dev/null; veiksmas eilinis ok "'{}'" >/dev/null
v deze1 vadovas "select job_save('$M', null, null, '{\"name\":\"Patikrinti generatorių\",\"daily\":true,\"at\":\"08:00\",\"at_time\":\"08:00\",\"crew\":\"b-3\"}')" >/dev/null
laiskas() { v "$1" vadovas "select event_save('$M', null, null, '{\"kind\":\"mail\",\"dir\":\"in\",\"party\":\"Ministerija\",\"subject\":\"$2\"}')"; }
laiskas deze1 Pirmas >/dev/null; v deze1 vadovas "select event_save('$M', id, 1, '{\"kind\":\"mail\",\"dir\":\"in\",\"party\":\"Ministerija\",\"subject\":\"Pirmas, pataisytas\"}') from (select x ->> 'id' id from jsonb_array_elements(event_state('$M') -> 'events') x limit 1) e" >/dev/null
v deze1 eilinis "select incident_add('$M', '{\"kind\":\"gear\",\"what\":\"Sugedo generatorius\"}')" >/dev/null; v deze1 vadovas "select incident_act('eismo-1', 'closed', 'Sutvarkyta')" >/dev/null; issiusta deze1
ok "$(q debesis -c "select (select state||left_at is not null from outings), (select count(*) from outing_people where kit_at is not null), (select count(*) from outing_events) > 3, (select ended_how from away), (select count(*) from mission_duty), (select count(*) from mission_jobs), (select subject from mission_events), (select count(*) from mission_event_old), (select what from mission_incidents where kind = 'gear')")" 't|2|t|outing|1|1|Pirmas, pataisytas|1|Sugedo generatorius' 'išvyka, trumpas išėjimas, budėjimas, užduotis, laiškas ir incidentas pasiekė debesį'
ok "$(q debesis -c "select state, leg_id from mission_incidents where id = 'eismo-1'")" 'closed|atk-1' 'kelionės eismo įvykis užbaigtas serveryje, nuoroda į atkarpą liko'
vienodi deze1 'po misijos veiklos abi pusės vienodos'
ok "$(v debesis vadovas "select outing_brief('$M') ->> 'out'")" 1 'Lietuva mato, kad grupė išvykusi'
yra "$(v debesis vadovas "select away_start('$M', 'b-1', 'clinic', '', '', 60)")$(laiskas debesis Kitas)" mission_at_base 'kol misija serveryje, debesyje veiklos keisti negalima'
[ "$(syncs "$M1" "items ? 'outings'")" -gt 0 ]; ok $? 0 'išvykos matomos sinchronizavimo istorijoje'
for l in isvykos uzduotys registras aktyvios; do w "https://lemtis.local:14432/$l"; done | grep -qx 200200200200; ok $? 0 'veiklos langai serveryje atsidaro'
veiksmas eilinis report "'{}'" >/dev/null; veiksmas vadovas returned "'{}'" >/dev/null; issiusta deze1; ok "$(q debesis -c 'select state from outings')" done 'grupės grįžimas pasiekė debesį'

echo '== Nutrūksta ryšys'
i debesis docker compose stop web >/dev/null 2>&1; for k in 1 2 3; do skubus deze1; done; sulaukti deze1 "select error is not null from deze.me" t
ok "$(q deze1 -c "select error is not null, (select count(*) from clinic_visits) from deze.me")" 't|27' 'be ryšio dėžė dirba toliau, klaida matoma'
q debesis -c "update crew set name = 'Pakeistas Be Ryšio' where id = 'b-2'"
i debesis docker compose start web >/dev/null 2>&1; issiusta deze1; vienodi deze1 'ryšiui grįžus viskas išsiųsta'
sulaukti deze1 "select name from crew where id = 'b-2'" 'Pakeistas Be Ryšio'; ok $? 0 'ryšiui grįžus dėžė pasiėmė ir tai, kas tuo metu pakeista debesyje'
ok "$(q deze1 -c "select error is null from deze.me")" t 'klaida dingo'

echo '== Pasimeta atsakymas ir susimaišo eilė'
q deze1 -c "update deze.outbox set sent_at = null where seq % 2 = 0"; issiusta deze1; vienodi deze1 'pakartotas siuntinys nieko nesugadina'
q deze1 -c "begin; select set_config('deze.apply', 'on', true); update clinic_visits set age = 44 where seq = 5; update clinic_visits set age = 45 where seq = 6; commit" >/dev/null
N=$(q deze1 -c "select max(nextval('deze.outbox_seq_seq')) from generate_series(1, 2)")
for k in "$N 5" "$((N - 1)) 6"; do q deze1 -c "insert into deze.outbox (seq, tbl, op, row) overriding system value select ${k% *}, 'clinic_visits', 'W', to_jsonb(c) from clinic_visits c where c.seq = ${k#* }"; issiusta deze1; done
vienodi deze1 'vėluojantis mažesnio numerio pakeitimas nepraleidžiamas'
yra "$(q debesis -c "begin; set local role anon; select base_receive('$K', 1, 'kita', '[]', 0, '[]')")" other_version 'skirtingų versijų serveriai duomenimis nesikeičia'

echo '== Pagrindinė dėžė sugenda, darbą perima atsarginė'
F=$(i deze1 ./lemtis.sh kopija "$W/kopijos" 2>&1 | tail -1); S=$(sed -n 's/^KOPIJOS_SLAPTAZODIS=//p' "$W/deze1/deze/.env")
ok "$(LC_ALL=C grep -c 'clinic_visits' "$F")" 0 'kopija užšifruota'
for k in 1 2; do skubus deze1; done; laiskas deze1 Antras >/dev/null; v deze1 eilinis "select away_start('$M', null, 'short', 'Valgykla', '', 30)" >/dev/null; issiusta deze1   # to kopijoje nėra, bet debesis jau turi
i deze1 docker compose kill >/dev/null 2>&1; i debesis docker compose stop web >/dev/null 2>&1
yra "$(echo neteisingas | i deze2 ./lemtis.sh atkurti "$F" 2>&1)" 'atidaryti nepavyko' 'su neteisingu slaptažodžiu kopija neatsidaro'
t=$(date +%s); yra "$(echo "$S" | i deze2 ./lemtis.sh atkurti "$F" 2>&1)" 'Pacientų įrašų: 27' 'atsarginė dėžė perėmė darbą be interneto'; echo "   per $(($(date +%s) - t)) s"
ok "$(curl -sk --noproxy '*' --resolve lemtis.local:14433:127.0.0.1 -o /dev/null -w '%{http_code}' -H "apikey: $A" -H 'Content-Type: application/json' -d "{\"email\":\"reg@emt.invalid\",\"password\":\"$pw\"}" 'https://lemtis.local:14433/auth/v1/token?grant_type=password')" 200 'tas pats slaptažodis tinka atsarginėje'
pirstas() { i "$1" docker compose exec -T web cat /data/caddy/pki/authorities/local/root.crt | cksum; }
i deze1 docker compose start web >/dev/null 2>&1; ok "$(pirstas deze1)" "$(pirstas deze2)" 'sertifikatas tas pats, telefonų iš naujo ruošti nereikia'; i deze1 docker compose stop web >/dev/null 2>&1
for k in 1 2 3; do skubus deze2; done; laiskas deze2 Trečias >/dev/null; v deze2 eilinis "select away_start('$M', null, 'short', 'Bėgimas', '', 30)" >/dev/null
i debesis docker compose start web >/dev/null 2>&1; sulaukti deze2 "select missed_after is null from deze.me" t; issiusta deze2
ok "$(q debesis -c "select count(*), count(distinct no), count(distinct unknown_no) from clinic_visits")" '32|32|32' 'nė vienas pacientas nedingo, numeriai nesikartoja'
ok "$(q debesis -c "select (select string_agg(no::text, ',' order by no) from mission_events where kind = 'mail'), (select place from away where ended_at is null)")" '1,2,3|Bėgimas' 'laiškų numeriai nesikartoja, žmogus pažymėtas vienoje vietoje'
vienodi deze2 'po perėmimo abi pusės vienodos'
i deze1 docker compose up -d >/dev/null 2>&1; sulaukti deze1 "select state from deze.me" pakeista
yra "$(v deze1 reg "select clinic_urgent('$M', gen_random_uuid())")" box_replaced 'įsijungusi senoji dėžė užsirakina'

echo '== Grąžinimas'
q debesis -c "begin; select set_config('deze.apply', 'on', true); update clinic_visits set age = 99 where seq = 1; commit" >/dev/null
yra "$(echo GRAZINTI | i deze2 ./lemtis.sh grazinti 2>&1)" nesutampa 'nesutampant duomenims misija negrąžinama'
sulaukti debesis "select want_error from deze.boxes where mission_id = '$M'" not_same; prasyti debesis vadovas "'grazinti'" >/dev/null
ok "$(q debesis -c "select want, want_error is null from deze.boxes where mission_id = '$M'")" 'grazinti|t' 'grąžinti paprašyta mygtuku svetainėje'
sulaukti debesis "select want_error from deze.boxes where mission_id = '$M'" not_same; ok "$(q deze2 -c 'select state from deze.me')|$(bukle deze2 "s ->> 'want_error'")" 'misijoje|not_same' 'mygtuku grąžinti nesutampančių duomenų irgi negalima, priežastis matoma'
ok "$(v deze2 reg "select clinic_urgent('$M', gen_random_uuid()) is not null")" t 'nepavykus grąžinti dėžėje dirbama toliau'
q debesis -c "begin; select set_config('deze.apply', 'on', true); update clinic_visits set age = null where seq = 1; commit" >/dev/null
i debesis docker compose stop web >/dev/null 2>&1; prasyti deze2 vadovas "'grazinti'" >/dev/null; sleep 8
ok "$(q deze2 -c 'select state, want from deze.me')" 'misijoje|grazinti' 'be ryšio prašymas laukia, dėžėje dirbama toliau'; skubus deze2
i debesis docker compose start web >/dev/null 2>&1; sulaukti deze2 'select back_at is not null from deze.me' t; ok $? 0 'ryšiui grįžus misija grąžinta savaime'
ok "$(q debesis -c "select state, parts, back_by, want is null from deze.boxes where mission_id = '$M'")" 'ruosiama|{}|Pramanytas vadovas|t' 'debesis žino, kas grąžino'
q deze2 -c "update deze.me set back = '{mis,vei,kli}'"; sulaukti deze2 "select back = '{}' and parts = '{}' from deze.me" t; ok $? 0 'pasimetus atsakymui dėžė lieka užrakinta ir pasitikslina pati'
yra "$(i deze2 ./lemtis.sh grazinti 2>&1)" 'grąžintinos misijos nėra' 'pakartojus grąžinimą nieko blogo nenutinka'
yra "$(v deze2 reg "select clinic_urgent('$M', gen_random_uuid())")" not_started 'grąžinus dėžė užrakinta'
ok "$(v debesis reg "select clinic_urgent('$M', gen_random_uuid()) is not null")" t 'debesyje vėl galima dirbti'

echo '== Perdavimas dalimis: tik klinika, kita lieka debesyje'
dalis() { q "$1" -c "select parts from deze.$([ "$1" = debesis ] && echo "boxes where mission_id = '$M' and state in ('ruosiama', 'misijoje')" || echo me)"; }
rysys() { i debesis docker compose "$1" web >/dev/null 2>&1; }   # stop – ryšio nėra, start – grįžo
yra "$(prasyti debesis vadovas "'perimti'" "'{kli,kita}'")$(prasyti debesis vadovas "'perimti'" "'{}'")" bad_request 'nežinoma dalis nepriimama'
prasyti debesis vadovas "'perimti'" "'{kli}'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{kli}'; ok "$?$(dalis debesis)" '0{kli}' 'tam pačiam serveriui iš naujo perduota tik klinika, be naujo diegimo'
yra "$(v debesis reg "select clinic_urgent('$M', gen_random_uuid())")" mission_at_base 'debesyje klinika užrakinta'
ok "$(v debesis vadovas "select save_rotation('$M', null, '2027-02-01', '2027-02-10')")$(laiskas debesis Lietuvoje | grep -c ERROR)" 0 'debesyje rotacijos ir įvykių registras keičiami toliau'
yra "$(v deze2 vadovas "select save_rotation('$M', 1, '2026-12-20', '2027-01-03')")$(laiskas deze2 Bazėje)" part_in_cloud 'serveryje neperduotos dalys tik skaitomos'
skubus deze2; sulaukti deze2 "select (select count(*) from rotations) || '|' || (select count(*) from mission_events where subject = 'Lietuvoje')" '3|1'; ok $? 0 'debesies pakeitimai kitose dalyse serverį pasiekia, kol jis dirba klinikoje'
issiusta deze2; ok "$(q debesis -c "select count(*) from clinic_visits where mission_id = '$M'")" "$(q deze2 -c 'select count(*) from clinic_visits')" 'serverio pacientai pasiekia debesį'
yra "$(prasyti debesis vadovas "'grazinti'" "'{mis}'")" box_state 'neperduotos dalies grąžinti negalima'
prasyti deze2 vadovas "'perimti'" "'{vei}'" >/dev/null; sulaukti debesis "select parts from deze.boxes where mission_id = '$M'" '{vei,kli}'; ok $? 0 'vėliau pridėta antra dalis, paprašius serveryje'
prasyti debesis vadovas "'grazinti'" "'{kli}'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{vei}'; ok "$?$(dalis debesis)" '0{vei}' 'grąžinta tik klinika'
ok "$(v debesis reg "select clinic_urgent('$M', gen_random_uuid()) is not null")$(laiskas debesis Kitas | grep -c mission_at_base)" t1 'klinika vėl keičiama debesyje, veikla vis dar serveryje'
yra "$(v deze2 reg "select clinic_urgent('$M', gen_random_uuid())")" part_in_cloud 'grąžinta klinika serveryje užrakinta'
sulaukti deze2 'select count(*) from clinic_visits' "$(q debesis -c "select count(*) from clinic_visits where mission_id = '$M'")"; ok $? 0 'po grąžinimo serveris klinikos naujienas gauna iš debesies'
ok "$(q debesis -c "select private.on_base('$M')")" t 'kol dalis serveryje, misijos uždaryti negalima'
prasyti debesis vadovas "'grazinti'" >/dev/null; sulaukti deze2 "select state from deze.me" ruosiama; ok "$?$(q debesis -c "select private.on_base('$M')")" 0f 'grąžinus viską misiją galima uždaryti'
sleep 5; vienodi deze2 'po grąžinimo dalimis abi pusės vienodos'

echo '== Pasimeta perdavimo atsakymas'
K=$(sed -n 3p "$W/deze2/deze/raktai/debesis"); anon() { q debesis -c 'set role anon' -c "$1"; }
i deze2 docker compose stop siuntejas >/dev/null 2>&1
anon "select base_start('$K', (a ->> 'p_gen')::int, a ->> 'p_version', '{mis}', a -> 'p_have') from (select '$(q deze2 -c "select deze.start_ask('{mis}')")'::jsonb a) x" >/dev/null
ok "$(dalis debesis)$(dalis deze2)" '{mis}{}' 'debesis dalį perdavė, serveris to dar nežino'
i deze2 docker compose start siuntejas >/dev/null 2>&1; sulaukti deze2 "select parts from deze.me" '{mis}'; ok $? 0 'susisiekęs serveris sužino, kad dalis jo'
prasyti deze2 vadovas "'grazinti'" >/dev/null; sulaukti debesis "select state from deze.boxes where mission_id = '$M'" ruosiama

echo '== Dingsta internetas, o misija neperduota'
q debesis -c "update rotations set starts_on = private.mission_today('$M') + 2 where mission_id = '$M' and no = 1" -c "update deze.boxes set left_at = null where mission_id = '$M'"
ok "$(bukle debesis "s ->> 'soon', s ->> 'leave_on'")" "true|$(q debesis -c "select private.mission_today('$M') + 2")" 'artėjant išvykimui debesis primena, kad misija neperduota'
ok "$(v debesis vadovas "select x ->> 'soon' from jsonb_array_elements(base_boxes('lt-emt') -> 'boxes') x where x ->> 'mission' = '$M' and x ->> 'state' = 'ruosiama'")" true 'priminimas matomas ir serverių sąraše'
q deze2 -c "update deze.me set left_at = null"; sulaukti deze2 "select starts_on - private.mission_today('$M') from rotations where no = 1" 2; ok "$(bukle deze2 "s ->> 'soon'")" true 'primena ir pats serveris'
q debesis -c "update missions set stage = 'po' where id = '$M'"; ok "$(bukle debesis "s ->> 'soon'")" false 'pasibaigus misijai nebeprimenama'
be_rysio() { q deze2 -c "update deze.me set seen_at = now() - interval '6 minutes'"; v deze2 "${2:-vadovas}" "select base_alone('$M', $1)"; }
yra "$(v deze2 vadovas "select base_alone('$M', '{kli}')")" still_online 'kol yra ryšys, be debesies pradėti negalima'
sulaukti deze2 "select stage from missions" po; rysys stop; sleep 3
yra "$(be_rysio "'{kli}'" reg)" denied 'be teisių pradėti be ryšio negalima'
be_rysio "'{mis,vei,kli}'" >/dev/null; ok "$(q deze2 -c "select state, parts, (select count(*) from deze.claims) from deze.me")" 'misijoje|{}|3' 'be ryšio serveris pradeda keisti pasirinktas dalis'
ok "$(bukle deze2 "jsonb_array_length(s -> 'alone')")" 3 'juostai žinoma, kad pradėta be ryšio'
skubus deze2; laiskas deze2 'Be ryšio' >/dev/null; v deze2 vadovas "select save_rotation('$M', null, '2027-03-01', '2027-03-10')" >/dev/null
rysys start; sulaukti deze2 "select parts from deze.me" '{mis,vei,kli}'; ok $? 0 'debesyje niekas nieko nekeitė: ryšiui grįžus dalys perduotos savaime'
issiusta deze2; ok "$(q debesis -c "select (select count(*) from rotations where mission_id = '$M' and no = 4), (select count(*) from mission_events where subject = 'Be ryšio')")" '1|1' 'be ryšio atliktas darbas pasiekė debesį'
sleep 3; vienodi deze2 'po darbo be ryšio abi pusės vienodos'; ok "$(q debesis -c 'select count(*) from deze.set_aside')" 0 'nieko atidėti nereikėjo'

echo '== Be ryšio ta pati dalis pakeista abiejose pusėse'
darbas() { v "$1" vadovas "select job_save('$M', $2, $3, '{\"name\":\"$4\",\"daily\":true,\"at\":\"08:00\",\"at_time\":\"08:00\",\"crew\":\"b-3\"}')"; }
grizti() { prasyti debesis vadovas "'grazinti'" >/dev/null; sulaukti debesis "select state from deze.boxes where mission_id = '$M' and state <> 'grizo'" ruosiama; sleep 5; }
skirtumas() { # serverio ir debesies darbas nesant ryšio; $1 – kelintas kartas
  grizti; i deze2 docker compose stop siuntejas >/dev/null 2>&1; be_rysio "'{vei,kli}'" >/dev/null
  J=$(q deze2 -c "select id from mission_jobs order by id limit 1"); local n; n=$(q deze2 -c "select version from mission_jobs where id = '$J'")
  darbas deze2 "'$J'" "$n" "Serverio $1" >/dev/null; darbas debesis "'$J'" "$n" "Debesies $1" >/dev/null; darbas debesis null null "Tik debesies $1" >/dev/null; darbas deze2 null null "Tik serverio $1" >/dev/null
  laiskas deze2 "Bazės laiškas $1" >/dev/null; laiskas debesis "Lietuvos laiškas $1" >/dev/null
  skubus deze2; skubus debesis; skubus debesis; PAC=$(($(q deze2 -c 'select count(*) from clinic_visits') + 2))
  v deze2 eilinis "select away_start('$M', null, 'short', 'Dušas', '', 20)" >/dev/null; v debesis vadovas "select away_start('$M', 'b-3', 'short', 'Valgykla', '', 20)" >/dev/null
  i deze2 docker compose start siuntejas >/dev/null 2>&1; }
skirtumas 1; sulaukti debesis "select clash from deze.boxes where mission_id = '$M' and state = 'misijoje'" '{vei,kli}'; ok $? 0 'debesis pastebėjo, kad abi pusės keitė tas pačias dalis'
yra "$(laiskas debesis Trukdau)" mission_at_base 'kol nenuspręsta, debesyje šios dalys užrakintos'
ok "$(laiskas deze2 'Dirbama toliau' | grep -c ERROR)" 0 'serveryje dirbama toliau'
sulaukti deze2 "select jsonb_array_length(clash) from deze.me" 2
abu() { v "$1" vadovas "select concat_ws('|', x ->> 'both', (select string_agg(y ->> 'title', ',') from jsonb_array_elements(x -> 'rows') y where y ->> 'mine' = 'W' and y ->> 'theirs' = 'W')) from base_state('$M') s, jsonb_array_elements(s -> 'clash') x where x ->> 'part' = 'vei'"; }
ok "$(abu debesis | grep -c 'Serverio 1')$(abu deze2 | grep -c 'Serverio 1')" 11 'abiejose pusėse matyti, kuris įrašas pakeistas dviejose vietose'
yra "$(prasyti debesis reg "'serveris'")" denied 'be teisių nuspręsti negalima'
prasyti debesis vadovas "'serveris'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{vei,kli}'; ok $? 0 'pasirinkus serverio variantą dalys perduotos'
issiusta deze2; sleep 3; vienodi deze2 'sujungus abi pusės vienodos'
ok "$(q debesis -c "select (select name from mission_jobs where id = '$J'), (select count(*) from mission_jobs where name like 'Tik % 1'), (select count(*) from mission_events where subject like '%laiškas 1'), (select count(*) from away where ended_at is null and crew_id = 'b-3')")" 'Serverio 1|2|2|1' 'liko serverio variantas, nauji abiejų pusių įrašai išsaugoti'
ok "$(q debesis -c "select count(*), count(distinct no), count(distinct unknown_no) from clinic_visits where mission_id = '$M'")" "$PAC|$PAC|$PAC" 'nė vienas pacientas nedingo, numeriai nesikartoja'
ok "$(q debesis -c "select side, row ->> 'name' from deze.set_aside where tbl = 'mission_jobs'")" 'debesis|Debesies 1' 'debesies variantas padėtas atskirai'
skirtumas 2; sulaukti deze2 "select jsonb_array_length(clash) from deze.me" 2
prasyti deze2 vadovas "'debesis'" "'{vei}'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{vei}'; ok "$?$(q debesis -c "select clash from deze.boxes where mission_id = '$M' and state = 'misijoje'")" '0{kli}' 'sprendimas dėl vienos dalies priimtas serveryje, kita laukia'
prasyti deze2 vadovas "'serveris'" "'{kli}'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{vei,kli}'; issiusta deze2; sleep 3; vienodi deze2 'pasirinkus debesies variantą abi pusės vienodos'
ok "$(q debesis -c "select (select name from mission_jobs where id = '$J'), (select string_agg(side || ' ' || (row ->> 'name'), ', ') from deze.set_aside where tbl = 'mission_jobs' and row ->> 'name' like '% 2')")" 'Debesies 2|serveris Serverio 2' 'liko debesies variantas, serverio padėtas atskirai'

echo '== Be ryšio perduotos dalies atsakymas pasimeta; serveris mano turintis grąžintą dalį'
grizti; rysys stop; be_rysio "'{kli}'" >/dev/null; skubus deze2; i deze2 docker compose stop siuntejas >/dev/null 2>&1; rysys start; sleep 2
anon "select base_claim('$K', (a ->> 'p_gen')::int, a ->> 'p_version', 'kli', (a ->> 'p_at')::timestamptz, a ->> 'p_by', a -> 'p_base', a -> 'p_mine', null) from (select '$(q deze2 -c "select deze.claim_ask('kli')")'::jsonb a) x" >/dev/null
ok "$(dalis debesis)$(dalis deze2)" '{kli}{}' 'debesis dalį perdavė, serveris to dar nežino'
skubus deze2; i deze2 docker compose start siuntejas >/dev/null 2>&1; sulaukti deze2 "select parts from deze.me" '{kli}'; issiusta deze2; sleep 3; vienodi deze2 'pakartotas prašymas nieko nesugadina'
grizti; i deze2 docker compose stop siuntejas >/dev/null 2>&1; q deze2 -c "update deze.me set parts = '{kli}'"; skubus deze2; skubus debesis   # taip atrodo iš senos kopijos atkurtas serveris
i deze2 docker compose start siuntejas >/dev/null 2>&1; sulaukti debesis "select clash from deze.boxes where mission_id = '$M' and state = 'misijoje'" '{kli}'; ok $? 0 'iš senos kopijos atkurtas serveris grąžintos dalies neperrašo, klausiama žmogaus'
prasyti debesis vadovas "'serveris'" >/dev/null; sulaukti deze2 "select parts from deze.me" '{kli}'; issiusta deze2; sleep 3; vienodi deze2 'nusprendus abi pusės vienodos'
yra "$(anon "select base_receive('$K', (select gen from (select $(q deze2 -c 'select gen from deze.me') gen) g), '$(q deze2 -c 'select deze.version()')', jsonb_build_array(jsonb_build_object('seq', 99999999, 'table', 'rotations', 'op', 'W', 'row', '{\"mission_id\":\"$M\"}'::jsonb)), 0, '[]')")" part_not_at_base 'debesis nepriima pakeitimų dalyje, kuri serveriui neperduota'
grizti; v debesis vadovas "select base_lost('$M')" >/dev/null; ok "$(q debesis -c "select state from deze.boxes where mission_id = '$M' order by id desc limit 1")" grizo 'viską grąžinęs serveris atsiejamas, o ne pažymimas prarastu'

echo '== Be leidimo pacientų kortelės nesiunčiamos'
M=$M2; P=false; K=$K2
sulaukti debesis "select counts -> 0 ->> 'all' from deze.boxes where mission_id = '$M'" 9
ok "$(q debesis -c "select count(*) from clinic_visits where mission_id = '$M'")|$(v debesis vadovas "select base_state('$M') -> 'counts' -> 0 ->> 'all'")" '0|9' 'debesyje tik skaičius, kortelių nėra'
yra "$(q debesis -c "begin; set local role anon; select base_receive('$K', 1, '$(q debesis -c 'select deze.version()')', jsonb_build_array(jsonb_build_object('seq', 1, 'table', 'clinic_visits', 'op', 'W', 'row', '{\"mission_id\":\"$M\"}'::jsonb)), 0, '[]')")" no_patients 'debesis kortelės nepriimtų, net jei dėžė ją siųstų'
yra "$(q debesis -c "begin; set local role anon; select base_receive('$K', 1, '$(q debesis -c 'select deze.version()')', jsonb_build_array(jsonb_build_object('seq', 2, 'table', 'missions', 'op', 'W', 'row', '{\"id\":\"kita\"}'::jsonb)), 0, '[]')")" wrong_mission 'dėžė negali keisti kitos misijos'
sulaukti deze3 "select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl where sent_at is null and not patient" 0; vienodi deze3 'visa kita vienoda'
v debesis vadovas "select base_lost('$M')" >/dev/null; yra "$(i deze3 ./lemtis.sh siusti 2>&1)" box_prarasta 'prarastos dėžės kodas nebegalioja'
ok "$(v debesis vadovas "select save_rotation('$M', 1, '2026-12-20', '2027-01-04') is not null")" t 'pažymėjus prarasta, debesyje vėl galima dirbti'

echo; echo "Gerai: $gerai, blogai: $blogai"; [ "$blogai" = 0 ]
