-- Kursų baigimo pažymėjimų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/pazymejimai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end,
    'amr', case when kodas then jsonb_build_array(jsonb_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)) end)::text, true);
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
select bandymas.zmogus('b.adm', '{"mok":3}'), bandymas.zmogus('b.instr', '{"mok":2}'), bandymas.zmogus('b.mato', '{"mok":1}'), bandymas.zmogus('b.kom1', '{"kom":1}'), bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.med'), bandymas.zmogus('b.log'),
  bandymas.zmogus('b.kand'), bandymas.zmogus('b.svet', '{"mok":3}', true, 'kita');
update public.crew set active = false where team_id = 'lt-emt';
update public.candidates set status = 'ended' where team_id = 'lt-emt';
insert into public.crew (id, team_id, name, role, user_id) values ('b1', 'lt-emt', 'B Medikas', 'gydytojas', bandymas.id('b.med')), ('b2', 'lt-emt', 'B Logistas', 'logistas', bandymas.id('b.log')), ('b3', 'lt-emt', 'B Be paskyros', 'slaugytojas', null), ('b4', 'kita', 'B Svetimas', 'gydytojas', bandymas.id('b.svet'));
create function bandymas.kursas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_state('lt-emt') -> 'list') x where x ->> 'id' = c $$;
create function bandymas.mano(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.my_training()) x where x ->> 'id' = c $$;
create function bandymas.zm(c text, vardas text) returns jsonb language sql as $$ select x from jsonb_array_elements(bandymas.kursas(c) -> 'people') x where x ->> 'name' = vardas $$;
-- Tariamas užšifruotas failas (tikrą sudaro funkcija „saugykla“)
create function bandymas.failas(rusis text default 'p') returns text language sql as $$ select encode('LXS1aaaa'::bytea || rusis::bytea || decode(repeat('00', 40), 'hex'), 'base64') $$;
create function bandymas.siusti(c text, d date default null, rusis text default 'p') returns void language sql as $$ select public.my_proof_send(c, coalesce(d, bandymas.siandien()), 'pazymejimas.pdf', bandymas.failas(rusis)) $$;
create function bandymas.tikrinti(c text, vardas text, ok boolean, pastaba text default '') returns void language sql as $$ select public.training_proof_check(x #>> '{cert,id}', (x #>> '{cert,version}')::int, ok, pastaba) from bandymas.zm(c, vardas) x $$;

select bandymas.lygu(private.strong(bandymas.id('b.instr')), true, 'instruktoriui privalomas kodas iš telefono');
select bandymas.lygu(private.strong(bandymas.id('b.mato')), false, 'tik matančiam Mokymus kodo nereikia');

select bandymas.kaip('b.instr');
insert into bandymas.k select 'k', public.training_save('lt-emt', null, null, '{"title": "BSAFE", "who": "all", "hours": 1.5, "months": 12, "proof": true}');
insert into bandymas.k select 'd1', public.training_save_part(bandymas.g('k'), null, null, '{"kind": "link", "title": "BSAFE", "url": "https://pavyzdys.lt/bsafe"}');
select public.training_set_state(bandymas.g('k'), 1, 'open');
insert into bandymas.k select 'p', public.training_save('lt-emt', null, null, '{"title": "Paprastas", "who": "all"}');
insert into bandymas.k select 'd2', public.training_save_part(bandymas.g('p'), null, null, '{"kind": "text", "title": "T", "text": "Tekstas"}');
select public.training_set_state(bandymas.g('p'), 1, 'open');
insert into bandymas.k select 'q', public.training_save('lt-emt', null, null, '{"title": "Dvi dalys", "who": "all", "proof": true}');
insert into bandymas.k select 'd3', public.training_save_part(bandymas.g('q'), null, null, '{"kind": "link", "title": "L", "url": "https://pavyzdys.lt/l"}');
insert into bandymas.k select 'd4', public.training_save_part(bandymas.g('q'), null, null, '{"kind": "text", "title": "T", "text": "Tekstas"}');
select public.training_set_state(bandymas.g('q'), 1, 'open');
select bandymas.lygu(bandymas.kursas(bandymas.g('k')) -> 'proof', 'true'::jsonb, 'kursui reikia pažymėjimo');
select public.training_save('lt-emt', bandymas.g('k'), (bandymas.kursas(bandymas.g('k')) ->> 'version')::int, '{"title": "BSAFE", "who": "all", "hours": 1.5, "months": 12}');
select bandymas.lygu(bandymas.kursas(bandymas.g('k')) -> 'proof', 'true'::jsonb, 'senas langas nustatymo nepanaikina');

-- Narys siunčia
select bandymas.kaip('b.med', false);
select bandymas.lygu(public.my_training_mark(bandymas.g('d1')) -> 'done', 'false'::jsonb, 'vien pažymėjus „baigiau“ kursas nebaigtas');
select bandymas.lygu(bandymas.mano(bandymas.g('k')) ->> 'pass', null, 'be pažymėjimo įrašo nėra');
select bandymas.draudziama($$select public.my_proof_send(bandymas.g('k'), bandymas.siandien(), 'a.pdf', '')$$, 'need_file', 'be failo nepriima');
select bandymas.draudziama($$select public.my_proof_send(bandymas.g('k'), bandymas.siandien(), 'a.pdf', encode('%PDF-1.4 nesifruotas failas, kuris yra pakankamai ilgas', 'base64'))$$, 'proof_type', 'nešifruoto failo nepriima');
select bandymas.draudziama($$select bandymas.siusti(bandymas.g('k'), null, 'z')$$, 'proof_type', '„Office“ failo nepriima');
select bandymas.draudziama($$select bandymas.siusti(bandymas.g('k'), bandymas.siandien() + 1)$$, 'record_date', 'ateities datos nepriima');
select bandymas.draudziama($$select bandymas.siusti(bandymas.g('p'))$$, 'bad_request', 'prie nebaigto paprasto kurso neprisega');
select bandymas.siusti(bandymas.g('k'), bandymas.siandien() - 10);
select bandymas.lygu(bandymas.mano(bandymas.g('k')) #>> '{cert,status}', 'sent', 'laukia patikrinimo');
select bandymas.lygu(bandymas.mano(bandymas.g('k')) ->> 'pass', null, 'kol laukia, kursas nebaigtas');
select bandymas.draudziama($$select * from public.training_proofs$$, 'permission denied', 'lentelės tiesiogiai neskaito');
reset role; insert into bandymas.k select 'c', id from public.training_proofs where training_id = bandymas.g('k');
select bandymas.kaip('b.med');
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'denied', 'narys savo įkelto failo neatidaro');
select bandymas.draudziama($$select public.training_proof_check(bandymas.g('c'), 1, true)$$, 'denied', 'narys pats nepatvirtina');
select bandymas.lygu(public.my_work('lt-emt') -> 'mok', null, 'nariui tikrinti nėra ko');

-- Kas gali tikrinti ir atidaryti
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'denied', 'tik matantis Mokymus failo neatidaro');
select bandymas.draudziama($$select public.training_proof_check(bandymas.g('c'), 1, true)$$, 'denied', 'tik matantis Mokymus nepatvirtina');
select bandymas.kaip('b.svet');
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'denied', 'kitos komandos instruktorius neatidaro');
select bandymas.draudziama($$select public.training_proof_check(bandymas.g('c'), 1, true)$$, 'denied', 'kitos komandos instruktorius nepatvirtina');
select bandymas.kaip('b.kom1');
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'denied', 'tik matantis Personalą neatidaro');
select bandymas.kaip('b.kom');
select bandymas.lygu(public.training_proof(bandymas.g('c')) ->> 'type', 'application/pdf', 'keičiantis Personalą atidaro');
select bandymas.kaip('b.instr', false);
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'denied', 'be kodo iš telefono neatidaro');
select bandymas.kaip('b.instr');
select set_config('request.jwt.claims', jsonb_set(current_setting('request.jwt.claims')::jsonb, '{amr,0,timestamp}', to_jsonb(extract(epoch from now())::bigint - 660))::text, true);
select bandymas.draudziama($$select public.training_proof(bandymas.g('c'))$$, 'fresh_code', 'po 10 min. kodo prašoma iš naujo');
select bandymas.kaip('b.instr');
select bandymas.lygu(public.training_proof(bandymas.g('c')) ->> 'data', bandymas.failas(), 'instruktorius atidaro užšifruotą turinį');
select bandymas.lygu(public.my_work('lt-emt') #> '{mok,0,n}', '1'::jsonb, 'instruktoriaus darbuose laukia vienas');

-- Grąžinimas ir patvirtinimas
select bandymas.draudziama($$select bandymas.tikrinti(bandymas.g('k'), 'B Medikas', false)$$, 'proof_note', 'grąžinant reikia priežasties');
select bandymas.draudziama($$select public.training_proof_check(bandymas.g('c'), 7, true)$$, 'conflict', 'pasikeitusio nepatvirtina');
select bandymas.tikrinti(bandymas.g('k'), 'B Medikas', false, 'Nesimato datos');
select bandymas.draudziama($$select bandymas.tikrinti(bandymas.g('k'), 'B Medikas', true)$$, 'conflict', 'grąžinto nepatvirtina');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('k')) #>> '{cert,note}', 'Nesimato datos', 'narys mato priežastį');
select bandymas.siusti(bandymas.g('k'), bandymas.siandien() - 5, 'j');
select bandymas.kaip('b.instr');
select bandymas.tikrinti(bandymas.g('k'), 'B Medikas', true);
select bandymas.lygu(bandymas.zm(bandymas.g('k'), 'B Medikas') ->> 'by', 'b.instr', 'įrašyta, kas patvirtino');
select bandymas.lygu((bandymas.zm(bandymas.g('k'), 'B Medikas') ->> 'at')::date, bandymas.siandien() - 5, 'baigimo data yra pažymėjimo data');
select bandymas.lygu(bandymas.zm(bandymas.g('k'), 'B Medikas') #>> '{cert,status}', 'ok', 'pažymėjimas prie baigimo įrašo');
select bandymas.lygu(public.my_work('lt-emt') -> 'mok', null, 'nieko nebelaukia');
select bandymas.kaip('b.med');
select bandymas.lygu((bandymas.mano(bandymas.g('k')) #>> '{pass,until}')::date, (bandymas.siandien() - 5 + interval '12 months')::date, 'galiojimas nuo pažymėjimo datos');
select bandymas.draudziama($$select bandymas.siusti(bandymas.g('k'))$$, 'proof_done', 'patvirtinto pakeisti negalima');
select bandymas.kaip('b.kom1');
select bandymas.lygu(public.member_training('b1') #>> '{0,cert,id}', bandymas.g('c'), 'nario kortelėje matyti, kad pažymėjimas yra');

-- Pažymėjimas ir kita dalis: bet kuria tvarka
select bandymas.kaip('b.med');
select bandymas.siusti(bandymas.g('q'), bandymas.siandien() - 1);
select bandymas.kaip('b.instr');
select bandymas.tikrinti(bandymas.g('q'), 'B Medikas', true);
select bandymas.lygu(bandymas.zm(bandymas.g('q'), 'B Medikas') ->> 'at', null, 'liko neperskaityta dalis, kursas nebaigtas');
select bandymas.kaip('b.med');
select bandymas.lygu(public.my_training_mark(bandymas.g('d4')) -> 'done', 'true'::jsonb, 'atlikus paskutinę dalį kursas baigtas');
select bandymas.lygu(bandymas.mano(bandymas.g('q')) #>> '{cert,status}', 'ok', 'pažymėjimas perėjo prie įrašo');

-- Neprivalomas pažymėjimas prie baigto kurso
select public.my_training_mark(bandymas.g('d2'));
select bandymas.siusti(bandymas.g('p'));
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.zm(bandymas.g('p'), 'B Medikas') #>> '{cert,status}', 'sent', 'prisegtas prie baigto kurso');
select bandymas.tikrinti(bandymas.g('p'), 'B Medikas', false, 'Ne tas');
select bandymas.lygu(bandymas.zm(bandymas.g('p'), 'B Medikas') ->> 'at' is null, false, 'grąžinus kursas lieka baigtas');

-- Kol laukė, instruktorius pažymėjo pats
select bandymas.kaip('b.log');
select bandymas.siusti(bandymas.g('k'));
select bandymas.kaip('b.instr');
select public.training_record(bandymas.g('k'), '{b2,b3}', bandymas.siandien());
select bandymas.lygu(bandymas.zm(bandymas.g('k'), 'B Logistas') #>> '{cert,status}', 'sent', 'laukiantis pažymėjimas perėjo prie įrašo');
select bandymas.tikrinti(bandymas.g('k'), 'B Logistas', true);
reset role;
select bandymas.lygu((select count(*) from public.training_passes where training_id = bandymas.g('k') and crew_id = 'b2'), 1::bigint, 'antro įrašo neatsirado');

-- Instruktorius prisega žmogui be paskyros
select bandymas.kaip('b.instr');
select public.training_proof_add((bandymas.zm(bandymas.g('k'), 'B Be paskyros') ->> 'last')::bigint, 'x.png', bandymas.failas('n'));
select bandymas.lygu(bandymas.zm(bandymas.g('k'), 'B Be paskyros') #>> '{cert,status}', 'ok', 'instruktoriaus prisegtas iškart patvirtintas');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.training_proof_add((bandymas.zm(bandymas.g('k'), 'B Be paskyros') ->> 'last')::bigint, 'x.png', bandymas.failas('n'))$$, 'denied', 'tik matantis neprisega');
select bandymas.kaip('b.instr');
select public.training_unrecord((bandymas.zm(bandymas.g('k'), 'B Be paskyros') ->> 'pass')::bigint);
reset role;
select bandymas.lygu((select count(*) from public.training_proofs where training_id = bandymas.g('k')), 2::bigint, 'atšaukus įrašą dingo ir pažymėjimas');

-- Kartojimas: naujas pažymėjimas turi būti vėlesnis
update public.training_passes set at = at - interval '400 days', until = until - 400 where training_id = bandymas.g('k') and crew_id = 'b1';
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('k')) -> 'cert' ->> 'status', 'ok', 'kol naujas neprisegtas, matyti senas');
select bandymas.draudziama($$select bandymas.siusti(bandymas.g('k'), bandymas.siandien() - 500)$$, 'proof_old', 'seno pažymėjimo antrą kartą nepriima');
select bandymas.siusti(bandymas.g('k'));
select bandymas.lygu(bandymas.mano(bandymas.g('k')) #>> '{cert,status}', 'sent', 'naujas laukia patikrinimo');
select bandymas.kaip('b.instr');
select bandymas.tikrinti(bandymas.g('k'), 'B Medikas', true);
reset role;
select bandymas.lygu((select count(*) from public.training_proofs p join public.training_passes q on q.id = p.pass_id where p.training_id = bandymas.g('k') and q.crew_id = 'b1'), 2::bigint, 'išlieka abu pažymėjimai');
select bandymas.lygu((select count(*) from public.action_log where action = 'training_proof_open' and by_user in (bandymas.id('b.instr'), bandymas.id('b.kom'))), 2::bigint, 'atidarymai įrašyti žurnale');
rollback;
