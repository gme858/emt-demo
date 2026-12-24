-- LEMTIS prisijungimas ir teisės: komandos, modulių teisės, administratoriai, žurnalas, pranešimai.
-- Paleidžiama vieną kartą po setup.sql. Esamos paskyros ir jų teisės perkeliamos.
--
-- Taisyklės:
--  * kiekvienas įrašas priklauso vienai komandai, teisės galioja tik komandos viduje;
--  * teisės lygis modulyje: 0 nemato, 1 mato, 2 keičia, 3 administruoja; konkrečiam projektui ar sandėliui gali būti išimtis (0–2);
--  * sistemos administratorius tvarko žmones ir teises, bet modulių turinio savaime nemato;
--  * administratoriams privalomas kodas iš telefono: be jo duomenų bazė neleidžia nieko;
--  * teisės keičiamos tik šio failo funkcijomis, kiekvienas pakeitimas įrašomas į žurnalą.

create schema private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- ============ Lentelės ============
create table public.teams (
  id text primary key default gen_random_uuid()::text,
  name text not null,
  lang text not null default 'lt',
  created_at timestamptz not null default now()
);
create table public.modules (id text primary key, sort smallint not null);
create table public.module_items (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  module text not null references public.modules(id),
  name text not null,
  sort integer not null default 0
);
create index module_items_team on public.module_items (team_id);
create table public.team_people (
  team_id text not null references public.teams(id),
  user_id uuid not null references public.members(user_id) on delete cascade,
  sys boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (team_id, user_id)
);
create index team_people_user on public.team_people (user_id);
create table public.rights (
  team_id text not null,
  user_id uuid not null,
  module text not null references public.modules(id),
  level smallint not null check (level between 1 and 3),
  primary key (team_id, user_id, module),
  foreign key (team_id, user_id) references public.team_people(team_id, user_id) on delete cascade
);
create index rights_user on public.rights (user_id);
create table public.item_rights (
  team_id text not null,
  user_id uuid not null,
  item_id text not null references public.module_items(id) on delete cascade,
  level smallint not null check (level between 0 and 2),
  primary key (user_id, item_id),
  foreign key (team_id, user_id) references public.team_people(team_id, user_id) on delete cascade
);
create index item_rights_item on public.item_rights (item_id);
create index item_rights_person on public.item_rights (team_id, user_id);

-- Vardai saugomi tekstu, kad žurnalas liktų suprantamas ir ištrynus paskyrą
create table public.audit_log (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  target uuid,
  target_name text not null,
  action text not null,
  module text,
  detail jsonb not null default '{}'
);
create index audit_log_team on public.audit_log (team_id, id desc);

create table public.notices (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.members(user_id) on delete cascade,
  log_id bigint not null references public.audit_log(id),
  read_at timestamptz
);
create index notices_user on public.notices (user_id, id desc);
create index notices_log on public.notices (log_id);

alter table public.members add column org text not null default '';

-- ============ Pradiniai duomenys ir esamų paskyrų perkėlimas ============
insert into public.teams (id, name) values ('lt-emt', 'Lietuvos EMT komanda');
insert into public.modules values ('proj', 1), ('inv', 2), ('kom', 3), ('mis', 4), ('rys', 5);
insert into public.module_items (id, team_id, module, name) values ('lt-nor', 'lt-emt', 'proj', 'LT–NOR projektas');

insert into public.team_people (team_id, user_id, sys, active, created_at)
  select 'lt-emt', user_id, role = 'admin', role <> 'pending', created_at from public.members;
insert into public.rights (team_id, user_id, module, level)
  select 'lt-emt', user_id, 'proj', case role when 'admin' then 3 when 'editor' then 2 else 1 end from public.members where role <> 'pending';

-- Biudžeto įrašai priklauso projektui, o projektas – komandai
alter table public.records add column project_id text not null default 'lt-nor' references public.module_items(id);
alter table public.history add column project_id text not null default 'lt-nor' references public.module_items(id);
create index records_project on public.records (project_id);
create index history_project on public.history (project_id);

-- ============ Kas ką gali ============
-- Administratorius bet kurioje komandoje. Vėliau čia prisidės misijų vadovai.
create function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and r.level = 3)
$$;
-- Bendri vartai: savo slaptažodis susikurtas, o administratorius įvedė kodą iš telefono
create function private.gate() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.members where user_id = auth.uid() and not must_change)
     and (coalesce(auth.jwt() ->> 'aal', '') = 'aal2' or not private.strong(auth.uid()))
$$;
create function private.my_teams() returns setof text language sql stable security definer set search_path = '' as $$
  select team_id from public.team_people where user_id = auth.uid() and active and private.gate()
$$;
create function private.is_sys(t text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where team_id = t and user_id = auth.uid() and active and sys) and private.gate()
$$;
create function private.my_level(t text, m text) returns smallint language sql stable security definer set search_path = '' as $$
  select coalesce((select r.level from public.rights r where r.team_id = t and r.user_id = auth.uid() and r.module = m
                     and t in (select private.my_teams())), 0::smallint)
$$;
create function private.item_level(i text) returns smallint language sql stable security definer set search_path = '' as $$
  select coalesce((
    select case when private.my_level(x.team_id, x.module) = 3 then 3::smallint
                else coalesce((select e.level from public.item_rights e where e.item_id = x.id and e.user_id = auth.uid()), private.my_level(x.team_id, x.module)) end
    from public.module_items x where x.id = i and x.team_id in (select private.my_teams())), 0::smallint)
$$;
-- Projektai ar sandėliai, kuriuose prisijungęs žmogus turi bent tokį lygį
create function private.my_items(m text, need integer) returns setof text language sql stable security definer set search_path = '' as $$
  select id from public.module_items where module = m and private.item_level(id) >= need
$$;
-- Moduliai, kurių teises žmogus gali skirstyti
create function private.can_grant(t text, m text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_sys(t) or private.my_level(t, m) = 3
$$;
create function private.is_admin(t text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_sys(t) or exists (select 1 from public.rights r where r.team_id = t and r.user_id = auth.uid() and r.level = 3 and t in (select private.my_teams()))
$$;
create function private.admin_teams() returns setof text language sql stable security definer set search_path = '' as $$
  select t from private.my_teams() t where private.is_admin(t)
$$;
create function private.my_people() returns setof uuid language sql stable security definer set search_path = '' as $$
  select user_id from public.team_people where team_id in (select private.admin_teams())
$$;

-- ============ Žurnalas ============
create function private.name_of(u uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select coalesce(nullif(name, ''), username) from public.members where user_id = u), '')
$$;
create function private.log(t text, who uuid, u uuid, act text, m text, d jsonb, uname text default null) returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint;
begin
  insert into public.audit_log (team_id, by_user, by_name, target, target_name, action, module, detail)
  values (t, who, private.name_of(who), u, coalesce(uname, private.name_of(u)), act, m, d) returning id into n;
  -- Pakeitus savo paties teises, praneša kitiems sistemos administratoriams
  if who = u and act in ('right', 'item_right') then
    insert into public.notices (user_id, log_id)
    select user_id, n from public.team_people where team_id = t and sys and active and user_id <> who;
  end if;
  return n;
end $$;
create function private.log_locked() returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'log_locked'; end $$;
create trigger audit_locked before update or delete on public.audit_log for each row execute function private.log_locked();
create trigger audit_locked_all before truncate on public.audit_log for each statement execute function private.log_locked();

-- ============ Teisių keitimas ============
create function private.need(ok boolean, code text) returns void language plpgsql set search_path = '' as $$
begin if ok is not true then raise exception '%', code; end if; end $$;
-- Eilutė užrakinama, kad du administratoriai vienu metu nepadarytų prieštaringų pakeitimų
create function private.person(t text, u uuid) returns public.team_people language plpgsql security definer set search_path = '' as $$
declare p public.team_people;
begin
  perform pg_advisory_xact_lock(858);
  select * into p from public.team_people where team_id = t and user_id = u for update;
  perform private.need(p.user_id is not null, 'not_found');
  return p;
end $$;

create function public.set_right(p_team text, p_user uuid, p_module text, p_level integer) returns void
language plpgsql security definer set search_path = '' as $$
declare old integer;
begin
  perform private.need(private.can_grant(p_team, p_module), 'denied');
  perform private.need(p_level between 0 and 3 and exists (select 1 from public.modules where id = p_module), 'bad_request');
  perform private.person(p_team, p_user);
  select level into old from public.rights where team_id = p_team and user_id = p_user and module = p_module;
  old := coalesce(old, 0);
  if old = p_level then return; end if;
  -- Modulio administratorių skiria ir atšaukia tik sistemos administratorius
  perform private.need(private.is_sys(p_team) or (old < 3 and p_level < 3), 'denied');
  if p_level = 0 then
    delete from public.rights where team_id = p_team and user_id = p_user and module = p_module;
  else
    insert into public.rights values (p_team, p_user, p_module, p_level)
    on conflict (team_id, user_id, module) do update set level = excluded.level;
  end if;
  perform private.log(p_team, auth.uid(), p_user, 'right', p_module, jsonb_build_object('from', old, 'to', p_level));
end $$;

-- p_level null: išimties nebelieka, galioja viso modulio teisė
create function public.set_item_right(p_item text, p_user uuid, p_level integer) returns void
language plpgsql security definer set search_path = '' as $$
declare i public.module_items; old integer;
begin
  select * into i from public.module_items where id = p_item;
  perform private.need(private.can_grant(i.team_id, i.module), 'denied');
  perform private.need(p_level is null or p_level between 0 and 2, 'bad_request');
  perform private.person(i.team_id, p_user);
  perform private.need(not exists (select 1 from public.rights where team_id = i.team_id and user_id = p_user and module = i.module and level = 3), 'is_module_admin');
  select level into old from public.item_rights where item_id = p_item and user_id = p_user;
  if old is not distinct from p_level then return; end if;
  if p_level is null then
    delete from public.item_rights where item_id = p_item and user_id = p_user;
  else
    insert into public.item_rights values (i.team_id, p_user, p_item, p_level)
    on conflict (user_id, item_id) do update set level = excluded.level;
  end if;
  perform private.log(i.team_id, auth.uid(), p_user, 'item_right', i.module, jsonb_build_object('item', i.name, 'from', old, 'to', p_level));
end $$;

-- Atimant teises turi likti bent du veikiantys sistemos administratoriai
create function private.two_left(t text, u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select count(*) >= 2 from public.team_people where team_id = t and sys and active and user_id <> u
$$;
create function public.set_sys(p_team text, p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.team_people;
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform private.need(p_on is not null, 'bad_request');
  p := private.person(p_team, p_user);
  perform private.need(p_user <> auth.uid(), 'self');
  if p.sys = p_on then return; end if;
  perform private.need(p.active or not p_on, 'inactive');
  perform private.need(p_on or not p.active or private.two_left(p_team, p_user), 'two_admins');
  update public.team_people set sys = p_on where team_id = p_team and user_id = p_user;
  perform private.log(p_team, auth.uid(), p_user, 'sys', null, jsonb_build_object('to', p_on));
end $$;

create function public.set_active(p_team text, p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.team_people;
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform private.need(p_on is not null, 'bad_request');
  p := private.person(p_team, p_user);
  perform private.need(p_user <> auth.uid(), 'self');
  if p.active = p_on then return; end if;
  perform private.need(p_on or not p.sys or private.two_left(p_team, p_user), 'two_admins');
  update public.team_people set active = p_on where team_id = p_team and user_id = p_user;
  perform private.log(p_team, auth.uid(), p_user, 'active', null, jsonb_build_object('to', p_on));
end $$;

create function public.set_person(p_team text, p_user uuid, p_name text, p_org text) returns void
language plpgsql security definer set search_path = '' as $$
declare o public.members; n text := left(trim(coalesce(p_name, '')), 100); g text := left(trim(coalesce(p_org, '')), 120);
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform private.need(n <> '', 'bad_name');
  perform private.person(p_team, p_user);
  select * into o from public.members where user_id = p_user;
  if o.name = n and o.org = g then return; end if;
  update public.members set name = n, org = g where user_id = p_user;
  perform private.log(p_team, auth.uid(), p_user, 'person', null,
    jsonb_build_object('name_from', o.name, 'name_to', n, 'org_from', o.org, 'org_to', g));
end $$;

create function public.notice_read(p_id bigint) returns void language sql security definer set search_path = '' as $$
  update public.notices set read_at = now() where id = p_id and user_id = auth.uid() and read_at is null and private.gate()
$$;

-- ============ Ką mato prisijungęs žmogus ============
-- Kol neįvykdyti vartai (savo slaptažodis, kodas iš telefono), grąžina tik tai, ko dar trūksta.
create function public.my_access() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'user_id', m.user_id, 'username', m.username, 'name', coalesce(nullif(m.name, ''), m.username), 'org', m.org,
    'must_change', m.must_change,
    'need_code', private.strong(m.user_id) and coalesce(auth.jwt() ->> 'aal', '') <> 'aal2',
    'teams', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'name', t.name, 'lang', t.lang, 'sys', p.sys,
        'levels', (select jsonb_object_agg(x.id, private.my_level(t.id, x.id)) from public.modules x),
        'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'module', i.module, 'name', i.name, 'level', private.item_level(i.id)) order by i.sort, i.name)
                           from public.module_items i where i.team_id = t.id and private.item_level(i.id) > 0), '[]')
      ) order by t.created_at)
      from public.team_people p join public.teams t on t.id = p.team_id
      where p.user_id = m.user_id and t.id in (select private.my_teams())), '[]'))
  from public.members m where m.user_id = auth.uid()
$$;

-- ============ Paskyros (kviečia tik serverio funkcija „team“) ============
create function public.am_sys(p_team text) returns boolean language sql stable security definer set search_path = '' as $$ select private.is_sys(p_team) $$;
-- Vardas perduodamas, nes ištrinta paskyra jo nebeturi
create function public.log_account(p_team text, p_by uuid, p_user uuid, p_name text, p_action text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(p_action in ('password_reset', 'code_reset', 'account_deleted'), 'bad_request');
  perform private.log(p_team, p_by, p_user, p_action, null, '{}', p_name);
end $$;

alter table public.invites
  add column team_id text not null default 'lt-emt' references public.teams(id),
  add column org text not null default '',
  add column sys boolean not null default false,
  add column by_user uuid;
create index invites_team on public.invites (team_id);

create or replace function public.on_new_user() returns trigger language plpgsql security definer set search_path = '' as $$
declare i public.invites;
begin
  delete from public.invites where username || '@emt.invalid' = lower(new.email) returning * into i;
  if i.username is null then raise exception 'not_invited'; end if;
  insert into public.members (user_id, username, name, org, must_change) values (new.id, i.username, i.name, i.org, i.must_change);
  insert into public.team_people (team_id, user_id, sys) values (i.team_id, new.id, i.sys);
  perform private.log(i.team_id, coalesce(i.by_user, new.id), new.id, 'account_created', null, jsonb_build_object('sys', i.sys));
  return new;
end $$;

-- ============ Biudžeto įrašai pagal naujas teises ============
create or replace function public.stamp_record() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    new.coll := old.coll; new.id := old.id; new.project_id := old.project_id; new.version := old.version + 1;
  else
    new.version := 1;
  end if;
  new.updated_at := now();
  new.updated_by := private.name_of(auth.uid());
  return new;
end $$;
create or replace function public.log_record() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.data = new.data then return null; end if;
  insert into public.history (project_id, coll, doc_id, action, old, new, by_name)
  values (case when tg_op = 'DELETE' then old.project_id else new.project_id end,
          case when tg_op = 'DELETE' then old.coll else new.coll end,
          case when tg_op = 'DELETE' then old.id else new.id end, lower(tg_op),
          case when tg_op <> 'INSERT' then old.data end,
          case when tg_op <> 'DELETE' then new.data end, private.name_of(auth.uid()));
  return null;
end $$;

drop policy "mato save arba administratorius" on public.members;
drop policy "teises keicia administratorius" on public.members;
drop policy "mato komanda" on public.records;
drop policy "prideda redaktoriai" on public.records;
drop policy "keicia redaktoriai" on public.records;
drop policy "trina redaktoriai" on public.records;
drop policy "istorija mato komanda" on public.history;
drop trigger emt_keep_admin on public.members;
drop function public.keep_admin();
drop function public.my_role();
drop function public.my_name();
alter table public.members drop column role;
alter table public.invites drop column role;

create policy "mato, kas mato projekta" on public.records for select to authenticated using (project_id in (select private.my_items('proj', 1)));
create policy "prideda, kas keicia projekta" on public.records for insert to authenticated with check (project_id in (select private.my_items('proj', 2)));
create policy "keicia, kas keicia projekta" on public.records for update to authenticated
  using (project_id in (select private.my_items('proj', 2))) with check (project_id in (select private.my_items('proj', 2)));
create policy "trina, kas keicia projekta" on public.records for delete to authenticated using (project_id in (select private.my_items('proj', 2)));
create policy "istorija mato, kas mato projekta" on public.history for select to authenticated using (project_id in (select private.my_items('proj', 1)));

-- ============ Kas mato teises ============
alter table public.teams enable row level security;
alter table public.modules enable row level security;
alter table public.module_items enable row level security;
alter table public.team_people enable row level security;
alter table public.rights enable row level security;
alter table public.item_rights enable row level security;
alter table public.audit_log enable row level security;
alter table public.notices enable row level security;

create policy "save ir savo komandos zmones" on public.members for select to authenticated
  using (user_id = (select auth.uid()) or user_id in (select private.my_people()));
create policy "savo komandos" on public.teams for select to authenticated using (id in (select private.my_teams()));
create policy "visi prisijunge" on public.modules for select to authenticated using (true);
create policy "administratoriai mato savo moduliu dalis" on public.module_items for select to authenticated using (private.can_grant(team_id, module));
create policy "administratoriai mato zmones" on public.team_people for select to authenticated using (team_id in (select private.admin_teams()));
create policy "administratoriai mato savo moduliu teises" on public.rights for select to authenticated using (private.can_grant(team_id, module));
create policy "administratoriai mato savo moduliu isimtis" on public.item_rights for select to authenticated
  using (item_id in (select id from public.module_items));
create policy "administratoriai mato zurnala" on public.audit_log for select to authenticated
  using (private.is_sys(team_id) or (module is not null and private.my_level(team_id, module) = 3)
         or id in (select log_id from public.notices));
create policy "savo pranesimai" on public.notices for select to authenticated using (user_id = (select auth.uid()) and (select private.gate()));

revoke all on public.teams, public.modules, public.module_items, public.team_people, public.rights, public.item_rights, public.audit_log, public.notices from anon, authenticated;
revoke all on public.members from authenticated;
grant select on public.members, public.teams, public.modules, public.module_items, public.team_people, public.rights, public.item_rights, public.audit_log, public.notices to authenticated;
grant select on public.team_people to service_role;
revoke update, delete, truncate on public.audit_log from service_role;

revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on function public.password_changed(), public.my_access(), public.am_sys(text), public.set_right(text, uuid, text, integer),
  public.set_item_right(text, uuid, integer), public.set_sys(text, uuid, boolean), public.set_active(text, uuid, boolean),
  public.set_person(text, uuid, text, text), public.notice_read(bigint) to authenticated;
grant execute on function public.log_account(text, uuid, uuid, text, text) to service_role;
-- Šias funkcijas naudoja lentelių prieigos taisyklės; schema „private“ per internetą nepasiekiama
grant execute on function private.gate(), private.my_teams(), private.is_sys(text), private.my_level(text, text), private.my_items(text, integer),
  private.can_grant(text, text), private.admin_teams(), private.my_people() to authenticated;
