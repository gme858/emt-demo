-- Mokymų modulio bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/mokymai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
create function bandymas.siandien() returns date language sql stable security definer as $$ select private.today() $$;

insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.sys', '{}', true), bandymas.zmogus('b.adm', '{"mok":3}'), bandymas.zmogus('b.instr', '{"mok":2}'), bandymas.zmogus('b.mato', '{"mok":1}'), bandymas.zmogus('b.kom', '{"kom":1}'), bandymas.zmogus('b.med'), bandymas.zmogus('b.log'),
  bandymas.zmogus('b.kand'), bandymas.zmogus('b.svet', '{"mok":3}', true, 'kita');
-- Kad skaičiuojant nesimaišytų jau esantys žmonės
update public.crew set active = false where team_id = 'lt-emt';
update public.candidates set status = 'ended' where team_id = 'lt-emt';
insert into public.crew (id, team_id, name, role, user_id) values ('b1', 'lt-emt', 'B Medikas', 'gydytojas', bandymas.id('b.med')), ('b2', 'lt-emt', 'B Logistas', 'logistas', bandymas.id('b.log')), ('b3', 'lt-emt', 'B Be paskyros', 'slaugytojas', null),
  ('b4', 'kita', 'B Svetimas', 'gydytojas', bandymas.id('b.svet'));
insert into public.candidates (team_id, name, stage, user_id) values ('lt-emt', 'B Kandidatas', 'x', bandymas.id('b.kand'));

-- Dabartinio žmogaus kursas ir instruktoriaus matomas kursas
create function bandymas.mano(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.my_training()) x where x ->> 'id' = c $$;
create function bandymas.kursas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_state('lt-emt') -> 'list') x where x ->> 'id' = c $$;
create function bandymas.v(c text) returns integer language sql as $$ select (bandymas.kursas(c) ->> 'version')::int $$;
create function bandymas.dalis(c text, n integer) returns text language sql as $$ select bandymas.kursas(c) #>> array['parts', n::text, 'id'] $$;
create function bandymas.pdf() returns text language sql as $$ select encode('%PDF-1.4 bandymas'::bytea, 'base64') $$;

-- Kas ką gali kurti
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.training_save('lt-emt', null, null, '{"title": "X", "who": "all"}')$$, 'denied', 'matantis kurso nesukuria');
select bandymas.kaip('b.med');
select bandymas.draudziama($$select public.training_state('lt-emt')$$, 'denied', 'narys be teisės instruktoriaus sąrašo negauna');
select bandymas.kaip('b.svet');
select bandymas.draudziama($$select public.training_state('lt-emt')$$, 'denied', 'kitos komandos administratorius sąrašo negauna');
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_save('lt-emt', null, null, '{"title": " ", "who": "all"}')$$, 'need_title', 'kursui reikia pavadinimo');
select bandymas.draudziama($$select public.training_save('lt-emt', null, null, '{"title": "X", "who": "all", "must": true}')$$, 'need_due', 'privalomam kursui reikia termino');
select bandymas.draudziama(format('select public.training_save(''lt-emt'', null, null, %L)', jsonb_build_object('title', 'X', 'who', 'all', 'must', true, 'due', bandymas.siandien() - 1)), 'past_due', 'praėjusio termino įrašyti neleidžia');
insert into bandymas.k select 'c', public.training_save('lt-emt', null, null, jsonb_build_object('title', 'Medikų kursas', 'who', 'medic', 'must', true, 'due', bandymas.siandien() + 10, 'months', 12));

-- Kurso dalys
select bandymas.draudziama($$select public.training_set_state(bandymas.g('c'), 1, 'open')$$, 'training_empty', 'tuščio kurso paskelbti negalima');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('c'), null, null, '{"kind": "file", "title": "A"}')$$, 'need_file', 'dokumentui reikia failo');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('c'), null, null, '{"kind": "file", "title": "A"}', 'a.pdf', encode('<html>', 'base64'))$$, 'bad_file', 'netinkamo failo nepriima');
insert into bandymas.k select 'p1', public.training_save_part(bandymas.g('c'), null, null, '{"kind": "file", "title": "Skaidrės"}', 'a.pdf', bandymas.pdf());
insert into bandymas.k select 'p2', public.training_save_part(bandymas.g('c'), null, null, '{"kind": "quiz", "title": "Pasitikrinkite", "items": [{"q": "Vienas?", "a": ["taip", "ne"], "ok": 1}, {"q": "Du?", "a": ["a", "b", "c"], "ok": 2}]}');
insert into bandymas.k select 'p3', public.training_save_part(bandymas.g('c'), null, null, '{"kind": "video", "title": "Vaizdo įrašas"}');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('c'), null, null, '{"kind": "quiz", "title": "K", "items": [{"q": "Vienas?", "a": ["taip", "ne"], "ok": 2}]}')$$, 'need_items', 'teisingas atsakymas turi būti vienas iš pateiktų');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('c'), null, null, '{"kind": "live", "title": "S", "at": "2099-01-01T10:00:00Z", "url": "javascript:alert(1)"}')$$, 'bad_url', 'priimama tik https nuoroda');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')), null, 'neskelbto kurso narys nemato');
select bandymas.draudziama($$select public.my_training_mark(bandymas.g('p1'))$$, 'training_gone', 'neskelbto kurso dalies nepažymi');
select bandymas.draudziama($$select public.training_file(bandymas.g('p1'))$$, 'training_gone', 'neskelbto kurso failo negauna');
select bandymas.kaip('b.instr');
select public.training_move_part(bandymas.g('p2'), 1, 'up');
select bandymas.lygu(bandymas.dalis(bandymas.g('c'), 0), bandymas.g('p2'), 'dalis pakeliama aukštyn');
select bandymas.draudziama($$select public.training_set_state(bandymas.g('c'), 7, 'open')$$, 'conflict', 'sena versija atmetama');
select public.training_set_state(bandymas.g('c'), 1, 'open');

-- Nario kelias
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')) -> 'must', 'true'::jsonb, 'medikui kursas privalomas');
select bandymas.lygu(position('"ok"' in public.my_training()::text), 0, 'teisingų atsakymų narys negauna');
select bandymas.lygu(public.training_file(bandymas.g('p1')) ->> 'data', bandymas.pdf(), 'narys atidaro dokumentą');
select bandymas.lygu(public.my_training_mark(bandymas.g('p1')) -> 'done', 'false'::jsonb, 'perskaityta viena dalis, kursas dar nebaigtas');
select bandymas.lygu(public.my_training_mark(bandymas.g('p2'), '{0,2}') -> 'wrong', '[0]'::jsonb, 'parodoma, kuris atsakymas neteisingas');
select bandymas.lygu(public.my_training_mark(bandymas.g('p2')) -> 'wrong', '[0, 1]'::jsonb, 'be atsakymų klausimai neįskaitomi');
select bandymas.draudziama($$select public.my_training_mark(bandymas.g('p3'))$$, 'bad_request', 'vaizdo įrašo vietos pažymėti negalima');
select bandymas.lygu(public.my_training_mark(bandymas.g('p2'), '{1,2}'), jsonb_build_object('done', true, 'until', (bandymas.siandien() + interval '12 months')::date), 'kursas baigtas ir be vaizdo įrašo');
select bandymas.draudziama($$select public.my_training_mark(bandymas.g('p1'))$$, 'training_done', 'galiojančio kurso iš naujo nežymi');
select bandymas.draudziama($$select * from public.training_passes$$, 'permission denied', 'lentelių tiesiogiai neskaito');
select bandymas.draudziama($$select public.training_remind(bandymas.g('c'), 2)$$, 'denied', 'narys priminti negali');
select bandymas.kaip('b.log');
select bandymas.lygu(bandymas.mano(bandymas.g('c')) -> 'must', 'false'::jsonb, 'logistui medikų kursas matomas, bet neprivalomas');
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_training(), '[]'::jsonb, 'kandidatas narių kursų nemato');
select bandymas.draudziama($$select public.training_file(bandymas.g('p1'))$$, 'training_gone', 'kandidatas narių kurso failo negauna');
select bandymas.kaip('b.svet');
select bandymas.lygu(public.my_training(), '[]'::jsonb, 'kitos komandos kursų nematyti');
select bandymas.draudziama($$select public.training_file(bandymas.g('p1'))$$, 'training_gone', 'kitos komandos failo negauna');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('c'), null, null, '{"kind": "video", "title": "S"}')$$, 'denied', 'į kitos komandos kursą nieko neįdeda');
select bandymas.draudziama($$select public.member_training('b1')$$, 'denied', 'kitos komandos nario kursų nemato');

-- Kas baigė
select bandymas.kaip('b.mato');
select bandymas.lygu((select jsonb_object_agg(x ->> 'name', x ->> 'at' is not null) from jsonb_array_elements(bandymas.kursas(bandymas.g('c')) -> 'people') x), '{"B Medikas": true, "B Be paskyros": false}'::jsonb, 'matyti, kas baigė, ir narys be paskyros');
select bandymas.lygu(position('"ok"' in public.training_state('lt-emt')::text), 0, 'vien matančiam atsakymai nerodomi');
select bandymas.kaip('b.kom');
select bandymas.lygu(jsonb_array_length(public.member_training('b1')), 1, 'nario kortelėje matomas baigtas kursas');
select bandymas.lygu(public.member_training('b3') #> '{0,at}', 'null'::jsonb, 'nario kortelėje matomas nebaigtas privalomas kursas');

-- Priminimas ir skelbimo nuėmimas
select bandymas.kaip('b.instr');
select public.training_remind(bandymas.g('c'), 2);
select bandymas.draudziama($$select public.training_remind(bandymas.g('c'), 3)$$, 'training_reminded', 'tą pačią dieną antrą kartą nepriminama');
select public.training_move_part(bandymas.g('p1'), 1, 'drop');
select bandymas.draudziama($$select public.training_move_part(bandymas.g('p2'), 1, 'drop')$$, 'training_empty', 'paskutinės būtinos paskelbto kurso dalies pašalinti negalima');
select bandymas.draudziama($$select public.training_set_state(bandymas.g('c'), 3, 'closed')$$, 'denied', 'nuo skelbimo nuima tik administruojantis');
select bandymas.kaip('b.adm');
select public.training_set_state(bandymas.g('c'), 3, 'closed');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')), null, 'nuimto kurso narys nebemato');
select bandymas.kaip('b.kom');
select bandymas.lygu(jsonb_array_length(public.member_training('b1')), 1, 'baigimo įrašas lieka ir nuėmus kursą');

-- Galiojimo pabaiga: kursas einamas iš naujo
select bandymas.kaip('b.adm');
select public.training_set_state(bandymas.g('c'), 4, 'open');
reset role;
update public.training_passes set at = now() - interval '11 months', until = bandymas.siandien() + 30 where training_id = bandymas.g('c');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')) #> '{parts,0,done}', 'false'::jsonb, 'artėjant galiojimo pabaigai dalys vėl nepažymėtos');
select bandymas.lygu(public.my_training_mark(bandymas.g('p2'), '{1,2}') -> 'done', 'true'::jsonb, 'kursas baigiamas antrą kartą');
reset role;
select bandymas.lygu((select array_agg(round order by round) from public.training_passes where training_id = bandymas.g('c')), '{1,2}', 'senas baigimo įrašas lieka');

-- Seminaras ir kandidatai
select bandymas.kaip('b.instr');
insert into bandymas.k select 's', public.training_save('lt-emt', null, null, '{"title": "Įvadas", "who": "cand", "months": 1}');
insert into bandymas.k select 's1', public.training_save_part(bandymas.g('s'), null, null, jsonb_build_object('kind', 'live', 'title', 'Seminaras', 'at', now() + interval '1 day', 'host', 'B', 'url', 'https://pavyzdys.lt/a'));
select public.training_set_state(bandymas.g('s'), 1, 'open');
select bandymas.kaip('b.kand');
select public.my_training_going(bandymas.g('s1'), true);
select bandymas.draudziama($$select public.my_training_mark(bandymas.g('s1'))$$, 'training_early', 'dalyvavimo prieš seminarą nepažymi');
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.kursas(bandymas.g('s')) #> '{parts,0,going}', '1'::jsonb, 'instruktorius mato, kiek žmonių dalyvaus');
select public.training_save_part(bandymas.g('s'), bandymas.g('s1'), 1, jsonb_build_object('title', 'Seminaras', 'at', now() - interval '1 hour', 'url', ''));
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_training_mark(bandymas.g('s1')) -> 'done', 'true'::jsonb, 'po seminaro kandidatas baigia kursą');
select bandymas.lygu(bandymas.mano(bandymas.g('s')) -> 'open', 'false'::jsonb, 'trumpai galiojantis kursas iškart iš naujo neprašomas');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('s')), null, 'narys kandidatų kurso nemato');

-- Žurnalas ir jungiklis
select bandymas.kaip('b.sys');
select bandymas.lygu((select count(*) > 5 from jsonb_array_elements(public.audit_list('lt-emt', 'mok', '', null, null, null) -> 'rows') x), true, 'veiksmai matomi bendrame žurnale');
select public.set_module('lt-emt', 'mok', false);
select bandymas.kaip('b.med');
select bandymas.lygu(public.my_training(), '[]'::jsonb, 'išjungus modulį kursų nematyti');
select bandymas.draudziama($$select public.training_file(bandymas.g('p2'))$$, 'training_gone', 'išjungus modulį failų negauna');
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_state('lt-emt')$$, 'denied', 'išjungus modulį instruktoriaus langas uždarytas');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_training('b1'), null, 'išjungus modulį kursų nėra ir nario kortelėje');
rollback;
