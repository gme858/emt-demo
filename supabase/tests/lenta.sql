-- Platformos lenta: naudojimo skaičiai, klausimai, pasiūlymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/lenta.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
insert into public.teams (id, name) values ('kita', 'Kita komanda'), ('trecia', 'Trečia komanda');
select bandymas.zmogus('b.plat', '{}', true), bandymas.zmogus('b.ieva', '{}', true), bandymas.zmogus('b.lina', '{"mis":2}');
insert into public.platform_admins (user_id) values (bandymas.id('b.plat'));
select bandymas.zmogus('k.adm', '{}', true, 'kita'), bandymas.zmogus('k.narys', '{"mis":3}', false, 'kita'), bandymas.zmogus('t.adm', '{}', true, 'trecia');
create temp table z (k text primary key, v text); grant all on z to public;
create function bandymas.z(kas text) returns text language sql as $$ select v from z where k = kas $$;
-- viena aplinka iš lentos
create function bandymas.lenta(t text) returns jsonb language sql as $$ select e from jsonb_array_elements(public.platform_board() -> 'envs') e where e ->> 'id' = t $$;

-- 1. Naudojimas
select bandymas.kaip('k.narys');
select public.use_note('kita', 'mis'), public.use_note('kita', 'mis'), public.use_note('kita', 'nera'), public.use_note('kita');
select bandymas.draudziama($$select public.use_note('lt-emt', 'mis')$$, 'denied', 'svetimos komandos naudojimo nepildo');
select bandymas.draudziama('select public.platform_board()', 'denied', 'narys lentos nemato');
select bandymas.draudziama('select * from public.use_people', 'permission denied', 'lenteles tiesiogiai neskaitomos');
select bandymas.kaip('k.adm'); select public.use_note('kita', 'inv');
select bandymas.draudziama('select public.platform_board()', 'denied', 'komandos administratorius lentos nemato');
select bandymas.draudziama('select public.support_list()', 'denied', 'komandos administratorius visu klausimu nemato');
select bandymas.draudziama('select public.idea_list()', 'denied', 'komandos administratorius visu pasiulymu nemato');
select bandymas.kaip('b.plat', false);
select bandymas.draudziama('select public.platform_board()', 'denied', 'be kodo lenta neatidaroma');
select bandymas.kaip('b.plat');
select bandymas.lygu(bandymas.lenta('kita') -> 'active', '2'::jsonb, 'suskaiciuoti du skirtingi zmones');
select bandymas.lygu(bandymas.lenta('kita') -> 'weeks' -> 11, '2'::jsonb, 'paskutine savaite – dabartine');
select bandymas.lygu(bandymas.lenta('kita') -> 'modules', '{"inv": 1, "mis": 2}'::jsonb, 'moduliu atidarymai');
select bandymas.lygu(bandymas.lenta('kita') -> 'months' ->> to_char(now() at time zone 'Europe/Vilnius', 'YYYY-MM'), '2', 'menesio paskyros issaugotos');
select bandymas.lygu(bandymas.lenta('trecia') -> 'active', '0'::jsonb, 'nenaudojama aplinka');
select bandymas.lygu(public.platform_board()::text ~ 'k\.(adm|narys)', false, 'lentoje vardu nera');
reset role;
insert into public.use_people select 'kita', private.this_week() - 7 * 30, bandymas.id('k.adm');
insert into public.use_people select 'trecia', private.this_week() - 7 * 4, bandymas.id('t.adm');
select bandymas.kaip('t.adm'); select public.use_note('trecia');
select bandymas.kaip('b.lina'); select public.use_note('lt-emt', 'mis');
reset role;
select bandymas.lygu((select count(*) from public.use_people where team_id = 'kita' and week < private.this_week()), 1::bigint, 'kitos komandos irasu nevalo');
delete from public.use_people where team_id = 'kita' and week = private.this_week() and user_id = bandymas.id('k.adm');
select bandymas.kaip('k.adm'); select public.use_note('kita');
reset role;
select bandymas.lygu((select count(*) from public.use_people where team_id = 'kita' and week < private.this_week()), 0::bigint, 'seni irasai pasalinami');

-- 2. Klausimai
select bandymas.kaip('k.narys');
select bandymas.draudziama($$select public.support_ask('kita', null, 'Klausimas', 'Kaip prideti nari?')$$, 'denied', 'eilinis narys neklausia');
select bandymas.draudziama($$select public.support_list('kita')$$, 'denied', 'eilinis narys klausimu nemato');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select public.support_ask('lt-emt', null, 'Klausimas', 'Kaip prideti nari?')$$, 'denied', 'kitos komandos vardu neklausiama');
select bandymas.draudziama($$select public.support_ask('kita', null, 'Kl', 'Kaip prideti nari?')$$, 'bad_title', 'tema butina');
select bandymas.draudziama($$select public.support_ask('kita', 'nera', 'Klausimas', 'Kaip prideti nari?')$$, 'bad_request', 'modulis turi buti tikras');
insert into z select 'q', public.support_ask('kita', 'kom', ' Kaip pridėti narį ', 'Nerandu mygtuko.');
select bandymas.lygu(public.support_list('kita') -> 0 ->> 'title', 'Kaip pridėti narį', 'klausimas irasytas');
select bandymas.kaip('t.adm');
select bandymas.lygu(public.support_list('trecia'), '[]'::jsonb, 'kita komanda klausimo nemato');
select bandymas.draudziama($$select public.support_list('kita')$$, 'denied', 'svetimo saraso neatiduoda');
select bandymas.draudziama(format('select public.support_reply(%s, false, %L)', bandymas.z('q'), 'Labas'), 'denied', 'i svetima klausima neatsako');
select bandymas.draudziama(format('select public.support_reply(%s, true, %L)', bandymas.z('q'), 'Labas'), 'denied', 'platformos vardu neatsako');
select bandymas.draudziama(format('select public.support_done(%s, false, true)', bandymas.z('q')), 'denied', 'svetimo klausimo neuzdaro');
select bandymas.lygu(public.support_due(), '{"ideas": 0, "answers": [], "questions": []}'::jsonb, 'kitai komandai nieko nelaukia');
select bandymas.kaip('b.plat');
select bandymas.lygu(jsonb_array_length(public.support_due() -> 'questions'), 1, 'platformos administratoriui laukia klausimas');
select public.support_reply(bandymas.z('q')::bigint, true, 'Administravimas, Naujas žmogus.');
select bandymas.lygu(public.support_list() -> 0 ->> 'state', 'wait', 'atsakius laukiama komandos');
select bandymas.lygu(jsonb_array_length(public.support_due() -> 'questions'), 0, 'atsakyta nebelaukia');
select bandymas.kaip('k.adm');
select bandymas.lygu(jsonb_array_length(public.support_due() -> 'answers'), 1, 'komandai laukia atsakymas');
select public.support_seen('kita');
select bandymas.lygu(jsonb_array_length(public.support_due() -> 'answers'), 0, 'perskaityta');
select public.support_done(bandymas.z('q')::bigint, false, true);
select bandymas.lygu(public.support_list('kita') -> 0 ->> 'state', 'done', 'komanda pazymi issprestu');
select public.support_reply(bandymas.z('q')::bigint, false, 'Vis dėlto neveikia.');
select bandymas.lygu(public.support_list('kita') -> 0 ->> 'state', 'new', 'parasius vel atidaroma');
select bandymas.lygu(jsonb_array_length(public.support_list('kita') -> 0 -> 'msgs'), 3, 'visas pokalbis');

-- 3. Pasiulymai
select bandymas.draudziama(format($$select public.support_to_idea(%s, 'Pavadinimas', '')$$, bandymas.z('q')), 'denied', 'komanda klausimo i pasiulymus nekelia');
insert into z select 'i', public.idea_add('kita', 'mis', 'Misijos kopijavimas', 'Kita komanda nori kopijuoti.');
select bandymas.draudziama($$select public.idea_add(null, null, 'Platformos', '')$$, 'denied', 'platformos vardu nesiulo');
select bandymas.lygu(public.idea_list('kita') -> 0 -> 'votes', '1'::jsonb, 'savo balsas iskaitytas');
select bandymas.kaip('t.adm');
select bandymas.lygu(public.idea_list('trecia'), '[]'::jsonb, 'nepaviesinto kitos nemato');
select bandymas.draudziama(format($$select public.idea_vote('trecia', %s, true)$$, bandymas.z('i')), 'denied', 'uz nepaviesinta nebalsuojama');
select bandymas.draudziama(format($$select public.idea_save(%s, 1, 'Xxx', '', 'new', true, '')$$, bandymas.z('i')), 'denied', 'komanda neviesina');
select bandymas.kaip('b.plat');
select bandymas.lygu(public.support_due() -> 'ideas', '1'::jsonb, 'naujas pasiulymas laukia');
select public.idea_save(bandymas.z('i')::bigint, 1, 'Misijos kopijavimas', 'Kopijuoti ankstesnę misiją.', 'planned', true, 'Darysime vasarį.');
select bandymas.draudziama(format($$select public.idea_save(%s, 1, 'Xxx', '', 'new', true, '')$$, bandymas.z('i')), 'conflict', 'sena versija neperraso');
insert into z select 'i2', public.support_to_idea(bandymas.z('q')::bigint, 'Aiškesnis mygtukas', '');
select bandymas.draudziama(format($$select public.support_to_idea(%s, 'Dar kartą', '')$$, bandymas.z('q')), 'conflict', 'i pasiulymus tik karta');
select bandymas.kaip('t.adm');
select bandymas.lygu((select jsonb_agg(k order by k) from jsonb_object_keys(public.idea_list('trecia') -> 0) k), '["at", "id", "mine", "module", "note", "public", "state", "text", "title", "voted", "votes"]'::jsonb, 'nematyti, kas pasiule');
select bandymas.lygu(public.idea_list('trecia')::text ~* 'kita|k\.adm', false, 'komandos vardo nera');
select public.idea_vote('trecia', bandymas.z('i')::bigint, true), public.idea_vote('trecia', bandymas.z('i')::bigint, true);
select bandymas.lygu(public.idea_list('trecia') -> 0 -> 'votes', '2'::jsonb, 'komanda balsuoja karta');
select public.idea_vote('trecia', bandymas.z('i')::bigint, false);
select bandymas.lygu(public.idea_list('trecia') -> 0 -> 'votes', '1'::jsonb, 'balsas atsiimamas');
select bandymas.kaip('k.adm');
select bandymas.draudziama(format($$select public.idea_vote('kita', %s, false)$$, bandymas.z('i')), 'denied', 'savo pasiulymo balso neatsiima');

-- 4. Uzsaldyta aplinka: klausti galima, siulyti ir balsuoti – ne
select bandymas.kaip('b.plat');
select public.env_set_state('trecia', 'active', 'frozen');
select bandymas.kaip('t.adm');
select public.use_note('trecia', 'mis');
insert into z select 'q3', public.support_ask('trecia', null, 'Sutarties pratęsimas', 'Norime pratęsti.');
select bandymas.draudziama($$select public.idea_add('trecia', null, 'Pasiūlymas', '')$$, 'team_frozen', 'uzsaldyta nesiulo');
select bandymas.draudziama(format($$select public.idea_vote('trecia', %s, true)$$, bandymas.z('i')), 'team_frozen', 'uzsaldyta nebalsuoja');
select bandymas.kaip('b.plat');
select public.support_reply(bandymas.z('q3')::bigint, true, 'Susisieksime.');
select public.support_done(bandymas.z('q3')::bigint, true, true);
select bandymas.lygu(current_setting('lemtis.env', true), '', 'uzraktas po veiksmo vel galioja');

-- 5. Laikinai padedantis klausimu nemato kaip komandos narys, o komandos zurnalas viska rodo
select public.help_start('kita', 'Bandymas');
select bandymas.draudziama($$select public.support_ask('kita', null, 'Klausimas', 'Padedančiojo klausimas')$$, 'denied', 'padedantis komandos vardu neklausia');
reset role;
select bandymas.lygu((select string_agg(action, ',' order by id) from public.audit_log where team_id = 'kita' and (action like 'sup_%' or action like 'idea_%')), 'sup_ask,sup_reply,sup_done,sup_reply,idea_new,idea_state,idea_from', 'viskas zurnale');
set local role anon;
select bandymas.draudziama('select public.support_due()', 'permission denied', 'neprisijunges nieko negauna');
rollback;
