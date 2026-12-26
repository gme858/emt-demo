-- Pradžios lango bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/pradzia.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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


-- Bandymų komanda sava, kad esami DEMO duomenys skaičių nekeistų
insert into public.teams (id, name) values ('b1', 'Bandymų komanda'), ('b2', 'Kita komanda');
insert into public.team_comp values ('b1', '{"roles": {"gydytojas": 2, "slaugytojas": 1}, "extra": []}');
insert into public.selection_setup select 'b1', data from public.selection_setup where team_id = 'lt-emt';
insert into public.module_items (id, team_id, module, name) values ('b-proj', 'b1', 'proj', 'B projektas');
select bandymas.zmogus('b.visi', '{"mis":3,"kom":1,"inv":2,"atr":1,"proj":1,"kvs":1}', false, 'b1'), bandymas.zmogus('b.kom', '{"kom":1}', false, 'b1'), bandymas.zmogus('b.inv', '{"inv":1}', false, 'b1'),
  bandymas.zmogus('b.narys', '{}', false, 'b1'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":3,"inv":3,"atr":3}', false, 'b2');
create function bandymas.narys(k text, pareigos text, iki date default '2099-01-01') returns void language plpgsql security definer as $$
declare i text; begin
  insert into public.crew (team_id, name, role) values ('b1', 'Bandomasis ' || k, pareigos) returning id into i;
  insert into bandymas.k values (k, i);
  insert into public.crew_docs select i, id, case when id = 'pasas' then iki else '2099-01-01' end, private.today(), 'b' from public.doc_kinds;
end $$;
select bandymas.narys('g1', 'gydytojas'), bandymas.narys('g2', 'gydytojas', private.today() - 1), bandymas.narys('s1', 'slaugytojas'), bandymas.narys('l1', 'logistas');
update public.crew set user_id = bandymas.id('b.narys') where id = bandymas.g('g2');
create function bandymas.h(kelias text) returns jsonb language sql as $$ select public.home_state('b1') #> string_to_array(kelias, '.') $$;
create function bandymas.dalys() returns text language sql as $$ select coalesce(string_agg(k, ',' order by k), '') from jsonb_object_keys(public.home_state('b1') - 'trips') k $$;

-- 1. Kiekvienas gauna tik savo modulius
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.dalys(), 'atr,days,inv,kom,mis,proj', 'matantis viska gauna penkis modulius');
select bandymas.kaip('b.kom');
select bandymas.lygu(bandymas.dalys(), 'days,kom', 'Personala matantis kitu moduliu negauna');
select bandymas.kaip('b.inv');
select bandymas.lygu(bandymas.dalys(), 'days,inv', 'Inventoriu matantis kitu moduliu negauna');
select bandymas.kaip('b.narys');
select bandymas.lygu(bandymas.dalys(), 'days,man', 'narys be teisiu mato tik savo informacija');
select bandymas.lygu(bandymas.h('man.kinds'), '["pasas"]'::jsonb, 'narys mato, kuris jo dokumentas pasibaiges');
select bandymas.lygu(bandymas.h('man.ok'), 'false'::jsonb, 'pasibaigus pasui narys vykti negali');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.home_state('b1')$$, 'denied', 'kita komanda nemato');
select bandymas.draudziama($$select public.save_home('b1', '{}', '{}')$$, 'denied', 'kita komanda nekeicia');
select bandymas.draudziama('select * from public.home_layouts', 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.draudziama($$select private.home_stock('b1')$$, 'permission denied', 'modulio dalis tiesiogiai nekvieciama');

-- 2. Personalas be misijos: galintys vykti pagal standartine sudeti
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.h('kom') - 'lack', '{"all": 4, "ok": 3, "soon": 0, "need": 3, "have": 2}'::jsonb, 'be misijos skaiciuojami galintys vykti');
select bandymas.lygu(bandymas.h('kom.lack'), '[{"n": 1, "role": "gydytojas"}]'::jsonb, 'truksta gydytojo');
select bandymas.lygu(bandymas.h('mis'), '{"active": 0}'::jsonb, 'misiju nera');

-- 3. Misija: parinkti zmones, darbai, isvykimas
insert into bandymas.k select 'p', public.create_mission('b1', 'pratybos', 'B pratybos', 'Šalis', '', current_date, '');
select bandymas.lygu(bandymas.h('mis.name') #>> '{}', 'B pratybos', 'rodomos pratybos, kol misijos nera');
insert into bandymas.k select 'm', public.create_mission('b1', 'misija', 'B misija', 'Šalis', '', current_date - 3, '');
select bandymas.lygu(bandymas.h('mis.name') #>> '{}', 'B misija', 'misija svarbesne uz pratybas');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 1, "slaugytojas": 1}, "extra": [{"name": "Stebėtojas", "n": 1}]}');
select public.set_answer(bandymas.g('m'), 1, bandymas.g(k), 'gali') from unnest(array['g1', 's1']) k;
select public.team_pick(bandymas.g('m'), 1, 0, jsonb_build_array(jsonb_build_object('crew', bandymas.g('g1'), 'post', 'gydytojas')));
select bandymas.lygu(bandymas.h('kom') - 'lack', '{"all": 4, "ok": 3, "soon": 0, "need": 3, "have": 1, "silent": 2, "unfit": 0}'::jsonb, 'misijai skaiciuojami parinkti ir neatsake');
select bandymas.lygu(bandymas.h('kom.lack'), '[{"n": 1, "role": "slaugytojas"}, {"n": 1, "name": "Stebėtojas"}]'::jsonb, 'truksta slaugytojo ir stebetojo');
reset role;
update public.crew_docs set valid_until = private.today() - 1 where crew_id = bandymas.g('g1') and kind = 'pasas';
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.h('kom.unfit'), '1'::jsonb, 'parinktas, kurio pasas pasibaige, matomas');
reset role;
insert into public.trip_tasks (mission_id, no, area, name, state) select bandymas.g('m'), 1, 'docs', 'B darbas ' || s, s from unnest(array['todo', 'done', 'skip']) s;
insert into public.trip_legs (mission_id, no, what, way, origin, target, depart_at, depart_tz, arrive_tz) values (bandymas.g('m'), 1, 'both', 'bus', 'A', 'B', '2099-03-01 08:00+00', 'Europe/Vilnius', 'Europe/Vilnius');
select bandymas.kaip('b.visi');
select bandymas.lygu(jsonb_build_array(bandymas.h('mis.tasks'), bandymas.h('mis.done')), '[2, 1]'::jsonb, 'nereikalingi darbai neskaiciuojami');
select bandymas.lygu((bandymas.h('mis.depart') #>> '{}')::timestamptz, '2099-03-01 08:00+00'::timestamptz, 'isvykimo laikas is keliones');
select bandymas.lygu(bandymas.h('mis.active'), '2'::jsonb, 'nebaigtos misijos ir pratybos');
select bandymas.kaip('b.kom');
select bandymas.lygu(bandymas.h('kom') ?| array['silent', 'unfit'], false, 'misijos nematantis jos skaiciu negauna');
select bandymas.lygu(bandymas.dalys(), 'days,kom', 'misijos nematantis jos pavadinimo negauna');

-- 4. Inventorius
reset role;
insert into public.inv_setup (team_id, data) values ('b1', '{"owners": ["B"], "warn": 30}');
insert into public.inv_products (id, team_id, lt, pack, controlled) values ('b-p1', 'b1', 'Tvarstis', 10, false), ('b-p2', 'b1', 'Vaistas', null, true);
insert into public.inv_boxes (id, team_id, code, checked_at) values ('b-d1', 'b1', 'B1', now()), ('b-d2', 'b1', 'B2', null);
insert into public.inv_lots (team_id, product_id, box_id, qty, pack, owner, expires) values
  ('b1', 'b-p1', 'b-d1', 2, true, 'B', private.today() + 10), ('b1', 'b-p1', 'b-d2', 5, false, 'B', private.today() - 1), ('b1', 'b-p1', 'b-d2', 0, false, 'B', private.today() - 1), ('b1', 'b-p2', 'b-d1', 1, false, 'B', private.today() - 1);
insert into public.inv_norms values ('b-d1', 'b-p1', 20, false), ('b-d2', 'b-p1', 1, true), ('b-d1', 'b-p2', 5, false);
insert into public.inv_ships (team_id, name) values ('b1', 'B siunta');
select bandymas.kaip('b.inv');
select bandymas.lygu(bandymas.h('inv'), '{"warn": 30, "boxes": 2, "checked": 1, "ships": 1, "expired": 1, "soon": 1, "short": 1, "hidden": true}'::jsonb, 'kontroliuojamos prekes neiskaiciuotos ir apie tai pasakoma');
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.h('inv'), '{"warn": 30, "boxes": 2, "checked": 1, "ships": 1, "expired": 2, "soon": 1, "short": 2, "hidden": false}'::jsonb, 'turintis teise mato visas');

-- Misijos kelias: etapu datos, keliones, darbai, krovinys
select public.set_mission_stage(bandymas.g('m'), 'pranesimas', 'mobilizacija');
select bandymas.lygu(array(select jsonb_object_keys(bandymas.h('mis.since')) order by 1), array['mobilizacija', 'pranesimas'], 'zinoma, kada etapas prasidejo');
select bandymas.lygu(bandymas.h('mis.areas'), '{"docs": [1, 2]}'::jsonb, 'darbai pagal sriti');
select bandymas.lygu(jsonb_build_array(bandymas.h('mis.legs'), bandymas.h('mis.came')), '[1, 0]'::jsonb, 'keliones atkarpos');
reset role;
insert into public.inv_ships (id, team_id, name, mission_id) values ('b-s', 'b1', 'B misijos siunta', bandymas.g('m'));
insert into public.inv_ship_boxes (ship_id, box_id) values ('b-s', 'b-d1'), ('b-s', 'b-d2');
insert into public.inv_moves (box_id, ship_id, action, place, by_name) values ('b-d1', 'b-s', 'received', 'B', 'b'), ('b-d2', 'b-s', 'loaded', 'B', 'b');
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.h('cargo'), '{"got": 1, "boxes": 2}'::jsonb, 'priimtos misijos dezes');
select bandymas.kaip('b.inv');
select bandymas.lygu(bandymas.h('cargo'), null::jsonb, 'misijos nematantis krovinio negauna');

-- 5. Atranka ir projektai
reset role;
insert into public.candidates (id, team_id, name, role, stage, status) values ('b-k1', 'b1', 'B kandidatas', 'logistas', 'dokumentai', 'active'), ('b-k2', 'b1', 'B baigęs', 'logistas', 'dokumentai', 'ended');
insert into public.candidate_docs (candidate_id, doc, status) values ('b-k1', 'pasas', 'sent'), ('b-k1', 'cv', 'ok'), ('b-k2', 'pasas', 'sent');
insert into public.records (coll, id, project_id, data) values
  ('plan', 'b-pl1', 'b-proj', jsonb_build_object('year', extract(year from private.today()), 'qty', 2, 'price', 100)), ('plan', 'b-pl0', 'b-proj', '{"year": 2001, "qty": 1, "price": 999}'),
  ('items', 'b-i1', 'b-proj', '{"planId": "b-pl1", "status": "Įsigyta", "qty": 1, "kits": 3, "price": 20}'), ('items', 'b-i2', 'b-proj', '{"planId": "b-pl1", "status": "Kainų apklausa", "qty": 1, "price": null, "offers": [{"price": 50}, {"price": 40}, {"price": null}]}');
select bandymas.kaip('b.visi');
select bandymas.lygu(bandymas.h('atr'), '{"active": 1, "sent": 1, "people": 1}'::jsonb, 'laukiantys kandidatu dokumentai');
select bandymas.lygu(bandymas.h('proj') - 'year', '{"plan": 200, "bought": 60, "detailed": 100, "asking": 1, "buying": 0, "done": 1}'::jsonb, 'siu metu planas ir pirkimai');

-- 6. Kiekvieno sava tvarka
select public.save_home('b1', '{inv,kom}', '{atr}');
select bandymas.lygu(bandymas.h('layout'), '{"order": ["inv", "kom"], "hidden": ["atr"], "first": "sit"}'::jsonb, 'tvarka isimenama');
select public.save_home('b1', '{kom,inv}', '{}', 'mis');
select bandymas.lygu(bandymas.h('layout'), '{"order": ["kom", "inv"], "hidden": [], "first": "mis"}'::jsonb, 'tvarka pakeiciama');
select bandymas.draudziama($$select public.save_home('b1', '{kazkas}', '{}')$$, 'bad_request', 'nezinomo modulio neissaugo');
select bandymas.draudziama($$select public.save_home('b1', '{}', '{}', 'kazkas')$$, 'bad_request', 'nezinomo vaizdo neissaugo');
select bandymas.draudziama($$select public.save_home('b1', null, '{}')$$, 'bad_request', 'tuscios tvarkos neissaugo');
select bandymas.kaip('b.kom');
select bandymas.lygu(bandymas.h('layout'), null::jsonb, 'kitam zmogui tvarka nepasikeicia');
-- 7. Diena: terminai pagal teises
create function bandymas.d(rusis text) returns jsonb language sql as $$ select coalesce(jsonb_agg(x - 'id' - 'ref' order by x ->> 'd', x ->> 'text'), '[]') from jsonb_array_elements(public.home_state('b1') #> '{days,items}') x where x ->> 'k' = rusis $$;
create function bandymas.t(p integer) returns text language sql as $$ select (public.home_state('b1') #>> '{days,today}')::date + p $$;
reset role;
insert into bandymas.k select 'dt', id from public.trip_tasks where mission_id = bandymas.g('m') and state = 'todo';
insert into public.trip_tasks (mission_id, no, area, name, due) select bandymas.g('m'), 1, 'docs', n, private.today() + s from (values ('B vakar', -1), ('B po 13', 13), ('B po 14', 14)) q(n, s);
insert into bandymas.k select 'dv', id from public.trip_tasks where name = 'B vakar';
update public.trip_legs set depart_at = (private.today() + 6 + time '00:30') at time zone 'Europe/Vilnius' where mission_id = bandymas.g('m');
update public.rotations set starts_on = private.today() + 6, ends_on = private.today() + 40 where mission_id = bandymas.g('m') and no = 1;
update public.missions set requested_at = now() where id = bandymas.g('m');
select bandymas.kaip('b.visi');
select bandymas.lygu(public.home_state('b1') #> '{days,undated}', '1'::jsonb, 'matoma, kiek darbu be termino');
select public.trip_save_task(bandymas.g('dt'), 1, jsonb_build_object('name', 'B darbas', 'state', 'todo', 'due', bandymas.t(2)));
select public.trip_save_task(bandymas.g('dt'), 2, '{"name": "B darbas", "state": "doing"}');
select bandymas.lygu(jsonb_path_query_array(bandymas.d('task'), '$[*].d'), jsonb_build_array(bandymas.t(0), bandymas.t(2), bandymas.t(13)), 'senas langas termino neistrina, 14 dienu riba');
select bandymas.lygu(bandymas.d('task') -> 0, jsonb_build_object('d', bandymas.t(0), 'k', 'task', 'no', 1, 'mod', 'mis', 'ver', 1, 'done', false, 'edit', true, 'late', bandymas.t(-1), 'text', 'B vakar', 'place', 'B misija'), 'veluojantis darbas perkeliamas i siandiena');
select bandymas.draudziama($$select public.trip_save_task(bandymas.g('dt'), 3, '{"name": "x", "state": "todo", "due": "2027-02-31"}')$$, 'bad_request', 'neteisingos datos neissaugo');
select public.home_tick(bandymas.g('dv'), 1, true);
select bandymas.lygu((bandymas.d('task') -> 0) - 'mod' - 'k' - 'no' - 'edit' - 'place', jsonb_build_object('d', bandymas.t(0), 'ver', 2, 'done', true, 'text', 'B vakar'), 'pazymetas darbas lieka matomas ir nebeveluoja');
select bandymas.draudziama($$select public.home_tick(bandymas.g('dv'), 1, false)$$, 'conflict', 'sena versija nepazymi');
select public.trip_save_task(bandymas.g('dt'), 3, '{"name": "B darbas", "state": "todo", "due": ""}');
select bandymas.lygu(jsonb_array_length(bandymas.d('task')), 2, 'terminas panaikinamas');
select bandymas.lygu(jsonb_build_array(bandymas.d('go') -> 0 -> 'd', bandymas.d('from') -> 0 -> 'd', bandymas.d('to'), bandymas.d('limit') -> 0 -> 'd'), jsonb_build_array(bandymas.t(6), bandymas.t(6), '[]'::jsonb, bandymas.t(3)), 'isvykimas pagal Lietuvos diena, rotacija ir 72 val.');
select bandymas.lygu(bandymas.d('docs'), jsonb_build_array(jsonb_build_object('d', bandymas.t(0), 'k', 'docs', 'n', 2, 'mod', 'kom', 'late', bandymas.t(-1))), 'nariu dokumentai tik skaiciumi');
select bandymas.lygu(jsonb_path_query_array(bandymas.d('lots'), '$[*].n'), '[2, 1]'::jsonb, 'baigiancios galioti prekes');
select bandymas.kaip('b.inv');
select bandymas.lygu(jsonb_path_query_array(public.home_state('b1') #> '{days,items}', '$[*].k'), '["lots", "lots"]'::jsonb, 'Inventoriu matantis kitu terminu negauna');
select bandymas.lygu(bandymas.d('lots') -> 0 -> 'n', '1'::jsonb, 'kontroliuojamos prekes neiskaiciuotos');
select bandymas.draudziama($$select public.home_tick(bandymas.g('dv'), 2, false)$$, 'mission_not_found', 'misijos nematantis darbo nepazymi');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.home_state('b1') #> '{days,items}', jsonb_build_array(jsonb_build_object('d', bandymas.t(0), 'k', 'own', 'mod', 'man', 'kind', 'pasas', 'late', bandymas.t(-1))), 'narys mato tik savo dokumentu terminus');
select bandymas.lygu(public.home_state('b1') #> '{days,undated}', '0'::jsonb, 'narys darbu skaiciaus negauna');
reset role;
insert into public.item_rights (team_id, item_id, user_id, level) select 'b1', bandymas.g('m'), bandymas.id('b.narys'), 1;
select bandymas.kaip('b.narys');
select bandymas.lygu(bandymas.d('task') -> 0 -> 'edit', 'false'::jsonb, 'tik matantis misija keisti negali');
select bandymas.draudziama($$select public.home_tick(bandymas.g('dv'), 2, false)$$, 'denied', 'tik matantis misija darbo nepazymi');
select public.save_home('b1', '{}', '{}', 'day');
select bandymas.lygu(bandymas.h('layout.first'), '"day"'::jsonb, 'Diena gali atsidaryti pirma');
select public.save_home('b1', '{man}', '{}');
select bandymas.lygu(bandymas.h('layout.first'), '"day"'::jsonb, 'senas langas pirmo vaizdo nekeicia');
-- 8. „Mano darbai“: tik tam, kas gali patikrinti
reset role;
select bandymas.zmogus('b.veda', '{"atr":2}', false, 'b1'), bandymas.zmogus('b.admin', '{"atr":3}', false, 'b1');
update public.candidate_docs set sent_at = '2026-12-20 10:00+00' where candidate_id = 'b-k1' and doc = 'pasas';
select bandymas.kaip('b.veda');
select bandymas.lygu(public.my_work('b1') #> '{atr,0}' ->> 'name', 'B kandidatas', 'vedantis mato laukianti kandidata');
select bandymas.lygu(public.my_work('b1') #> '{atr,0,docs}', '["Paso kopija"]'::jsonb, 'tik nepatikrinti dokumentai');
select bandymas.lygu((public.my_work('b1') #>> '{atr,0,since}')::timestamptz, '2026-12-20 10:00+00'::timestamptz, 'zinoma, nuo kada laukia');
select bandymas.lygu(jsonb_array_length(public.my_work('b1') -> 'atr'), 1, 'baigusio atranka kandidato nera');
select bandymas.kaip('b.admin');
select bandymas.lygu(jsonb_array_length(public.my_work('b1') -> 'atr'), 1, 'administruojantis taip pat mato');
select bandymas.kaip('b.veda', false);
select bandymas.draudziama($$select public.my_work('b1')$$, 'denied', 'be kodo is telefono nerodoma');
select bandymas.kaip('b.visi');
select bandymas.lygu(public.my_work('b1'), '{"tasks": []}'::jsonb, 'tik matantis Atranka darbu negauna');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.my_work('b1'), '{"tasks": []}'::jsonb, 'narys be teisiu darbu negauna');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.my_work('b1')$$, 'denied', 'kita komanda darbu nemato');
select bandymas.draudziama($$select private.work_selection('b1')$$, 'permission denied', 'dalis tiesiogiai nekvieciama');
reset role;
insert into public.member_forms (candidate_id, status, sent_at) values ('b-k1', 'sent', '2026-12-19 10:00+00');
update public.candidate_docs set status = 'ok' where candidate_id = 'b-k1';
select bandymas.kaip('b.veda');
select bandymas.lygu((public.my_work('b1') #> '{atr,0}') - 'id' - 'name' - 'since', '{"docs": [], "form": true}'::jsonb, 'laukia tik anketa');
reset role;
update public.member_forms set status = 'ok' where candidate_id = 'b-k1';
select bandymas.kaip('b.veda');
select bandymas.lygu(public.my_work('b1'), '{"atr": [], "tasks": []}'::jsonb, 'viska patikrinus darbu nelieka');
-- 9. „Mano užduotys“: man paskirti misijos darbai
reset role;
select bandymas.zmogus('b.vyksta', '{}', false, 'b1');
update public.crew set user_id = bandymas.id('b.vyksta') where id = bandymas.g('g1');
insert into public.trip_tasks (id, mission_id, no, area, name, due, owner_id) values ('b-u1', bandymas.g('m'), 1, 'docs', 'B mano', private.today() - 2, bandymas.g('g1')), ('b-u2', bandymas.g('m'), 1, 'docs', 'B be termino', null, bandymas.g('g1')),
  ('b-u3', bandymas.g('m'), 1, 'docs', 'B kito', null, bandymas.g('l1'));
select bandymas.kaip('b.vyksta');
select bandymas.lygu(jsonb_path_query_array(public.my_work('b1'), '$.tasks[*].name'), '["B mano", "B be termino"]'::jsonb, 'matau tik savo uzduotis, su terminu pirma');
select bandymas.lygu((public.my_work('b1') #> '{tasks,0}') - 'due', '{"id": "b-u1", "no": 1, "ver": 1, "done": false, "late": true, "name": "B mano", "mission": "B misija"}'::jsonb, 'nematant misijos nuorodos nera');
select bandymas.lygu(jsonb_path_query_array(public.home_state('b1'), '$.days.items[*].text'), '["B mano"]'::jsonb, 'Dienoje be misijos teises tik savo darbas');
select public.home_tick('b-u1', 1, true);
select bandymas.lygu(jsonb_path_query_array(public.my_work('b1'), '$.tasks[*].done'), '[false, true]'::jsonb, 'atsakingas pazymi pats, zyma matoma iki dienos pabaigos');
select bandymas.draudziama($$select public.home_tick('b-u1', 1, false)$$, 'conflict', 'sena versija savo uzduoties nepakeicia');
select bandymas.draudziama($$select public.home_tick('b-u3', 1, true)$$, 'mission_not_found', 'svetimos uzduoties nepazymi');
select bandymas.draudziama($$select public.trip_save_task('b-u2', 1, '{"name": "x", "state": "done"}')$$, 'mission_not_found', 'savo uzduoties turinio nekeicia');
reset role;
select bandymas.lygu((select count(*)::int from public.mission_log where mission_id = bandymas.g('m') and detail #>> '{trip,what}' = 'task_done' and detail #>> '{trip,name}' = 'B mano'), 1, 'pazymejimas irasomas i zurnala');
insert into public.item_rights (team_id, item_id, user_id, level) values ('b1', bandymas.g('m'), bandymas.id('b.vyksta'), 1);
select bandymas.kaip('b.vyksta');
select bandymas.lygu(public.my_work('b1') #>> '{tasks,0,ref}', bandymas.g('m'), 'matant misija yra nuoroda');
select bandymas.lygu(jsonb_path_query_array(public.home_state('b1'), '$.days.items[*] ? (@.k == "task" && @.edit == true).text'), '["B mano"]'::jsonb, 'Dienoje zymiu tik savo darba');
reset role;
update public.team_picks set state = 'out' where mission_id = bandymas.g('m') and crew_id = bandymas.g('g1');
select bandymas.kaip('b.vyksta');
select bandymas.lygu(public.my_work('b1') -> 'tasks', '[]'::jsonb, 'nebevykstanciam uzduociu nelieka');
select bandymas.draudziama($$select public.home_tick('b-u2', 1, true)$$, 'denied', 'nebevykstantis nepazymi');
-- 10. Kelios misijos: matomos visos, skaičiai pagal pasirinktą
reset role;
select bandymas.zmogus('b.dvi', '{"mis": 1, "kom": 1}', false, 'b1');
insert into public.module_items (id, team_id, module, name) values ('b-dvi', 'b1', 'mis', 'B antros'), ('b-sena', 'b1', 'mis', 'B sena'), ('b-svetima', 'lt-emt', 'mis', 'Svetima');
insert into public.missions (id, kind, country, stage, notified_on) values ('b-dvi', 'pratybos', 'X', 'mobilizacija', private.today()), ('b-sena', 'misija', 'X', 'po', private.today()), ('b-svetima', 'misija', 'X', 'mobilizacija', private.today());
select bandymas.kaip('b.dvi');
select bandymas.lygu(jsonb_path_exists(public.home_state('b1'), '$.trips[*] ? (@.id == "b-dvi" && @.stage == "mobilizacija" && @.kind == "pratybos")'), true, 'sarase matosi ir pratybos');
select bandymas.lygu(jsonb_path_exists(public.home_state('b1'), '$.trips[*] ? (@.id == "b-sena" || @.id == "b-svetima")'), false, 'pasibaigusios ir kitos komandos misijos sarase nera');
select bandymas.lygu(public.home_state('b1') #>> '{mis,id}', public.home_state('b1') #>> '{trips,0,id}', 'nepasirinkus rodoma pirma is saraso');
select bandymas.lygu(public.home_state('b1', 'b-dvi') #>> '{mis,name}', 'B antros', 'pasirinkus rodomi jos duomenys');
select bandymas.lygu(public.home_state('b1', 'b-svetima') #>> '{mis,id}', public.home_state('b1') #>> '{mis,id}', 'svetimos pasirinkti negalima');
select bandymas.lygu(public.home_state('b1', 'b-sena') #>> '{mis,id}', public.home_state('b1') #>> '{mis,id}', 'pasibaigusios pasirinkti negalima');
select bandymas.lygu(public.home_state('b1', 'b-dvi') -> 'days', public.home_state('b1') -> 'days', 'Diena rodo visu misiju terminus');
select bandymas.draudziama($$select public.home_state('lt-emt', 'b-svetima')$$, 'denied', 'kitos komandos lango negauna');
select bandymas.kaip('b.vyksta');
select bandymas.lygu(jsonb_path_exists(public.home_state('b1', 'b-dvi'), '$.trips[*] ? (@.id == "b-dvi")'), false, 'be teises misijos sarase nera');
select bandymas.lygu(public.home_state('b1', 'b-dvi') #>> '{mis,id}' is distinct from 'b-dvi', true, 'be teises misijos pasirinkti negalima');
rollback;
