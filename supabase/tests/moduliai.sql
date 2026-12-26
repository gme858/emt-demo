-- Modulių jungiklių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/moduliai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.sys', '{"mis":3,"kom":3,"inv":3,"atr":3,"kvs":1,"svk":1}', true), bandymas.zmogus('b.adm', '{"mis":3,"kom":3,"inv":3,"atr":3}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.narys'),
  bandymas.zmogus('b.kand'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":2}', true, 'kita');
-- Vien projekto išimtis, be modulio teisės
create function bandymas.jungti(m text, ij boolean, komanda text default 'lt-emt') returns void language sql as $$ select public.set_module(komanda, m, ij) $$;
create function bandymas.lygis(m text) returns integer language sql as $$ select (public.my_access() #>> array['teams', '0', 'levels', m])::int $$;
create function bandymas.isjungta() returns text language sql as $$ select coalesce((select string_agg(x, ',' order by x) from jsonb_array_elements_text(public.my_access() #> '{teams,0,off}') x), '') $$;
create function bandymas.eile(m text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.module_state('lt-emt') -> 'list') x where x ->> 'id' = m $$;

select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
insert into bandymas.k select 'kand', public.save_candidate('lt-emt', null, null, '{"name": "B Kandidatas", "data": {}}');
insert into bandymas.k select 'raktas', public.invite_candidate(bandymas.g('kand'));
reset role;
create table if not exists public.demo_aplinka (x int);
insert into bandymas.k values ('c1', gen_random_uuid()::text), ('t1', 'b-uzduotis');
insert into public.crew (id, team_id, name, role, user_id) values (bandymas.g('c1'), 'lt-emt', 'B Narys', 'gydytojas', bandymas.id('b.narys'));
insert into public.crew_docs select bandymas.g('c1'), id, '2099-01-01', private.today(), 'b' from public.doc_kinds;
insert into public.team_sheets (mission_id, no) values (bandymas.g('m'), 1) on conflict do nothing;
insert into public.team_picks (mission_id, no, crew_id, post, state, by_name) values (bandymas.g('m'), 1, bandymas.g('c1'), 'gydytojas', 'confirmed', 'b');
insert into public.trip_tasks (id, mission_id, no, area, name, owner_id) values (bandymas.g('t1'), bandymas.g('m'), 1, 'arrival', 'B darbas', bandymas.g('c1'));
insert into public.item_rights select 'lt-emt', bandymas.id('b.kand'), bandymas.g('m'), 1;
update public.mission_folders set base = 1 where mission_id = bandymas.g('m') and parent_id is null and not strict;

-- 1. Kas gali jungti
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select bandymas.jungti('inv', false)$$, 'denied', 'modulio administratorius nejungia');
select bandymas.draudziama($$select public.module_state('lt-emt')$$, 'denied', 'modulio administratorius saraso nemato');
select bandymas.draudziama($$select * from public.team_modules_off$$, 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.kaip('b.sys', false);
select bandymas.draudziama($$select bandymas.jungti('inv', false)$$, 'denied', 'be kodo is telefono nejungia');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select bandymas.jungti('inv', false)$$, 'denied', 'kitos komandos administratorius nejungia');
select bandymas.kaip('b.sys');
select bandymas.draudziama($$select bandymas.jungti('svk', false)$$, 'bad_request', 'vien teise esanti dalis nejungiama');
select bandymas.draudziama($$select bandymas.jungti('nera', false)$$, 'bad_request', 'nezinomas modulis');
select bandymas.lygu(bandymas.isjungta(), '', 'pradzioje viskas ijungta');
select bandymas.lygu(jsonb_array_length(public.module_state('lt-emt') -> 'list'), 10, 'sarase tik jungiami moduliai');
select bandymas.lygu((bandymas.eile('atr') ->> 'use')::int >= 1, true, 'matyti, kiek kandidatu vyksta atranka');

-- 2. Inventorius: uzdaromas visiems, duomenys ir teises lieka
select bandymas.jungti('inv', false);
select bandymas.lygu(bandymas.isjungta(), 'inv,kvs', 'kartu uzdaromi kontroliuojami vaistai');
select bandymas.lygu(bandymas.lygis('inv') + bandymas.lygis('kvs'), 0, 'lygis nulinis ir sistemos administratoriui');
select bandymas.lygu(bandymas.eile('inv') ->> 'by', 'b.sys', 'matyti, kas isjunge');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.inv_state('lt-emt')$$, 'denied', 'inventorius neatiduodamas');
select bandymas.draudziama($$select public.inv_save_box('lt-emt', null, null, '{"code":"X"}')$$, 'denied', 'inventorius nekeiciamas');
select bandymas.lygu(public.trip_state(bandymas.g('m')) -> 'ships', '[]', 'misijoje kroviniu nebera');
reset role;
select bandymas.lygu((select level::int from public.rights where user_id = bandymas.id('b.adm') and module = 'inv'), 3, 'teise issaugota');
select bandymas.lygu((select count(*)::int from public.audit_log where action = 'module' and module = 'inv' and detail ->> 'to' = 'false' and by_name = 'b.sys'), 1, 'irasyta zurnale');
select bandymas.kaip('b.kitas');
select bandymas.lygu(bandymas.isjungta(), '', 'kitai komandai niekas nepasikeite');
select bandymas.kaip('b.sys');
select bandymas.jungti('inv', false); select bandymas.jungti('inv', true);
select bandymas.lygu(bandymas.lygis('inv'), 3, 'ijungus teise grizta');
reset role;
select bandymas.lygu((select count(*)::int from public.audit_log where action = 'module' and module = 'inv' and team_id = 'lt-emt' and at = now()), 2, 'pakartotinis spaudimas zurnalo nepildo');

-- 3. Misijos dalys
select bandymas.kaip('b.adm');
select public.clinic_open(bandymas.g('m'), 'BBB', bandymas.id('b.mato'));
select bandymas.kaip('b.sys'); select bandymas.jungti('kli', false); select bandymas.jungti('vyk', false); select bandymas.jungti('dok', false);
select bandymas.lygu(bandymas.isjungta(), 'dok,kli,vyk', 'isjungtos trys dalys');
select bandymas.kaip('b.adm');
select bandymas.lygu(bandymas.lygis('mis'), 3, 'pacios Misijos veikia');
select bandymas.lygu((select count(*)::int from public.my_missions('lt-emt') where id = bandymas.g('m')), 1, 'misija matoma');
select bandymas.draudziama($$select public.clinic_state(bandymas.g('m'))$$, 'module_off', 'klinika uzdaryta');
select bandymas.draudziama($$select public.clinic_history(bandymas.g('m'))$$, 'module_off', 'klinikos zurnalas uzdarytas');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.g('m'), bandymas.id('b.sys'), null, 'medikas')$$, 'module_off', 'klinikos pareigos nekeiciamos');
select bandymas.draudziama($$select public.trip_state(bandymas.g('m'))$$, 'module_off', 'vykimas uzdarytas');
select bandymas.draudziama($$select public.trip_add(bandymas.g('m'), 1, 'docs', '{a}')$$, 'module_off', 'vykimas nekeiciamas');
select bandymas.draudziama($$select public.folder_state(bandymas.g('m'))$$, 'module_off', 'aplankai uzdaryti');
select bandymas.draudziama($$select public.folder_save(bandymas.g('m'), null, null, null, 'X', '{}')$$, 'module_off', 'aplankai nekeiciami');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.clinic_urgent(bandymas.g('m'), gen_random_uuid())$$, 'denied', 'klinikos vadovas nebedirba');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.folder_missions(), '[]', 'narys aplanku nebemato');
select bandymas.lygu(coalesce(public.my_work('lt-emt') -> 'tasks', '[]'), '[]', 'nario uzduociu nebera');
select bandymas.draudziama($$select public.home_tick(bandymas.g('t1'), 1, true)$$, '', 'narys uzduoties nepazymi');
select bandymas.lygu(public.my_trips(), '[]', 'narys savo keliones nebemato');
select bandymas.kaip('b.sys'); select bandymas.jungti('kli', true); select bandymas.jungti('vyk', true); select bandymas.jungti('dok', true);
select bandymas.kaip('b.adm');
select bandymas.lygu(public.clinic_state(bandymas.g('m')) ->> 'open', 'true', 'ijungus klinika tokia pati');
select bandymas.kaip('b.narys');
select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') -> 'tasks'), 1, 'ijungus nario uzduotis grizo');
select bandymas.lygu(jsonb_array_length(public.folder_missions()), 1, 'ijungus nario aplankai grizo');
select bandymas.lygu(jsonb_array_length(public.my_trips()), 1, 'ijungus nario kelione grizo');

-- 4. Visos Misijos, taip pat vien misijos isimti turinciam
select bandymas.kaip('b.kand', false);
select bandymas.lygu((select count(*)::int from public.missions), 1, 'su isimtimi misija matoma');
select bandymas.kaip('b.sys'); select bandymas.jungti('kli', false); select bandymas.jungti('mis', false);
select bandymas.lygu(bandymas.isjungta(), 'dok,kli,mis,vyk', 'su Misijomis isjungiamos visos dalys');
select bandymas.draudziama($$select bandymas.jungti('kli', true)$$, 'module_needs', 'dalis be Misiju neijungiama');
select bandymas.draudziama($$select public.set_mission_lead(bandymas.g('m'), null, null)$$, 'denied', 'sistemos administratorius vadovo nekeicia');
select bandymas.kaip('b.kand', false);
select bandymas.lygu((select count(*)::int from public.missions), 0, 'isimtis uzrakto neapeina');
select bandymas.lygu((select count(*)::int from public.mission_log), 0, 'misijos zurnalas uzdarytas');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.create_mission('lt-emt', 'misija', 'X', 'Y', '', current_date, '')$$, 'denied', 'nauja misija nekuriama');
select bandymas.lygu(public.home_state('lt-emt') ? 'mis', false, 'pradzios lange Misiju nera');
select bandymas.kaip('b.sys'); select bandymas.jungti('mis', true);
select bandymas.lygu(bandymas.isjungta(), 'kli', 'atskirai isjungta dalis lieka isjungta');
select bandymas.jungti('kli', true);

-- 5. Personalas reikalingas Misijoms ir Atrankai
select bandymas.draudziama($$select bandymas.jungti('kom', false)$$, 'module_needed', 'Personalas neisjungiamas, kol jo reikia');
reset role;
update public.candidates set user_id = bandymas.id('b.kand') where id = bandymas.g('kand');
select bandymas.kaip('b.kand', false);
select bandymas.lygu(public.my_selection() ->> 'name', 'B Kandidatas', 'kandidatas mato savo puslapi');
select bandymas.kaip('b.sys'); select bandymas.jungti('atr', false);
select bandymas.draudziama($$select bandymas.jungti('kom', false)$$, 'module_needed', 'Personalo dar reikia Misijoms');
select bandymas.kaip('b.kand', false);
select bandymas.lygu(public.my_selection(), null, 'kandidato puslapis uzdarytas');
select bandymas.draudziama($$select public.my_form()$$, '', 'kandidato anketa uzdaryta');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.selection_list('lt-emt')$$, 'denied', 'atrankos sarasas uzdarytas');
reset role;
update public.candidates set user_id = null where id = bandymas.g('kand');
select bandymas.draudziama($$select public.join_info(encode(sha256(convert_to(bandymas.g('raktas'), 'UTF8')), 'hex'))$$, 'module_off', 'kandidato nuoroda neveikia');
select bandymas.draudziama(format($$select public.store_form(%L, 0, '{}', '', '', false)$$, bandymas.id('b.kand')), 'denied', 'anketa neissaugoma');
select bandymas.kaip('b.sys'); select bandymas.jungti('mis', false); select bandymas.jungti('kom', false);
select bandymas.lygu(bandymas.isjungta(), 'atr,dok,kli,kom,mis,svk,vyk', 'be Personalo neveikia ir sveikatos duomenys');
select bandymas.draudziama($$select bandymas.jungti('mis', true)$$, 'module_needs', 'Misijos be Personalo neijungiamos');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.my_badge(false), null, 'nario pazymejimas uzdarytas');
select bandymas.lygu(public.home_state('lt-emt') ? 'man', false, 'nario dokumentu pradzios lange nera');
-- Kas administravo tik isjungtus modulius, zmoniu saraso nebemato
reset role;
update public.team_modules_off set off = true where team_id = 'lt-emt'; insert into public.team_modules_off (team_id, module) values ('lt-emt', 'proj'), ('lt-emt', 'inv') on conflict (team_id, module) do update set off = true;
select bandymas.kaip('b.adm');
select bandymas.lygu((select count(*)::int from public.team_people), 0, 'zmoniu sarasas uzdarytas');
select bandymas.lygu((select count(*)::int from public.records), 0, 'biudzetas uzdarytas');

-- 5b. Kol serveris ruosiamas arba misija jame, Misiju, Klinikos ir Personalo isjungti negalima, kitas dalis galima. Grazinus vel galima
reset role;
update public.team_modules_off set off = false where team_id = 'lt-emt';
create schema if not exists deze; create table if not exists deze.boxes (mission_id text, state text);
insert into deze.boxes (mission_id, state) values (bandymas.g('m'), 'ruosiama');
select bandymas.kaip('b.sys');
select bandymas.lygu(public.module_state('lt-emt') ->> 'at_base', 'true', 'langas zino, kad serveris susietas');
select bandymas.draudziama($$select bandymas.jungti('mis', false)$$, 'module_at_base', 'ruosiant serveri Misijos neisjungiamos');
select bandymas.draudziama($$select bandymas.jungti('kli', false)$$, 'module_at_base', 'ruosiant serveri Klinika neisjungiama');
select bandymas.jungti('inv', false);
select bandymas.lygu(bandymas.isjungta(), 'inv,kvs', 'nesusije moduliai jungiami ir ruosiant serveri');
reset role; update deze.boxes set state = 'misijoje' where mission_id = bandymas.g('m');
select bandymas.kaip('b.sys');
select bandymas.draudziama($$select bandymas.jungti('mis', false)$$, 'module_at_base', 'misijai esant serveryje Misijos neisjungiamos');
reset role; update deze.boxes set state = 'grizo' where mission_id = bandymas.g('m');
select bandymas.kaip('b.sys'); select bandymas.jungti('kli', false);
select bandymas.lygu(bandymas.isjungta(), 'inv,kli,kvs', 'grazinus misija vel galima isjungti');

-- 6. Kiekviena funkcija, kuri skaito ar keicia atskirai isjungiamos misijos dalies lenteles, turi tikrinti jungikli
reset role;
select bandymas.lygu((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p,
    (values ('public\.(clinics|clinic_visits|clinic_staff|clinic_log)\M', '(clinic_role|clinic_take)', '{}'::text[]),
      -- komandos sudarymas tik ziuri, ar atkarpa jau isvyko
      ('public\.trip_', '(trip_edit|my_task)', '{team_state,team_undepart}'),
      ('public\.(mission_folders|mission_docs|mission_doc_files|folder_rights|folder_log)\M', '(folder_level|folder_manage|doc_edit)', '{}')) r(tables, gate, skip)
  where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute') and p.prosrc ~ r.tables and p.prosrc !~ r.gate and p.prosrc !~ '(need_part|mission_on|module_on)\(' and p.proname <> all (r.skip) and p.proname <> 'module_state'), null, 'visos daliu funkcijos tikrina jungikli');
rollback;
