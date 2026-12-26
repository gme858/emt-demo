-- Misijos aplankų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/aplankai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
create function bandymas.kaip(vardas text, kodas boolean default true, pries integer default 0) returns void language plpgsql as $$
begin
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end,
    'amr', case when kodas then json_build_array(json_build_object('method', 'totp', 'timestamp', floor(extract(epoch from now()))::bigint - pries * 60)) else '[]' end)::text, true);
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
select bandymas.zmogus('b.adm', '{"mis":3}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.narys'), bandymas.zmogus('b.kitas.narys'), bandymas.zmogus('b.svetimas'), bandymas.zmogus('b.kitas', '{"mis":3}', false, 'kita');
create function bandymas.narys(k text, vardas text, pareigos text, paskyra text default null) returns void language plpgsql security definer as $$
declare i text; begin
  insert into public.crew (team_id, name, role, user_id) values ('lt-emt', vardas, pareigos, bandymas.id(paskyra)) returning id into i;
  insert into bandymas.k values (k, i);
  insert into public.crew_docs select i, id, '2099-01-01', private.today(), 'b' from public.doc_kinds;
end $$;
select bandymas.narys('g1', 'B Gyd', 'gydytojas', 'b.narys'), bandymas.narys('l1', 'B Log', 'logistas', 'b.kitas.narys');
select bandymas.kaip('b.kitas');
insert into bandymas.k select 'mk', public.create_mission('kita', 'misija', 'K misija', 'Šalis', '', current_date, '');
select bandymas.kaip('b.adm');
-- pagrindiniams bandymams visi aplankai atverti, išskyrus narių dokumentus
create function bandymas.atverti(l jsonb) returns jsonb language sql as $$ select jsonb_agg((x - 'b' - 's') || jsonb_build_object('b', 2) || case when x ? 's' then jsonb_build_object('s', (select jsonb_agg((y - 'b' - 's') || case when y ? 's' then jsonb_build_object('s', (select jsonb_agg(case when z ? 'x' then z else z - 'b' end) from jsonb_array_elements(y -> 's') z)) else '{}' end) from jsonb_array_elements(x -> 's') y)) else '{}' end) from jsonb_array_elements(l) x $$;
insert into bandymas.k select 'm', public.create_mission_folders('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '', 'Europe/Vilnius', bandymas.atverti(public.folder_template('lt-emt')), false);
reset role;
create function bandymas.s() returns jsonb language sql as $$ select public.folder_state(bandymas.g('m')) $$;
create function bandymas.f(raktas text) returns jsonb language sql as $$ select x from jsonb_array_elements(bandymas.s() -> 'folders') x where x ->> 'key' = raktas $$;
create function bandymas.fid(raktas text) returns text language sql security definer as $$ select id from public.mission_folders where mission_id = bandymas.g('m') and key = raktas $$;
create function bandymas.v(raktas text) returns integer language sql security definer as $$ select version from public.mission_folders where id = bandymas.fid(raktas) $$;
create function bandymas.dv(k text) returns integer language sql security definer as $$ select version from public.mission_docs where id = bandymas.g(k) $$;
-- Vietoj tikro šifravimo – tik tokios pat sandaros įrašas (tikrasis vyksta serverio funkcijoje)
create function bandymas.uz(rusis text, turinys text) returns bytea language sql as $$ select convert_to('LXS1rakt' || rusis || repeat('0', 28) || turinys, 'UTF8') $$;
create function bandymas.pdf(t text default 'a') returns text language sql as $$ select encode(bandymas.uz('p', '%PDF-1.4 ' || t), 'base64') $$;
create function bandymas.prideti(k text, raktas text, pav text, vieta text default '') returns void language sql as $$ insert into bandymas.k select k, public.doc_add(bandymas.fid(raktas), pav, vieta, 'b.pdf', bandymas.pdf(pav)) $$;

select bandymas.kaip('b.adm');

-- 1. Struktūra
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.s() -> 'folders') x where x ->> 'parent' is null), 17, 'nauja misija gauna 17 pagrindiniu aplanku');
select bandymas.lygu(jsonb_array_length(bandymas.s() -> 'folders'), 48, 'su poaplankiais 48');
select bandymas.lygu((select x ->> 'key' from jsonb_array_elements(bandymas.s() -> 'folders') x where x ->> 'id' = (bandymas.f('passports') ->> 'parent')), 'copies', 'pasai yra dokumentu kopijose');
select bandymas.lygu(bandymas.f('logbook') -> 'expected', '["ANNEX53 Mission Logbook"]'::jsonb, 'laukiami dokumentai');
select bandymas.kaip('b.kitas');
select bandymas.lygu(jsonb_array_length(public.folder_state(bandymas.g('mk')) -> 'folders'), 0, 'komanda be sablono pradeda nuo tuscio');

-- 2. Kas ką mato be atskirų teisių
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'kita komanda nemato');
select bandymas.draudziama($$select count(*) from public.mission_doc_files$$, 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.kaip('b.keicia', false);
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'galinciam keisti misija butinas kodas');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select private.folder_level('a')$$, 'permission denied', 'vidine funkcija neprieinama');
select bandymas.kaip('b.narys', false);
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'dar neparinktas narys nemato');
select bandymas.lygu(public.folder_missions(), '[]'::jsonb, 'misiju sarasas tuscias');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(bandymas.s() -> 'folders', '[]'::jsonb, 'matantis misija, bet ne narys, aplanku nemato');
select bandymas.lygu(bandymas.s() ? 'people' or bandymas.s() ? 'log', false, 'ir zurnalo nemato');
select bandymas.kaip('b.adm');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 1, "logistas": 1}, "extra": []}');
select public.set_answer(bandymas.g('m'), 1, bandymas.g(x), 'gali') from unnest(array['g1', 'l1']) x;
select public.team_pick(bandymas.g('m'), 1, 0, jsonb_build_array(jsonb_build_object('crew', bandymas.g('g1'), 'post', 'gydytojas'), jsonb_build_object('crew', bandymas.g('l1'), 'post', 'logistas')));
select bandymas.kaip('b.narys', false);
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'vien parinktas dar nemato');
reset role; update public.team_picks set state = 'confirmed' where mission_id = bandymas.g('m');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(jsonb_array_length(bandymas.s() -> 'folders'), 46, 'patvirtines narys mato visus aplankus, isskyrus pasu ir vairuotojo pazymejimu');
select bandymas.lygu((select array_agg(distinct (x ->> 'level')::int) from jsonb_array_elements(bandymas.s() -> 'folders') x), array[2], 'ir visus gali papildyti');
select bandymas.lygu(public.folder_missions() #>> '{0,member}', 'true', 'misija yra jo sarase');
select bandymas.lygu(bandymas.s() ? 'people' or bandymas.f('admin') ? 'rights', false, 'teisiu narys nemato');

-- 3. Dokumentai
select bandymas.prideti('d1', 'logbook', 'Žurnalas', 'ANNEX53 Mission Logbook');
select bandymas.lygu(bandymas.f('logbook') #>> '{docs,0,slot}', 'ANNEX53 Mission Logbook', 'narys ikelia i laukiama vieta');
select bandymas.lygu(bandymas.f('logbook') #>> '{docs,0,files,0,by}', 'b.narys', 'matyti, kas ikele');
select bandymas.lygu(public.doc_file(bandymas.g('d1'), 1) ->> 'data', bandymas.pdf('Žurnalas'), 'atidaromas tas pats failas');
select bandymas.draudziama($$select bandymas.prideti('x', 'logbook', 'A', 'Nera tokio')$$, 'conflict', 'nezinoma vieta');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), ' ', '', 'a.pdf', bandymas.pdf())$$, 'need_title', 'reikia pavadinimo');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), 'A', '', 'a.pdf', '')$$, 'need_file', 'reikia failo');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), 'A', '', 'a.pdf', encode('<html>', 'base64'))$$, 'bad_file', 'netinkamas turinys');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), 'A', '', 'a.zip', encode(bandymas.uz('z', 'a'), 'base64'))$$, 'bad_file', 'zip netinka');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), 'A', '', 'a.xlsm', encode(bandymas.uz('z', 'a'), 'base64'))$$, 'bad_file', 'excel su makrokomandomis netinka');
insert into bandymas.k select 'd2', public.doc_add(bandymas.fid('logistics'), 'Priemonės', '', 'Sąrašas.XLSX', encode(bandymas.uz('z', 'abc'), 'base64'));
select bandymas.lygu(bandymas.f('logistics') #>> '{docs,0,files,0,type}' like '%spreadsheetml.sheet', true, 'excel tinka');
select bandymas.lygu(bandymas.f('logistics') #>> '{docs,0,files,0,size}', '3', 'rodomas tikras failo dydis');
select bandymas.draudziama($$select public.doc_add(bandymas.fid('logbook'), 'A', '', 'a.pdf', encode('%PDF-1.4 nesifruotas dokumentas, ilgesnis nei 37 baitai', 'base64'))$$, 'bad_file', 'nesifruotas failas nepriimamas');
select bandymas.kaip('b.kitas.narys', false);
select bandymas.draudziama($$select public.doc_save(bandymas.g('d1'), 1, 'Kitas', '', bandymas.fid('logbook'))$$, 'denied', 'svetimo dokumento papildantis nekeicia');
select bandymas.draudziama($$select public.doc_new_version(bandymas.g('d1'), 1, 'a.pdf', bandymas.pdf())$$, 'denied', 'svetimo versijos neprideda');
select bandymas.draudziama($$select public.doc_remove(bandymas.g('d1'), 1)$$, 'denied', 'svetimo netrina');
select bandymas.kaip('b.narys', false);
select public.doc_new_version(bandymas.g('d1'), 1, 'b2.pdf', bandymas.pdf('antra'));
select bandymas.lygu(jsonb_array_length(bandymas.f('logbook') #> '{docs,0,files}'), 2, 'sena versija lieka');
select bandymas.lygu(public.doc_file(bandymas.g('d1'), 1) ->> 'name', 'b.pdf', 'sena versija atidaroma');
select bandymas.draudziama($$select public.doc_new_version(bandymas.g('d1'), 1, 'a.pdf', bandymas.pdf())$$, 'conflict', 'pasenusi versija neperraso');
select public.doc_save(bandymas.g('d1'), 2, 'Žurnalas 2', '', bandymas.fid('photos'));
select bandymas.lygu(bandymas.f('photos') #>> '{docs,0,title}', 'Žurnalas 2', 'savo dokumenta perkelia');
select public.doc_remove(bandymas.g('d1'), 3);
select bandymas.lygu(bandymas.f('photos') -> 'docs', '[]'::jsonb, 'savo dokumenta istrina');
select bandymas.draudziama($$select public.doc_file(bandymas.g('d1'), 1)$$, 'no_file', 'istrintas neatidaromas');
select bandymas.draudziama($$select public.doc_restore(bandymas.g('d1'), 4)$$, 'denied', 'narys negrazina');
select bandymas.kaip('b.keicia');
select bandymas.lygu(bandymas.f('photos') #>> '{gone,0,title}', 'Žurnalas 2', 'vadovas mato istrintus');
select public.doc_restore(bandymas.g('d1'), 4);
select bandymas.lygu(jsonb_array_length(bandymas.f('photos') -> 'docs'), 1, 'vadovas grazina');

-- 4. Teisės aplankams
select bandymas.kaip('b.narys', false);
select bandymas.draudziama($$select public.folder_set_rights(bandymas.fid('photos'), 1, 4, '{}')$$, 'denied', 'narys teisiu nekeicia');
select bandymas.draudziama($$select public.folder_save(bandymas.g('m'), null, null, null, 'A', '{}')$$, 'denied', 'narys aplanku nekuria');
select bandymas.kaip('b.adm');
select public.folder_set_rights(bandymas.fid('admin'), bandymas.v('admin'), 0, '{}');
select public.folder_set_rights(bandymas.fid('passports'), bandymas.v('passports'), null, jsonb_build_object(bandymas.id('b.narys'), 1));
select bandymas.prideti('p', 'passports', 'Pramanytas pasas');
select bandymas.kaip('b.kitas.narys', false);
select bandymas.lygu(bandymas.f('admin') is null and bandymas.f('passports') is null, true, 'paslepus aplanka dingsta ir poaplankiai');
select bandymas.draudziama($$select public.doc_file(bandymas.g('p'), 1)$$, 'no_file', 'paslepto failo neatidaro');
select bandymas.draudziama($$select bandymas.prideti('x', 'passports', 'A')$$, 'denied', 'i pasleptą neikelia');
select bandymas.draudziama($$select public.doc_save(bandymas.g('d2'), 1, 'A', '', bandymas.fid('passports'))$$, 'denied', 'svetimo i pasleptą neperkelia');
select bandymas.kaip('b.narys', false);
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'gavusiam teise i pasus butinas kodas');
select bandymas.kaip('b.narys');
select bandymas.lygu(bandymas.f('passports') ->> 'level', '1', 'atskira teise viename poaplankyje');
select bandymas.lygu(bandymas.f('admin') ->> 'level', '0', 'aukstesnis rodomas tik kaip kelias');
select bandymas.lygu(bandymas.f('insurance') is null, true, 'gretimo poaplankio nemato');
select bandymas.kaip('b.narys', true, 11);
select bandymas.draudziama($$select public.doc_file(bandymas.g('p'), 1)$$, 'fresh_code', 'griezto aplanko failui kodas turi buti ivestas ka tik');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.doc_file(bandymas.g('p'), 1) ->> 'name', 'b.pdf', 'matomo aplanko faila atidaro');
reset role;
select bandymas.lygu((select count(*)::int from private.views where user_id = bandymas.id('b.narys')), 1, 'griezto aplanko atidarymas skaiciuojamas');
select bandymas.lygu((select action || ' ' || (detail ->> 'title') from public.folder_log order by id desc limit 1), 'doc_open Pramanytas pasas', 'atidarymas irasomas aplanku zurnale');
select bandymas.kaip('b.narys');
select bandymas.draudziama($$select bandymas.prideti('x', 'passports', 'A')$$, 'denied', 'vien matantis neikelia');
select bandymas.draudziama($$select public.doc_save(bandymas.g('d2'), 1, 'A', '', bandymas.fid('passports'))$$, 'denied', 'savo dokumento nekelia ten, kur tik mato');
select bandymas.kaip('b.adm');
select public.folder_set_rights(bandymas.fid('coordination'), 1, 2, jsonb_build_object(bandymas.id('b.svetimas'), 3, bandymas.id('b.narys'), 4));
select bandymas.prideti('c', 'maps', 'Žemėlapis'), bandymas.prideti('c2', 'maps', 'Žemėlapis 2');
select bandymas.kaip('b.svetimas', false);
select bandymas.lygu(jsonb_array_length(bandymas.s() -> 'folders'), 3, 'ne narys mato tik jam atverta aplanka su poaplankiais');
select bandymas.lygu(public.folder_missions() #>> '{0,member}', 'false', 'misija jo sarase, bet ne kaip nario');
select public.doc_save(bandymas.g('c'), 1, 'Žemėlapis A', '', bandymas.fid('maps'));
select bandymas.draudziama($$select public.doc_remove(bandymas.g('c'), 2)$$, 'denied', 'taisantis svetimo netrina');
select bandymas.kaip('b.narys');
select public.doc_remove(bandymas.g('c2'), 1);
select bandymas.lygu(jsonb_array_length(bandymas.f('maps') -> 'docs'), 1, 'trinantis istrina svetima');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.folder_set_rights(bandymas.fid('coordination'), 1, 2, '{}')$$, 'conflict', 'pasenusi teisiu versija');
select bandymas.draudziama($$select public.folder_set_rights(bandymas.fid('coordination'), 2, null, '{}')$$, 'bad_request', 'pagrindiniam aplankui teise butina');
select bandymas.draudziama($$select public.folder_set_rights(bandymas.fid('coordination'), 2, 2, jsonb_build_object(bandymas.id('b.kitas'), 1))$$, 'bad_request', 'kitos komandos zmogui teises neduosi');
select bandymas.draudziama($$select public.folder_set_rights(bandymas.fid('coordination'), 2, 2, '{"a":9}')$$, 'bad_request', 'nezinomas lygis');
select public.folder_set_rights(bandymas.fid('coordination'), 2, 2, '{}');
select bandymas.kaip('b.svetimas', false);
select bandymas.draudziama('select bandymas.s()', 'mission_not_found', 'atemus teise nebemato');
select bandymas.kaip('b.adm');
select bandymas.lygu(bandymas.s() #> '{log,0,detail,people}', '[{"name":"b.narys","from":4,"to":null},{"name":"b.svetimas","from":3,"to":null}]'::jsonb, 'teisiu pakeitimas zurnale');

-- 5. Aplankų tvarkymas
insert into bandymas.k select 'a', public.folder_save(bandymas.g('m'), null, bandymas.fid('passports'), null, 'Vizos', array[' Viza A ', ' ', 'Viza B']);
select bandymas.lygu((select x -> 'expected' from jsonb_array_elements(bandymas.s() -> 'folders') x where x ->> 'id' = bandymas.g('a')), '["Viza A","Viza B"]'::jsonb, 'naujas poaplankis');
select bandymas.draudziama($$select public.folder_save(bandymas.g('m'), null, bandymas.g('a'), null, 'Penktas', '{}')$$, 'too_deep', 'ne giliau kaip keturi lygiai');
select bandymas.draudziama($$select public.folder_save(bandymas.g('m'), null, null, null, ' ', '{}')$$, 'need_name', 'reikia pavadinimo aplankui');
select public.folder_save(bandymas.g('m'), bandymas.fid('wash'), null, 1, '16 Vanduo', '{}');
select bandymas.lygu(bandymas.f('wash') ->> 'name', '16 Vanduo', 'pervadintas aplankas islaiko rakta');
select bandymas.draudziama($$select public.folder_remove(bandymas.fid('passports'), bandymas.v('passports'))$$, 'folder_full', 'su poaplankiu ar dokumentu nepasalinamas');
select public.folder_remove(bandymas.g('a'), 1);
select public.folder_remove(bandymas.fid('wash'), 2);
select bandymas.lygu(bandymas.f('wash') is null, true, 'tuscias pasalinamas');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.folder_save(bandymas.g('mk'), bandymas.fid('rdc'), null, 1, 'A', '{}')$$, 'conflict', 'svetimos misijos aplanko per savo misija nepakeisi');

-- 5a. Struktūra kuriant misiją
select bandymas.kaip('b.keicia');
select bandymas.draudziama($$select public.folder_template('lt-emt')$$, 'denied', 'strukturos nemato negalintis kurti misijos');
select bandymas.kaip('b.adm');
insert into bandymas.k select 'n0', public.create_mission('lt-emt', 'misija', 'N0', 'Šalis', '', current_date, '');
select bandymas.lygu((select jsonb_object_agg(x ->> 'key', x -> 'base') from jsonb_array_elements(public.folder_state(bandymas.g('n0')) -> 'folders') x where x ->> 'key' in ('finances', 'logbook', 'pre', 'insurance', 'passports')), '{"finances":0,"logbook":2,"pre":1,"insurance":null,"passports":0}'::jsonb, 'pradines teises is strukturos');
insert into bandymas.k select 'n1', public.create_mission_folders('lt-emt', 'misija', 'N1', 'Šalis', '', current_date, '', 'Europe/Vilnius', '[{"k":"admin","n":"02 Admin","b":3,"s":[{"k":"passports","n":"Pasai","b":0,"s":[{"n":"Vizos"}]},{"k":"cards","n":"Business cards","off":true}]},{"k":"logbook","n":"04","b":2},{"k":"netikras","n":"18 USAR","b":1,"x":true},{"k":"wash","n":"16","b":2,"off":true}]', true);
select bandymas.lygu((select jsonb_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(public.folder_state(bandymas.g('n1')) -> 'folders') x), '["02 Admin","04","18 USAR","Pasai","Vizos"]'::jsonb, 'sukuriami tik pasirinkti ir savi');
select bandymas.lygu((select jsonb_agg(x ->> 'name' order by x ->> 'name') from jsonb_array_elements(public.folder_state(bandymas.g('n1')) -> 'folders') x where (x ->> 'strict')::boolean), '["Pasai","Vizos"]'::jsonb, 'grieztumas tik is strukturos ir paveldimas');
select bandymas.lygu((select x -> 'expected' from jsonb_array_elements(public.folder_state(bandymas.g('n1')) -> 'folders') x where x ->> 'key' = 'logbook'), '["ANNEX53 Mission Logbook"]'::jsonb, 'laukiami dokumentai is strukturos');
select bandymas.lygu(jsonb_array_length(public.folder_template('lt-emt')), 4, 'struktura isiminta su nepasirinktais');
insert into bandymas.k select 'n2', public.create_mission('lt-emt', 'misija', 'N2', 'Šalis', '', current_date, '');
select bandymas.lygu(jsonb_array_length(public.folder_state(bandymas.g('n2')) -> 'folders'), 5, 'kita misija kuriama pagal isiminta struktura');
create function bandymas.kurk(l jsonb, t text default 'lt-emt') returns text language sql as $$ select public.create_mission_folders(t, 'misija', 'X', 'Šalis', '', current_date, '', 'Europe/Vilnius', l, false) $$;
select bandymas.draudziama($$select bandymas.kurk('[{"n":" ","b":1}]')$$, 'need_name', 'aplankas be pavadinimo');
select bandymas.draudziama($$select bandymas.kurk('[{"n":"A"}]')$$, 'bad_request', 'pagrindinis be teises');
select bandymas.draudziama($$select bandymas.kurk('[{"n":"A","b":9}]')$$, 'bad_request', 'neteisinga teise');
select bandymas.draudziama($$select bandymas.kurk('[{"n":"A","b":1,"s":[{"n":"B","s":[{"n":"C","s":[{"n":"D","s":[{"n":"E"}]}]}]}]}]')$$, 'too_deep', 'per giliai kuriant');
select bandymas.draudziama($$select bandymas.kurk('[{"k":"logbook","n":"A","b":1},{"k":"logbook","n":"B","b":1}]')$$, 'too_long', 'raktas nesikartoja');
select bandymas.draudziama($$select bandymas.kurk('[]', 'kita')$$, 'denied', 'kitai komandai nekuria');
select bandymas.lygu((select count(*)::int from public.module_items where name = 'X'), 0, 'nepavykus misija nesukuriama');

-- 6. Sistemos padedami dokumentai
select bandymas.kaip('b.adm');
select public.team_submit(bandymas.g('m'), 1, (public.team_state(bandymas.g('m')) #>> '{rotations,0,version}')::int);
select public.team_approve(bandymas.g('m'), 1, (public.team_state(bandymas.g('m')) #>> '{rotations,0,version}')::int, 'Direktorius', 'V-1', current_date, 'sudetis.pdf', encode('%PDF-1.4 sudetis', 'base64'));
select bandymas.lygu(bandymas.f('copies') #>> '{auto,0,kind}', 'team', 'pasirasyta sudetis atsiranda aplanke');
select bandymas.kaip('b.narys');
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'team', '1')$$, 'no_file', 'pasleptame aplanke jos neatidarysi');
select bandymas.kaip('b.adm');
select public.folder_set_rights(bandymas.fid('copies'), bandymas.v('copies'), 1, '{}');
select bandymas.kaip('b.narys');
select bandymas.lygu(public.folder_auto_open(bandymas.g('m'), 'team', '1') ->> 'name', 'sudetis.pdf', 'matomame atidaro');
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'team', '2')$$, 'no_file', 'nesamo failo nera');
reset role;
insert into public.crew_files (crew_id, kind, name, type, data, by_name) select bandymas.g(k), d, d || '.pdf', 'application/pdf', bandymas.uz('p', 'a'), 'b' from unnest(array['g1', 'l1']) k, unnest(array['pasas', 'vairuotojo', 'sveikata']) d;
insert into public.crew (id, team_id, name, role) values ('b-ne', 'lt-emt', 'B Nevyksta', 'logistas');
insert into public.crew_files (crew_id, kind, name, type, data, by_name) values ('b-ne', 'pasas', 'a.pdf', 'application/pdf', bandymas.uz('p', 'a'), 'b');
select bandymas.kaip('b.narys');
select bandymas.lygu((select jsonb_agg(a #>> '{info,name}') from jsonb_array_elements(bandymas.f('passports') -> 'auto') a), '["B Gyd","B Log"]'::jsonb, 'vykstanciu pasai is Personalo, nevykstancio nera');
select bandymas.lygu(bandymas.f('licences') is null, true, 'vairuotojo pazymejimu nemato, kol nesuteikta');
select bandymas.kaip('b.adm');
select public.folder_set_rights(bandymas.fid('licences'), bandymas.v('licences'), 1, '{}');
select bandymas.lygu(jsonb_array_length(bandymas.f('licences') -> 'auto'), 2, 'vairuotojo pazymejimai savo aplanke');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.s() -> 'folders') x, jsonb_array_elements(x -> 'auto') a), 5, 'sveikatos dokumentu aplankuose nera');
insert into bandymas.k select 'vp', bandymas.f('licences') #>> '{auto,0,ref}';
select bandymas.kaip('b.kitas.narys', false);
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'crew', bandymas.g('vp'))$$, 'need_code', 'be kodo asmens dokumentas neatidaromas');
select bandymas.kaip('b.narys');
select bandymas.kaip('b.narys', true, 11);
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'crew', bandymas.f('passports') #>> '{auto,1,ref}')$$, 'fresh_code', 'paso kopijai is Personalo kodas turi buti ivestas ka tik');
select bandymas.kaip('b.narys');
insert into bandymas.k select 'pp', bandymas.f('passports') #>> '{auto,1,ref}';
select bandymas.lygu(public.folder_auto_open(bandymas.g('m'), 'crew', bandymas.g('pp')) ->> 'name', 'pasas.pdf', 'paso kopija atidaroma');
reset role;
select bandymas.lygu((select action from public.crew_log where crew_id = bandymas.g('l1') order by id desc limit 1), 'file_open', 'atidarymas irasomas nario zurnale');
insert into bandymas.k select 'ps', id::text from public.crew_files where crew_id = bandymas.g('l1') and kind = 'sveikata';
insert into bandymas.k select 'pn', id::text from public.crew_files where crew_id = 'b-ne';
select bandymas.kaip('b.narys');
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'crew', bandymas.g('ps'))$$, 'no_file', 'sveikatos dokumentas per aplankus neatidaromas');
select bandymas.draudziama($$select public.folder_auto_open(bandymas.g('m'), 'crew', bandymas.g('pn'))$$, 'no_file', 'nevykstancio pasas neatidaromas');
reset role;
select bandymas.draudziama('delete from public.folder_log', 'log_locked', 'zurnalo iraso niekas neistrina');
rollback;
