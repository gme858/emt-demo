-- Mokymų grupių bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/grupes.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.atr', '{"atr":2}'), bandymas.zmogus('b.adm', '{"atr":3}'), bandymas.zmogus('b.mok', '{"mok":2}'), bandymas.zmogus('b.mato', '{"mok":1}'), bandymas.zmogus('b.be', '{"kom":3}'), bandymas.zmogus('b.kand'), bandymas.zmogus('b.kand2'), bandymas.zmogus('b.svet', '{"mok":3,"atr":3}', false, 'kita');
update public.candidates set status = 'ended' where team_id = 'lt-emt';
update public.selection_setup set data = data || '{"stages": [{"id": "a", "name": "Pradžia", "info": ""}, {"id": "m", "name": "Mokymai", "info": "", "group": true}, {"id": "z", "name": "Toliau", "info": ""}], "docs": [{"id": "d1", "name": "Pažyma", "note": "", "stage": "a", "type": "file", "kind": null, "must": true, "dated": false, "medic": false}], "form_stage": null, "talk_stage": null}' where team_id = 'lt-emt';
insert into public.candidates (id, team_id, name, role, stage, user_id) values ('k1', 'lt-emt', 'B Pirmas', 'gydytojas', 'm', bandymas.id('b.kand')), ('k2', 'lt-emt', 'B Antras', null, 'm', bandymas.id('b.kand2')), ('k3', 'lt-emt', 'B Trečias', null, 'a', null), ('k4', 'lt-emt', 'B Ketvirtas', null, 'm', null), ('ks', 'kita', 'B Svetimas', null, 'm', null);
insert into public.trainings (id, team_id, title, who, state, by_name) values ('t1', 'lt-emt', 'Įvadas', 'cand', 'open', 'B'), ('t2', 'lt-emt', 'Nariams', 'all', 'open', 'B');

create function bandymas.gr(g text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.group_state('lt-emt') -> 'list') x where x ->> 'id' = g $$;
create function bandymas.v(g text) returns integer language sql as $$ select (bandymas.gr(g) ->> 'version')::int $$;
create function bandymas.kas(g text, k text) returns jsonb language sql as $$ select x from jsonb_array_elements(bandymas.gr(g) -> 'people') x where x ->> 'id' = k $$;
create function bandymas.f(d jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object('name', 'Sausio grupė', 'stage', 'm', 'starts', now() + interval '3 days', 'ends', now() + interval '5 days', 'place', 'Pramanyta g. 1', 'teachers', 'P. Mokytojas', 'info', 'Batai', 'places', 3, 'course', 't1', 'people', '["k1", "k2"]'::jsonb) || d $$;
-- laiko pastumti per funkcijas negalima
create function bandymas.praejo(g text) returns void language sql security definer as $$ update public.train_groups set starts_at = now() - interval '2 days', ends_at = now() - interval '1 hour' where id = g $$;
create function bandymas.darbai() returns jsonb language sql as $$ select public.my_work('lt-emt') -> 'groups' $$;
create function bandymas.kortele(k text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.selection_list('lt-emt') -> 'list') x where x ->> 'id' = k $$;

-- Teisės
select bandymas.kaip('b.be');
select bandymas.draudziama($$select public.group_state('lt-emt')$$, 'denied', 'be Atrankos ir Mokymų teisės grupių nemato');
select bandymas.kaip('b.svet');
select bandymas.draudziama($$select public.group_state('lt-emt')$$, 'denied', 'kita komanda grupių nemato');
select bandymas.kaip('b.mato');
select bandymas.lygu(public.group_state('lt-emt') -> 'free', 'null'::jsonb, 'matantis kandidatų sąrašo negauna');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f())$$, 'denied', 'matantis grupės nesudaro');
select bandymas.kaip('b.kand');
select bandymas.draudziama($$select public.group_state('lt-emt')$$, 'denied', 'kandidatas grupių sąrašo negauna');

-- Sudarymas
select bandymas.kaip('b.atr');
select bandymas.lygu(bandymas.darbai(), '{"wait": 3}', 'darbuose matosi trys laukiantys');
select bandymas.lygu(bandymas.kortele('k3') -> 'group_waits', 'false'::jsonb, 'ankstesnio etapo kandidatas dar nelaukia');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"name": " "}'))$$, 'need_title', 'reikia pavadinimo');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"starts": ""}'))$$, 'group_time', 'reikia laiko');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f(jsonb_build_object('ends', now())))$$, 'group_order', 'pabaiga vėliau už pradžią');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"stage": "a"}'))$$, 'bad_request', 'etapui be grupių grupės nesudaro');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"places": 1}'))$$, 'group_full', 'daugiau nei vietų neįtraukia');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"course": "t2"}'))$$, 'bad_request', 'narių kurso kandidatams nepriskiria');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"people": ["ks"]}'))$$, 'conflict', 'kitos komandos kandidato neįtraukia');
insert into bandymas.k select 'g', public.group_save('lt-emt', null, null, bandymas.f());
select bandymas.lygu(jsonb_array_length(bandymas.gr(bandymas.g('g')) -> 'people'), 2, 'grupėje du kandidatai');
select bandymas.lygu(bandymas.darbai(), '{"wait": 1}', 'laukia tik neįtrauktas');
select bandymas.draudziama($$select public.group_save('lt-emt', null, null, bandymas.f('{"people": ["k1"]}'))$$, 'group_busy', 'dviejose nebaigtose grupėse būti negali');
select bandymas.lygu(bandymas.kortele('k1') #>> '{group,name}', 'Sausio grupė', 'grupė matosi kandidatų sąraše');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.candidate_card('k1') -> 'log') x where x ->> 'action' = 'group_in'), 1, 'kandidato istorijoje įrašyta');
select bandymas.kaip('b.mok');
select bandymas.lygu(jsonb_array_length(bandymas.gr(bandymas.g('g')) -> 'people'), 2, 'instruktorius mato tą pačią grupę');
select bandymas.lygu(bandymas.darbai(), null::jsonb, 'instruktoriui laukiančių kandidatų neprimena');

-- Kandidato puslapis
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_selection() #>> '{group,place}', 'Pramanyta g. 1', 'kandidatas mato vietą');
select bandymas.lygu(public.my_selection() #>> '{group,course,title}', 'Įvadas', 'kandidatas mato, kokį kursą baigti');
select bandymas.lygu((public.my_selection() -> 'group') ?| array['people', 'note'], false, 'kitų dalyvių ir pastabų negauna');
select public.my_group_going(bandymas.g('g'), 1, true);
select bandymas.kaip('b.atr');
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') -> 'going', 'true'::jsonb, 'atsakymas matomas');
select public.group_save('lt-emt', bandymas.g('g'), 1, bandymas.f('{"name": "Nauja"}'));
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') -> 'going', 'true'::jsonb, 'pakeitus pavadinimą atsakymas lieka');
select public.group_save('lt-emt', bandymas.g('g'), 2, bandymas.f('{"place": "Kitur", "people": ["k1", "k2", "k4"]}'));
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') -> 'going', 'null'::jsonb, 'pakeitus vietą klausiama iš naujo');
select bandymas.draudziama($$select public.group_save('lt-emt', bandymas.g('g'), 2, bandymas.f())$$, 'conflict', 'pasenusio lango pakeitimų nepriima');
select bandymas.kaip('b.kand');
select bandymas.draudziama($$select public.my_group_going(bandymas.g('g'), 1, true)$$, 'conflict', 'į seną laiką neatsako');
select bandymas.kaip('b.svet');
select bandymas.draudziama($$select public.group_cancel(bandymas.g('g'), 3)$$, 'denied', 'kita komanda neatšaukia');

-- Rezultatai
select bandymas.kaip('b.mok');
select bandymas.draudziama($$select public.group_mark(bandymas.g('g'), 3, '[]', false)$$, 'group_early', 'neprasidėjus rezultatų nežymi');
select bandymas.praejo(bandymas.g('g'));
select bandymas.lygu(bandymas.darbai() #>> '{due,0,name}', 'Sausio grupė', 'darbuose primena pažymėti');
select public.group_mark(bandymas.g('g'), 3, '[{"id": "k1", "result": "passed", "note": "Labai gerai"}, {"id": "k2", "result": null}]', false);
select bandymas.draudziama($$select public.group_mark(bandymas.g('g'), 4, '[{"id": "k2", "result": "failed"}]', true)$$, 'group_results', 'visus reikia pažymėti');
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_selection() #> '{group,result}', 'null'::jsonb, 'iki pabaigos rezultato nemato');
select bandymas.kaip('b.mok');
select public.group_mark(bandymas.g('g'), 4, '[{"id": "k1", "result": "passed", "note": "Labai gerai"}, {"id": "k2", "result": "failed"}, {"id": "k4", "result": "passed"}]', true);
select bandymas.draudziama($$select public.group_next(bandymas.g('g'), 5, '{k1}')$$, 'denied', 'instruktorius etapo nekeičia');
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') ? 'lack', false, 'instruktorius dokumentų trūkumo nemato');
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_selection() #>> '{group,result}', 'passed', 'kandidatas mato, kad baigė');
select bandymas.lygu(public.my_selection()::text like '%Labai gerai%', false, 'pastabos nemato');
select bandymas.kaip('b.atr');
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') -> 'lack', '["Pažyma"]'::jsonb, 'matosi, ko trūksta dokumentuose');
select bandymas.lygu(bandymas.darbai(), '{"wait": 1}', 'nebaigęs vėl laukia grupės');
select bandymas.lygu(public.group_next(bandymas.g('g'), 5, '{k1,k2,k4}'), 2, 'perkelia tik baigusius');
select bandymas.lygu(bandymas.kortele('k1') ->> 'stage', 'z', 'kandidatas kitame etape');
select bandymas.lygu(bandymas.kortele('k2') ->> 'stage', 'm', 'nebaigęs lieka');
select bandymas.lygu(public.group_next(bandymas.g('g'), 5, '{k1,k4}'), 0, 'antrą kartą neperkelia');
select bandymas.draudziama($$select public.group_save('lt-emt', bandymas.g('g'), 5, bandymas.f())$$, 'conflict', 'baigtos grupės nekeičia');
select public.group_mark(bandymas.g('g'), 5, '[{"id": "k1", "result": "failed", "note": "Pataisyta"}]', true);
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') ->> 'result', 'failed', 'baigus rezultatą galima pataisyti');

-- Kita grupė, atšaukimas, atrankos nutraukimas
insert into bandymas.k select 'h', public.group_save('lt-emt', null, null, bandymas.f('{"name": "Antra", "people": ["k2", "k3"], "course": ""}'));
select public.end_candidate('k2', true);
select bandymas.lygu(jsonb_array_length(bandymas.gr(bandymas.g('h')) -> 'people'), 1, 'nutraukus atranką išimamas iš nebaigtos grupės');
select public.end_candidate('k1', true);
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') ->> 'note', '', 'pastaba ištrinta');
select bandymas.lygu(bandymas.kas(bandymas.g('g'), 'k1') ->> 'result', 'failed', 'rezultatas lieka');
select public.group_cancel(bandymas.g('h'), 1);
select bandymas.lygu(bandymas.gr(bandymas.g('h')) ->> 'state', 'cancelled', 'grupė atšaukta');
insert into bandymas.k select 'i', public.group_save('lt-emt', null, null, bandymas.f('{"name": "Trečia", "people": ["k3"]}'));
select bandymas.lygu(bandymas.gr(bandymas.g('i')) ->> 'state', 'open', 'atšaukus galima įtraukti į kitą grupę');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.home_state('lt-emt') #> '{days,items}') x where x ->> 'k' = 'group' and x ->> 'ref' = bandymas.g('i')), 3, 'pradžios lange matosi visos dienos');

-- Rezultatas įrašomas į mokymus
reset role;
insert into public.trainings (id, team_id, title, who, state, months, hours, by_name) values ('t3', 'lt-emt', 'Įvadiniai', 'cand', 'open', 12, 24, 'B');
insert into public.training_parts (id, team_id, training_id, sort, kind, title) values ('d1', 'lt-emt', 't3', 1, 'text', 'Skaityti'), ('d2', 'lt-emt', 't3', 2, 'meet', 'Praktika');
insert into public.candidates (id, team_id, name, role, stage) values ('k5', 'lt-emt', 'B Penktas', 'gydytojas', 'm'), ('k6', 'lt-emt', 'B Šeštas', 'gydytojas', 'm');
create function bandymas.irasai(k text) returns integer language sql security definer as $$ select count(*)::int from public.training_passes where training_id = 't3' and (candidate_id = k or crew_id = k) $$;
create function bandymas.val() returns numeric language sql security definer as $$ select hours from public.training_passes where training_id = 't3' and crew_id = 'n5' $$;
select bandymas.kaip('b.atr');
insert into bandymas.k select 'j', public.group_save('lt-emt', null, null, bandymas.f('{"name": "Su praktika", "people": ["k5", "k6"], "course": "t3"}'));
select bandymas.lygu(bandymas.kas(bandymas.g('j'), 'k5') -> 'studied', 'false'::jsonb, 'pasiruošimas neatliktas');
select bandymas.praejo(bandymas.g('j'));
select public.group_mark(bandymas.g('j'), 1, '[{"id": "k5", "result": "passed"}, {"id": "k6", "result": "absent"}]', false);
select bandymas.lygu(bandymas.irasai('k5'), 0, 'nebaigus mokymų įrašo nėra');
select public.group_mark(bandymas.g('j'), 2, '[]', true);
select bandymas.lygu(bandymas.irasai('k5'), 1, 'baigusiam be paskyros įrašas sukurtas');
select bandymas.lygu(bandymas.irasai('k6'), 0, 'neatvykusiam įrašo nėra');
select public.group_mark(bandymas.g('j'), 3, '[{"id": "k5", "result": "passed", "note": "x"}]', true);
select bandymas.lygu(bandymas.irasai('k5'), 1, 'pakartojus antro įrašo nėra');
select public.group_mark(bandymas.g('j'), 4, '[{"id": "k5", "result": "failed"}]', true);
select bandymas.lygu(bandymas.irasai('k5'), 0, 'pataisius įrašas atšauktas');
select public.group_mark(bandymas.g('j'), 5, '[{"id": "k5", "result": "passed"}]', true);
reset role;
insert into public.crew (id, team_id, name, role) values ('n5', 'lt-emt', 'B Penktas', 'gydytojas');
update public.candidates set crew_id = 'n5', status = 'member' where id = 'k5';
select bandymas.lygu(bandymas.irasai('n5'), 1, 'tapus nariu įrašas nario kortelėje');
select bandymas.kaip('b.mok');
select public.group_mark(bandymas.g('j'), 6, '[{"id": "k5", "result": "absent"}]', true);
select bandymas.lygu(bandymas.irasai('n5'), 0, 'pataisius ir nario įrašas atšauktas');
select public.group_mark(bandymas.g('j'), 7, '[{"id": "k5", "result": "passed"}]', true);
select bandymas.lygu(bandymas.irasai('n5'), 1, 'pažymėjus jau nariui įrašas jo kortelėje');
select bandymas.lygu(bandymas.irasai('k1'), 0, 'kursas be praktinės dalies neužskaitomas');
select bandymas.lygu(bandymas.val(), 24.0, 'neįrašius imamos kurso valandos');
select bandymas.draudziama($$select public.group_mark(bandymas.g('j'), 8, '[]', true, 0)$$, 'group_hours', 'nulis valandų netinka');
select bandymas.draudziama($$select public.group_mark(bandymas.g('j'), 7, '[]', true, 30)$$, 'conflict', 'pasenusi versija netinka');
select public.group_mark(bandymas.g('j'), 8, '[]', true, 30.5);
select bandymas.lygu(bandymas.val(), 30.5, 'tikros valandos įrašytos ir į esamą įrašą');
select bandymas.lygu(bandymas.irasai('n5'), 1, 'taisant valandas naujas įrašas neatsiranda');
select bandymas.lygu(bandymas.gr(bandymas.g('j')) -> 'hours', '30.5'::jsonb, 'grupė rodo trukmę');
select bandymas.lygu(bandymas.gr(bandymas.g('j')) -> 'course_hours', '24.0'::jsonb, 'grupė rodo kurso valandas');
select public.group_mark(bandymas.g('j'), 9, '[]', true, null);
select bandymas.lygu(bandymas.val(), 24.0, 'išvalius grįžta kurso valandos');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.group_mark(bandymas.g('j'), 10, '[]', true, 5)$$, 'denied', 'tik matantis valandų nekeičia');

-- Nustatymai
select bandymas.kaip('b.adm');
select public.save_selection('lt-emt', public.selection_list('lt-emt') -> 'setup', jsonb_set(public.selection_list('lt-emt') -> 'setup', '{stages,2,group}', 'true'));
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,stages,2,group}', 'true'::jsonb, 'grupės įjungiamos ir kitam etapui');
select bandymas.lygu((public.selection_list('lt-emt') #> '{setup,stages,0}') ? 'group', false, 'kiti etapai nepasikeitė');

reset role;
select bandymas.lygu((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public', 'private') and (p.proname like '%group%') and has_function_privilege('anon', p.oid, 'execute')), 0, 'neprisijungęs nieko nekviečia');
select bandymas.lygu(has_table_privilege('authenticated', 'public.train_group_people', 'select'), false, 'lentelė tiesiogiai neskaitoma');
select 'VISI MOKYMŲ GRUPIŲ BANDYMAI PAVYKO' as rezultatas;
rollback;
