-- Bendrų dokumentų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/bendri.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
-- Pakaitalas tam, ką daro funkcija „saugykla“: tikras pavadinimas, tipas p, turinys nesvarbus
create function bandymas.pdf() returns text language sql as $$ select encode('\x4c585331'::bytea || '\x01020304'::bytea || 'p'::bytea || decode(repeat('ab', 40), 'hex'), 'base64') $$;
create function bandymas.docs(t text default 'd1') returns jsonb language sql as $$ select public.lib_state(t) -> 'docs' $$;
create function bandymas.d(pav text) returns jsonb language sql as $$ select x from jsonb_array_elements(bandymas.docs()) x where x ->> 'title' = pav $$;
create function bandymas.eil(dok text, vardas text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.lib_report(dok) -> 'rows') x where x ->> 'name' = vardas $$;
create table bandymas.v (k text primary key, v text);
grant all on bandymas.v to public;
create function bandymas.g(text) returns text language sql as $$ select v from bandymas.v where k = $1 $$;
create function bandymas.po(n integer) returns text language sql as $$ select (private.today() + n)::text $$;
alter function bandymas.po(integer) security definer;

insert into public.teams (id, name) values ('d1', 'Bandymų komanda'), ('d2', 'Kita komanda');
select bandymas.zmogus('d.admin', '{"bib":3,"kom":3}', false, 'd1'), bandymas.zmogus('d.kelia', '{"bib":2}', false, 'd1'), bandymas.zmogus('d.stebi', '{"mis":1}', false, 'd1'),
  bandymas.zmogus('d.narys', '{}', false, 'd1'), bandymas.zmogus('d.kandidatas', '{}', false, 'd1'), bandymas.zmogus('d.kitas', '{"bib":3}', false, 'd2'), bandymas.zmogus('d.sys', '{}', true, 'd1');
insert into public.crew (id, team_id, name, role, user_id) select 'dc1', 'd1', 'Narys Su Paskyra', (select id from public.crew_roles limit 1), bandymas.id('d.narys');
insert into public.crew (id, team_id, name, role) select 'dc2', 'd1', 'Narys Be Paskyros', (select id from public.crew_roles limit 1);
update public.team_people set created_at = now() - interval '100 days' where team_id in ('d1', 'd2');
-- Nario kortelė taip pat sena: žurnalo užraktas bandymui trumpam išjungiamas
alter table public.crew_log disable trigger user; update public.crew_log set at = now() - interval '100 days' where crew_id in ('dc1', 'dc2'); alter table public.crew_log enable trigger user;

-- 1. Kas skaito ir kas kelia
select bandymas.kaip('d.stebi'); select bandymas.lygu(bandymas.docs(), '[]'::jsonb, 'turintis kita teise mato bendrus dokumentus');
select bandymas.kaip('d.narys'); select bandymas.lygu(bandymas.docs(), '[]'::jsonb, 'narys be jokios teises mato bendrus dokumentus');
select bandymas.lygu(public.my_access() #>> '{teams,0,lib}', 'true', 'langas zino, kad rodyti nuoroda');
select bandymas.kaip('d.kandidatas'); select bandymas.draudziama($$select public.lib_state('d1')$$, 'denied', 'kandidatas nemato');
select bandymas.lygu(public.my_access() #>> '{teams,0,lib}', 'false', 'kandidatui nuorodos nera');
select bandymas.kaip('d.kitas'); select bandymas.draudziama($$select public.lib_state('d1')$$, 'denied', 'kita komanda nemato');
select bandymas.kaip('d.stebi'); select bandymas.draudziama($$select public.lib_add('d1', '{"title":"X","kind":"sop"}', 'a.pdf', bandymas.pdf())$$, 'denied', 'skaitantis nekelia');
select bandymas.kaip('d.admin', false); select bandymas.draudziama($$select public.lib_state('d1')$$, 'denied', 'administratoriui butinas kodas');

-- 2. Kėlimas su prašymu susipažinti
select bandymas.kaip('d.kelia');
select bandymas.draudziama($$select public.lib_add('d1', '{"title":" ","kind":"sop"}', 'a.pdf', bandymas.pdf())$$, 'need_title', 'butinas pavadinimas');
select bandymas.draudziama($$select public.lib_add('d1', '{"title":"X","kind":"sop"}', 'a.pdf', 'YWJj')$$, 'bad_file', 'nesifruotas failas nepriimamas');
select bandymas.draudziama($$select public.lib_add('d1', '{"title":"X","kind":"sop","ask":true}', 'a.pdf', bandymas.pdf())$$, 'lib_due', 'prasant butinas terminas');
select bandymas.draudziama(format($$select public.lib_add('d1', '{"title":"X","kind":"sop","ask":true,"due":"%s"}', 'a.pdf', bandymas.pdf())$$, bandymas.po(-1)), 'lib_due', 'terminas negali buti praejes');
insert into bandymas.v select 'sop', public.lib_add('d1', jsonb_build_object('title', 'SOP', 'kind', 'sop', 'label', 'V2', 'ask', true, 'due', bandymas.po(30)), 'sop.pdf', bandymas.pdf());
insert into bandymas.v select 'forma', public.lib_add('d1', '{"title":"Forma","kind":"forma"}', 'forma.pdf', bandymas.pdf());
select bandymas.lygu(public.lib_state('d1') - 'docs' - 'today', '{"level": 2, "people": 5, "no_account": 1}'::jsonb, 'suskaiciuoti skaitantys, kandidatas neskaiciuojamas');
select bandymas.draudziama(format('select public.lib_report(%L)', bandymas.g('sop')), 'denied', 'keliantis vardu nemato');

-- 3. Susipažinimas
select bandymas.kaip('d.narys');
select bandymas.lygu(public.my_work('d1') #>> '{reads,0,title}', 'SOP', 'laukia „Mano darbuose“');
select bandymas.lygu(jsonb_array_length(public.my_work('d1') -> 'reads'), 1, 'neprasomas dokumentas nelaukia');
select bandymas.lygu(bandymas.d('SOP') -> 'read', 'null'::jsonb, 'narys komandos skaiciu nemato');
select bandymas.draudziama(format('select public.lib_read(%L, 1)', bandymas.g('sop')), 'lib_open_first', 'neatidarius susipazinti negalima');
select bandymas.lygu(public.lib_file(bandymas.g('sop'), 1) ->> 'type', 'application/pdf', 'narys atidaro');
select bandymas.lygu(bandymas.d('SOP') ->> 'opened', 'true', 'pazymeta, kad atidare');
select public.lib_read(bandymas.g('sop'), 1), public.lib_read(bandymas.g('sop'), 1);
select bandymas.lygu(public.my_work('d1') -> 'reads', null::jsonb, 'susipazinus nebelaukia');
select bandymas.draudziama(format('select public.lib_read(%L, 1)', bandymas.g('forma')), 'conflict', 'kur neprasoma, zymeti nereikia');
select bandymas.kaip('d.kitas'); select bandymas.draudziama(format('select public.lib_file(%L, 1)', bandymas.g('sop')), 'denied', 'kita komanda neatidaro');
select bandymas.kaip('d.kandidatas'); select bandymas.draudziama(format('select public.lib_file(%L, 1)', bandymas.g('sop')), 'denied', 'kandidatas neatidaro');

-- 4. Ataskaita
select bandymas.kaip('d.admin');
select bandymas.lygu(bandymas.d('SOP') ->> 'read', '1', 'suskaiciuota, kiek susipazino');
select bandymas.lygu(jsonb_array_length(public.lib_report(bandymas.g('sop')) -> 'rows'), 6, 'ataskaitoje visi, ir be paskyros');
select bandymas.lygu(bandymas.eil(bandymas.g('sop'), 'Narys Su Paskyra') ->> 'at' is not null, true, 'matyti, kada susipazino');
select bandymas.lygu(bandymas.eil(bandymas.g('sop'), 'd.stebi') ->> 'at', null, 'kitas nesusipazino');
select bandymas.lygu(bandymas.eil(bandymas.g('sop'), 'Narys Be Paskyros') ->> 'account', 'false', 'narys be paskyros atskirtas');
select public.lib_remind(bandymas.g('sop'), 4);
select bandymas.lygu(public.lib_report(bandymas.g('sop')) #>> '{reminded,n}', '4', 'irasyta, keliems priminta');
select bandymas.kaip('d.kelia'); select bandymas.draudziama(format('select public.lib_remind(%L, 1)', bandymas.g('sop')), 'denied', 'primena tik administratorius');

-- 5. Naujos versijos
select public.lib_new_version(bandymas.g('sop'), 1, '{"label":"V2.1","changes":"Rašybos klaidos"}', 'sop.pdf', bandymas.pdf());
select bandymas.kaip('d.narys'); select bandymas.lygu(public.my_work('d1') -> 'reads', null::jsonb, 'del smulkaus pataisymo is naujo neprasoma');
select bandymas.kaip('d.stebi'); select public.lib_file(bandymas.g('sop'), 1);
select bandymas.draudziama(format('select public.lib_read(%L, 1)', bandymas.g('sop')), 'conflict', 'su pasenusia versija susipazinti nebegalima');
select bandymas.draudziama(format('select public.lib_read(%L, 2)', bandymas.g('sop')), 'lib_open_first', 'reikia atidaryti naujausia');
select bandymas.kaip('d.kelia');
select bandymas.draudziama(format($$select public.lib_new_version(%L, 1, '{}', 'sop.pdf', bandymas.pdf())$$, bandymas.g('sop')), 'conflict', 'kito pakeitimas neperrasomas');
select public.lib_new_version(bandymas.g('sop'), 2, jsonb_build_object('label', 'V3', 'ask', true, 'due', bandymas.po(60)), 'sop3.pdf', bandymas.pdf());
select bandymas.kaip('d.narys'); select bandymas.lygu(public.my_work('d1') #>> '{reads,0,due}', bandymas.po(60), 'nauja versija praso is naujo iki naujo termino');
select bandymas.lygu(jsonb_array_length(bandymas.d('SOP') -> 'files'), 3, 'ankstesnes versijos lieka');
reset role; select bandymas.lygu((select count(*)::int from public.lib_reads where no = 1 and read_at is not null and doc_id = bandymas.g('sop')), 1, 'ankstesnis susipazinimas issaugotas');

-- 6. Terminai: vėlavimas ir naujokas
update public.lib_docs set due = private.today() - 1, asked_at = now() - interval '40 days' where id = bandymas.g('sop');
update public.team_people set created_at = now() - interval '2 days' where user_id = bandymas.id('d.stebi');
select bandymas.kaip('d.narys'); select bandymas.lygu(public.my_work('d1') #>> '{reads,0,late}', 'true', 'terminas praejo');
select bandymas.kaip('d.stebi'); select bandymas.lygu(public.my_work('d1') #>> '{reads,0,due}', bandymas.po(12), 'naujokas turi 14 dienu nuo atsiradimo');
select bandymas.kaip('d.admin'); select bandymas.lygu(bandymas.d('SOP') ->> 'late', '4', 'suskaiciuoti veluojantys be naujoko');
select bandymas.lygu(bandymas.eil(bandymas.g('sop'), 'd.stebi') ->> 'late', 'false', 'naujokas ataskaitoje neveluoja');
-- senas terminas keičiant kitką lieka
select public.lib_save(bandymas.g('sop'), 3, jsonb_build_object('title', 'SOP', 'kind', 'sop', 'note', 'Pastaba', 'ask', true, 'due', bandymas.po(-1)));
select bandymas.draudziama(format($$select public.lib_save(%L, 4, '{"title":"SOP","kind":"sop","ask":true,"due":"%s"}')$$, bandymas.g('sop'), bandymas.po(-3)), 'lib_due', 'i praejusia diena nekeiciama');
select public.lib_save(bandymas.g('forma'), 1, jsonb_build_object('title', 'Forma', 'kind', 'forma', 'ask', true, 'due', bandymas.po(5)));
select bandymas.kaip('d.narys'); select bandymas.lygu(jsonb_array_length(public.my_work('d1') -> 'reads'), 2, 'prasyti galima ir veliau');

-- 7. Išėmimas, modulio jungiklis, užraktai
select bandymas.kaip('d.kelia'); select public.lib_active(bandymas.g('forma'), 2, false);
select bandymas.kaip('d.narys'); select bandymas.lygu(jsonb_array_length(bandymas.docs()), 1, 'isimto narys nemato');
select bandymas.lygu(jsonb_array_length(public.my_work('d1') -> 'reads'), 1, 'isimtas nebelaukia');
select bandymas.draudziama(format('select public.lib_file(%L, 1)', bandymas.g('forma')), 'denied', 'isimto neatidaro');
select bandymas.kaip('d.kelia'); select public.lib_active(bandymas.g('forma'), 3, true);
select bandymas.draudziama('select count(*) from public.lib_reads', 'permission denied', 'lenteles tiesiogiai neskaitomos');
select bandymas.kaip('d.sys'); select public.set_module('d1', 'bib', false);
select bandymas.lygu(jsonb_array_length(public.audit_list('d1', 'bib', null, null, null, null) -> 'rows') > 8, true, 'veiksmai matomi bendrame zurnale');
select bandymas.kaip('d.narys'); select bandymas.draudziama($$select public.lib_state('d1')$$, 'denied', 'isjungus modulio nemato niekas');
select bandymas.lygu(public.my_work('d1') -> 'reads', null::jsonb, 'isjungus nebelaukia');
reset role;
select bandymas.draudziama(format($$insert into public.rights values ('d1', %L, 'bib', 1)$$, bandymas.id('d.narys')), 'bib_ne_mato', 'teises „mato“ siam moduliui nera');
rollback;
