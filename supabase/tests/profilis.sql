-- „Mano profilis“ bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/profilis.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
create function bandymas.uz(rusis text, turinys text) returns text language sql as $$ select encode(convert_to('LXS1rakt' || rusis || repeat('0', 28) || turinys, 'UTF8'), 'base64') $$;
create function bandymas.siuntimas(rusis text) returns uuid language sql as $$ select (x ->> 'id')::uuid from jsonb_array_elements(public.my_profile() -> 'sends') x where x ->> 'kind' is not distinct from rusis $$;
create function bandymas.busena(rusis text) returns text language sql as $$ select d ->> 'state' from jsonb_array_elements(public.my_profile() -> 'docs') d where d ->> 'kind' = rusis $$;

insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.sveik', '{"kom":2,"svk":1}'), bandymas.zmogus('b.mato', '{"kom":1}'), bandymas.zmogus('b.kitas', '{"kom":3}', false, 'kita'), bandymas.zmogus('b.narys'), bandymas.zmogus('b.antras'), bandymas.zmogus('b.niekas');
insert into public.crew (id, team_id, name, role, user_id) values ('n1', 'lt-emt', 'B Narys', 'logistas', bandymas.id('b.narys')), ('n2', 'lt-emt', 'B Antras', 'gydytojas', bandymas.id('b.antras'));
insert into public.crew_cards values ('n1', '{"phone": "+370 600 00001", "licence_no": "L-1"}');

-- 1. Narys mato tik save, be tikrintojų vardų
select bandymas.kaip('b.niekas', false);
select bandymas.lygu(public.my_profile(), null::jsonb, 'nesusieta paskyra profilio neturi');
select bandymas.draudziama($$select public.save_my_card('{}', 'contacts', '{}')$$, 'denied', 'nesusieta paskyra nieko nekeicia');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'cv', null, null, 'cv.pdf', bandymas.uz('p', 'x'))$$, 'denied', 'nesusieta paskyra dokumentu nepateikia');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_profile() ->> 'name', 'B Narys', 'narys mato savo kortele');
select bandymas.lygu(public.my_profile() -> 'docs' @> '[{"kind": "licencija"}]', false, 'ne medikui licencijos nereikia');
select bandymas.draudziama('select 1 from public.crew_doc_sends', 'permission denied', 'lentele tiesiogiai neskaitoma');

-- 2. Kontaktai
select public.save_my_card('{"phone": "+370 600 00001", "licence_no": "L-1"}', 'contacts', '{"phone": "+370 600 00002", "email": "a@b.lt"}');
select bandymas.lygu(public.my_profile() -> 'card', '{"phone": "+370 600 00002", "email": "a@b.lt", "licence_no": "L-1"}'::jsonb, 'kontaktai pakeisti, licencijos numeris liko');
select bandymas.draudziama($$select public.save_my_card('{}', 'contacts', '{}')$$, 'conflict', 'svetimas pakeitimas neperrasomas');
select bandymas.draudziama($$select public.save_my_card(public.my_profile() -> 'card', 'contacts', '{"licence_no": "X"}')$$, 'bad_request', 'licencijos numerio narys nekeicia');
select bandymas.draudziama($$select public.save_my_card(public.my_profile() -> 'card', 'kin', '{"kin1_name": "A"}')$$, 'need_kin', 'artimajam butinas telefonas');
select bandymas.lygu(bandymas.busena('kontaktai'), 'nera', 'artimieji dar nepatvirtinti');
select public.save_my_card(public.my_profile() -> 'card', 'kin', '{"kin1_name": "Artimas", "kin1_phone": "+370 600 00003"}');
select bandymas.lygu(bandymas.busena('kontaktai'), 'gerai', 'issaugojus artimuosius jie patvirtinti');
select bandymas.lygu(public.my_profile() -> 'card' ->> 'phone', '+370 600 00002', 'kiti kontaktai liko');

-- 3. Dokumento pateikimas
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'pasas', null, null, 'p.pdf', bandymas.uz('p', 'x'))$$, 'need_date', 'pasui butina data');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'pasas', null, current_date - 5, 'p.pdf', bandymas.uz('p', 'x'))$$, 'old_until', 'pasibaiges dokumentas nepriimamas');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'pasas', null, '2040-01-01', 'p.pdf', encode('%PDF-1.4 neuzsifruotas pakankamai ilgas failas', 'base64'))$$, 'bad_file', 'nesifruotas failas nepriimamas');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'licencija', null, null, 'p.pdf', bandymas.uz('p', 'x'))$$, 'bad_request', 'jam nereikalingo dokumento nepateikia');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'kontaktai', null, null, 'p.pdf', bandymas.uz('p', 'x'))$$, 'bad_request', 'kontaktai ne failas');
insert into bandymas.k select 'pasas', public.send_my_crew_doc(null, 'pasas', null, '2040-01-01', 'p.pdf', bandymas.uz('p', 'pirmas'));
select bandymas.lygu(bandymas.busena('pasas'), 'nera', 'pateiktas dokumentas dar negalioja');
select bandymas.lygu(public.my_profile()::text ~ 'LXS1|TFhTM', false, 'failo turinio narys negauna');
select bandymas.draudziama($$select public.crew_sent_file(bandymas.g('pasas')::uuid)$$, 'denied', 'savo failo narys neatidaro');
select bandymas.draudziama($$select public.check_crew_send(bandymas.g('pasas')::uuid, true, '2040-01-01', '')$$, 'denied', 'savo dokumento narys nepriima');
select bandymas.draudziama($$select public.send_my_crew_doc(null, 'pasas', null, '2041-01-01', 'p.pdf', bandymas.uz('p', 'x'))$$, 'conflict', 'antras langas pateikimo neperraso');
select public.send_my_crew_doc(null, 'sveikata', null, '2040-01-01', 's.pdf', bandymas.uz('j', 'sveikata'));
select public.send_my_crew_doc(null, null, 'BSAFE', null, 'b.pdf', bandymas.uz('p', 'bsafe'));
select bandymas.kaip('b.antras', false);
select bandymas.lygu(public.my_profile() -> 'sends', '[]'::jsonb, 'kitas narys svetimu pateikimu nemato');
select bandymas.draudziama($$select public.take_back_doc(bandymas.g('pasas')::uuid)$$, 'conflict', 'svetimo dokumento neatsiima');

-- 4. Tikrinimas
select bandymas.kaip('b.mato', false);
select bandymas.lygu(jsonb_array_length(public.crew_sends('lt-emt')), 3, 'matantis Personala mato, kad laukia');
select bandymas.lygu(public.crew_sends('lt-emt') @> '[{"can": true}]', false, 'matantis nieko nepatikrins');
select bandymas.draudziama($$select public.crew_sent_file(bandymas.g('pasas')::uuid)$$, 'denied', 'matantis failo neatidaro');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.crew_sends('lt-emt')$$, 'denied', 'kitos komandos administratorius nemato');
select bandymas.draudziama($$select public.crew_sent_file(bandymas.g('pasas')::uuid)$$, 'denied', 'kitos komandos administratorius neatidaro');
select bandymas.kaip('b.kom');
select bandymas.lygu(jsonb_array_length(public.my_work('lt-emt') #> '{kom,0,docs}'), 2, 'darbuose tik tie, kuriuos gali patikrinti pats');
select bandymas.draudziama($$select public.check_crew_send((select (x ->> 'id')::uuid from jsonb_array_elements(public.crew_sends('lt-emt')) x where x ->> 'kind' = 'sveikata'), true, '2040-01-01', '')$$, 'denied', 'sveikatos dokumento be teises nepriima');
select bandymas.lygu(public.crew_sent_file(bandymas.g('pasas')::uuid) ->> 'type', 'application/pdf', 'tikrintojas atidaro');
select bandymas.kaip('b.kom', true, 15);
select bandymas.draudziama($$select public.crew_sent_file(bandymas.g('pasas')::uuid)$$, 'fresh_code', 'be naujo kodo neatidaro');
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.check_crew_send(bandymas.g('pasas')::uuid, false, null, ' ')$$, 'need_comment', 'grazinant butina priezastis');
select public.check_crew_send(bandymas.g('pasas')::uuid, false, null, 'Neryški nuotrauka');
select bandymas.draudziama($$select public.crew_sent_file(bandymas.g('pasas')::uuid)$$, 'conflict', 'grazinto failo nebera');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_profile() -> 'sends' @> '[{"kind": "pasas", "status": "back", "comment": "Neryški nuotrauka"}]', true, 'narys mato priezasti');
insert into bandymas.k select 'pasas2', public.send_my_crew_doc(bandymas.siuntimas('pasas'), 'pasas', null, '2041-01-01', 'p2.pdf', bandymas.uz('p', 'antras'));
select bandymas.kaip('b.kom');
select bandymas.draudziama($$select public.check_crew_send(bandymas.g('pasas')::uuid, true, '2041-01-01', '')$$, 'conflict', 'nematyto failo priimti negalima');
select public.check_crew_send(bandymas.g('pasas2')::uuid, true, '2041-01-01', '');
select bandymas.draudziama($$select public.check_crew_send(bandymas.g('pasas2')::uuid, true, '2041-01-01', '')$$, 'conflict', 'antra karta nepriimama');
select bandymas.lygu(public.crew_file_list('n1') -> 'files' @> '[{"kind": "pasas", "name": "p2.pdf", "by": "B Narys"}]', true, 'kopija nario korteleje');
select public.check_crew_send((select (x ->> 'id')::uuid from jsonb_array_elements(public.crew_sends('lt-emt')) x where x ->> 'title' = 'BSAFE'), true, null, '');
select bandymas.kaip('b.sveik');
select public.check_crew_send((select (x ->> 'id')::uuid from jsonb_array_elements(public.crew_sends('lt-emt')) x where x ->> 'kind' = 'sveikata'), true, '2040-01-01', '');
select bandymas.lygu(public.my_work('lt-emt') ? 'kom', false, 'patikrinus darbu nebelieka');
select bandymas.kaip('b.narys', false);
select bandymas.lygu(bandymas.busena('pasas') || bandymas.busena('sveikata'), 'geraigerai', 'priimti dokumentai galioja');
select bandymas.lygu(public.my_profile() -> 'others' @> '[{"title": "BSAFE"}]', true, 'kitas dokumentas prie kortelės');
insert into bandymas.k select 'cv', public.send_my_crew_doc(null, 'cv', null, null, 'cv.pdf', bandymas.uz('p', 'cv'));
select public.take_back_doc(bandymas.g('cv')::uuid);
select bandymas.lygu(public.my_profile() -> 'sends', '[]'::jsonb, 'atsiemus nieko nelaukia');
select public.send_my_crew_doc(null, 'cv', null, null, 'cv.pdf', bandymas.uz('p', 'cv'));

-- 5. Žurnale nėra reikšmių, išjungus modulį ar narį profilio nėra
reset role;
select bandymas.lygu((select string_agg(detail::text, '') from public.crew_log where crew_id = 'n1') ~ '600 0000|Artimas|p2.pdf', false, 'zurnale reiksmiu nera');
insert into public.team_modules_off (team_id, module, off) values ('lt-emt', 'kom', true) on conflict (team_id, module) do update set off = true;
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_profile(), null::jsonb, 'isjungus Personala profilio nera');
reset role;
update public.team_modules_off set off = false where team_id = 'lt-emt';
update public.crew set active = false where id = 'n1';
select bandymas.kaip('b.narys', false);
select bandymas.lygu(public.my_profile(), null::jsonb, 'nebe komandoje – profilio nera');

-- 6. Socialiniai tinklai, nuotrauka ir baigti mokymai
reset role;
update public.crew set active = true where id = 'n1';
select bandymas.kaip('b.narys', false);
create function bandymas.tinklas(tinklas text, v text) returns text language plpgsql as $$
begin
  perform public.save_my_card(public.my_profile() -> 'card', 'contacts', jsonb_build_object(tinklas, v)); return public.my_profile() -> 'card' ->> tinklas;
end $$;
select bandymas.lygu(bandymas.tinklas('facebook', 'https://m.facebook.com/jonas.p/?ref=x#a'), 'https://www.facebook.com/jonas.p', 'facebook nuoroda sutvarkoma');
select bandymas.lygu(bandymas.tinklas('facebook', 'https://www.facebook.com/profile.php?id=100&x=1'), 'https://www.facebook.com/profile.php?id=100', 'facebook numeris lieka');
select bandymas.lygu(bandymas.tinklas('facebook', 'https://www.facebook.com/profile.php?id=100'), 'https://www.facebook.com/profile.php?id=100', 'sutvarkyta nuoroda nesikeicia');
select bandymas.lygu(bandymas.tinklas('linkedin', 'lt.linkedin.com/in/jonas-pramanytė-1/'), 'https://www.linkedin.com/in/jonas-pramanytė-1', 'linkedin nuoroda');
select bandymas.lygu(bandymas.tinklas('linkedin', 'jonas'), 'https://www.linkedin.com/in/jonas', 'linkedin vardas');
select bandymas.lygu(bandymas.tinklas('instagram', '@jonas_p'), 'https://www.instagram.com/jonas_p', 'instagram vardas');
select bandymas.lygu(bandymas.tinklas('instagram', ' '), null, 'tuscia pasalina');
select bandymas.draudziama(format('select bandymas.tinklas(%L, %L)', t, v), 'bad_social', 'netinka: ' || v) from (values ('facebook', 'https://blogis.lt/jonas'), ('facebook', 'javascript:alert(1)'), ('facebook', 'Jonas Pramanytas'), ('instagram', 'https://www.facebook.com/jonas'), ('instagram', '"><b>'), ('linkedin', 'https://www.linkedin.com/company/x'), ('linkedin', 'https://www.linkedin.com/'), ('facebook', 'https://facebook.com.blogis.lt/x')) q(t, v);
select bandymas.lygu(public.my_photo(0), '{"version": 0, "has": false, "mine": true, "data": null}'::jsonb, 'nuotraukos dar nera');
select bandymas.draudziama($$select public.save_my_photo(0, encode('ne nuotrauka', 'base64'))$$, 'bad_photo', 'ne nuotrauka');
select public.save_my_photo(0, encode(decode('ffd8ff', 'hex') || convert_to(repeat('x', 200), 'UTF8'), 'base64'));
select bandymas.lygu(public.my_photo(0) ->> 'has', 'true', 'narys isikele nuotrauka');
select bandymas.lygu(public.my_photo(1) ->> 'data', null, 'ta pati nuotrauka nesiunciama');
select bandymas.draudziama($$select public.save_my_photo(0, null)$$, 'conflict', 'pasenes langas neperraso');
select bandymas.lygu(public.my_results() -> 'list', '[]'::jsonb, 'baigtu mokymu dar nera');
reset role;
insert into public.crew_badges (crew_id, team_id, no, issued, valid_until) values ('n1', 'lt-emt', 900, current_date, current_date + 100);
insert into public.trainings (id, team_id, title, who, state, hours, by_name) values ('b.k1', 'lt-emt', 'B kursas', 'all', 'open', 4, 'B'), ('b.k2', 'lt-emt', 'B senas', 'all', 'closed', 2, 'B');
insert into public.training_passes (team_id, training_id, user_id, crew_id, round, at, hours) select 'lt-emt', k, bandymas.id('b.narys'), 'n1', r, now() - make_interval(days => 10 * r), h from (values ('b.k1', 1, 4), ('b.k1', 2, 4), ('b.k2', 1, 2)) q(k, r, h);
select bandymas.kaip('b.narys', false);
select bandymas.draudziama($$select public.save_my_photo(1, null)$$, 'photo_locked', 'isdavus pazymejima nuotrauka keicia Personalas');
select bandymas.lygu((public.my_results() ->> 'hours')::numeric, 10::numeric, 'visu mokymu valandos');
select bandymas.lygu(jsonb_array_length(public.my_results() -> 'list'), 2, 'kartotas kursas vieną kartą, uždarytas lieka');
select bandymas.kaip('b.antras', false);
select bandymas.lygu(public.my_results() -> 'list', '[]'::jsonb, 'svetimu mokymu nemato');
select bandymas.lygu(public.my_photo(0) ->> 'has', 'false', 'svetimos nuotraukos nemato');
select bandymas.kaip('b.kom');
select public.save_crew_photo('n1', 1, null);
select bandymas.kaip('b.kitas');
select bandymas.lygu(public.my_photo(0), null::jsonb, 'ne narys nuotraukos neturi');
select bandymas.draudziama($$select public.save_crew_photo('n1', 2, null)$$, 'denied', 'kita komanda nuotraukos nekeicia');
rollback;
