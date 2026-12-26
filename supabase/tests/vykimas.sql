-- Vykimo ir atvykimo bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/vykimas.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3,"kom":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1,"inv":1}'), bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":3}', false, 'kita');
create function bandymas.narys(k text, vardas text, pareigos text, komanda text default 'lt-emt', tvarkingas boolean default true, dar text[] default '{}') returns void language plpgsql security definer as $$
declare i text; begin
  insert into public.crew (team_id, name, role, also) values (komanda, vardas, pareigos, dar) returning id into i;
  insert into bandymas.k values (k, i);
  if tvarkingas then insert into public.crew_docs select i, id, '2099-01-01', private.today(), 'b' from public.doc_kinds; end if;
end $$;
select bandymas.narys('g1', 'B Gyd 1', 'gydytojas'), bandymas.narys('g2', 'B Gyd 2', 'gydytojas', 'lt-emt', false), bandymas.narys('l1', 'B Log 1', 'logistas');
select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 2, "logistas": 1}, "extra": []}');
select public.set_answer(bandymas.g('m'), 1, bandymas.g(x), 'gali') from unnest(array['g1', 'g2', 'l1']) x;
select public.team_pick(bandymas.g('m'), 1, 0, jsonb_build_array(jsonb_build_object('crew', bandymas.g('g1'), 'post', 'gydytojas'), jsonb_build_object('crew', bandymas.g('g2'), 'post', 'gydytojas')));
create function bandymas.r() returns jsonb language sql as $$ select public.trip_state(bandymas.g('m')) #> '{rotations,0}' $$;
create function bandymas.atkarpa(nuo text, iki text, d timestamptz, a timestamptz, dar jsonb default '{}', i text default null, v integer default null) returns void language sql as $$
  select public.trip_save_leg(bandymas.g('m'), 1, i, v, jsonb_build_object('what', 'both', 'way', 'bus', 'origin', nuo, 'target', iki, 'depart_at', d, 'arrive_at', a, 'depart_tz', 'Europe/Vilnius', 'arrive_tz', 'Europe/Berlin') || dar) $$;

-- 1. Teisės
select bandymas.kaip('b.kom', false);
select bandymas.draudziama($$select public.trip_state(bandymas.g('m'))$$, 'mission_not_found', 'be Misiju teises lango nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.trip_state(bandymas.g('m'))$$, 'mission_not_found', 'kita komanda nemato');
select bandymas.draudziama($$select public.trip_add(bandymas.g('m'), 1, 'docs', '{a}')$$, 'mission_not_found', 'kita komanda nekeicia');
select bandymas.draudziama($$select count(*) from public.trip_bags$$, 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.draudziama($$select * from private.trip_people('a', 1)$$, 'permission denied', 'vidine funkcija neprieinama');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(bandymas.r() ? 'people', false, 'matantis vardu negauna');
select bandymas.lygu((bandymas.r() ->> 'n')::int, 2, 'matantis mato skaiciu');
select bandymas.draudziama($$select public.trip_add(bandymas.g('m'), 1, 'docs', '{a}')$$, 'denied', 'matantis nekeicia saraso');
select bandymas.draudziama($$select bandymas.atkarpa('A', 'B', null, null)$$, 'denied', 'matantis nekeicia keliones');
select bandymas.draudziama($$select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g1'), null, null, '{"kind":"bag"}')$$, 'denied', 'matantis nesveria');
select bandymas.draudziama($$select public.trip_save_info(bandymas.g('m'), 1, null, 'a', null)$$, 'denied', 'matantis nekeicia informacijos');

-- 2. Atkarpos
select bandymas.kaip('b.keicia');
select bandymas.draudziama($$select bandymas.atkarpa('', 'B', null, null)$$, 'need_places', 'reikia vietu');
select bandymas.draudziama($$select bandymas.atkarpa('A', 'B', '2027-01-02', '2027-01-01')$$, 'bad_times', 'atvykti anksciau nei isvykti negalima');
select bandymas.draudziama($$select bandymas.atkarpa('A', 'B', null, null, '{"arrive_tz":"Mars/X"}')$$, 'bad_zone', 'nezinoma laiko juosta');
select bandymas.draudziama($$select public.trip_save_leg(bandymas.g('m'), 9, null, null, '{}')$$, 'mission_not_found', 'nera tokios rotacijos');
select bandymas.draudziama($$select bandymas.atkarpa('A', 'B', null, null, jsonb_build_object('skip', array[bandymas.g('l1')]))$$, 'not_going', 'nevykstancio nurodyti negalima');
select bandymas.atkarpa('Bazė', 'Uostas', '2027-01-02 10:00+02', '2027-01-02 20:00+01', jsonb_build_object('skip', array[bandymas.g('g2')]));
select bandymas.atkarpa('Mokykla', 'Bazė', '2027-01-01 10:00+02', '2027-01-01 20:00+01');
select bandymas.lygu(bandymas.r() #>> '{legs,0,origin}', 'Mokykla', 'rikiuojama pagal isvykimo laika');
select bandymas.lygu(bandymas.r() #>> '{legs,1,n}', '1', 'skaiciuojami tik vykstantys atkarpa');
insert into bandymas.k select 'a', bandymas.r() #>> '{legs,0,id}';
select bandymas.draudziama($$select bandymas.atkarpa('Kita', 'Bazė', null, null, '{}', bandymas.g('a'), 7)$$, 'conflict', 'sena versija atmetama');
select bandymas.draudziama($$select public.trip_mark_leg(bandymas.g('a'), 1, 'came', null)$$, 'conflict', 'atvykti neisvykus negalima');
select bandymas.draudziama($$select public.trip_mark_leg(bandymas.g('a'), 1, 'left', now() + interval '1 day')$$, 'bad_times', 'ateities laiko pazymeti negalima');
select public.trip_mark_leg(bandymas.g('a'), 1, 'left', now() - interval '3 hours');
select bandymas.draudziama($$select public.trip_mark_leg(bandymas.g('a'), 2, 'came', now() - interval '4 hours')$$, 'bad_times', 'atvykimas ne anksciau uz isvykima');
select bandymas.draudziama($$select public.trip_mark_leg(bandymas.g('a'), 2, 'off', null)$$, 'conflict', 'prasidejusios atkarpos atsaukti negalima');
select public.trip_mark_leg(bandymas.g('a'), 2, 'came', null);
select public.trip_mark_leg(bandymas.g('a'), 3, 'undo', null);
select bandymas.lygu((select x -> 'came_at' = 'null' and x -> 'left_at' <> 'null' from jsonb_array_elements(bandymas.r() -> 'legs') x where x ->> 'id' = bandymas.g('a')), true, 'atsaukiama tik paskutine zyma');
select public.trip_mark_leg(bandymas.g('a'), 4, 'undo', null);
select public.trip_mark_leg(bandymas.g('a'), 5, 'off', null);
select bandymas.draudziama($$select public.trip_mark_leg(bandymas.g('a'), 6, 'left', null)$$, 'conflict', 'atsaukta atkarpa neisvykstama');
select public.trip_mark_leg(bandymas.g('a'), 6, 'on', null);

-- 3. Krepšiai ir informacija
select bandymas.draudziama($$select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('l1'), null, null, '{"kind":"bag"}')$$, 'not_going', 'nevykstancio krepsio nera');
select bandymas.draudziama($$select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g1'), null, null, '{"kind":"bag","weight":-1}')$$, 'bad_weight', 'neigiamo svorio nera');
select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g1'), null, null, '{"kind":"backpack","weight":12.5,"hold":false}');
select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g1'), null, null, '{"kind":"bag","weight":20}');
select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g2'), null, null, '{"kind":"bag"}');
select bandymas.lygu(bandymas.r() -> 'bags', '{"n":3,"kg":32.50,"hold":20.00,"unweighed":1,"people":2}'::jsonb, 'krepsiu suma');
insert into bandymas.k select 'b', x #>> '{bags,0,id}' from jsonb_array_elements(bandymas.r() -> 'people') x where x ->> 'id' = bandymas.g('g2');
select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g2'), bandymas.g('b'), 1, '{"kind":"bag","active":false}');
select bandymas.lygu(bandymas.r() #>> '{bags,n}', '2', 'pasalintas krepsys neskaiciuojamas');
select bandymas.draudziama($$select public.trip_save_bag(bandymas.g('m'), 1, bandymas.g('g2'), bandymas.g('b'), 2, '{"kind":"bag"}')$$, 'conflict', 'pasalinto krepsio keisti negalima');
select public.trip_save_info(bandymas.g('m'), 1, null, 'Renkamės 8 val.', 23);
select bandymas.draudziama($$select public.trip_save_info(bandymas.g('m'), 1, null, 'x', null)$$, 'conflict', 'informacija neperrasoma nemacius');
select bandymas.lygu(bandymas.r() -> 'info', '{"text":"Renkamės 8 val.","limit":23.00,"version":1}'::jsonb, 'informacija vykstantiems');

-- 4. Sąrašai
select bandymas.lygu(public.trip_add(bandymas.g('m'), 1, 'item', '{Striukė,"Termo apranga",striukė}'), 2, 'pridedama i sarasa');
select bandymas.lygu(public.trip_add(bandymas.g('m'), 1, 'item', '{striukė,Batai}'), 1, 'esami daiktai nekartojami');
insert into bandymas.k select 'i', bandymas.r() #>> '{items,0,id}';
select public.trip_pack(bandymas.g('i'), bandymas.g('g1'), true);
select bandymas.lygu((select jsonb_array_length(x -> 'packed') from jsonb_array_elements(bandymas.r() -> 'people') x where x ->> 'id' = bandymas.g('g1')), 1, 'pazymeta, kad pasieme');
select bandymas.draudziama($$select public.trip_pack(bandymas.g('i'), bandymas.g('l1'), true)$$, 'not_going', 'nevykstanciam nezymima');
select public.trip_save_item(bandymas.g('i'), 1, '{"name":"Žieminė striukė","grp":"klinikine","must":false}');
select bandymas.lygu(bandymas.r() #>> '{items,0,grp}', 'klinikine', 'daiktas skirtas grupei');
select public.trip_save_item(bandymas.g('i'), 2, '{"name":"Žieminė striukė","active":false}');
select bandymas.draudziama($$select public.trip_pack(bandymas.g('i'), bandymas.g('g1'), true)$$, 'conflict', 'pasalintas daiktas nezymimas');
select bandymas.lygu(public.trip_add(bandymas.g('m'), 1, 'docs', '{"Krovinio sąrašas"}'), 1, 'dokumentas pridetas');
insert into bandymas.k select 't', bandymas.r() #>> '{tasks,0,id}';
select bandymas.draudziama($$select public.trip_save_task(bandymas.g('t'), 1, jsonb_build_object('name', 'x', 'state', 'todo', 'owner', bandymas.g('l1')))$$, 'not_going', 'atsakingas turi vykti');
select public.trip_save_task(bandymas.g('t'), 1, jsonb_build_object('name', 'Krovinio sąrašas', 'state', 'done', 'owner', bandymas.g('g1'), 'ref', 'Nr. 1'));
select bandymas.lygu(bandymas.r() #>> '{tasks,0,owner}', 'B Gyd 1', 'atsakingas rodomas');
select bandymas.lygu(bandymas.r() #>> '{tasks,0,by_name}', 'b.keicia', 'kas atliko');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(bandymas.r() -> 'tasks' -> 0 ? 'owner_id' or bandymas.r() -> 'tasks' -> 0 ? 'owner', false, 'matantis atsakingo nemato');
select bandymas.lygu(bandymas.r() -> 'legs' -> 0 ? 'skip', false, 'matantis nemato, kas nevyksta');

-- 5. Sudėties pakeitimai ir krovinys
select bandymas.kaip('b.adm');
select public.team_answer(bandymas.g('m'), 1, (select (r ->> 'version')::int from jsonb_array_elements(public.team_state(bandymas.g('m')) -> 'rotations') r where r ->> 'no' = '1'), bandymas.g('g1'), 'declined');
select bandymas.lygu((bandymas.r() ->> 'n')::int, 1, 'atsisakes nebevyksta');
select bandymas.lygu(bandymas.r() #>> '{bags,n}', '0', 'jo krepsiai neskaiciuojami');
select bandymas.lygu(bandymas.r() #>> '{tasks,0,owner}', 'B Gyd 1', 'atsakingas lieka, kol pakeis zmogus');
reset role;
insert into public.inv_products (id, team_id, lt, pack, weight) values ('b-p', 'lt-emt', 'B', 10, 100), ('b-x', 'lt-emt', 'X', null, null);
insert into public.inv_boxes (id, team_id, code, tare, gross) values ('b-1', 'lt-emt', 'B-901', 2, null), ('b-2', 'lt-emt', 'B-902', 2, null), ('b-3', 'lt-emt', 'B-903', null, 30);
insert into public.inv_lots (team_id, product_id, box_id, qty, pack, owner) values ('lt-emt', 'b-p', 'b-1', 3, true, 'GMPT'), ('lt-emt', 'b-x', 'b-2', 1, false, 'GMPT'), ('lt-emt', 'b-x', 'b-3', 1, false, 'GMPT');
insert into public.inv_ships (id, team_id, mission_id, name) values ('b-s', 'lt-emt', bandymas.g('m'), 'B siunta');
insert into public.inv_ship_boxes (ship_id, box_id) values ('b-s', 'b-1'), ('b-s', 'b-2'), ('b-s', 'b-3');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(public.trip_state(bandymas.g('m')) #> '{ships,0}', '{"id":"b-s","name":"B siunta","boxes":3,"kg":35,"full":false,"checked":0}'::jsonb, 'krovinio svoris is Inventoriaus');
rollback;
