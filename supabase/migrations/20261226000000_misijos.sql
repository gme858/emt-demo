-- Misijų modulio pagrindas: misija arba pratybos, dabartinis etapas ir žurnalas.
-- Paleidžiama vieną kartą po 20261225000000_prisijungimas_ir_teises.sql.
--
-- Taisyklės:
--  * misija yra modulio „mis“ dalis (module_items), todėl teisės ir išimtys veikia taip pat kaip projektams;
--  * misiją sukuria modulio administratorius, duomenis ir etapą keičia tie, kas gali keisti tą misiją;
--  * rūšis (misija ar pratybos) parenkama kuriant ir vėliau nekeičiama;
--  * viskas keičiama tik šio failo funkcijomis, kiekvienas pakeitimas įrašomas į misijos žurnalą.

-- Etapų eilė. Pavadinimai yra tekstai.js, kad veiktų kelios kalbos
create table public.mission_stages (id text primary key, sort smallint not null unique);
insert into public.mission_stages values
  ('pranesimas', 1), ('mobilizacija', 2), ('vykimas', 3), ('atvykimas', 4), ('veikla', 5), ('perdavimas', 6), ('grizimas', 7), ('po', 8);

create table public.missions (
  id text primary key references public.module_items(id),
  kind text not null check (kind in ('misija', 'pratybos')),
  country text not null check (country <> '' and length(country) <= 100),
  place text not null default '' check (length(place) <= 200),
  notified_on date not null,
  situation text not null default '' check (length(situation) <= 4000),
  stage text not null default 'pranesimas' references public.mission_stages(id),
  version integer not null default 1,
  created_at timestamptz not null default now()
);
create index missions_stage on public.missions (stage);

-- Vardas saugomas tekstu, kad žurnalas liktų suprantamas ir ištrynus paskyrą
create table public.mission_log (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  action text not null check (action in ('created', 'edited', 'stage')),
  detail jsonb not null default '{}'
);
create index mission_log_mission on public.mission_log (mission_id, id desc);
create trigger mission_log_locked before update or delete on public.mission_log for each row execute function private.log_locked();
create trigger mission_log_locked_all before truncate on public.mission_log for each statement execute function private.log_locked();

create function private.mission_log(m text, act text, d jsonb) returns void language sql security definer set search_path = '' as $$
  insert into public.mission_log (mission_id, by_user, by_name, action, detail) values (m, auth.uid(), private.name_of(auth.uid()), act, d)
$$;

-- Rodomi laukai, kurių pakeitimai įrašomi į žurnalą
create function private.mission_fields(m public.missions) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', i.name, 'country', m.country, 'place', m.place, 'notified_on', m.notified_on, 'situation', m.situation)
  from public.module_items i where i.id = m.id
$$;

create function public.create_mission(p_team text, p_kind text, p_name text, p_country text, p_place text, p_notified date, p_situation text) returns text
language plpgsql security definer set search_path = '' as $$
declare n text := trim(coalesce(p_name, '')); c text := trim(coalesce(p_country, '')); i text;
begin
  perform private.need(private.my_level(p_team, 'mis') = 3, 'denied');
  perform private.need(n <> '' and length(n) <= 120 and c <> '' and p_notified is not null and p_kind in ('misija', 'pratybos'), 'bad_mission');
  insert into public.module_items (team_id, module, name) values (p_team, 'mis', n) returning id into i;
  insert into public.missions (id, kind, country, place, notified_on, situation)
  values (i, p_kind, c, trim(coalesce(p_place, '')), p_notified, trim(coalesce(p_situation, '')));
  perform private.mission_log(i, 'created', jsonb_build_object('kind', p_kind, 'name', n));
  return i;
end $$;

-- p_version: kurią versiją žmogus matė; jei kitas jau pakeitė, jo pakeitimai neperrašomi
create function public.edit_mission(p_id text, p_version integer, p_name text, p_country text, p_place text, p_notified date, p_situation text) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.missions; n text := trim(coalesce(p_name, '')); c text := trim(coalesce(p_country, '')); a jsonb; b jsonb; d jsonb;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(n <> '' and length(n) <= 120 and c <> '' and p_notified is not null, 'bad_mission');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  perform private.need(m.version = p_version, 'conflict');
  a := private.mission_fields(m);
  update public.module_items set name = n where id = p_id;
  m.country := c; m.place := trim(coalesce(p_place, '')); m.notified_on := p_notified; m.situation := trim(coalesce(p_situation, ''));
  b := private.mission_fields(m);
  select jsonb_object_agg(key, jsonb_build_object('from', a -> key, 'to', value)) into d from jsonb_each(b) where value is distinct from a -> key;
  if d is null then return; end if;
  update public.missions set country = m.country, place = m.place, notified_on = m.notified_on, situation = m.situation, version = version + 1 where id = p_id;
  perform private.mission_log(p_id, 'edited', d);
end $$;

-- p_from: etapas, kurį žmogus matė; dviem žmonėms spaudžiant vienu metu etapas neperšokamas
create function public.set_mission_stage(p_id text, p_from text, p_to text) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.missions;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  perform private.need(m.stage = p_from, 'conflict');
  perform private.need(exists (select 1 from public.mission_stages where id = p_to), 'bad_request');
  if m.stage = p_to then return; end if;
  update public.missions set stage = p_to, version = version + 1 where id = p_id;
  perform private.mission_log(p_id, 'stage', jsonb_build_object('from', p_from, 'to', p_to));
end $$;

-- Misijos, kurias žmogus mato; pavadinimas ir teisės lygis iš bendros sandaros
create function public.my_missions(p_team text) returns table (
  id text, name text, level smallint, kind text, country text, place text, notified_on date, situation text, stage text, version integer, created_at timestamptz
) language sql stable security definer set search_path = '' as $$
  select m.id, i.name, private.item_level(m.id), m.kind, m.country, m.place, m.notified_on, m.situation, m.stage, m.version, m.created_at
  from public.missions m join public.module_items i on i.id = m.id
  where i.team_id = p_team and m.id in (select private.my_items('mis', 1))
  order by m.notified_on desc, m.created_at desc
$$;

alter table public.mission_stages enable row level security;
alter table public.missions enable row level security;
alter table public.mission_log enable row level security;
create policy "visi prisijunge" on public.mission_stages for select to authenticated using (true);
create policy "mato, kas mato misija" on public.missions for select to authenticated using (id in (select private.my_items('mis', 1)));
create policy "zurnala mato, kas mato misija" on public.mission_log for select to authenticated using (mission_id in (select private.my_items('mis', 1)));

revoke all on public.mission_stages, public.missions, public.mission_log from anon, authenticated;
grant select on public.mission_stages, public.missions, public.mission_log to authenticated;
revoke update, delete, truncate on public.mission_log from service_role;

revoke execute on function private.mission_log(text, text, jsonb), private.mission_fields(public.missions),
  public.create_mission(text, text, text, text, text, date, text), public.edit_mission(text, integer, text, text, text, date, text),
  public.set_mission_stage(text, text, text), public.my_missions(text) from public, anon, authenticated;
grant execute on function public.create_mission(text, text, text, text, text, date, text), public.edit_mission(text, integer, text, text, text, date, text),
  public.set_mission_stage(text, text, text), public.my_missions(text) to authenticated;
