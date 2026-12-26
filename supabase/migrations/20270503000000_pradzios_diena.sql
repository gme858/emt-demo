-- Pradžios langas „Diena“: artimiausių 14 dienų darbai ir terminai, kelionės darbų terminas „Atlikti iki“.
-- Paleidžiama vieną kartą po 20270502000000_pradzios_misija.sql.
--
-- Taisyklės:
--  * teisės tos pačios kaip „Situacijoje“: kiekviena eilutė tik iš modulio ar misijos, kurią žmogus mato;
--  * narių ir prekių vardų nėra: rodoma, kiek narių dokumentų ar prekių partijų tą dieną baigia galioti; savo dokumentus narys mato pavadinimais;
--  * dienos skaičiuojamos pagal Lietuvos kalendorių; neatliktas praėjusios dienos darbas perkeliamas į šiandieną ir pažymimas vėluojančiu;
--  * kelionės ar atvykimo darbą pažymėti padarytu gali tas, kas gali keisti misiją.

-- Terminas neprivalomas: darbai be jo lieka kaip buvę
alter table public.trip_tasks add column due date;
-- Kol langas termino neatsiunčia (senas puslapis), įrašytas terminas nesikeičia
create or replace function public.trip_save_task(p_task text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare k public.trip_tasks; o text := nullif(p ->> 'owner', ''); a boolean := coalesce((p ->> 'active')::boolean, true); u text := nullif(p ->> 'due', '');
begin
  select * into k from public.trip_tasks where id = p_task for update;
  perform private.need(k.id is not null, 'conflict');
  perform private.trip_edit(k.mission_id, k.no);
  perform private.need(k.version = p_version and k.active, 'conflict');
  perform private.need(private.trip_text(p, 'name') <> '', 'need_name');
  perform private.need(u is null or pg_input_is_valid(u, 'date') and u ~ '^20\d\d-\d\d-\d\d$', 'bad_request');
  if o is distinct from k.owner_id and o is not null then perform private.trip_member(k.mission_id, k.no, o); end if;
  update public.trip_tasks set version = version + 1, name = private.trip_text(p, 'name'), state = p ->> 'state', owner_id = o, ref = private.trip_text(p, 'ref'), note = private.trip_text(p, 'note'), active = a,
    due = case when p ? 'due' then u::date else k.due end,
    at = case when p ->> 'state' is distinct from k.state then now() else at end, by_name = case when p ->> 'state' is distinct from k.state then private.name_of(auth.uid()) else by_name end where id = p_task;
  perform private.trip_note(k.mission_id, k.no, case when not a then 'task_off' when p ->> 'state' is distinct from k.state then 'task_' || (p ->> 'state') else 'task_edit' end, jsonb_build_object('name', k.name));
end $$;
-- Varnelė pradžios lange: keičiama tik būklė, teisę ir versiją tikrina trip_save_task
create function public.home_tick(p_task text, p_version integer, p_done boolean) returns void language plpgsql security definer set search_path = '' as $$
declare k public.trip_tasks;
begin
  select * into k from public.trip_tasks where id = p_task;
  perform private.need(k.id is not null and p_done is not null, 'conflict');
  perform public.trip_save_task(p_task, p_version, jsonb_build_object('name', k.name, 'state', case when p_done then 'done' else 'todo' end, 'owner', k.owner_id, 'ref', k.ref, 'note', k.note));
end $$;

-- Eilutė: d – diena, mod – modulis, k – rūšis; tekstus parenka puslapis. late – vėluoja nuo šios datos
create function private.home_days(p_team text, c public.crew) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t date := private.today(); e date := t + 13; z text := 'Europe/Vilnius'; v_kom boolean := private.my_level(p_team, 'kom') >= 1; v_inv boolean := private.my_level(p_team, 'inv') >= 1; seen boolean := private.inv_controlled(p_team); res jsonb; undated integer;
begin
  with ms as materialized (
    select m.id, i.name, m.stage, m.requested_at, private.item_level(m.id) >= 2 edit from public.missions m join public.module_items i on i.id = m.id
    where i.team_id = p_team and m.stage <> 'po' and m.id in (select private.my_items('mis', 1))
  ), tasks as (
    select k.*, ms.name mission, ms.edit from public.trip_tasks k join ms on ms.id = k.mission_id where k.active and k.state <> 'skip'
  ), docs as materialized (
    select (d ->> 'until')::date until from public.crew x cross join lateral jsonb_array_elements(private.member_docs(x)) d where v_kom and x.team_id = p_team and x.active and d ->> 'until' is not null
  ), lots as materialized (
    select l.expires from public.inv_lots l join public.inv_products p on p.id = l.product_id where v_inv and l.team_id = p_team and l.qty > 0 and l.expires <= e and (seen or not p.controlled)
  ), own as (
    -- name ir „laukiama“ (dokumentas bus privalomas nuo from) atsiras su Personalo administravimu; iki tol jie tušti
    select d ->> 'kind' kind, nullif(d ->> 'name', '') name, d ->> 'state' = 'laukiama' need, (case when d ->> 'state' = 'laukiama' then d ->> 'from' else d ->> 'until' end)::date until
    from jsonb_array_elements(case when c.id is null then '[]' else private.member_docs(c) end) d
  ), rows as (
    select greatest(due, t) d, 'mis' module, jsonb_strip_nulls(jsonb_build_object('k', 'task', 'text', name, 'place', mission, 'ref', mission_id, 'no', no, 'id', id, 'ver', version, 'edit', edit, 'done', state = 'done', 'me', owner_id = c.id, 'late', case when due < t and state <> 'done' then due end)) x
      -- padaryta vėluojanti eilutė iki dienos pabaigos lieka, kad pažymėjus ji nedingtų iš akių
      from tasks where due <= e and (due >= t or state <> 'done' or (at at time zone z)::date = t)
    union all select (g.depart_at at time zone z)::date, 'mis', jsonb_build_object('k', 'go', 'what', g.what, 'text', g.origin || ' – ' || g.target, 'at', g.depart_at, 'place', ms.name, 'ref', ms.id, 'no', g.no)
      from public.trip_legs g join ms on ms.id = g.mission_id where not g.cancelled and g.left_at is null and (g.depart_at at time zone z)::date between t and e
    union all select q.d, 'mis', jsonb_build_object('k', q.k, 'no', r.no, 'place', ms.name, 'ref', ms.id)
      from public.rotations r join ms on ms.id = r.mission_id cross join lateral (values (r.starts_on, 'from'), (r.ends_on, 'to')) q(d, k) where q.d between t and e
    union all select ((requested_at + interval '72 hours') at time zone z)::date, 'mis', jsonb_build_object('k', 'limit', 'at', requested_at + interval '72 hours', 'place', name, 'ref', id)
      from ms where stage in ('pranesimas', 'mobilizacija') and ((requested_at + interval '72 hours') at time zone z)::date between t and e
    union all select greatest(until, t), 'kom', jsonb_strip_nulls(jsonb_build_object('k', 'docs', 'n', count(*), 'late', min(until) filter (where until < t))) from docs where until <= e group by greatest(until, t), until < t
    union all select greatest(expires, t), 'inv', jsonb_strip_nulls(jsonb_build_object('k', 'lots', 'n', count(*), 'late', min(expires) filter (where expires < t))) from lots group by greatest(expires, t), expires < t
    union all select greatest(until, t), 'man', jsonb_strip_nulls(jsonb_build_object('k', case when need then 'need' else 'own' end, 'kind', kind, 'text', name, 'late', case when until < t then until end)) from own where until <= e
  )
  select jsonb_agg(jsonb_build_object('d', d, 'mod', module) || x order by d, module, x ->> 'late', x ->> 'text'), (select count(*) from tasks where due is null and state <> 'done') into res, undated from rows;
  return jsonb_build_object('today', t, 'items', coalesce(res, '[]'), 'undated', undated);
end $$;

-- Kuris vaizdas atsidaro pirmas. Senasis stulpelis first priima tik „sit“ ir „mis“, todėl pasirinkimas laikomas čia
alter table public.home_layouts add column opens text check (opens in ('sit', 'mis', 'day'));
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
    'days', private.home_days(p_team, c),
    'layout', (select jsonb_build_object('order', sequence, 'hidden', hidden, 'first', coalesce(opens, first)) from public.home_layouts where team_id = p_team and user_id = auth.uid())));
end $$;
-- Trijų dalių save_home, kuria saugo seni langai, pirmo vaizdo nekeičia
create or replace function public.save_home(p_team text, p_order text[], p_hidden text[], p_first text) returns void language plpgsql security definer set search_path = '' as $$
declare known text[] := array['kom', 'inv', 'mis', 'atr', 'proj', 'man'];
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  perform private.need(p_order <@ known and p_hidden <@ known and cardinality(p_order) <= 6 and cardinality(p_hidden) <= 6 and p_first in ('sit', 'mis', 'day'), 'bad_request');
  insert into public.home_layouts (team_id, user_id, sequence, hidden, opens) values (p_team, auth.uid(), p_order, p_hidden, p_first)
    on conflict (team_id, user_id) do update set sequence = excluded.sequence, hidden = excluded.hidden, opens = excluded.opens;
end $$;

revoke execute on function private.home_days(text, public.crew), public.home_tick(text, integer, boolean) from public, anon, authenticated;
grant execute on function public.home_tick(text, integer, boolean) to authenticated;
