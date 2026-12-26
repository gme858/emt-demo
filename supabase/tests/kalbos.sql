-- Kalbų bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/kalbos.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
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
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end, 'amr', case when kodas then json_build_array(json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)) end)::text, true);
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
insert into public.teams (id, name) values ('k1', 'Bandymų komanda'), ('k2', 'Kita komanda');
select bandymas.zmogus('k.sys', '{}', true, 'k1'), bandymas.zmogus('k.modulis', '{"mis":3,"kom":3}', false, 'k1'), bandymas.zmogus('k.narys', '{}', false, 'k1'), bandymas.zmogus('k.kitas', '{}', true, 'k2');

-- 1. Asmens kalba
select bandymas.kaip('k.narys');
select bandymas.lygu((select (public.my_access() -> 'lang') = 'null'), true, 'nepasirinkus savos kalbos ji tuscia');
select bandymas.lygu(public.my_access() -> 'teams' -> 0 ->> 'lang', 'lt', 'nauja aplinka lietuviska');
select public.save_lang('de');
select bandymas.lygu(public.my_access() ->> 'lang', 'de', 'zmogus pasirinko savo kalba');
select bandymas.lygu(public.my_look('k1') ->> 'theme', 'light', 'pasirinkus kalba tema lieka sviesi');
select public.save_theme('dark');
select bandymas.lygu(public.my_access() ->> 'lang', 'de', 'pakeitus tema kalba lieka');
select public.save_lang('en');
select bandymas.lygu(public.my_look('k1') ->> 'theme', 'dark', 'pakeitus kalba tema lieka');
select bandymas.draudziama($$select public.save_lang('fr')$$, 'bad_request', 'nezinoma kalba nepriimama');
select bandymas.draudziama($$select public.save_team_lang('k1', 'en')$$, 'denied', 'narys aplinkos kalbos nekeicia');
select public.save_lang(null);
select bandymas.lygu((select (public.my_access() -> 'lang') = 'null'), true, 'galima grizti prie aplinkos kalbos');
select bandymas.kaip('k.modulis');
select bandymas.draudziama($$select public.save_team_lang('k1', 'en')$$, 'denied', 'modulio administratorius aplinkos kalbos nekeicia');
select bandymas.kaip('k.kitas');
select bandymas.draudziama($$select public.save_team_lang('k1', 'en')$$, 'denied', 'kitos komandos administratorius nekeicia');

-- 2. Aplinkos kalba
select bandymas.kaip('k.sys');
select bandymas.draudziama($$select public.save_team_lang('k1', null)$$, 'bad_request', 'aplinka kalba turi tureti');
select public.save_team_lang('k1', 'en');
select public.save_team_lang('k1', 'en');
select bandymas.lygu(public.my_access() -> 'teams' -> 0 ->> 'lang', 'en', 'administratorius pakeite aplinkos kalba');
reset role;
select bandymas.lygu((select array_agg(detail) from public.audit_log where team_id = 'k1' and action = 'lang'), array['{"from": "lt", "to": "en"}'::jsonb], 'pakeitimas irasytas i zurnala viena karta');
select bandymas.lygu((select lang from public.teams where id = 'k2'), 'lt', 'kita aplinka nepasikeite');

-- 3. Platformos administratorius
insert into public.platform_admins (user_id) values (bandymas.id('k.kitas'));
select bandymas.kaip('k.kitas');
select public.save_team_lang('k1', 'de');
select bandymas.lygu((select x ->> 'lang' from jsonb_array_elements(public.env_list()) x where x ->> 'id' = 'k1'), 'de', 'platformos administratorius mato ir keicia aplinkos kalba');
select bandymas.draudziama($$select public.env_create('Vokieciu komanda', 'DEMT', null, null, '{}', 'fr')$$, 'bad_request', 'aplinka su nezinoma kalba nekuriama');
select set_config('bandymas.t', public.env_create('Vokieciu komanda', 'DEMT', null, null, '{"country": "Deutschland"}', 'de'), true);
reset role;
select bandymas.lygu((select lang from public.teams where id = current_setting('bandymas.t')), 'de', 'aplinka sukurta su kalba');
insert into public.team_envs (team_id, state) values ('k1', 'frozen') on conflict (team_id) do update set state = 'frozen';
select bandymas.kaip('k.sys');
select bandymas.draudziama($$select public.save_team_lang('k1', 'lt')$$, 'team_frozen', 'uzsaldytos aplinkos kalbos jos administratorius nekeicia');
select public.save_lang('lt');
select bandymas.lygu(public.my_access() ->> 'lang', 'lt', 'savo kalba keiciama ir uzsaldytoje aplinkoje');
rollback;
