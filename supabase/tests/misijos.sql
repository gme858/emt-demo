-- Misijų modulio prieigos taisyklių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/misijos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
create function bandymas.misija() returns text language sql security definer as $$ select id from public.module_items where name in ('Bandymo misija', 'Pakeista misija') $$;

insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.sys', '{}', true), bandymas.zmogus('b.adm', '{"mis":3}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'),
  bandymas.zmogus('b.nieko', '{"proj":2}'), bandymas.zmogus('b.kitas', '{"mis":3}', false, 'kita');
\set kurti 'select public.create_mission(''lt-emt'', ''misija'', '' Bandymo misija '', ''Šalis'', ''Miestas'', ''2026-12-20'', '''')'

-- 1. Kas gali sukurti
reset role; select set_config('request.jwt.claims', '', true); set local role anon;
select bandymas.draudziama(:'kurti', 'permission denied', 'neprisijunges nesukuria');
select bandymas.draudziama('select * from public.missions', 'permission denied', 'neprisijunges nemato');
select bandymas.kaip('b.mato', false); select bandymas.draudziama(:'kurti', 'denied', 'matantis nesukuria');
select bandymas.kaip('b.keicia', false); select bandymas.draudziama(:'kurti', 'denied', 'keiciantis nesukuria');
select bandymas.kaip('b.sys'); select bandymas.draudziama(:'kurti', 'denied', 'sistemos administratorius be modulio teises nesukuria');
select bandymas.kaip('b.kitas'); select bandymas.draudziama(:'kurti', 'denied', 'kitos komandos administratorius nesukuria');
select bandymas.kaip('b.adm', false); select bandymas.draudziama(:'kurti', 'denied', 'be kodo is telefono nesukuria');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.create_mission('lt-emt', 'misija', ' ', 'Šalis', '', '2026-12-20', '')$$, 'bad_mission', 'be pavadinimo nesukuria');
select bandymas.draudziama($$select public.create_mission('lt-emt', 'kita', 'x', 'Šalis', '', '2026-12-20', '')$$, 'bad_mission', 'nezinoma rusis atmetama');
select public.create_mission('lt-emt', 'misija', ' Bandymo misija ', 'Šalis', 'Miestas', '2026-12-20', '');
select bandymas.lygu((select stage || '/' || name || '/' || level from public.my_missions('lt-emt') where id = bandymas.misija()), 'pranesimas/Bandymo misija/3', 'sukurta pirmame etape');

-- 2. Kas mato
select bandymas.kaip('b.nieko', false);
select bandymas.lygu((select count(*) from public.my_missions('lt-emt')), 0::bigint, 'be Misiju teises nemato');
select bandymas.lygu((select count(*) from public.missions) + (select count(*) from public.mission_log), 0::bigint, 'be Misiju teises nemato ir lenteliu');
select bandymas.kaip('b.kitas');
select bandymas.lygu((select count(*) from public.missions) + (select count(*) from public.my_missions('lt-emt')), 0::bigint, 'kita komanda nemato');
select bandymas.kaip('b.mato', false);
select bandymas.lygu((select count(*) from public.missions where id = bandymas.misija()), 1::bigint, 'matantis mato');
select bandymas.draudziama($$select public.set_mission_stage(bandymas.misija(), 'pranesimas', 'mobilizacija')$$, 'denied', 'matantis etapo nekeicia');
select bandymas.draudziama($$select public.edit_mission(bandymas.misija(), 1, 'x', 'y', '', '2026-12-20', '')$$, 'denied', 'matantis duomenu nekeicia');
select bandymas.draudziama($$update public.missions set stage = 'po'$$, 'permission denied', 'lentele tiesiogiai nekeiciama');
select bandymas.draudziama($$select private.mission_log(bandymas.misija(), 'stage', '{}')$$, 'permission denied', 'zurnalo tiesiogiai nepildo');

-- 3. Keitimas ir žurnalas
select bandymas.kaip('b.keicia', false);
select public.set_mission_stage(bandymas.misija(), 'pranesimas', 'mobilizacija');
select bandymas.draudziama($$select public.set_mission_stage(bandymas.misija(), 'pranesimas', 'vykimas')$$, 'conflict', 'pasenes etapas neperrasomas');
select bandymas.draudziama($$select public.set_mission_stage(bandymas.misija(), 'mobilizacija', 'nezinomas')$$, 'bad_request', 'nezinomas etapas atmetamas');
select bandymas.draudziama($$select public.edit_mission(bandymas.misija(), 1, 'x', 'y', '', '2026-12-20', '')$$, 'conflict', 'sena versija neperrasoma');
select public.edit_mission(bandymas.misija(), 2, 'Pakeista misija', 'Šalis', 'Miestas', '2026-12-20', '');
select public.edit_mission(bandymas.misija(), 3, 'Pakeista misija', 'Šalis', 'Miestas', '2026-12-20', '');
select bandymas.lygu((select version from public.missions where id = bandymas.misija()), 3, 'be pakeitimu versija nedideja');
select bandymas.lygu((select string_agg(action || ' ' || by_name, ', ' order by id) from public.mission_log where mission_id = bandymas.misija()), 'created b.adm, stage b.keicia, edited b.keicia', 'zurnale visi pakeitimai');
select bandymas.lygu((select detail from public.mission_log where action = 'edited' and mission_id = bandymas.misija()), '{"name":{"from":"Bandymo misija","to":"Pakeista misija"}}'::jsonb, 'zurnale tik pakeisti laukai');
reset role;
select bandymas.draudziama('delete from public.mission_log', 'log_locked', 'zurnalo istrinti negalima');

-- 4. Išimtis vienai misijai
select bandymas.kaip('b.adm');
select public.set_item_right(bandymas.misija(), bandymas.id('b.keicia'), 0);
select public.set_item_right(bandymas.misija(), bandymas.id('b.nieko'), 2);
select bandymas.kaip('b.keicia', false);
select bandymas.lygu((select count(*) from public.missions where id = bandymas.misija()), 0::bigint, 'isimtis paslepia misija');
select bandymas.kaip('b.nieko', false);
select public.set_mission_stage(bandymas.misija(), 'mobilizacija', 'vykimas');
select bandymas.lygu((select stage from public.missions where id = bandymas.misija()), 'vykimas', 'isimtis leidzia keisti viena misija');

-- 5. Laiko juosta ir laikrodžiai
\set laikas '{"tz":"America/Caracas","clocks":["Europe/Vilnius","Europe/Brussels"]}'
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.create_mission('lt-emt', 'misija', 'Laikas', 'Šalis', '', '2026-12-20', '', 'Nera/Tokios')$$, 'bad_zone', 'nezinoma juosta atmetama');
select public.create_mission('lt-emt', 'misija', 'Laikas', 'Šalis', '', '2026-12-20', '', 'America/Caracas') as laiko \gset
select bandymas.lygu(public.mission_poll(:'laiko') -> 'time', :'laikas'::jsonb, 'nauja misija turi juosta ir du laikrodzius');
select public.set_mission_time(:'laiko', :'laikas', 'America/Caracas', '{Europe/Vilnius,Asia/Tokyo}');
select set_config('bandymas.laiko', :'laiko', true);
select bandymas.draudziama($$select public.set_mission_time(current_setting('bandymas.laiko'), '{"tz":"America/Caracas","clocks":["Europe/Vilnius","Europe/Brussels"]}', 'Asia/Tokyo', '{}')$$, 'conflict', 'pasenes laikas neperrasomas');
select bandymas.draudziama($$select public.set_mission_time(current_setting('bandymas.laiko'), '{}', 'Asia/Tokyo', '{Nera/Tokios}')$$, 'bad_zone', 'nezinomas laikrodis atmetamas');
select bandymas.lygu((select detail from public.mission_log where mission_id = :'laiko' and action = 'edited'), '{"clocks":{"from":["Europe/Vilnius","Europe/Brussels"],"to":["Europe/Vilnius","Asia/Tokyo"]}}'::jsonb, 'laikrodziu pakeitimas zurnale');
select bandymas.kaip('b.mato', false);
select bandymas.draudziama($$select public.set_mission_time(current_setting('bandymas.laiko'), '{}', 'Asia/Tokyo', '{}')$$, 'denied', 'matantis laiko nekeicia');
rollback;
