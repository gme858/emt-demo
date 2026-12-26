-- Atrankos bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/atranka.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.veda', '{"atr":2}'), bandymas.zmogus('b.nustato', '{"atr":3}'), bandymas.zmogus('b.mato', '{"atr":1}'), bandymas.zmogus('b.kom', '{"kom":3}'), bandymas.zmogus('b.kitas', '{"atr":3}', false, 'kita');
create function bandymas.dok(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.candidate_card(bandymas.g('k')) -> 'docs') d where d ->> 'id' = rusis $$;
create function bandymas.mano(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.my_selection() -> 'docs') d where d ->> 'id' = rusis $$;
create function bandymas.pdf() returns text language sql as $$ select encode(convert_to('%PDF-1.4 pramanytas', 'UTF8'), 'base64') $$;
create function bandymas.maisa(r text) returns text language sql as $$ select encode(sha256(convert_to(r, 'UTF8')), 'hex') $$;
create function bandymas.jungiasi(raktas text, vardas text) returns void language plpgsql as $$
begin
  perform public.join_start(bandymas.maisa(raktas), vardas);
  insert into auth.users (id, email) values (gen_random_uuid(), vardas || '@emt.invalid');
  set constraints all immediate; set constraints all deferred;
end $$;

-- 1. Teisės
select bandymas.kaip('b.veda', false);
select bandymas.draudziama($$select public.selection_list('lt-emt')$$, 'denied', 'vedantis atranka be telefono kodo nieko nemato');
select bandymas.kaip('b.veda');
insert into bandymas.k select 'k', public.save_candidate('lt-emt', null, null, '{"name": " B Kandidatas ", "role": "gydytojas", "data": {"phone": "+370 600 00001", "email": "", "note": "Slapta pastaba"}}');
select bandymas.lygu(public.candidate_card(bandymas.g('k')) -> 'data', '{"name": "B Kandidatas", "role": "gydytojas", "data": {"phone": "+370 600 00001", "note": "Slapta pastaba"}}'::jsonb, 'kandidatas irasytas, tusti laukai nesaugomi');
select bandymas.draudziama($$select public.save_candidate('lt-emt', null, null, '{"name": "X", "data": {"phone": "abc"}}')$$, 'bad_phone', 'netinkamas telefonas');
select bandymas.draudziama($$select public.save_selection('lt-emt', '{}', '{}')$$, 'denied', 'vedantis atranka nustatymu nekeicia');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(jsonb_array_length(public.selection_list('lt-emt') -> 'list'), 1, 'matantis mato sarasa');
select bandymas.lygu(public.selection_list('lt-emt')::text ~ 'Slapta|600 00001', false, 'matantis kontaktu ir pastabu negauna');
select bandymas.draudziama($$select public.candidate_card(bandymas.g('k'))$$, 'denied', 'matantis korteles neatidaro');
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.selection_list('lt-emt')$$, 'denied', 'Personalo teise atrankos nerodo');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.candidate_card(bandymas.g('k'))$$, 'denied', 'kita komanda kandidato nemato');
select bandymas.draudziama($$select public.invite_candidate(bandymas.g('k'))$$, 'denied', 'kita komanda nuorodos nesukuria');
select bandymas.lygu(jsonb_array_length(public.selection_list('kita') #> '{setup,stages}'), 0, 'nauja komanda pradeda be etapu');
select bandymas.draudziama($$select public.save_candidate('kita', null, null, '{"name": "X", "data": {}}')$$, 'no_stages', 'be etapu kandidato neprideda');
select public.save_selection('kita', public.selection_list('kita') -> 'setup', '{"keep": true, "stages": [{"id": "a", "name": "Tik vienas"}], "docs": []}');
select bandymas.lygu(public.save_candidate('kita', null, null, '{"name": "X", "data": {}}') is not null, true, 'kita komanda susikuria savo kelia');
select bandymas.draudziama($$select count(*) from public.candidate_docs$$, 'permission', 'lenteles tiesiogiai neskaitomos');

-- 2. Nuoroda
select bandymas.kaip('b.veda');
insert into bandymas.k select 'r0', public.invite_candidate(bandymas.g('k'));
insert into bandymas.k select 'r', public.invite_candidate(bandymas.g('k'));
select bandymas.draudziama($$select public.join_info('x')$$, 'permission', 'narsykle nuorodos funkciju nekviecia');
reset role;
select bandymas.lygu((select invite_hash from public.candidates where id = bandymas.g('k')) = bandymas.g('r'), false, 'pats raktas nesaugomas');
select bandymas.draudziama($$select public.join_info(bandymas.maisa(bandymas.g('r0')))$$, 'bad_link', 'ankstesne nuoroda nebegalioja');
select bandymas.lygu(public.join_info(bandymas.maisa(bandymas.g('r'))) ->> 'name', 'B Kandidatas', 'nauja nuoroda galioja');
select bandymas.draudziama($$select public.join_start(bandymas.maisa(bandymas.g('r')), 'b.veda')$$, 'taken', 'uzimtas vardas');
update public.candidates set invite_until = now() - interval '1 minute' where id = bandymas.g('k');
select bandymas.draudziama($$select public.join_info(bandymas.maisa(bandymas.g('r')))$$, 'bad_link', 'po 7 dienu nuoroda nebegalioja');
update public.candidates set invite_until = now() + interval '1 day' where id = bandymas.g('k');
select public.join_start(bandymas.maisa(bandymas.g('r')), 'b.pirmas');
delete from public.invites where username = 'b.pirmas';
set constraints all immediate; set constraints all deferred;
select bandymas.lygu(public.join_info(bandymas.maisa(bandymas.g('r'))) ->> 'name', 'B Kandidatas', 'nepavykus sukurti paskyros nuoroda lieka');
select bandymas.jungiasi(bandymas.g('r'), 'b.kandidatas');
select bandymas.lygu((select user_id from public.candidates where id = bandymas.g('k')), bandymas.id('b.kandidatas'), 'paskyra susieta su kandidatu');
select bandymas.draudziama($$select public.join_info(bandymas.maisa(bandymas.g('r')))$$, 'bad_link', 'nuoroda veikia viena karta');

-- 3. Kandidato puslapis ir dokumentai
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_selection() ->> 'stage', 'prasymas', 'kandidatas mato savo etapa');
select bandymas.lygu(jsonb_array_length(public.my_selection() -> 'docs'), 0, 'veliau reikesianciu dokumentu dar neprasoma');
select bandymas.lygu(public.my_selection()::text ~ 'Slapta', false, 'vidine pastaba kandidatui nerodoma');
select bandymas.draudziama($$select public.selection_list('lt-emt')$$, 'denied', 'kandidatas atrankos nemato');
select bandymas.draudziama($$select public.crew_list('lt-emt')$$, 'denied', 'kandidatas nariu nemato');
select bandymas.draudziama($$select public.send_my_doc('cv', 0, '', null, 'cv.pdf', bandymas.pdf())$$, 'bad_request', 'pirma laiko dokumento nepateikia');
select bandymas.kaip('b.veda');
select public.set_candidate_stage(bandymas.g('k'), 'prasymas', 'dokumentai');
select bandymas.draudziama($$select public.set_candidate_stage(bandymas.g('k'), 'prasymas', 'pokalbis')$$, 'conflict', 'etapa jau pakeite kitas');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(bandymas.mano('licencija') ->> 'status', 'none', 'medikui rodoma licencija');
select bandymas.draudziama($$select public.send_my_doc('pasas', 0, '', null, 'p.pdf', bandymas.pdf())$$, 'need_date', 'pasui reikia datos');
select bandymas.draudziama($$select public.send_my_doc('cv', 0, '', null, 'cv.pdf', encode('<html>', 'base64'))$$, 'bad_file', 'netinkamas failas');
select bandymas.draudziama($$select public.send_my_doc('cv', 0, '', null, 'cv.pdf', '***')$$, 'bad_file', 'sugadintas failas');
select public.send_my_doc('pasas', 0, '', '2035-01-01', 'p.pdf', bandymas.pdf());
select public.send_my_doc('licencija', 0, ' MPL-0001 ', null, '', '');
select bandymas.draudziama($$select public.send_my_doc('pasas', 0, '', '2035-01-01', 'p.pdf', bandymas.pdf())$$, 'conflict', 'pasikartojanti uzklausa neperraso');
select bandymas.draudziama($$select public.candidate_file(bandymas.g('k'), 'pasas')$$, 'denied', 'kandidatas failu funkcijos nekviecia');
select bandymas.kaip('b.veda');
select bandymas.lygu(convert_from(decode(public.candidate_file(bandymas.g('k'), 'pasas') ->> 'data', 'base64'), 'UTF8'), '%PDF-1.4 pramanytas', 'tikrintojas atidaro faila');
select bandymas.lygu(public.candidate_card(bandymas.g('k')) #>> '{log,0,action}', 'viewed', 'atidarymas irasytas i zurnala');
select bandymas.draudziama($$select public.check_candidate_doc(bandymas.g('k'), 'pasas', 1, false, null, '')$$, 'need_comment', 'grazinant butina paaiskinti');
select public.check_candidate_doc(bandymas.g('k'), 'pasas', 1, false, null, 'Neryški nuotrauka');
select bandymas.draudziama($$select public.candidate_file(bandymas.g('k'), 'pasas')$$, 'no_file', 'grazinus kopija pasalinta');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(bandymas.mano('pasas') ->> 'comment', 'Neryški nuotrauka', 'kandidatas mato pastaba');
select bandymas.lygu(bandymas.mano('pasas') ? 'by', false, 'tikrintojo vardo kandidatas nemato');
select public.send_my_doc('pasas', 2, '', '2035-02-02', 'p2.pdf', bandymas.pdf());
select bandymas.kaip('b.veda');
select bandymas.draudziama($$select public.check_candidate_doc(bandymas.g('k'), 'pasas', 1, true, '2035-01-01', '')$$, 'conflict', 'nepriima senos versijos');
select bandymas.draudziama($$select public.check_candidate_doc(bandymas.g('k'), 'pasas', 3, true, null, '')$$, 'need_date', 'priimant butina data');
select public.check_candidate_doc(bandymas.g('k'), 'pasas', 3, true, '2035-02-02', ''), public.check_candidate_doc(bandymas.g('k'), 'licencija', 1, true, null, '');
select bandymas.lygu(bandymas.dok('pasas') ->> 'status' || (bandymas.dok('pasas') ->> 'file'), 'okfalse', 'priemus kopija pasalinta');
select bandymas.kaip('b.kandidatas', false);
select bandymas.draudziama($$select public.send_my_doc('pasas', 4, '', '2036-01-01', 'p.pdf', bandymas.pdf())$$, 'conflict', 'priimto dokumento kandidatas nekeicia');
select public.send_my_doc('cv', 0, '', null, 'cv.pdf', bandymas.pdf());

-- 4. Nustatymai
select bandymas.kaip('b.nustato', false);
select bandymas.draudziama($$select public.selection_list('lt-emt')$$, 'denied', 'administruojantis be telefono kodo nieko nemato');
select bandymas.kaip('b.nustato');
insert into bandymas.k select 's', public.selection_list('lt-emt') ->> 'setup';
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s')::jsonb, bandymas.g('s')::jsonb #- '{stages,1}')$$, 'bad_request', 'etapo su dokumentais nepasalina');
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb #- '{stages,1}', '{docs}', '[]'))$$, 'stage_used', 'etapo su kandidatais nepasalina');
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{docs,0,kind}', '"pasas"'))$$, 'bad_kind', 'du dokumentai negali pildyti to paties korteles iraso');
select bandymas.draudziama($$select public.save_selection('lt-emt', '{}', bandymas.g('s')::jsonb)$$, 'conflict', 'neperraso kito pakeitimo');
select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{stages,0,name}', '"Anketa gauta"'));
select bandymas.lygu(public.selection_list('lt-emt') #>> '{setup,stages,0,name}', 'Anketa gauta', 'etapas pervadintas');

-- 5. Nutraukimas ir tęsimas
select bandymas.kaip('b.veda');
select public.end_candidate(bandymas.g('k'), true);
select bandymas.lygu(bandymas.dok('cv') ->> 'status' || (bandymas.dok('cv') ->> 'file'), 'gonefalse', 'nutraukus kopijos pasalinamos');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_selection() is null, true, 'nutraukus kandidatas nieko nemato');
select bandymas.kaip('b.veda');
select bandymas.draudziama($$select public.invite_candidate(bandymas.g('k'))$$, 'conflict', 'nutraukus nekvieciama');
select public.end_candidate(bandymas.g('k'), false);
insert into bandymas.k select 'r2', public.invite_candidate(bandymas.g('k'));
reset role;
select bandymas.lygu(public.join_start(bandymas.maisa(bandymas.g('r2')), 'kitas') ->> 'username', 'b.kandidatas', 'turinciam paskyra lieka tas pats vardas');
select public.join_reset(bandymas.maisa(bandymas.g('r2')));
insert into bandymas.k select 'r3', 'x';
select bandymas.kaip('b.veda');
update bandymas.k set v = public.invite_candidate(bandymas.g('k')) where k = 'r3';
reset role;
insert into public.rights values ('lt-emt', bandymas.id('b.kandidatas'), 'mis', 1);
select bandymas.draudziama($$select public.join_start(bandymas.maisa(bandymas.g('r3')), 'x')$$, 'bad_link', 'gavusiam teises nuoroda slaptazodzio nekeicia');
select bandymas.kaip('b.veda');
select bandymas.draudziama($$select public.invite_candidate(bandymas.g('k'))$$, 'has_rights', 'turinciam teises nuoroda neduodama');

-- 6. Tapimas nariu
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), 'Direktorius', '2026-01-01')$$, 'not_last', 'nariu tampa tik paskutiniame etape');
select public.set_candidate_stage(bandymas.g('k'), 'dokumentai', 'tvirtinimas');
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), '', '2026-01-01')$$, 'need_approval', 'butina nurodyti, kas patvirtino');
insert into bandymas.k select 'n', public.make_member(bandymas.g('k'), 'Direktorius, Nr. 1', '2026-01-01');
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), 'Direktorius', '2026-01-01')$$, 'conflict', 'antra karta nario nesukuria');
select bandymas.draudziama($$update public.candidate_log set by_name = 'x'$$, 'permission', 'zurnalo is narsykles nekeicia');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.crew_card(bandymas.g('n')) -> 'data' -> 'card', '{"phone": "+370 600 00001", "licence_no": "MPL-0001"}'::jsonb, 'kontaktai ir licencijos numeris perkelti, vidine pastaba ne');
select bandymas.lygu((select string_agg((d ->> 'kind') || ' ' || coalesce(d ->> 'until', '-'), ', ' order by d ->> 'kind') from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c, jsonb_array_elements(c -> 'docs') d where c ->> 'id' = bandymas.g('n') and d ->> 'checked' is not null), 'licencija -, pasas 2035-02-02', 'priimti dokumentai perkelti, nepriimti ne');
reset role;
select bandymas.lygu((select user_id from public.crew where id = bandymas.g('n')), bandymas.id('b.kandidatas'), 'nario paskyra ta pati');
select bandymas.lygu((select count(*)::int from public.candidate_docs where file is not null), 0, 'kopiju nelieka');
select bandymas.draudziama($$update public.candidate_log set by_name = 'x'$$, 'log_locked', 'zurnalo pakeisti negalima');
rollback;
