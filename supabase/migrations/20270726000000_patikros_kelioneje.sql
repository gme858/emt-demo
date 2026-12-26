-- Transporto patikra ir eismo įvykis tiesiai iš kelionės: iš išvykos į užduotį ir iš komandos kelionės atkarpos.
-- * Pateikti gali kiekvienas tos kelionės dalyvis, ne tik vadovas ar budintis.
-- * Kelionės atkarpoje gali važiuoti keli automobiliai, todėl patikra įrašoma kiekvienam atskirai. Išvykimo ji nestabdo.
-- * Eismo įvykis susiejamas su kelione: jį mato ir papildyti gali visi tos kelionės dalyviai. Kiti incidentai lieka matomi kaip iki šiol.
-- * Išvykoje automobilį galima patikrinti ir jau išvykus, pavyzdžiui, prieš grįžtant.

create table public.leg_checks (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  leg_id text not null references public.trip_legs(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  vehicle text not null check (length(vehicle) between 1 and 120),
  bad text[] not null default '{}',
  note text not null default '' check (length(note) <= 500),
  check (cardinality(bad) = 0 or note <> '')
);
create index leg_checks_leg on public.leg_checks (leg_id, id);
create index leg_checks_mission on public.leg_checks (mission_id);
alter table public.leg_checks enable row level security;
revoke all on public.leg_checks from anon, authenticated;
create trigger leg_checks_locked before update or delete on public.leg_checks for each row execute function private.log_locked();
create trigger leg_checks_locked_all before truncate on public.leg_checks for each statement execute function private.log_locked();
create trigger closed_lock before insert or update or delete on public.leg_checks for each row execute function private.closed_lock('mission_id');
do $$ begin
  if to_regprocedure('deze.cloud_lock()') is not null then
    create trigger a_deze_lock before insert or update or delete on public.leg_checks for each row execute function deze.cloud_lock('mission_id');
  end if;
end $$;

alter table public.mission_incidents
  add column outing_id text references public.outings(id),
  add column leg_id text references public.trip_legs(id),
  add constraint mission_incidents_ride check (kind = 'traffic' and num_nonnulls(outing_id, leg_id) <= 1 or num_nonnulls(outing_id, leg_id) = 0);
create index mission_incidents_outing on public.mission_incidents (outing_id);
create index mission_incidents_leg on public.mission_incidents (leg_id);

-- Ar prisijungęs žmogus važiuoja šia atkarpa
create function private.leg_on(p_leg text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.trip_legs g cross join lateral private.trip_told(g.mission_id, g.no) z join public.crew c on c.id = z.id
    where g.id = p_leg and g.what <> 'cargo' and c.user_id = auth.uid() and c.active and c.id <> all (g.skip))
$$;
-- Savas pranešimas arba tos pačios kelionės eismo įvykis
create function private.incident_on(i public.mission_incidents) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(i.made_by = auth.uid(), false) or coalesce(private.leg_on(i.leg_id), false)
    or exists (select 1 from public.outing_people p join public.crew c on c.id = p.crew_id where p.outing_id = i.outing_id and p.on_list and c.user_id = auth.uid() and c.active)
$$;
-- Naujausia kiekvieno automobilio patikra
create function private.leg_checks(p_leg text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('vehicle', x.vehicle, 'bad', x.bad, 'note', x.note, 'at', x.at, 'by', x.by_name) order by x.id), '[]')
  from (select distinct on (lower(vehicle)) * from public.leg_checks where leg_id = p_leg order by lower(vehicle), id desc) x
$$;
create function public.leg_check(p_leg text, p_vehicle text, p_bad text[], p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare g public.trip_legs; v_note text := trim(coalesce(p_note, '')); v_car text := trim(coalesce(p_vehicle, '')); v_bad text[];
begin
  select * into g from public.trip_legs where id = p_leg;
  perform private.need(g.id is not null and (private.item_level(g.mission_id) >= 1 or private.leg_on(g.id)), 'mission_not_found');
  perform private.need_part(g.mission_id, 'vyk');
  perform private.need(private.item_level(g.mission_id) >= 2 or private.leg_on(g.id), 'denied');
  perform private.need(g.way in ('car', 'bus', 'truck') and not g.cancelled and g.came_at is null, 'conflict');
  perform private.need(length(v_car) between 1 and 120, 'need_vehicle');
  perform private.need(length(v_note) <= 500, 'too_long');
  select coalesce(array_agg(distinct x), '{}') into v_bad from unnest(p_bad) x;
  perform private.need(v_bad <@ array_remove(private.car_items('local'), 'time'), 'conflict');
  perform private.need(cardinality(v_bad) = 0 or v_note <> '', 'need_reason');
  insert into public.leg_checks (mission_id, leg_id, by_user, by_name, vehicle, bad, note) values (g.mission_id, g.id, auth.uid(), private.name_of(auth.uid()), v_car, v_bad, v_note);
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ declare a regprocedure := 'public.incident_add(text,jsonb)'; begin
  perform pg_temp.patch(a, $a$i text;
begin$a$, $a$i text; v_outing text := nullif(p ->> 'outing', ''); v_leg text := nullif(p ->> 'leg', '');
begin$a$);
  perform pg_temp.patch(a, $a$  insert into public.mission_incidents (mission_id, at, kind,$a$, $a$  perform private.need(num_nonnulls(v_outing, v_leg) = 0 or p ->> 'kind' = 'traffic' and num_nonnulls(v_outing, v_leg) = 1, 'bad_request');
  perform private.need(v_outing is null or exists (select 1 from public.outings o where o.id = v_outing and o.mission_id = p_id and o.state in ('out', 'done') and (w.edit or private.outing_on(o.id, w.crew))), 'denied');
  if v_leg is not null then perform private.need_part(p_id, 'vyk'); end if;
  perform private.need(v_leg is null or exists (select 1 from public.trip_legs g where g.id = v_leg and g.mission_id = p_id and not g.cancelled and (w.edit or private.leg_on(g.id))), 'denied');
  insert into public.mission_incidents (outing_id, leg_id, mission_id, at, kind,$a$);
  perform pg_temp.patch(a, $a$values (p_id, v_at,$a$, $a$values (v_outing, v_leg, p_id, v_at,$a$);
  perform pg_temp.patch(a, $a$  return i;$a$, $a$  if p ->> 'kind' = 'traffic' and p ? 'crash' then perform public.incident_form(i, 0, p); end if;
  return i;$a$);
  perform pg_temp.patch('private.incident_json(public.mission_incidents)', $a$i.made_by is not distinct from auth.uid()$a$, $a$private.incident_on(i)$a$);
  perform pg_temp.patch('public.incident_act(text,text,text)', $a$i.made_by = auth.uid()$a$, $a$private.incident_on(i)$a$);
  perform pg_temp.patch('public.incident_form(text,integer,jsonb)', $a$i.made_by = auth.uid()$a$, $a$private.incident_on(i)$a$);
  perform pg_temp.patch('public.event_state(text,date,text)', $a$i.made_by = auth.uid()$a$, $a$private.incident_on(i)$a$);
  perform pg_temp.patch('public.outing_act(text,text,jsonb)', $a$o.state in ('asked', 'allowed') and o.way in$a$, $a$o.state in ('asked', 'allowed', 'out') and o.way in$a$);
  perform pg_temp.patch('public.outing_state(text)', $a$'site', private.outing_site(o),$a$, $a$'site', private.outing_site(o), 'crashes', (select count(*) from public.mission_incidents x where x.outing_id = o.id),$a$);
  perform pg_temp.patch('public.trip_state(text)', $a$where z.id <> all (g.skip)))$a$, $a$where z.id <> all (g.skip))) || case when l >= 2 then jsonb_build_object('checks', private.leg_checks(g.id), 'crashes', (select count(*) from public.mission_incidents x where x.leg_id = g.id)) else '{}' end$a$);
  perform pg_temp.patch('public.my_trips()', $a$'came_at', g.came_at)$a$, $a$'came_at', g.came_at, 'checks', private.leg_checks(g.id), 'crashes', (select count(*) from public.mission_incidents x where x.leg_id = g.id))$a$);
end $do$;
do $$ declare f text; begin
  foreach f in array array['private.leg_on(text)', 'private.incident_on(public.mission_incidents)', 'private.leg_checks(text)', 'public.leg_check(text, text, text[], text)'] loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
  grant execute on function public.leg_check(text, text, text[], text) to authenticated;
end $$;
select private.lock_teams();
