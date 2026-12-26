-- „Mano užduotys“: misijos darbai, kurių atsakingas yra pats prisijungęs žmogus.
-- Paleidžiama vieną kartą po 20270704000000_veiksmu_zurnalas.sql.
--
-- Taisyklės:
--  * užduotis mano, kol esu veikiantis komandos narys, paskirtas atsakingu ir vis dar vykstu ta rotacija;
--  * savo užduotį matau ir pažymiu padaryta net neturėdamas teisės į misiją, bet kitko joje nei matau, nei keičiu;
--  * termino, pavadinimo ir atsakingo pats nekeičiu: tai daro galintys keisti misiją. Pažymėjimas įrašomas į misijos žurnalą.

create function private.my_task(k public.trip_tasks) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.crew c where c.id = k.owner_id and c.user_id = auth.uid() and c.active and c.team_id in (select private.my_teams()))
    and exists (select 1 from private.trip_people(k.mission_id, k.no) p where p.id = k.owner_id)
$$;
create or replace function public.home_tick(p_task text, p_version integer, p_done boolean) returns void language plpgsql security definer set search_path = '' as $$
declare k public.trip_tasks; s text := case when p_done then 'done' else 'todo' end;
begin
  select * into k from public.trip_tasks where id = p_task for update;
  perform private.need(k.id is not null and p_done is not null, 'conflict');
  if private.item_level(k.mission_id) < 2 and private.my_task(k) then
    perform private.need(k.version = p_version and k.active, 'conflict');
    update public.trip_tasks set version = version + 1, state = s, at = case when k.state <> s then now() else at end, by_name = case when k.state <> s then private.name_of(auth.uid()) else by_name end where id = p_task;
    perform private.trip_note(k.mission_id, k.no, 'task_' || s, jsonb_build_object('name', k.name));
  else
    perform public.trip_save_task(p_task, p_version, jsonb_build_object('name', k.name, 'state', s, 'owner', k.owner_id, 'ref', k.ref, 'note', k.note));
  end if;
end $$;
create or replace function private.home_days(p_team text, c public.crew) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t date := private.today(); e date := t + 13; z text := 'Europe/Vilnius'; v_kom boolean := private.my_level(p_team, 'kom') >= 1; v_inv boolean := private.my_level(p_team, 'inv') >= 1; seen boolean := private.inv_controlled(p_team); res jsonb; undated integer;
begin
  with ms as materialized (
    select m.id, i.name, m.stage, m.requested_at, private.item_level(m.id) >= 2 edit from public.missions m join public.module_items i on i.id = m.id
    where i.team_id = p_team and m.stage <> 'po' and m.id in (select private.my_items('mis', 1))
  ), tasks as (
    select k.*, ms.name mission, ms.edit or private.my_task(k) edit, ms.id link from public.trip_tasks k join ms on ms.id = k.mission_id where k.active and k.state <> 'skip'
    -- man paskirtas darbas rodomas ir tada, kai pačios misijos nematau; nuorodos (link) tada nėra
    union all select k.*, i.name, true, null::text from public.trip_tasks k join public.missions m on m.id = k.mission_id join public.module_items i on i.id = m.id
      where i.team_id = p_team and m.stage <> 'po' and k.active and k.state <> 'skip' and k.owner_id = c.id and k.mission_id not in (select id from ms) and private.my_task(k)
  ), docs as materialized (
    select (d ->> 'until')::date until from public.crew x cross join lateral jsonb_array_elements(private.member_docs(x)) d where v_kom and x.team_id = p_team and x.active and d ->> 'until' is not null
  ), lots as materialized (
    select l.expires from public.inv_lots l join public.inv_products p on p.id = l.product_id where v_inv and l.team_id = p_team and l.qty > 0 and l.expires <= e and (seen or not p.controlled)
  ), own as (
    -- name ir „laukiama“ (dokumentas bus privalomas nuo from) atsiras su Personalo administravimu; iki tol jie tušti
    select d ->> 'kind' kind, nullif(d ->> 'name', '') name, d ->> 'state' = 'laukiama' need, (case when d ->> 'state' = 'laukiama' then d ->> 'from' else d ->> 'until' end)::date until
    from jsonb_array_elements(case when c.id is null then '[]' else private.member_docs(c) end) d
  ), rows as (
    select greatest(due, t) d, 'mis' module, jsonb_strip_nulls(jsonb_build_object('k', 'task', 'text', name, 'place', mission, 'ref', link, 'no', no, 'id', id, 'ver', version, 'edit', edit, 'done', state = 'done', 'me', owner_id = c.id, 'late', case when due < t and state <> 'done' then due end)) x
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

-- Šiandien pažymėtos užduotys lieka iki dienos pabaigos, kad suklydus būtų galima nuimti varnelę
create function private.work_tasks(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', k.id, 'ver', k.version, 'name', k.name, 'note', nullif(k.note, ''), 'mission', i.name, 'no', k.no, 'due', k.due, 'done', k.state = 'done',
      'late', k.state <> 'done' and k.due < private.today(), 'ref', case when private.item_level(k.mission_id) >= 1 then k.mission_id end)) order by k.state = 'done', k.due nulls last, k.name), '[]')
  from public.crew c join public.trip_tasks k on k.owner_id = c.id join public.missions m on m.id = k.mission_id join public.module_items i on i.id = m.id
  where c.user_id = auth.uid() and c.team_id = p_team and i.team_id = p_team and m.stage <> 'po' and k.active and private.my_task(k)
    and (k.state in ('todo', 'doing') or k.state = 'done' and (k.at at time zone 'Europe/Vilnius')::date = private.today())
$$;
create or replace function public.my_work(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  return jsonb_strip_nulls(jsonb_build_object('atr', case when private.my_level(p_team, 'atr') >= 2 then private.work_selection(p_team) end, 'tasks', private.work_tasks(p_team)));
end $$;

revoke execute on function private.my_task(public.trip_tasks), private.work_tasks(text) from public, anon, authenticated;
