-- Kitų komandų aplinkos: pagalba 24 val., kūrimas, užšaldymas, visų išjungimas. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/aplinkos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end, 'amr', case when kodas then json_build_array(json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)) end)::text, true);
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
select bandymas.zmogus('b.plat', '{}', true), bandymas.zmogus('b.ieva', '{}', true), bandymas.zmogus('b.lina', '{"proj":1}');
insert into public.platform_admins (user_id) values (bandymas.id('b.plat'));
insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('k.adm', '{"mis":3,"kom":3,"atr":3,"inv":3,"proj":3}', true, 'kita'), bandymas.zmogus('k.antras', '{}', true, 'kita'), bandymas.zmogus('k.narys', '{"mis":1}', false, 'kita'), bandymas.zmogus('k.isjungtas', '{}', false, 'kita');
update public.team_people set active = false where user_id = bandymas.id('k.isjungtas');
insert into public.module_items (id, team_id, module, name) values ('kitas-proj', 'kita', 'proj', 'Kitos komandos projektas');
insert into public.records (project_id, coll, id, data) values ('kitas-proj', 'plan', 'kitos-1', '{"name":"kitos"}');
create temp table z (k text primary key, v text); grant all on z to public;
create function bandymas.z(kas text) returns text language sql as $$ select v from z where k = kas $$;

-- 1. Kas gali tvarkyti aplinkas
select bandymas.kaip('b.ieva');
select bandymas.lygu(public.my_access() ->> 'platform', 'false', 'komandos administratorius nera platformos administratorius');
select bandymas.draudziama('select public.env_list()', 'denied', 'komandos administratorius aplinku nemato');
select bandymas.draudziama($$select public.help_start('kita', 'Reikia pagalbos')$$, 'denied', 'komandos administratorius kitai komandai prieigos negauna');
select bandymas.draudziama($$select public.env_create('Nauja', 'NEW', null, null)$$, 'denied', 'komandos administratorius aplinkos nekuria');
select bandymas.draudziama($$select public.env_set_state('kita', 'active', 'frozen')$$, 'denied', 'komandos administratorius aplinkos neuzsaldo');
select bandymas.draudziama($$select public.bulk_off('lt-emt', false)$$, 'denied', 'komandos administratorius visu neisjungia');
select bandymas.lygu(public.env_due(), '[]'::jsonb, 'komandos administratorius priminimu negauna');
select bandymas.draudziama('insert into public.platform_admins (user_id) values (auth.uid())', 'permission denied', 'platformos administratoriumi per puslapi netampama');
select bandymas.draudziama('select * from public.team_help', 'permission denied', 'pagalbos lentele tiesiogiai neskaitoma');
select bandymas.kaip('b.plat', false);
select bandymas.draudziama('select public.env_list()', 'denied', 'be kodo is telefono aplinku nemato');
select bandymas.lygu(public.my_access() ->> 'need_code', 'true', 'platformos administratoriui kodas butinas');
select bandymas.kaip('b.plat');
select set_config('request.jwt.claims', (current_setting('request.jwt.claims')::jsonb || jsonb_build_object('amr', jsonb_build_array(jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint - 3600))))::text, true);
select bandymas.draudziama($$select public.help_start('kita', 'Reikia pagalbos')$$, 'fresh_code', 'pagalbai reikia ka tik ivesto kodo');
select bandymas.draudziama($$select public.bulk_off('kita', false)$$, 'fresh_code', 'visu isjungimui reikia ka tik ivesto kodo');

-- 2. Pagalba kitai komandai
select bandymas.kaip('b.plat');
select bandymas.lygu(jsonb_array_length(public.env_list()), (select count(*)::int from (select 1 from public.env_list() e, jsonb_array_elements(e)) q), 'platformos administratorius mato visas aplinkas');
select bandymas.lygu(public.am_sys('kita'), false, 'be pagalbos kitos komandos netvarko');
select bandymas.draudziama($$select public.help_start('kita', ' x ')$$, 'bad_reason', 'priezastis butina');
select bandymas.draudziama($$select public.help_start('nera', 'Reikia pagalbos')$$, 'not_found', 'nesamai komandai nepadeda');
select bandymas.draudziama($$select public.help_start('lt-emt', 'Reikia pagalbos')$$, 'own_team', 'savo komandai pagalbos nereikia');
insert into z select 'h1', public.help_start('kita', 'Prasė pagalbos');
select bandymas.draudziama($$select public.help_start('kita', 'Prasė pagalbos')$$, 'exists', 'antros pagalbos tuo pat metu neatidaro');
select bandymas.lygu(public.my_access() #>> '{teams,0,id}', 'lt-emt', 'sava komanda lieka pirma');
select bandymas.lygu(jsonb_array_length(public.my_access() -> 'teams'), 1, 'padedama komanda tarp savu neatsiranda');
select bandymas.lygu(public.my_access() #>> '{helping,0,id}', 'kita', 'padedama komanda matoma atskirai');
select bandymas.lygu(((public.my_access() #>> '{helping,0,until}')::timestamptz - now()), interval '24 hours', 'pagalba galioja 24 val.');
select bandymas.lygu(public.am_sys('kita'), true, 'padedantis tvarko paskyras');
select bandymas.lygu((select count(*) from public.team_people where team_id = 'kita'), 4::bigint, 'padedantis mato zmones');
select bandymas.lygu((select count(*) from public.rights where team_id = 'kita'), 6::bigint, 'padedantis mato teises');
select bandymas.lygu((select count(*) from public.records where project_id = 'kitas-proj'), 0::bigint, 'padedantis projekto nemato');
select bandymas.lygu((select count(*) from public.project_board where team_id = 'kita'), 0::bigint, 'padedantis projekto eigos nemato');
select bandymas.lygu((select count(*) from public.my_missions('kita')), 0::bigint, 'padedantis misiju nemato');
select bandymas.draudziama($$select public.create_mission('kita','pratybos','X','X','',current_date,'')$$, 'denied', 'padedantis misijos nekuria');
select bandymas.draudziama($$select public.audit_export('kita',null,null,null,null,null)$$, 'denied', 'padedantis zurnalo neissiuncia');
select bandymas.draudziama($$select public.set_right('kita', auth.uid(), 'mis', 3)$$, 'not_found', 'padedantis sau teisiu nesuteikia');
select bandymas.draudziama($$select public.set_sys('kita', auth.uid(), true)$$, 'not_found', 'padedantis saves nuolatiniu administratoriumi nepadaro');
select bandymas.draudziama($$select public.set_item_right('kitas-proj', bandymas.id('k.narys'), 2)$$, 'denied', 'padedantis isimciu neskiria');
select public.set_right('kita', bandymas.id('k.narys'), 'mis', 2);
select public.set_person('kita', bandymas.id('k.narys'), 'Kitas Vardas', '');
select public.set_active('kita', bandymas.id('k.narys'), false);
select public.set_active('kita', bandymas.id('k.narys'), true);
select public.set_sys('kita', bandymas.id('k.narys'), true);
select public.set_sys('kita', bandymas.id('k.narys'), false);
select bandymas.lygu((select bool_and((r -> 'detail' ->> 'help')::boolean) from jsonb_array_elements(public.audit_list('kita', null, 'b.plat', null, null, null) -> 'rows') r where r ->> 'action' not in ('help_start')), true, 'kiekvienas padedanciojo veiksmas pazymetas');
select bandymas.kaip('k.adm');
select bandymas.lygu((select count(*) from public.notices), 7::bigint, 'apie pradzia ir kiekviena veiksma pranesta');
select bandymas.lygu(public.team_helpers('kita') #>> '{0,reason}', 'Prasė pagalbos', 'komandos administratorius mato, kas ir kodel padeda');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.audit_list('kita', null, 'b.plat', null, null, null) -> 'rows')), 7::bigint, 'visi veiksmai komandos zurnale');
select bandymas.kaip('k.narys');
select bandymas.lygu((select count(*) from public.notices), 1::bigint, 'nariui pranesta tik apie jo paties paskyrima administratoriumi');
select bandymas.draudziama(format('select public.help_end(%s)', bandymas.z('h1')), 'denied', 'narys pagalbos nenutraukia');
select bandymas.kaip('b.ieva');
select bandymas.draudziama(format('select public.help_end(%s)', bandymas.z('h1')), 'denied', 'kitos komandos administratorius pagalbos nenutraukia');
select bandymas.draudziama($$select public.team_helpers('kita')$$, 'denied', 'svetimos komandos pagalbos nemato');
select bandymas.kaip('k.adm');
select public.help_end(bandymas.z('h1')::bigint);
select bandymas.kaip('b.plat');
select bandymas.lygu(public.am_sys('kita'), false, 'nutraukus prieiga dingsta iskart');
select bandymas.lygu((select count(*) from public.team_people where team_id = 'kita'), 0::bigint, 'nutraukus zmoniu nebemato');
select bandymas.lygu((select count(*) from public.notices), 1::bigint, 'padedanciajam pranesta, kad nutraukta');
select bandymas.lygu(public.my_access() -> 'helping', '[]'::jsonb, 'nutraukta pagalba neberodoma');
insert into z select 'h2', public.help_start('kita', 'Antra karta');
reset role; update public.team_help set until = now() where id = bandymas.z('h2')::bigint;
select bandymas.kaip('b.plat');
select bandymas.lygu(public.am_sys('kita'), false, 'po 24 val. prieiga baigiasi pati');
select bandymas.draudziama($$select public.set_right('kita', bandymas.id('k.narys'), 'mis', 1)$$, 'denied', 'po 24 val. teisiu nekeicia');
insert into z select 'h3', public.help_start('kita', 'Trecia karta');
reset role; delete from public.platform_admins; select bandymas.kaip('b.plat');
select bandymas.lygu(public.am_sys('kita'), false, 'atemus platformos lygi pagalba baigiasi');
reset role; insert into public.platform_admins (user_id) values (bandymas.id('b.plat'));

-- 3. Nezinomo vardo bandymas prisijungti
select public.login_failed('b.nera-tokio');
select bandymas.kaip('k.adm');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.audit_list('kita', null, null, null, null, null) -> 'rows') r where r ->> 'action' = 'login_failed'), 0::bigint, 'svetimu bandymu prisijungti komanda nemato');
select bandymas.kaip('b.plat');
select bandymas.lygu((select count(*) > 0 from jsonb_array_elements(public.audit_list('lt-emt', null, null, null, null, null) -> 'rows') r where r ->> 'action' = 'login_failed'), true, 'platformos administratorius juos mato');

-- 4. Nauja aplinka
select bandymas.draudziama($$select public.env_create('ab', 'DEMT', null, null)$$, 'bad_env_name', 'per trumpas pavadinimas');
select bandymas.draudziama($$select public.env_create('KITA  komanda', 'DEMT', null, null)$$, 'env_taken', 'toks pavadinimas jau yra');
select bandymas.draudziama($$select public.env_create('Bandomoji EMT', 'D"x', null, null)$$, 'bad_short', 'netinkamas trumpinys');
select bandymas.draudziama($$select public.env_create('Bandomoji EMT', 'DEMT', null, -1)$$, 'bad_keep', 'netinkamas saugojimo terminas');
insert into z select 'e', public.env_create(' Bandomoji   EMT ', 'demt', (now() at time zone 'Europe/Vilnius')::date, 24);
select bandymas.lygu((select public.my_access() #>> '{helping,1,id}'), bandymas.z('e'), 'sukurus iskart padedama naujai komandai');
select bandymas.lygu(public.am_sys(bandymas.z('e')), true, 'galima kviesti pirmaji administratoriu');
reset role;
select bandymas.zmogus('d.adm', '{"mis":3,"kom":3,"atr":3,"inv":3}', true, bandymas.z('e'));
select bandymas.lygu((select list::text ~ 'LEMT|GMPT|short' from public.folder_templates where team_id = bandymas.z('e')), false, 'aplanku sablone kitos komandos pavadinimo nera');
select bandymas.kaip('d.adm');
insert into z select 'm', public.create_mission(bandymas.z('e'), 'pratybos', 'Uebung', 'X', '', current_date, '');
select bandymas.lygu((select count(*) > 0 from jsonb_array_elements(public.folder_state(bandymas.z('m')) -> 'folders')), true, 'naujos komandos misija gauna aplankus');
select public.save_candidate(bandymas.z('e'), null, null, '{"name":"Hans Bandomasis","role":"gydytojas","data":{}}');
select bandymas.lygu((select public.inv_save_box(bandymas.z('e'), null, null, '{"code":"D1","lt":"D"}') is not null), true, 'inventorius veikia');
select bandymas.lygu(public.my_access() #>> '{teams,0,name}', 'Bandomoji EMT', 'pavadinimas sutvarkytas');
select bandymas.lygu(jsonb_array_length(public.my_access() -> 'teams'), 1, 'naujas administratorius mato tik savo komanda');

-- 5. Uzsaldymas
select bandymas.kaip('b.plat');
select bandymas.draudziama($$select public.env_set_state('kita', 'frozen', 'active')$$, 'conflict', 'pasenes langas busenos nekeicia');
select bandymas.draudziama($$select public.env_set_state('kita', 'active', 'x')$$, 'bad_request', 'nezinoma busena');
select public.env_set_state(bandymas.z('e'), 'active', 'frozen');
select bandymas.kaip('d.adm');
select bandymas.lygu(public.my_access() #>> '{teams,0,state}', 'frozen', 'langas zino, kad uzsaldyta');
select bandymas.lygu((select count(*) from public.my_missions(bandymas.z('e'))), 1::bigint, 'uzsaldyta misija matoma');
select bandymas.draudziama($$select public.set_mission_stage(bandymas.z('m'), 'pranesimas', 'veikla')$$, 'team_frozen', 'misijos etapo nekeicia');
select bandymas.draudziama($$select public.create_mission(bandymas.z('e'), 'pratybos', 'Uebung 2', 'X', '', current_date, '')$$, 'team_frozen', 'misijos nekuria');
select bandymas.draudziama($$select public.folder_save(bandymas.z('m'), null, null, null, 'Naujas', '{}')$$, 'team_frozen', 'aplanko nekuria');
select bandymas.draudziama($$select public.save_candidate(bandymas.z('e'), null, null, '{"name":"Kitas","role":"gydytojas","data":{}}')$$, 'team_frozen', 'kandidato nekuria');
select bandymas.draudziama($$select public.inv_save_box(bandymas.z('e'), null, null, '{"code":"D2","lt":"D"}')$$, 'team_frozen', 'inventoriaus nekeicia');
select bandymas.draudziama($$select public.set_person(bandymas.z('e'), auth.uid(), 'Naujas', '')$$, 'team_frozen', 'zmogaus duomenu nekeicia');
select bandymas.kaip('b.plat');
select bandymas.draudziama($$select public.set_right(bandymas.z('e'), bandymas.id('d.adm'), 'mis', 1)$$, 'team_frozen', 'padedantis teisiu nekeicia');
reset role;
select bandymas.draudziama($$insert into public.invites (username, name, team_id, sys, must_change) values ('d.naujas', 'x', bandymas.z('e'), false, true)$$, 'team_frozen', 'naujas zmogus nekvieciamas');
select bandymas.draudziama($$delete from auth.users where id = bandymas.id('d.adm')$$, 'team_frozen', 'paskyra neistrinama');
select bandymas.lygu(cardinality(array(select unnest(private.lock_teams()) except select unnest(array['setup_codes','teams','modules','mission_stages','crew_roles','clinic_field_defs','demo_aplinka','module_switches','user_look']))), 0, 'visos lenteles su komandos duomenimis uzrakintos');
select bandymas.kaip('k.adm');
select bandymas.lygu(bandymas.pakeista($$update public.records set data = '{"name":"y"}' where id = 'kitos-1'$$), 1, 'kitos komandos dirba toliau');
select bandymas.kaip('b.plat');
select public.env_set_state('kita', 'active', 'archived');
select bandymas.lygu((select r ->> 'contract' from jsonb_array_elements(public.env_list()) r where r ->> 'id' = 'kita'), (now() at time zone 'Europe/Vilnius')::date::text, 'archyvuojant irasoma sutarties pabaiga');
select bandymas.kaip('k.adm');
select bandymas.lygu((select count(*) from public.records where id = 'kitos-1'), 1::bigint, 'archyvuotos aplinkos irasai matomi');
select bandymas.draudziama($$update public.records set data = '{"name":"z"}' where id = 'kitos-1'$$, 'team_frozen', 'archyvuotos aplinkos irasai nekeiciami');
select bandymas.draudziama($$delete from public.records where id = 'kitos-1'$$, 'team_frozen', 'archyvuotos aplinkos irasai netrinami');
select bandymas.kaip('b.plat');
select public.env_set_state('kita', 'archived', 'active');
select bandymas.kaip('k.adm');
select bandymas.lygu(bandymas.pakeista($$update public.records set data = '{"name":"z"}' where id = 'kitos-1'$$), 1, 'vel atidarius galima keisti');

-- 6. Saugojimo terminas
select bandymas.kaip('b.plat');
select bandymas.lygu(public.env_due(), '[]'::jsonb, 'terminas dar nesuejo');
select public.env_save('kita', 'Kita komanda', (now() - interval '3 years')::date, 24);
select bandymas.lygu(public.env_due() #>> '{0,id}', 'kita', 'suejus terminui primenama');
select bandymas.lygu(jsonb_array_length(public.env_due()), 1, 'primenama tik viena');
select public.env_save('kita', 'Kita komanda', null, null, '{"legal":" VšĮ Bandomoji ","code":""}');
select bandymas.lygu((select r -> 'org' from jsonb_array_elements(public.env_list()) r where r ->> 'id' = 'kita'), '{"legal":"VšĮ Bandomoji"}'::jsonb, 'organizacijos kortele issaugota be tusciu lauku');
select bandymas.draudziama($$select public.env_save('kita', 'Kita komanda', null, null, '{"legal":{"x":1}}')$$, 'bad_request', 'netinkama kortele nepriimama');
select bandymas.draudziama($$select public.env_save('kita', 'Bandomoji EMT', null, null)$$, 'env_taken', 'pavadinimai nesikartoja');

-- 7. Visu isjungimas
select public.env_set_state('kita', 'active', 'frozen');
select bandymas.lygu(public.bulk_off('kita', true), 1, 'isjungiami visi, isskyrus administratorius');
select bandymas.lygu(public.bulk_off('kita', false), 2, 'isjungiami ir administratoriai');
select bandymas.draudziama($$select public.bulk_off('kita', false)$$, 'nobody', 'nebera ko isjungti');
select bandymas.kaip('k.adm');
select bandymas.lygu(public.my_access() -> 'teams', '[]'::jsonb, 'isjungtas nieko nemato');
select bandymas.lygu((select count(*) from public.records), 0::bigint, 'isjungtas irasu nemato');
select bandymas.kaip('b.plat');
insert into z select 'b', r #>> '{bulk,id}' from jsonb_array_elements(public.env_list()) r where r ->> 'id' = 'kita';
select bandymas.lygu(public.bulk_undo(bandymas.z('b')::bigint), 2, 'atsaukus ijungiami tik to veiksmo isjungti');
select bandymas.draudziama(format('select public.bulk_undo(%s)', bandymas.z('b')), 'conflict', 'antra karta neatsaukiama');
select bandymas.lygu((select (r ->> 'off')::int from jsonb_array_elements(public.env_list()) r where r ->> 'id' = 'kita'), 2, 'anksciau isjungti lieka isjungti');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select public.set_active('kita', bandymas.id('k.narys'), true)$$, 'team_frozen', 'uzsaldytoje aplinkoje prieigos neijungia');
select bandymas.kaip('b.plat');
select bandymas.lygu(public.bulk_off('lt-emt', false) > 0, true, 'savo komandoje isjungia kitus');
select bandymas.lygu(public.my_access() #>> '{teams,0,id}', 'lt-emt', 'pats lieka ijungtas');
-- Misija misijos serveryje: aplinkos užšaldyti neleidžiama, kad duomenys iš serverio ir misijos grąžinimas nesustotų
reset role;
update public.team_envs set state = 'active' where team_id = 'kita';
insert into public.module_items (id, team_id, module, name) values ('b-serveris', 'kita', 'mis', 'Serverio misija');
insert into public.missions (id, kind, country, notified_on) values ('b-serveris', 'misija', 'Turkija', current_date);
do $$ begin
  if to_regclass('deze.boxes') is not null then
    execute $q$insert into deze.boxes (name, team_id, mission_id, code_hash, made_by, state) values ('b', 'kita', 'b-serveris', 'b-kodas', 'b', 'misijoje')$q$;
    perform bandymas.kaip('b.plat');
    perform bandymas.draudziama($q$select public.env_set_state('kita', 'active', 'frozen')$q$, 'env_at_base', 'kol misija serveryje, neuzsaldoma');
    perform bandymas.draudziama($q$select public.env_set_state('kita', 'active', 'archived')$q$, 'env_at_base', 'kol misija serveryje, nearchyvuojama');
    reset role;
    execute $q$update deze.boxes set state = 'grizo', back_at = now() where code_hash = 'b-kodas'$q$;
    perform bandymas.kaip('b.plat');
    perform public.env_set_state('kita', 'active', 'frozen');
    reset role;
    perform bandymas.lygu(private.env_state('kita'), 'frozen', 'grazinus misija uzsaldoma');
  end if;
end $$;
rollback;
