-- Pradžios langas „Misija“: etapų kelias ir kas svarbu kiekviename etape.
-- Paleidžiama vieną kartą po 20270501000000_pradzios_langas.sql.
--
-- Taisyklės:
--  * teisės tos pačios kaip „Situacijoje“: misijos dalis tik ją matančiam, krovinio skaičiai tik matančiam Inventorių;
--  * kiekvienas pats pasirenka, kuris vaizdas atsidaro pirmas (home_layouts.first).

alter table public.home_layouts add column first text not null default 'sit' check (first in ('sit', 'mis'));

-- Misijai priskirtų siuntų dėžės ir kiek jų jau priimta vietoje
create function private.home_cargo(p_id text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('boxes', count(*), 'got', count(*) filter (where exists (select 1 from public.inv_moves v where v.ship_id = x.ship_id and v.box_id = x.box_id and v.action = 'received')))
  from public.inv_ship_boxes x join public.inv_ships s on s.id = x.ship_id where s.mission_id = p_id and x.is_in
$$;
create or replace function private.home_trip(p_team text, m public.missions) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('active', (select count(*) from public.missions x join public.module_items i on i.id = x.id where i.team_id = p_team and x.stage <> 'po' and x.id in (select private.my_items('mis', 1))))
    || case when m.id is null then '{}' else (
      select jsonb_build_object('id', m.id, 'name', (select name from public.module_items where id = m.id), 'kind', m.kind, 'stage', m.stage,
        'depart', (select min(depart_at) from public.trip_legs where mission_id = m.id and no = q.r and not cancelled and left_at is null),
        -- kada į kurį etapą pereita paskutinį kartą; pirmasis prasideda gavus žinią
        'since', jsonb_build_object('pranesimas', m.notified_on) || coalesce((select jsonb_object_agg(z.stage, z.at) from (select detail ->> 'to' stage, max(at) at from public.mission_log where mission_id = m.id and action = 'stage' group by 1) z where z.stage is not null), '{}'),
        'legs', (select count(*) from public.trip_legs where mission_id = m.id and no = q.r and not cancelled),
        'came', (select count(*) from public.trip_legs where mission_id = m.id and no = q.r and not cancelled and came_at is not null),
        'areas', (select coalesce(jsonb_object_agg(a.area, jsonb_build_array(a.done, a.tasks)), '{}') from (select area, count(*) tasks, count(*) filter (where state = 'done') done from public.trip_tasks where mission_id = m.id and no = q.r and active and state <> 'skip' group by area) a),
        'tasks', (select count(*) from public.trip_tasks where mission_id = m.id and no = q.r and active and state <> 'skip'),
        'done', (select count(*) from public.trip_tasks where mission_id = m.id and no = q.r and active and state = 'done'))
      from (select private.home_rotation(m.id) r) q) end
$$;
create or replace function public.home_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare m public.missions; c public.crew; mis boolean := exists (select 1 from public.module_items where team_id = p_team and module = 'mis' and private.item_level(id) >= 1);
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  m := private.home_mission(p_team);
  select * into c from public.crew where user_id = auth.uid() and team_id = p_team and active;
  return jsonb_strip_nulls(jsonb_build_object(
    'kom', case when private.my_level(p_team, 'kom') >= 1 then private.home_crew(p_team, m) end,
    'inv', case when private.my_level(p_team, 'inv') >= 1 then private.home_stock(p_team) end,
    'mis', case when mis or private.my_level(p_team, 'mis') >= 1 then private.home_trip(p_team, m) end,
    'atr', case when private.my_level(p_team, 'atr') >= 1 then private.home_selection(p_team) end,
    'proj', case when exists (select 1 from public.module_items where team_id = p_team and module = 'proj' and private.item_level(id) >= 1) then private.home_budget(p_team) end,
    'cargo', case when m.id is not null and private.my_level(p_team, 'inv') >= 1 then private.home_cargo(m.id) end,
    'man', case when c.id is not null then private.home_mine(c) end,
    'layout', (select jsonb_build_object('order', sequence, 'hidden', hidden, 'first', first) from public.home_layouts where team_id = p_team and user_id = auth.uid())));
end $$;
-- Ankstesnė trijų dalių save_home paliekama: ja saugo dar neatnaujinti langai
create function public.save_home(p_team text, p_order text[], p_hidden text[], p_first text) returns void language plpgsql security definer set search_path = '' as $$
declare known text[] := array['kom', 'inv', 'mis', 'atr', 'proj', 'man'];
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  perform private.need(p_order <@ known and p_hidden <@ known and cardinality(p_order) <= 6 and cardinality(p_hidden) <= 6 and p_first in ('sit', 'mis'), 'bad_request');
  insert into public.home_layouts (team_id, user_id, sequence, hidden, first) values (p_team, auth.uid(), p_order, p_hidden, p_first)
    on conflict (team_id, user_id) do update set sequence = excluded.sequence, hidden = excluded.hidden, first = excluded.first;
end $$;

revoke execute on function private.home_cargo(text), public.save_home(text, text[], text[], text) from public, anon, authenticated;
grant execute on function public.save_home(text, text[], text[], text) to authenticated;
