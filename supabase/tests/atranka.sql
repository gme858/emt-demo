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
select bandymas.zmogus('b.veda', '{"atr":2}'), bandymas.zmogus('b.nustato', '{"atr":3}'), bandymas.zmogus('b.mato', '{"atr":1}'), bandymas.zmogus('b.kom', '{"kom":3}'), bandymas.zmogus('b.kitas', '{"atr":3}', false, 'kita');
create function bandymas.dok(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.candidate_card(bandymas.g('k')) -> 'docs') d where d ->> 'id' = rusis $$;
create function bandymas.mano(rusis text) returns jsonb language sql as $$ select d from jsonb_array_elements(public.my_selection() -> 'docs') d where d ->> 'id' = rusis $$;
-- Vietoj funkcijos „saugykla“: tokia pati įrašo pradžia, tik turinys neužšifruotas (raktas bandymams neduodamas)
create function bandymas.uz(rusis text, turinys text) returns bytea language sql as $$ select convert_to('LXS1rakt' || rusis || repeat('0', 28) || turinys, 'UTF8') $$;
create function bandymas.at(b64 text) returns text language sql as $$ select convert_from(substring(decode(b64, 'base64') from 38), 'UTF8') $$;
create function bandymas.pdf() returns text language sql as $$ select encode(bandymas.uz('p', '%PDF-1.4 pramanytas'), 'base64') $$;
create function bandymas.irasyti(u uuid, v integer, c jsonb, s boolean) returns integer language sql security definer as $$
  select public.store_form(u, v, c -> 'open', encode(bandymas.uz('g', c ->> 'data'), 'base64'), encode(bandymas.uz('h', c ->> 'health'), 'base64'), s) $$;
create function bandymas.save_my_form(v integer, a jsonb, s boolean) returns integer language sql as $$ select bandymas.irasyti(auth.uid(), v, public.check_my_form(v, a, s), s) $$;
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
select public.save_selection('kita', public.selection_list('kita') -> 'setup', '{"keep": true, "stages": [{"id": "a", "name": "Tik vienas"}], "docs": [], "form_stage": null, "form": {"consent": "", "sections": []}}');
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
select bandymas.lygu(jsonb_typeof(public.my_selection() -> 'start') = 'object' and not public.my_selection() -> 'start' ? 'note', true, 'prasymui siulomi savo kontaktai, be vidines pastabos');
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
select bandymas.lygu(bandymas.at(public.candidate_file(bandymas.g('k'), 'pasas') ->> 'data'), '%PDF-1.4 pramanytas', 'tikrintojas atidaro faila');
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
select bandymas.lygu(bandymas.dok('pasas') ->> 'status' || (bandymas.dok('pasas') ->> 'file'), 'oktrue', 'priemus kopija lieka');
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
-- Pildomas prašymas: forma saugoma prie dokumento, kandidatas ją gauna, netvarkinga neįrašoma. Viskas atšaukiama, kad tolesni bandymai vyktų be formos
savepoint forma;
insert into bandymas.k values ('p', '{"to": "Kam", "title": "Prašymas", "date": "(data)", "place": "(vieta)", "ask": "Prašau.", "mine": "Mano:", "fields": [{"id": "name", "label": "Vardas"}], "text": "Tekstas", "sign": "(parašas)"}');
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{docs,0,paper}', bandymas.g('p')::jsonb - 'title'))$$, 'bad_paper', 'forma be pavadinimo neirasoma');
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{docs,0,paper}', jsonb_set(bandymas.g('p')::jsonb, '{fields}', '"x"')))$$, 'bad_paper', 'forma be laukeliu neirasoma');
select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{docs,0,paper}', bandymas.g('p')::jsonb));
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,docs,0,paper}', bandymas.g('p')::jsonb, 'forma irasyta');
rollback to savepoint forma;
select public.save_selection('lt-emt', bandymas.g('s')::jsonb, jsonb_set(bandymas.g('s')::jsonb, '{stages,0,name}', '"Anketa gauta"'));
select bandymas.lygu(public.selection_list('lt-emt') #>> '{setup,stages,0,name}', 'Anketa gauta', 'etapas pervadintas');
select public.save_selection('lt-emt', public.selection_list('lt-emt') -> 'setup', jsonb_set(public.selection_list('lt-emt') -> 'setup', '{keep}', 'false'));
select bandymas.kaip('b.veda');
select bandymas.lygu(bandymas.dok('pasas') ->> 'status' || (bandymas.dok('pasas') ->> 'file'), 'okfalse', 'komandai nustacius nepalikti, priimtos kopijos pasalinamos');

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

-- 6. Anketa
reset role;
select bandymas.zmogus('b.svk', '{"svk":1}'), bandymas.zmogus('b.svk2', '{"svk":1}', false, 'kita');
create function bandymas.atsakymai(keisti jsonb default '{}') returns jsonb language sql security definer as $$
  select jsonb_object_agg(q ->> 'id', case q ->> 'type' when 'select' then q #> '{options,0}' when 'number' then '"180,5"' when 'date' then '"2026-01-01"' when 'multi' then '["B"]' else case when q ->> 'map' like '%phone' then '"+370 600 00077"' when q ->> 'map' = 'email' then '"b@example.com"' else to_jsonb('X ' || (q ->> 'id')) end end)
    || '{"alergijos": "Slapta alergija"}' || keisti from public.selection_setup u, jsonb_array_elements(u.data #> '{form,sections}') e, jsonb_array_elements(e -> 'fields') q where team_id = 'lt-emt' $$;
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_selection() ->> 'form', null, 'iki anketos etapo jos neprasoma');
select bandymas.draudziama($$select public.my_form()$$, 'denied', 'iki anketos etapo jos neatidaro');
select bandymas.kaip('b.veda');
select public.set_candidate_stage(bandymas.g('k'), 'dokumentai', 'anketa');
select bandymas.draudziama($$select public.candidate_form(bandymas.g('k'))$$, 'no_form', 'nepateiktos anketos vedantis nemato');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_form() #>> '{start,phone}' || (public.my_form() ->> 'version'), '+370 600 000010', 'telefonas pasiulomas is kandidato duomenu');
select bandymas.lygu(public.my_form()::text ~ 'Slapta pastaba', false, 'vidine pastaba i anketa nepatenka');
select bandymas.lygu(bandymas.save_my_form(0, '{"ak": "1", "nesamas": "x"}', false), 1, 'juodrastis issaugomas be privalomu');
select bandymas.lygu(bandymas.at(public.my_form() ->> 'sealed')::jsonb, '{"ak": "1"}'::jsonb, 'nezinomi laukai atmetami');
select bandymas.draudziama($$select bandymas.save_my_form(1, '{"ak": "1"}', true)$$, 'form_lack', 'nebaigtos nepateikia');
select bandymas.draudziama($$select bandymas.save_my_form(0, '{}', false)$$, 'conflict', 'senas langas neperraso');
select bandymas.draudziama($$select bandymas.save_my_form(1, bandymas.atsakymai('{"ugis": "aukstas"}'), false)$$, 'bad_number', 'skaicius');
select bandymas.draudziama($$select bandymas.save_my_form(1, bandymas.atsakymai('{"tikr_data": "2026-02-31"}'), false)$$, 'bad_date', 'data');
select bandymas.draudziama($$select bandymas.save_my_form(1, bandymas.atsakymai('{"kraujas": "Z"}'), false)$$, 'bad_request', 'tik is saraso');
select bandymas.draudziama($$select bandymas.save_my_form(1, bandymas.atsakymai('{"vair": ["B", "Z"]}'), false)$$, 'bad_request', 'tik is saraso, keli');
select bandymas.draudziama($$select bandymas.save_my_form(1, bandymas.atsakymai('{"mob": "abc"}'), false)$$, 'bad_phone', 'telefonas');
select bandymas.save_my_form(1, bandymas.atsakymai(), true);
reset role;
select bandymas.lygu((select bandymas.at(encode(sealed, 'base64')) ~ 'alergij|kraujas' from public.member_forms), false, 'sveikata saugoma atskirai');
select bandymas.lygu((select data::text ~ 'X ak|X adresas|alergij' from public.member_forms), false, 'nesifruoti lieka tik nario kortelei skirti atsakymai');
select bandymas.kaip('b.veda');
select bandymas.lygu(public.candidate_form(bandymas.g('k')) ->> 'status', 'sent', 'vedantis mato pateikta anketa');
select bandymas.lygu(public.candidate_form(bandymas.g('k')) ? 'sealed_health' or bandymas.at(public.candidate_form(bandymas.g('k')) ->> 'sealed') ~ 'Slapta alergija', false, 'vedantis sveikatos nemato');
insert into bandymas.k select 'f', public.candidate_form(bandymas.g('k')) ->> 'id';
select bandymas.draudziama($$select public.form_health(bandymas.g('f')::uuid)$$, 'denied', 'vedantis sveikatos neatidaro');
select bandymas.draudziama($$select public.store_form(auth.uid(), 1, '{}', null, null, true)$$, 'permission denied', 'irasyti aplenkiant patikra negalima');
select bandymas.draudziama($$select count(*) from public.member_forms$$, 'permission', 'lentele tiesiogiai neskaitoma');
select bandymas.draudziama($$select public.check_form(bandymas.g('k'), 2, false, ' ')$$, 'need_comment', 'grazinant anketa butina paaiskinti');
select public.check_form(bandymas.g('k'), 2, false, 'Patikslinkite');
select bandymas.kaip('b.kandidatas', false);
select bandymas.lygu(public.my_selection() ->> 'form_comment', 'Patikslinkite', 'kandidatas mato anketos pastaba');
select bandymas.save_my_form(3, bandymas.atsakymai(), true);
select bandymas.kaip('b.svk', false);
select bandymas.draudziama($$select public.form_health(bandymas.g('f')::uuid)$$, 'denied', 'sveikatai butinas telefono kodas');
select bandymas.kaip('b.svk', true, 11);
select bandymas.draudziama($$select public.form_health(bandymas.g('f')::uuid)$$, 'fresh_code', 'sveikatai reikia ka tik ivesto kodo');
select bandymas.kaip('b.svk2');
select bandymas.draudziama($$select public.form_health(bandymas.g('f')::uuid)$$, 'denied', 'kita komanda sveikatos nemato');
select bandymas.kaip('b.svk');
select bandymas.lygu(bandymas.at(public.form_health(bandymas.g('f')::uuid) ->> 'sealed_health') ~ 'Slapta alergija', true, 'turintis teise sveikata mato');
select bandymas.lygu((public.form_health(bandymas.g('f')::uuid) -> 'parts')::text ~ 'adresas', false, 'su sveikata bendra dalis neatiduodama');
select bandymas.draudziama($$select public.candidate_form(bandymas.g('k'))$$, 'denied', 'sveikatos teise atrankos neatveria');
select bandymas.kaip('b.nustato');
insert into bandymas.k select 's2', public.selection_list('lt-emt') ->> 'setup';
select public.save_selection('lt-emt', bandymas.g('s2')::jsonb, jsonb_set(bandymas.g('s2')::jsonb, '{form,sections,7,health}', 'false'));
select bandymas.lygu(public.candidate_form(bandymas.g('k')) ? 'sealed_health' or bandymas.at(public.candidate_form(bandymas.g('k')) ->> 'sealed') ~ 'Slapta alergija', false, 'pakeitus zyma ankstesni sveikatos atsakymai neatsiveria');
select public.save_selection('lt-emt', public.selection_list('lt-emt') -> 'setup', bandymas.g('s2')::jsonb);
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s2')::jsonb, jsonb_set(bandymas.g('s2')::jsonb, '{form,sections,7,fields,2,map}', '"langs"'))$$, 'bad_request', 'sveikata i kortele neperkeliama');
select bandymas.draudziama($$select public.save_selection('lt-emt', bandymas.g('s2')::jsonb, jsonb_set(bandymas.g('s2')::jsonb, '{form,sections,0,fields,1,map}', '"phone"'))$$, 'bad_map', 'ta pati kortelės lauka pildo vienas klausimas');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.mato'), 'svk', 1)$$, 'denied', 'atrankos administratorius sveikatos teises neduoda');
reset role;
select bandymas.zmogus('b.sys', '{}', true);
select bandymas.kaip('b.sys');
select bandymas.draudziama($$select public.set_right('lt-emt', bandymas.id('b.mato'), 'svk', 2)$$, 'svk_tik_mato', 'sveikatos teise tik nemato arba mato');
select public.set_right('lt-emt', bandymas.id('b.mato'), 'svk', 1);
select bandymas.kaip('b.veda');
select bandymas.lygu(jsonb_path_exists(public.candidate_card(bandymas.g('k')) -> 'log', '$[*] ? (@.action == "health_viewed" && @.by == "b.svk")'), true, 'sveikatos atidarymas zurnale');
select public.check_form(bandymas.g('k'), 4, true, '');
select bandymas.kaip('b.kandidatas', false);
select bandymas.draudziama($$select bandymas.save_my_form(5, bandymas.atsakymai(), true)$$, 'conflict', 'priimtos anketos kandidatas nekeicia');
select bandymas.lygu(coalesce(public.my_form() ->> 'sealed', public.my_form() ->> 'sealed_health', ''), '', 'priimtos anketos atsakymu kandidatas nebemato');

-- 7. Tapimas nariu
select bandymas.kaip('b.veda');
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), 'Direktorius', '2026-01-01')$$, 'not_last', 'nariu tampa tik paskutiniame etape');
select public.set_candidate_stage(bandymas.g('k'), 'anketa', 'tvirtinimas');
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), '', '2026-01-01')$$, 'need_approval', 'butina nurodyti, kas patvirtino');
reset role;
update public.selection_setup set data = data || '{"keep": true}' where team_id = 'lt-emt';
update public.candidate_docs set file = bandymas.uz('p', 'paso'), file_name = 'p2.pdf', file_type = 'application/pdf' where candidate_id = bandymas.g('k') and doc = 'pasas';
select bandymas.kaip('b.veda');
insert into bandymas.k select 'n', public.make_member(bandymas.g('k'), 'Direktorius, Nr. 1', '2026-01-01');
select bandymas.draudziama($$select public.make_member(bandymas.g('k'), 'Direktorius', '2026-01-01')$$, 'conflict', 'antra karta nario nesukuria');
select bandymas.draudziama($$update public.candidate_log set by_name = 'x'$$, 'permission', 'zurnalo is narsykles nekeicia');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.crew_card(bandymas.g('n')) -> 'data' -> 'card', '{"phone": "+370 600 00077", "email": "b@example.com", "workplace": "X darboviete", "position": "X pareigos", "licence_no": "MPL-0001", "kin1_name": "X a1_v", "kin1_rel": "X a1_k", "kin1_phone": "+370 600 00077", "kin2_name": "X a2_v", "kin2_rel": "X a2_k", "kin2_phone": "+370 600 00077"}'::jsonb, 'kontaktai, artimieji ir licencijos numeris perkelti, vidine pastaba ne');
select bandymas.lygu((select string_agg((f ->> 'kind') || ' ' || (f ->> 'name') || ' ' || (f ->> 'by'), ', ') from jsonb_array_elements(public.crew_file_list(bandymas.g('n')) -> 'files') f), 'pasas p2.pdf B Kandidatas', 'paso kopija perejo i nario kortele');
select bandymas.lygu(public.crew_form(bandymas.g('n'))::text ~ 'X ak|Slapta alergija', false, 'korteleje anketos atsakymu nera');
select bandymas.lygu(bandymas.at(public.crew_form_parts(bandymas.g('n')) ->> 'sealed') ~ 'X ak' and not public.crew_form_parts(bandymas.g('n')) ? 'sealed_health', true, 'nario anketa matoma be sveikatos');
select bandymas.lygu(public.crew_card(bandymas.g('n')) #>> '{log,0,action}', 'form_open', 'anketos atidarymas zurnale');
select bandymas.kaip('b.kom', true, 11);
select bandymas.draudziama($$select public.crew_form_parts(bandymas.g('n'))$$, 'fresh_code', 'anketai reikia ka tik ivesto kodo');
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.form_health(bandymas.g('f')::uuid)$$, 'denied', 'Personalo administratorius sveikatos nemato');
select bandymas.lygu((select string_agg((d ->> 'kind') || ' ' || coalesce(d ->> 'until', '-'), ', ' order by d ->> 'kind') from jsonb_array_elements(public.crew_list('lt-emt') -> 'crew') c, jsonb_array_elements(c -> 'docs') d where c ->> 'id' = bandymas.g('n') and d ->> 'checked' is not null), 'licencija -, pasas 2035-02-02', 'priimti dokumentai perkelti, nepriimti ne');
reset role;
select bandymas.lygu((select user_id from public.crew where id = bandymas.g('n')), bandymas.id('b.kandidatas'), 'nario paskyra ta pati');
select bandymas.lygu((select count(*)::int from public.candidate_docs where file is not null), 0, 'Atrankoje perkeltos kopijos nelieka');
select bandymas.draudziama($$update public.candidate_log set by_name = 'x'$$, 'log_locked', 'zurnalo pakeisti negalima');
-- 8. Nutraukus anketa ištrinama
update public.candidates set status = 'active', stage = 'anketa' where id = bandymas.g('k');
select bandymas.kaip('b.veda');
select public.end_candidate(bandymas.g('k'), true);
reset role;
select bandymas.lygu((select data::text || coalesce(sealed, sealed_health, 'nera')::text from public.member_forms), '{}' || 'nera'::bytea::text, 'nutraukus anketos atsakymai istrinami');
-- 9. Pokalbis: planavimas, kas mato, rezultatas, nutraukus įrašai ištrinami
create function bandymas.pok() returns jsonb language sql as $$ select public.candidate_card(bandymas.g('p')) -> 'talk' $$;
create function bandymas.plan(v integer, kas text[], kada text, vieta text default 'Pramanyta g. 1') returns void language sql as $$
  select public.plan_talk(bandymas.g('p'), v, jsonb_build_object('at', kada, 'minutes', 45, 'remote', false, 'place', vieta, 'others', '', 'people', (select jsonb_agg(bandymas.id(x)) from unnest(kas) x))) $$;
select bandymas.lygu(private.sel_setup('lt-emt') ->> 'talk_stage' = 'pokalbis' and jsonb_array_length(private.sel_setup('lt-emt') -> 'talk') = 11, true, 'esamai komandai sablonas ijungtas');
select bandymas.lygu(private.sel_setup('kita') -> 'talk', '[]', 'kitai komandai sablonas neprimetamas');
insert into public.candidates (team_id, name, role, stage, user_id) values ('lt-emt', 'P Kandidatas', 'slaugytojas', 'pokalbis', null), ('lt-emt', 'P Kitas', 'slaugytojas', 'pokalbis', null);
insert into bandymas.k select 'p', id from public.candidates where name = 'P Kandidatas' union all select 'p2', id from public.candidates where name = 'P Kitas';
select bandymas.zmogus('b.pok');
update public.candidates set user_id = bandymas.id('b.pok') where id = bandymas.g('p');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select bandymas.plan(0, '{b.veda}', '2027-03-01T08:00:00Z')$$, 'denied', 'tik matantis neplanuoja');
select bandymas.lygu(public.my_work('lt-emt') ? 'talks', false, 'tik matantis pokalbiu darbuose nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select bandymas.plan(0, '{b.kitas}', '2027-03-01T08:00:00Z')$$, 'denied', 'kita komanda neplanuoja');
select bandymas.kaip('b.veda');
select bandymas.lygu((select (x ->> 'plan')::boolean from jsonb_array_elements(public.my_work('lt-emt') -> 'talks') x where x ->> 'id' = bandymas.g('p')), true, 'darbuose primenama nuspresti del pokalbio');
select bandymas.draudziama($$select bandymas.plan(0, '{b.mato}', '2027-03-01T08:00:00Z')$$, 'need_people', 'kalbinti gali tik vedantis atranka');
select bandymas.draudziama($$select bandymas.plan(0, '{b.veda,b.mato}', '2027-03-01T08:00:00Z')$$, 'bad_people', 'netinkamas kalbinantysis pastebimas');
select bandymas.draudziama($$select bandymas.plan(0, '{b.veda}', '')$$, 'need_time', 'laikas butinas');
select bandymas.draudziama($$select public.save_talk(bandymas.g('p'), 0, '{"marks":[]}', true)$$, 'conflict', 'nesuplanuotas pokalbis nevertinamas');
select bandymas.plan(0, '{b.veda,b.nustato}', to_char(now() at time zone 'UTC' + interval '1 day', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
select bandymas.draudziama($$select bandymas.plan(0, '{b.veda}', '2027-03-01T08:00:00Z')$$, 'conflict', 'sena versija nepraeina');
select bandymas.draudziama($$select public.plan_talk(bandymas.g('p2'), 0, jsonb_build_object('at', now() + interval '1 day 30 minutes', 'minutes', 45, 'remote', true, 'place', '', 'people', jsonb_build_array(bandymas.id('b.veda'))))$$, 'talk_busy', 'tas pats zmogus dvieju vienu metu nekalbina');
select public.plan_talk(bandymas.g('p2'), 0, jsonb_build_object('at', now() + interval '1 day 45 minutes', 'minutes', 45, 'remote', true, 'place', '', 'people', jsonb_build_array(bandymas.id('b.veda'))));
select bandymas.lygu((select x ->> 'text' || ' ' || (x ->> 'me') from jsonb_array_elements(public.home_state('lt-emt') #> '{days,items}') x where x ->> 'ref' = bandymas.g('p')), 'P Kandidatas true', 'pokalbis dienoje');
select bandymas.lygu((select (x ->> 'plan')::boolean or (x ->> 'due')::boolean from jsonb_array_elements(public.my_work('lt-emt') -> 'talks') x where x ->> 'id' = bandymas.g('p')), false, 'busimas pokalbis darbuose');
select bandymas.kaip('b.mato');
select bandymas.lygu(public.home_state('lt-emt') #>> '{days,items}' ~ 'P Kandidatas', false, 'tik matantis pokalbio dienoje nemato');
select bandymas.lygu(public.selection_list('lt-emt')::text ~ 'outcome|summary', false, 'sarase isvados nera');
select bandymas.kaip('b.veda');
select bandymas.lygu(public.save_talk(bandymas.g('p'), 1, '{"marks":[{"id":"motyvacija","name":"Motyvacija","mark":"good","note":"X faktas"}]}', false), 2, 'uzrasai issaugomi nebaigus');
select bandymas.draudziama($$select public.save_talk(bandymas.g('p'), 2, '{"marks":[],"outcome":"yes"}', true)$$, 'need_summary', 'be reziume nebaigiama');
select bandymas.draudziama($$select public.save_talk(bandymas.g('p'), 2, '{"marks":[],"summary":"X"}', true)$$, 'need_outcome', 'be isvados nebaigiama');
select public.save_talk(bandymas.g('p'), 2, '{"marks":[{"id":"motyvacija","name":"Motyvacija","mark":"good","note":"X faktas"}],"summary":"X slapta reziume","clarify":"X issiaiskinti","outcome":"maybe"}', true);
select bandymas.lygu(bandymas.pok() ->> 'status' || ' ' || (bandymas.pok() ->> 'done_by'), 'done b.veda', 'pokalbis baigtas');
select bandymas.draudziama($$select public.skip_talk(bandymas.g('p'), 3, 'x')$$, 'conflict', 'ivykes pokalbis nepanaikinamas');
select bandymas.kaip('b.pok');
select bandymas.lygu(public.my_selection() #>> '{talk,place}', 'Pramanyta g. 1', 'kandidatas mato vieta');
select bandymas.lygu(public.my_selection()::text ~ 'slapta|faktas|issiaiskinti|maybe', false, 'kandidatas ivertinimo nemato');
select bandymas.draudziama($$select * from public.interviews$$, 'permission', 'lentele is narsykles neskaitoma');
select bandymas.kaip('b.veda');
select public.miss_talk(bandymas.g('p2'), 1);
select bandymas.draudziama($$select public.skip_talk(bandymas.g('p2'), 2, ' ')$$, 'need_reason', 'priezastis butina');
select public.skip_talk(bandymas.g('p2'), 2, 'Dirbo misijoje');
select bandymas.lygu((select count(*)::int from jsonb_array_elements(public.my_work('lt-emt') -> 'talks') x where x ->> 'id' in (bandymas.g('p'), bandymas.g('p2'))), 0, 'nusprendus darbuose nelieka');
select public.end_candidate(bandymas.g('p'), true);
reset role;
select bandymas.lygu((select marks::text || summary || clarify || place || outcome from public.interviews where candidate_id = bandymas.g('p')), '[]maybe', 'nutraukus lieka tik isvada');
select bandymas.kaip('b.nustato');
select bandymas.draudziama($$select public.save_selection('lt-emt', s, jsonb_set(s, '{talk,0,name}', '""')) from (select public.selection_list('lt-emt') -> 'setup' s) q$$, 'bad_talk', 'temai butinas pavadinimas');
select bandymas.draudziama($$select public.save_selection('lt-emt', s, jsonb_set(s, '{talk_stage}', '"nera"')) from (select public.selection_list('lt-emt') -> 'setup' s) q$$, 'bad_request', 'pokalbio etapas turi buti');
select public.save_selection('lt-emt', s, jsonb_set(s, '{talk,0,ask}', '"Naujas klausimas"')) from (select public.selection_list('lt-emt') -> 'setup' s) q;
select bandymas.lygu(public.selection_list('lt-emt') #>> '{setup,talk,0,ask}', 'Naujas klausimas', 'sablonas pakeistas');
-- Kandidato langas: paaiškinimai, pagalbos kontaktas, pasiruošimas ir klausimai su sąlyga
select public.save_selection('lt-emt', s, jsonb_set(jsonb_set(jsonb_set(jsonb_set(s, '{docs,0,why}', '" Kam reikia "'), '{docs,0,wher}', '""'), '{help}', '{"name":" X Vedantis ","phone":"+370 600 00000","email":"x@example.org","kita":1}'), '{form}', $f${"consent":"Taip","prep":" Pasas ","sections":[{"id":"d","name":"X","health":false,"fields":[
  {"id":"rez","label":"Ar?","note":"","type":"select","options":["Taip","Ne"],"must":true,"map":null},
  {"id":"a","label":"Kur?","note":"","type":"text","options":[],"must":false,"map":null,"when":{"id":"rez","is":"Taip"}},
  {"id":"b","label":"Kas?","note":"","type":"text","options":[],"must":true,"map":null,"when":{"id":"rez","is":"Taip"}},
  {"id":"c","label":"Kada?","note":"","type":"text","options":[],"must":false,"map":null,"when":{"id":"rez","is":"Galbut"}}]}]}$f$)) from (select public.selection_list('lt-emt') -> 'setup' s) q;
select bandymas.lygu(public.selection_list('lt-emt') #>> '{setup,docs,0,why}', 'Kam reikia', 'dokumento paaiskinimas issaugotas');
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,docs,0}' ? 'wher', false, 'tuscias paaiskinimas nesaugomas');
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,help}', '{"name":"X Vedantis","phone":"+370 600 00000","email":"x@example.org"}'::jsonb, 'pagalbos kontaktas be nereikalingu lauku');
select bandymas.lygu(public.selection_list('lt-emt') #>> '{setup,form,prep}', 'Pasas', 'pasiruosimo tekstas issaugotas');
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,form,sections,0,fields,1,when}', '{"id":"rez","is":"Taip"}'::jsonb, 'salyga issaugota');
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,form,sections,0,fields,2}' ? 'when', false, 'butinas klausimas rodomas visada');
select bandymas.lygu(public.selection_list('lt-emt') #> '{setup,form,sections,0,fields,3}' ? 'when', false, 'nesamo atsakymo salyga nutylima');
select bandymas.draudziama($$select public.save_selection('lt-emt', s, jsonb_set(s, '{help,phone}', '"abc"')) from (select public.selection_list('lt-emt') -> 'setup' s) q$$, 'bad_phone', 'pagalbos telefonas tikrinamas');
select bandymas.draudziama($$select public.save_selection('lt-emt', s, jsonb_set(s, '{docs,0,fits}', to_jsonb(repeat('x', 501)))) from (select public.selection_list('lt-emt') -> 'setup' s) q$$, 'bad_setup', 'per ilgas paaiskinimas nepriimamas');
rollback;
