-- Pradžios langas „Situacija“: ką kiekvienas modulis rodo iškart prisijungus ir kaip žmogus tai susidėliojo.
-- Paleidžiama vieną kartą po 20270401000000_perziuros_kodas.sql.
--
-- Taisyklės:
--  * modulio dalis grąžinama tik tam, kas modulį mato; be teisės jos nėra visai, net nulių;
--  * grąžinami tik skaičiai ir misijos pavadinimas: narių, kandidatų ir prekių vardų čia nėra;
--  * kontroliuojamos prekės skaičiuojamos tik turintiems tam teisę, kitiems pasakoma, kad dalis prekių neįskaičiuota;
--  * tvarką ir paslėptus modulius kiekvienas keičia tik sau (home_layouts), kitiems tai nieko nekeičia.
-- Naujam moduliui: pridėti savo dalį funkcijoje home_state ir jo kodą prie leidžiamų funkcijoje save_home.

create table public.home_layouts (
  team_id text not null references public.teams(id),
  user_id uuid not null references public.members(user_id) on delete cascade,
  sequence text[] not null default '{}',
  hidden text[] not null default '{}',
  primary key (team_id, user_id)
);
create index home_layouts_user on public.home_layouts (user_id);
alter table public.home_layouts enable row level security;
revoke all on public.home_layouts from anon, authenticated;

-- ============ Modulių dalys (teisę tikrina home_state) ============
-- Artimiausia misija: pirma tikros misijos, tada pratybos; baigtos neskaičiuojamos
create function private.home_mission(p_team text) returns public.missions language sql stable security definer set search_path = '' as $$
  select m from public.missions m join public.module_items i on i.id = m.id
  where i.team_id = p_team and m.stage <> 'po' and m.id in (select private.my_items('mis', 1))
  order by m.kind = 'misija' desc, m.notified_on desc, m.created_at desc limit 1
$$;
-- Rotacija, kuri dar nesibaigė
create function private.home_rotation(p_id text) returns smallint language sql stable security definer set search_path = '' as $$
  select coalesce((select min(no) from public.rotations where mission_id = p_id and coalesce(ends_on, 'infinity') >= private.today()), (select max(no) from public.rotations where mission_id = p_id))
$$;
create function private.home_crew(p_team text, m public.missions) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r smallint := private.home_rotation(m.id); c jsonb := coalesce(m.comp, (select comp from public.team_comp where team_id = p_team), '{"roles": {}, "extra": []}'); res jsonb;
begin
  -- docs_ok ir „baigiasi“ skaičiuojami vieną kartą kiekvienam nariui
  with crew as materialized (
    select q.id, q.role, not exists (select 1 from jsonb_array_elements(q.docs) d where (d ->> 'travel')::boolean and d ->> 'state' not in ('gerai', 'baigiasi')) ok,
      exists (select 1 from jsonb_array_elements(q.docs) d where d ->> 'state' = 'baigiasi') soon
    from (select x.id, x.role, private.member_docs(x) docs from public.crew x where x.team_id = p_team and x.active) q
  ), need as (
    select key post, null::text name, value::int n from jsonb_each_text(c -> 'roles')
    union all select 'x:' || (e ->> 'name'), e ->> 'name', (e ->> 'n')::int from jsonb_array_elements(c -> 'extra') e
  ), have as (
    -- misijai – parinkti žmonės, be misijos – galintys vykti pagal pagrindines pareigas
    select post, count(*)::int n from public.team_picks where mission_id = m.id and no = r and state in ('picked', 'asked', 'confirmed') group by post
    union all select role, count(*)::int from crew where m.id is null and ok group by role
  ), posts as (
    select need.*, least(need.n, coalesce(have.n, 0)) got, s.sort from need left join have using (post) left join public.crew_roles s on s.id = need.post
  )
  select jsonb_build_object('all', (select count(*) from crew), 'ok', (select count(*) from crew where ok), 'soon', (select count(*) from crew where ok and soon),
    'need', coalesce(sum(n), 0), 'have', coalesce(sum(got), 0),
    'lack', coalesce(jsonb_agg(jsonb_build_object('role', case when name is null then post end, 'name', name, 'n', n - got) order by sort nulls last, name) filter (where n > got), '[]'))
    || case when m.id is null then '{}' else jsonb_build_object('silent', (select count(*) from crew where not exists (select 1 from public.rotation_answers a where a.mission_id = m.id and a.no = r and a.crew_id = crew.id)),
      -- parinkti, kurių dokumentai vykti neleidžia
      'unfit', (select count(*) from public.team_picks k left join crew on crew.id = k.crew_id where k.mission_id = m.id and k.no = r and k.state in ('picked', 'asked', 'confirmed') and crew.ok is not true)) end
  into res from posts;
  return res;
end $$;
create function private.home_stock(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c boolean := private.inv_controlled(p_team); w integer := coalesce((select (data ->> 'warn')::int from public.inv_setup where team_id = p_team), 90); d date := private.today();
begin
  return jsonb_build_object('warn', w,
    'boxes', (select count(*) from public.inv_boxes where team_id = p_team and active),
    'checked', (select count(*) from public.inv_boxes where team_id = p_team and active and checked_at is not null),
    'ships', (select count(*) from public.inv_ships where team_id = p_team and not closed),
    'expired', (select count(*) from public.inv_lots l join public.inv_products p on p.id = l.product_id where l.team_id = p_team and l.qty > 0 and (c or not p.controlled) and l.expires < d),
    'soon', (select count(*) from public.inv_lots l join public.inv_products p on p.id = l.product_id where l.team_id = p_team and l.qty > 0 and (c or not p.controlled) and l.expires between d and d + w),
    -- kaip Inventoriaus lange: kai pakuotės dydis nežinomas ir palyginti negalima, norma laikoma neužpildyta
    'short', (select count(*) from public.inv_norms n join public.inv_products p on p.id = n.product_id join public.inv_boxes b on b.id = n.box_id
        cross join lateral (select coalesce(bool_and(l.pack), true) packs, coalesce(sum(l.qty), 0) plain, coalesce(sum(case when l.pack then l.qty * p.pack else l.qty end), 0) units,
            coalesce(bool_or(l.pack and p.pack is null), false) unknown
          from public.inv_lots l where l.box_id = n.box_id and l.product_id = n.product_id and l.qty > 0) h
      where p.team_id = p_team and p.active and b.active and n.qty > 0 and (c or not p.controlled)
        and case when n.pack and h.packs then h.plain < n.qty when h.unknown or (n.pack and p.pack is null) then true else h.units < case when n.pack then n.qty * p.pack else n.qty end end),
    'hidden', not c and exists (select 1 from public.inv_products where team_id = p_team and active and controlled));
end $$;
create function private.home_trip(p_team text, m public.missions) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('active', (select count(*) from public.missions x join public.module_items i on i.id = x.id where i.team_id = p_team and x.stage <> 'po' and x.id in (select private.my_items('mis', 1))))
    || case when m.id is null then '{}' else (
      select jsonb_build_object('id', m.id, 'name', (select name from public.module_items where id = m.id), 'kind', m.kind, 'stage', m.stage,
        'depart', (select min(depart_at) from public.trip_legs where mission_id = m.id and no = q.r and not cancelled and left_at is null),
        'tasks', (select count(*) from public.trip_tasks where mission_id = m.id and no = q.r and active and state <> 'skip'),
        'done', (select count(*) from public.trip_tasks where mission_id = m.id and no = q.r and active and state = 'done'))
      from (select private.home_rotation(m.id) r) q) end
$$;
create function private.home_selection(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb := private.sel_setup(p_team);
begin
  return (select jsonb_build_object('active', count(*), 'sent', coalesce(sum(q.sent), 0), 'people', count(*) filter (where q.sent > 0))
    from (select (select count(*) from jsonb_array_elements(private.sel_docs(c, s, false)) d where d ->> 'status' = 'sent') sent
      from public.candidates c where c.team_id = p_team and c.status = 'active') q);
end $$;
-- Šių metų planas ir pirkimai. Kaina – kaip Projektų lange: įrašyta arba mažiausia pasiūlyta
create function private.home_budget(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  with r as materialized (
    select coll, id, data from public.records where project_id in (select private.my_items('proj', 1)) and project_id in (select id from public.module_items where team_id = p_team)
  ), y as (select extract(year from private.today())::int n),
  -- kol šių metų plano nėra, rodomi artimiausi suplanuoti metai
  s as (select coalesce((select min((data ->> 'year')::int) from r, y where coll = 'plan' and (data ->> 'year')::int >= y.n), (select n from y)) n),
  p as (select id, coalesce((data ->> 'qty')::numeric, 0) * coalesce((data ->> 'price')::numeric, 0) total from r, s where coll = 'plan' and (data ->> 'year')::int = s.n),
  i as (select data ->> 'status' status, coalesce((data ->> 'qty')::numeric, 0) * coalesce(nullif((data ->> 'kits')::numeric, 0), 1)
      * coalesce((data ->> 'price')::numeric, (select min((o ->> 'price')::numeric) from jsonb_array_elements(case when jsonb_typeof(data -> 'offers') = 'array' then data -> 'offers' else '[]' end) o where (o ->> 'price')::numeric > 0), 0) total
    from r where coll = 'items' and data ->> 'planId' in (select id from p))
  select jsonb_build_object('year', (select n from s), 'plan', (select coalesce(sum(total), 0) from p), 'given', (select (data ->> 'alloc')::numeric from r, s where coll = 'years' and id = s.n::text limit 1),
    'bought', (select coalesce(sum(total), 0) from i where status = 'Įsigyta'), 'detailed', (select coalesce(sum(total), 0) from i),
    'asking', (select count(*) from i where status = 'Kainų apklausa'), 'buying', (select count(*) from i where status = 'Pirkimas inicijuotas'), 'done', (select count(*) from i where status = 'Įsigyta'))
$$;
-- Prisijungusio nario dokumentai ir neatsakytos apklausos misijų, į kurias dar neišvykta
create function private.home_mine(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('all', count(*), 'bad', count(*) filter (where d ->> 'state' not in ('gerai', 'baigiasi', 'neturi')), 'soon', count(*) filter (where d ->> 'state' = 'baigiasi'),
    'ok', private.docs_ok(c), 'kinds', coalesce(jsonb_agg(d ->> 'kind') filter (where d ->> 'state' not in ('gerai', 'neturi')), '[]'),
    'polls', (select count(distinct o.mission_id) from public.callouts o join public.missions m on m.id = o.mission_id join public.module_items i on i.id = m.id
      where i.team_id = c.team_id and m.stage in ('pranesimas', 'mobilizacija') and not exists (select 1 from public.rotation_answers a where a.mission_id = o.mission_id and a.crew_id = c.id)))
  from jsonb_array_elements(private.member_docs(c)) d
$$;

-- ============ Langas ============
create function public.home_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
    'man', case when c.id is not null then private.home_mine(c) end,
    'layout', (select jsonb_build_object('order', sequence, 'hidden', hidden) from public.home_layouts where team_id = p_team and user_id = auth.uid())));
end $$;
create function public.save_home(p_team text, p_order text[], p_hidden text[]) returns void language plpgsql security definer set search_path = '' as $$
declare known text[] := array['kom', 'inv', 'mis', 'atr', 'proj', 'man'];
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  perform private.need(p_order <@ known and p_hidden <@ known and cardinality(p_order) <= 6 and cardinality(p_hidden) <= 6, 'bad_request');
  insert into public.home_layouts values (p_team, auth.uid(), p_order, p_hidden)
    on conflict (team_id, user_id) do update set sequence = excluded.sequence, hidden = excluded.hidden;
end $$;

revoke execute on function private.home_mission(text), private.home_rotation(text), private.home_crew(text, public.missions), private.home_stock(text), private.home_trip(text, public.missions),
  private.home_selection(text), private.home_budget(text), private.home_mine(public.crew), public.home_state(text), public.save_home(text, text[], text[]) from public, anon, authenticated;
grant execute on function public.home_state(text), public.save_home(text, text[], text[]) to authenticated;
