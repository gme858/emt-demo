-- Automatiniai prieigos taisyklių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/teises.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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

-- Dvi komandos, kad būtų matyti atskyrimas
insert into public.teams (id, name) values ('kita', 'Kita komanda');
insert into public.module_items (id, team_id, module, name) values ('kitas-proj', 'kita', 'proj', 'Kitos komandos projektas'), ('sandelis', 'lt-emt', 'inv', 'Sandėlis'), ('mokymai', 'lt-emt', 'proj', 'Mokymų projektas');
insert into public.records (project_id, coll, id, data) values ('kitas-proj', 'plan', 'kitos-1', '{"name":"kitos"}'), ('mokymai', 'plan', 'mok-1', '{"name":"mok"}'), ('lt-nor', 'plan', 'nor-1', '{"name":"nor"}');
update public.team_people set sys = false where true; -- bandyme skaičiuojami tik čia sukurti administratoriai
select bandymas.zmogus('b.ieva', '{}', true), bandymas.zmogus('b.ona', '{}', true), bandymas.zmogus('b.tomas', '{"inv":3}'),
  bandymas.zmogus('b.lina', '{"proj":1}'), bandymas.zmogus('b.nieko'), bandymas.zmogus('b.kitas', '{"proj":3}', true, 'kita'), bandymas.zmogus('b.pild', '{"proj":2}');

-- 1. Neprisijungęs ir naujas žmogus nemato nieko
reset role; select set_config('request.jwt.claims', '', true); set local role anon;
select bandymas.draudziama('select * from public.records', 'permission denied', 'neprisijunges neskaito irasu');
select bandymas.draudziama('select public.my_access()', 'permission denied', 'neprisijunges negauna teisiu');
select bandymas.kaip('b.nieko', false);
select bandymas.lygu((select count(*) from public.records), 0::bigint, 'be teisiu irasu nesimato');
select bandymas.lygu((select count(*) from public.members), 1::bigint, 'be teisiu matyti tik save');
select bandymas.lygu(public.my_access() #>> '{teams,0,levels,proj}', '0', 'be teisiu lygis 0');

-- 1a. Projekto eigą mato tik savo komandos sistemos administratorius su kodu
reset role; insert into public.project_board (team_id, key, data) values ('lt-emt', 'bandymas', '{}'), ('kita', 'bandymas', '{}');
select bandymas.kaip('b.ieva');
select bandymas.lygu((select count(*) from public.project_board where key = 'bandymas'), 1::bigint, 'sistemos administratorius mato savo komandos eiga');
select bandymas.draudziama('update public.project_board set data = ''[]''', 'permission denied', 'per puslapi eigos nekeicia');
select bandymas.kaip('b.ieva', false);
select bandymas.lygu((select count(*) from public.project_board), 0::bigint, 'be kodo eigos nemato');
select bandymas.kaip('b.tomas');
select bandymas.lygu((select count(*) from public.project_board), 0::bigint, 'modulio administratorius eigos nemato');

-- 2. Lygiai: mato, keičia, išimtis
select bandymas.kaip('b.lina', false);
select bandymas.lygu((select count(*) from public.records where id in ('nor-1','mok-1','kitos-1')), 2::bigint, 'mato savo komandos projektus, kitos komandos ne');
select bandymas.lygu(bandymas.pakeista($$update public.records set data = '{"name":"x"}' where id = 'nor-1'$$), 0, 'matantis nekeicia');
select bandymas.lygu(bandymas.pakeista($$delete from public.records where id = 'nor-1'$$), 0, 'matantis netrina');
select bandymas.draudziama($$insert into public.records (coll, id, data) values ('plan', 'x1', '{}')$$, 'row-level security', 'matantis neprideda');
select bandymas.draudziama($$select public.set_right('lt-emt', auth.uid(), 'proj', 2)$$, 'denied', 'pats sau teisiu nepasididina');
select bandymas.draudziama($$select public.set_item_right('lt-nor', auth.uid(), 2)$$, 'denied', 'pats sau isimties nesuteikia');
select bandymas.draudziama($$insert into public.rights values ('lt-emt', auth.uid(), 'inv', 3)$$, 'permission denied', 'teisiu lentele tiesiogiai nekeiciama');
select bandymas.draudziama($$update public.members set must_change = false$$, 'permission denied', 'paskyra tiesiogiai nekeiciama');
select bandymas.kaip('b.ieva');
select public.set_item_right('lt-nor', bandymas.id('b.lina'), 2);
select public.set_item_right('mokymai', bandymas.id('b.lina'), 0);
select bandymas.kaip('b.lina', false);
select bandymas.lygu(bandymas.pakeista($$update public.records set data = '{"name":"x"}' where id = 'nor-1'$$), 1, 'su isimtimi keicia ta projekta');
select bandymas.lygu((select count(*) from public.records where id = 'mok-1'), 0::bigint, 'isimtis paslepia kita projekta');
select bandymas.draudziama($$insert into public.records (project_id, coll, id, data) values ('kitas-proj', 'plan', 'x2', '{}')$$, 'row-level security', 'i kitos komandos projekta neraso');
select bandymas.pakeista($$update public.records set project_id = 'mokymai' where id = 'nor-1'$$);
reset role;
select bandymas.lygu((select project_id from public.records where id = 'nor-1'), 'lt-nor', 'iraso i kita projekta neperkelia');
select bandymas.lygu((select by_name from public.history where doc_id = 'nor-1' order by id desc limit 1), 'b.lina', 'istorijoje matyti autorius');

-- 3. Sistemos administratorius: tvarko teises, turinio nemato, be kodo negali nieko
select bandymas.kaip('b.ieva', false);
select bandymas.lygu((public.my_access() ->> 'need_code')::boolean, true, 'administratoriui reikia kodo');
select bandymas.lygu(public.my_access() -> 'teams', '[]'::jsonb, 'be kodo komandos nerodomos');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'proj', 1)$$, 'denied', 'be kodo teisiu nekeicia');
select bandymas.lygu((select count(*) from public.team_people), 0::bigint, 'be kodo zmoniu nemato');
select bandymas.lygu(public.am_sys('lt-emt'), false, 'be kodo paskyru nekuria');
select bandymas.kaip('b.ieva');
select bandymas.lygu((select count(*) from public.records), 0::bigint, 'administratorius turinio savaime nemato');
select bandymas.lygu((select count(*) from public.team_people where team_id <> 'lt-emt'), 0::bigint, 'kitos komandos zmoniu nemato');
select bandymas.lygu((select count(*) from public.members where username = 'b.kitas'), 0::bigint, 'kitos komandos paskyru nemato');
select bandymas.draudziama($$select public.set_right('kita', bandymas.id('b.kitas'), 'proj', 0)$$, 'denied', 'kitos komandos teisiu nekeicia');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.kitas'), 'proj', 1)$$, 'not_found', 'kitos komandos zmogaus neprideda');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'proj', 4)$$, 'bad_request', 'neteisingas lygis atmetamas');
select public.set_right('lt-emt', bandymas.id('b.nieko'), 'proj', 1);
select bandymas.kaip('b.nieko', false);
select bandymas.lygu((select count(*) > 0 from public.records), true, 'suteikta teise galioja iskart');

-- 4. Modulio administratorius: tik savo modulis, administratoriu neskiria
select bandymas.kaip('b.tomas', false);
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'inv', 1)$$, 'denied', 'modulio administratoriui irgi reikia kodo');
select bandymas.kaip('b.tomas');
select public.set_right('lt-emt', bandymas.id('b.nieko'), 'inv', 2);
select public.set_item_right('sandelis', bandymas.id('b.nieko'), 1);
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'proj', 2)$$, 'denied', 'kito modulio teisiu nekeicia');
select bandymas.draudziama($$select public.set_item_right('lt-nor', bandymas.id('b.nieko'), 2)$$, 'denied', 'kito modulio isimciu nekeicia');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'inv', 3)$$, 'denied', 'modulio administratoriaus neskiria');
select bandymas.draudziama($$select public.set_right('lt-emt', auth.uid(), 'inv', 2)$$, 'denied', 'modulio administratoriaus neatsaukia');
select bandymas.draudziama($$select public.set_sys('lt-emt', bandymas.id('b.nieko'), true)$$, 'denied', 'sistemos administratoriaus neskiria');
select bandymas.draudziama($$select public.set_active('lt-emt', bandymas.id('b.nieko'), false)$$, 'denied', 'prieigos neisjungia');
select bandymas.draudziama($$select public.set_person('lt-emt', bandymas.id('b.nieko'), 'x', '')$$, 'denied', 'zmogaus duomenu nekeicia');
select bandymas.lygu((select count(*) from public.rights where module <> 'inv'), 0::bigint, 'mato tik savo modulio teises');
select bandymas.lygu((select count(*) from public.module_items where module <> 'inv'), 0::bigint, 'mato tik savo modulio dalis');
select bandymas.lygu((select count(*) from public.audit_log where module is distinct from 'inv'), 0::bigint, 'zurnale mato tik savo moduli');
select bandymas.lygu((select count(*) from public.audit_log where by_name = 'b.tomas'), 2::bigint, 'zurnale savo modulio pakeitimus mato');

-- 5. Bent du sistemos administratoriai, savo teisiu neatsiima
select bandymas.kaip('b.ieva');
select bandymas.draudziama($$select public.set_sys('lt-emt', auth.uid(), false)$$, 'self', 'savo administratoriaus teisiu neatsiima');
select bandymas.draudziama($$select public.set_active('lt-emt', auth.uid(), false)$$, 'self', 'savo prieigos neisjungia');
select bandymas.draudziama($$select public.set_sys('lt-emt', bandymas.id('b.ona'), false)$$, 'two_admins', 'lieka bent du administratoriai');
select bandymas.draudziama($$select public.set_active('lt-emt', bandymas.id('b.ona'), false)$$, 'two_admins', 'isjungus lieka bent du administratoriai');
select public.set_sys('lt-emt', bandymas.id('b.lina'), true);
select public.set_sys('lt-emt', bandymas.id('b.ona'), false);
select bandymas.kaip('b.ona');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.nieko'), 'proj', 2)$$, 'denied', 'atimtos teises nebegalioja iskart');

-- 6. Savo teisiu keitimas: zurnalas ir pranesimas kitam administratoriui
select bandymas.kaip('b.ieva');
select public.set_right('lt-emt', auth.uid(), 'proj', 2);
select bandymas.lygu((select count(*) from public.notices), 0::bigint, 'pakeitusiam pranesimas nesiunciamas');
select bandymas.lygu((select by_user = target from public.audit_log order by id desc limit 1), true, 'zurnale matyti, kad pakeite savo teises');
select bandymas.kaip('b.lina');
select bandymas.lygu((select count(*) from public.notices n join public.audit_log l on l.id = n.log_id where l.by_name = 'b.ieva' and n.read_at is null), 1::bigint, 'kitas administratorius gauna pranesima');
select public.notice_read(id) from public.notices;
select bandymas.lygu((select count(*) from public.notices where read_at is null), 0::bigint, 'pranesima galima pazymeti perskaitytu');

-- 7. Žurnalo niekas nekeičia ir netrina
select bandymas.draudziama('delete from public.audit_log', 'permission denied', 'administratorius zurnalo netrina');
reset role;
select bandymas.draudziama('delete from public.audit_log', 'log_locked', 'net duomenu bazes savininkas zurnalo iraso neistrina');
select bandymas.draudziama($$update public.audit_log set by_name = 'x'$$, 'log_locked', 'zurnalo irasas nekeiciamas');
select bandymas.draudziama('truncate public.audit_log cascade', 'log_locked', 'viso zurnalo istustinti negalima');

-- 8. Išjungta prieiga ir laikinas slaptažodis
select bandymas.kaip('b.ieva');
select public.set_active('lt-emt', bandymas.id('b.pild'), false);
select bandymas.kaip('b.pild', false);
select bandymas.lygu((select count(*) from public.records), 0::bigint, 'isjungus prieiga nemato nieko');
select bandymas.lygu(public.my_access() -> 'teams', '[]'::jsonb, 'isjungus prieiga aplikaciju nera');
select bandymas.kaip('b.ieva');
select public.set_active('lt-emt', bandymas.id('b.pild'), true);
reset role; update public.members set must_change = true where username = 'b.pild';
select bandymas.kaip('b.pild', false);
select bandymas.lygu((select count(*) from public.records), 0::bigint, 'su laikinu slaptazodziu duomenu nemato');
select public.password_changed();
select bandymas.lygu((select count(*) > 0 from public.records), true, 'susikures savo slaptazodi mato');

-- 9. Be kvietimo paskyros nėra; ištrynus paskyrą dingsta teisės, žurnalas lieka
reset role;
select bandymas.draudziama($$insert into auth.users (email) values ('svetimas@emt.invalid')$$, 'not_invited', 'be kvietimo paskyra nesukuriama');
delete from auth.users where id = bandymas.id('b.nieko');
select bandymas.lygu((select count(*) from public.team_people p left join public.members m using (user_id) where m.user_id is null), 0::bigint, 'istrynus paskyra narystes nelieka');
select bandymas.lygu((select count(*) > 0 from public.audit_log where target_name = 'b.nieko'), true, 'istrynus paskyra zurnalas lieka');
rollback;
