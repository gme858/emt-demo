-- Komandos sudarymo bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/sudarymas.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3,"kom":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kom', '{"kom":2}'), bandymas.zmogus('b.kitas', '{"mis":3,"kom":3}', false, 'kita');
create function bandymas.narys(k text, vardas text, pareigos text, komanda text default 'lt-emt', tvarkingas boolean default true, dar text[] default '{}') returns void language plpgsql security definer as $$
declare i text; begin
  insert into public.crew (team_id, name, role, also) values (komanda, vardas, pareigos, dar) returning id into i;
  insert into bandymas.k values (k, i);
  if tvarkingas then insert into public.crew_docs select i, id, '2099-01-01', private.today(), 'b' from public.doc_kinds; end if;
end $$;
select bandymas.narys('g1', 'B Gyd 1', 'gydytojas'), bandymas.narys('g2', 'B Gyd 2', 'gydytojas', 'lt-emt', false), bandymas.narys('s1', 'B Sl 1', 'slaugytojas', 'lt-emt', true, '{gydytojas}'), bandymas.narys('l1', 'B Log 1', 'logistas'), bandymas.narys('sv', 'B Svetimas', 'gydytojas', 'kita');
select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
insert into bandymas.k select 'p', public.create_mission('lt-emt', 'pratybos', 'B pratybos', 'Šalis', '', current_date, '');
select public.save_mission_comp(bandymas.g('m'), public.team_state(bandymas.g('m')) -> 'comp', '{"roles": {"gydytojas": 1, "slaugytojas": 1}, "extra": [{"name": "Stebėtojas", "n": 1}]}');
create function bandymas.v(m text default 'm', n integer default 1) returns integer language sql as $$ select (r ->> 'version')::int from jsonb_array_elements(public.team_state(bandymas.g(m)) -> 'rotations') r where (r ->> 'no')::int = n $$;
create function bandymas.r(m text default 'm', n integer default 1) returns jsonb language sql as $$ select r from jsonb_array_elements(public.team_state(bandymas.g(m)) -> 'rotations') r where (r ->> 'no')::int = n $$;
create function bandymas.rink(k text, o text, m text default 'm') returns void language sql as $$ select public.team_pick(bandymas.g(m), 1, bandymas.v(m), jsonb_build_array(jsonb_build_object('crew', bandymas.g(k), 'post', o))) $$;

-- 1. Teisės
select bandymas.kaip('b.kom', false);
select bandymas.draudziama($$select public.team_state(bandymas.g('m'))$$, 'mission_not_found', 'be Misiju teises lango nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.team_state(bandymas.g('m'))$$, 'mission_not_found', 'kita komanda nemato');
select bandymas.draudziama($$select public.team_reopen(bandymas.g('m'), 1, 0)$$, 'denied', 'kita komanda nekeicia');
select bandymas.kaip('b.mato', false);
select bandymas.lygu(public.team_state(bandymas.g('m')) -> 'crew', 'null'::jsonb, 'matantis vardu negauna');
select bandymas.lygu(bandymas.r() ? 'picks', false, 'matantis parinktuju negauna');
select bandymas.draudziama($$select public.team_submit(bandymas.g('m'), 1, 0)$$, 'denied', 'matantis nepateikia');
select bandymas.draudziama($$select public.team_file(bandymas.g('m'), 1)$$, 'denied', 'matantis dokumento neatidaro');
select bandymas.draudziama('select * from public.team_picks', 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.draudziama('select * from public.team_sheets', 'permission denied', 'lapai tiesiogiai neskaitomi');

-- 2. Parinkimas
select bandymas.kaip('b.keicia', false);
select bandymas.draudziama($$select bandymas.rink('g1', 'gydytojas')$$, 'cannot_go', 'neatsakiusio neparenka');
select public.set_answer(bandymas.g('m'), 1, bandymas.g(k), 'gali') from unnest(array['g1', 'g2', 's1', 'l1']) k;
select bandymas.draudziama($$select bandymas.rink('l1', 'gydytojas')$$, 'wrong_post', 'i netinkamas pareigas neparenka');
select bandymas.draudziama($$select bandymas.rink('l1', 'logistas')$$, 'wrong_post', 'pareigu sudetyje nera');
select bandymas.draudziama($$select bandymas.rink('sv', 'gydytojas')$$, 'member_not_found', 'svetimo nario neparenka');
select bandymas.draudziama($$select bandymas.rink('g1', null)$$, 'wrong_post', 'be pareigu neparenka');
select bandymas.rink('g2', 'gydytojas');
select bandymas.draudziama($$select bandymas.rink('g1', 'gydytojas')$$, 'post_full', 'daugiau nei reikia neparenka');
select bandymas.rink('s1', 'slaugytojas'); select bandymas.rink('l1', 'x:Stebėtojas');
select bandymas.lygu(bandymas.r() -> 'counts', '{"gydytojas": 1, "slaugytojas": 1, "x:Stebėtojas": 1}'::jsonb, 'skaiciai pagal pareigas');
select bandymas.draudziama($$select public.team_unpick(bandymas.g('m'), 1, 0, bandymas.g('s1'))$$, 'conflict', 'senas langas neperraso');
select bandymas.draudziama($$select bandymas.rink('s1', 'gydytojas')$$, 'post_full', 'i uzimtas pareigas neperkelia');
select bandymas.lygu((select jsonb_agg(d -> 'team') ::text ~ 'B Gyd|B Sl' from (select detail d from public.mission_log where mission_id = bandymas.g('m')) q), false, 'zurnale vardu nera');

-- 3. Atsakymai ir pateikimas
select bandymas.draudziama($$select public.team_submit(bandymas.g('m'), 1, bandymas.v())$$, 'team_docs', 'be galiojanciu dokumentu nepateikia');
select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('g2'), 'declined');
select bandymas.lygu(bandymas.r() #>> '{counts,gydytojas}', null, 'atsisakes vietos neuzima');
select bandymas.rink('g1', 'gydytojas');
select bandymas.draudziama($$select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('g2'), 'confirmed')$$, 'post_full', 'persigalvojes i uzimta vieta negrista');
select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('g1'), 'confirmed');
select bandymas.lygu((bandymas.r() ->> 'confirmed')::int, 1, 'patvirtinusiu skaicius');
select public.set_answer(bandymas.g('m'), 1, bandymas.g('s1'), 'negali');
select bandymas.draudziama($$select public.team_submit(bandymas.g('m'), 1, bandymas.v())$$, 'cannot_go', 'pakeitusio atsakyma nepateikia');
select public.set_answer(bandymas.g('m'), 1, bandymas.g('s1'), 'gali');
select bandymas.draudziama($$select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'x', '', current_date, '', '')$$, 'conflict', 'nepateiktos nepatvirtina');
select public.team_submit(bandymas.g('m'), 1, bandymas.v());
select bandymas.lygu(jsonb_array_length(bandymas.r() -> 'list'), 3, 'nuorase be atsisakiusio');
select bandymas.draudziama($$select public.team_unpick(bandymas.g('m'), 1, bandymas.v(), bandymas.g('s1'))$$, 'conflict', 'pateiktos nekeicia');
select public.team_answer(bandymas.g('m'), 1, bandymas.v(), bandymas.g('s1'), 'confirmed');

-- 4. Tvirtinimas
select bandymas.draudziama($$select public.team_approve(bandymas.g('m'), 1, bandymas.v(), ' ', '', current_date, '', '')$$, 'need_approval', 'butina, kas patvirtino');
select bandymas.draudziama($$select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', '', null, '', '')$$, 'need_approval', 'butina data');
select bandymas.draudziama($$select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', '', current_date + 2, '', '')$$, 'need_approval', 'ateities datos nepriima');
select bandymas.draudziama($$select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', '', current_date - 1, 'a.pdf', encode('<html>', 'base64'))$$, 'bad_file', 'netinkamo failo nepriima');
select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', 'V-1', current_date - 1, '', '');
select bandymas.draudziama($$select public.team_file(bandymas.g('m'), 1)$$, 'no_file', 'kopijos dar nera');
select public.team_approve(bandymas.g('m'), 1, bandymas.v(), 'Direktorius', 'V-1', current_date - 1, 'a.pdf', encode('%PDF-1.4 x', 'base64'));
select bandymas.lygu(convert_from(decode(public.team_file(bandymas.g('m'), 1) ->> 'data', 'base64'), 'UTF8'), '%PDF-1.4 x', 'kopija pridedama veliau');
select bandymas.lygu(bandymas.r() ->> 'status', 'approved', 'patvirtinta');
select public.team_reopen(bandymas.g('m'), 1, bandymas.v());
select bandymas.lygu((bandymas.r() ->> 'status') || coalesce(bandymas.r() ->> 'approved_by', '-') || coalesce(bandymas.r() ->> 'file', '-'), 'draft--', 'atrakinus patvirtinimas nebegalioja');
select bandymas.lygu((select count(*) from public.mission_log where mission_id = bandymas.g('m') and detail #>> '{team,by}' = 'Direktorius'), 2::bigint, 'zurnale lieka, kas tvirtino');

-- 5. Pranešimas ir pratybos
reset role; alter table if exists public.demo_aplinka rename to demo_nera; select bandymas.kaip('b.keicia', false);
select public.set_answer(bandymas.g('p'), 1, bandymas.g('g2'), 'gali');
select bandymas.draudziama($$select public.demo_team_notice(bandymas.g('p'), 1, 0, array['sms'], 'x', '')$$, 'only_demo', 'tikroje bazeje parodomojo siuntimo nera');
reset role; create table public.demo_aplinka (); select bandymas.kaip('b.keicia', false);
select bandymas.draudziama($$select public.demo_team_notice(bandymas.g('p'), 1, 0, array['sms'], 'x', '')$$, 'nobody', 'nera kam pranesti');
select bandymas.rink('g2', 'gydytojas', 'p');
select public.demo_team_notice(bandymas.g('p'), 1, bandymas.v('p'), array['sms'], 'Vykstate', 'Rezervas');
select bandymas.lygu(bandymas.r('p') #>> '{picks,0,state}' in ('confirmed', 'asked', 'declined'), true, 'parodomasis atsakymas');
select public.team_answer(bandymas.g('p'), 1, bandymas.v('p'), bandymas.g('g2'), 'confirmed');
select public.team_submit(bandymas.g('p'), 1, bandymas.v('p'));
select bandymas.lygu(bandymas.r('p') ->> 'status', 'sent', 'pratybose dokumentai pateikti netrukdo');
rollback;
