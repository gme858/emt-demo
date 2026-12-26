-- Svečio prisijungimo bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Pabaigoje svečio vardu iškviečiamos VISOS viešos funkcijos ir perskaitomos visos lentelės: naujas modulis, kuris svečiui ką nors parodytų, bandymo nepraeis.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/sveciai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end,
    'amr', case when kodas then jsonb_build_array(jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)) end)::text, true);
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
create function bandymas.siandien() returns date language sql stable security definer as $$ select private.today() $$;


insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.adm', '{"mok":3,"mis":3,"kom":3,"atr":3,"inv":3,"bib":3}'), bandymas.zmogus('b.instr', '{"mok":2}'), bandymas.zmogus('b.med'), bandymas.zmogus('b.svet', '{"mok":3}', true, 'kita');
insert into public.crew (id, team_id, name, role, user_id) values ('b1', 'lt-emt', 'B Medikas', 'gydytojas', bandymas.id('b.med'));
create function bandymas.d(n integer) returns text language sql stable security definer as $$ select (private.today() + n)::text $$;
create function bandymas.kv(p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object('title', 'Kraujavimo stabdymas', 'org', 'Apsimetėlis', 'from', bandymas.d(20), 'by', bandymas.d(5)) || p $$;
create function bandymas.sv(vardas text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_guests_state('lt-emt')) x where x ->> 'name' = vardas $$;
create function bandymas.savas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.my_guest() -> 'calls') x where x ->> 'id' = c $$;
create function bandymas.sv_v(c text) returns integer language sql as $$ select (bandymas.savas(c) ->> 'version')::int $$;
create function bandymas.vienas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_calls_state('lt-emt')) x where x ->> 'id' = c $$;
create function bandymas.v(c text) returns integer language sql as $$ select (bandymas.vienas(c) ->> 'version')::int $$;
create function bandymas.maisa(r text) returns text language sql as $$ select encode(sha256(convert_to(r, 'UTF8')), 'hex') $$;
-- Tas pats kelias kaip funkcijoje „team“: join_start, tada paskyra
create function bandymas.jungtis(raktas text, vardas text) returns void language plpgsql security definer as $$ begin perform public.join_start(bandymas.maisa(raktas), vardas); insert into auth.users (id, email) values (gen_random_uuid(), vardas || '@emt.invalid'); end $$;

-- Kas gali pakviesti svečią
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_guest_save('lt-emt', null, null, jsonb_build_object('name', 'S', 'org', 'O', 'until', bandymas.d(30)))$$, 'denied', 'svecia kviecia tik Mokymu administratorius');
select bandymas.draudziama($$select public.training_guests_state('lt-emt')$$, 'denied', 'sveciu sarasa mato tik Mokymu administratorius');
select bandymas.kaip('b.adm');
select bandymas.draudziama($$select public.training_guest_save('lt-emt', null, null, jsonb_build_object('name', 'S', 'org', 'O', 'until', bandymas.d(500)))$$, 'guest_until', 'prieiga ne ilgesne nei metai');
select bandymas.draudziama($$select public.training_guest_save('lt-emt', null, null, '{"name": "S", "org": "O"}')$$, 'guest_until', 'galiojimo pabaiga butina');
insert into bandymas.k select 'g', public.training_guest_save('lt-emt', null, null, jsonb_build_object('name', 'S Lektorius', 'org', 'Mokymų įmonė', 'until', bandymas.d(30)));
insert into bandymas.k select 'g2', public.training_guest_save('lt-emt', null, null, jsonb_build_object('name', 'S Kitas', 'org', 'Kita įmonė', 'until', bandymas.d(30)));
insert into bandymas.k select 'r', public.training_guest_invite(bandymas.g('g'));
insert into bandymas.k select 'r2', public.training_guest_invite(bandymas.g('g2'));
select bandymas.draudziama($$select public.join_info(bandymas.maisa(bandymas.g('r')))$$, 'permission', 'nuoroda tikrina tik serverio funkcija');

-- Paskyra
reset role;
select bandymas.lygu(public.join_info(bandymas.maisa(bandymas.g('r'))) ->> 'team', 'Lietuvos EMT', 'nuoroda parodo, kas kviecia') where (select name from public.teams where id = 'lt-emt') = 'Lietuvos EMT';
select bandymas.draudziama($$select public.join_info(bandymas.maisa('ne tas'))$$, 'bad_link', 'neteisinga nuoroda negalioja');
select bandymas.draudziama($$select public.join_start(bandymas.maisa(bandymas.g('r')), 'b.med')$$, 'taken', 'uzimtas vardas netinka');
select bandymas.jungtis(bandymas.g('r'), 's.lekt'), bandymas.jungtis(bandymas.g('r2'), 's.kitas');
select bandymas.lygu((select count(*) from public.team_people where user_id in (bandymas.id('s.lekt'), bandymas.id('s.kitas'))), 0::bigint, 'svecias i komanda neitraukiamas');
select bandymas.draudziama($$select public.join_info(bandymas.maisa(bandymas.g('r')))$$, 'bad_link', 'nuoroda vienkartine');

-- Savi mokymai
select bandymas.kaip('s.lekt', false);
select bandymas.lygu(public.my_guest() ->> 'org', 'Mokymų įmonė', 'svecias mato savo puslapi be kodo is telefono');
insert into bandymas.k select 'c', public.guest_call_save(null, null, bandymas.kv('{"who": "medic"}'), 'programa.pdf', encode('%PDF-1.4 tariamas', 'base64'));
select bandymas.lygu(bandymas.savas(bandymas.g('c')) ->> 'org', 'Mokymų įmonė', 'kitos organizacijos vardu svecias nerasys');
select bandymas.lygu(bandymas.savas(bandymas.g('c')) ->> 'who', 'all', 'kam skirta, svecias nesprendzia');
select bandymas.lygu(public.guest_call_file(bandymas.g('c')) ->> 'name', 'programa.pdf', 'savo faila svecias atidaro');
select bandymas.kaip('s.kitas', false);
select bandymas.lygu(public.my_guest() -> 'calls', '[]', 'kitas svecias jo mokymu nemato');
select bandymas.draudziama($$select public.guest_call_file(bandymas.g('c'))$$, 'denied', 'kito svecio failo neatidaro');
select bandymas.draudziama($$select public.guest_call_save(bandymas.g('c'), 1, bandymas.kv())$$, 'denied', 'kito svecio mokymu nekeicia');
select bandymas.draudziama($$select public.guest_call_to(bandymas.g('c'), 1, 'offered')$$, 'denied', 'kito svecio mokymu nepateikia');
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.vienas(bandymas.g('c')), null, 'nepateikto juodrascio komanda nemato');
select bandymas.draudziama($$select public.training_call_file(bandymas.g('c'))$$, 'call_gone', 'nepateikto juodrascio failo komanda neatidaro');
select bandymas.draudziama($$select public.training_call_to(bandymas.g('c'), 1, 'open')$$, 'denied', 'nepateikto komanda neskelbia');

-- Pateikimas, grazinimas, patvirtinimas
select bandymas.kaip('s.lekt', false);
select bandymas.draudziama($$select public.guest_call_to(bandymas.g('c'), bandymas.sv_v(bandymas.g('c')), 'open')$$, 'bad_request', 'pats svecias nariams nepaskelbia');
select public.guest_call_to(bandymas.g('c'), bandymas.sv_v(bandymas.g('c')), 'offered');
select bandymas.draudziama($$select public.guest_call_save(bandymas.g('c'), bandymas.sv_v(bandymas.g('c')), bandymas.kv())$$, 'bad_request', 'pateikto nebekeicia, kol neatsiima');
select bandymas.kaip('b.med'); select bandymas.lygu(public.my_calls(), '[]', 'iki patvirtinimo nariai nemato');
select bandymas.kaip('b.instr');
select bandymas.lygu(public.my_work('lt-emt') #>> '{calls,0,do}', 'check', 'pasiulymas laukia Mano darbuose');
select bandymas.draudziama($$select public.training_call_back(bandymas.g('c'), bandymas.v(bandymas.g('c')), ' ')$$, 'proof_note', 'grazinant butina priezastis');
select public.training_call_back(bandymas.g('c'), bandymas.v(bandymas.g('c')), 'Netinka data');
select bandymas.kaip('s.lekt', false);
select bandymas.lygu(bandymas.savas(bandymas.g('c')) ->> 'back', 'Netinka data', 'svecias mato, kodel grazinta');
select public.guest_call_to(bandymas.g('c'), bandymas.sv_v(bandymas.g('c')), 'offered');
select bandymas.kaip('b.instr');
select public.training_call_save('lt-emt', bandymas.g('c'), bandymas.v(bandymas.g('c')), bandymas.kv('{"who": "medic"}'));
select bandymas.lygu(bandymas.vienas(bandymas.g('c')) ->> 'org' || ' ' || (bandymas.vienas(bandymas.g('c')) ->> 'who'), 'Mokymų įmonė medic', 'komanda nurodo, kam skirta, organizacija lieka svecio');
select public.training_call_to(bandymas.g('c'), bandymas.v(bandymas.g('c')), 'open');
select bandymas.kaip('b.med'); select public.my_call_answer(bandymas.g('c'), 'yes', 'Slapta pastaba');
select bandymas.kaip('b.instr'); select public.training_call_pick(bandymas.g('c'), 'b1', true); select public.training_call_tell(bandymas.g('c'), bandymas.v(bandymas.g('c')));
select bandymas.kaip('s.lekt', false);
select bandymas.lygu((bandymas.savas(bandymas.g('c')) #>> '{n,yes}')::int, 1, 'svecias mato, kiek nori dalyvauti');
select bandymas.lygu(public.my_guest()::text ~ 'B Medikas|Slapta', false, 'vardu ir pastabu svecias nemato');
select bandymas.draudziama($$select public.guest_call_save(bandymas.g('c'), bandymas.sv_v(bandymas.g('c')), bandymas.kv())$$, 'bad_request', 'paskelbtu mokymu svecias nebekeicia');
select bandymas.kaip('b.instr'); select public.training_call_share(bandymas.g('c'), bandymas.v(bandymas.g('c')), true);
select bandymas.kaip('s.lekt', false);
select bandymas.lygu(bandymas.savas(bandymas.g('c')) -> 'names', '["B Medikas"]', 'komandai leidus svecias mato vykstanciu vardus');
select bandymas.lygu(public.my_guest()::text ~ 'Slapta', false, 'pastabu nemato ir tada');

-- Svecio vardu: visos lenteles ir visos funkcijos. Kad butu ka matyti, sukuriama misija ir kitu duomenu
select bandymas.kaip('b.adm');
insert into bandymas.k select 'mis', x from (select public.create_mission('lt-emt', 'misija', 'B Misija', 'Latvija', 'Ryga', current_date, 'x', 'Europe/Riga')::text x) q;
reset role; insert into public.candidates (id, team_id, name, role, stage) values ('bk', 'lt-emt', 'B Kandidatas', 'gydytojas', 'pokalbis');
select bandymas.kaip('s.lekt', false);
do $$
declare x record; n bigint;
begin
  for x in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm') and has_table_privilege('authenticated', c.oid, 'select') loop
    execute format('select count(*) from public.%I', x.relname) into n;
    if n > (case x.relname when 'members' then 1 when 'modules' then 1000 when 'mission_stages' then 1000 else 0 end) then raise exception 'NEPAVYKO: svecias mato lentele % (%)', x.relname, n; end if;
  end loop;
  raise notice 'gerai: lentelese svecias mato tik save';
end $$;
do $$
declare f record; s text; a text; r text; n integer := 0; blogai text := '';
  /* Sios skirtos paciam zmogui: kalba, spalvos, savo pranesimas, savo paskyra. Kiekviena perziureta */
  savos text[] := '{my_guest,guest_call_save,guest_call_to,guest_call_file,my_access,password_changed,save_lang,save_theme,login_failed,notice_read}';
begin
  for f in select p.oid, p.proname, p.prorettype::regtype::text ret, p.proretset, p.pronargs, p.proargnames, p.proargtypes::oid[] t from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and has_function_privilege('authenticated', p.oid, 'execute') and p.proname <> all (savos) and p.prorettype <> 'trigger'::regtype loop
    foreach s in array array[bandymas.g('mis'), 'b1', 'bk', bandymas.g('c'), 'lt-emt'] loop
      select coalesce(string_agg(case when f.proargnames[i] = 'p_team' then '''lt-emt''' when format_type(f.t[i - 1], null) = 'text' then quote_literal(s) when format_type(f.t[i - 1], null) = 'integer[]' then '''{1}''' when format_type(f.t[i - 1], null) ~ 'int|numeric' then '1' when format_type(f.t[i - 1], null) = 'boolean' then 'true'
        when format_type(f.t[i - 1], null) = 'date' then 'current_date' when format_type(f.t[i - 1], null) ~ 'timestamp' then 'now()' when format_type(f.t[i - 1], null) = 'uuid' then quote_literal(bandymas.id('b.med')) when format_type(f.t[i - 1], null) = 'jsonb' then '''{}''' when format_type(f.t[i - 1], null) = 'text[]' then '''{b1}''' else 'null' end || '::' || format_type(f.t[i - 1], null), ', ' order by i), '') into a from generate_series(1, f.pronargs) i;
      begin
        if f.proretset then execute format('select string_agg(q::text, '','') from public.%I(%s) q', f.proname, a) into r; else execute format('select public.%I(%s)::text', f.proname, a) into r; end if;
        n := n + 1;
        if f.ret = 'void' then blogai := blogai || f.proname || '(ivykdyta) '; exit; end if;
        if coalesce(r, '') not in ('', '[]', '{}', 'false', 'f', '0', '{"ideas": 0, "answers": [], "questions": []}') then blogai := blogai || f.proname || '=' || left(r, 120) || ' '; exit; end if;
      exception when others then null; end;
    end loop;
  end loop;
  if blogai <> '' then raise exception 'NEPAVYKO: sveciui atviros funkcijos: %', blogai; end if;
  raise notice 'gerai: ne viena kita funkcija svecio neileidzia (tusti atsakymai: %)', n;
end $$;

-- Prieigos pabaiga
select bandymas.kaip('b.adm');
select public.training_guest_active(bandymas.g('g'), (bandymas.sv('S Lektorius') ->> 'version')::int, false);
select bandymas.draudziama($$select public.training_guest_invite(bandymas.g('g'))$$, 'guest_over', 'isjungtam sveciui nuorodos neduodama');
select bandymas.kaip('s.lekt', false);
select bandymas.lygu(public.my_guest(), null, 'isjungus svecias nebemato nieko');
select bandymas.draudziama($$select public.guest_call_save(null, null, bandymas.kv())$$, 'denied', 'isjungtas nieko nekuria');
reset role; update public.training_guests set until = private.today() - 1 where id = bandymas.g('g2');
select bandymas.kaip('s.kitas', false); select bandymas.lygu(public.my_guest(), null, 'pasibaigus laikui svecias nebemato nieko');

-- Naujas slaptazodis ir apsauga, kad nuoroda nepakeistu komandos zmogaus slaptazodzio
select bandymas.kaip('b.adm');
select public.training_guest_active(bandymas.g('g'), (bandymas.sv('S Lektorius') ->> 'version')::int, true);
insert into bandymas.k select 'r3', public.training_guest_invite(bandymas.g('g'));
select bandymas.kaip('b.svet'); select bandymas.draudziama($$select public.training_guest_invite(bandymas.g('g'))$$, 'denied', 'kitos komandos administratorius svecio nekviecia');
reset role;
select bandymas.lygu(public.join_start(bandymas.maisa(bandymas.g('r3')), null) ->> 'username', 's.lekt', 'nauja nuoroda skirta tai paciai paskyrai');
select public.join_reset(bandymas.maisa(bandymas.g('r3')));
select bandymas.draudziama($$select public.join_reset(bandymas.maisa(bandymas.g('r3')))$$, 'bad_link', 'panaudota nuoroda nebegalioja');
insert into public.team_people (team_id, user_id, sys) values ('lt-emt', bandymas.id('s.lekt'), false);
select bandymas.kaip('b.adm'); select bandymas.draudziama($$select public.training_guest_invite(bandymas.g('g'))$$, 'has_rights', 'komandos zmogui svecio nuorodos neduodama');
rollback;
