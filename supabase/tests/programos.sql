-- Mokymų programų, praktinių mokymų ir baigimo įrašų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/programos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
  bandymas.zmogus('b.kand'), bandymas.zmogus('b.vad'), bandymas.zmogus('b.svet', '{"mok":3}', true, 'kita');
-- Kad skaičiuojant nesimaišytų jau esantys žmonės
update public.crew set active = false where team_id = 'lt-emt';
update public.candidates set status = 'ended' where team_id = 'lt-emt';
insert into public.crew (id, team_id, name, role, user_id) values ('b1', 'lt-emt', 'B Medikas', 'gydytojas', bandymas.id('b.med')), ('b2', 'lt-emt', 'B Logistas', 'logistas', bandymas.id('b.log')), ('b3', 'lt-emt', 'B Be paskyros', 'slaugytojas', null), ('b5', 'lt-emt', 'B Vadovas', 'pavaduotojas', bandymas.id('b.vad')),
  ('b4', 'kita', 'B Svetimas', 'gydytojas', bandymas.id('b.svet'));
insert into public.candidates (team_id, name, stage, user_id) values ('lt-emt', 'B Kandidatas', 'x', bandymas.id('b.kand'));

create function bandymas.kursas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_state('lt-emt') -> 'list') x where x ->> 'id' = c $$;
create function bandymas.mano(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.my_training()) x where x ->> 'id' = c $$;
create function bandymas.programa(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_state('lt-emt') -> 'programs') x where x ->> 'id' = c $$;
create function bandymas.zm(c jsonb, vardas text) returns jsonb language sql as $$ select x from jsonb_array_elements(c -> 'people') x where x ->> 'name' = vardas $$;
insert into public.candidates (id, team_id, name, stage) values ('bk2', 'lt-emt', 'B Kandidatas be paskyros', 'x');

-- Kursai: tekstas, išorinis kursas, praktiniai mokymai, valdymo grupė
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_save('lt-emt', null, null, '{"title": "X", "who": "all", "hours": 0}')$$, 'bad_hours', 'nulio valandų neįrašo');
insert into bandymas.k select 'bsafe', public.training_save('lt-emt', null, null, '{"title": "BSAFE", "who": "all", "hours": 1.5}');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('bsafe'), null, null, '{"kind": "link", "title": "K", "url": ""}')$$, 'bad_url', 'išoriniam kursui reikia nuorodos');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('bsafe'), null, null, '{"kind": "link", "title": "K", "url": "javascript:alert(1)"}')$$, 'bad_url', 'priimama tik https nuoroda');
insert into bandymas.k select 'bs1', public.training_save_part(bandymas.g('bsafe'), null, null, '{"kind": "link", "title": "BSAFE", "url": "https://pavyzdys.lt/bsafe"}');
select public.training_set_state(bandymas.g('bsafe'), 1, 'open');
insert into bandymas.k select 'mds', public.training_save('lt-emt', null, null, '{"title": "MDS", "who": "lead"}');
select bandymas.draudziama($$select public.training_save_part(bandymas.g('mds'), null, null, '{"kind": "text", "title": "K", "text": "  "}')$$, 'need_text', 'tuščio teksto neįrašo');
insert into bandymas.k select 'm1', public.training_save_part(bandymas.g('mds'), null, null, '{"kind": "text", "title": "Įvadas", "text": "Tekstas"}');
select public.training_set_state(bandymas.g('mds'), 1, 'open');
insert into bandymas.k select 'prak', public.training_save('lt-emt', null, null, '{"title": "Stovykla", "who": "all", "hours": 8}');
insert into bandymas.k select 'pr1', public.training_save_part(bandymas.g('prak'), null, null, '{"kind": "text", "title": "Pasiruošimas", "text": "Perskaitykite"}');
insert into bandymas.k select 'pr2', public.training_save_part(bandymas.g('prak'), null, null, '{"kind": "meet", "title": "Stovyklos statymas", "place": "Kaunas"}');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1}'', %L)', bandymas.siandien()), 'conflict', 'juodraščio baigti negalima');
select public.training_set_state(bandymas.g('prak'), 1, 'open');
select bandymas.lygu(jsonb_array_length(bandymas.kursas(bandymas.g('mds')) -> 'people'), 1, 'valdymo grupės kursas skirtas tik valdymo grupei');

-- Praktinę dalį patvirtina tik instruktorius
select bandymas.kaip('b.med');
select bandymas.lygu(public.my_training_mark(bandymas.g('pr1')) -> 'done', 'false'::jsonb, 'perskaičius kursas dar nebaigtas');
select bandymas.draudziama($$select public.my_training_mark(bandymas.g('pr2'))$$, 'bad_request', 'pats žmogus praktinės dalies nepažymi');
select public.my_training_going(bandymas.g('pr2'), true);
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1}'', %L)', bandymas.siandien()), 'denied', 'narys pats savęs nepažymi');
select bandymas.kaip('b.mato');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1}'', %L)', bandymas.siandien()), 'denied', 'matantis baigusių nežymi');
select bandymas.kaip('b.svet');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1}'', %L)', bandymas.siandien()), 'denied', 'kitos komandos instruktorius nežymi');
select bandymas.kaip('b.instr');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1}'', %L)', bandymas.siandien() + 1), 'record_date', 'būsima data nepriimama');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{}'', %L)', bandymas.siandien()), 'record_who', 'reikia bent vieno žmogaus');
select bandymas.draudziama(format('select public.training_record(bandymas.g(''prak''), ''{b1,b4}'', %L)', bandymas.siandien()), 'conflict', 'kitos komandos nario nepažymi');
select bandymas.lygu(public.training_record(bandymas.g('prak'), '{b1,b3}', bandymas.siandien() - 2), 2, 'pažymimi narys su paskyra ir be jos');
select public.training_record(bandymas.g('prak'), '{b1}', bandymas.siandien() - 2);
reset role;
select bandymas.lygu((select count(*) from public.training_passes where crew_id = 'b1'), 1::bigint, 'pakartojus antro įrašo nėra');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('prak')) -> 'pass' ->> 'by', 'b.instr', 'narys mato, kas patvirtino');
select bandymas.lygu(bandymas.mano(bandymas.g('prak')) -> 'open', 'false'::jsonb, 'patvirtinus kursas baigtas');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_training('b3') #>> '{0,at}', (bandymas.siandien() - 2)::text, 'be paskyros nario kortelėje yra mokymų data');
select bandymas.lygu((public.member_programs('b3') ->> 'hours')::numeric, 8::numeric, 'valandos sumuojamos');
select bandymas.kaip('b.instr');
select public.training_unrecord((bandymas.zm(bandymas.kursas(bandymas.g('prak')), 'B Be paskyros') ->> 'pass')::bigint);
select bandymas.lygu(bandymas.zm(bandymas.kursas(bandymas.g('prak')), 'B Be paskyros') -> 'at', 'null'::jsonb, 'klaidingas įrašas atšaukiamas');

-- Programa
select bandymas.draudziama($$select public.program_save('lt-emt', null, null, '{"title": "", "who": "all", "items": []}')$$, 'need_title', 'programai reikia pavadinimo');
select bandymas.draudziama($$select public.program_save('lt-emt', null, null, '{"title": "P", "who": "all", "items": ["nera"]}')$$, 'bad_request', 'nežinomo kurso neįdeda');
insert into bandymas.k select 'p', public.program_save('lt-emt', null, null, jsonb_build_object('title', 'Įvadinė', 'who', 'cand', 'must', true, 'due', bandymas.siandien() + 5, 'items', '[]'::jsonb));
select bandymas.draudziama($$select public.program_set_state(bandymas.g('p'), 1, 'open')$$, 'program_empty', 'tuščios programos paskelbti negalima');
insert into bandymas.k select 'juod', public.training_save('lt-emt', null, null, '{"title": "Juodraštis", "who": "all"}');
select public.program_save('lt-emt', bandymas.g('p'), 1, jsonb_build_object('title', 'Įvadinė', 'who', 'cand', 'must', true, 'due', bandymas.siandien() + 5, 'items', jsonb_build_array(bandymas.g('bsafe'), bandymas.g('juod'))));
select bandymas.draudziama($$select public.program_set_state(bandymas.g('p'), 2, 'open')$$, 'program_draft', 'su nepaskelbtu kursu programos paskelbti negalima');
select public.program_save('lt-emt', bandymas.g('p'), 2, jsonb_build_object('title', 'Įvadinė', 'who', 'cand', 'must', true, 'due', bandymas.siandien() + 5, 'items', jsonb_build_array(bandymas.g('prak'), bandymas.g('bsafe'))));
select bandymas.lygu(bandymas.programa(bandymas.g('p')) -> 'items', jsonb_build_array(bandymas.g('prak'), bandymas.g('bsafe')), 'kursų tvarka išsaugoma');
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_training(), '[]'::jsonb, 'kol programa neskelbiama, kandidatas narių kursų nemato');
select bandymas.kaip('b.instr');
select public.program_set_state(bandymas.g('p'), 3, 'open');
select bandymas.draudziama($$select public.program_set_state(bandymas.g('p'), 4, 'closed')$$, 'denied', 'nuo skelbimo nuima tik administruojantis');
select bandymas.kaip('b.kand');
select bandymas.lygu(jsonb_array_length(public.my_programs()), 1, 'kandidatas mato savo programą');
select bandymas.lygu(bandymas.mano(bandymas.g('bsafe')) -> 'must', 'true'::jsonb, 'privalomos programos kursas tampa privalomas');
select bandymas.lygu(bandymas.mano(bandymas.g('bsafe')) ->> 'due', (bandymas.siandien() + 5)::text, 'galioja programos terminas');
select bandymas.lygu(public.my_training_mark(bandymas.g('bs1')) -> 'done', 'true'::jsonb, 'kandidatas baigia programos kursą');
select bandymas.kaip('b.med');
select bandymas.lygu(public.my_programs(), '[]'::jsonb, 'narys kandidatų programos nemato');
select bandymas.lygu(bandymas.mano(bandymas.g('bsafe')) -> 'must', 'false'::jsonb, 'nariui tas pats kursas neprivalomas');
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.zm(bandymas.programa(bandymas.g('p')), 'B Kandidatas') -> 'n', '1'::jsonb, 'instruktorius mato programos eigą');
select bandymas.lygu(bandymas.zm(bandymas.kursas(bandymas.g('bsafe')), 'B Kandidatas') -> 'own', 'false'::jsonb, 'kursas skirtas per programą');

-- Kandidatas be paskyros baigia mokymus ir tampa nariu: įrašas pereina į nario kortelę
select public.training_record(bandymas.g('prak'), '{bk2}', bandymas.siandien());
reset role;
insert into public.crew (id, team_id, name, role) values ('b6', 'lt-emt', 'B Naujas narys', 'logistas');
update public.candidates set status = 'member', crew_id = 'b6' where id = 'bk2';
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_training('b6') #>> '{0,title}', 'Stovykla', 'tapus nariu mokymai matomi jo kortelėje');
-- Kandidatas su paskyra
reset role;
insert into public.crew (id, team_id, name, role, user_id) values ('b7', 'lt-emt', 'B Kandidatas', 'logistas', bandymas.id('b.kand'));
update public.candidates set status = 'member', crew_id = 'b7' where user_id = bandymas.id('b.kand');
delete from auth.users where id = bandymas.id('b.kand');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_training('b7') #>> '{0,title}', 'BSAFE', 'ištrynus paskyrą įrašas nario kortelėje lieka');

-- Šaltinio (mokymų grupės) įrašas: vienas, neatšaukiamas ranka, atšaukiamas šaltinio
reset role;
do $$ declare c public.trainings; begin
  select * into c from public.trainings where id = bandymas.g('prak');
  for i in 1..2 loop perform private.training_give(c, null, 'b2', now(), 'Grupė', 'group:1'); end loop;
end $$;
select bandymas.lygu((select count(*) from public.training_passes where crew_id = 'b2'), 1::bigint, 'pakartotas grupės rezultatas antro įrašo nekuria');
select bandymas.lygu((select user_id from public.training_passes where crew_id = 'b2'), bandymas.id('b.log'), 'įrašas susiejamas ir su paskyra');
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.zm(bandymas.kursas(bandymas.g('prak')), 'B Logistas') -> 'pass', 'null'::jsonb, 'grupės rezultato ranka atšaukti nesiūloma');
reset role;
select private.training_untake(bandymas.g('prak'), 'b2', 'group:1');
select bandymas.lygu((select count(*) from public.training_passes where crew_id = 'b2'), 0::bigint, 'pataisius grupės rezultatą įrašas dingsta');

-- Tęstinė programa: sutrumpina galiojimą tik savo žmonėms, taip pat seniau baigtiems kursams
select bandymas.kaip('b.instr');
insert into bandymas.k select 't', public.program_save('lt-emt', null, null, jsonb_build_object('title', 'Kasmetinė', 'who', 'medic', 'months', 12, 'items', jsonb_build_array(bandymas.g('bsafe'))));
select public.training_record(bandymas.g('bsafe'), '{b1,b2}', bandymas.siandien() - 400);
select bandymas.lygu(bandymas.zm(bandymas.kursas(bandymas.g('bsafe')), 'B Medikas') -> 'until', 'null'::jsonb, 'be programos galioja neribotai');
select public.program_set_state(bandymas.g('t'), 1, 'open');
select bandymas.lygu(bandymas.zm(bandymas.programa(bandymas.g('t')), 'B Medikas') -> 'n', '0'::jsonb, 'seniau nei prieš metus baigtas kursas nebegalioja');
select bandymas.lygu(bandymas.zm(bandymas.kursas(bandymas.g('bsafe')), 'B Logistas') -> 'until', 'null'::jsonb, 'kitiems galiojimas nesikeičia');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('bsafe')) -> 'open', 'true'::jsonb, 'kursą reikia baigti iš naujo');
select bandymas.lygu(public.my_training_mark(bandymas.g('bs1')) ->> 'until', (bandymas.siandien() + interval '12 months')::date::text, 'baigus galioja metus');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_programs('b1') #> '{list,0,n}', '1'::jsonb, 'nario kortelėje matoma programos eiga');
select bandymas.kaip('b.log');
select bandymas.draudziama($$select public.member_programs('b1')$$, 'denied', 'kito nario programų narys nemato');
select bandymas.draudziama($$select * from public.training_programs$$, 'permission denied', 'lentelių tiesiogiai neskaito');

-- Nuimta programa ir jungiklis
select bandymas.kaip('b.adm');
select public.program_set_state(bandymas.g('t'), 2, 'closed');
select bandymas.kaip('b.med');
select bandymas.lygu(public.my_programs(), '[]'::jsonb, 'nuimtos programos narys nemato');
select bandymas.kaip('b.sys');
select public.set_module('lt-emt', 'mok', false);
select bandymas.kaip('b.vad');
select bandymas.lygu(public.my_programs(), '[]'::jsonb, 'išjungus modulį programų nematyti');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.member_programs('b1'), null, 'išjungus modulį programų nėra ir nario kortelėje');
rollback;
