-- Pacientų skundų ir blaivumo patikros bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/skundai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'));
reset role;
insert into public.team_picks (mission_id, no, crew_id, post, state, by_name) select bandymas.g('m'), 1, bandymas.g(k), r, 'confirmed', 'b' from (values ('saug', 'saugumas'), ('gyd', 'gydytojas'), ('log', 'rysiai')) v(k, r);
create function bandymas.st(q text default '', d date default null) returns jsonb language sql as $$ select public.event_state(bandymas.g('m'), d, q) $$;
create function bandymas.nauja(p jsonb) returns void language sql as $$ select public.event_save(bandymas.g('m'), null, null, p) $$;
create function bandymas.iv(s text) returns public.mission_events language sql security definer as $$ select * from public.mission_events where subject = s order by made_at desc limit 1 $$;
create function bandymas.kiek(s jsonb, k text) returns integer language sql as $$ select jsonb_array_length(s -> k) $$;
create function bandymas.inc() returns public.mission_incidents language sql security definer as $$ select * from public.mission_incidents limit 1 $$;
create function bandymas.v(p jsonb) returns text language sql as $$ select public.incident_add(bandymas.g('m'), p) $$;
create function bandymas.sk(p jsonb default '{}') returns text language sql as $$ select public.complaint_add(bandymas.g('m'), '{"country":"lt","at":"2026-01-01T08:00:00Z","place":"Klinika","what":"Ilgai laukė","who":"Registracija"}'::jsonb || p) $$;
create function bandymas.ss() returns jsonb language sql as $$ select public.complaint_state(bandymas.g('m')) $$;
create function bandymas.sid(n integer) returns text language sql security definer as $$ select id from public.mission_complaints where no = n $$;
create function bandymas.tir(seen integer, p jsonb default '{}') returns void language sql as $$ select public.complaint_study(bandymas.sid(1), seen, '{"on":"2026-01-02","by":"Vadovas","summary":"Išsiaiškinta","outcomes":[2,4],"actions":"Pridėti kėdžių"}'::jsonb || p) $$;
create function bandymas.bp(p jsonb default '{}') returns text language sql as $$ select public.sober_add(bandymas.g('m'), '{"kind":"daily","how":"alcohol","present":"3","tested":"3"}'::jsonb || p) $$;
create function bandymas.bs() returns jsonb language sql as $$ select public.sober_state(bandymas.g('m')) $$;
create function bandymas.paz(k text, w text default 'positive', did text default 'Nušalintas') returns jsonb language sql as $$ select jsonb_build_object('breaches', jsonb_build_array(jsonb_build_object('crew', bandymas.g(k), 'what', w, 'about', 'Pažeidimas', 'did', did))) $$;
create function bandymas.auto(s text) returns jsonb language sql as $$ select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(bandymas.st() -> 'auto') x where x ->> 'src' = s $$;

-- Skundai
select bandymas.kaip('b.gyd');
select bandymas.draudziama($$select bandymas.sk('{"country":"Lietuva"}')$$, 'complaint_country', 'šalis dviem raidėmis');
select bandymas.draudziama($$select bandymas.sk('{"what":" "}')$$, 'complaint_what', 'reikia aprašymo');
select bandymas.draudziama($$select bandymas.sk('{"place":""}')$$, 'complaint_place', 'reikia vietos');
select bandymas.draudziama($$select bandymas.sk('{"at":"2199-01-01T00:00:00Z"}')$$, 'event_future', 'ateities laiko nepriima');
select bandymas.lygu(bandymas.sk(), 'LT' || to_char(private_day, '/YY/MM/') || '01', 'numeris pagal formą') from (select (public.complaint_state(bandymas.g('m')) ->> 'today')::date private_day) x;
select bandymas.lygu(right(bandymas.sk('{"what":"Antras"}'), 3), '/02', 'numeruojama iš eilės');
select bandymas.lygu(bandymas.ss() ->> 'country', 'LT', 'šalies raidės prisimenamos');
select bandymas.lygu(bandymas.ss() #>> '{list,0,made_post}', 'gydytojas', 'pildžiusio pareigos');
select public.complaint_note(bandymas.sid(1), 'Žmogus grįžo');
select bandymas.lygu(jsonb_array_length(bandymas.ss() -> 'list') || (bandymas.ss() #>> '{list,1,state}') || jsonb_array_length(bandymas.ss() #> '{list,1,notes}'), '2new0', 'užpildęs mato savo skundus, bet ne eigą');
select bandymas.draudziama('select bandymas.tir(1)', 'denied', 'narys netiria');
select bandymas.lygu(public.my_work('lt-emt') -> 'complaints', null::jsonb, 'nariui darbo nėra');
select bandymas.kaip('b.saug'); select bandymas.lygu(jsonb_array_length(bandymas.ss() -> 'list'), 0, 'saugumo karininkas skundų nemato'); select bandymas.draudziama($$select public.complaint_note(bandymas.sid(1), 'x')$$, 'denied', 'ir nepapildo');
select bandymas.kaip('b.mato'); select bandymas.lygu(jsonb_array_length(bandymas.ss() -> 'list'), 0, 'stebėtojas nemato'); select bandymas.draudziama('select bandymas.sk()', 'denied', 'ir nepildo');
select bandymas.lygu(public.event_brief(bandymas.g('m')) -> 'complaints', 'null'::jsonb, 'nei skaičiaus');
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.ss()', 'mission_not_found', 'kita komanda nemato');
select bandymas.draudziama($$select public.complaint_note(bandymas.sid(1), 'x')$$, 'mission_not_found', 'ir nepapildo');
select bandymas.kaip('b.vad');
select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') -> 'complaints') || (public.event_brief(bandymas.g('m')) ->> 'complaints'), '22', 'vadovui laukia du');
select bandymas.lygu(jsonb_array_length(bandymas.auto('complaint')), 2, 'registre atsiranda patys');
select bandymas.lygu(bandymas.auto('complaint')::text ~ 'laukė|Registracija', false, 'registre be turinio');
select bandymas.draudziama('select bandymas.tir(0)', 'conflict', 'nematytos eigos neperrašo');
select bandymas.draudziama($$select bandymas.tir(1, '{"outcomes":[1,2]}')$$, 'complaint_both', 'negali būti ir pagrįstas, ir nepagrįstas');
select bandymas.draudziama($$select bandymas.tir(1, '{"actions":""}')$$, 'complaint_actions', 'pagrįstam reikia veiksmų');
select bandymas.draudziama($$select bandymas.tir(1, '{"summary":""}')$$, 'complaint_summary', 'išvadai reikia aprašymo');
select bandymas.draudziama($$select bandymas.tir(1, '{"by":""}')$$, 'complaint_by', 'reikia tyrusio žmogaus');
select bandymas.draudziama($$select bandymas.tir(1, '{"on":"2199-01-01"}')$$, 'complaint_on', 'tyrimo diena ne ateityje');
select bandymas.draudziama($$select bandymas.tir(1, '{"outcomes":[5]}')$$, 'bad_request', 'nežinomos išvados nepriima');
select bandymas.tir(1, '{"outcomes":[],"summary":""}'); select bandymas.lygu(bandymas.ss() #>> '{list,1,state}', 'study', 'be išvados tiriama toliau');
reset role; select bandymas.lygu(private.closing_open(bandymas.g('m')) ->> 'complaints', '2', 'uždarant misiją įspėjama'); select bandymas.kaip('b.vad');
select bandymas.tir(2); select bandymas.lygu((bandymas.ss() #>> '{list,1,state}') || (bandymas.ss() #>> '{list,1,study,outcomes}'), 'done[2, 4]', 'su išvada baigta');
select bandymas.tir(3); select bandymas.lygu(jsonb_array_length(bandymas.ss() #> '{list,1,notes}'), 3, 'be pakeitimų naujo įrašo nėra');
select bandymas.tir(3, '{"summary":"Patikslinta"}'); select bandymas.lygu(jsonb_array_length(bandymas.ss() #> '{list,1,notes}'), 4, 'kiekvienas variantas lieka');
select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') -> 'complaints'), 1, 'baigtas nebelaukia');
select bandymas.kaip('b.gyd'); select bandymas.lygu((bandymas.ss() #>> '{list,1,state}') || (bandymas.ss() #>> '{list,1,study}' is null), 'donetrue', 'užpildęs mato tik būseną');
select bandymas.draudziama('select count(*) from public.mission_complaints', 'permission denied', 'skundų lentelė tiesiogiai neprieinama');
reset role; select bandymas.draudziama('delete from public.mission_complaint_notes', 'log_locked', 'skundo eigos ištrinti negalima');

-- Blaivumo patikra
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select bandymas.bs()', 'denied', 'narys patikrų nemato'); select bandymas.draudziama('select bandymas.bp()', 'denied', 'ir neįrašo');
select bandymas.kaip('b.mato'); select bandymas.draudziama('select bandymas.bs()', 'denied', 'stebėtojas nemato');
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.bp()', 'mission_not_found', 'kita komanda neįrašo');
select bandymas.kaip('b.saug');
select bandymas.draudziama($$select bandymas.bp('{"tested":"4"}')$$, 'sober_count', 'patikrinta ne daugiau nei yra');
select bandymas.draudziama($$select bandymas.bp('{"present":"0","tested":"0"}')$$, 'sober_count', 'nulio žmonių nebūna');
select bandymas.draudziama($$select bandymas.bp('{"tested":""}')$$, 'sober_count', 'reikia skaičiaus');
select bandymas.draudziama($$select bandymas.bp('{"tested":"2"}')$$, 'sober_rest', 'reikia priežasties, kodėl ne visi');
select bandymas.draudziama($$select bandymas.bp('{"kind":"extra"}')$$, 'sober_why', 'neplaninei reikia priežasties');
select bandymas.draudziama($$select bandymas.bp('{"how":"x"}')$$, 'bad_request', 'nežinomas būdas');
select bandymas.lygu(length(bandymas.bp()) > 0, true, 'kasdienė patikra įrašyta');
select bandymas.lygu(bandymas.auto('sober') #>> '{0,tested}' || (bandymas.auto('sober') #>> '{0,present}') || (bandymas.auto('sober') #>> '{0,bad}'), '330', 'registre eilutė atsiranda pati');
select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 0, 'be pažeidimo incidento nėra');
select bandymas.draudziama($$select bandymas.bp(bandymas.paz('sal'))$$, 'not_going', 'pažeidėjas turi būti misijoje');
select bandymas.draudziama($$select bandymas.bp(bandymas.paz('log', 'x'))$$, 'sober_what', 'nežinomas pažeidimas');
select bandymas.draudziama($$select bandymas.bp(bandymas.paz('log', 'positive', ''))$$, 'sober_did', 'reikia parašyti, kas padaryta');
select bandymas.draudziama($$select bandymas.bp(bandymas.paz('log', 'refused'))$$, 'sober_match', 'atsisakęs negali būti tarp patikrintų');
select bandymas.kaip('b.keicia');
insert into bandymas.k select 'bp', bandymas.bp(bandymas.paz('log') || '{"kind":"extra","note":"Įtarimas"}');
select bandymas.lygu(bandymas.st() #>> '{incidents,0,breach,what}' || (bandymas.st() #>> '{incidents,0,who}') || (bandymas.st() #>> '{incidents,0,state}'), 'positiveLogistasopen', 'pažeidimo ataskaita sukurta pati, įrašęs ją mato');
select bandymas.lygu(bandymas.bs() #>> '{list,0,breaches,0,name}', 'Logistas', 'įrašęs mato vardą');
select bandymas.draudziama($$select public.sober_void(bandymas.g('bp'), 'Klaida')$$, 'sober_open', 'neužbaigus ataskaitos klaidinga nepažymima');
select bandymas.kaip('b.vad'); select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') -> 'incidents'), 1, 'vadovui rodoma Mano darbuose');
select bandymas.lygu((select x ->> 'bad' from jsonb_array_elements(bandymas.auto('sober')) x where x ->> 'what' = 'alcohol' and x ->> 'bad' <> '0'), '1', 'registre pažeidimų skaičius');
select bandymas.lygu(bandymas.auto('sober')::text ~ 'Logistas', false, 'registre be vardų');
select bandymas.lygu(public.event_brief(bandymas.g('m')) #>> '{sober,tested}', '3', 'misijos puslapyje šios dienos patikra');
select bandymas.kaip('b.log'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 0, 'pats pažeidėjas ataskaitos nemato'); select bandymas.lygu(jsonb_array_length(bandymas.auto('sober')), 2, 'valdymo grupė mato tik skaičius'); select bandymas.lygu(bandymas.auto('sober')::text ~ 'Logistas', false, 'be vardo');
reset role; select bandymas.lygu((select count(*)::int from public.mission_log where detail::text ~ 'Pažeidimas|Logistas'), 0, 'į stebėtojams matomą žurnalą pažeidimas nepatenka');
insert into public.mission_duty (mission_id, name, user_id, by_name, accepted_at) select bandymas.g('m'), 'b.gyd', bandymas.id('b.gyd'), 'b', now();
select bandymas.kaip('b.gyd'); select bandymas.lygu((bandymas.bs() #>> '{list,0,bad}') || jsonb_array_length(bandymas.bs() #> '{list,0,breaches}'), '10', 'budintis mato skaičių, bet ne vardus');
select bandymas.draudziama($$select public.sober_void(bandymas.g('bp'), 'Klaida')$$, 'denied', 'svetimo įrašo klaidingu nepažymi');
select bandymas.kaip('b.vad'); select public.incident_act(bandymas.st() #>> '{incidents,0,id}', 'closed', 'Klaidingas rezultatas');
select bandymas.draudziama($$select public.sober_void(bandymas.g('bp'), ' ')$$, 'need_reason', 'reikia priežasties');
select public.sober_void(bandymas.g('bp'), 'Klaida'); select bandymas.lygu(jsonb_array_length(bandymas.auto('sober')) || (bandymas.bs() #>> '{list,0,void_note}'), '1Klaida', 'klaidinga registre nerodoma, bet įrašas lieka');
select bandymas.draudziama($$select public.sober_void(bandymas.g('bp'), 'x')$$, 'conflict', 'antrą kartą nežymima');
reset role; select bandymas.draudziama('delete from public.sobriety_breaches', 'log_locked', 'pažeidimo ištrinti negalima');
select bandymas.lygu((select bool_or(has_function_privilege('anon', p.oid, 'execute')) from pg_proc p where p.proname in ('complaint_state', 'complaint_add', 'complaint_note', 'complaint_study', 'sober_state', 'sober_add', 'sober_void', 'job_list_add', 'complaint_who', 'sober_who', 'work_complaints')), false, 'neprisijungęs nieko nekviečia');
insert into public.mission_closings (mission_id, closed_at, ended_on, by_name) values (bandymas.g('m'), now(), current_date, 'b');
select bandymas.kaip('b.vad'); select bandymas.draudziama('select bandymas.sk()', 'mission_closed', 'uždarytoje misijoje skundų nepildo'); select bandymas.draudziama('select bandymas.bp()', 'mission_closed', 'ir patikrų neįrašo');
rollback;
