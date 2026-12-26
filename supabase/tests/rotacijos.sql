-- Misijos vadovo ir išvykusios rotacijos užrakto bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/rotacijos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.narys('g1', 'B Gyd 1', 'gydytojas'), bandymas.narys('g2', 'B Gyd 2', 'gydytojas', 'lt-emt', false), bandymas.narys('s1', 'B Sl 1', 'slaugytojas', 'lt-emt', true, '{gydytojas}'), bandymas.narys('l1', 'B Log 1', 'logistas'), bandymas.narys('sv', 'B Svetimas', 'gydytojas', 'kita');
select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
insert into bandymas.k select 'p', public.create_mission('lt-emt', 'pratybos', 'B pratybos', 'Šalis', '', current_date, '');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 1, "slaugytojas": 1}, "extra": [{"name": "Stebėtojas", "n": 1}]}');
create function bandymas.v(m text default 'm', n integer default 1) returns integer language sql as $$ select (r ->> 'version')::int from jsonb_array_elements(public.team_state(bandymas.g(m)) -> 'rotations') r where (r ->> 'no')::int = n $$;
create function bandymas.r(m text default 'm', n integer default 1) returns jsonb language sql as $$ select r from jsonb_array_elements(public.team_state(bandymas.g(m)) -> 'rotations') r where (r ->> 'no')::int = n $$;
create function bandymas.rink(k text, o text, m text default 'm') returns void language sql as $$ select public.team_pick(bandymas.g(m), 1, bandymas.v(m), jsonb_build_array(jsonb_build_object('crew', bandymas.g(k), 'post', o))) $$;

reset role;
create function bandymas.siulo(k text, rusis text, o text default '', w text default 'Reikia žmogaus', n integer default 1) returns text language sql as $$ select public.team_change(bandymas.g('m'), n, bandymas.v('m', n), rusis, bandymas.g(k), o, w) $$;
create function bandymas.vyksta(k text, n integer default 1) returns boolean language sql security definer as $$ select exists (select 1 from private.trip_people(bandymas.g('m'), n) where id = bandymas.g(k)) $$;
create function bandymas.prasymas() returns bigint language sql as $$ select max((h ->> 'id')::bigint) from jsonb_array_elements(bandymas.r() -> 'changes') h $$;

-- 1. Misijos vadovas
select bandymas.kaip('b.keicia');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'))$$, 'denied', 'keiciantis vadovo neskiria');
select bandymas.lygu(public.mission_brief(bandymas.g('m')) ? 'people', false, 'keiciantis zmoniu saraso negauna');
select bandymas.kaip('b.adm');
select bandymas.lygu((select string_agg(p ->> 'name', ',' order by p ->> 'name') from jsonb_array_elements(public.mission_brief(bandymas.g('m')) -> 'people') p where p ->> 'name' like 'b.%'), 'b.adm,b.keicia,b.vad', 'vadovu gali buti tik keiciantys misija');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.mato'))$$, 'lead_rights', 'matancio vadovu nepaskiria');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.kitas'))$$, 'lead_rights', 'svetimo vadovu nepaskiria');
select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'));
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.adm'))$$, 'conflict', 'senas langas vadovo neperraso');
select bandymas.lygu(public.mission_brief(bandymas.g('m')) ->> 'lead', 'b.vad', 'vadovas irasytas');
select bandymas.lygu((select detail #>> '{lead,to}' from public.mission_log where mission_id = bandymas.g('m') order by id desc limit 1), 'b.vad', 'vadovo skyrimas zurnale');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.mission_brief(bandymas.g('m'))$$, 'mission_not_found', 'kita komanda santraukos nemato');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), bandymas.id('b.vad'), null)$$, 'denied', 'kita komanda vadovo nekeicia');

-- 2. Išvykimas užrakina tik tą rotaciją
select bandymas.kaip('b.keicia');
select public.set_answer(bandymas.g('m'), n, bandymas.g(k), 'gali') from unnest(array['g1', 'g2', 's1', 'l1']) k, generate_series(1, 2) n;
select public.save_rotation(bandymas.g('m'), null, null, null) where (select count(*) from jsonb_array_elements(public.team_state(bandymas.g('m')) -> 'rotations')) < 2;
select bandymas.rink('g1', 'gydytojas'); select bandymas.rink('s1', 'slaugytojas');
select bandymas.draudziama($$select bandymas.siulo('l1', 'add', 'x:Stebėtojas')$$, 'conflict', 'neisvykusiai rotacijai papildymo nereikia');
select public.team_submit(bandymas.g('m'), 1, bandymas.v()); select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', 'V-1', current_date, '', '');
select public.team_depart(bandymas.g('m'), 1, bandymas.v());
select bandymas.lygu(bandymas.r() ->> 'gone' is not null, true, 'rotacija isvyko');
select bandymas.draudziama($$select public.team_depart(bandymas.g('m'), 1, bandymas.v())$$, 'rotation_gone', 'antra karta neisvyksta');
select bandymas.draudziama($$select public.team_reopen(bandymas.g('m'), 1, bandymas.v())$$, 'rotation_gone', 'isvykusios sudeties neatrakina');
select bandymas.draudziama($$select public.team_undepart(bandymas.g('m'), 1, bandymas.v())$$, 'only_lead', 'uzrakto nuima tik vadovas');
select public.team_pick(bandymas.g('m'), 2, bandymas.v('m', 2), jsonb_build_array(jsonb_build_object('crew', bandymas.g('l1'), 'post', 'x:Stebėtojas')));
select bandymas.lygu(jsonb_array_length(bandymas.r('m', 2) -> 'picks'), 1, 'antra rotacija toliau formuojama');

-- 3. Prašymas ir vadovo leidimas
select bandymas.draudziama($$select bandymas.siulo('l1', 'add', 'x:Stebėtojas', ' ')$$, 'need_reason', 'be priezasties nekeicia');
select bandymas.draudziama($$select bandymas.siulo('l1', 'add', 'gydytojas')$$, 'wrong_post', 'i netinkamas pareigas neprideda');
select bandymas.draudziama($$select bandymas.siulo('g1', 'add', 'gydytojas')$$, 'already_in', 'vykstancio antra karta neprideda');
select bandymas.draudziama($$select bandymas.siulo('g2', 'add', 'gydytojas')$$, 'team_docs', 'be dokumentu neprideda');
select bandymas.draudziama($$select bandymas.siulo('sv', 'add', 'gydytojas')$$, 'member_not_found', 'svetimo neprideda');
select bandymas.lygu(bandymas.siulo('l1', 'add', 'x:Stebėtojas'), 'asked', 'keiciancio pakeitimas laukia leidimo');
select bandymas.lygu(bandymas.vyksta('l1'), false, 'be leidimo nevyksta');
select bandymas.draudziama($$select bandymas.siulo('l1', 'add', 'x:Stebėtojas')$$, 'already_asked', 'dukart neprasoma');
select bandymas.draudziama($$select public.team_decide(bandymas.prasymas(), bandymas.v(), true)$$, 'only_lead', 'pats sau neleidzia');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.team_decide(bandymas.prasymas(), bandymas.v(), true)$$, 'only_lead', 'administratorius uz vadova neleidzia');
select bandymas.draudziama($$select public.team_decide(bandymas.prasymas(), bandymas.v(), false)$$, 'only_lead', 'svetimo prasymo neatmeta');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(bandymas.r() ? 'changes', false, 'matantis pakeitimu nemato');
select bandymas.lygu((public.mission_brief(bandymas.g('m')) #>> '{rotations,0,asks}')::int, 1, 'santraukoje matyti laukiantis prasymas');
select bandymas.kaip('b.vad', false);
select bandymas.draudziama($$select public.team_decide(1, 0, true)$$, 'denied', 'vadovas be telefono kodo neleidzia');
select bandymas.kaip('b.vad');
select bandymas.draudziama($$select public.team_decide(bandymas.prasymas(), 0, true)$$, 'conflict', 'senas langas neleidzia');
select public.team_decide(bandymas.prasymas(), bandymas.v(), true);
select bandymas.lygu(bandymas.vyksta('l1'), true, 'leidus vyksta');
select bandymas.lygu(jsonb_array_length(bandymas.r() -> 'list') || (bandymas.r() ->> 'approved_no'), '2V-1', 'pasirasyta sudetis nepakeista');
select bandymas.draudziama($$select public.team_decide(bandymas.prasymas(), bandymas.v(), false)$$, 'conflict', 'antra karta nesprendziama');
select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('l1'), 'confirmed');
select bandymas.draudziama($$select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('l1'), 'declined')$$, 'rotation_gone', 'patvirtinusio atsakymo nekeicia');
select bandymas.lygu(bandymas.siulo('g1', 'remove'), 'done', 'vadovo pakeitimas iskart');
select bandymas.lygu(bandymas.vyksta('g1'), false, 'isbrauktas nebevyksta');
select bandymas.lygu(bandymas.siulo('g1', 'add', 'gydytojas'), 'done', 'grazinamas i sarasa');
select bandymas.lygu(bandymas.vyksta('g1'), true, 'grazintas vyksta');
select bandymas.lygu((select count(*) from public.mission_log where mission_id = bandymas.g('m') and detail::text ~ 'B Gyd|B Log'), 0::bigint, 'zurnale nariu vardu nera');
select bandymas.kaip('b.keicia');
select bandymas.siulo('s1', 'remove');
select public.team_decide(bandymas.prasymas(), bandymas.v(), false);
select bandymas.lygu(bandymas.r() #>> '{changes,-1,state}', 'refused', 'prases gali atsiimti');

-- 4. Atšaukimas ir kelionės atkarpa
select bandymas.kaip('b.vad');
select public.team_undepart(bandymas.g('m'), 1, bandymas.v());
select bandymas.lygu(bandymas.r() ->> 'gone', null, 'vadovas uzrakta nuima');
select bandymas.lygu(bandymas.r('m', 2) ->> 'gone', null, 'antra rotacija dar neuzrakinta');
reset role;
insert into public.trip_legs (mission_id, no, origin, target, what, way, depart_tz, arrive_tz, left_at) select bandymas.g('m'), 2, 'A', 'B', 'cargo', 'truck', 'Europe/Vilnius', 'Europe/Vilnius', null;
update public.trip_legs set left_at = now() where mission_id = bandymas.g('m');
select bandymas.kaip('b.vad');
select bandymas.lygu(bandymas.r('m', 2) ->> 'gone', null, 'isvykes krovinys zmoniu neuzrakina');
reset role;
insert into public.trip_legs (mission_id, no, origin, target, what, way, depart_tz, arrive_tz) select bandymas.g('m'), 2, 'A', 'B', 'both', 'bus', 'Europe/Vilnius', 'Europe/Vilnius';
update public.trip_legs set left_at = now() where mission_id = bandymas.g('m') and what = 'both';
select bandymas.kaip('b.vad');
select bandymas.lygu(bandymas.r('m', 2) ->> 'gone' is not null, true, 'atkarpai isvykus rotacija uzsirakina');
select bandymas.draudziama($$select public.team_undepart(bandymas.g('m'), 2, bandymas.v('m', 2))$$, 'leg_gone', 'isvykus atkarpai uzrakto nenuima');
reset role; update public.trip_legs set left_at = null where mission_id = bandymas.g('m'); select bandymas.kaip('b.vad');
select bandymas.lygu(bandymas.r('m', 2) ->> 'gone' is not null, true, 'atsaukus zyma uzraktas lieka');
select bandymas.draudziama('select * from public.team_changes', 'permission denied', 'lentele tiesiogiai neskaitoma');
rollback;
