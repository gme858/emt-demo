-- Misijos užduočių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/uzduotys.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3}'), bandymas.zmogus('b.vad', '{"mis":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kitas', '{"mis":3}', false, 'kita'),
  bandymas.zmogus('b.saug', '{}'), bandymas.zmogus('b.gyd', '{}'), bandymas.zmogus('b.log', '{}'), bandymas.zmogus('b.sal', '{}');
do $$ declare x record; i text; begin
  for x in select * from (values ('saug', 'Saugumo karininkas', 'saugumas', 'b.saug'), ('gyd', 'Gydytojas', 'gydytojas', 'b.gyd'), ('log', 'Logistas', 'logistas', 'b.log'), ('sal', 'Šalia', 'logistas', 'b.sal'), ('be', 'Be paskyros', 'gydytojas', null)) v(k, n, r, u) loop
    insert into public.crew (team_id, name, role, user_id) values ('lt-emt', x.n, x.r, bandymas.id(x.u)) returning id into i;
    insert into bandymas.k values (x.k, i);
  end loop; end $$;
select bandymas.kaip('b.adm');
insert into bandymas.k select k, public.create_mission('lt-emt', 'misija', 'B misija ' || k, 'Šalis', '', current_date, '') from unnest(array['m', 'kita']) k;
reset role;
insert into public.team_picks (mission_id, no, crew_id, post, state, by_name) select bandymas.g('m'), 1, bandymas.g(k), r, 'confirmed', 'b' from (values ('saug', 'saugumas'), ('gyd', 'gydytojas'), ('log', 'logistas'), ('be', 'gydytojas')) v(k, r);
create function bandymas.st() returns jsonb language sql as $$ select public.job_state(bandymas.g('m')) $$;
create function bandymas.nauja(k text, p jsonb) returns void language plpgsql as $$
begin perform public.job_save(bandymas.g('m'), null, null, jsonb_build_object('name', k) || p); perform bandymas.irasyti(k); end $$;
create function bandymas.irasyti(k text) returns void language sql security definer as $$ insert into bandymas.k select $1, id from public.mission_jobs where name = $1 $$;
create function bandymas.diena(d integer) returns date language sql security definer as $$ select private.job_day(bandymas.g('m')) + d $$;
create function bandymas.zym(k text, b text, pr text default '', d integer default 0) returns void language sql as $$ select public.job_mark(bandymas.g(k), bandymas.diena(d), b, pr) $$;
create function bandymas.zen(k text) returns public.mission_job_marks language sql security definer as $$ select * from public.mission_job_marks where job_id = bandymas.g(k) order by day desc limit 1 $$;
create function bandymas.turi(k text) returns boolean language sql as $$ select exists (select 1 from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'name' = k) $$;

-- Skyrimas
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.st()', 'mission_not_found', 'kitos komandos žmogus nemato');
select bandymas.kaip('b.sal'); select bandymas.draudziama('select bandymas.st()', 'mission_not_found', 'nevykstantis narys nemato');
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select bandymas.nauja(''x'', ''{}'')', 'denied', 'narys užduočių neskiria');
select bandymas.kaip('b.mato'); select bandymas.draudziama('select bandymas.nauja(''x'', ''{}'')', 'denied', 'stebėtojas neskiria');
select bandymas.kaip('b.keicia');
select bandymas.nauja('Gydytojams', '{"role":"gydytojas","due_at":"2020-01-01T10:00:00Z"}'), bandymas.nauja('Logistui', jsonb_build_object('crew', bandymas.g('log'))), bandymas.nauja('Visiems', '{}'), bandymas.nauja('Kasdien', '{"daily":true,"at_time":"00:00","role":"gydytojas"}');
reset role; select bandymas.lygu((select from_day from public.mission_jobs where name = 'Kasdien'), bandymas.diena(1), 'praėjus laikui kasdienė prasideda rytoj'); update public.mission_jobs set from_day = from_day - 1 where name = 'Kasdien'; select bandymas.kaip('b.keicia');
select bandymas.draudziama('select bandymas.nauja('' '', ''{}'')', 'job_name', 'reikia pavadinimo');
select bandymas.draudziama('select bandymas.nauja(''y'', ''{"daily":true}'')', 'job_time', 'kasdienei reikia laiko');
select bandymas.draudziama($$select bandymas.nauja('y', '{"role":"nera"}')$$, 'bad_request', 'nežinoma rolė');
select bandymas.draudziama($$select bandymas.nauja('y', jsonb_build_object('crew', bandymas.g('sal')))$$, 'not_going', 'nevykstančiam neskiriama');
select bandymas.draudziama($$select public.job_add(bandymas.g('m'), '[{"name":"a","daily":true,"at_time":"08:00"},{"name":"b","daily":true}]')$$, 'job_time', 'kelios iš karto: suklydus nepridedama nė viena');
select bandymas.lygu(jsonb_array_length(bandymas.st() -> 'jobs'), 4, 'nepridėta nė viena');
select bandymas.lygu(public.job_brief(bandymas.g('m')) ->> 'open', '4', 'laukia keturių');
select bandymas.draudziama('select count(*) from public.mission_jobs', 'permission denied', 'lentelė tiesiogiai neprieinama');

-- Kas mato ir žymi
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.turi('Gydytojams') and bandymas.turi('Visiems') and bandymas.turi('Kasdien') and not bandymas.turi('Logistui'), true, 'narys mato savo rolės ir visos komandos užduotis');
select bandymas.lygu(bandymas.st() -> 'people', 'null'::jsonb, 'žmonių sąrašo narys negauna');
select bandymas.draudziama('select bandymas.zym(''Logistui'', ''done'')', 'denied', 'svetimos nepažymi');
select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') -> 'jobs'), 2, 'Mano darbuose tik rolei ar žmogui skirtos');
select bandymas.lygu(public.my_work('lt-emt') #>> '{jobs,0,late}', 'true', 'praėjęs terminas rodomas kaip vėlavimas');
select bandymas.draudziama('select bandymas.zym(''Gydytojams'', ''not'')', 'need_reason', 'neatliktai reikia priežasties');
select bandymas.zym('Gydytojams', 'not', 'Nėra ryšio'); select bandymas.lygu((bandymas.zen('Gydytojams')).note, 'Nėra ryšio', 'neatlikta su priežastimi');
select bandymas.zym('Gydytojams', 'done'); select bandymas.zym('Kasdien', 'done');
select bandymas.lygu(public.my_work('lt-emt') -> 'jobs', null::jsonb, 'atlikus nebelaukia');
select bandymas.draudziama('select bandymas.zym(''Kasdien'', ''done'', '''', -1)', 'job_day', 'iki sukūrimo dienos žymėti negalima');
select bandymas.draudziama('select bandymas.zym(''Kasdien'', ''done'', '''', 1)', 'job_day', 'rytojaus žymėti negalima');
select bandymas.kaip('b.keicia'); select bandymas.zym('Kasdien', 'done'); select bandymas.lygu((bandymas.zen('Kasdien')).by_name, 'b.gyd', 'pakartojus lieka pirmojo vardas');
select bandymas.zym('Kasdien', 'open'); select bandymas.lygu(public.job_brief(bandymas.g('m')) ->> 'late', '1', 'nuėmus žymę vėl laukia');
reset role; update public.mission_jobs set from_day = from_day - 3 where name = 'Kasdien';
select bandymas.kaip('b.gyd'); select bandymas.zym('Kasdien', 'done', '', -1); select bandymas.draudziama('select bandymas.zym(''Kasdien'', ''done'', '''', -2)', 'job_day', 'senesnės nei vakar nepažymi');
select bandymas.kaip('b.log'); select bandymas.zym('Logistui', 'done'); select bandymas.zym('Visiems', 'done');
select bandymas.kaip('b.mato'); select bandymas.lygu(jsonb_array_length(bandymas.st() -> 'jobs'), 4, 'stebėtojas mato visas'); select bandymas.draudziama('select bandymas.zym(''Visiems'', ''open'')', 'denied', 'stebėtojas nežymi');

-- Keitimas ir pašalinimas
select bandymas.kaip('b.keicia');
select public.job_save(bandymas.g('m'), bandymas.g('Logistui'), 1, jsonb_build_object('name', 'Logistui', 'role', 'logistas'));
select bandymas.draudziama($$select public.job_save(bandymas.g('m'), bandymas.g('Logistui'), 1, '{"name":"X"}')$$, 'conflict', 'senos versijos nepakeičia');
select public.job_save(bandymas.g('m'), bandymas.g('Visiems'), 1, '{"active":false}'); select bandymas.lygu(bandymas.turi('Visiems'), false, 'išjungta nebesirodo');
reset role; select bandymas.lygu((select count(*)::int from public.mission_job_marks where job_id = bandymas.g('Visiems')), 1, 'žymėjimas lieka');
select bandymas.lygu((select count(*)::int from public.mission_log where mission_id = bandymas.g('m') and detail #>> '{job,name}' = 'Kasdien' and detail #>> '{job,what}' = 'done'), 0, 'kasdienių atlikimas žurnalo neužgožia');
select bandymas.lygu(private.closing_open(bandymas.g('m')) ->> 'jobs', '0', 'uždarant kasdienės neskaičiuojamos');
-- Paruošti sąrašai
reset role; insert into public.job_templates values ('lt-emt', 'bandymas', 1, 'Bandomasis', '[{"name":"a"}]');
select bandymas.kaip('b.gyd'); select bandymas.draudziama($$select public.job_templates(bandymas.g('m'))$$, 'denied', 'narys paruoštų sąrašų negauna');
select bandymas.draudziama('select count(*) from public.job_templates', 'permission denied', 'sąrašų lentelė tiesiogiai neprieinama');
select bandymas.kaip('b.kitas'); select bandymas.draudziama($$select public.job_templates(bandymas.g('m'))$$, 'mission_not_found', 'kita komanda sąrašų negauna');
select bandymas.kaip('b.keicia'); select bandymas.lygu(public.job_templates(bandymas.g('m')) #>> '{0,name}', 'Bandomasis', 'skiriantis sąrašus gauna');
reset role; insert into bandymas.k select 'visu', count(*)::text from public.mission_jobs;
select bandymas.kaip('b.gyd'); select bandymas.draudziama($$select public.job_list(bandymas.g('m'), 'Statymas', '[{"name":"a"}]')$$, 'denied', 'narys sąrašo neprideda');
select bandymas.kaip('b.kitas'); select bandymas.draudziama($$select public.job_list(bandymas.g('m'), 'Statymas', '[{"name":"a"}]')$$, 'mission_not_found', 'kitos komandos žmogus sąrašo neprideda');
select bandymas.kaip('b.keicia');
select bandymas.draudziama($$select public.job_list(bandymas.g('m'), ' ', '[{"name":"a"}]')$$, 'job_list', 'sąrašui reikia pavadinimo');
select bandymas.draudziama($$select public.job_list(bandymas.g('m'), 'Statymas', '[{"name":"a"},{"name":""}]')$$, 'job_name', 'darbui reikia pavadinimo');
select bandymas.draudziama($$select public.job_list(bandymas.g('m'), 'Statymas', '[{"name":"a","role":"nera"}]')$$, 'bad_request', 'nežinomos rolės nepriima');
select public.job_list(bandymas.g('m'), 'Statymas', '[{"name":"S1","role":"gydytojas"},{"name":"S2","role":"logistas"},{"name":"S3","role":"gydytojas"},{"name":"S4"}]');
select bandymas.draudziama($$select public.job_list(bandymas.g('m'), 'statymas', '[{"name":"a"}]')$$, 'job_list_have', 'to paties pavadinimo sąrašo antrą kartą neprideda');
select bandymas.lygu((select string_agg(x ->> 'name', ',' order by (x ->> 'step')::int) from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'list' = 'Statymas'), 'S1,S2,S3,S4', 'sąrašas išlaiko eilę');
select bandymas.irasyti('S1'); select bandymas.irasyti('S2'); select bandymas.irasyti('S3');
select bandymas.kaip('b.gyd');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'list' = 'Statymas'), 4, 'narys mato visą sąrašą');
select bandymas.lygu((select string_agg(x ->> 'name', ',') from jsonb_array_elements(public.my_work('lt-emt') -> 'jobs') x where x ->> 'name' like 'Statymas%'), 'Statymas: S1', 'Mano darbuose tik artimiausias savo darbas');
select bandymas.draudziama('select bandymas.zym(''S2'', ''done'')', 'denied', 'svetimo sąrašo darbo nepažymi');
select bandymas.draudziama($$select public.job_list_off(bandymas.g('m'), 'Statymas')$$, 'denied', 'narys sąrašo neišima');
select bandymas.zym('S1', 'done');
select bandymas.lygu((select string_agg(x ->> 'name', ',') from jsonb_array_elements(public.my_work('lt-emt') -> 'jobs') x where x ->> 'name' like 'Statymas%'), 'Statymas: S3', 'atlikus rodomas kitas');
select bandymas.draudziama($$select public.job_list_add(bandymas.g('m'), 'Statymas', 1, '{"name":"x"}')$$, 'denied', 'narys savo darbo į sąrašą neįterpia');
select bandymas.kaip('b.keicia');
select bandymas.draudziama($$select public.job_list_add(bandymas.g('m'), 'Nėra', 1, '{"name":"x"}')$$, 'conflict', 'nesamo sąrašo nepapildo');
select bandymas.draudziama($$select public.job_list_add(bandymas.g('m'), 'Statymas', 5, '{"name":"x"}')$$, 'conflict', 'nesamos vietos nepriima');
select bandymas.draudziama($$select public.job_list_add(bandymas.g('m'), 'Statymas', 1, '{"name":" "}')$$, 'job_name', 'savam darbui reikia pavadinimo');
select public.job_list_add(bandymas.g('m'), 'Statymas', 4, '{"name":"S5","roles":["logistas"]}');
select bandymas.lygu((select string_agg(x ->> 'name', ',' order by (x ->> 'step')::int) from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'list' = 'Statymas'), 'S1,S2,S3,S4,S5', 'savas darbas gale');
select public.job_list_add(bandymas.g('m'), 'Statymas', 0, '{"name":"S0"}');
select bandymas.lygu((select string_agg(x ->> 'name' || (x ->> 'step'), ',' order by (x ->> 'step')::int) from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'list' = 'Statymas'), 'S01,S12,S23,S34,S45,S56', 'savas darbas pradžioje, kiti pasislenka');
select public.job_save(bandymas.g('m'), bandymas.g('S2'), 2, '{"name":"S2 kitaip"}'); select bandymas.lygu((select x ->> 'step' from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'name' = 'S2 kitaip'), '3', 'pakeistas darbas lieka savo vietoje');
select public.job_list_off(bandymas.g('m'), 'Statymas');
select bandymas.lygu((select string_agg(x ->> 'name', ',') from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'list' = 'Statymas'), 'S1', 'išėmus sąrašą lieka tik pažymėti');
select bandymas.draudziama($$select public.job_list_off(bandymas.g('m'), 'Statymas')$$, 'conflict', 'nebėra ko išimti');
reset role; select bandymas.lygu((select count(*)::int from public.mission_jobs), bandymas.g('visu')::int + 6, 'niekas neištrinta');
select bandymas.lygu(has_function_privilege('anon', 'public.job_list(text,text,jsonb)', 'execute') or has_function_privilege('anon', 'public.job_list_off(text,text)', 'execute'), false, 'neprisijungęs sąrašų nekviečia');

-- Kelioms rolėms ir keliems žmonėms
select bandymas.kaip('b.keicia');
select bandymas.nauja('Skambutis', jsonb_build_object('roles', '["vadovas","gydytojas","gydytojas"]'::jsonb, 'crew_ids', jsonb_build_array(bandymas.g('log'))));
select bandymas.nauja('Dviem rolėms', '{"roles":["saugumas","logistas"]}');
select bandymas.lygu((select (x ->> 'roles') || (x ->> 'who') from jsonb_array_elements(bandymas.st() -> 'jobs') x where x ->> 'name' = 'Skambutis'), '["gydytojas", "vadovas"]["Logistas"]', 'pasirinktos kelios rolės ir žmogus');
select bandymas.draudziama($$select bandymas.nauja('x', '{"roles":["vadovas","nera"]}')$$, 'bad_request', 'nežinomos rolės tarp kelių nepriima');
select bandymas.draudziama($$select bandymas.nauja('x', '{"roles":"vadovas"}')$$, 'bad_request', 'rolės turi būti sąrašas');
select bandymas.draudziama($$select bandymas.nauja('x', jsonb_build_object('crew_ids', jsonb_build_array(bandymas.g('log'), bandymas.g('sal'))))$$, 'not_going', 'nevykstančio žmogaus tarp kelių nepriima');
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.turi('Skambutis') and not bandymas.turi('Dviem rolėms'), true, 'narys mato pagal vieną iš rolių');
select bandymas.lygu(exists (select 1 from jsonb_array_elements(public.my_work('lt-emt') -> 'jobs') x where x ->> 'name' = 'Skambutis'), true, 'ji yra ir Mano darbuose');
select bandymas.draudziama('select bandymas.zym(''Dviem rolėms'', ''done'')', 'denied', 'ne savo rolių užduoties nepažymi');
select bandymas.kaip('b.log'); select bandymas.lygu(bandymas.turi('Skambutis') and bandymas.turi('Dviem rolėms'), true, 'žmogus mato ir vardu, ir pagal rolę'); select bandymas.zym('Skambutis', 'done');
select bandymas.kaip('b.gyd'); select bandymas.lygu(exists (select 1 from jsonb_array_elements(public.my_work('lt-emt') -> 'jobs') x where x ->> 'name' = 'Skambutis'), false, 'vienam pažymėjus kitiems nebelaukia');
reset role; insert into public.mission_jobs (mission_id, name, daily, role, from_day, made_name) values (bandymas.g('m'), 'Sena', false, 'gydytojas', current_date, 'b'); select bandymas.irasyti('Sena');
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.turi('Sena'), true, 'anksčiau vienai rolei skirta užduotis lieka');
select bandymas.kaip('b.keicia'); select public.job_save(bandymas.g('m'), bandymas.g('Sena'), 1, '{"name":"Sena","roles":["logistas"]}');
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.turi('Sena'), false, 'pakeitus senosios rolės nebelieka');
select bandymas.kaip('b.keicia'); select public.job_save(bandymas.g('m'), bandymas.g('Sena'), 2, '{"active":false}');

reset role; insert into public.team_modules_off (team_id, module) values ('lt-emt', 'mis');
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select bandymas.st()', 'module_off', 'išjungus Misijas užduočių nėra'); select bandymas.lygu(public.my_work('lt-emt') -> 'jobs', null::jsonb, 'ir Mano darbuose');
reset role; update public.team_modules_off set off = false;
insert into public.mission_closings (mission_id, closed_at, ended_on, by_name) values (bandymas.g('m'), now(), current_date, 'b');
select bandymas.kaip('b.keicia'); select bandymas.draudziama('select bandymas.zym(''Kasdien'', ''done'')', 'mission_closed', 'uždarytos misijos užduotys nekeičiamos');
rollback;
