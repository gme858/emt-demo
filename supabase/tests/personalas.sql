-- Personalo (nario kortelės) bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/personalas.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
-- pries: prieš kiek minučių įvestas kodas iš telefono
create function bandymas.kaip(vardas text, kodas boolean default true, pries integer default 0) returns void language plpgsql as $$
begin
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end,
    'amr', case when kodas then jsonb_build_array(jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint - pries * 60)) end)::text, true);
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
select bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.mato', '{"kom":1}'), bandymas.zmogus('b.mis', '{"mis":3}'), bandymas.zmogus('b.kitas', '{"kom":3}', false, 'kita');
create function bandymas.kortele(pareigos text, daugiau jsonb default '{}', kortele jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('name', 'B Narys', 'role', pareigos, 'also', '[]'::jsonb, 'active', true, 'card', kortele) || daugiau $$;
create function bandymas.dok(rusis text) returns text language sql as $$
  select d ->> 'state' from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c, jsonb_array_elements(c -> 'docs') d where c ->> 'id' = bandymas.g('n') and d ->> 'kind' = rusis $$;
create function bandymas.gali() returns text language sql as $$ select c ->> 'ok' from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c where c ->> 'id' = bandymas.g('n') $$;

-- 1. Kas ką mato ir keičia
select bandymas.kaip('b.kom');
insert into bandymas.k select 'n', public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{"also": ["med_vadovas", "gydytojas"]}', '{"phone": " +370 600 00001 ", "email": "", "kin1_name": "Slaptas Artimasis"}'));
insert into bandymas.k select 'data', public.crew_card(bandymas.g('n')) ->> 'data';
select bandymas.lygu(bandymas.g('data')::jsonb -> 'card', '{"phone": "+370 600 00001", "kin1_name": "Slaptas Artimasis"}'::jsonb, 'tarpai nuimami, tusti laukai nesaugomi');
select bandymas.lygu(bandymas.g('data')::jsonb -> 'also', '["med_vadovas"]'::jsonb, 'pagrindines pareigos tarp papildomu nekartojamos');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(public.crew_list('lt-emt')::text like '%B Narys%', true, 'matantis mato sarasa');
select bandymas.lygu(public.crew_list('lt-emt')::text ~ 'Slaptas|600 00001', false, 'matantis kontaktu negauna');
select bandymas.draudziama($$select public.crew_card(bandymas.g('n'))$$, 'denied', 'matantis korteles neatidaro');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('logistas'))$$, 'denied', 'matantis nario neprideda');
select bandymas.kaip('b.mis', false);
select bandymas.draudziama($$select public.crew_list('lt-emt')$$, 'denied', 'be Personalo teises saraso nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.crew_card(bandymas.g('n'))$$, 'denied', 'kita komanda korteles neatidaro');
select bandymas.draudziama($$select public.save_crew('kita', bandymas.g('n'), bandymas.g('data')::jsonb, bandymas.kortele('logistas'))$$, 'member_not_found', 'kita komanda nario nepasiima');
select bandymas.draudziama('select * from public.crew_cards', 'permission denied', 'korteliu lentele neskaitoma');
select bandymas.draudziama('select * from public.crew_log', 'permission denied', 'zurnalo lentele neskaitoma');

-- 2. Keitimas
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.save_crew('lt-emt', bandymas.g('n'), bandymas.kortele('gydytojas'), bandymas.kortele('logistas'))$$, 'conflict', 'pasenusi kortele neperrasoma');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{"name": " "}'))$$, 'bad_name', 'be vardo negalima');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('karalius'))$$, 'bad_request', 'nezinomos pareigos');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{"also": ["karalius"]}'))$$, 'bad_request', 'nezinomos papildomos pareigos');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{}', '{"asmens_kodas": "1"}'))$$, 'bad_request', 'nenumatytas laukas nesaugomas');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{}', '{"phone": "abc"}'))$$, 'bad_phone', 'telefonas');
select bandymas.draudziama($$select public.save_crew('lt-emt', null, null, bandymas.kortele('gydytojas', '{}', '{"email": "abc"}'))$$, 'bad_email', 'pastas');
select public.save_crew('lt-emt', bandymas.g('n'), bandymas.g('data')::jsonb, bandymas.kortele('slaugytojas', '{}', '{"phone": "+370 600 00002", "kin1_name": "Slaptas Artimasis"}'));
select bandymas.lygu(public.crew_card(bandymas.g('n')) #> '{log,0,detail}', '{"card": ["phone"]}'::jsonb, 'zurnale tik pakeistas laukas, be reiksmes');
select bandymas.lygu(public.crew_card(bandymas.g('n')) #> '{log,1,detail,role}', '{"from": "gydytojas", "to": "slaugytojas"}'::jsonb, 'zurnale pareigu pakeitimas');
select bandymas.lygu((public.crew_card(bandymas.g('n')) -> 'log')::text ~ 'Slaptas|600 0', false, 'asmens duomenu zurnale nera');
insert into bandymas.k select 'kiek', jsonb_array_length(public.crew_card(bandymas.g('n')) -> 'log')::text;
select public.save_crew('lt-emt', bandymas.g('n'), public.crew_card(bandymas.g('n')) -> 'data', public.crew_card(bandymas.g('n')) -> 'data');
select bandymas.lygu(jsonb_array_length(public.crew_card(bandymas.g('n')) -> 'log')::text, bandymas.g('kiek'), 'nieko nepakeitus zurnalas nepildomas');

-- Nuotrauka
create function bandymas.jpg(n integer default 200) returns text language sql as $$ select encode('\xffd8ff'::bytea || decode(repeat('ab', n), 'hex'), 'base64') $$;
select bandymas.lygu(public.crew_photo(bandymas.g('n'), 0), '{"version": 0, "has": false, "data": null}'::jsonb, 'nuotraukos dar nera');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 0, encode('<svg onload=x>'::bytea || decode(repeat('ab', 200), 'hex'), 'base64'))$$, 'bad_photo', 'ne JPG nepriimamas');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 0, '***')$$, 'bad_photo', 'sugadintas tekstas nepriimamas');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 0, bandymas.jpg(1048576))$$, 'big_photo', 'per didele nuotrauka');
select public.save_crew_photo(bandymas.g('n'), 0, bandymas.jpg());
select bandymas.lygu(public.crew_photo(bandymas.g('n'), 0) ->> 'data', translate(bandymas.jpg(), E'\n', ''), 'nuotrauka grazinama tokia pati');
select bandymas.lygu(public.crew_photo(bandymas.g('n'), 1), '{"version": 1, "has": true, "data": null}'::jsonb, 'turima nuotrauka is naujo nesiunciama');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 0, bandymas.jpg())$$, 'conflict', 'pasenes langas nuotraukos neperraso');
select bandymas.lygu(public.crew_card(bandymas.g('n')) #> '{log,0,detail}', '{"photo": true}'::jsonb, 'zurnale tik faktas');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(public.crew_photo(bandymas.g('n'), 0) ->> 'has', 'true', 'matantis nuotrauka mato');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 1, null)$$, 'denied', 'matantis nuotraukos nesalina');
select bandymas.draudziama('select * from public.crew_photos', 'permission denied', 'nuotrauku lentele neskaitoma');
select bandymas.kaip('b.mis', false);
select bandymas.draudziama($$select public.crew_photo(bandymas.g('n'), 0)$$, 'denied', 'be Personalo teises nuotraukos nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.crew_photo(bandymas.g('n'), 0)$$, 'denied', 'kita komanda nuotraukos nemato');
select bandymas.draudziama($$select public.save_crew_photo(bandymas.g('n'), 1, bandymas.jpg())$$, 'denied', 'kita komanda nuotraukos nekeicia');
select bandymas.kaip('b.kom');
select public.save_crew_photo(bandymas.g('n'), 1, null);
select bandymas.lygu(public.crew_photo(bandymas.g('n'), 1), '{"version": 2, "has": false, "data": null}'::jsonb, 'pasalinta');
select bandymas.lygu(public.crew_card(bandymas.g('n')) #> '{log,0,detail}', '{"photo": false}'::jsonb, 'pasalinimas zurnale');

-- Dokumentų kopijos
-- Vietoj funkcijos „saugykla“: tokia pati įrašo pradžia, tik turinys neužšifruotas (raktas bandymams neduodamas)
create function bandymas.uz(rusis text, turinys text) returns bytea language sql as $$ select convert_to('LXS1rakt' || rusis || repeat('0', 28) || turinys, 'UTF8') $$;
create function bandymas.at(b64 text) returns text language sql as $$ select convert_from(substring(decode(b64, 'base64') from 38), 'UTF8') $$;
create function bandymas.pdf(kas text default '') returns text language sql as $$ select encode(bandymas.uz('p', '%PDF-1.4 ' || kas), 'base64') $$;
select bandymas.kaip('b.kom', false);
select bandymas.draudziama($$select public.crew_file_list(bandymas.g('n'))$$, 'denied', 'keiciantis Personala be kodo is telefono nieko nemato');
select bandymas.kaip('b.kom');
insert into bandymas.k select 'pasas', public.add_crew_file(bandymas.g('n'), 'pasas', 'x', 'Slaptas pasas.pdf', bandymas.pdf('paso'))::text;
insert into bandymas.k select 'skiepai', public.add_crew_file(bandymas.g('n'), 'skiepai', '', 's.pdf', bandymas.pdf('skiepu'))::text;
insert into bandymas.k select 'kitas', public.add_crew_file(bandymas.g('n'), null, ' BSAFE ', 'b.pdf', bandymas.pdf('bsafe'))::text;
select bandymas.draudziama($$select public.add_crew_file(bandymas.g('n'), null, ' ', 'b.pdf', bandymas.pdf())$$, 'need_title', 'kitam dokumentui reikia pavadinimo');
select bandymas.draudziama($$select public.add_crew_file(bandymas.g('n'), 'kontaktai', '', 'b.pdf', bandymas.pdf())$$, 'bad_request', 'artimuju kontaktai kopijos neturi');
select bandymas.draudziama($$select public.add_crew_file(bandymas.g('n'), 'cv', '', 'cv.pdf', encode('%PDF-1.4 neuzsifruotas pakankamai ilgas failas', 'base64'))$$, 'bad_file', 'nesifruotas failas nepriimamas');
select bandymas.draudziama($$select public.add_crew_file(bandymas.g('n'), 'cv', '', 'cv.pdf', '')$$, 'need_file', 'tuscias failas');
select bandymas.lygu(bandymas.at(public.crew_file(bandymas.g('pasas')::uuid) ->> 'data'), '%PDF-1.4 paso', 'keiciantis atidaro pasa');
select bandymas.lygu(public.crew_card(bandymas.g('n')) #> '{log,0}' ->> 'action', 'file_open', 'atidarymas zurnale');
select bandymas.lygu((public.crew_card(bandymas.g('n')) -> 'log')::text ~ 'Slaptas pasas', false, 'failo pavadinimo zurnale nera');
select bandymas.lygu((select string_agg(coalesce(f ->> 'kind', f ->> 'title') || ' ' || (f ->> 'open'), ', ' order by f ->> 'kind') from jsonb_array_elements(public.crew_file_list(bandymas.g('n')) -> 'files') f), 'pasas true, skiepai false, BSAFE true', 'keiciantis zino, kad sveikatos kopija yra, bet jos neatidaro');
select bandymas.draudziama($$select public.crew_file(bandymas.g('skiepai')::uuid)$$, 'denied', 'sveikatos dokumento be teises neatidaro');
select bandymas.kaip('b.mato');
select bandymas.lygu(public.crew_file_list(bandymas.g('n')) -> 'files', '[]'::jsonb, 'matantis kopiju nemato');
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'denied', 'matantis paso neatidaro');
select bandymas.draudziama($$select public.add_crew_file(bandymas.g('n'), 'cv', '', 'cv.pdf', bandymas.pdf())$$, 'denied', 'matantis neprideda');
select bandymas.draudziama($$select public.drop_crew_file(bandymas.g('pasas')::uuid)$$, 'denied', 'matantis nesalina');
select bandymas.draudziama('select * from public.crew_files', 'permission denied', 'kopiju lentele neskaitoma');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.crew_file_list(bandymas.g('n'))$$, 'denied', 'kita komanda saraso nemato');
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'denied', 'kita komanda neatidaro');
select bandymas.draudziama($$select public.drop_crew_file(bandymas.g('pasas')::uuid)$$, 'denied', 'kita komanda nesalina');
select bandymas.draudziama($$select public.crew_file(gen_random_uuid())$$, 'denied', 'nesamas failas atsako taip pat');
reset role;
insert into public.rights select 'lt-emt', bandymas.zmogus('b.svk', '{"kom":1}'), 'svk', 1;
select bandymas.kaip('b.svk');
select bandymas.lygu(jsonb_array_length(public.crew_file_list(bandymas.g('n')) -> 'files'), 1, 'sveikatos teise rodo tik sveikatos kopijas');
select bandymas.lygu(public.crew_file(bandymas.g('skiepai')::uuid) ->> 'name', 's.pdf', 'sveikatos teise atidaro sveikatos dokumenta');
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'denied', 'sveikatos teise paso neatidaro');
select bandymas.kaip('b.kom');
select public.drop_crew_file(bandymas.g('skiepai')::uuid);
select bandymas.lygu(jsonb_array_length(public.crew_file_list(bandymas.g('n')) -> 'files') || ' ' || (public.crew_card(bandymas.g('n')) #>> '{log,0,action}'), '2 file_gone', 'pasalinta ir irasyta');

-- Nario pažymėjimas
select bandymas.kaip('b.kom');
select bandymas.lygu(public.crew_badge(bandymas.g('n')) ->> 'code', null, 'pazymejimas dar neisduotas');
select public.save_crew_photo(bandymas.g('n'), v, null) from (select (public.crew_photo(bandymas.g('n'), 0) ->> 'version')::int v) x where v > 0;
select bandymas.draudziama($$select public.issue_badge(bandymas.g('n'), 0, current_date + 700)$$, 'badge_photo', 'be nuotraukos neisduodamas');
select public.save_crew_photo(bandymas.g('n'), (public.crew_photo(bandymas.g('n'), 0) ->> 'version')::int, encode('\xffd8ff'::bytea || convert_to(repeat('x', 200), 'UTF8'), 'base64'));
select bandymas.draudziama($$select public.issue_badge(bandymas.g('n'), 0, current_date - 1)$$, 'badge_date', 'praeities data netinka');
select public.issue_badge(bandymas.g('n'), 0, current_date + 700);
select bandymas.lygu((public.crew_badge(bandymas.g('n')) ->> 'code') ~ '^LEMT-[0-9]{3}$' and (public.crew_badge(bandymas.g('n')) ->> 'valid')::boolean, true, 'isduotas, numeris suteiktas');
insert into bandymas.k select 'nr', public.crew_badge(bandymas.g('n')) ->> 'code';
select bandymas.draudziama($$select public.issue_badge(bandymas.g('n'), 0, current_date + 800)$$, 'conflict', 'pasenes langas neisduoda');
select public.issue_badge(bandymas.g('n'), 1, current_date + 800);
select bandymas.lygu(public.crew_badge(bandymas.g('n')) ->> 'code', bandymas.g('nr'), 'isdavus is naujo numeris tas pats');
select bandymas.draudziama($$select public.save_badge_contact('lt-emt', 1, 'x', 'y')$$, 'denied', 'grazinimo adresa keicia tik administratorius');
select bandymas.lygu(public.my_badge(true), null, 'nesusietas zmogus pazymejimo neturi');
reset role;
select bandymas.zmogus('b.narys'), bandymas.zmogus('b.kandidatas'), bandymas.zmogus('b.padmin', '{"kom":3}');
insert into public.candidates (team_id, name, role, stage, user_id) values ('lt-emt', 'Kandidatas', 'logistas', 'x', bandymas.id('b.kandidatas'));
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.link_crew_account(bandymas.g('n'), null, bandymas.id('b.narys'))$$, 'denied', 'keiciantis Personala paskyros nesusieja');
select bandymas.kaip('b.padmin');
select bandymas.draudziama($$select public.save_badge_contact('lt-emt', 9, 'x', 'y')$$, 'conflict', 'pasenes langas nustatymu nekeicia');
select bandymas.draudziama($$select public.save_badge_contact('lt-emt', 1, 'x', E'1\n2\n3')$$, 'badge_contact', 'per daug eiluciu');
select public.save_badge_contact('lt-emt', (public.badge_cards('lt-emt') ->> 'version')::int, E'a\nb\nc', ' +370 ');
select bandymas.lygu(public.badge_cards('lt-emt') ->> 'emergency', '+370', 'nelaimes telefonas isaugotas');
select bandymas.lygu((select string_agg(a ->> 'username', ',') from jsonb_array_elements(public.crew_badge(bandymas.g('n')) -> 'accounts') a where a ->> 'username' in ('b.narys', 'b.kandidatas')), 'b.narys', 'kandidato paskyros sarase nera');
select bandymas.draudziama($$select public.link_crew_account(bandymas.g('n'), null, bandymas.id('b.kandidatas'))$$, 'account_taken', 'kandidato susieti negalima');
select bandymas.draudziama($$select public.link_crew_account(bandymas.g('n'), null, bandymas.id('b.kitas'))$$, 'bad_request', 'kitos komandos paskyros susieti negalima');
select bandymas.lygu((select (b ->> 'has_photo') || ' ' || (b ->> 'valid') || ' ' || (b ->> 'emergency') from jsonb_array_elements(public.team_badges('lt-emt')) b where b ->> 'id' = bandymas.g('n')), 'true true +370', 'spausdinimo sarasas');
select public.link_crew_account(bandymas.g('n'), null, bandymas.id('b.narys'));
select bandymas.draudziama($$select public.link_crew_account(bandymas.g('n'), null, null)$$, 'conflict', 'pasenes langas neatsieja');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_badge(true) ->> 'code' || ' ' || (length(public.my_badge(true) ->> 'photo') > 100) || ' ' || (public.my_badge(false) ? 'photo'), bandymas.g('nr') || ' true false', 'narys mato savo pazymejima');
select bandymas.draudziama($$select public.crew_badge(bandymas.g('n'))$$, 'denied', 'narys be teises korteles neatidaro');
select bandymas.draudziama('select * from public.crew_badges', 'permission denied', 'pazymejimu lentele neskaitoma');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_badge(true), null, 'kandidatas pazymejimo neturi');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.team_badges('lt-emt')$$, 'denied', 'matantis visu pazymejimu nespausdina');
select bandymas.lygu(public.badge_cards('lt-emt') ->> 'contact', E'a\nb\nc', 'matantis mato korteliu nustatymus');
select bandymas.lygu(public.crew_badge(bandymas.g('n')) ? 'accounts', false, 'matantis paskyru nemato');
select bandymas.draudziama($$select public.issue_badge(bandymas.g('n'), 2, current_date + 700)$$, 'denied', 'matantis neisduoda');
select bandymas.draudziama($$select public.link_crew_account(bandymas.g('n'), null, null)$$, 'denied', 'matantis nesusieja');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.crew_badge(bandymas.g('n'))$$, 'denied', 'kita komanda pazymejimo nemato');
select bandymas.draudziama($$select public.team_badges('lt-emt')$$, 'denied', 'kita komanda pazymejimu nespausdina');
select bandymas.draudziama($$select public.badge_cards('lt-emt')$$, 'denied', 'kita komanda korteliu nemato');
reset role;
update public.crew set active = false where id = (select v from bandymas.k where k = 'n');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_badge(true), null, 'isejes is komandos pazymejimo nebemato');
reset role;
update public.crew set active = true where id = (select v from bandymas.k where k = 'n');
select bandymas.kaip('b.kom');

-- 3. Dokumentai: vykti trukdo tik būtini
select bandymas.lygu(bandymas.gali(), 'false', 'be dokumentu vykti negali');
select public.check_doc(bandymas.g('n'), x, '2099-01-01') from unnest(array['pasas', 'skiepai', 'licencija']) x;
select bandymas.lygu(bandymas.gali(), 'false', 'be sveikatos pazymos vykti negali');
select public.check_doc(bandymas.g('n'), 'sveikata', '2099-01-01');
select bandymas.lygu(bandymas.gali(), 'true', 'pakanka butinu dokumentu');
select bandymas.lygu(bandymas.dok('vaikai') || ',' || bandymas.dok('vairuotojo'), 'nera,neturi', 'vairuotojo pazymejimas nebutinas');
select public.check_doc(bandymas.g('n'), 'vaikai', null), public.check_doc(bandymas.g('n'), 'cv', null);
select bandymas.lygu(bandymas.dok('vaikai') || ',' || bandymas.dok('cv'), 'be_datos,gerai', 'QR kodui reikia datos, CV ne');
select bandymas.lygu(bandymas.gali(), 'true', 'kiti dokumentai vykti netrukdo');
select public.check_doc(bandymas.g('n'), 'sveikata', '2020-01-01');
select bandymas.lygu(bandymas.gali() || ',' || bandymas.dok('sveikata'), 'false,pasibaiges', 'pasibaigusi sveikatos pazyma vykti trukdo');
select public.check_doc(bandymas.g('n'), 'sveikata', '2099-01-01');
select public.check_doc(bandymas.g('n'), 'pasas', (now() + interval '3 months')::date);
select bandymas.lygu(bandymas.gali() || ',' || bandymas.dok('pasas'), 'false,trumpas', 'paso 6 men. taisykle lieka');
reset role;
update public.crew_docs set checked_on = '2020-05-01' where kind = 'cv' and crew_id = (select v from bandymas.k where k = 'n');
select bandymas.draudziama($$update public.crew_log set by_name = 'x'$$, 'log_locked', 'zurnalo pakeisti negalima');
select bandymas.kaip('b.kom');
select bandymas.lygu(bandymas.dok('cv'), 'atnaujinti', 'CV atnaujinamas kasmet');

-- Kodas prieš peržiūrą, atidarymų riba ir pranešimas
select bandymas.kaip('b.kom', true, 11);
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'fresh_code', 'po 10 min. kodo prasoma is naujo');
select bandymas.lygu(jsonb_array_length(public.crew_file_list(bandymas.g('n')) -> 'files') > 0, true, 'sarasui naujo kodo nereikia');
reset role;
select set_config('request.jwt.claims', jsonb_set(current_setting('request.jwt.claims')::jsonb, '{amr}', '[{"method": "password", "timestamp": 99999999999}]')::text, true);
set local role authenticated;
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'fresh_code', 'slaptazodis kodo neatstoja');
select bandymas.draudziama('select * from private.views', 'permission denied', 'atidarymu skaiciaus lentele neskaitoma');
select bandymas.draudziama($$select private.open_gate('lt-emt')$$, 'permission denied', 'vartu tiesiogiai nekviecia');
reset role;
select bandymas.zmogus('b.sys', '{}', true);
delete from private.views;
insert into private.views (team_id, user_id, at) select 'lt-emt', bandymas.id('b.kom'), now() - interval '5 minutes' from generate_series(1, 28);
select bandymas.kaip('b.kom');
select public.crew_file(bandymas.g('pasas')::uuid);
reset role;
select bandymas.lygu((select count(*)::int from public.audit_log where action = 'view_limit'), 0, 'iki ribos nepranesama');
select bandymas.kaip('b.kom');
select public.crew_file(bandymas.g('pasas')::uuid);
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'view_limit', 'virs 30 per valanda sustabdoma');
select bandymas.kaip('b.sys');
select bandymas.lygu((select string_agg(a.action || ' ' || a.target_name, ', ') from public.notices n join public.audit_log a on a.id = n.log_id where n.read_at is null), 'view_limit b.kom', 'sistemos administratoriui pranesta viena karta');
reset role;
delete from private.views;
insert into private.views (team_id, user_id, at) select 'lt-emt', bandymas.id('b.kom'), now() - interval '5 hours' from generate_series(1, 100);
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.crew_file(bandymas.g('pasas')::uuid)$$, 'view_limit', 'virs 100 per para sustabdoma');
reset role;
update private.views set at = now() - interval '25 hours';
select bandymas.kaip('b.kom');
select bandymas.lygu(public.crew_file(bandymas.g('pasas')::uuid) ->> 'name', 'Slaptas pasas.pdf', 'po paros vel leidziama');
reset role;
select bandymas.draudziama($$update public.crew_files set data = '%PDF-1.4 neuzsifruotas pakankamai ilgas failas'$$, 'crew_files_sealed', 'nesifruoto failo i lentele neiraso niekas');

-- Personalo administravimas: visiems bendros dokumentų taisyklės
create function bandymas.dokas(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c, jsonb_array_elements(c -> 'docs') d where c ->> 'id' = bandymas.g('a') and d ->> 'kind' = rusis $$;
create function bandymas.vyksta() returns boolean language sql as $$ select (c ->> 'ok')::boolean from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c where c ->> 'id' = bandymas.g('a') $$;
create function bandymas.taisykle(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.crew_setup('lt-emt') -> 'docs') d where d ->> 'id' = rusis $$;
create function bandymas.tais(more jsonb default '{}') returns jsonb language sql as $$ select '{"name":"Naujas X","need":"travel","valid":"date","medic":false,"warn":3,"active":true}'::jsonb || more $$;
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.crew_setup('lt-emt')$$, 'denied', 'keiciantis narius nustatymu nemato');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais())$$, 'denied', 'keiciantis narius taisykliu nekeicia');
insert into bandymas.k select 'a', public.save_crew('lt-emt', null, null, '{"name":"Taisykliu Narys","role":"logistas","also":[],"active":true,"card":{}}');
select public.check_doc(bandymas.g('a'), k, current_date + 900) from unnest(array['pasas', 'skiepai', 'sveikata']) k;
select bandymas.lygu(bandymas.vyksta(), true, 'gali vykti pries nauja dokumenta');
select bandymas.kaip('b.padmin', false);
select bandymas.draudziama($$select public.crew_setup('lt-emt')$$, 'denied', 'administratorius be telefono kodo nustatymu nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', 'pasas', 0, bandymas.tais())$$, 'denied', 'kita komanda taisykliu nekeicia');
select bandymas.kaip('b.padmin');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais('{"name":" "}'))$$, 'need_title', 'be pavadinimo netinka');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais('{"from":"rytoj"}'))$$, 'bad_from', 'bloga data netinka');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais('{"need":"x"}'))$$, 'bad_request', 'nezinoma taisykle netinka');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais('{"stage":"dokumentai"}'))$$, 'denied', 'be Atrankos teises kandidatams neprideda');
insert into bandymas.k select 'x', public.save_doc_rule('lt-emt', null, 0, bandymas.tais(jsonb_build_object('from', current_date + 30)));
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', null, 0, bandymas.tais('{"name":"naujas x"}'))$$, 'same_doc', 'tas pats pavadinimas nesikartoja');
select bandymas.lygu((bandymas.dokas(bandymas.g('x')) ->> 'state') || ' ' || (bandymas.dokas(bandymas.g('x')) ->> 'name') || ' ' || bandymas.vyksta(), 'laukiama Naujas X true', 'iki datos tik primenama');
select bandymas.draudziama($$select public.save_doc_rule('lt-emt', bandymas.g('x'), 0, bandymas.tais())$$, 'conflict', 'pasenes langas taisykles nekeicia');
select public.save_doc_rule('lt-emt', bandymas.g('x'), 1, bandymas.tais(jsonb_build_object('from', current_date)));
select bandymas.lygu((bandymas.dokas(bandymas.g('x')) ->> 'state') || ' ' || bandymas.vyksta(), 'nera false', 'nuo datos be dokumento vykti negali');
select public.check_doc(bandymas.g('a'), bandymas.g('x'), current_date + 400);
select bandymas.lygu(bandymas.vyksta(), true, 'pateikus dokumenta vel gali');
select public.save_doc_rule('lt-emt', bandymas.g('x'), 2, bandymas.tais('{"active":false}'));
select bandymas.lygu(bandymas.dokas(bandymas.g('x')), null, 'nebereikalaujamas nerodomas');
select bandymas.draudziama($$select public.check_doc(bandymas.g('a'), bandymas.g('x'), null)$$, 'bad_request', 'nebereikalaujamo pazymeti negalima');
select public.save_doc_rule('lt-emt', bandymas.g('x'), 3, bandymas.tais('{"need":"must"}'));
select bandymas.lygu(bandymas.dokas(bandymas.g('x')) ->> 'state', 'gerai', 'grazinus irasas islikes');
select public.save_doc_rule('lt-emt', 'vairuotojo', 0, bandymas.tais('{"need":"travel","name":"kitas"}'));
select bandymas.lygu((bandymas.taisykle('vairuotojo') ->> 'name') || (bandymas.dokas('vairuotojo') ->> 'travel') || bandymas.vyksta(), 'truefalse', 'bendrojo dokumento taisykle keiciama, pavadinimas ne');
select public.save_doc_rule('lt-emt', 'vairuotojo', 1, bandymas.tais('{"need":"optional","from":"2030-01-01"}'));
select bandymas.lygu((bandymas.taisykle('vairuotojo') ->> 'from') is null and bandymas.vyksta(), true, 'nebutinam datos nera');
select bandymas.kaip('b.kitas');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.crew_list('kita') -> 'crew') c, jsonb_array_elements(c -> 'docs') d where d ->> 'kind' = bandymas.g('x')), 0::bigint, 'kitos komandos dokumento nemato');
select bandymas.draudziama('select * from public.doc_rules', 'permission denied', 'taisykliu lentele neskaitoma');
reset role;
-- Kandidatams
insert into public.selection_setup values ('lt-emt', '{"keep":true,"stages":[{"id":"e1","name":"Dokumentai"}],"docs":[],"form_stage":null,"form":{"consent":"","sections":[]}}') on conflict (team_id) do update set data = excluded.data;
insert into bandymas.k select 'kd', id from public.candidates where name = 'Kandidatas';
update public.candidates set stage = 'e1' where id = bandymas.g('kd');
insert into public.rights values ('lt-emt', bandymas.id('b.padmin'), 'atr', 3);
create function bandymas.kand() returns text language sql security definer as $$ select string_agg((d ->> 'name') || ' ' || (d ->> 'must'), ',') from public.candidates c, jsonb_array_elements(private.sel_docs(c, private.sel_setup('lt-emt'), false)) d where c.id = bandymas.g('kd') $$;
select bandymas.kaip('b.padmin');
select public.save_doc_rule('lt-emt', bandymas.g('x'), 4, bandymas.tais(jsonb_build_object('from', current_date + 30, 'stage', 'e1')));
select bandymas.lygu(bandymas.kand(), 'Naujas X false', 'kandidatui iki datos nebutinas');
select bandymas.lygu(bandymas.taisykle(bandymas.g('x')) ->> 'stage', 'e1', 'etapas matomas');
select public.save_doc_rule('lt-emt', bandymas.g('x'), 5, bandymas.tais(jsonb_build_object('name', 'Kitas X', 'from', current_date)));
select bandymas.lygu(bandymas.kand(), 'Kitas X true', 'kandidatui nuo datos butinas, pavadinimas pakeistas');
select public.save_selection('lt-emt', s, s) from (select public.selection_list('lt-emt') -> 'setup' s) z;
select bandymas.lygu(public.selection_list('lt-emt') -> 'kind_names' ->> bandymas.g('x'), 'Kitas X', 'Atranka zino pavadinima');

rollback;
