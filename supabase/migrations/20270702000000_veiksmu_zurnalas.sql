-- Vartotojų veiksmų žurnalas: prisijungimai, visų modulių veiksmai vienoje vietoje, vienodas užraktas.
-- Paleidžiama vieną kartą po 20270601000000_personalo_administravimas.sql.
--
-- Taisyklės:
--  * modulių žurnalai lieka savo vietose, čia pridedama tik tai, ko juose nebuvo;
--  * visi žurnalai užrakinti vienodai: įrašo nepakeičia ir neištrina niekas, automatinio trynimo nėra;
--  * slaptažodžiai, neteisingai įvesti vartotojo vardai ir asmens duomenų reikšmės į žurnalą nerašomi;
--  * sistemos administratorius mato kas, kada ir ką darė, bet įrašo pavadinimą – tik turėdamas to modulio teisę;
--  * klaida registruojant prisijungimą niekada nesutrukdo prisijungti.

-- ============ Lentelė ============
-- module tuščias – prisijungimai; item_id – misija; team_id tuščias – bandyta jungtis neegzistuojančiu vardu
create table public.action_log (
  id bigint generated always as identity primary key,
  team_id text references public.teams(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null default '',
  module text references public.modules(id),
  action text not null,
  item_id text,
  detail jsonb not null default '{}'
);
create index action_log_at on public.action_log (at desc);
create index action_log_failed on public.action_log (at) where action = 'login_failed';
create index action_log_code on public.action_log ((detail ->> 'challenge')) where action = 'code_ok';
alter table public.action_log enable row level security;
revoke all on public.action_log from anon, authenticated, service_role;

-- Kas atliko veiksmą, iki šiol čia buvo tik vardas. Senų įrašų reikšmė lieka tuščia.
alter table public.crew_log add column by_user uuid;
alter table public.candidate_log add column by_user uuid;
alter table public.history add column by_user uuid;
alter table public.crew_log alter column by_user set default auth.uid();
alter table public.candidate_log alter column by_user set default auth.uid();
alter table public.history alter column by_user set default auth.uid();

create index audit_log_at on public.audit_log (at desc);
create index mission_log_at on public.mission_log (at desc);
create index clinic_log_at on public.clinic_log (at desc);
create index folder_log_at on public.folder_log (at desc);
create index crew_log_at on public.crew_log (at desc);
create index candidate_log_at on public.candidate_log (at desc);
create index inv_log_at on public.inv_log (at desc);

-- ============ Užraktas ============
create trigger action_log_locked before update or delete on public.action_log for each row execute function private.log_locked();
create trigger action_log_locked_all before truncate on public.action_log for each statement execute function private.log_locked();
create trigger inv_log_locked before update or delete on public.inv_log for each row execute function private.log_locked();
create trigger inv_log_locked_all before truncate on public.inv_log for each statement execute function private.log_locked();
create trigger history_locked before update or delete on public.history for each row execute function private.log_locked();
create trigger history_locked_all before truncate on public.history for each statement execute function private.log_locked();
revoke update, delete, truncate on public.audit_log, public.mission_log, public.clinic_log, public.folder_log, public.crew_log, public.candidate_log, public.inv_log, public.history from service_role;

-- Žurnalai, kurių užrakto nėra arba jis išjungtas. Naujo modulio žurnalą įrašyti čia ir į private.all_log.
create function private.logs_unlocked() returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(n order by n), '{}') from unnest(array['action_log', 'audit_log', 'mission_log', 'clinic_log', 'folder_log', 'crew_log', 'candidate_log', 'inv_log', 'history']) n
  where (select coalesce(bit_or(g.tgtype), 0) & (8 | 16 | 32) from pg_catalog.pg_trigger g
         where g.tgrelid = to_regclass('public.' || n) and g.tgfoid = 'private.log_locked()'::regprocedure and g.tgenabled in ('O', 'A') and g.tgtype & 2 = 2) is distinct from (8 | 16 | 32)
$$;

-- ============ Prisijungimai ============
-- Įrašoma visose komandose, kurioms žmogus priklauso
create function private.note_access(u uuid, act text, d jsonb) returns void language sql security definer set search_path = '' as $$
  insert into public.action_log (team_id, by_user, by_name, action, detail)
  select p.team_id, u, private.name_of(u), act, jsonb_strip_nulls(d) from public.team_people p where p.user_id = u
$$;
create function private.auth_session() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    if tg_op = 'INSERT' then perform private.note_access(new.user_id, 'login', jsonb_build_object('ip', host(new.ip), 'device', left(new.user_agent, 300)));
    else perform private.note_access(old.user_id, 'logout', '{}'); end if;
  exception when others then raise warning 'auth_session: %', sqlerrm;
  end;
  return null;
end $$;
-- Kodas prašomas ir tikrinamas atskirai: prašymas be „code_ok“ reiškia, kad kodas buvo neteisingas arba neįvestas
create function private.auth_code() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform private.note_access((select user_id from auth.mfa_factors where id = new.factor_id), case when tg_op = 'INSERT' then 'code_asked' else 'code_ok' end,
      jsonb_build_object('challenge', new.id, 'ip', host(new.ip_address)));
  exception when others then raise warning 'auth_code: %', sqlerrm;
  end;
  return null;
end $$;
create function private.auth_phone() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform private.note_access(old.user_id, case when tg_op = 'DELETE' then 'phone_off' else 'phone_on' end, '{}');
  exception when others then raise warning 'auth_phone: %', sqlerrm;
  end;
  return null;
end $$;
create function private.auth_password() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform private.note_access(new.id, 'password', '{}');
  exception when others then raise warning 'auth_password: %', sqlerrm;
  end;
  return null;
end $$;
create trigger emt_session after insert or delete on auth.sessions for each row execute function private.auth_session();
create trigger emt_code_asked after insert on auth.mfa_challenges for each row execute function private.auth_code();
create trigger emt_code_ok after update on auth.mfa_challenges for each row when (old.verified_at is null and new.verified_at is not null) execute function private.auth_code();
create trigger emt_phone_on after update on auth.mfa_factors for each row when (old.status <> 'verified' and new.status = 'verified') execute function private.auth_phone();
create trigger emt_phone_off after delete on auth.mfa_factors for each row when (old.status = 'verified') execute function private.auth_phone();
create trigger emt_password after update on auth.users for each row when (old.encrypted_password is distinct from new.encrypted_password) execute function private.auth_password();

-- Neteisingą slaptažodį praneša prisijungimo langas: „Supabase“ jo duomenų bazei neperduoda.
-- Todėl bandymai, aplenkiantys langą, čia nepatenka. Kiekis ribojamas, kad žurnalo nebūtų galima užversti.
create function public.login_failed(p_username text) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid; n integer; most integer; h jsonb := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::jsonb; d jsonb;
begin
  select user_id into u from public.members where username = lower(trim(coalesce(p_username, '')));
  most := case when u is null then 60 else 20 end;
  -- Be šio užrakto daug vienu metu siunčiamų pranešimų ribą viršytų
  perform pg_advisory_xact_lock(859);
  select count(*) into n from public.action_log where action = 'login_failed' and at > now() - interval '1 hour' and by_user is not distinct from u;
  if n >= most then return; end if;
  d := jsonb_build_object('ip', left(coalesce(h ->> 'cf-connecting-ip', trim(split_part(h ->> 'x-forwarded-for', ',', 1))), 60), 'device', left(h ->> 'user-agent', 300), 'limit', case when n = most - 1 then true end);
  if u is null then insert into public.action_log (action, detail) values ('login_failed', jsonb_strip_nulls(d));
  else perform private.note_access(u, 'login_failed', d); end if;
end $$;

-- ============ Veiksmai, kurių modulių žurnaluose nebuvo ============
-- Naudojimas: create trigger … execute function private.trace('<veiksmas>', '<modulis>').
-- Įrašoma, kurie laukai pasikeitė, bet ne jų reikšmės. Sinchronizavimas ir priežiūra (be prisijungusio žmogaus) nerašomi.
create function private.trace() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); mission text; t text; f jsonb;
begin
  -- Apklausos atsakymus, gautus siunčiant pranešimą, jau aprašo misijos žurnalas
  if auth.uid() is null or coalesce(r ->> 'channel', 'ranka') <> 'ranka' then return null; end if;
  if tg_op = 'UPDATE' then
    select jsonb_agg(key order by key) into f from jsonb_each(r) x
    where value is distinct from to_jsonb(old) -> key and key not in ('at', 'by_name', 'changed_at', 'changed_by', 'version', 'channel');
    if f is null then return null; end if;
  end if;
  mission := coalesce(r ->> 'mission_id', (select mission_id from public.trip_items where id = r ->> 'item_id'));
  t := coalesce(r ->> 'team_id', (select team_id from public.module_items where id = mission));
  insert into public.action_log (team_id, by_user, by_name, module, action, item_id, detail)
  values (t, auth.uid(), private.name_of(auth.uid()), tg_argv[1], tg_argv[0], mission, jsonb_strip_nulls(jsonb_build_object('op', lower(tg_op), 'fields', f)));
  return null;
end $$;
create trigger action_traced after insert or update or delete on public.rotation_answers for each row execute function private.trace('answer', 'mis');
create trigger action_traced after insert or update or delete on public.trip_packed for each row execute function private.trace('packed', 'mis');
create trigger action_traced after insert or update or delete on public.stock_checks for each row execute function private.trace('stock', 'mis');
create trigger action_traced after insert or update or delete on public.team_comp for each row execute function private.trace('team_comp', 'mis');
create trigger action_traced after insert or update or delete on public.badge_setup for each row execute function private.trace('badge_setup', 'kom');

-- ============ Visi žurnalai kartu ============
-- area – filtro skiltis lange, ref – misija, projektas, narys ar kandidatas, kurio pavadinimas rodomas tik turint teisę
create view private.all_log as
  select team_id, at, 'action' src, id, coalesce(module, 'login') area, by_user, by_name, action, item_id ref, detail, null::text target from public.action_log a
    where not (action = 'code_asked' and exists (select 1 from public.action_log k where k.action = 'code_ok' and k.detail ->> 'challenge' = a.detail ->> 'challenge'))
  union all select team_id, at, 'audit', id, 'teises', by_user, by_name, action, null, detail || jsonb_strip_nulls(jsonb_build_object('module', module)), target_name from public.audit_log
  union all select i.team_id, l.at, 'mission', l.id, 'mis', l.by_user, l.by_name, l.action, l.mission_id, l.detail, null from public.mission_log l join public.module_items i on i.id = l.mission_id
  union all select i.team_id, l.at, 'folder', l.id, 'mis', l.by_user, l.by_name, l.action, l.mission_id, l.detail, null from public.folder_log l join public.module_items i on i.id = l.mission_id
  union all select i.team_id, l.at, 'clinic', l.id, 'klin', l.by_user, l.by_name, l.action, l.mission_id, l.detail, null from public.clinic_log l join public.module_items i on i.id = l.mission_id
  union all select c.team_id, l.at, 'crew', l.id, 'kom', l.by_user, l.by_name, l.action, l.crew_id, l.detail, null from public.crew_log l join public.crew c on c.id = l.crew_id
  union all select c.team_id, l.at, 'candidate', l.id, 'atr', l.by_user, l.by_name, l.action, l.candidate_id, l.detail, null from public.candidate_log l join public.candidates c on c.id = l.candidate_id
  union all select team_id, at, 'inv', id, 'inv', by_user, by_name, action, coalesce(ship_id, box_id), detail, null from public.inv_log
  union all select i.team_id, l.at, 'history', l.id, 'proj', l.by_user, l.by_name, l.coll || '_' || l.action, l.project_id, '{}', null from public.history l join public.module_items i on i.id = l.project_id;
revoke all on private.all_log from public, anon, authenticated, service_role;

create function private.audit_rows(p_team text, p_area text, p_who text, p_from date, p_to date, p_before jsonb, p_limit integer) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('at', q.at, 'src', q.src, 'id', q.id, 'area', q.area, 'by', q.by_name, 'action', q.action, 'target', q.target,
      -- Kitų modulių žurnalų reikšmės lieka tuose moduliuose, čia tik pakeistos dalies pavadinimas
      'detail', case when q.src in ('action', 'audit') then q.detail - 'challenge' else '{}' end,
      'part', case when q.src in ('mission', 'crew') and q.action = 'edited' then (select jsonb_agg(k order by k) from jsonb_object_keys(q.detail) k) end,
      'about', case
        when q.src in ('mission', 'folder', 'clinic', 'history') or (q.src = 'action' and q.ref is not null) then (select i.name from public.module_items i where i.id = q.ref and private.item_level(i.id) >= 1)
        when q.src = 'crew' then (select c.name from public.crew c where c.id = q.ref and private.my_level(p_team, 'kom') >= 1)
        when q.src = 'candidate' then (select c.name from public.candidates c where c.id = q.ref and private.my_level(p_team, 'atr') >= 1)
        when q.src = 'inv' and private.my_level(p_team, 'inv') >= 1 then coalesce((select s.name from public.inv_ships s where s.id = q.ref), (select b.code from public.inv_boxes b where b.id = q.ref)) end
    ) order by q.at desc, q.src desc, q.id desc), '[]')
  from (
    select * from private.all_log l
    where (l.team_id = p_team or (l.team_id is null and l.action = 'login_failed'))
      and (p_area is null or l.area = p_area)
      and (coalesce(trim(p_who), '') = '' or strpos(lower(l.by_name || ' ' || coalesce(l.target, '')), lower(trim(p_who))) > 0)
      -- Dienos – Lietuvos laiku
      and (p_from is null or l.at >= p_from::timestamp at time zone 'Europe/Vilnius')
      and (p_to is null or l.at < (p_to + 1)::timestamp at time zone 'Europe/Vilnius')
      and (p_before is null or (l.at, l.src, l.id) < ((p_before ->> 'at')::timestamptz, p_before ->> 'src', (p_before ->> 'id')::bigint))
    order by l.at desc, l.src desc, l.id desc limit p_limit
  ) q
$$;
-- p_before – paskutinis jau rodomas įrašas { at, src, id }
create function public.audit_list(p_team text, p_area text, p_who text, p_from date, p_to date, p_before jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return jsonb_build_object('rows', private.audit_rows(p_team, p_area, p_who, p_from, p_to, p_before, 100), 'unlocked', private.logs_unlocked());
end $$;
-- Kopija failui. Pats atsisiuntimas taip pat registruojamas.
create function public.audit_export(p_team text, p_area text, p_who text, p_from date, p_to date, p_before jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r jsonb;
begin
  perform private.need(private.is_sys(p_team), 'denied');
  r := private.audit_rows(p_team, p_area, p_who, p_from, p_to, p_before, 5000);
  if p_before is null then
    insert into public.action_log (team_id, by_user, by_name, action, detail)
    values (p_team, auth.uid(), private.name_of(auth.uid()), 'log_export', jsonb_strip_nulls(jsonb_build_object('from', p_from, 'to', p_to)));
  end if;
  return r;
end $$;

revoke execute on function private.logs_unlocked(), private.note_access(uuid, text, jsonb), private.auth_session(), private.auth_code(), private.auth_phone(), private.auth_password(), private.trace(),
  private.audit_rows(text, text, text, date, date, jsonb, integer),
  public.login_failed(text), public.audit_list(text, text, text, date, date, jsonb), public.audit_export(text, text, text, date, date, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.audit_list(text, text, text, date, date, jsonb), public.audit_export(text, text, text, date, date, jsonb) to authenticated;
grant execute on function public.login_failed(text) to anon, authenticated;
