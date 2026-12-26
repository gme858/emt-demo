-- Kvietimų į mokymus bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/kvietimai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mok":3}'), bandymas.zmogus('b.instr', '{"mok":2}'), bandymas.zmogus('b.abu', '{"mok":2,"kom":1}'), bandymas.zmogus('b.mato', '{"mok":1}'), bandymas.zmogus('b.med'), bandymas.zmogus('b.log'), bandymas.zmogus('b.sl'),
  bandymas.zmogus('b.kand'), bandymas.zmogus('b.svet', '{"mok":3}', true, 'kita');
update public.crew set active = false where team_id = 'lt-emt';
update public.candidates set status = 'ended' where team_id = 'lt-emt';
insert into public.crew (id, team_id, name, role, user_id) values ('b1', 'lt-emt', 'B Medikas', 'gydytojas', bandymas.id('b.med')), ('b2', 'lt-emt', 'B Logistas', 'logistas', bandymas.id('b.log')), ('b3', 'lt-emt', 'B Slaugytojas', 'slaugytojas', bandymas.id('b.sl')), ('b4', 'kita', 'B Svetimas', 'gydytojas', bandymas.id('b.svet')), ('b5', 'lt-emt', 'B Be paskyros', 'gydytojas', null);
insert into public.candidates (id, team_id, name, role, stage, user_id) values ('bk', 'lt-emt', 'B Kandidatas', 'gydytojas', 'pokalbis', bandymas.id('b.kand'));
create function bandymas.d(n integer) returns text language sql stable security definer as $$ select (private.today() + n)::text $$;
create function bandymas.kv(p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object('title', 'USAR pratybos', 'org', 'Kaimynų komanda', 'from', bandymas.d(20), 'to', bandymas.d(21), 'by', bandymas.d(5), 'who', 'all', 'places', 1) || p $$;
create function bandymas.vienas(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.training_calls_state('lt-emt')) x where x ->> 'id' = c $$;
create function bandymas.v(c text) returns integer language sql as $$ select (bandymas.vienas(c) ->> 'version')::int $$;
create function bandymas.zm(c text, k text) returns jsonb language sql as $$ select x from jsonb_array_elements(bandymas.vienas(c) -> 'people') x where x ->> 'id' = k $$;
create function bandymas.mano(c text) returns jsonb language sql as $$ select x from jsonb_array_elements(public.my_calls()) x where x ->> 'id' = c $$;
create function bandymas.pastumti(c text, n integer) returns void language sql security definer as $$ update public.training_calls set starts_on = starts_on - n, ends_on = ends_on - n, answer_by = answer_by - n where id = c $$;

-- Sukūrimas
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv())$$, 'denied', 'tik matantis Mokymus kvietimo nesukuria');
select bandymas.kaip('b.svet');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv())$$, 'denied', 'kitos komandos administratorius kvietimo nesukuria');
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv('{"org": " "}'))$$, 'need_org', 'butina nurodyti, kas kviecia');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv(jsonb_build_object('by', bandymas.d(-1))))$$, 'past_due', 'atsakymu terminas negali buti praejes');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv(jsonb_build_object('by', bandymas.d(30))))$$, 'bad_call_dates', 'atsakyti reikia iki mokymu pradzios');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv(jsonb_build_object('to', bandymas.d(3))))$$, 'bad_call_dates', 'pabaiga ne anksciau uz pradzia');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv('{"url": "javascript:alert(1)"}'))$$, 'bad_url', 'nuoroda tik https');
select bandymas.draudziama($$select public.training_call_save('lt-emt', null, null, bandymas.kv(), 'a.pdf', encode('MZ blogas failas', 'base64'))$$, 'bad_file', 'netinkamas failas atmetamas');
insert into bandymas.k select 'c', public.training_call_save('lt-emt', null, null, bandymas.kv(), 'kvietimas.pdf', encode('%PDF-1.4 tariamas', 'base64'));
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')), null, 'juodrascio narys nemato');
select bandymas.draudziama($$select public.training_call_file(bandymas.g('c'))$$, 'call_gone', 'juodrascio failo narys neatidaro');
select bandymas.draudziama($$select public.my_call_answer(bandymas.g('c'), 'yes')$$, 'call_gone', 'i juodrasti neatsakoma');
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_call_to(bandymas.g('c'), 99, 'open')$$, 'conflict', 'sena versija neskelbiama');
select public.training_call_to(bandymas.g('c'), bandymas.v(bandymas.g('c')), 'open');

-- Atsakymai
select bandymas.kaip('b.med');
select bandymas.lygu((bandymas.mano(bandymas.g('c')) ->> 'can')::boolean, true, 'narys mato kvietima ir gali atsakyti');
select bandymas.lygu(public.training_call_file(bandymas.g('c')) ->> 'name', 'kvietimas.pdf', 'narys atidaro prisegta kvietima');
select bandymas.draudziama($$select public.training_calls_state('lt-emt')$$, 'denied', 'kitu atsakymu narys nemato');
select bandymas.draudziama($$select public.my_call_answer(bandymas.g('c'), 'gal')$$, 'bad_request', 'nezinomas atsakymas');
select public.my_call_answer(bandymas.g('c'), 'yes', 'Galiu vairuoti');
select bandymas.kaip('b.log'); select public.my_call_answer(bandymas.g('c'), 'maybe');
select bandymas.kaip('b.sl'); select public.my_call_answer(bandymas.g('c'), 'no');
select bandymas.kaip('b.kand');
select bandymas.lygu(public.my_calls(), '[]', 'kandidatas kvietimu nemato');
select bandymas.draudziama($$select public.my_call_answer(bandymas.g('c'), 'yes')$$, 'call_gone', 'kandidatas neatsako');
select bandymas.kaip('b.svet');
select bandymas.lygu(public.my_calls(), '[]', 'kitos komandos narys kvietimo nemato');
select bandymas.draudziama($$select public.training_call_file(bandymas.g('c'))$$, 'call_gone', 'kitos komandos narys failo neatidaro');
select bandymas.kaip('b.mato');
select bandymas.lygu(bandymas.zm(bandymas.g('c'), 'b1') ->> 'answer', 'yes', 'matantis Mokymus mato atsakymus');
select bandymas.lygu(bandymas.zm(bandymas.g('c'), 'b1') ? 'note', false, 'pastabas mato tik keiciantis Mokymus');
select bandymas.draudziama($$select public.training_call_pick(bandymas.g('c'), 'b1', true)$$, 'denied', 'matantis neatrenka');
select bandymas.kaip('b.instr');
select bandymas.lygu(bandymas.zm(bandymas.g('c'), 'b1') ->> 'note', 'Galiu vairuoti', 'instruktorius mato pastaba');
select bandymas.lygu(bandymas.zm(bandymas.g('c'), 'b1') ? 'docs', false, 'be Personalo teises dokumentu bukles nera');
select bandymas.kaip('b.abu');
select bandymas.lygu(bandymas.zm(bandymas.g('c'), 'b1') ? 'docs', true, 'su Personalo teise matyti, ar dokumentai tvarkingi');

-- Atranka
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_call_tell(bandymas.g('c'), bandymas.v(bandymas.g('c')))$$, 'call_nobody', 'nieko neatrinkus nepranesama');
select bandymas.draudziama($$select public.training_call_pick(bandymas.g('c'), 'b3', true)$$, 'conflict', 'atsisakes neatrenkamas');
select bandymas.draudziama($$select public.training_call_pick(bandymas.g('c'), 'b5', true)$$, 'conflict', 'neatsakes neatrenkamas');
select public.training_call_pick(bandymas.g('c'), 'b1', true);
select bandymas.draudziama($$select public.training_call_pick(bandymas.g('c'), 'b2', true)$$, 'call_full', 'daugiau nei vietu neatrenkama');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('c')) -> 'picked', 'null'::jsonb, 'iki pranesimo narys atrankos nemato');
select bandymas.kaip('b.instr'); select public.training_call_tell(bandymas.g('c'), bandymas.v(bandymas.g('c')));
select bandymas.kaip('b.med'); select bandymas.lygu((bandymas.mano(bandymas.g('c')) ->> 'picked')::boolean, true, 'narys mato, kad atrinktas');
select bandymas.kaip('b.log'); select bandymas.lygu((bandymas.mano(bandymas.g('c')) ->> 'picked')::boolean, false, 'kitas mato, kad neatrinktas');

-- Po termino ir pakeitus data
reset role; select bandymas.pastumti(bandymas.g('c'), 8);
select bandymas.kaip('b.sl');
select bandymas.draudziama($$select public.my_call_answer(bandymas.g('c'), 'yes')$$, 'call_late', 'po termino sutikti nebegalima');
select bandymas.kaip('b.med'); select public.my_call_answer(bandymas.g('c'), 'no', 'Susirgau');
select bandymas.kaip('b.instr');
select bandymas.lygu((bandymas.zm(bandymas.g('c'), 'b1') ->> 'picked')::boolean, false, 'atsisakes nebe tarp atrinktu');
select public.training_call_pick(bandymas.g('c'), 'b2', true);
select public.training_call_save('lt-emt', bandymas.g('c'), bandymas.v(bandymas.g('c')), bandymas.kv(jsonb_build_object('from', bandymas.d(15), 'to', bandymas.d(16), 'by', bandymas.d(-3))));
reset role; update public.training_calls set moved_at = now() + interval '1 second' where id = bandymas.g('c');
select bandymas.kaip('b.log');
select bandymas.lygu((bandymas.mano(bandymas.g('c')) ->> 'stale')::boolean and (bandymas.mano(bandymas.g('c')) ->> 'can')::boolean, true, 'pasikeitus datai prasoma patvirtinti is naujo');
select public.my_call_answer(bandymas.g('c'), 'yes');

-- Po mokymu
select bandymas.kaip('b.instr');
select bandymas.draudziama($$select public.training_call_done(bandymas.g('c'), bandymas.v(bandymas.g('c')), array['b2'], 16)$$, 'call_early', 'iki mokymu dalyvavusiu nezymima');
reset role; select bandymas.pastumti(bandymas.g('c'), 20);
select bandymas.kaip('b.instr');
select bandymas.lygu(public.my_work('lt-emt') #>> '{calls,0,do}', 'done', 'Mano darbuose primenama pazymeti dalyvavusius');
select bandymas.draudziama($$select public.training_call_done(bandymas.g('c'), bandymas.v(bandymas.g('c')), array['b4'], 16)$$, 'record_who', 'kitos komandos zmogaus pazymeti negalima');
select public.training_call_done(bandymas.g('c'), bandymas.v(bandymas.g('c')), array['b2', 'b5'], 16);
select bandymas.lygu(public.my_work('lt-emt') ? 'calls', false, 'pazymejus darbas dingsta');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.member_training('b2')) x where x ->> 'title' = 'USAR pratybos' and x ->> 'hours' = '16.0'), 1::bigint, 'mokymai yra nario korteleje');
select public.training_call_done(bandymas.g('c'), bandymas.v(bandymas.g('c')), array['b2'], 8);
select bandymas.lygu((select count(*) from jsonb_array_elements(public.member_training('b5')) x where x ->> 'title' = 'USAR pratybos'), 0::bigint, 'nuimtam zmogui irasas atsaukiamas');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.member_training('b2')) x where x ->> 'title' = 'USAR pratybos' and x ->> 'hours' = '8.0'), 1::bigint, 'pataisytos valandos, antro iraso nera');

-- Pazymejimas
select bandymas.kaip('b.med');
select bandymas.draudziama($$select public.my_proof_send((select training_id from public.training_calls), current_date, 'a.pdf', 'x')$$, 'permission', 'lenteles tiesiogiai neskaitomos');
reset role; insert into bandymas.k select 't', training_id from public.training_calls where id = bandymas.g('c');
select bandymas.kaip('b.med');
select bandymas.draudziama($$select public.my_proof_send(bandymas.g('t'), current_date, 'a.pdf', encode('LXS1aaaap' || decode(repeat('00', 40), 'hex'), 'base64'))$$, 'training_gone', 'nedalyvaves pazymejimo neprisega');
select bandymas.kaip('b.log');
select public.my_proof_send(bandymas.g('t'), current_date, 'a.pdf', encode('LXS1aaaap' || decode(repeat('00', 40), 'hex'), 'base64'));
select bandymas.lygu(bandymas.mano(bandymas.g('c')) #>> '{cert,status}', 'sent', 'dalyvaves pazymejima prisega, jis laukia patikrinimo');
select bandymas.lygu((select count(*) from jsonb_array_elements(public.my_training()) x where x ->> 'id' = bandymas.g('t')), 0::bigint, 'kvietimo kursas nerodomas tarp kursu');

-- Kam skirta ir atsaukimas
select bandymas.kaip('b.instr');
insert into bandymas.k select 'm', public.training_call_save('lt-emt', null, null, bandymas.kv('{"who": "medic"}'));
select public.training_call_to(bandymas.g('m'), bandymas.v(bandymas.g('m')), 'open');
select bandymas.kaip('b.log'); select bandymas.lygu(bandymas.mano(bandymas.g('m')), null, 'medikams skirto kvietimo logistas nemato');
select bandymas.kaip('b.med'); select public.my_call_answer(bandymas.g('m'), 'yes');
select bandymas.kaip('b.instr'); select public.training_call_to(bandymas.g('m'), bandymas.v(bandymas.g('m')), 'cancelled');
select bandymas.kaip('b.med');
select bandymas.lygu(bandymas.mano(bandymas.g('m')) ->> 'state', 'cancelled', 'norejes dalyvauti mato, kad atsaukta');
select bandymas.draudziama($$select public.my_call_answer(bandymas.g('m'), 'no')$$, 'call_gone', 'i atsaukta neatsakoma');
select bandymas.kaip('b.sl'); select bandymas.lygu(bandymas.mano(bandymas.g('m')), null, 'neatsakes atsaukto nemato');

-- Isjungtas modulis
reset role; insert into public.team_modules_off (team_id, module, off) values ('lt-emt', 'mok', true) on conflict (team_id, module) do update set off = true;
select bandymas.kaip('b.med'); select bandymas.lygu(public.my_calls(), '[]', 'isjungus Mokymus kvietimu nera');
rollback;
