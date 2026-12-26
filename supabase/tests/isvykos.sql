-- Išvykų į užduotis bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/isvykos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
begin;
create schema bandymas;
grant usage, create on schema bandymas to public;
create function bandymas.zmogus(vardas text, lygiai jsonb default '{}', admin boolean default false, komanda text default 'lt-emt') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into public.invites (username, name, team_id, sys, must_change) values (vardas, vardas, komanda, admin, false);
  insert into auth.users (id, email) values (u, vardas || '@emt.invalid');
  insert into public.rights select komanda, u, key, value::int from jsonb_each_text(lygiai);
  return u;
end $$;
create function bandymas.id(vardas text) returns uuid language sql security definer as $$ select user_id from public.members where username = vardas $$;
create function bandymas.kaip(vardas text, kodas boolean default true) returns void language plpgsql as $$
begin
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end)::text, true);
  set local role authenticated;
end $$;
create function bandymas.lygu(gauta anyelement, laukta anyelement, kas text) returns void language plpgsql as $$
begin
  if gauta is distinct from laukta then raise exception 'NEPAVYKO: % (gauta %, laukta %)', kas, gauta, laukta; end if;
  raise notice 'gerai: %', kas;
end $$;
create function bandymas.draudziama(sakinys text, kodas text, kas text) returns void language plpgsql as $$
begin
  begin
    execute sakinys;
  exception when others then
    if sqlerrm not like '%' || kodas || '%' then raise exception 'NEPAVYKO: % (klaida %, laukta %)', kas, sqlerrm, kodas; end if;
    raise notice 'gerai: %', kas;
    return;
  end;
  raise exception 'NEPAVYKO: % (leista)', kas;
end $$;
create table bandymas.k (k text primary key, v text); grant all on bandymas.k to public;
create function bandymas.g(text) returns text language sql stable as $$ select v from bandymas.k where k = $1 $$;

insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.adm', '{"mis":3}'), bandymas.zmogus('b.vad', '{"mis":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kitas', '{"mis":3}', false, 'kita'),
  bandymas.zmogus('b.saug', '{}'), bandymas.zmogus('b.gyd', '{}'), bandymas.zmogus('b.log', '{}'), bandymas.zmogus('b.sal', '{}');
do $$ declare x record; i text; begin
  for x in select * from (values ('saug', 'Saugumo karininkas', 'saugumas', 'b.saug'), ('gyd', 'Gydytojas', 'gydytojas', 'b.gyd'), ('log', 'Logistas', 'logistas', 'b.log'), ('sal', 'Šalia', 'logistas', 'b.sal'), ('be', 'Be paskyros', 'gydytojas', null)) v(k, n, r, u) loop
    insert into public.crew (team_id, name, role, user_id) values ('lt-emt', x.n, x.r, bandymas.id(x.u)) returning id into i;
    insert into bandymas.k values (x.k, i);
  end loop; end $$;
select bandymas.kaip('b.adm');
insert into bandymas.k select k, public.create_mission('lt-emt', 'misija', 'B misija ' || k, 'Šalis', '', current_date, '') from unnest(array['m', 'kita']) k;
reset role;
insert into public.team_picks (mission_id, no, crew_id, post, state, by_name) select bandymas.g('m'), 1, bandymas.g(k), r, 'confirmed', 'b' from (values ('saug', 'saugumas'), ('gyd', 'gydytojas'), ('log', 'logistas'), ('be', 'gydytojas')) v(k, r);
create function bandymas.st(m text default 'm') returns jsonb language sql as $$ select public.outing_state(bandymas.g(m)) $$;
create function bandymas.duom(zmones text[], extra jsonb default '{}') returns jsonb language sql security definer as $$
  select jsonb_build_object('origin', 'Bazė', 'place', 'Ligoninė', 'purpose', 'Pacientų perdavimas', 'way', 'car', 'vehicle', 'ABC 123', 'contact', 'Kanalas 2', 'leader', bandymas.g(zmones[1]), 'people', (select jsonb_agg(bandymas.g(z)) from unnest(zmones) z),
    'leave_at', now() + interval '1 hour', 'back_at', now() + interval '3 hours') || extra $$;
create function bandymas.is(k text, zmones text[], extra jsonb default '{}', prasyti boolean default true) returns void language plpgsql as $$
declare i text; begin i := public.outing_save(bandymas.g('m'), null, null, bandymas.duom(zmones, extra), prasyti); insert into bandymas.k values (k, i) on conflict on constraint k_pkey do update set v = i; end $$;
create function bandymas.v(k text) returns integer language sql security definer as $$ select version from public.outings where id = bandymas.g(k) $$;
create function bandymas.o(k text) returns public.outings language sql security definer as $$ select * from public.outings where id = bandymas.g(k) $$;
create function bandymas.d(k text, ka text, p jsonb default '{}') returns void language sql as $$ select public.outing_act(bandymas.g(k), ka, p) $$;
create function bandymas.auto(k text, p jsonb default '{}') returns void language sql as $$ select public.outing_act(bandymas.g(k), 'car', jsonb_build_object('way', (bandymas.o(k)).way, 'vehicle', (bandymas.o(k)).vehicle) || p) $$;
create function bandymas.leisti(k text) returns void language sql as $$ select public.outing_act(bandymas.g(k), 'allow', jsonb_build_object('version', bandymas.v(k))) $$;
create function bandymas.nr(vardas text) returns bigint language sql security definer as $$ select id from public.mission_duty where user_id = bandymas.id(vardas) and to_at is null $$;
create function bandymas.budi(ka text, kas text default null, nr text default null) returns void language sql as $$ select public.duty_act(bandymas.g('m'), ka, bandymas.id(kas), bandymas.nr(nr)) $$;
create function bandymas.senti(k text, stulpelis text, minutes integer) returns void language plpgsql security definer as $$ begin execute format('update public.outings set %1$I = %1$I - make_interval(mins => $1) where id = $2', stulpelis) using minutes, bandymas.g(k); end $$;
create function bandymas.al(k text) returns integer language sql security definer as $$ select private.outing_alert(bandymas.o(k), private.outing_rule(bandymas.g('m')), now()) $$;

-- Kas mato
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.st()', 'mission_not_found', 'kitos komandos žmogus išvykų nemato');
select bandymas.kaip('b.sal'); select bandymas.draudziama('select bandymas.st()', 'mission_not_found', 'į misiją nevykstantis narys išvykų nemato');
select bandymas.kaip('b.mato'); select bandymas.lygu(bandymas.st() ? 'outings' or bandymas.st() ? 'people', false, 'stebėtojas gauna tik skaičius');
select bandymas.lygu((bandymas.st() ->> 'all')::int, 4, 'stebėtojas mato, kiek žmonių misijoje');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''log''])', 'denied', 'stebėtojas neregistruoja');
select bandymas.draudziama('select count(*) from public.outings', 'permission denied', 'lentelė tiesiogiai neprieinama');
select bandymas.kaip('b.gyd'); select bandymas.lygu(jsonb_array_length(bandymas.st() -> 'people'), 4, 'narys be teisės į Misijas mato savo misijos žmones');

-- Budėjimas
select bandymas.draudziama('select bandymas.budi(''start'')', 'denied', 'narys pats budėti nepradeda');
select bandymas.kaip('b.keicia');
select bandymas.draudziama('select bandymas.budi(''ask'', ''b.gyd'')', 'conflict', 'budėti skiriami tik valdymo grupės nariai');
select bandymas.budi('ask', 'b.saug');
select bandymas.kaip('b.saug'); select bandymas.lygu((bandymas.st() #>> '{me,duty}')::boolean, false, 'nepriimtas budėjimas dar negalioja');
select bandymas.budi('accept', null, 'b.saug'); select bandymas.lygu((bandymas.st() #>> '{me,duty}')::boolean, true, 'priėmęs budi');

-- Registravimas
select bandymas.kaip('b.gyd');
select bandymas.draudziama('select bandymas.is(''x'', array[''log'',''be''])', 'outing_self', 'narys registruoja tik savo grupę');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''sal''])', 'not_going', 'ne misijos žmogaus įrašyti negalima');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''log''], ''{"way":"local","vehicle":""}'')', 'need_plate', 'vietos suteiktam automobiliui būtinas numeris');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''log''], ''{"place_lat":10}'')', 'bad_coords', 'pusė koordinačių netinka');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''log''], jsonb_build_object(''back_at'', now()))', 'outing_times', 'grįžti galima tik po išvykimo');
select bandymas.draudziama('select bandymas.is(''x'', array[''gyd'',''log''], ''{"leave_at":null,"back_at":null}'')', 'outing_times', 'be laiko leidimo prašyti negalima');
select bandymas.is('pl', array['gyd', 'log'], '{"leave_at":null,"back_at":null,"place":"Mokykla"}', false); select bandymas.lygu((bandymas.o('pl')).state, 'plan', 'atidėta išvyka lieka planu');
select bandymas.is('a', array['gyd', 'log']); select bandymas.lygu((bandymas.o('a')).state, 'asked', 'išvyka laukia leidimo');
select bandymas.lygu(cardinality((bandymas.o('a')).kit), 5, 'daiktų sąrašas prisegtas');
select bandymas.draudziama('select bandymas.leisti(''a'')', 'denied', 'pati grupė sau neleidžia');

-- Leidimas
select bandymas.kaip('b.saug'); select bandymas.draudziama('select bandymas.leisti(''a'')', 'need_lead', 'naujai vietai reikia vadovo');
select bandymas.kaip('b.adm'); select bandymas.leisti('a'); select bandymas.lygu((bandymas.o('a')).state, 'allowed', 'kol vadovo nėra, leidžia administratorius');
select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'));
select bandymas.draudziama('select bandymas.d(''a'', ''returned'')', 'denied', 'įrašius vadovą administratorius už jį nebesprendžia');

-- Daiktai ir išvykimas
select bandymas.kaip('b.gyd');
select bandymas.draudziama('select bandymas.d(''a'', ''left'')', 'kit_open', 'neatsakius dėl daiktų išvykti negalima');
select bandymas.d('a', 'kit');
select bandymas.draudziama('select bandymas.d(''a'', ''kit'', jsonb_build_object(''missing'', array[''Vanduo'']))', 'need_reason', 'trūkstant daikto būtina priežastis');
select bandymas.d('a', 'kit', jsonb_build_object('crew', bandymas.g('log'), 'missing', array['Vanduo'], 'note', 'Gausime vietoje'));
select bandymas.kaip('b.log'); select bandymas.draudziama('select bandymas.d(''a'', ''kit'', jsonb_build_object(''crew'', bandymas.g(''gyd'')))', 'denied', 'už kitą atsako tik grupės vadovas ar budintis');
select bandymas.draudziama('select bandymas.d(''a'', ''left'')', 'car_open', 'nepatikrinus automobilio išvykti negalima');
select bandymas.draudziama('select bandymas.auto(''a'', ''{"bad":["lights"]}'')', 'need_reason', 'radus trūkumą būtina priežastis');
select bandymas.draudziama('select bandymas.auto(''a'', ''{"bad":["brakes"],"note":"x"}'')', 'conflict', 'komandos automobiliui nuomos punktų nėra');
select bandymas.draudziama('select bandymas.auto(''a'', ''{"vehicle":"KITAS"}'')', 'conflict', 'patikra tik tam pačiam automobiliui');
select bandymas.auto('a', '{"bad":["lights"],"note":"Nedega viena lempa"}'); select bandymas.lygu(jsonb_path_query_first(bandymas.st(), '$.outings[*] ? (@.vehicle == "ABC 123" && @.state == "allowed").car.bad'), '["lights"]', 'trūkumas matomas');
select bandymas.draudziama('select bandymas.d(''a'', ''left'')', 'car_fault', 'su trūkumais grupė pati neišvyksta');
savepoint trukumai; select bandymas.kaip('b.saug'); select bandymas.d('a', 'left'); select bandymas.lygu((bandymas.o('a')).state, 'out', 'su trūkumais išvykimą pažymi budintis'); rollback to savepoint trukumai;
select bandymas.auto('a'); savepoint sena; reset role; alter table public.outing_events disable trigger user; update public.outing_events set at = at - interval '25 hours' where what = 'car'; alter table public.outing_events enable trigger user;
select bandymas.kaip('b.log'); select bandymas.draudziama('select bandymas.d(''a'', ''left'')', 'car_open', 'vakarykštė patikra nebegalioja'); rollback to savepoint sena;
select bandymas.d('a', 'left'); select bandymas.lygu((bandymas.o('a')).state, 'out', 'grupė išvyko');
select bandymas.auto('a', '{"bad":["fuel"],"note":"Reikia pilti"}'); select bandymas.lygu(jsonb_path_query_first(bandymas.st(), '$.outings[*] ? (@.state == "out").car.bad'), '["fuel"]', 'automobilį galima patikrinti ir prieš grįžtant');
-- Eismo įvykis iš išvykos: pateikia dalyvis, mato ir papildo visi kartu važiavę
create function pg_temp.ivykis(p jsonb default '{}') returns text language sql as $$ select public.incident_add(bandymas.g('m'), jsonb_build_object('kind', 'traffic', 'what', 'Bandomasis įvykis', 'hurt', '0', 'damage', 'Durelės', 'outing', bandymas.g('a'), 'crash', '{"vehicle":"ABC 123","type":"object"}'::jsonb) || p) $$;
create function pg_temp.ivykiai() returns jsonb language sql as $$ select public.event_state(bandymas.g('m')) -> 'incidents' $$;
savepoint ivykis;
select bandymas.draudziama('select pg_temp.ivykis(''{"kind":"fire"}'')', 'bad_request', 'prie išvykos siejamas tik eismo įvykis');
select bandymas.draudziama('select pg_temp.ivykis(''{"outing":"nera"}'')', 'denied', 'nežinoma išvyka');
insert into bandymas.k select 'iv', pg_temp.ivykis();
select bandymas.kaip('b.gyd'); select bandymas.lygu(pg_temp.ivykiai() #>> '{0,crash,vehicle}' || (pg_temp.ivykiai() #>> '{0,damage}') || (pg_temp.ivykiai() #>> '{0,mine}'), 'ABC 123Durelėstrue', 'kitas tos išvykos narys eismo įvykį mato');
select public.incident_act(bandymas.g('iv'), 'note', 'Papildė bendrakeleivis'); select public.incident_form(bandymas.g('iv'), 2, '{"hurt":"0","damage":"Durelės ir veidrodis"}');
select bandymas.lygu(pg_temp.ivykiai() #>> '{0,crash,vehicle}' || (pg_temp.ivykiai() #>> '{0,damage}'), 'ABC 123Durelės ir veidrodis', 'ir papildo');
select bandymas.draudziama('select public.incident_act(bandymas.g(''iv''), ''closed'', ''x'')', 'denied', 'bet neuždaro');
select bandymas.lygu(jsonb_path_query_first(bandymas.st(), '$.outings[*] ? (@.state == "out").crashes'), '1', 'kortelėje matyti, kad įvykis įrašytas');
reset role; update public.crew set user_id = null where id = bandymas.g('sal'); update public.crew set user_id = bandymas.id('b.sal') where id = bandymas.g('be');
select bandymas.kaip('b.sal'); select bandymas.lygu(jsonb_array_length(pg_temp.ivykiai()), 0, 'nevažiavęs narys įvykio nemato'); select bandymas.draudziama('select pg_temp.ivykis()', 'denied', 'ir svetimai išvykai jo nepateikia');
select bandymas.draudziama('select public.incident_act(bandymas.g(''iv''), ''note'', ''x'')', 'denied', 'ir nepapildo');
rollback to savepoint ivykis; select bandymas.kaip('b.log');
-- Vietos vertinimas
create function pg_temp.vieta(v text, extra jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object('place', 'Ligoninė', 'note', 'Bendra', 'answers', (select jsonb_object_agg(k, jsonb_build_object('v', v, 'note', ' n ')) from unnest(array['safe', 'access', 'space', 'crowd', 'comms', 'evac', 'ipc', 'weather', 'local']) k) || extra) $$;
select bandymas.draudziama('select bandymas.d(''a'', ''site'')', 'conflict', 'vertinimas be vietos neįrašomas');
select bandymas.draudziama('select bandymas.d(''a'', ''site'', ''{"place":"Ligoninė"}'')', 'site_open', 'reikia visų atsakymų');
select bandymas.draudziama('select bandymas.d(''a'', ''site'', pg_temp.vieta(''yes'', ''{"ipc":{"v":""}}''))', 'site_open', 'nė vieno klausimo nepraleidžia');
select bandymas.draudziama('select bandymas.d(''a'', ''site'', pg_temp.vieta(''yes'', jsonb_build_object(''ipc'', jsonb_build_object(''v'', ''no'', ''note'', repeat(''x'', 301)))))', 'too_long', 'per ilgas paaiškinimas');
select bandymas.d('a', 'site', pg_temp.vieta('no')); select bandymas.d('a', 'site', pg_temp.vieta('yes'));
select bandymas.lygu(jsonb_path_query_first(bandymas.st(), '$.outings[*] ? (@.state == "out").site.answers.crowd'), '{"v":"yes","note":"n"}', 'rodomas naujausias vertinimas');
select bandymas.kaip('b.gyd'); select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.outing_events(bandymas.g('a'))) x where x ->> 'what' = 'site'), 2, 'ankstesnis lieka istorijoje');
select bandymas.kaip('b.log');
select bandymas.lygu(bandymas.al('a'), 0, 'ką tik išvykus viskas gerai');

-- Tas pats žmogus dviejose išvykose
select bandymas.is('b', array['log', 'be'], '{"way":"local"}');
select bandymas.kaip('b.saug'); select bandymas.leisti('b'); select bandymas.lygu((bandymas.o('b')).permit_name, 'b.saug', 'į žinomą vietą leidžia budintis');
select bandymas.d('b', 'kit', jsonb_build_object('crew', bandymas.g(k))) from unnest(array['log', 'be']) k;
select bandymas.auto('b', '{"bad":["brakes"],"note":"Pakeis vietoje"}'); select bandymas.auto('b');
select bandymas.draudziama('select bandymas.d(''b'', ''left'')', 'already_out', 'jau išvykęs žmogus antrą kartą neišvyksta');

-- Pasižymėjimas ir vėlavimas
select bandymas.senti('a', 'last_ok', 31); select bandymas.lygu(bandymas.al('a'), 1, 'po 30 min. laikas pasižymėti');
select bandymas.senti('a', 'last_ok', 15); select bandymas.lygu(bandymas.al('a'), 2, 'dar po 15 min. susisiekia budintis');
select bandymas.kaip('b.mato'); select bandymas.lygu((public.outing_brief(bandymas.g('m')) ->> 'late')::int, 1, 'misijos puslapis mato vėlavimą');
select bandymas.kaip('b.saug'); select bandymas.d('a', 'call', '{"answered":false,"note":"Racija tyli"}'); select bandymas.lygu(bandymas.al('a'), 2, 'neatsiliepus vėlavimas lieka');
select bandymas.d('a', 'call', '{"answered":true}'); select bandymas.lygu(bandymas.al('a'), 0, 'atsiliepus laikas skaičiuojamas iš naujo');
reset role; update public.outings set back_at = now() - interval '29 min', leave_at = now() - interval '3 hours' where id = bandymas.g('a'); select bandymas.lygu(bandymas.al('a'), 2, 'negrįžus laiku susisiekia budintis');
select bandymas.senti('a', 'back_at', 1); select bandymas.lygu(bandymas.al('a'), 3, 'po 30 min. sprendžia vadovas');
select bandymas.senti('a', 'back_at', 30); select bandymas.lygu(bandymas.al('a'), 4, 'po 60 min. siūloma ieškoti');
select bandymas.kaip('b.log'); select bandymas.d('a', 'later', jsonb_build_object('back_at', now() + interval '1 hour')); select bandymas.lygu(bandymas.al('a'), 0, 'pranešus apie naują laiką vėlavimo nebėra');
select bandymas.draudziama('select bandymas.d(''a'', ''later'', jsonb_build_object(''back_at'', now() - interval ''1 min''))', 'outing_times', 'naujas laikas negali būti praeityje');

-- Pagalba, atšaukimas, grįžimas
select bandymas.d('a', 'help', '{"note":"Sugedo automobilis"}'); select bandymas.lygu(bandymas.al('a'), 5, 'pagalbos prašymas svarbiausias');
select bandymas.draudziama('select bandymas.d(''a'', ''helped'', ''{"note":"x"}'')', 'denied', 'pati grupė prašymo neuždaro');
select bandymas.kaip('b.saug'); select bandymas.draudziama('select bandymas.d(''a'', ''returned'')', 'help_open', 'kol prašoma pagalbos, grįžimas netvirtinamas');
select bandymas.d('a', 'helped', '{"note":"Išsiųsta kita mašina"}');
select bandymas.draudziama('select bandymas.d(''a'', ''cancel'')', 'need_reason', 'atšaukiant būtina priežastis');
select bandymas.d('a', 'cancel', '{"note":"Blogėja oras"}'); select bandymas.lygu((bandymas.o('a')).state, 'out', 'atšaukus išvykę žmonės vis dar laikomi išvykusiais');
select bandymas.senti('a', 'recall_at', 15); select bandymas.lygu(bandymas.al('a'), 2, 'nepatvirtinus atšaukimo susisiekia budintis');
select bandymas.kaip('b.gyd'); select bandymas.d('a', 'recalled'); select bandymas.lygu(bandymas.al('a'), 0, 'grupė patvirtino, kad grįžta');
select bandymas.d('a', 'report'); select bandymas.draudziama('select bandymas.d(''a'', ''returned'')', 'denied', 'grįžimą tvirtina ne pati grupė');
select bandymas.kaip('b.saug'); select bandymas.d('a', 'returned'); select bandymas.lygu((bandymas.o('a')).state, 'done', 'budintis patvirtino grįžimą');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.outing_events(bandymas.g('a')))), 19, 'istorijoje yra visi žingsniai');
select bandymas.d('b', 'left'); select bandymas.lygu((bandymas.o('b')).state, 'out', 'grįžęs žmogus vėl gali išvykti');

-- Budintis pats išvykoje; vienas žmogus
select bandymas.is('c', array['saug', 'gyd']); select bandymas.draudziama('select bandymas.leisti(''c'')', 'own_outing', 'budintis sau neleidžia');
select bandymas.is('v', array['gyd']); select bandymas.draudziama('select bandymas.leisti(''v'')', 'need_lead', 'vienam žmogui reikia vadovo');
select bandymas.draudziama('select bandymas.d(''v'', ''refuse'', jsonb_build_object(''version'', bandymas.v(''v'')))', 'need_reason', 'neleidžiant būtina priežastis');
select bandymas.kaip('b.vad'); select bandymas.leisti('c'); select bandymas.d('c', 'kit', jsonb_build_object('crew', bandymas.g(k))) from unnest(array['saug', 'gyd']) k; select bandymas.auto('c'); select bandymas.d('c', 'left');
select bandymas.kaip('b.saug'); select bandymas.draudziama('select bandymas.d(''c'', ''returned'')', 'own_return', 'budintis savo grįžimo netvirtina');
select bandymas.draudziama('select bandymas.budi(''end'', null, ''b.saug'')', 'last_duty', 'kol yra išvykusių, paskutinis budintis budėjimo nebaigia');
select bandymas.kaip('b.vad'); select bandymas.d('c', 'returned');

-- Pakeitus reikia naujo leidimo
select bandymas.leisti('v'); select bandymas.kaip('b.gyd');
select bandymas.draudziama('select public.outing_save(bandymas.g(''m''), bandymas.g(''v''), 1, bandymas.duom(array[''gyd'']), true)', 'conflict', 'keisti galima tik naujausią įrašą');
select public.outing_save(bandymas.g('m'), bandymas.g('v'), bandymas.v('v'), bandymas.duom(array['gyd', 'be']), true);
select bandymas.lygu((bandymas.o('v')).state || coalesce((bandymas.o('v')).permit_name, '-'), 'asked-', 'pakeistai išvykai reikia naujo leidimo');
select bandymas.d('v', 'cancel', '{"note":"Trūksta žmonių"}'); select bandymas.lygu((bandymas.o('v')).state, 'cancelled', 'neišvykusią atšaukia pati grupė');
select bandymas.kaip('b.sal'); select bandymas.draudziama('select public.outing_events(bandymas.g(''b''))', 'mission_not_found', 'svetimas išvykos istorijos nemato');
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select public.outing_events(bandymas.g(''b''))', 'denied', 'narys mato tik savo išvykos istoriją');
select bandymas.lygu(jsonb_path_exists(bandymas.st(), '$.outings[*] ? (@.state == "out")'), false, 'narys nemato, kur išvykusi kita grupė');

-- Perdavimas
select bandymas.kaip('b.saug'); select bandymas.budi('hand', 'b.keicia');
select bandymas.kaip('b.keicia'); select bandymas.lygu(jsonb_array_length(bandymas.st() -> 'duty'), 2, 'kol nepriima, budi ankstesnis');
select bandymas.budi('accept', null, 'b.keicia');
select bandymas.kaip('b.saug'); select bandymas.lygu((bandymas.st() #>> '{me,duty}')::boolean, false, 'perėmus ankstesnis nebebudi');

-- Taisyklės
select bandymas.draudziama('select public.outing_save_rules(bandymas.g(''m''), 0, ''{}'')', 'denied', 'taisykles keičia tik galintys keisti misiją');
select bandymas.kaip('b.vad');
select bandymas.draudziama($$select public.outing_save_rules(bandymas.g('m'), 0, '{"check_min":20,"contact_min":30,"boss_min":30,"crit_min":60,"new_place":false,"kit":[]}')$$, 'bad_rules', 'laikai turi didėti');
select public.outing_save_rules(bandymas.g('m'), 0, '{"check_min":20,"contact_min":10,"boss_min":30,"crit_min":60,"new_place":false,"kit":["Racija"," "]}');
select bandymas.lygu(bandymas.st() #>> '{rules,check_min}' || (bandymas.st() #>> '{rules,kit}'), '20["Racija"]', 'taisyklės pakeistos');
select bandymas.draudziama($$select public.outing_save_rules(bandymas.g('m'), 0, '{"check_min":20,"contact_min":10,"boss_min":30,"crit_min":60,"new_place":false,"kit":[]}')$$, 'conflict', 'senos versijos taisyklės neįrašomos');
select bandymas.is('n', array['gyd', 'log'], '{"place":"Visai nauja vieta"}'); select bandymas.kaip('b.keicia'); select bandymas.leisti('n'); select bandymas.lygu((bandymas.o('n')).state, 'allowed', 'išjungus sąlygą į naują vietą leidžia budintis');

-- Trumpi išėjimai ir klinika. Ankstesnės išvykos čia baigiamos, o po bandymų viskas grąžinama
savepoint trumpi;
reset role;
update public.outings set state = 'done' where state = 'out';
create function bandymas.aw() returns jsonb language sql as $$ select public.away_state(bandymas.g('m')) $$;
create function bandymas.eina(kas text, rusis text default 'short', vieta text default 'Dušas', min integer default 30) returns void language sql as $$ select public.away_start(bandymas.g('m'), bandymas.g(kas), rusis, vieta, '', min) $$;
create function bandymas.a(kas text) returns public.away language sql security definer as $$ select * from public.away where mission_id = bandymas.g('m') and crew_id = bandymas.g(kas) order by id desc limit 1 $$;
select bandymas.kaip('b.sal'); select bandymas.draudziama('select bandymas.aw()', 'mission_not_found', 'nevykstantis narys trumpų išėjimų nemato');
select bandymas.kaip('b.mato'); select bandymas.lygu(bandymas.aw(), '{"short":0,"clinic":0}'::jsonb, 'stebėtojas mato tik išėjusių skaičius');
select bandymas.draudziama('select bandymas.eina(''gyd'')', 'denied', 'stebėtojas nežymi');
select bandymas.kaip('b.gyd'); select bandymas.eina('gyd', 'clinic', '', 480); select bandymas.lygu(bandymas.aw() #>> '{list,0,kind}', 'clinic', 'narys pažymi, kad dirba klinikoje');
select bandymas.draudziama('select bandymas.eina(''log'')', 'denied', 'narys žymi tik save');
select bandymas.draudziama('select bandymas.eina(''gyd'', ''short'', '' '')', 'away_place', 'reikia vietos');
select bandymas.draudziama('select bandymas.eina(''gyd'', ''short'', ''Dušas'', 300)', 'away_time', 'ilgiau nei 4 val. – jau išvyka');
select public.away_start(bandymas.g('m'), null, 'short', 'Dušas', '', 30);
select bandymas.lygu(bandymas.aw() - 'rules' - 'list', '{"short":1,"clinic":0}'::jsonb, 'naujas įrašas užbaigia ankstesnį');
select bandymas.lygu(jsonb_array_length(bandymas.aw() -> 'list'), 1, 'narys mato tik savo dabartinį');
select public.away_act((bandymas.a('gyd')).id, 60); select bandymas.lygu((bandymas.a('gyd')).back_at > now() + interval '59 min', true, 'grįžimo laikas pratęsiamas');
select bandymas.kaip('b.log'); select bandymas.lygu(jsonb_array_length(bandymas.aw() -> 'list'), 0, 'kitų narių išėjimų narys nemato');
select bandymas.draudziama('select public.away_act((bandymas.a(''gyd'')).id)', 'denied', 'svetimo grįžimo narys nežymi');
select bandymas.kaip('b.gyd'); select public.away_act((bandymas.a('gyd')).id); select public.away_act((bandymas.a('gyd')).id); select bandymas.lygu((bandymas.a('gyd')).ended_how, 'back', 'grįžo, pakartojimas nėra klaida');
select bandymas.draudziama('select public.away_act((bandymas.a(''gyd'')).id, 30)', 'conflict', 'grįžusio laikas nekeičiamas');
select bandymas.kaip('b.keicia'); select bandymas.eina('be'); select bandymas.lygu(jsonb_array_length(bandymas.aw() -> 'list'), 3, 'galintis keisti misiją pažymi kitą ir mato paros įrašus');
select bandymas.draudziama('select bandymas.eina(''sal'')', 'not_going', 'nevykstančio nepažymėsi');
select bandymas.draudziama('select count(*) from public.away', 'permission denied', 'išėjimų lentelė tiesiogiai neprieinama');
select bandymas.is('aw', array['be', 'log'], '{"place":"Ligoninė"}'); select bandymas.leisti('aw'); select bandymas.d('aw', 'kit', jsonb_build_object('crew', bandymas.g(x), 'missing', '[]'::jsonb)) from unnest(array['be', 'log']) x; select bandymas.lygu(bandymas.st() #>> '{rules,car_check}', 'true', 'senoji forma patikros neišjungia'); select public.outing_save_rules(bandymas.g('m'), 1, '{"check_min":20,"contact_min":10,"boss_min":30,"crit_min":60,"new_place":false,"car_check":false,"kit":[]}'); select bandymas.d('aw', 'left'); select bandymas.lygu((bandymas.o('aw')).state, 'out', 'išjungus taisyklę patikra nebūtina');
select bandymas.lygu((bandymas.a('be')).ended_how, 'outing', 'išvykus į užduotį trumpas išėjimas baigiasi');
select bandymas.draudziama('select bandymas.eina(''be'')', 'already_out', 'esantis užduotyje trumpam neišeina');
select bandymas.draudziama($$select public.away_save_rules(bandymas.g('m'), 0, '{"places":["Dušas","dušas"],"contact_min":10,"boss_min":20}')$$, 'away_places', 'vietos nesikartoja');
select bandymas.draudziama($$select public.away_save_rules(bandymas.g('m'), 0, '{"places":["Dušas"],"contact_min":20,"boss_min":20}')$$, 'away_rules', 'vadovo laikas ilgesnis');
select public.away_save_rules(bandymas.g('m'), 0, '{"places":["Dušas"," Upė "],"contact_min":10,"boss_min":20}'); select bandymas.lygu(bandymas.aw() #>> '{rules,places}', '["Dušas", "Upė"]', 'vietų sąrašas pakeistas');
select bandymas.draudziama($$select public.away_save_rules(bandymas.g('m'), 0, '{"places":["Dušas"],"contact_min":10,"boss_min":20}')$$, 'conflict', 'senos versijos išėjimų taisyklės neįrašomos');
select bandymas.kaip('b.gyd'); select bandymas.draudziama($$select public.away_save_rules(bandymas.g('m'), 1, '{"places":["X"],"contact_min":10,"boss_min":20}')$$, 'denied', 'narys taisyklių nekeičia');
reset role;
select bandymas.lygu((select count(*)::int from public.mission_log where mission_id = bandymas.g('m') and detail::text ~ 'Dušas' and not detail ? 'away'), 0, 'į misijos žurnalą išėjimai nerašomi');
rollback to savepoint trumpi;

-- Žurnalas ir uždarymas
reset role;
insert into public.team_modules_off (team_id, module) select team_id, 'mis' from public.module_items where id = bandymas.g('m');
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select bandymas.st()', 'module_off', 'išjungus Misijas narys išvykų nebemato');
select bandymas.kaip('b.keicia'); select bandymas.draudziama('select bandymas.d(''n'', ''left'')', 'module_off', 'išjungus Misijas išvykos nekeičiamos');
reset role;
update public.team_modules_off set off = false;
reset role;
select bandymas.lygu((select count(*)::int from public.mission_log where mission_id = bandymas.g('m') and detail #>> '{outing,what}' in ('ok', 'call', 'kit', 'car', 'site')), 0, 'pasižymėjimai misijos žurnalo neužgožia');
select bandymas.lygu((select count(*) > 5 from public.mission_log where mission_id = bandymas.g('m') and detail ? 'outing'), true, 'svarbiausi veiksmai yra misijos žurnale');
select bandymas.lygu((select count(*)::int from public.mission_log where mission_id = bandymas.g('m') and detail::text ~ 'Ligoninė|Blogėja|Sugedo'), 0, 'misijos žurnale nėra išvykų vietų ir priežasčių');
select bandymas.draudziama('update public.outing_events set what = ''x''', 'log_locked', 'istorijos pakeisti negalima');
insert into public.mission_closings (mission_id, closed_at, ended_on, by_name) values (bandymas.g('m'), now(), current_date, 'b');
select bandymas.kaip('b.keicia'); select bandymas.draudziama('select bandymas.d(''b'', ''ok'')', 'mission_closed', 'uždarytos misijos išvykos nekeičiamos');
rollback;
