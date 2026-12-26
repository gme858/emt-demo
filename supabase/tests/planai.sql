-- Misijos vietų planų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/planai.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
select bandymas.zmogus('b.adm', '{"mis":3}'), bandymas.zmogus('b.vad', '{"mis":2}'), bandymas.zmogus('b.keicia', '{"mis":2}'), bandymas.zmogus('b.mato', '{"mis":1}'), bandymas.zmogus('b.kitas', '{"mis":3}', false, 'kita'),
  bandymas.zmogus('b.saug', '{}'), bandymas.zmogus('b.gyd', '{}'), bandymas.zmogus('b.log', '{}'), bandymas.zmogus('b.sal', '{}');
do $$ declare x record; i text; begin
  for x in select * from (values ('saug', 'Saugumo karininkas', 'saugumas', 'b.saug'), ('gyd', 'Gydytojas', 'gydytojas', 'b.gyd'), ('log', 'Logistas', 'logistas', 'b.log'), ('sal', 'Šalia', 'logistas', 'b.sal'), ('be', 'Be paskyros', 'gydytojas', null)) v(k, n, r, u) loop
    insert into public.crew (team_id, name, role, user_id) values ('lt-emt', x.n, x.r, bandymas.id(x.u)) returning id into i;
    insert into bandymas.k values (x.k, i);
  end loop; end $$;
select bandymas.kaip('b.adm');
insert into bandymas.k select 'm', public.create_mission('lt-emt', 'misija', 'B misija', 'Šalis', '', current_date, '');
select public.set_mission_lead(bandymas.g('m'), null, bandymas.id('b.vad'));
reset role;
insert into public.team_picks (mission_id, no, crew_id, post, state, by_name) select bandymas.g('m'), 1, bandymas.g(k), r, 'confirmed', 'b' from (values ('saug', 'saugumas'), ('gyd', 'gydytojas'), ('log', 'log_vadovas')) v(k, r);

insert into public.plan_kits values ('lt-emt', '{"base": {"people": 5}}') on conflict (team_id) do update set data = excluded.data;
create function bandymas.p(vardas text, d date default current_date, extra jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object('name', vardas, 'day', d, 'doc', jsonb_build_object('v', 1, 'o', '[]'::jsonb)) || extra $$;
create function bandymas.dabar() returns date language sql security definer as $$ select private.job_day(bandymas.g('m')) $$;
create function bandymas.l() returns jsonb language sql as $$ select public.plan_list(bandymas.g('m')) $$;
create function bandymas.jpg(n integer default 100) returns text language sql as $$ select encode('\xffd8ff'::bytea || convert_to(repeat('x', n), 'UTF8'), 'base64') $$;

-- Kas mato ir kas kuria
select bandymas.kaip('b.kitas'); select bandymas.draudziama('select bandymas.l()', 'mission_not_found', 'kitos komandos žmogus planų nemato');
select bandymas.kaip('b.sal'); select bandymas.draudziama('select bandymas.l()', 'mission_not_found', 'nevykstantis narys nemato');
select bandymas.kaip('b.mato'); select bandymas.lygu(bandymas.l() #>> '{me,see}', 'false', 'stebėtojas vietų nemato');
select bandymas.lygu(bandymas.l() -> 'kit', 'null'::jsonb, 'ir turimų daiktų');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x'))$$, 'plan_denied', 'stebėtojas nekuria');
select bandymas.kaip('b.gyd');
select bandymas.lygu(bandymas.l() #>> '{kit,base,people}', '5', 'narys gauna turimų daiktų sąrašą');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x'))$$, 'plan_denied', 'narys bazės plano nekuria');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'clinic', bandymas.p('x', bandymas.dabar()))$$, 'plan_denied', 'nei klinikos');
select bandymas.kaip('b.log');
insert into bandymas.k select 'baze', public.plan_add(bandymas.g('m'), 'base', bandymas.p('Bazė', bandymas.dabar(), '{"lat":54.9,"lng":23.9}'));
select bandymas.lygu(jsonb_array_length(bandymas.l() -> 'plans'), 1, 'valdymo grupės narys sukuria bazės planą');
select bandymas.lygu(bandymas.l() #>> '{plans,0,draft}', 'true', 'pradžioje tai juodraštis');
select bandymas.draudziama('select count(*) from public.mission_plans', 'permission denied', 'lentelė tiesiogiai neprieinama');
select bandymas.draudziama('select count(*) from public.mission_plan_photos', 'permission denied', 'nuotraukų lentelė tiesiogiai neprieinama');
select bandymas.draudziama('select count(*) from public.plan_kits', 'permission denied', 'daiktų lentelė tiesiogiai neprieinama');

-- Tikrinimas
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p(' '))$$, 'plan_name', 'reikia pavadinimo');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x') - 'day')$$, 'plan_day', 'reikia datos');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x', current_date, '{"lat":91,"lng":0}'))$$, 'plan_spot', 'neteisinga vieta');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x', current_date, '{"lat":1}'))$$, 'plan_spot', 'pusė vietos');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'kita', bandymas.p('x'))$$, 'bad_request', 'nežinoma rūšis');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('x', current_date, jsonb_build_object('doc', jsonb_build_object('a', repeat('x', 300001)))))$$, 'plan_big', 'per didelis planas');

-- Komanda mato tik patvirtintą variantą
select bandymas.kaip('b.gyd'); select bandymas.lygu(jsonb_array_length(bandymas.l() -> 'plans'), 0, 'narys juodraščio nemato');
select bandymas.draudziama($$select public.plan_state(bandymas.g('baze'))$$, 'denied', 'ir jo neatidaro');
select bandymas.draudziama($$select public.plan_act(bandymas.g('baze'), 1, 'confirm')$$, 'plan_denied', 'nei patvirtina');
select bandymas.kaip('b.log');
select bandymas.lygu(public.plan_save(bandymas.g('baze'), 1, bandymas.p('Bazė', bandymas.dabar(), '{"lat":54.9,"lng":23.9,"doc":{"v":2}}')), 2, 'išsaugota, nauja versija');
select bandymas.draudziama($$select public.plan_save(bandymas.g('baze'), 1, bandymas.p('Bazė'))$$, 'conflict', 'senos versijos neperrašo');
select public.plan_act(bandymas.g('baze'), 2, 'confirm');
select bandymas.lygu(bandymas.l() #>> '{plans,0,draft}', 'false', 'patvirtintas planas be pakeitimų');
select bandymas.lygu(public.plan_state(bandymas.g('baze')) ->> 'same', 'true', 'ir atidarius');
select public.plan_save(bandymas.g('baze'), 3, bandymas.p('Bazė nauja', bandymas.dabar(), '{"doc":{"v":3}}'));
select bandymas.kaip('b.gyd');
select bandymas.lygu(bandymas.l() #>> '{plans,0,name}', 'Bazė', 'narys mato patvirtintą, ne taisomą');
select bandymas.lygu(public.plan_state(bandymas.g('baze')) #>> '{doc,v}', '2', 'ir jo turinį');
select bandymas.lygu(public.plan_state(bandymas.g('baze')) ->> 'can', 'false', 'narys nekeičia');
select bandymas.kaip('b.vad');
select public.plan_act(bandymas.g('baze'), 4, 'confirm');
select bandymas.lygu(public.plan_state(bandymas.g('baze'), 1) #>> '{doc,v}', '2', 'ankstesnis variantas liko');
select bandymas.lygu(public.plan_state(bandymas.g('baze'), 1) ->> 'can', 'false', 'jo keisti negalima');
select bandymas.lygu(public.plan_state(bandymas.g('baze')) #>> '{old,0,by}', 'b.log', 'matyti, kas jį tvirtino');
reset role;
select bandymas.draudziama($$delete from public.mission_plan_old$$, 'log_locked', 'ankstesnio varianto neištrina');

-- Tos dienos išvykos vadovas
insert into public.outings (mission_id, state, origin, place, purpose, way, leader_id, leave_at, back_at, made_name)
  values (bandymas.g('m'), 'plan', 'Bazė', 'Kaimas', 'Klinika', 'car', bandymas.g('gyd'), (bandymas.dabar() + time '10:00') at time zone (select tz from public.missions where id = bandymas.g('m')), (bandymas.dabar() + time '16:00') at time zone (select tz from public.missions where id = bandymas.g('m')), 'b');
select bandymas.kaip('b.gyd');
select bandymas.lygu(bandymas.l() #>> '{me,lead_today}', 'true', 'šiandienos išvykos vadovas atpažįstamas');
insert into bandymas.k select 'klin', public.plan_add(bandymas.g('m'), 'clinic', bandymas.p('Klinika', bandymas.dabar()));
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'clinic', bandymas.p('Rytoj', bandymas.dabar() + 1))$$, 'plan_denied', 'kitai dienai jis nekuria');
select bandymas.draudziama($$select public.plan_save(bandymas.g('klin'), 1, bandymas.p('Klinika', bandymas.dabar() + 1))$$, 'plan_denied', 'ir plano į kitą dieną neperkelia');
select bandymas.draudziama($$select public.plan_add(bandymas.g('m'), 'base', bandymas.p('B'))$$, 'plan_denied', 'nei bazės plano');
select public.plan_act(bandymas.g('klin'), 1, 'confirm');
select bandymas.draudziama($$select public.plan_act(bandymas.g('klin'), 2, 'seen')$$, 'denied', 'pats savo plano peržiūrėtu nepažymi');
select bandymas.lygu(public.plan_brief(bandymas.g('m')), '{"n":2,"unseen":null}'::jsonb, 'nario skaičiai');
select bandymas.kaip('b.saug');
select bandymas.lygu(public.plan_brief(bandymas.g('m')) ->> 'unseen', '1', 'valdymo grupė mato, kad klinikos planas neperžiūrėtas');
select public.plan_act(bandymas.g('klin'), 2, 'seen');
select bandymas.lygu(public.plan_state(bandymas.g('klin')) ->> 'seen_by', 'b.saug', 'peržiūrėjo');
select bandymas.draudziama($$select public.plan_act(bandymas.g('klin'), 2, 'seen')$$, 'conflict', 'antrą kartą nereikia');

-- Ženklai
select bandymas.draudziama($$select public.plan_signs(bandymas.g('baze'), 1, '{}')$$, 'denied', 'saugumo karininkas ženklų kiekių nenustato');
select bandymas.kaip('b.gyd'); select bandymas.draudziama($$select public.plan_signs(bandymas.g('klin'), 1, '{}')$$, 'denied', 'narys taip pat');
select bandymas.kaip('b.log'); select bandymas.lygu(public.plan_signs(bandymas.g('klin'), 1, '{"q":{"exit":3}}'), 2, 'logistikos grandies vadovas nustato');
select bandymas.draudziama($$select public.plan_signs(bandymas.g('klin'), 1, '{}')$$, 'conflict', 'pasenusios versijos neperrašo');
select bandymas.kaip('b.gyd'); select bandymas.lygu(public.plan_state(bandymas.g('klin')) #>> '{signs,q,exit}', '3', 'kiekius mato visi');

-- Nuotraukos
select bandymas.draudziama($$select public.plan_photo_add(bandymas.g('klin'), encode('labas', 'base64'))$$, 'bad_photo', 'tik JPG');
select bandymas.draudziama($$select public.plan_photo_add(bandymas.g('klin'), 'ne base64 !')$$, 'bad_photo', 'sugadinta');
select bandymas.draudziama($$select public.plan_photo_add(bandymas.g('klin'), bandymas.jpg(1200000))$$, 'big_photo', 'per didelė');
select bandymas.draudziama($$select public.plan_photo_add(bandymas.g('baze'), bandymas.jpg())$$, 'plan_denied', 'prie svetimo plano neprideda');
insert into bandymas.k select 'foto', public.plan_photo_add(bandymas.g('klin'), bandymas.jpg());
select bandymas.lygu(public.plan_photo(bandymas.g('foto')), translate(bandymas.jpg(), E'\n', ''), 'nuotrauka atiduodama ta pati');
select bandymas.kaip('b.mato'); select bandymas.draudziama($$select public.plan_photo(bandymas.g('foto'))$$, 'denied', 'stebėtojas nuotraukos nemato');
select bandymas.draudziama($$select public.plan_state(bandymas.g('klin'))$$, 'denied', 'nei plano');
select bandymas.kaip('b.gyd'); select public.plan_photo_off(bandymas.g('foto'));
select bandymas.draudziama($$select public.plan_photo(bandymas.g('foto'))$$, 'mission_not_found', 'išimtos neberodo');

-- Archyvas
select bandymas.kaip('b.vad'); select public.plan_act(bandymas.g('klin'), 2, 'archive');
select bandymas.draudziama($$select public.plan_save(bandymas.g('klin'), 3, bandymas.p('x', bandymas.dabar()))$$, 'conflict', 'archyvuoto netaiso');
select bandymas.kaip('b.log'); select bandymas.lygu(jsonb_array_length(bandymas.l() -> 'plans'), 2, 'galintis keisti mato ir archyvą');
select bandymas.kaip('b.vad'); select public.plan_act(bandymas.g('klin'), 3, 'restore');
select bandymas.lygu(public.plan_state(bandymas.g('klin')) ->> 'active', 'true', 'grąžinta iš archyvo');
reset role;
select bandymas.lygu((select count(*)::integer from public.mission_log where mission_id = bandymas.g('m') and detail ? 'plan'), 7, 'sukūrimas, patvirtinimas ir archyvas yra misijos žurnale');
rollback;
