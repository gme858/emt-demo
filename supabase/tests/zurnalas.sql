-- Vartotojų veiksmų žurnalo bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/zurnalas.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
-- Tampa nurodytu žmogumi: kodas = ar įvestas kodas iš telefono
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
create function bandymas.pakeista(sakinys text) returns integer language plpgsql as $$ declare n integer; begin execute sakinys; get diagnostics n = row_count; return n; end $$;

update public.team_people set sys = false where true;
select bandymas.zmogus('z.adminas', '{}', true), bandymas.zmogus('z.adminas2', '{}', true), bandymas.zmogus('z.misijos', '{"mis": 3, "kom": 3}'), bandymas.zmogus('z.kitas', '{}');
insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('z.svetimas', '{}', true, 'kita');
-- Naujausi žurnalo įrašai, kuriuos mato prisijungęs administratorius
create function bandymas.sar(sritis text default null, kas text default null, komanda text default 'lt-emt') returns jsonb language sql as $$ select public.audit_list(komanda, sritis, kas, null, null, null) -> 'rows' $$;
create function bandymas.veiksmai(sritis text, kas text default null, komanda text default 'lt-emt') returns text language sql as $$
  select string_agg(x ->> 'action', ',' order by n) from jsonb_array_elements(bandymas.sar(sritis, kas, komanda)) with ordinality q(x, n) $$;

-- ============ Prisijungimai ============
insert into auth.sessions (id, user_id, created_at, updated_at, ip, user_agent) values ('00000000-0000-0000-0000-0000000000a1', bandymas.id('z.misijos'), now(), now(), '192.0.2.7', 'Bandomoji naršyklė');
insert into auth.mfa_factors (id, user_id, factor_type, status, created_at, updated_at) values ('00000000-0000-0000-0000-0000000000b1', bandymas.id('z.misijos'), 'totp', 'unverified', now(), now());
insert into auth.mfa_challenges (id, factor_id, created_at, ip_address) values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', now(), '192.0.2.7'), ('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000b1', now(), '192.0.2.7');
update auth.mfa_challenges set verified_at = now() where id = '00000000-0000-0000-0000-0000000000c2';
update auth.mfa_factors set status = 'verified' where id = '00000000-0000-0000-0000-0000000000b1';
update auth.users set encrypted_password = 'x' where id = bandymas.id('z.misijos');
update auth.users set updated_at = now() where id = bandymas.id('z.misijos');
delete from auth.sessions where id = '00000000-0000-0000-0000-0000000000a1';
delete from auth.mfa_factors where id = '00000000-0000-0000-0000-0000000000b1';
select bandymas.kaip('z.adminas');
select bandymas.lygu(bandymas.veiksmai('login', 'z.misijos'), 'phone_off,logout,password,phone_on,code_ok,code_asked,login', 'prisijungimas, telefono kodas, slaptazodis ir atsijungimas irasomi, pavykes kodas nekartojamas');
select bandymas.lygu(bandymas.sar('login', 'z.misijos') -> 6 -> 'detail', '{"ip": "192.0.2.7", "device": "Bandomoji naršyklė"}'::jsonb, 'matyti is kur jungtasi');
select bandymas.lygu(bandymas.sar('login', 'z.misijos')::text like '%challenge%', false, 'vidiniai numeriai nerodomi');

-- ============ Neteisingas slaptažodis ============
reset role;
select set_config('request.jwt.claims', '{"role": "anon"}', true), set_config('request.headers', '{"cf-connecting-ip": "198.51.100.9", "x-forwarded-for": "203.0.113.1, 198.51.100.9", "user-agent": "Kita naršyklė"}', true);
set local role anon;
select bandymas.draudziama('select * from public.action_log', 'permission denied', 'neprisijunges zurnalo nemato');
select bandymas.draudziama('select public.audit_list(''lt-emt'', null, null, null, null, null)', 'permission denied', 'neprisijunges zurnalo neatsidaro');
select public.login_failed(' Z.Misijos ') from generate_series(1, 25);
select public.login_failed('mano-slaptazodis-ne-tame-lauke') from generate_series(1, 70);
select bandymas.kaip('z.adminas');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.sar('login', 'z.misijos')) x where x ->> 'action' = 'login_failed'), 20, 'vienam zmogui irasoma iki 20 bandymu per valanda');
select bandymas.lygu(bandymas.sar('login', 'z.misijos') -> 0 -> 'detail', '{"ip": "198.51.100.9", "limit": true, "device": "Kita naršyklė"}'::jsonb, 'paskutinis pazymimas, adreso suklastoti antraste negalima');
-- Tokie bandymai komandos neturi, todėl, kai komandų kelios, juos mato tik platformos administratorius
reset role; insert into public.platform_admins (user_id) select user_id from public.members where username = 'z.adminas'; select bandymas.kaip('z.adminas');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.sar('login')) x where x ->> 'action' = 'login_failed' and x ->> 'by' = ''), 60, 'nezinomu vardu bandymai ribojami');
select bandymas.lygu(bandymas.sar()::text like '%mano-slaptazodis%', false, 'neteisingai ivestas vardas neirasomas');

-- ============ Modulių veiksmai ============
select bandymas.kaip('z.misijos');
create temp table t as select public.create_mission('lt-emt', 'pratybos', 'Žurnalo pratybos', 'Lietuva', '', '2026-12-20', '', 'Europe/Vilnius') m;
grant select on t to public;
select public.save_member('lt-emt', null, 'Pramanytas Narys', 'gydytojas', true);
reset role; create temp table n as select id from public.crew where name = 'Pramanytas Narys'; grant select on n to public;
select bandymas.kaip('z.misijos');
select public.set_answer((select m from t), 1, (select id from n), 'gali');
select public.set_answer((select m from t), 1, (select id from n), 'gali');
select public.set_answer((select m from t), 1, (select id from n), 'negali');
select public.set_answer((select m from t), 1, (select id from n), null);
select public.save_stock('lt-emt', null, 'iranga', 'Pramanytas daiktas', true, 'slapta pastaba');
reset role;
select bandymas.lygu((select string_agg(action || ':' || (detail ->> 'op') || coalesce(detail ->> 'fields', ''), ' ' order by id) from public.action_log where module = 'mis' and by_name = 'z.misijos'),
  'answer:insert answer:update["answer"] answer:delete stock:insert', 'atsakymai ir iranga irasomi, nepakeistas atsakymas nekartojamas');
select bandymas.lygu((select bool_and(item_id = (select m from t) and team_id = 'lt-emt') from public.action_log where action = 'answer'), true, 'nurodyta misija');
select bandymas.lygu((select count(*) from public.action_log where detail::text like '%slapta%' or detail::text like '%Pramanytas%'), 0::bigint, 'reiksmes i zurnala nepatenka');
select bandymas.lygu((select by_user from public.crew_log order by id desc limit 1), bandymas.id('z.misijos'), 'Personalo zurnale matyti paskyra');
-- Priežiūra ir sinchronizavimas be žmogaus nerašomi
select set_config('request.jwt.claims', '{}', true);
insert into public.stock_checks (team_id, area, name, changed_by) values ('lt-emt', 'iranga', 'Be žmogaus', '');
select bandymas.lygu((select count(*) from public.action_log where action = 'stock'), 1::bigint, 'be prisijungusio zmogaus nerasoma');

select bandymas.kaip('z.adminas');
select bandymas.lygu(bandymas.sar('mis')::text like '%Žurnalo pratybos%', false, 'administratorius be misiju teises pavadinimo nemato');
select bandymas.lygu(bandymas.sar('kom')::text like '%Pramanytas%', false, 'administratorius be Personalo teises vardo nemato');
select bandymas.lygu((select count(*) > 0 from jsonb_array_elements(bandymas.sar('mis')) x where x ->> 'action' = 'created' and x ->> 'by' = 'z.misijos'), true, 'bet mato, kas ir ka dare');
select public.set_right('lt-emt', bandymas.id('z.adminas'), 'mis', 1);
select bandymas.lygu(bandymas.sar('mis')::text like '%Žurnalo pratybos%', true, 'gaves teise pavadinima mato');
select bandymas.lygu(bandymas.veiksmai('teises', 'z.adminas') like 'right%', true, 'teisiu keitimas tame paciame sarase');

-- ============ Filtrai ir puslapiai ============
reset role;
insert into public.audit_log (team_id, at, by_name, target_name, action) select 'lt-emt', now() - n * interval '1 minute', 'z.senas', '', 'crew_setup' from generate_series(1, 150) n;
select bandymas.kaip('z.adminas');
create temp table visi as select x, n from jsonb_array_elements(public.audit_export('lt-emt', null, null, null, null, null)) with ordinality q(x, n);
select bandymas.lygu((select count(*) from visi) > 100, true, 'kopijoje yra visi irasai');
create temp table lapai as with recursive l(rows, k) as (select public.audit_list('lt-emt', null, null, null, null, null) -> 'rows', 1
  union all select public.audit_list('lt-emt', null, null, null, null, rows -> -1) -> 'rows', k + 1 from l where jsonb_array_length(rows) = 100) select x, k, n from l, jsonb_array_elements(rows) with ordinality q(x, n);
-- audit_export pats pridėjo vieną naują įrašą
select bandymas.lygu((select array_agg(x ->> 'src' || (x ->> 'id') order by k, n) from lapai where x ->> 'action' <> 'log_export'), (select array_agg(x ->> 'src' || (x ->> 'id') order by n) from visi), 'versdami puslapius gauname tuos pacius irasus be pasikartojimu');
select bandymas.lygu(bandymas.veiksmai('login', 'z.adminas') like '%log_export%', true, 'kopijos atsisiuntimas irasomas');
select bandymas.lygu(jsonb_array_length(public.audit_list('lt-emt', null, null, '2099-01-01', null, null) -> 'rows'), 0, 'filtras nuo datos');
select bandymas.lygu(jsonb_array_length(public.audit_list('lt-emt', null, null, null, '2001-01-01', null) -> 'rows'), 0, 'filtras iki datos');

-- ============ Kas gali matyti ============
select bandymas.kaip('z.adminas', false);
select bandymas.draudziama('select bandymas.sar()', 'denied', 'be kodo is telefono zurnalo nemato');
select bandymas.kaip('z.misijos');
select bandymas.draudziama('select bandymas.sar()', 'denied', 'modulio administratorius viso zurnalo nemato');
select bandymas.draudziama('select public.audit_export(''lt-emt'', null, null, null, null, null)', 'denied', 'ir neatsisiuncia');
select bandymas.kaip('z.svetimas');
select bandymas.draudziama('select bandymas.sar()', 'denied', 'kitos komandos administratorius nemato');
select bandymas.lygu(bandymas.sar(null, null, 'kita')::text like '%z.misijos%', false, 'savo zurnale svetimu zmoniu nemato');

-- ============ Užraktas ============
reset role;
select bandymas.lygu(private.logs_unlocked(), '{}'::text[], 'visi zurnalai uzrakinti');
do $$ declare n text; begin
  foreach n in array array['action_log', 'audit_log', 'mission_log', 'clinic_log', 'folder_log', 'crew_log', 'candidate_log', 'inv_log', 'history'] loop
    perform bandymas.draudziama(format('truncate public.%I cascade', n), 'log_locked', n || ' istustinti negalima');
  end loop; end $$;
select bandymas.draudziama('delete from public.action_log', 'log_locked', 'prisijungimu istrinti negalima');
select bandymas.draudziama($$update public.action_log set by_name = 'x'$$, 'log_locked', 'prisijungimu pakeisti negalima');
insert into public.records (project_id, coll, id, data) values ('lt-nor', 'plan', 'zurn-1', '{"name":"x"}');
select bandymas.draudziama('delete from public.history', 'log_locked', 'biudzeto istorijos istrinti negalima');
insert into public.inv_log (team_id, by_name, action) values ('lt-emt', 'x', 'setup');
select bandymas.draudziama($$update public.inv_log set by_name = 'y'$$, 'log_locked', 'inventoriaus zurnalo pakeisti negalima');
alter table public.crew_log disable trigger crew_log_locked;
select bandymas.lygu(private.logs_unlocked(), '{crew_log}'::text[], 'isjungtas uzraktas pastebimas');

-- Ištrynus paskyrą, įrašai lieka
delete from auth.users where id = bandymas.id('z.misijos');
select bandymas.lygu((select count(*) > 20 from public.action_log where by_name = 'z.misijos'), true, 'istrynus paskyra zurnalas lieka');
rollback;
