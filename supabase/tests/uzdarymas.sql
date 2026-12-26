-- Misijos uždarymo ir archyvo bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/uzdarymas.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.narys('g1', 'B Gyd 1', 'gydytojas');
select bandymas.kaip('b.adm');
insert into bandymas.k select k, public.create_mission('lt-emt', 'misija', 'B misija ' || k, 'Šalis', '', current_date, '') from unnest(array['m', 'kita']) k;
select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'));
reset role;
create function bandymas.ver(m text default 'm') returns integer language sql security definer as $$ select version from public.missions where id = bandymas.g(m) $$;
create function bandymas.b(m text default 'm') returns jsonb language sql as $$ select public.mission_closing(bandymas.g(m)) $$;
create function bandymas.uzdaryti(m text default 'm') returns void language sql as $$ select public.close_mission(bandymas.g(m), bandymas.ver(m), 'Viskas baigta') $$;
create function bandymas.senti(dienos integer) returns void language sql security definer as $$ update public.mission_closings set ended_on = private.today() - dienos where mission_id = bandymas.g('m') $$;

-- Duomenys visose lentelėse, kurios turi užsirakinti
select bandymas.kaip('b.keicia');
select public.set_answer(bandymas.g('m'), 1, bandymas.g('g1'), 'gali');
reset role;
do $$ declare m text := bandymas.g('m'); g text := bandymas.g('g1'); a uuid := bandymas.id('b.keicia'); it text; begin
  insert into public.clinics (mission_id, code) values (m, 'BBB') on conflict do nothing;
  insert into public.clinic_staff (mission_id, user_id, role) values (m, a, 'medikas');
  insert into public.team_picks (mission_id, no, crew_id, post, by_name) values (m, 1, g, 'gydytojas', 'b');
  insert into public.trip_items (mission_id, no, name) values (m, 1, 'Striukė') returning id into it;
  insert into public.trip_packed (item_id, crew_id, has, by_name) values (it, g, true, 'b');
  insert into public.trip_tasks (mission_id, no, area, name, owner_id) values (m, 1, 'docs', 'Darbas', g);
  insert into public.mission_docs (folder_id, title) select id, 'Dokumentas' from public.mission_folders where mission_id = m limit 1;
end $$;

-- 1. Kas ir kada gali uždaryti
select bandymas.kaip('b.vad');
select bandymas.lygu((bandymas.b() ->> 'can')::boolean, true, 'vadovas gali uzdaryti');
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'not_ended', 'nebaigtos misijos neuzdaro');
select public.set_mission_stage(bandymas.g('m'), 'pranesimas', 'po');
select bandymas.lygu((bandymas.b() #>> '{open,tasks}')::int, 1, 'ispeja apie nebaigta darba');
select bandymas.lygu((bandymas.b() ->> 'archive_on')::date, private_today + 90, 'archyvas po 90 dienu') from (select (bandymas.b() ->> 'ended_on')::date private_today) t;
select bandymas.kaip('b.keicia');
select bandymas.lygu(bandymas.b() ? 'open', false, 'keiciantis patikros negauna');
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'denied', 'keiciantis neuzdaro');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'denied', 'matantis neuzdaro');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'denied', 'kita komanda neuzdaro');
select bandymas.draudziama($$select bandymas.b()$$, 'mission_not_found', 'kita komanda busenos nemato');
select bandymas.kaip('b.vad', false);
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'denied', 'be telefono kodo neuzdaro');
select bandymas.kaip('b.vad');
select bandymas.draudziama($$select public.close_mission(bandymas.g('m'), 0, '')$$, 'conflict', 'senas langas neuzdaro');

-- 2. Misijos serveris
reset role;
do $$ begin if to_regnamespace('deze') is null then
  create schema deze; create table deze.boxes (mission_id text, state text); insert into deze.boxes values (bandymas.g('m'), 'misijoje');
  create trigger closed_lock before insert on deze.boxes for each row execute function private.closed_lock('mission_id');
  insert into bandymas.k values ('deze', '1');
end if; end $$;
select bandymas.kaip('b.vad');
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'closing_at_base', 'serveryje esancios misijos neuzdaro') where bandymas.g('deze') is not null;
reset role;
update deze.boxes set state = 'grizo' where mission_id = bandymas.g('m');

-- 3. Uždarius viskas tik skaitoma
select bandymas.kaip('b.vad');
select bandymas.uzdaryti();
select bandymas.draudziama($$select bandymas.uzdaryti()$$, 'conflict', 'antra karta neuzdaro');
select bandymas.lygu((select detail #>> '{closing,note}' from public.mission_log where mission_id = bandymas.g('m') order by id desc limit 1), 'Viskas baigta', 'uzdarymas zurnale');
select bandymas.draudziama($$select public.set_mission_stage(bandymas.g('m'), 'po', 'veikla')$$, 'mission_closed', 'etapo nekeicia');
select bandymas.draudziama($$select public.edit_mission(bandymas.g('m'), bandymas.ver(), 'Kitas', 'Šalis', '', current_date, '')$$, 'mission_closed', 'pavadinimo nekeicia');
select bandymas.draudziama($$select public.save_rotation(bandymas.g('m'), null, null, null)$$, 'mission_closed', 'rotacijos neprideda');
select bandymas.draudziama($$select public.set_answer(bandymas.g('m'), 1, bandymas.g('g1'), 'negali')$$, 'mission_closed', 'atsakymo nekeicia');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), bandymas.id('b.vad'), null)$$, 'mission_closed', 'administratorius vadovo nekeicia');
reset role;
do $$ declare t text; n integer := 0; begin
  for t in select c.relname from pg_catalog.pg_trigger g join pg_catalog.pg_class c on c.oid = g.tgrelid where g.tgname = 'closed_lock' and c.relnamespace = 'public'::regnamespace loop
    execute format('select count(*) from public.%I', t) into n; continue when n = 0;
    begin
      execute format('update public.%I x set %I = x.%2$I where %s', t, (select attname from pg_attribute where attrelid = ('public.' || t)::regclass and attnum = 1),
        case t when 'module_items' then 'id = bandymas.g(''m'')' when 'missions' then 'id = bandymas.g(''m'')' when 'trip_packed' then 'true' when 'mission_docs' then 'true' when 'mission_doc_files' then 'true' else 'mission_id = bandymas.g(''m'')' end);
      get diagnostics n = row_count;
      if n > 0 then raise exception 'NEPAVYKO: lentele % neuzrakinta', t; end if;
    exception when others then
      if sqlerrm <> 'mission_closed' then raise; end if;
      raise notice 'gerai: uzrakinta lentele %', t;
    end;
  end loop;
end $$;
-- Nauja lentelė su misijos numeriu turi būti arba užrakinta, arba sąmoningai palikta šiame sąraše
select bandymas.lygu((select string_agg(c.table_name, ',' order by c.table_name) from information_schema.columns c join information_schema.tables b using (table_schema, table_name)
  where c.table_schema = 'public' and c.column_name = 'mission_id' and b.table_type = 'BASE TABLE' and not exists (select 1 from pg_catalog.pg_trigger g where g.tgname = 'closed_lock' and g.tgrelid = ('public.' || c.table_name)::regclass)),
  'clinic_log,folder_log,inv_ships,mission_closings,mission_log', 'visos misijos lenteles uzrakintos');
select bandymas.draudziama($$insert into deze.boxes (mission_id, state) values (bandymas.g('m'), 'ruosiama')$$, 'mission_closed', 'uzdarytos misijos serveriui neperduoda') where bandymas.g('deze') is not null;
select bandymas.kaip('b.vad');
select public.set_mission_stage(bandymas.g('kita'), 'pranesimas', 'mobilizacija');
select bandymas.lygu((select stage from public.my_missions('lt-emt') where id = bandymas.g('kita')), 'mobilizacija', 'kita misija keiciama kaip iprasta');
select bandymas.lygu((select count(*) from public.my_missions('lt-emt') where id = bandymas.g('m')), 1::bigint, 'uzdaryta misija tebematoma');

-- 4. Pašalinus žmogaus paskyrą, uždarytos misijos užraktas netrukdo
reset role;
delete from auth.users where id = bandymas.id('b.keicia');
select bandymas.lygu(bandymas.id('b.keicia'), null::uuid, 'paskyra pasalinama');

-- 5. Archyvas: tik būsena, duomenys lieka
select bandymas.kaip('b.mato');
create function bandymas.ar() returns text language sql as $$ select public.mission_closings('lt-emt') #>> array[bandymas.g('m'), 'archived'] $$;
select bandymas.lygu(bandymas.ar(), 'false', 'uzdaryta diena dar ne archyve');
select bandymas.senti(89); select bandymas.lygu(bandymas.ar(), 'false', '89 dienos dar ne archyve');
select bandymas.senti(90); select bandymas.lygu(bandymas.ar(), 'true', '90 dienu jau archyve');
select bandymas.senti(300); select bandymas.lygu(bandymas.b() ->> 'archive_on', (bandymas.b() ->> 'closed_at')::timestamptz::date::text, 'velai uzdaryta archyvuojama is karto');
select bandymas.lygu((select count(*) > 0 from public.mission_log where mission_id = bandymas.g('m')), true, 'archyvo zurnalas matomas');
select bandymas.kaip('b.kitas');
select bandymas.lygu(public.mission_closings('lt-emt'), '{}'::jsonb, 'kita komanda archyvo nemato');

-- 6. Atidarymas
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.reopen_mission(bandymas.g('m'), 'Reikia')$$, 'denied', 'matantis neatidaro');
select bandymas.kaip('b.vad');
select bandymas.draudziama($$select public.reopen_mission(bandymas.g('m'), ' ')$$, 'need_reason', 'be priezasties neatidaro');
select public.reopen_mission(bandymas.g('m'), 'Trūksta ataskaitos');
select bandymas.draudziama($$select public.reopen_mission(bandymas.g('m'), 'Dar')$$, 'conflict', 'atidarytos antra karta neatidaro');
select bandymas.lygu((select detail #>> '{closing,what}' from public.mission_log where mission_id = bandymas.g('m') order by id desc limit 1), 'reopened', 'atidarymas zurnale');
select public.set_mission_stage(bandymas.g('m'), 'po', 'grizimas');
select bandymas.lygu(bandymas.b() ->> 'closed_at', null, 'atidaryta vel keiciama');
reset role;
select bandymas.lygu(has_function_privilege('anon', 'public.close_mission(text,integer,text)', 'execute'), false, 'neprisijunges neuzdaro');
select bandymas.lygu(has_table_privilege('authenticated', 'public.mission_closings', 'select'), false, 'lentele tiesiogiai neskaitoma');
rollback;
