-- Parengties ir rotacijų apklausos bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/parengtis.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3,"kom":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":3}', false, 'kita');

-- 1. Dokumento būsena
create function bandymas.b(until date, checked date, d date, rusis text, kasmet boolean default false) returns text language plpgsql security definer as $$
declare k public.doc_kinds; begin select * into k from public.doc_kinds where id = rusis; k.yearly := kasmet; return private.doc_state(until, checked, d, k); end $$;
select bandymas.lygu(bandymas.b(null, null, '2027-03-01', 'skiepai'), 'nera', 'nepateiktas');
select bandymas.lygu(bandymas.b('2027-02-28', '2027-02-01', '2027-03-01', 'skiepai'), 'pasibaiges', 'pasibaiges');
select bandymas.lygu(bandymas.b('2030-01-01', '2020-01-01', '2027-03-01', 'licencija'), 'gerai', 'licencija kasmet netikrinama');
select bandymas.lygu(bandymas.b('2027-04-01', '2027-02-01', '2027-03-01', 'skiepai'), 'baigiasi', 'greit baigsis');
select bandymas.lygu(bandymas.b('2027-08-31', '2027-02-01', '2027-03-01', 'pasas'), 'trumpas', 'pasas trumpiau nei 6 men.');
select bandymas.lygu(bandymas.b('2027-09-01', '2020-02-01', '2027-03-01', 'pasas'), 'baigiasi', 'pasas lygiai 6 men. tinka, perspejama');
select bandymas.lygu(bandymas.b('2028-02-28', '2020-02-01', '2027-03-01', 'pasas'), 'baigiasi', 'apie pasa perspejama likus maziau nei 12 men.');
select bandymas.lygu(bandymas.b('2028-03-01', '2020-02-01', '2027-03-01', 'pasas'), 'gerai', 'pasas metus galioja');
select bandymas.lygu(bandymas.b(null, '2027-02-01', '2027-03-01', 'pasas'), 'be_datos', 'pasui butina galiojimo data');
select bandymas.lygu(bandymas.b(null, '2026-12-31', '2027-01-31', 'skiepai', true), 'gerai', 'kasmetinis: sausi galioja praejusiu metu patikra');
select bandymas.lygu(bandymas.b(null, '2026-12-31', '2027-02-01', 'skiepai', true), 'atnaujinti', 'kasmetinis: nuo vasario reikia siu metu patikros');

-- 2. Nariai ir dokumentai
select bandymas.kaip('b.keicia', false);
select bandymas.draudziama($$select public.save_member('lt-emt', null, 'x', 'logistas', true)$$, 'denied', 'be Komandos teises nario neprideda');
select bandymas.draudziama('select * from public.crew', 'permission denied', 'nariu lentele tiesiogiai neskaitoma');
select bandymas.draudziama('select * from public.rotation_answers', 'permission denied', 'atsakymu lentele tiesiogiai neskaitoma');
select bandymas.kaip('b.adm');
insert into bandymas.k select 'med', public.save_member('lt-emt', null, 'B Medikas', 'gydytojas', true);
insert into bandymas.k select 'log', public.save_member('lt-emt', null, 'B Logistas', 'logistas', true);
select public.check_doc(bandymas.g('log'), k, '2099-01-01') from unnest(array['pasas', 'skiepai', 'sveikata']) k;
select public.check_doc(bandymas.g('med'), k, '2099-01-01') from unnest(array['pasas', 'skiepai', 'sveikata']) k;
select bandymas.lygu((select string_agg(x ->> 'ok', ',' order by x ->> 'name') from jsonb_array_elements(public.readiness('lt-emt') -> 'crew') x where x ->> 'name' like 'B %'), 'true,false', 'medikui dar reikia licencijos, logistui ne');
select public.check_doc(bandymas.g('med'), 'licencija', '2099-01-01');
select bandymas.lygu((select x ->> 'ok' from jsonb_array_elements(public.readiness('lt-emt') -> 'crew') x where x ->> 'name' = 'B Medikas'), 'true', 'medikas tvarkingas');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(public.readiness('lt-emt') -> 'crew', 'null'::jsonb, 'be Komandos teises vardu nemato');
select bandymas.lygu((select sum((x ->> 'all')::int) >= 2 from jsonb_array_elements(public.readiness('lt-emt') -> 'roles') x), true, 'skaicius mato');
select bandymas.draudziama($$select public.save_stock('lt-emt', null, 'iranga', 'x', true, '')$$, 'denied', 'matantis irangos nekeicia');
select bandymas.kaip('b.kom', false);
select bandymas.draudziama($$select public.readiness('lt-emt')$$, 'denied', 'be Misiju teises parengties nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.readiness('lt-emt')$$, 'denied', 'kita komanda parengties nemato');
select bandymas.draudziama($$select public.check_doc(bandymas.g('med'), 'pasas', null)$$, 'denied', 'kita komanda dokumentu nekeicia');
select bandymas.draudziama($$select public.save_member('kita', bandymas.g('med'), 'x', 'logistas', true)$$, 'member_not_found', 'svetimo nario nepasiima');
insert into bandymas.k select 'svetimas', public.save_member('kita', null, 'B Svetimas', 'logistas', true);

-- 3. Įranga ir atsargos
select bandymas.kaip('b.keicia', false);
select public.save_stock('lt-emt', null, 'iranga', 'B dėžė', false, '');
insert into bandymas.k select 'deze', x ->> 'id' from jsonb_array_elements(public.readiness('lt-emt') -> 'stock') x where x ->> 'name' = 'B dėžė';
select public.save_stock('lt-emt', bandymas.g('deze'), 'iranga', 'B dėžė', true, 'supakuota');
select bandymas.lygu((select (x ->> 'ok') || (x ->> 'by') from jsonb_array_elements(public.readiness('lt-emt') -> 'stock') x where x ->> 'name' = 'B dėžė'), 'trueb.keicia', 'pazymeta, matyti kas');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.save_stock('kita', bandymas.g('deze'), 'iranga', 'x', false, '')$$, 'stock_not_found', 'svetimos irangos nekeicia');
select public.delete_stock('kita', bandymas.g('deze'));
select bandymas.kaip('b.keicia', false);
select bandymas.lygu((select count(*) from jsonb_array_elements(public.readiness('lt-emt') -> 'stock') x where x ->> 'name' = 'B dėžė'), 1::bigint, 'svetimos irangos neistrina');

-- 4. Rotacijos
select bandymas.kaip('b.adm');
insert into bandymas.k select 'mis', public.create_mission('lt-emt', 'pratybos', 'B', 'LT', '', '2027-01-01', '');
select bandymas.lygu(jsonb_array_length(public.mission_poll(bandymas.g('mis')) -> 'rotations'), 2, 'nauja misija turi dvi rotacijas');
select bandymas.kaip('b.keicia', false);
select public.set_answer(bandymas.g('mis'), 1, bandymas.g('med'), 'gali'), public.set_answer(bandymas.g('mis'), 2, bandymas.g('med'), 'negali'), public.set_answer(bandymas.g('mis'), 2, bandymas.g('log'), 'gali');
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) #>> '{rotations,0,roles,gydytojas}' || (public.mission_poll(bandymas.g('mis')) #>> '{rotations,1,roles,gydytojas}') || (public.mission_poll(bandymas.g('mis')) #>> '{rotations,1,roles,logistas}'), '101', 'rotacijos skaiciuojamos atskirai');
select public.set_answer(bandymas.g('mis'), 1, bandymas.g('med'), null);
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) #>> '{rotations,0,roles,gydytojas}', '0', 'atsakyma galima nuimti');
select bandymas.draudziama($$select public.set_answer(bandymas.g('mis'), 3, bandymas.g('med'), 'gali')$$, 'bad_request', 'nesamos rotacijos nera');
select bandymas.draudziama($$select public.set_answer(bandymas.g('mis'), 1, bandymas.g('svetimas'), 'gali')$$, 'bad_request', 'kitos komandos nario neprideda');
select bandymas.draudziama($$select public.save_rotation(bandymas.g('mis'), 1, '2027-02-02', '2027-02-01')$$, 'bad_dates', 'pabaiga ne ankstesne uz pradzia');
select public.save_rotation(bandymas.g('mis'), null, '2027-03-01', '2027-03-14');
select bandymas.lygu((select detail ->> 'no' from public.mission_log where mission_id = bandymas.g('mis') and action = 'rotation'), '3', 'trecia rotacija ir irasas zurnale');
select bandymas.draudziama($$select public.demo_callout(bandymas.g('mis'), array['fax'], 'x')$$, case when public.mission_poll(bandymas.g('mis')) ->> 'demo' = 'true' then 'bad_request' else 'only_demo' end, 'nezinomas budas atmetamas');
reset role; create table if not exists public.demo_aplinka (x int); select bandymas.kaip('b.keicia', false);
select public.set_answer(bandymas.g('mis'), 1, bandymas.g('med'), 'negali');
select public.demo_callout(bandymas.g('mis'), array['sms', 'skambutis'], 'Ar galite?');
select bandymas.lygu((select x #>> '{answers,1,answer}' || (x #>> '{answers,1,channel}') from jsonb_array_elements(public.mission_poll(bandymas.g('mis')) -> 'crew') x where x ->> 'id' = bandymas.g('med')), 'negaliranka', 'zmogaus irasytas atsakymas neperrasomas');
select bandymas.lygu(jsonb_array_length(public.mission_poll(bandymas.g('mis')) -> 'callouts'), 1, 'siuntimas irasytas');
select bandymas.lygu(jsonb_array_length(jsonb_path_query_first(public.readiness('lt-emt'), '$.polls[*] ? (@.name == "B").rotations')), 3, 'parengties lange matyti apklausa');
select bandymas.kaip('b.mato', false);
select bandymas.draudziama($$select public.demo_callout(bandymas.g('mis'), array['sms'], 'x')$$, 'denied', 'matantis nesiuncia');
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) -> 'callouts', 'null'::jsonb, 'matantis siuntimu nemato');
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) -> 'crew', 'null'::jsonb, 'matantis misija vardu nemato');
select bandymas.draudziama($$select public.set_answer(bandymas.g('mis'), 1, bandymas.g('med'), 'gali')$$, 'denied', 'matantis atsakymu nepildo');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.mission_poll(bandymas.g('mis'))$$, 'mission_not_found', 'kita komanda apklausos nemato');

-- 5. Komandos sudėtis ir terminas
select bandymas.kaip('b.adm');
select bandymas.lygu((public.mission_poll(bandymas.g('mis')) #>> '{comp,roles,slaugytojas}'), '6', 'nauja misija gauna standartine sudeti');
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) -> 'least', 'null'::jsonb, 'pratyboms maziausi skaiciai netaikomi');
insert into bandymas.k select 'tikra', public.create_mission('lt-emt', 'misija', 'B2', 'LT', '', '2027-01-01', '');
select bandymas.lygu(public.mission_poll(bandymas.g('tikra')) #>> '{least,total}', '18', 'misijai rodomas maziausias skaicius');
select bandymas.kaip('b.keicia', false);
select public.save_mission_comp(bandymas.g('mis'), public.mission_poll(bandymas.g('mis')) -> 'comp', '{"roles": {"gydytojas": 12, "slaugytojas": 30, "wash": 0}, "extra": [{"name": " Stebėtojas ", "n": 4}, {"name": "x", "n": 0}]}');
select bandymas.lygu(public.mission_poll(bandymas.g('mis')) -> 'comp', '{"roles": {"gydytojas": 12, "slaugytojas": 30}, "extra": [{"name": "Stebėtojas", "n": 4}]}'::jsonb, 'galima daugiau nei 24 ir savos pareigos');
select bandymas.lygu(public.mission_poll(bandymas.g('tikra')) #>> '{comp,roles,gydytojas}', '3', 'kita misija nepasikeite');
select bandymas.lygu((select count(*) from public.mission_log where mission_id = bandymas.g('mis') and detail ? 'comp'), 1::bigint, 'sudeties keitimas zurnale');
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), '{"roles": {}, "extra": []}', '{"roles": {}, "extra": []}')$$, 'conflict', 'kito zmogaus sudetis neperrasoma');
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), public.mission_poll(bandymas.g('mis')) -> 'comp', '{"roles": {"kosmonautas": 1}, "extra": []}')$$, 'bad_comp', 'nezinomos pareigos atmetamos');
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), public.mission_poll(bandymas.g('mis')) -> 'comp', '{"roles": {"gydytojas": -1}, "extra": []}')$$, 'bad_comp', 'neigiamas skaicius atmetamas');
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), public.mission_poll(bandymas.g('mis')) -> 'comp', '{}')$$, 'bad_comp', 'tuscias prasymas atmetamas');
select bandymas.draudziama($$select public.save_team_comp('lt-emt', public.readiness('lt-emt') -> 'comp', '{"roles": {}, "extra": []}')$$, 'denied', 'standartine keicia tik modulio administratorius');
select public.set_mission_request(bandymas.g('mis'), '2027-01-01 10:00+02');
select bandymas.lygu((public.mission_poll(bandymas.g('mis')) ->> 'deadline')::timestamptz, '2027-01-04 10:00+02'::timestamptz, 'terminas po 72 val.');
select bandymas.draudziama('select * from public.team_comp', 'permission denied', 'standartine sudetis tiesiogiai neskaitoma');
select bandymas.kaip('b.adm');
select public.save_team_comp('lt-emt', public.readiness('lt-emt') -> 'comp', '{"roles": {"vadovas": 1}, "extra": []}');
select bandymas.lygu(public.mission_poll(bandymas.g('tikra')) #>> '{comp,roles,gydytojas}', '3', 'pakeista standartine nekeicia esamu misiju');
select bandymas.kaip('b.kitas');
select public.save_team_comp('kita', public.readiness('kita') -> 'comp', '{"roles": {"vadovas": 2}, "extra": []}');
insert into bandymas.k select 'kitoje', public.create_mission('kita', 'misija', 'K', 'LT', '', '2027-01-01', '');
select bandymas.lygu(public.mission_poll(bandymas.g('kitoje')) -> 'comp' -> 'roles', '{"vadovas": 2}'::jsonb, 'kita komanda turi savo standartine sudeti');
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), '{"roles": {}, "extra": []}', '{"roles": {}, "extra": []}')$$, 'denied', 'kita komanda sudeties nekeicia');
select bandymas.kaip('b.mato', false);
select bandymas.draudziama($$select public.save_mission_comp(bandymas.g('mis'), '{"roles": {}, "extra": []}', '{"roles": {}, "extra": []}')$$, 'denied', 'matantis sudeties nekeicia');
select bandymas.draudziama($$select public.set_mission_request(bandymas.g('mis'), now())$$, 'denied', 'matantis termino nekeicia');
rollback;
