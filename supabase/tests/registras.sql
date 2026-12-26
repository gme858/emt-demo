-- Įvykių registro ir incidentų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/registras.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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

-- Kas įrašo ir kas mato
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.st()', 'mission_not_found', 'kitos komandos žmogus nemato');
select bandymas.kaip('b.sal'); select bandymas.draudziama('select bandymas.nauja(''{"kind":"note","subject":"x"}'')', 'mission_not_found', 'nevykstantis narys neįrašo');
select bandymas.kaip('b.mato'); select bandymas.draudziama('select bandymas.nauja(''{"kind":"note","subject":"x"}'')', 'denied', 'stebėtojas neįrašo');
select bandymas.draudziama('select bandymas.v(''{"kind":"fire","what":"x"}'')', 'denied', 'stebėtojas incidento neįrašo');
select bandymas.kaip('b.gyd');
select bandymas.nauja('{"kind":"call","dir":"in","subject":"Gydytojo skambutis","party":"Ligoninė"}');
select bandymas.lygu((bandymas.iv('Gydytojo skambutis')).made_name, 'b.gyd', 'autorius įsirašo pats');
select bandymas.lygu(abs(extract(epoch from (bandymas.iv('Gydytojo skambutis')).at - now())) < 60, true, 'laikas įsirašo pats');
select bandymas.kaip('b.log');
select bandymas.nauja('{"kind":"meet","subject":"Rytinis susirinkimas","party":"Visa komanda","body":"Aptarta diena","decisions":"Pradedame 8 val.","report":true}');
select bandymas.lygu(bandymas.kiek(bandymas.st(), 'events'), 2, 'valdymo grupės narys mato visus įrašus');
select bandymas.lygu(bandymas.st() #>> '{me,inc}', 'false', 'ryšių karininkas incidentų nesprendžia');
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'events'), 1, 'narys mato tik savo');
select bandymas.lygu(bandymas.kiek(bandymas.st('susirinkimas'), 'events'), 0, 'ir paieškoje');
select bandymas.lygu(public.event_brief(bandymas.g('m')), '{"today":null,"open":null,"sober":null,"complaints":null,"check":false}'::jsonb, 'narys skaičių negauna');
select bandymas.kaip('b.mato'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'events') + bandymas.kiek(bandymas.st(), 'auto'), 0, 'stebėtojas turinio nemato');
select bandymas.draudziama('select count(*) from public.mission_events', 'permission denied', 'lentelė tiesiogiai neprieinama');
select bandymas.draudziama('select count(*) from public.mission_incidents', 'permission denied', 'incidentų lentelė tiesiogiai neprieinama');
select bandymas.kaip('b.keicia');
select bandymas.lygu(bandymas.kiek(bandymas.st('LIGONINĖ'), 'events'), 1, 'paieška neskiria didžiųjų raidžių');
select bandymas.lygu(bandymas.kiek(bandymas.st('', private_t.d), 'events'), 0, 'vakar įrašų nėra') from (select (bandymas.st() ->> 'today')::date - 1 d) private_t;
select bandymas.lygu(public.event_brief(bandymas.g('m')) ->> 'today', '2', 'šiandienos įrašų skaičius');

-- Tikrinimas
select bandymas.draudziama('select bandymas.nauja(''{"kind":"note","subject":" "}'')', 'event_subject', 'reikia temos');
select bandymas.draudziama('select bandymas.nauja(''{"kind":"mail","subject":"x"}'')', 'bad_request', 'laiškui reikia krypties');
select bandymas.draudziama('select bandymas.nauja(''{"kind":"xx","subject":"x"}'')', 'bad_request', 'nežinoma rūšis');
select bandymas.draudziama('select bandymas.nauja(''{"kind":"note","subject":"x","at":"2199-01-01T00:00:00Z"}'')', 'event_future', 'ateities neįrašo');
select bandymas.draudziama($$select bandymas.nauja(jsonb_build_object('kind', 'note', 'subject', repeat('x', 201)))$$, 'too_long', 'per ilga tema');
select bandymas.nauja('{"kind":"start"}'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'events'), 3, 'dienos pradžiai temos nereikia');

-- Taisymas palieka ankstesnį variantą
select bandymas.kaip('b.gyd');
select bandymas.draudziama($$select public.event_save(bandymas.g('m'), (bandymas.iv('Rytinis susirinkimas')).id, 1, '{"subject":"X"}')$$, 'denied', 'svetimo netaiso');
select bandymas.draudziama($$select public.event_old((bandymas.iv('Rytinis susirinkimas')).id)$$, 'denied', 'svetimo variantų nemato');
select public.event_save(bandymas.g('m'), (bandymas.iv('Gydytojo skambutis')).id, 1, '{"dir":"out","subject":"Pataisytas"}');
select bandymas.lygu((bandymas.iv('Pataisytas')).dir || (bandymas.iv('Pataisytas')).kind, 'outcall', 'pataisyta, rūšis ta pati');
select bandymas.lygu(public.event_old((bandymas.iv('Pataisytas')).id) #>> '{0,subject}', 'Gydytojo skambutis', 'ankstesnis variantas liko');
select bandymas.draudziama($$select public.event_save(bandymas.g('m'), (bandymas.iv('Pataisytas')).id, 1, '{"dir":"in","subject":"Y"}')$$, 'conflict', 'senos versijos nepakeičia');
select public.event_save(bandymas.g('m'), (bandymas.iv('Pataisytas')).id, 2, '{"active":false}');
select bandymas.lygu(bandymas.kiek(bandymas.st(), 'events'), 0, 'išimtas nerodomas');
reset role; select bandymas.lygu((select count(*)::int from public.mission_event_old), 2, 'abu variantai lieka');
select bandymas.draudziama('update public.mission_event_old set by_name = ''x''', 'log_locked', 'variantų pakeisti negalima');
select bandymas.lygu((select count(*)::int from public.mission_log where detail ? 'event'), 2, 'taisymai pažymėti misijos pakeitimuose');
select bandymas.lygu((select string_agg(detail::text, '') from public.mission_log where detail ? 'event') ~ 'Pataisytas|skambutis', false, 'be turinio');

-- Iš kitų langų
insert into public.outings (id, mission_id, state, origin, place, purpose, way, leader_id, leave_at, back_at, made_name, left_at, last_ok) values ('o1', bandymas.g('m'), 'out', 'Bazė', 'Uostas', 't', 'foot', bandymas.g('gyd'), now(), now() + interval '1 hour', 'b', now(), now());
insert into public.outing_people (outing_id, crew_id, mission_id) values ('o1', bandymas.g('gyd'), bandymas.g('m'));
insert into public.outing_events (outing_id, mission_id, by_name, what) values ('o1', bandymas.g('m'), 'b', 'left'), ('o1', bandymas.g('m'), 'b', 'ok');
insert into public.mission_duty (mission_id, name, by_name, accepted_at) values (bandymas.g('m'), 'Budintysis', 'b', now());
select bandymas.kaip('b.log');
select bandymas.lygu((select string_agg(x ->> 'src', ',' order by x ->> 'src') from jsonb_array_elements(bandymas.st() -> 'auto') x), 'duty,outing', 'išvykimas ir budėjimas atsiranda patys, pasižymėjimai ne');
select bandymas.lygu((select x #>> '{names,0}' from jsonb_array_elements(bandymas.st() -> 'auto') x where x ->> 'src' = 'outing'), 'Gydytojas', 'matyti, kas išvyko');
select bandymas.kaip('b.gyd'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'auto'), 0, 'nariui išvykų registre nėra');

-- Incidentai
select bandymas.draudziama('select bandymas.v(''{"kind":"fire","what":" "}'')', 'incident_what', 'reikia aprašymo');
select bandymas.draudziama('select bandymas.v(''{"what":"x"}'')', 'incident_kind', 'reikia rūšies');
select bandymas.lygu(length(bandymas.v('{"kind":"traffic","what":"Atsitrenkė automobilis","place":"Kelias","help":"Vilkikas"}')) > 0, true, 'narys praneša');
select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 1, 'pranešęs narys savo mato');
select public.incident_act((bandymas.inc()).id, 'note', 'Policija atvyko');
select bandymas.draudziama('select public.incident_act((bandymas.inc()).id, ''closed'', ''x'')', 'denied', 'narys neužbaigia');
select bandymas.lygu(public.my_work('lt-emt') -> 'incidents', null::jsonb, 'nariui darbo nėra');
select bandymas.kaip('b.log'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 0, 'kitas valdymo grupės narys incidento nemato');
select bandymas.draudziama('select public.incident_act((bandymas.inc()).id, ''note'', ''x'')', 'denied', 'ir nepapildo');
select bandymas.kaip('b.keicia'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 0, 'galintis keisti misiją incidento nemato'); select bandymas.lygu(public.event_brief(bandymas.g('m')) -> 'open', 'null'::jsonb, 'nei skaičiaus');
select bandymas.kaip('b.mato'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 0, 'stebėtojas incidento nemato');
select bandymas.kaip('b.vad'); select bandymas.lygu(bandymas.kiek(bandymas.st(), 'incidents'), 1, 'vadovas mato'); select bandymas.lygu(bandymas.kiek(public.my_work('lt-emt'), 'incidents'), 1, 'ir Mano darbuose');
select bandymas.kaip('b.saug'); select bandymas.lygu(bandymas.kiek(bandymas.st('policija'), 'incidents') + bandymas.kiek(bandymas.st('vilkikas'), 'incidents') + bandymas.kiek(bandymas.st('automobilis'), 'incidents'), 1, 'saugumo karininkas randa pagal aprašymą');
select bandymas.lygu(bandymas.kiek(public.my_work('lt-emt'), 'incidents'), 1, 'saugumo karininkui rodoma Mano darbuose');
select public.incident_act((bandymas.inc()).id, 'told'); select bandymas.draudziama('select public.incident_act((bandymas.inc()).id, ''told'')', 'conflict', 'du kartus nepranešama');
select bandymas.draudziama('select public.incident_act((bandymas.inc()).id, ''closed'')', 'incident_note', 'užbaigiant reikia paaiškinimo');
reset role; select bandymas.lygu(private.closing_open(bandymas.g('m')) ->> 'incidents', '1', 'uždarant misiją įspėjama');
select bandymas.kaip('b.saug'); select public.incident_act((bandymas.inc()).id, 'closed', 'Automobilis nutemptas');
select bandymas.lygu((bandymas.inc()).state || bandymas.kiek(bandymas.st() #> '{incidents,0}', 'notes'), 'closed3', 'užbaigta, eiga lieka');
select bandymas.draudziama('select public.incident_act((bandymas.inc()).id, ''note'', ''x'')', 'conflict', 'užbaigto nepapildo');
select public.incident_act((bandymas.inc()).id, 'reopened', 'Dar ne viskas'); select bandymas.lygu((bandymas.inc()).state, 'open', 'galima atidaryti iš naujo');
-- Pagal SOP formas: laiškų numeriai, susitikimo ir incidento ataskaitos duomenys, visas žurnalas
select bandymas.kaip('b.log');
select bandymas.nauja('{"kind":"mail","dir":"in","subject":"L1"}'), bandymas.nauja('{"kind":"mail","dir":"in","subject":"L2"}'), bandymas.nauja('{"kind":"mail","dir":"out","subject":"L3"}');
select bandymas.lygu((select string_agg((bandymas.iv(x)).no::text, '' order by x) from unnest(array['L1','L2','L3']) x), '121', 'gauti ir išsiųsti numeruojami atskirai');
select public.event_save(bandymas.g('m'), (bandymas.iv('L2')).id, 1, '{"dir":"out","subject":"L2"}');
select bandymas.lygu((bandymas.iv('L2')).dir || (bandymas.iv('L2')).no, 'in2', 'taisant laiško kryptis ir numeris nesikeičia');
select public.event_save(bandymas.g('m'), (bandymas.iv('L2')).id, 2, '{"active":false}'); select bandymas.nauja('{"kind":"mail","dir":"in","subject":"L4"}');
select bandymas.lygu((bandymas.iv('L4')).no, 3, 'išimto laiško numeris neatiduodamas');
select bandymas.nauja('{"kind":"meet","subject":"Forma","place":"Štabas","minutes":"45","chair":"Vadovas","next_at":"2199-01-01T08:00:00Z"}');
select bandymas.lygu((bandymas.iv('Forma')).place || (bandymas.iv('Forma')).minutes || (bandymas.iv('Forma')).chair, 'Štabas45Vadovas', 'susitikimo duomenys');
select public.event_save(bandymas.g('m'), (bandymas.iv('Forma')).id, 1, '{"subject":"Forma","minutes":""}'); select bandymas.lygu((bandymas.iv('Forma')).minutes, null::int, 'trukmę galima išvalyti');
select bandymas.draudziama('select bandymas.nauja(''{"kind":"meet","subject":"x","minutes":"1500"}'')', 'event_minutes', 'per ilga trukmė');
select bandymas.draudziama('select bandymas.nauja(''{"kind":"meet","subject":"x","minutes":"-5"}'')', 'event_minutes', 'neigiama trukmė');
select bandymas.nauja('{"kind":"note","subject":"Be vietos","place":"x","minutes":"9999"}'); select bandymas.lygu((bandymas.iv('Be vietos')).place, '', 'kitiems įrašams susitikimo laukų nėra');
select bandymas.lygu(jsonb_array_length(public.event_book(bandymas.g('m')) -> 'team'), 3, 'žurnale komandos sąrašas');
select bandymas.lygu(public.event_book(bandymas.g('m'))::text ~ 'Atsitrenkė|"L2"', false, 'žurnale nėra incidentų ir išimtų įrašų');
select bandymas.lygu(public.event_book(bandymas.g('m')) #>> '{mission,country}', 'Šalis', 'žurnalo antraštė');
select bandymas.draudziama('select public.incident_form((bandymas.inc()).id, 4, ''{"hurt":"1"}'')', 'denied', 'incidentų nematantis ataskaitos nepildo');
select bandymas.kaip('b.gyd'); select bandymas.draudziama('select public.event_book(bandymas.g(''m''))', 'denied', 'narys viso žurnalo negauna');
select bandymas.kaip('b.mato'); select bandymas.draudziama('select public.event_book(bandymas.g(''m''))', 'denied', 'stebėtojas viso žurnalo negauna');
select bandymas.kaip('b.saug'); select public.incident_form((bandymas.inc()).id, 4, '{"hurt":"0","damage":"Buferis","witnesses":"Liudytojas A"}');
select bandymas.lygu((bandymas.inc()).hurt || (bandymas.inc()).damage || (bandymas.inc()).what, '0BuferisAtsitrenkė automobilis', 'ataskaita papildyta, pirmas pranešimas tas pats');
select bandymas.lygu(bandymas.st() #>> '{incidents,0,notes,4,data,damage}', 'Buferis', 'pakeitimas lieka eigoje');
select bandymas.draudziama('select public.incident_form((bandymas.inc()).id, 4, ''{"hurt":"2"}'')', 'conflict', 'nematytų pakeitimų neperrašo');
select bandymas.draudziama('select public.incident_form((bandymas.inc()).id, 5, ''{"hurt":"-1"}'')', 'incident_hurt', 'netinkamas skaičius');
select public.incident_form((bandymas.inc()).id, 5, '{"hurt":"0","damage":"Buferis","witnesses":"Liudytojas A"}'); select bandymas.lygu(bandymas.kiek(bandymas.st() #> '{incidents,0}', 'notes'), 5, 'be pakeitimų naujo įrašo nėra');
-- Eismo įvykio duomenys
select public.incident_form((bandymas.inc()).id, 5, '{"hurt":"0","damage":"Buferis","witnesses":"Liudytojas A","crash":{"vehicle":"Autobusas","type":"car","police":"yes","licence":"X1"}}');
select bandymas.lygu((bandymas.inc()).crash ->> 'vehicle' || ((bandymas.inc()).crash ->> 'police') || ((bandymas.inc()).crash ? 'licence'), 'Autobusasyesfalse', 'eismo įvykio duomenys, pažymėjimo numeris nelaikomas');
select public.incident_form((bandymas.inc()).id, 6, '{"hurt":"0","damage":"Buferis","witnesses":"Liudytojas A"}'); select bandymas.lygu(bandymas.kiek(bandymas.st() #> '{incidents,0}', 'notes'), 6, 'neatsiųsti eismo įvykio duomenys neištrinami');
select bandymas.draudziama('select public.incident_form((bandymas.inc()).id, 6, ''{"crash":{"type":"x"}}'')', 'bad_request', 'nežinoma įvykio rūšis');
select bandymas.lygu(length(bandymas.v('{"kind":"environment","what":"Potvynis","hurt":"2"}')) > 0, true, 'aplinkos pavojus');
reset role; select bandymas.draudziama('delete from public.mission_incident_notes', 'log_locked', 'eigos ištrinti negalima');
select bandymas.lygu((select count(*)::int from public.mission_log where detail::text ~ 'Atsitrenkė|incident'), 0, 'į stebėtojams matomą žurnalą incidentas nepatenka');
insert into public.team_modules_off (team_id, module) values ('lt-emt', 'mis');
select bandymas.kaip('b.saug'); select bandymas.draudziama('select bandymas.st()', 'module_off', 'išjungus Misijas registro nėra'); select bandymas.lygu(public.my_work('lt-emt') -> 'incidents', null::jsonb, 'ir Mano darbuose');
reset role; update public.team_modules_off set off = false;
insert into public.mission_closings (mission_id, closed_at, ended_on, by_name) values (bandymas.g('m'), now(), current_date, 'b');
select bandymas.kaip('b.vad'); select bandymas.draudziama('select bandymas.nauja(''{"kind":"start"}'')', 'mission_closed', 'uždarytos misijos registras nekeičiamas');
rollback;
