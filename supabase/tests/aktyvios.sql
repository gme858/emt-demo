-- Nario lango „Aktyvios misijos“ bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/aktyvios.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3,"kom":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.vad', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":3}', false, 'kita');
create function bandymas.narys(k text, vardas text, pareigos text, komanda text default 'lt-emt', tvarkingas boolean default true, dar text[] default '{}') returns void language plpgsql security definer as $$
declare i text; begin
  insert into public.crew (team_id, name, role, also) values (komanda, vardas, pareigos, dar) returning id into i;
  insert into bandymas.k values (k, i);
  if tvarkingas then insert into public.crew_docs select i, id, '2099-01-01', private.today(), 'b' from public.doc_kinds; end if;
end $$;
select bandymas.zmogus('b.narys', '{}'), bandymas.zmogus('b.kitasnarys', '{}'), bandymas.zmogus('b.svetimas', '{}', false, 'kita');
select bandymas.narys('g1', 'B Gyd 1', 'gydytojas'), bandymas.narys('l1', 'B Log 1', 'logistas'), bandymas.narys('sv', 'B Svetimas', 'gydytojas', 'kita');
update public.crew set user_id = bandymas.id(v.u) from (values ('g1', 'b.narys'), ('l1', 'b.kitasnarys'), ('sv', 'b.svetimas')) v(k, u) where id = bandymas.g(v.k);
select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 1, "logistas": 1}, "extra": []}');
reset role;
create function bandymas.v(n integer default 1) returns integer language sql as $$ select (r ->> 'version')::int from jsonb_array_elements(public.team_state(bandymas.g('m')) -> 'rotations') r where (r ->> 'no')::int = n $$;
create function bandymas.t() returns jsonb language sql as $$ select public.my_trips() $$;
do $$ declare m text := bandymas.g('m'); i text; begin
  insert into public.trip_legs (mission_id, no, what, way, origin, target, depart_at, depart_tz, arrive_tz, skip) values
    (m, 1, 'both', 'bus', 'Vilnius', 'Bazė', now() + interval '1 day', 'Europe/Vilnius', 'Europe/Berlin', '{}'), (m, 1, 'people', 'car', 'Kaunas', 'Bazė', now() + interval '2 days', 'Europe/Vilnius', 'Europe/Berlin', array[bandymas.g('g1')]),
    (m, 1, 'cargo', 'truck', 'Sandėlis', 'Bazė', now(), 'Europe/Vilnius', 'Europe/Berlin', '{}');
  insert into public.trip_items (mission_id, no, name, grp) values (m, 1, 'Visiems', null), (m, 1, 'Klinikai', 'klinikine'), (m, 1, 'Logistikai', 'logistikos'), (m, 2, 'Kita rotacija', null);
  insert into bandymas.k select 'i:' || name, id from public.trip_items where mission_id = m;
  insert into public.trip_bags (mission_id, no, crew_id, kind, weight, by_name) values (m, 1, bandymas.g('g1'), 'bag', 12, 'b'), (m, 1, bandymas.g('l1'), 'bag', 77, 'b');
end $$;

-- 1. Kol vadovas tik renkasi, narys nieko nežino
select bandymas.kaip('b.adm');
select public.set_answer(bandymas.g('m'), 1, bandymas.g(k), 'gali') from unnest(array['g1', 'l1']) k;
select public.team_pick(bandymas.g('m'), 1, bandymas.v(), jsonb_build_array(jsonb_build_object('crew', bandymas.g('g1'), 'post', 'gydytojas'), jsonb_build_object('crew', bandymas.g('l1'), 'post', 'logistas')));
select bandymas.kaip('b.narys', false);
select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'parinktas, bet nepaklaustas nieko nemato');
select bandymas.draudziama($$select public.my_pack(bandymas.g('i:Visiems'), true)$$, 'not_going', 'nepaklaustas nezymi');
reset role; update public.team_picks set state = 'asked' where mission_id = bandymas.g('m');
select bandymas.kaip('b.narys', false); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'paklaustas dar nemato');
reset role; update public.team_picks set state = 'confirmed' where mission_id = bandymas.g('m');

-- 2. Patvirtinęs mato savo kelionę ir tik savo duomenis
select bandymas.kaip('b.narys', false);
select bandymas.lygu(jsonb_array_length(bandymas.t()), 1, 'patvirtines mato kelione be teisiu i Misijas');
select bandymas.lygu(bandymas.t() #>> '{0,final}', 'false', 'sudetis dar nepatvirtinta');
select bandymas.lygu(jsonb_array_length(bandymas.t() #> '{0,legs}'), 1, 'krovinio ir ne savo atkarpu nemato');
select bandymas.lygu((select string_agg(i ->> 'name', ',' order by i ->> 'name') from jsonb_array_elements(bandymas.t() #> '{0,items}') i), 'Klinikai,Visiems', 'mato tik savo grupes sarasa');
select bandymas.lygu(jsonb_array_length(bandymas.t() #> '{0,bags}'), 1, 'mato tik savo krepsi');
select bandymas.lygu(bandymas.t()::text like '%B Log 1%', false, 'kitu nariu vardu nera');
select bandymas.lygu(jsonb_array_length(bandymas.t() #> '{0,docs}') > 0, true, 'mato savo dokumentu bukle');
select bandymas.draudziama($$select public.trip_state(bandymas.g('m'))$$, 'mission_not_found', 'viso vykimo lango nemato');
select bandymas.kaip('b.kitas'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'kita komanda nemato');
select bandymas.kaip('b.svetimas'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'svetimas narys nemato');
select bandymas.kaip('b.adm'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'nevykstantis administratorius svetimu kelioniu cia nemato');

-- 3. „Pasiėmiau“
select bandymas.kaip('b.narys', false);
select public.my_pack(bandymas.g('i:Visiems'), true);
select bandymas.lygu((select i ->> 'has' from jsonb_array_elements(bandymas.t() #> '{0,items}') i where i ->> 'name' = 'Visiems'), 'true', 'zyma irasyta');
select bandymas.draudziama($$select public.my_pack(bandymas.g('i:Kita rotacija'), true)$$, 'not_going', 'kitos rotacijos nezymi');
select bandymas.draudziama($$select public.my_pack('nera', true)$$, 'not_going', 'nesamo iraso nezymi');
select bandymas.kaip('b.kitasnarys');
select bandymas.lygu((select i ->> 'has' from jsonb_array_elements(bandymas.t() #> '{0,items}') i where i ->> 'name' = 'Visiems'), 'false', 'kito nario zyma nepasikeite');
select bandymas.kaip('b.adm');
select bandymas.lygu((select p -> 'packed' ? bandymas.g('i:Visiems') from jsonb_array_elements(public.trip_state(bandymas.g('m')) #> '{rotations,0,people}') p where p ->> 'id' = bandymas.g('g1')), true, 'vadovas mato ta pacia zyma');

-- Transporto patikra ir eismo įvykis kelionėje
reset role; insert into bandymas.k select 'g:' || way, id from public.trip_legs where mission_id = bandymas.g('m');
create function pg_temp.patikra(g text, auto text default 'AAA 111', bad text[] default '{}', note text default '') returns void language sql as $$ select public.leg_check(bandymas.g('g:' || g), auto, bad, note) $$;
create function pg_temp.ivykis(g text) returns text language sql as $$ select public.incident_add(bandymas.g('m'), jsonb_build_object('kind', 'traffic', 'what', 'Bandomasis', 'leg', bandymas.g('g:' || g), 'crash', '{"vehicle":"AAA 111"}'::jsonb)) $$;
select bandymas.kaip('b.narys');
select bandymas.draudziama('select pg_temp.patikra(''car'')', 'mission_not_found', 'atkarpos, kuria nevažiuoja, netikrina');
select bandymas.draudziama('select pg_temp.patikra(''bus'', '' '')', 'need_vehicle', 'reikia nurodyti automobilį');
select bandymas.draudziama('select pg_temp.patikra(''bus'', ''A'', array[''brakes''])', 'need_reason', 'trūkumui reikia paaiškinimo');
select bandymas.draudziama('select pg_temp.patikra(''bus'', ''A'', array[''time''], ''x'')', 'conflict', 'budinčiojo punkto kelionėje nėra');
select pg_temp.patikra('bus', 'AAA 111', array['fuel'], 'Pilsime pakeliui'); select pg_temp.patikra('bus', 'aaa 111'); select pg_temp.patikra('bus', 'BBB 222');
select bandymas.lygu((select jsonb_agg((x ->> 'vehicle') || jsonb_array_length(x -> 'bad')) from jsonb_array_elements(bandymas.t() #> '{0,legs}') g, jsonb_array_elements(g -> 'checks') x), '["aaa 1110", "BBB 2220"]', 'rodoma naujausia kiekvieno automobilio patikra');
select bandymas.draudziama('select pg_temp.ivykis(''car'')', 'denied', 'svetimai atkarpai įvykio nepateikia');
select pg_temp.ivykis('bus');
select bandymas.kaip('b.kitasnarys'); select bandymas.lygu(public.event_state(bandymas.g('m')) #>> '{incidents,0,crash,vehicle}', 'AAA 111', 'kartu keliaujantis įvykį mato'); select pg_temp.patikra('car');
select bandymas.kaip('b.svetimas'); select bandymas.draudziama('select pg_temp.patikra(''bus'')', 'mission_not_found', 'svetimas netikrina');
select bandymas.kaip('b.mato'); select bandymas.draudziama('select pg_temp.patikra(''bus'')', 'denied', 'stebėtojas netikrina'); select bandymas.lygu(jsonb_path_exists(public.trip_state(bandymas.g('m')), '$.rotations[*].legs[*].checks'), false, 'stebėtojas patikrų nemato');
select bandymas.kaip('b.keicia'); select pg_temp.patikra('truck'); select bandymas.lygu(jsonb_path_query_array(public.trip_state(bandymas.g('m')), '$.rotations[*].legs[*].crashes'), '[0, 1, 0]', 'keičiantis misiją mato įvykių skaičių');
select bandymas.draudziama('select count(*) from public.leg_checks', 'permission denied', 'patikrų lentelė tiesiogiai neprieinama');
reset role; select bandymas.draudziama('delete from public.leg_checks', 'log_locked', 'patikros neištrinamos');

-- 4. Atsisakęs, pasibaigusi, uždaryta
reset role; update public.team_picks set state = 'declined' where mission_id = bandymas.g('m') and crew_id = bandymas.g('l1');
select bandymas.kaip('b.kitasnarys'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'atsisakes nebemato');
reset role; update public.rotations set starts_on = private.today() - 9, ends_on = private.today() - 1 where mission_id = bandymas.g('m') and no = 1;
select bandymas.kaip('b.narys'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'pasibaigusi rotacija nebeaktyvi');
reset role; update public.rotations set ends_on = private.today() where mission_id = bandymas.g('m') and no = 1;
select bandymas.kaip('b.narys'); select bandymas.lygu(jsonb_array_length(bandymas.t()), 1, 'paskutine diena dar aktyvi');
select bandymas.kaip('b.adm'); select public.set_mission_stage(bandymas.g('m'), 'pranesimas', 'po');
select bandymas.kaip('b.narys'); select bandymas.lygu(bandymas.t(), '[]'::jsonb, 'baigta misija nebeaktyvi');
select bandymas.kaip('b.adm'); select public.close_mission(bandymas.g('m'), (select version from public.my_missions('lt-emt') where id = bandymas.g('m')), '');
select bandymas.kaip('b.narys');
select bandymas.draudziama($$select public.my_pack(bandymas.g('i:Klinikai'), true)$$, 'mission_closed', 'uzdarytoje misijoje nezymi');
reset role;
select bandymas.lygu(has_function_privilege('anon', 'public.my_trips()', 'execute') or has_function_privilege('authenticated', 'private.trip_told(text,integer)', 'execute'), false, 'pagalbines funkcijos neprieinamos');
rollback;
