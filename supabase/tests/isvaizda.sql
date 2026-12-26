-- Išvaizdos bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/isvaizda.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
insert into public.teams (id, name) values ('i1', 'Bandymų komanda'), ('i2', 'Kita komanda');
select bandymas.zmogus('i.sys', '{}', true, 'i1'), bandymas.zmogus('i.modulis', '{"mis":3,"kom":3}', false, 'i1'), bandymas.zmogus('i.narys', '{}', false, 'i1'), bandymas.zmogus('i.kitas', '{}', true, 'i2');

-- 1. Be įrašo – neutrali išvaizda
select bandymas.kaip('i.narys');
select bandymas.lygu(public.my_look('i1'), '{"theme": null, "look": null}'::jsonb, 'be iraso isvaizda neutrali');
select bandymas.draudziama($$select public.my_look('i2')$$, 'denied', 'kitos komandos isvaizdos negauna');

-- 2. Keičia tik sistemos administratorius su kodu
select bandymas.draudziama($$select public.save_look('i1', 0, '{"brand":"#112233"}')$$, 'denied', 'narys nekeicia');
select bandymas.kaip('i.modulis');
select bandymas.draudziama($$select public.save_look('i1', 0, '{"brand":"#112233"}')$$, 'denied', 'modulio administratorius nekeicia');
select bandymas.kaip('i.kitas');
select bandymas.draudziama($$select public.save_look('i1', 0, '{"brand":"#112233"}')$$, 'denied', 'kitos komandos administratorius nekeicia');
select bandymas.kaip('i.sys', false);
select bandymas.draudziama($$select public.save_look('i1', 0, '{"brand":"#112233"}')$$, 'denied', 'be telefono kodo nekeicia');
select bandymas.kaip('i.sys');
select bandymas.lygu(public.save_look('i1', 0, '{"brand":"#0B57D0","bar":null,"logo":"iVBORw0KGgoAAAANSUhEUg=="}') #>> '{look,brand}', '#0b57d0', 'spalva issaugota mazosiomis');
select bandymas.lygu(public.my_look('i1') #>> '{look,logo}', 'iVBORw0KGgoAAAANSUhEUg==', 'logotipas issaugotas');
select bandymas.lygu(public.my_look('i1', 1) -> 'look', '{"same": true}'::jsonb, 'ta pati versija is naujo nesiunciama');

-- 3. Netinkami duomenys ir vienu metu daromi pakeitimai
select bandymas.draudziama($$select public.save_look('i1', 0, '{"brand":"#000000"}')$$, 'conflict', 'senos versijos neperraso');
select bandymas.draudziama($$select public.save_look('i1', 1, '{"brand":"red;}"}')$$, 'bad_look', 'ne spalva netinka');
select bandymas.draudziama($$select public.save_look('i1', 1, '{"logo":"PHN2ZyBvbmxvYWQ9"}')$$, 'bad_look', 'ne PNG netinka');
select bandymas.draudziama($$select public.save_look('i1', 1, jsonb_build_object('logo', 'iVBORw0KGgo' || repeat('A', 400000)))$$, 'bad_look', 'per didelis logotipas netinka');
select bandymas.lygu(public.save_look('i1', 1, '{"brand":"#0b57d0","bar":"#ffcc00"}') #>> '{look,logo}', 'iVBORw0KGgoAAAANSUhEUg==', 'keiciant spalvas logotipas lieka');
select bandymas.lygu((public.save_look('i1', 2, '{"brand":"#0b57d0","bar":"#ffcc00"}') #>> '{look,version}')::int, 2, 'niekam nepasikeitus versija ta pati');
select bandymas.lygu(public.save_look('i1', 2, '{"logo":null}') -> 'look', '{"brand": null, "bar": null, "logo": null, "plate": true, "version": 3}'::jsonb, 'grazinta neutrali');

-- 4. Tema tik sau
select bandymas.kaip('i.narys');
select public.save_theme('dark');
select bandymas.lygu(public.my_look('i1') ->> 'theme', 'dark', 'tema issaugota');
select bandymas.draudziama($$select public.save_theme('juoda')$$, 'bad_request', 'nezinoma tema netinka');
select bandymas.draudziama($$select public.save_theme(null)$$, 'bad_request', 'tuscia tema netinka');
select bandymas.draudziama($$select * from public.team_look$$, 'permission denied', 'lentele tiesiogiai neskaitoma');
select bandymas.kaip('i.sys');
select bandymas.lygu(public.my_look('i1') ->> 'theme', null::text, 'kito zmogaus tema nepasikeite');

-- 5. Žurnalas
reset role;
select bandymas.lygu((select string_agg(detail ->> 'parts', ' ' order by id) from public.audit_log where team_id = 'i1' and action = 'look'), '["colors", "logo"] ["colors"] ["colors", "logo"]', 'pakeitimai irasyti i zurnala');
rollback;
