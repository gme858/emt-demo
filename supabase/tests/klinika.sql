-- Klinikos taisyklių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/klinika.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
create function bandymas.misija() returns text language sql security definer as $$ select id from public.module_items where name = 'Klinikos bandymas' $$;
create function bandymas.v(nr integer) returns public.clinic_visits language sql security definer as $$ select * from public.clinic_visits where mission_id = bandymas.misija() and seq = nr $$;
create function bandymas.ver() returns integer language sql security definer as $$ select max(version) from public.clinic_templates where team_id = 'lt-emt' $$;
create function bandymas.bukle() returns jsonb language sql as $$ select public.clinic_state(bandymas.misija()) $$;
-- vieno lauko nustatymų pakeitimas dabartinėje versijoje
create function bandymas.laukai(laukas text, pakeisti jsonb) returns jsonb language sql as $$
  select jsonb_agg(case when value ->> 'id' = laukas then value || pakeisti else value end order by ordinality) from jsonb_array_elements(bandymas.bukle() -> 'template' -> 'fields') with ordinality $$;
create function bandymas.registruoti(papildomai jsonb default '{}', laukai jsonb default '{"sutikimas":"rastu"}') returns text language sql as $$
  select public.clinic_register(bandymas.misija(), gen_random_uuid(), bandymas.ver(), '{"name":"Ana Bandomoji","age":"31","sex":"moteris","why":"liga","informed":true}'::jsonb || papildomai || jsonb_build_object('fields', laukai)) $$;

create table if not exists public.demo_aplinka (x int);
insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('k.adm', '{"mis":3}'), bandymas.zmogus('k.vad', '{"mis":1}'), bandymas.zmogus('k.med', '{"mis":1}'), bandymas.zmogus('k.reg', '{"mis":1}'),
  bandymas.zmogus('k.keicia', '{"mis":2}'), bandymas.zmogus('k.nieko', '{"proj":2}'), bandymas.zmogus('k.kitas', '{"mis":3}', false, 'kita');

-- 1. Atidarymas ir klinikos komanda
select bandymas.kaip('k.adm');
select public.create_mission('lt-emt', 'pratybos', 'Klinikos bandymas', 'Šalis', '', '2026-12-20', '');
select bandymas.lygu(bandymas.bukle() ->> 'open', 'false', 'pradzioje klinika neatidaryta');
select bandymas.kaip('k.keicia');
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'ABC', bandymas.id('k.vad'))$$, 'denied', 'keiciantis misija klinikos neatidaro');
select bandymas.kaip('k.adm', false);
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'ABC', bandymas.id('k.vad'))$$, 'denied', 'be kodo is telefono neatidaro');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'AB1', bandymas.id('k.vad'))$$, 'bad_clinic_code', 'netinkamos raides atmetamos');
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'ABC', bandymas.id('k.nieko'))$$, 'bad_staff', 'vadovas turi matyti misija');
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'ABC', bandymas.id('k.kitas'))$$, 'bad_staff', 'kitos komandos zmogus vadovu neskiriamas');
select public.clinic_open(bandymas.misija(), 'abc', bandymas.id('k.vad'));
select bandymas.draudziama($$select public.clinic_open(bandymas.misija(), 'ABC', bandymas.id('k.vad'))$$, 'conflict', 'antra karta neatidaroma');
select bandymas.lygu(bandymas.bukle() ? 'queue', false, 'administratorius be klinikos pareigu eiles nemato');
select bandymas.draudziama('select public.clinic_urgent(bandymas.misija(), gen_random_uuid())', 'denied', 'administratorius be pareigu neregistruoja');
select bandymas.kaip('k.vad', false);
select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.med'), null, 'medikas'), public.set_clinic_staff(bandymas.misija(), bandymas.id('k.reg'), null, 'registracija');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.med'), null, 'registracija')$$, 'conflict', 'pasenes zmogaus vaidmuo neperrasomas');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.med'), 'medikas', 'vadovas')$$, 'lead_by_admin', 'klinikos vadovas kito vadovo neskiria');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.nieko'), null, 'medikas')$$, 'bad_staff', 'nematantis misijos neskiriamas');
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.keicia'), null, 'medikas')$$, 'denied', 'medikas zmoniu neskiria');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.vad'), 'vadovas', null)$$, 'one_lead', 'paskutinis vadovas neisimamas');

-- 2. Registracija
select bandymas.kaip('k.reg', false);
select bandymas.registruoti();
reset role;
select bandymas.lygu((bandymas.v(1)).no, 'ABC-' || to_char(private.today(), 'YYMMDD') || '-001', 'numeris: misijos raides, diena, eiles numeris');
select bandymas.kaip('k.reg', false);
select bandymas.draudziama($$select bandymas.registruoti('{"age":""}')$$, 'missing:age', 'be amziaus neregistruoja');
select bandymas.draudziama($$select bandymas.registruoti('{"age":"200"}')$$, 'bad_value:age', 'neimanomas amzius atmetamas');
select bandymas.draudziama($$select bandymas.registruoti('{"informed":false}')$$, 'missing:informed', 'be paaiskinimo neregistruoja');
select bandymas.draudziama($$select bandymas.registruoti('{}', '{}')$$, 'missing:sutikimas', 'be privalomo lauko neregistruoja');
select bandymas.draudziama($$select bandymas.registruoti('{}', '{"sutikimas":"galbut"}')$$, 'bad_value:sutikimas', 'nezinomas pasirinkimas atmetamas');
select bandymas.draudziama($$select bandymas.registruoti('{}', '{"sutikimas":"rastu","gimimo_data":"2024-02-31"}')$$, 'bad_value:gimimo_data', 'neimanoma data atmetama');
select bandymas.draudziama($$select bandymas.registruoti('{"name":""}')$$, 'missing:name', 'be vardo neregistruoja');
select bandymas.registruoti('{"name":"","unknown":true}');
select bandymas.lygu((select array_agg(x) from jsonb_array_elements_text(bandymas.bukle() -> 'queue' -> 1 -> 'missing') x), '{name,scr}'::text[], 'nezinomas vardas rodomas kaip trukstamas');
select public.clinic_urgent(bandymas.misija(), '00000000-0000-4000-8000-000000000001'), public.clinic_urgent(bandymas.misija(), '00000000-0000-4000-8000-000000000001');
select bandymas.lygu(jsonb_array_length(bandymas.bukle() -> 'queue'), 3, 'pakartota uzklausa antro paciento nesukuria');
select bandymas.lygu(bandymas.bukle() -> 'queue' -> 2 ->> 'status', 'gydytojas', 'skubus iskart pas gydytoja');
select bandymas.draudziama($$select public.clinic_register(bandymas.misija(), gen_random_uuid(), 99, '{}')$$, 'template_changed', 'pagal pasenusius laukus neregistruoja');
select public.clinic_save_reg((bandymas.v(3)).id, 1, '{"name":"Rasta Pavarde"}');
select bandymas.lygu((bandymas.v(3)).name, 'Rasta Pavarde', 'skubaus duomenys papildomi dalimis');
select bandymas.draudziama($$select public.clinic_save_reg((bandymas.v(3)).id, 1, '{"name":"Kita"}')$$, 'conflict', 'sena versija neperrasoma');

-- 3. Rūšiavimas ir kas ką mato
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"zalia","allergy":"nera"}')$$, 'denied', 'registracija nerusiuoja');
select bandymas.draudziama($$select public.clinic_move((bandymas.v(3)).id, 2, 'vyksta')$$, 'denied', 'registracija nepriima');
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"zalia"}')$$, 'missing:allergy', 'be alergiju nerusiuoja');
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"zalia","allergy":"yra"}')$$, 'missing:allergy_text', 'alergija turi buti ivardyta');
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"balta","allergy":"nera"}')$$, 'missing:triage', 'nezinoma spalva atmetama');
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"zalia","allergy":"nera","fields":{"spo2":"170"}}')$$, 'bad_value:spo2', 'neimanomas matavimas atmetamas');
select public.clinic_save_triage((bandymas.v(1)).id, 1, '{"triage":"geltona","allergy":"yra","allergy_text":"Penicilinas","fields":{"temperatura":"38,5","izoliacija":"taip","gks":"4/5/6"}}');
select bandymas.lygu((bandymas.v(1)).status || (bandymas.v(1)).triage || ((bandymas.v(1)).data ->> 'temperatura'), 'gydytojasgeltona38.5', 'surusiuotas laukia gydytojo');
select public.clinic_move((bandymas.v(1)).id, 2, 'vyksta');
select bandymas.draudziama($$select public.clinic_move((bandymas.v(1)).id, 3, 'isejo')$$, 'conflict', 'priimamas pacientas nepazymimas kaip nelaukes');
select bandymas.kaip('k.reg', false);
select bandymas.lygu(public.clinic_card((bandymas.v(1)).id) -> 'data' ?| array['allergy', 'allergy_text', 'triage', 'temperatura', 'izoliacija', 'gks'], false, 'registracija medicinos duomenu negauna');
select bandymas.lygu(public.clinic_card((bandymas.v(1)).id) -> 'fields' @> '[{"sec":"tri"}]', false, 'registracija medicinos lauku negauna');
select bandymas.lygu(bandymas.bukle() -> 'queue' -> 0 ? 'allergy', false, 'eileje registracija alergiju nemato');
select public.clinic_move((bandymas.v(2)).id, 1, 'isejo');
select bandymas.lygu(bandymas.bukle() -> 'counts' ->> 'isejo', '1', 'isejes suskaiciuotas');
select public.clinic_move((bandymas.v(2)).id, 2, 'grizo');
select bandymas.lygu((bandymas.v(2)).status, 'rusiavimas', 'sugrizes vel laukia rusiavimo');
select bandymas.draudziama('select public.clinic_history(bandymas.misija())', 'denied', 'registracija zurnalo nemato');
select bandymas.kaip('k.keicia');
select bandymas.lygu(bandymas.bukle() ?| array['queue', 'template', 'people'], false, 'misija keiciantis mato tik skaicius');
select bandymas.draudziama('select public.clinic_card((bandymas.v(1)).id)', 'visit_not_found', 'nepaskirtas korteles neatidaro');
select bandymas.draudziama('select * from public.clinic_visits', 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.draudziama('select private.clinic_role(''x'')', 'permission denied', 'vidines funkcijos nepasiekiamos');
select bandymas.kaip('k.kitas');
select bandymas.draudziama('select bandymas.bukle()', 'mission_not_found', 'kita komanda klinikos nemato');
select bandymas.draudziama('select public.clinic_card((bandymas.v(1)).id)', 'visit_not_found', 'kita komanda korteles neatidaro');
reset role; select set_config('request.jwt.claims', '', true); set local role anon;
select bandymas.draudziama('select public.clinic_state(''x'')', 'permission denied', 'neprisijunges nieko nemato');

-- 4. Kortelės laukai
select bandymas.kaip('k.med', false);
select bandymas.draudziama('select public.save_clinic_fields(bandymas.misija(), bandymas.ver(), ''[]'')', 'denied', 'medikas lauku nekeicia');
select bandymas.kaip('k.vad', false);
select bandymas.draudziama('select public.save_clinic_fields(bandymas.misija(), bandymas.ver(), ''[]'')', 'bad_fields', 'korteles lauku ismesti negalima');
select bandymas.draudziama($$select public.save_clinic_fields(bandymas.misija(), bandymas.ver(), bandymas.laukai('x', '{}') || '[{"sec":"reg","type":"pick","name":"Kalba","opts":["Viena"],"on":true}]')$$, 'bad_opts', 'pasirinkimui reikia bent dvieju variantu');
select bandymas.lygu(public.save_clinic_fields(bandymas.misija(), bandymas.ver(), bandymas.laukai('x', '{}')), bandymas.ver(), 'be pakeitimu naujos versijos nera');
create temp table buvo as select bandymas.ver() v; grant select on buvo to public;
select public.save_clinic_fields(bandymas.misija(), bandymas.ver(), bandymas.laukai('gyvena', '{"on":false,"req":true,"type":"num"}') || '[{"sec":"reg","type":"pick","name":"Kalba","opts":["Ispanų","Anglų","Anglų"],"on":true,"req":true}]');
select bandymas.lygu(bandymas.ver(), v + 1, 'nauja versija') from buvo;
select bandymas.draudziama($$select public.save_clinic_fields(bandymas.misija(), bandymas.ver() - 1, bandymas.laukai('x', '{}'))$$, 'conflict', 'sena lauku versija neperrasoma');
select bandymas.lygu((select value - 'id' - 'sec' from jsonb_array_elements(bandymas.bukle() -> 'template' -> 'fields') where value ->> 'id' = 'gyvena'), '{"on":false,"req":false,"type":"text"}'::jsonb, 'paslepto lauko rusis nesikeicia ir jis neprivalomas');
select bandymas.lygu((select value -> 'opts' from jsonb_array_elements(bandymas.bukle() -> 'template' -> 'fields') where value ->> 'name' = 'Kalba'), '["Ispanų", "Anglų"]'::jsonb, 'pasikartojantys variantai sutraukiami');
select bandymas.draudziama('select bandymas.registruoti()', 'missing:x', 'naujas privalomas laukas galioja naujoms kortelems');
select public.clinic_save_reg((bandymas.v(1)).id, (bandymas.v(1)).version, '{"name":"Ana Bandomoji","age":"32","sex":"moteris","why":"liga","informed":true,"fields":{"sutikimas":"rastu","gyvena":"Kaimas"}}');
select bandymas.lygu((bandymas.v(1)).data ->> 'gyvena', 'Kaimas', 'sena kortele lieka su savo laukais');

-- 5. Žurnalas
select bandymas.lygu((select string_agg(x ->> 'action', ', ' order by n desc) from jsonb_array_elements(public.clinic_card((bandymas.v(1)).id) -> 'log') with ordinality t(x, n)), 'registered, triage, move, opened, reg, opened', 'korteles zurnale visi veiksmai ir atidarymai');
select bandymas.lygu((select x -> 'detail' -> 'fields' -> 'age' from jsonb_array_elements(public.clinic_card((bandymas.v(1)).id) -> 'log') x where x ->> 'action' = 'reg'), '{"from":31,"to":32}'::jsonb, 'zurnale matyti, kas pakeista');
select bandymas.kaip('k.adm');
select bandymas.lygu((select bool_and(x ->> 'no' is null) from jsonb_array_elements(public.clinic_history(bandymas.misija())) x), true, 'administratorius zurnale pacientu nemato');
reset role;
select bandymas.draudziama('delete from public.clinic_log', 'log_locked', 'zurnalo istrinti negalima');
select bandymas.draudziama('update public.clinic_templates set fields = ''[]''', 'log_locked', 'senos lauku versijos nekeiciamos');

-- 6. Valdymo grandis: mato viską, nekeičia nieko
select bandymas.kaip('k.vad', false);
select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.keicia'), null, 'valdymas');
select bandymas.kaip('k.keicia');
select bandymas.lygu(public.clinic_card((bandymas.v(1)).id) -> 'data' ->> 'allergy_text', 'Penicilinas', 'valdymo grandis mato visa kortele');
select bandymas.lygu((public.clinic_card((bandymas.v(1)).id) ->> 'edit') || (bandymas.bukle() -> 'queue' -> 0 ->> 'allergy'), 'falseyra', 'valdymo grandis mato eile, bet kortele tik skaitoma');
select bandymas.lygu(public.clinic_card((bandymas.v(1)).id) -> 'log', 'null'::jsonb, 'valdymo grandis zurnalo nemato');
select bandymas.draudziama('select public.clinic_urgent(bandymas.misija(), gen_random_uuid())', 'denied', 'valdymo grandis neregistruoja skubaus');
select bandymas.draudziama('select bandymas.registruoti()', 'denied', 'valdymo grandis neregistruoja');
select bandymas.draudziama($$select public.clinic_save_reg((bandymas.v(1)).id, (bandymas.v(1)).version, '{}')$$, 'denied', 'valdymo grandis registracijos nekeicia');
select bandymas.draudziama($$select public.clinic_save_triage((bandymas.v(1)).id, (bandymas.v(1)).version, '{}')$$, 'denied', 'valdymo grandis nerusiuoja');
select bandymas.draudziama($$select public.clinic_move((bandymas.v(1)).id, (bandymas.v(1)).version, 'isejo')$$, 'denied', 'valdymo grandis eigos nekeicia');
select bandymas.draudziama($$select public.set_clinic_staff(bandymas.misija(), bandymas.id('k.reg'), 'registracija', 'medikas')$$, 'denied', 'valdymo grandis zmoniu neskiria');
select bandymas.kaip('k.vad', false);
select bandymas.lygu((select count(*) from jsonb_array_elements(public.clinic_card((bandymas.v(1)).id) -> 'log') x where x ->> 'by' = 'k.keicia' and x ->> 'action' = 'opened'), 1::bigint, 'valdymo grandies atidarymas irasytas');

-- 7. Pacientai be vardo
select bandymas.lygu(array[(bandymas.v(1)).unknown_no, (bandymas.v(2)).unknown_no, (bandymas.v(3)).unknown_no], array[null, 1, 2], 'be vardo sunumeruoti is eiles, su vardu numerio negauna');
select bandymas.lygu(bandymas.bukle() ->> 'next_unknown', '3', 'suzinojus varda numeris kitam neatiduodamas');
select bandymas.kaip('k.reg', false);
select public.clinic_urgent(bandymas.misija(), '00000000-0000-4000-8000-000000000002');
select bandymas.lygu((bandymas.v(4)).unknown_no, 3, 'skubus gauna kita numeri');
select public.clinic_save_reg((bandymas.v(4)).id, 1, '{"name":"Vardas"}');
select public.clinic_save_reg((bandymas.v(4)).id, 2, '{"name":""}');
select bandymas.lygu((bandymas.v(4)).unknown_no, 3, 'istrynus varda lieka tas pats numeris');

-- 7a. Klinikos diena prasideda misijos vietos laiku: tarp šių dviejų juostų visada yra bent paros skirtumas
select bandymas.kaip('k.adm');
select public.set_mission_time(bandymas.misija(), '{"tz":"Europe/Vilnius","clocks":["Europe/Vilnius","Europe/Brussels"]}', 'Pacific/Kiritimati', '{}');
select bandymas.lygu(bandymas.bukle() #>> '{mission,tz}', 'Pacific/Kiritimati', 'klinika zino misijos laiko juosta');
select bandymas.kaip('k.med', false);
select public.clinic_urgent(bandymas.misija(), '00000000-0000-4000-8000-00000000000a');
reset role;
select bandymas.lygu((select day from public.clinic_visits where id = '00000000-0000-4000-8000-00000000000a'), (now() at time zone 'UTC' + interval '14 hours')::date, 'diena pagal misijos vieta');
select bandymas.kaip('k.adm');
select public.set_mission_time(bandymas.misija(), '{"tz":"Pacific/Kiritimati","clocks":[]}', 'Pacific/Pago_Pago', '{}');
select bandymas.kaip('k.med', false);
select public.clinic_urgent(bandymas.misija(), '00000000-0000-4000-8000-00000000000b');
reset role;
select bandymas.lygu((select day from public.clinic_visits where id = '00000000-0000-4000-8000-00000000000b'), (now() at time zone 'UTC' - interval '11 hours')::date, 'pakeitus juosta keiciasi ir diena');
select bandymas.lygu((select no from public.clinic_visits where id = '00000000-0000-4000-8000-00000000000b') like 'ABC-' || to_char(now() at time zone 'UTC' - interval '11 hours', 'YYMMDD') || '-%', true, 'paciento numeryje vietos diena');

-- 7b. Baigtas apsilankymas ir dienos ataskaita
reset role;
create function bandymas.pac(nr integer) returns uuid language sql as $$ select ('00000000-0000-4000-8000-0000000001' || lpad(nr::text, 2, '0'))::uuid $$;
create function bandymas.pv(nr integer) returns integer language sql security definer as $$ select version from public.clinic_visits where id = bandymas.pac(nr) $$;
create function bandymas.baigti(nr integer, eilutes integer[]) returns void language sql as $$ select public.clinic_finish(bandymas.pac(nr), bandymas.pv(nr), eilutes) $$;
create function bandymas.atask() returns jsonb language sql as $$ select public.clinic_report(bandymas.misija(), null) $$;
create function bandymas.rasyti(nr integer, metai integer, lytis text) returns void language sql security definer as $$ update public.clinic_visits set age = metai, sex = lytis where id = bandymas.pac(nr) $$;
create function bandymas.tvirtinti(pastaba text, priezastis text, kodas text default null) returns void language sql as $$
  select public.clinic_report_approve(bandymas.misija(), (r ->> 'day')::date, coalesce(kodas, r ->> 'hash'), pastaba, priezastis) from bandymas.atask() r $$;
select bandymas.kaip('k.med', false);
select public.clinic_urgent(bandymas.misija(), bandymas.pac(n)) from generate_series(1, 5) n;
select bandymas.draudziama($$select bandymas.baigti(1, '{8,36,44}')$$, 'conflict', 'nepriimto paciento baigti negalima');
select public.clinic_move(bandymas.pac(n), bandymas.pv(n), 'vyksta') from generate_series(1, 5) n;
select bandymas.draudziama($$select bandymas.baigti(1, '{36,44}')$$, 'missing:mds_cond', 'baigiant butina bukle');
select bandymas.draudziama($$select bandymas.baigti(1, '{8,36}')$$, 'missing:mds_rel', 'baigiant butinas rysys su ivykiu');
select bandymas.draudziama($$select bandymas.baigti(1, '{8,44}')$$, 'missing:mds_out', 'baigiant butina baigtis');
select bandymas.draudziama($$select bandymas.baigti(1, '{8,36,37,44}')$$, 'missing:mds_out', 'baigtis tik viena');
select bandymas.draudziama($$select bandymas.baigti(1, '{8,36,44,51}')$$, 'bad_request', 'nezinomos eilutes nepriimamos');
select bandymas.draudziama($$select bandymas.baigti(1, '{3,8,36,44}')$$, 'bad_request', 'lyties eilutes ranka nezymimos');
select bandymas.baigti(1, '{8,32,36,44,8}'), bandymas.baigti(2, '{10,37,45,47}'), bandymas.baigti(3, '{41,46}'), bandymas.baigti(4, '{9,10,36,45}');
select bandymas.lygu(public.clinic_card(bandymas.pac(1)) #> '{data,mds}', '[8,32,36,44]', 'zymos irasytos be pasikartojimu');
select bandymas.lygu(public.clinic_card(bandymas.pac(1)) ->> 'status', 'baigtas', 'apsilankymas baigtas');
select bandymas.lygu(bandymas.bukle() #>> '{counts,baigtas}', '4', 'suskaiciuoti baigti siandien');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.bukle() -> 'queue') q where q ->> 'status' = 'baigtas'), 4, 'baigti siandien matomi sarase');
select bandymas.draudziama('select bandymas.atask()', 'denied', 'medikas dienos ataskaitos nemato');
select bandymas.draudziama($$select public.clinic_move(bandymas.pac(1), bandymas.pv(1), 'isejo')$$, 'conflict', 'baigto pazymeti isejusiu negalima');
select bandymas.kaip('k.reg', false);
select bandymas.lygu(public.clinic_card(bandymas.pac(1)) #> '{data,mds}', null::jsonb, 'registracija zymu nemato');
select bandymas.draudziama($$select bandymas.baigti(5, '{8,36,44}')$$, 'denied', 'registracija apsilankymo nebaigia');
select bandymas.draudziama('select bandymas.atask()', 'denied', 'registracija ataskaitos nemato');
reset role;
select bandymas.rasyti(1, 30, 'vyras'), bandymas.rasyti(2, 4, 'moteris'), bandymas.rasyti(4, 5, 'moteris');
select bandymas.kaip('k.vad', false);
select bandymas.lygu(bandymas.atask() #>> '{tally,total}', '4', 'ataskaitoje tik baigti');
select bandymas.lygu(bandymas.atask() #> '{tally,sex}', '{"vyras":[0,0,0,1,0,0],"moteris":[0,1,1,0,0,0],"nera":[0,0,0,0,0,1]}', 'lytis ir amziaus grupes, ribos 4 ir 5 metai');
select bandymas.lygu(bandymas.atask() #> '{tally,rows,10}', '[1,1,0]', 'viena bukle, du pacientai: iki 5 m. ir vyresnis');
select bandymas.lygu(bandymas.atask() #> '{tally,rows,41}', '[0,0,1]', 'be amziaus skaiciuojama atskirai');
select bandymas.lygu(jsonb_array_length(bandymas.atask() -> 'lack'), 1, 'matyti, kam truksta lyties ar amziaus');
select bandymas.draudziama($$select bandymas.tvirtinti('', '')$$, 'report_lack', 'nepilnos ataskaitos patvirtinti negalima');
reset role;
select bandymas.rasyti(3, 70, 'vyras');
select bandymas.kaip('k.vad', false);
select bandymas.draudziama($$select bandymas.tvirtinti('', '', 'senas')$$, 'conflict', 'pasikeitus skaiciams reikia perziureti is naujo');
select bandymas.draudziama($$select public.clinic_report_approve(bandymas.misija(), (bandymas.atask() ->> 'day')::date + 1, 'x', '', '')$$, 'bad_request', 'busimos dienos patvirtinti negalima');
select bandymas.tvirtinti('Trūksta vandens', '');
select bandymas.lygu(bandymas.atask() #>> '{approved,0,n}', '4', 'patvirtinti skaiciai irasyti');
select bandymas.lygu(bandymas.atask() #>> '{approved,0,hash}', bandymas.atask() ->> 'hash', 'patvirtinta tai, kas matoma');
select bandymas.draudziama($$select bandymas.tvirtinti('Trūksta vandens', '')$$, 'report_same', 'tas pats antra karta netvirtinamas');
select bandymas.lygu((select x -> 'detail' ? 'tally' from jsonb_array_elements(public.clinic_history(bandymas.misija())) x where x ->> 'action' = 'report'), false, 'klinikos zurnale tik kas ir kuria diena');
select bandymas.kaip('k.med', false);
select bandymas.baigti(5, '{8,36,44}'), bandymas.baigti(1, '{7,36,44}');
reset role;
select bandymas.rasyti(5, 0, 'nescia');
select bandymas.kaip('k.vad', false);
select bandymas.lygu((bandymas.atask() #>> '{approved,0,n}') || '/' || (bandymas.atask() #>> '{tally,total}'), '4/5', 'patvirtinti skaiciai nesikeicia, dabartiniai keiciasi');
select bandymas.lygu(bandymas.atask() #> '{tally,rows,32}', null::jsonb, 'pataisius zymas pasikeicia ir ataskaita');
select bandymas.draudziama($$select bandymas.tvirtinti('', ' ')$$, 'missing:reason', 'pataisymui butina priezastis');
select bandymas.tvirtinti('', 'Vėliau baigtas apsilankymas');
select bandymas.lygu(jsonb_array_length(bandymas.atask() -> 'approved'), 2, 'lieka abu patvirtinimai');
select bandymas.lygu((select sum((x ->> 'n')::int) from jsonb_array_elements(bandymas.atask() -> 'days') x)::int, 5, 'dienu sarase baigti apsilankymai');
select bandymas.kaip('k.med', false);
select public.clinic_move(bandymas.pac(5), bandymas.pv(5), 'vyksta');
select bandymas.kaip('k.vad', false);
select bandymas.lygu(bandymas.atask() #>> '{tally,total}', '4', 'grazinus pas gydytoja nebeskaiciuojamas');
select bandymas.lygu(public.clinic_card(bandymas.pac(2)) #> '{data,mds}', '[10,37,45,47]', 'klinikos vadovas mato visas zymas');
select bandymas.kaip('k.keicia');
select bandymas.lygu(bandymas.atask() #>> '{tally,total}', '4', 'valdymo grandis mato ataskaita');
select bandymas.draudziama($$select bandymas.tvirtinti('', 'x')$$, 'denied', 'valdymo grandis netvirtina');
select bandymas.lygu(public.clinic_card(bandymas.pac(2)) #> '{data,mds}', '[10,37,45]', 'valdymo grandis korteleje nemato pazeidziamumo zymos');
select bandymas.kaip('k.adm');
select bandymas.draudziama('select bandymas.atask()', 'denied', 'nepaskirtas administratorius ataskaitos nemato');
-- PSO eilučių rinkinys ir skaičiai nuo klinikos pradžios
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select public.set_clinic_mds(bandymas.misija(), 'std', '{Maliarija,"","",""}')$$, 'denied', 'medikas eiluciu rinkinio nekeicia');
select bandymas.draudziama($$select bandymas.baigti(4, '{9,36,45,48}')$$, 'mds_adult', 'vaikas nezymimas pazeidziamu suaugusiu');
select bandymas.draudziama($$select bandymas.baigti(1, '{8,36,44,47}')$$, 'mds_child', 'suauges nezymimas pazeidziamu vaiku');
select bandymas.kaip('k.keicia');
select bandymas.draudziama($$select public.set_clinic_mds(bandymas.misija(), 'std', '{"","","",""}')$$, 'denied', 'valdymo grandis rinkinio nekeicia');
select bandymas.kaip('k.vad', false);
select bandymas.lygu(bandymas.bukle() #>> '{mds,now,kind}', 'ukr', 'is pradziu eilutes kaip LEMT korteleje');
select bandymas.draudziama($$select public.set_clinic_mds(bandymas.misija(), 'kitas', '{"","","",""}')$$, 'bad_request', 'nezinomo rinkinio nera');
select bandymas.draudziama($$select public.set_clinic_mds(bandymas.misija(), 'std', '{x}')$$, 'bad_request', 'butinos keturios eilutes');
select bandymas.lygu(public.set_clinic_mds(bandymas.misija(), 'std', '{" Maliarija ","","",""}'), (bandymas.atask() ->> 'today')::date + 1, 'kai siandien jau yra baigtu, rinkinys galioja nuo rytojaus');
select bandymas.lygu((bandymas.bukle() #>> '{mds,now,kind}') || (bandymas.bukle() #>> '{mds,next,kind}') || (bandymas.bukle() #>> '{mds,next,extra,0}'), 'ukrstdMaliarija', 'matyti dabartinis ir busimas rinkinys');
select bandymas.lygu(bandymas.atask() #>> '{mds,kind}', 'ukr', 'siandienos ataskaitos rinkinys nepasikeite');
reset role;
set session_replication_role = replica; -- žurnalas nekeičiamas, čia tik „praleidžiama“ diena
update public.clinic_log set detail = detail || jsonb_build_object('from', (detail ->> 'from')::date - 1) where action = 'mds_set';
set session_replication_role = origin;
select bandymas.kaip('k.med', false);
select bandymas.lygu(public.clinic_card(bandymas.pac(1)) #>> '{mds,kind}', 'std', 'korteleje galiojantis rinkinys');
select bandymas.draudziama($$select bandymas.baigti(1, '{20,36,44}')$$, 'bad_request', 'eilutes be pavadinimo pazymeti negalima');
select bandymas.baigti(1, '{17,19,36,44}');
select bandymas.kaip('k.vad', false);
select bandymas.lygu(bandymas.atask() #> '{tally,rows,19}', '[0,1,0]', 'EMTCC nurodyta eilute suskaiciuota');
select bandymas.lygu(bandymas.atask() #> '{event}', '{"all":[1,3,0],"41":[0,1,0],"42":[0,0,0]}', 'nuo pradzios: iki 5 m. ir vyresni');
-- Diena – kada baigta, ne kada atvyko
reset role;
update public.clinic_visits set left_at = left_at - interval '1 day' where id = bandymas.pac(1);
select bandymas.kaip('k.vad', false);
select bandymas.lygu(public.clinic_report(bandymas.misija(), (bandymas.atask() ->> 'day')::date - 1) #>> '{tally,total}', '1', 'diena pagal baigimo laika misijos vietoje');
reset role;
insert into public.mission_closings (mission_id, closed_at, ended_on, by_name) values (bandymas.misija(), now(), current_date, 'x');
select bandymas.kaip('k.vad', false);
select bandymas.draudziama($$select bandymas.tvirtinti('', 'x')$$, 'mission_closed', 'uzdarytoje misijoje ataskaitos tvirtinti negalima');
select bandymas.lygu(bandymas.atask() #>> '{tally,total}', '3', 'uzdarytoje misijoje ataskaita matoma');
select bandymas.lygu((bandymas.atask() #>> '{event,all,1}') || '/' || (public.clinic_report(bandymas.misija(), (bandymas.atask() ->> 'day')::date - 1) #>> '{event,all,1}'), '3/1', 'nuo pradzios skaiciuojama iki rodomos dienos');
select bandymas.draudziama($$select public.set_clinic_mds(bandymas.misija(), 'ukr', '{"","","",""}')$$, 'mission_closed', 'uzdarytoje misijoje rinkinio pakeisti negalima');
reset role;
update public.mission_closings set closed_at = null where mission_id = bandymas.misija();

-- 7c. Užkrečiamųjų ligų atranka ir gydytojo dalis
create function bandymas.prideti(nr integer, kas text, ats jsonb, kada timestamptz default now(), kodas uuid default gen_random_uuid()) returns void language sql as $$ select public.clinic_add(bandymas.pac(nr), bandymas.pv(nr), kas, kodas, kada, ats) $$;
create function bandymas.eileje(nr integer) returns jsonb language sql as $$ select q from jsonb_array_elements(bandymas.bukle() -> 'queue') q where q ->> 'id' = bandymas.pac(nr)::text $$;
select bandymas.kaip('k.reg', false);
select bandymas.lygu(bandymas.eileje(5) -> 'missing' ? 'scr', true, 'be atrankos matyti, kad jos truksta');
select bandymas.draudziama($$select public.clinic_screen(bandymas.pac(5), bandymas.pv(5), '{"yes":[]}')$$, 'missing:scr', 'tuscia atranka nepriimama');
select bandymas.draudziama($$select public.clinic_screen(bandymas.pac(5), bandymas.pv(5), '{"yes":["fever","kita"]}')$$, 'bad_request', 'nezinomas pozymis atmetamas');
select bandymas.draudziama($$select public.clinic_screen(bandymas.pac(4), bandymas.pv(4), '{"yes":["fever"]}')$$, 'conflict', 'baigto apsilankymo atranka nekeiciama');
select public.clinic_screen(bandymas.pac(5), bandymas.pv(5), '{"yes":["contact","fever"]}');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #> '{data,scr,yes}', '["fever","contact"]', 'registracija iraso ir mato atranka');
select bandymas.lygu((bandymas.eileje(5) ->> 'risk') || (bandymas.eileje(5) -> 'missing' ? 'scr')::text, 'truefalse', 'teigiama atranka matoma eileje ir registracijai');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"pulsas":"80"}')$$, 'denied', 'registracija matavimu neraso');
select bandymas.draudziama($$select public.clinic_save_doc(bandymas.pac(5), bandymas.pv(5), '{"exam":"x"}')$$, 'denied', 'registracija apziuros neraso');
select bandymas.kaip('k.med', false);
select public.clinic_save_triage(bandymas.pac(5), bandymas.pv(5), '{"triage":"zalia","allergy":"nera","fields":{"izoliacija":"ne"}}');
select bandymas.lygu(bandymas.eileje(5) ->> 'risk', 'false', 'medikui nurodzius neizoliuoti, zymos nebera');
select bandymas.draudziama($$select public.clinic_save_doc(bandymas.pac(5), bandymas.pv(5), '{"exam":" ","fields":{"diagnoze":"x"}}')$$, 'missing:exam', 'be apziuros neiraso');
select public.clinic_save_doc(bandymas.pac(5), bandymas.pv(5), '{"exam":"Pilvas minkštas","care":"Skysčiai","fields":{"diagnoze":"Gastroenteritas"}}');
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') - 'scr' ->> 'diagnoze', 'Gastroenteritas', 'diagnoze irasyta');
select public.clinic_save_doc(bandymas.pac(5), bandymas.pv(5), '{"exam":"Pilvas minkštas","fields":{}}');
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?| '{care,diagnoze}', false, 'istrinti laukai dingsta');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #>> '{data,izoliacija}', 'ne', 'kitu daliu apziura nekeicia');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"pastaba":"x"}')$$, 'empty_entry', 'vien pastabos nepakanka');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"temperatura":"385"}')$$, 'bad_value:temperatura', 'neimanoma temperatura atmetama');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"pulsas":"80"}', now() + interval '1 hour')$$, 'bad_value:kada', 'ateities laikas atmetamas');
select bandymas.draudziama($$select bandymas.prideti(5, 'vaistas', '{}')$$, 'bad_request', 'nezinoma dalis atmetama');
select bandymas.draudziama($$select bandymas.prideti(5, 'wound', '{"z_rusis":"trauma"}')$$, 'missing:z_vieta', 'zaizdai butina vieta');
select bandymas.draudziama($$select bandymas.prideti(5, 'wound', '{"z_vieta":"Blauzda","z_rusis":"trauma","z_oda":["melyna"]}')$$, 'bad_value:z_oda', 'nezinomas variantas atmetamas');
select bandymas.prideti(5, 'vital', '{"pulsas":"120","temperatura":"38,5","samone":"budrus"}', now(), '00000000-0000-4000-8000-00000000aaaa');
select bandymas.prideti(5, 'vital', '{"pulsas":"120"}', now(), '00000000-0000-4000-8000-00000000aaaa');
select bandymas.prideti(5, 'vital', '{"pulsas":"96"}');
select bandymas.lygu(jsonb_array_length(public.clinic_card(bandymas.pac(5)) #> '{data,vitals}'), 2, 'pakartotas siuntimas antro iraso nesukuria');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #> '{data,vitals,0,v}', '{"pulsas":"120","samone":"budrus","temperatura":"38.5"}', 'matavimai irasyti');
select bandymas.prideti(5, 'test', '{"gliukoze":"5,4","t_covid":"neigiamas"}'), bandymas.prideti(4, 'wound', '{"z_vieta":"Blauzda","z_rusis":"trauma","z_oda":["silta","paraudusi"]}');
select bandymas.lygu(public.clinic_card(bandymas.pac(4)) #> '{data,wounds,0,v,z_oda}', '["paraudusi","silta"]', 'zaizda galima papildyti ir baigus');
select bandymas.draudziama($$select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'vital', '00000000-0000-4000-8000-00000000aaaa', ' ')$$, 'missing:void_reason', 'klaidingam irasui butina priezastis');
select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'vital', '00000000-0000-4000-8000-00000000aaaa', 'Kitas pacientas');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #>> '{data,vitals,0,void,reason}', 'Kitas pacientas', 'klaidingas irasas lieka su priezastimi');
select bandymas.draudziama($$select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'vital', '00000000-0000-4000-8000-00000000aaaa', 'x')$$, 'conflict', 'antra karta nezymima');
select bandymas.baigti(5, '{10,36,45}');
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?& '{exam,vitals,tests,scr,mds}', true, 'baigus viskas lieka');
select bandymas.kaip('k.reg', false);
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?| '{exam,care,vitals,tests,wounds,diagnoze}', false, 'registracija gydytojo dalies nemato');
select bandymas.kaip('k.keicia');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #>> '{data,exam}', 'Pilvas minkštas', 'valdymo grandis mato apziura');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"pulsas":"80"}')$$, 'denied', 'valdymo grandis nieko neraso');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select bandymas.prideti(5, 'vital', '{"pulsas":"80"}')$$, 'denied', 'nepaskirtas administratorius neraso');
select bandymas.kaip('k.vad', false);
select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.clinic_card(bandymas.pac(5)) -> 'log') x where x ->> 'action' in ('add_vital', 'add_test', 'void_vital', 'doc', 'screen')), 7, 'visi irasai zurnale');

-- 7d. Vaistai ir skiepai
reset role;
set session_replication_role = replica;
update public.clinic_visits set age = 40, allergy = 'yra', allergy_text = 'Penicilinui, riešutams' where id = bandymas.pac(5);
set session_replication_role = origin;
create function bandymas.irasas(nr integer, k text, i integer) returns jsonb language sql as $$ select public.clinic_card(bandymas.pac(nr)) -> 'data' -> k -> i $$;
create function bandymas.duoti(ats jsonb) returns void language sql as $$ select bandymas.prideti(5, 'given', '{"v_vaistas":"Paracetamolis","v_doze":"1 g","v_kelias":"po","v_kur":"klinikoje","v_patikra":"taip"}'::jsonb || ats) $$;
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select bandymas.prideti(5, 'rx', '{"v_vaistas":"Paracetamolis","v_doze":"1 g","v_kelias":"po","v_daznis":"3 k./d.","v_kur":"namo"}')$$, 'missing:v_dienos', 'namo butina nurodyti dienas');
select bandymas.draudziama($$select bandymas.prideti(5, 'rx', '{"v_vaistas":"Paracetamolis","v_doze":"1 g","v_kelias":"po","v_daznis":"3 k./d.","v_kur":"namo","v_dienos":"4"}')$$, 'bad_value:v_dienos', 'namo ne daugiau kaip 3 dienoms');
select bandymas.draudziama($$select bandymas.prideti(5, 'rx', '{"v_vaistas":"Benzilpenicilinas","v_doze":"1 g","v_kelias":"iv","v_daznis":"kas 6 val.","v_kur":"klinikoje"}')$$, 'missing:v_alergija', 'sutapus alergijai butina priezastis');
select bandymas.prideti(5, 'rx', '{"v_vaistas":"Morfinas","v_kontr":"ne","v_doze":"5 mg","v_kelias":"iv","v_daznis":"prireikus","v_kur":"klinikoje"}', now(), '00000000-0000-4000-8000-0000000000b1');
select bandymas.lygu(bandymas.irasas(5, 'rx', 0) #>> '{v,v_kontr}', 'taip', 'kontroliuojamas atpazistamas is pavadinimo');
select bandymas.draudziama($$select bandymas.duoti('{"v_patikra":"ne"}')$$, 'missing:v_patikra', 'be patikros neiraso');
select bandymas.duoti('{}');
select bandymas.draudziama($$select bandymas.duoti('{"v_kelias":"im"}')$$, 'missing:v_antras', 'leidziamajam butinas antras zmogus');
select bandymas.draudziama($$select bandymas.duoti('{"v_skaiciuota":"taip"}')$$, 'missing:v_antras', 'skaiciuotai dozei butinas antras zmogus');
select bandymas.draudziama(format($q$select bandymas.duoti('{"v_kelias":"im","v_antras":"%s"}')$q$, auth.uid()), 'bad_value:v_antras', 'saves tikrinti negalima');
select bandymas.draudziama($$select bandymas.duoti('{"v_kelias":"im","v_antras":"kazkas"}')$$, 'bad_value:v_antras', 'antras tik is klinikos mediku');
select bandymas.draudziama($$select bandymas.duoti('{"v_rx":"00000000-0000-4000-8000-0000000000b1","v_be_antro":"Vienas budejau"}')$$, 'missing:v_kiekis', 'kontroliuojamam butinas kiekis');
select bandymas.draudziama($$select bandymas.duoti('{"v_rx":"00000000-0000-4000-8000-0000000000b1","v_be_antro":"Vienas budejau","v_kiekis":"1","v_vienetas":"amp"}')$$, 'missing:v_registre', 'kontroliuojamam butinas popierinis registras');
select public.clinic_add(bandymas.pac(5), bandymas.pv(5), 'given', '00000000-0000-4000-8000-0000000000c1', now(), '{"v_rx":"00000000-0000-4000-8000-0000000000b1","v_vaistas":"Kitas","v_doze":"5 mg","v_kelias":"po","v_kur":"namo","v_patikra":"taip","v_be_antro":"Vienas budejau","v_kiekis":"0,5","v_vienetas":"amp","v_registre":"ne"}');
select bandymas.lygu(concat_ws(' ', bandymas.irasas(5, 'given', 1) #>> '{v,v_vaistas}', bandymas.irasas(5, 'given', 1) #>> '{v,v_kelias}', bandymas.irasas(5, 'given', 1) #>> '{v,v_kur}', bandymas.irasas(5, 'given', 1) #>> '{v,v_kiekis}'), 'Morfinas iv klinikoje 0.5', 'vaistas ir budas imami is paskyrimo');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #> '{team,0}' ? 'name' and not (public.clinic_card(bandymas.pac(5)) -> 'team') @> jsonb_build_array(jsonb_build_object('id', auth.uid())), true, 'antro zmogaus sarase saves nera');
select bandymas.duoti(jsonb_build_object('v_kelias', 'im', 'v_be_antro', 'x', 'v_antras', public.clinic_card(bandymas.pac(5)) #>> '{team,0,id}'));
select bandymas.lygu((bandymas.irasas(5, 'given', 2) #>> '{v,v_antras}') = (public.clinic_card(bandymas.pac(5)) #>> '{team,0,name}') and not (bandymas.irasas(5, 'given', 2) -> 'v') ? 'v_be_antro', true, 'antro zmogaus vardas irasytas');
select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'rx', '00000000-0000-4000-8000-0000000000b1', 'Skausmas praejo');
select bandymas.draudziama($$select bandymas.duoti('{"v_rx":"00000000-0000-4000-8000-0000000000b1"}')$$, 'rx_stopped', 'nutraukto paskyrimo duoti negalima');
select bandymas.draudziama($$select bandymas.prideti(5, 'vax', '{"v_skiepas":"Td","v_patikra":"taip","v_be_antro":"x"}')$$, 'missing:v_partija', 'skiepui butina partija');
select bandymas.draudziama($$select bandymas.prideti(5, 'vax', '{"v_skiepas":"Td","v_partija":"A1","v_patikra":"taip"}')$$, 'missing:v_antras', 'skiepui butinas antras zmogus');
select bandymas.prideti(5, 'vax', '{"v_skiepas":"Td","v_partija":"A1","v_patikra":"taip","v_be_antro":"Vienas budejau"}');
select bandymas.lygu(jsonb_array_length(public.clinic_meds(bandymas.misija()) -> 'vax') || (public.clinic_meds(bandymas.misija()) ? 'cd')::text, '1false', 'medikas mato skiepus, bet ne kontroliuojamu sarasa');
select bandymas.draudziama($$select public.clinic_cd_check(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000c1', true, '')$$, 'denied', 'medikas netikrina');
select bandymas.kaip('k.reg', false);
select bandymas.draudziama($$select public.clinic_meds(bandymas.misija())$$, 'denied', 'registracija vaistu nemato');
select bandymas.draudziama($$select bandymas.duoti('{}')$$, 'denied', 'registracija vaistu neraso');
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?| '{rx,given,vax}' or public.clinic_card(bandymas.pac(5)) -> 'team' <> 'null', false, 'registracija vaistu nemato ir korteleje');
select bandymas.kaip('k.keicia');
select bandymas.lygu(jsonb_array_length(public.clinic_meds(bandymas.misija()) -> 'cd'), 1, 'valdymo grandis mato kontroliuojamus');
select bandymas.draudziama($$select public.clinic_cd_check(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000c1', true, '')$$, 'denied', 'valdymo grandis netikrina');
select bandymas.kaip('k.vad', false);
select bandymas.draudziama($$select public.clinic_cd_check(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000c1', false, ' ')$$, 'missing:cd_note', 'neaiskumui butinas paaiskinimas');
select bandymas.draudziama(format($q$select public.clinic_cd_check(bandymas.pac(5), bandymas.pv(5), '%s', true, '')$q$, bandymas.irasas(5, 'given', 0) ->> 'id'), 'conflict', 'paprastas vaistas netikrinamas');
select public.clinic_cd_check(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000c1', false, 'Nera popieriniame registre');
select bandymas.lygu(public.clinic_meds(bandymas.misija()) #>> '{cd,0,rev,ok}', 'false', 'patikros isvada matoma');
select bandymas.kaip('k.adm');
select bandymas.draudziama($$select public.clinic_meds(bandymas.misija())$$, 'denied', 'nepaskirtas administratorius vaistu nemato');

-- 7e. Alergijų grupės (sąrašas laukia gydytojo patikros)
reset role;
create function bandymas.alergija(alergija text, vaistas text) returns boolean language sql as $$ select private.clinic_allergic(jsonb_populate_record(v, jsonb_build_object('allergy', 'yra', 'allergy_text', alergija)), vaistas) from public.clinic_visits v where id = bandymas.pac(5) $$;
select bandymas.lygu(bandymas.alergija(a, d), t, a || ' ir ' || d || ': ' || case when t then 'ispeja' else 'neispeja' end) from (values
  ('Penicilinui', 'Amoksicilinas 500 mg', true), ('penicilina', 'Amoxicillin/clavulanate', true), ('Amoksicilinui', 'Piperacilinas', true), ('Penicilinui', 'Ceftriaxone 1 g', true), ('Cefazolinui', 'Benzilpenicilinas', true), ('Penicilinui', 'Meropenemas', true),
  ('Penicilinui', 'Azitromicinas', false), ('Penicilinui', 'Klindamicinas', false), ('Sulfonamidams', 'Biseptol', true), ('Sulfa', 'Co-trimoxazole', true), ('Sulfonamidams', 'Magnio sulfatas', false), ('Magnio sulfatui', 'Biseptol', false),
  ('Aspirinui', 'Ibuprofenas', true), ('NVNU', 'Ketoprofenas', true), ('Ibuprofenui', 'Diclofenacum', true), ('Aspirinui', 'Paracetamolis', false), ('Eritromicinui', 'Azithromycin', true), ('Ciprofloksacinui', 'Levofloxacin', true), ('Doksiciklinui', 'Doxycycline', true),
  ('Lidokainui', 'Bupivakainas', true), ('Metronidazolui', 'Tinidazolas', true), ('Žemės riešutams', 'Amoksicilinas', false), ('Vaistams nuo skausmo', 'Ibuprofenas', false)) x(a, d, t);
select bandymas.kaip('k.med', false);
select bandymas.lygu(jsonb_array_length(public.clinic_card(bandymas.pac(5)) #> '{parts,groups}') > 5, true, 'langas gauna ta pati grupiu sarasa');
select bandymas.draudziama($$select bandymas.duoti('{"v_vaistas":"Amoksicilinas"}')$$, 'missing:v_alergija', 'tos pacios grupes vaistui butina priezastis');

-- 7f. Siuntimas, kontrolė ir paciento lapai
create function bandymas.siusti(ats jsonb default '{}', laukai jsonb default '{}') returns void language sql as $$ select public.clinic_save_ref(bandymas.pac(5), bandymas.pv(5), jsonb_build_object('v', '{"r_kam":"Hospital Central","r_diagnoze":"Fractura","r_priezastis":"Cirugia"}'::jsonb || ats, 'fields', laukai)) $$;
create function bandymas.zingsnis(kas text, tekstas text default '', kada timestamptz default now()) returns void language sql as $$ select public.clinic_ref_step(bandymas.pac(5), bandymas.pv(5), kas, kada, tekstas) $$;
create function bandymas.truksta() returns text language sql as $$ select string_agg(x, ' ' order by x collate "C") from jsonb_array_elements_text(public.clinic_card(bandymas.pac(5)) -> 'ref_lack') x $$;
select bandymas.kaip('k.reg', false);
select bandymas.draudziama($$select bandymas.siusti()$$, 'denied', 'registracija nesiuncia');
select bandymas.draudziama($$select public.clinic_followup(bandymas.misija())$$, 'denied', 'registracija kontroles saraso nemato');
select bandymas.kaip('k.keicia');
select bandymas.draudziama($$select bandymas.siusti()$$, 'denied', 'valdymo grandis siuntimo nekeicia');
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select bandymas.zingsnis('go')$$, 'conflict', 'be siuntimo isvykti negalima');
select bandymas.draudziama($$select bandymas.siusti('{"r_kam":" "}')$$, 'missing:r_kam', 'butina nurodyti istaiga');
select bandymas.draudziama($$select bandymas.siusti('{"r_veza":"oru"}')$$, 'bad_value:r_veza', 'nezinomas transportas atmetamas');
select bandymas.draudziama($$select bandymas.siusti('{"r_patikra":["kita"]}')$$, 'bad_value:r_patikra', 'nezinomas patikros punktas atmetamas');
select bandymas.siusti('{"r_veza":"vietos","r_vadovas":"taip"}', '{"perd_vieta":"Valencia","perd_tikslas":"stacionarus"}');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #>> '{data,perd_vieta}' || (public.clinic_card(bandymas.pac(5)) #> '{data,ref,v}' ? 'r_vadovas')::text, 'Valenciafalse', 'siuntimo laukai issaugoti, vadovo leidimas tik savo transportui');
select bandymas.lygu(bandymas.truksta() like '%p_stabilus%' and bandymas.truksta() like '%r_valdzia%' and bandymas.truksta() not like '%r_vadovas%', true, 'matyti, ko truksta');
select bandymas.siusti('{"r_veza":"mes","r_valdzia":"taip","r_informuota":"taip","r_transportas":"taip","r_sutikimas":"pasirase","r_patikra":["tapatybe","dokumentai","izoliacija","skausmas","deguonis","stabilus","iranga"]}');
select public.clinic_add(bandymas.pac(5), bandymas.pv(5), 'vital', '00000000-0000-4000-8000-0000000000d1', now() - interval '1 minute', '{"pulsas":"80"}');
select bandymas.lygu(replace(bandymas.truksta(), 'exam ', ''), 'r_lydi r_pavaduotojas r_vadovas', 'savo transportui butinas vadovas, pavaduotojas ir lydintis');
select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'vital', '00000000-0000-4000-8000-0000000000d1', 'x');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.clinic_card(bandymas.pac(5)) #> '{data,vitals}') where not value ? 'void' and (value ->> 'at')::timestamptz > now() - interval '1 hour') > 0 or bandymas.truksta() like '%vital%', true, 'klaidingas matavimas neuzskaitomas');
select bandymas.draudziama($$select bandymas.zingsnis('go')$$, 'missing:r_be', 'trukstant butina priezastis');
select bandymas.draudziama($$select bandymas.zingsnis('go', 'Skubu', now() + interval '1 hour')$$, 'bad_value:kada', 'isvykimas ne ateityje');
select bandymas.zingsnis('go', 'Skubu');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #> '{data,ref,go,lack}' ? 'r_vadovas', true, 'kas liko nepadaryta, irasyta');
select bandymas.draudziama($$select bandymas.siusti()$$, 'conflict', 'isvykus siuntimas nekeiciamas');
select bandymas.draudziama($$select bandymas.zingsnis('go', 'x')$$, 'conflict', 'antra karta isvykti negalima');
select bandymas.draudziama($$select bandymas.zingsnis('undo')$$, 'missing:void_reason', 'atsaukiant butina priezastis');
select bandymas.zingsnis('undo', 'Sugedo automobilis');
select bandymas.lygu(public.clinic_card(bandymas.pac(5)) #> '{data,ref}' ? 'go', false, 'isvykimas atsauktas');
select bandymas.zingsnis('go', 'Skubu');
select bandymas.draudziama($$select bandymas.zingsnis('got')$$, 'missing:r_prieme', 'butina kas prieme');
select bandymas.zingsnis('got', 'Dr. Perez');
select bandymas.draudziama($$select bandymas.zingsnis('undo', 'x')$$, 'conflict', 'priimto atsaukti negalima');
select bandymas.draudziama($$select bandymas.prideti(5, 'ctrl', '{"k_data":"2020-01-01","k_kodel":"x"}')$$, 'bad_value:k_data', 'kontrole ne praeityje');
select bandymas.draudziama($$select bandymas.prideti(5, 'ctrl', jsonb_build_object('k_data', current_date + 3))$$, 'missing:k_kodel', 'kontrolei butina priezastis');
select bandymas.prideti(5, 'ctrl', jsonb_build_object('k_data', current_date + 3, 'k_kodel', 'Perrisimas', 'k_kur', 'Clinic'), now(), '00000000-0000-4000-8000-0000000000e1');
select bandymas.draudziama($$select bandymas.prideti(5, 'slip', '{"sl_kalba":"lt"}')$$, 'missing:sl_dalys', 'lapui butina bent viena dalis');
select bandymas.draudziama($$select bandymas.prideti(5, 'slip', '{"sl_kalba":"fr","sl_dalys":["nuorasas"]}')$$, 'bad_value:sl_kalba', 'nezinoma kalba atmetama');
select bandymas.draudziama($$select bandymas.prideti(5, 'slip', '{"sl_kalba":"es","sl_dalys":["nuorasas"],"sl_diagnoze":"Lūžis"}')$$, 'missing:sl_isversta', 'kita kalba butina patvirtinti vertima');
select bandymas.draudziama($$select bandymas.prideti(5, 'slip', '{"sl_kalba":"es","sl_dalys":["vaistai"]}')$$, 'slip_no_meds', 'be namo skirtu vaistu lenteles nera');
select bandymas.prideti(5, 'rx', '{"v_vaistas":"Paracetamolis","v_doze":"500 mg","v_kelias":"po","v_daznis":"3 k./d.","v_kur":"namo","v_dienos":"3","v_rytas":"1","v_vakaras":"1"}');
select bandymas.prideti(5, 'slip', '{"sl_kalba":"es","sl_dalys":["vaistai","nuorasas"]}');
select bandymas.lygu(concat_ws(' ', bandymas.irasas(5, 'slips', 0) #>> '{v,meds,0,v_rytas}', (bandymas.irasas(5, 'slips', 0) #> '{v,meds,0}') ? 'v_daznis', bandymas.irasas(5, 'slips', 0) #>> '{v,ctrl,k_kur}', (bandymas.irasas(5, 'slips', 0) #> '{v,ctrl}') ? 'k_kodel', bandymas.irasas(5, 'slips', 0) #>> '{v,kam}'), '1 f Clinic f Hospital Central', 'lape vaistai, kontrole ir istaiga, be neisverstu tekstu');
select bandymas.prideti(5, 'rx', '{"v_vaistas":"Metoklopramidas","v_doze":"10 mg","v_kelias":"iv","v_daznis":"1 k.","v_kur":"klinikoje","v_rytas":"1"}');
select bandymas.lygu(exists (select 1 from jsonb_array_elements(public.clinic_card(bandymas.pac(5)) #> '{data,rx}') where value #>> '{v,v_vaistas}' = 'Metoklopramidas' and value -> 'v' ? 'v_rytas'), false, 'klinikoje duodamam vaistui dienos lentele nesaugoma');
select bandymas.lygu(jsonb_array_length(public.clinic_followup(bandymas.misija()) -> 'ctrls') || ' ' || jsonb_array_length(public.clinic_followup(bandymas.misija()) -> 'refs'), '1 1', 'kontrole ir siuntimas misijos sarase');
select bandymas.draudziama($$select public.clinic_ctrl_done(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000e1', '', '')$$, 'missing:k_baigtis', 'butina kontroles baigtis');
select public.clinic_ctrl_done(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000e1', 'atvyko', 'Gyja');
select bandymas.lygu(public.clinic_followup(bandymas.misija()) #>> '{ctrls,0,rev,res}', 'atvyko', 'kontroles baigtis irasyta');
select bandymas.kaip('k.keicia');
select bandymas.lygu(public.clinic_followup(bandymas.misija()) ? 'nodate', true, 'valdymo grandis mato kontroles sarasa');
select bandymas.kaip('k.reg', false);
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?| '{ref,ctrls,slips,perd_vieta}' or public.clinic_card(bandymas.pac(5)) -> 'ref_lack' <> 'null', false, 'registracija siuntimo korteleje nemato');

-- 7g. Gimimai, mirtys ir skysčiai
create function bandymas.gime(ats jsonb default '{}', kodas uuid default gen_random_uuid()) returns void language sql as $$ select bandymas.prideti(5, 'birth', '{"g_gyvas":"taip","g_lytis":"moteris","g_svoris":"3,2","g_budas":"naturalus","g_vieta":"Klinika","g_prieme":"Jurga"}'::jsonb || ats, now(), kodas) $$;
create function bandymas.mire(ats jsonb default '{}', kodas uuid default gen_random_uuid()) returns void language sql as $$ select bandymas.prideti(5, 'death', '{"m_kur":"klinikoje","m_vieta":"Klinika","m_diagnoze":"Sepsis","m_priezastis":"Sokas","m_nestumas":"ne"}'::jsonb || ats, now(), kodas) $$;
select bandymas.rasyti(5, 30, 'vyras');
select bandymas.kaip('k.reg', false);
select bandymas.draudziama($$select bandymas.gime()$$, 'denied', 'registracija gimimo neraso');
select bandymas.draudziama($$select public.clinic_registers(bandymas.misija())$$, 'denied', 'registracija registru nemato');
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select bandymas.gime()$$, 'birth_sex', 'vyrui gimimo neirasysi');
reset role;
select bandymas.rasyti(5, 30, 'nescia');
select bandymas.kaip('k.med', false);
select bandymas.draudziama($$select bandymas.gime('{"g_svoris":""}')$$, 'missing:g_svoris', 'gyvam naujagimiui butinas svoris');
select bandymas.draudziama($$select bandymas.gime('{"g_apgar1":"11"}')$$, 'bad_value:g_apgar1', 'Apgar iki 10');
select bandymas.draudziama($$select bandymas.gime('{"g_apgar5":"7,5"}')$$, 'bad_value:g_apgar1', 'Apgar sveikasis');
select bandymas.gime('{"g_apgar1":"8","g_apgar5":"9"}', '00000000-0000-4000-8000-0000000000f1');
select bandymas.gime('{"g_gyvas":"ne","g_svoris":""}', '00000000-0000-4000-8000-0000000000f2');
select bandymas.draudziama($$select public.clinic_newborn(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000f2', gen_random_uuid())$$, 'conflict', 'negyvam naujagimiui kortele nekuriama');
select bandymas.lygu(public.clinic_newborn(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000f1', bandymas.pac(77)), bandymas.pac(77), 'naujagimio kortele sukurta');
select bandymas.lygu(public.clinic_newborn(bandymas.pac(5), 1, '00000000-0000-4000-8000-0000000000f1', bandymas.pac(77)), bandymas.pac(77), 'pakartotas siuntimas antros nesukuria');
select bandymas.draudziama($$select public.clinic_newborn(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000f1', gen_random_uuid())$$, 'conflict', 'antra kortele tam paciam gimimui negalima');
select bandymas.lygu(concat_ws(' ', public.clinic_card(bandymas.pac(77)) #>> '{data,age}', public.clinic_card(bandymas.pac(77)) #>> '{data,sex}', public.clinic_card(bandymas.pac(77)) #>> '{data,mother,visit}' = bandymas.pac(5)::text, public.clinic_card(bandymas.pac(77)) #>> '{data,svoris}', bandymas.irasas(5, 'births', 0) #>> '{baby,visit}' = bandymas.pac(77)::text), '0 moteris t 3.2 t', 'naujagimio ir motinos korteles susietos');
select bandymas.draudziama($$select bandymas.mire('{"m_priezastis":""}')$$, 'missing:m_priezastis', 'mirciai butina priezastis');
select bandymas.mire('{}', '00000000-0000-4000-8000-0000000000f3');
select bandymas.draudziama($$select bandymas.mire()$$, 'death_exists', 'antros mirties neirasysi');
select public.clinic_void(bandymas.pac(5), bandymas.pv(5), 'death', '00000000-0000-4000-8000-0000000000f3', 'Ne tas pacientas');
select bandymas.lygu(jsonb_array_length(public.clinic_registers(bandymas.misija()) -> 'deaths'), 0, 'klaidinga mirtis i registra nepatenka');
select bandymas.mire();
select bandymas.lygu(concat_ws(' ', jsonb_array_length(public.clinic_registers(bandymas.misija()) -> 'deaths'), jsonb_array_length(public.clinic_registers(bandymas.misija()) -> 'births')), '1 2', 'registruose mirtis ir abu gimimai');
select bandymas.draudziama($$select bandymas.prideti(5, 'fluid', '{"pastaba":"x"}')$$, 'empty_entry', 'tuscias skysciu irasas atmetamas');
select bandymas.draudziama($$select bandymas.prideti(5, 'fluid', '{"s_burna":"6000"}')$$, 'bad_value:s_burna', 'per didelis kiekis atmetamas');
select bandymas.prideti(5, 'fluid', '{"s_burna":"120","s_slapimas":"40"}');
select bandymas.lygu(bandymas.irasas(5, 'fluids', 0) #>> '{v,s_burna}', '120', 'skysciai irasyti');
select bandymas.kaip('k.keicia');
select bandymas.lygu(public.clinic_registers(bandymas.misija()) ? 'nodeath', true, 'valdymo grandis mato registrus');
select bandymas.draudziama($$select public.clinic_newborn(bandymas.pac(5), bandymas.pv(5), '00000000-0000-4000-8000-0000000000f1', gen_random_uuid())$$, 'denied', 'valdymo grandis naujagimio kortelės nekuria');
select bandymas.kaip('k.reg', false);
select bandymas.lygu((public.clinic_card(bandymas.pac(5)) -> 'data') ?| '{births,deaths,fluids}' or (public.clinic_card(bandymas.pac(77)) -> 'data') ? 'mother', false, 'registracija gimimu ir mirciu nemato');

-- 8. Netekus misijos netenkama ir klinikos
select bandymas.kaip('k.adm');
select public.set_item_right(bandymas.misija(), bandymas.id('k.med'), 0);
select bandymas.kaip('k.med', false);
select bandymas.draudziama('select public.clinic_card((bandymas.v(1)).id)', 'visit_not_found', 'netekes misijos nebemato pacientu');
rollback;
