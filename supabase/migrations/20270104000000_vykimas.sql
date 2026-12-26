-- Vykimas ir atvykimas: kelionės atkarpos, vykstančiųjų krepšiai, ką pasiimti, muitinės dokumentai ir atvykimo darbai.
-- Paleidžiama vieną kartą po 20270103000000_inventorius.sql.
--
-- Taisyklės:
--  * viskas saugoma pagal misiją ir rotaciją; mato, kas mato misiją, keičia, kas gali keisti misiją;
--  * vardus, krepšius ir atsakingus mato tik galintys keisti misiją, kiti mato skaičius;
--  * vykstantieji imami iš komandos sudarymo: pateiktas arba patvirtintas sąrašas, o kol jo nėra, parinktieji;
--  * nario dokumentų čia nesaugoma: rodoma tik jų būklė iš Personalo;
--  * niekas netrinama: nereikalingas įrašas lieka su active = false, atšaukta atkarpa – su cancelled = true.

create table public.trip_legs (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null,
  no smallint not null,
  version integer not null default 1,
  what text not null check (what in ('both', 'people', 'cargo')),
  way text not null check (way in ('bus', 'plane', 'truck', 'car', 'ship', 'train', 'other')),
  origin text not null check (length(origin) between 1 and 120),
  target text not null check (length(target) between 1 and 120),
  -- planuojamas laikas; juosta reikalinga vietos laikui parodyti
  depart_at timestamptz,
  arrive_at timestamptz,
  depart_tz text not null,
  arrive_tz text not null,
  carrier text not null default '' check (length(carrier) <= 120),
  organizer text not null default '' check (length(organizer) <= 120),
  note text not null default '' check (length(note) <= 1000),
  -- kas iš komandos šia atkarpa nevyksta (crew.id)
  skip text[] not null default '{}',
  left_at timestamptz,
  came_at timestamptz,
  cancelled boolean not null default false,
  foreign key (mission_id, no) references public.rotations(mission_id, no),
  check (arrive_at > depart_at),
  check (came_at is null or (left_at is not null and came_at >= left_at))
);
create index trip_legs_rotation on public.trip_legs (mission_id, no);
-- info: bendra informacija vykstantiems; bag_limit – kiek kg gali vežtis vienas žmogus
create table public.trip_info (
  mission_id text not null,
  no smallint not null,
  version integer not null default 1,
  info text not null default '' check (length(info) <= 4000),
  bag_limit numeric(6, 2) check (bag_limit > 0),
  primary key (mission_id, no),
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create table public.trip_bags (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null,
  no smallint not null,
  crew_id text not null references public.crew(id),
  version integer not null default 1,
  kind text not null check (kind in ('backpack', 'bag', 'other')),
  -- hold: atiduodamas į krovinį; kitaip žmogus vežasi su savimi
  hold boolean not null default true,
  weight numeric(6, 2) check (weight > 0),
  note text not null default '' check (length(note) <= 200),
  active boolean not null default true,
  at timestamptz not null default now(),
  by_name text not null,
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index trip_bags_rotation on public.trip_bags (mission_id, no);
create index trip_bags_crew on public.trip_bags (crew_id);
-- Ką pasiimti; grp – kuriai komandos grupei, tuščia – visiems
create table public.trip_items (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null,
  no smallint not null,
  version integer not null default 1,
  name text not null check (length(name) between 1 and 200),
  note text not null default '' check (length(note) <= 300),
  must boolean not null default true,
  grp text check (grp in ('valdymo', 'klinikine', 'logistikos', 'kita')),
  active boolean not null default true,
  sort bigint generated always as identity,
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index trip_items_rotation on public.trip_items (mission_id, no);
create table public.trip_packed (
  item_id text not null references public.trip_items(id),
  crew_id text not null references public.crew(id),
  has boolean not null,
  at timestamptz not null default now(),
  by_name text not null,
  primary key (item_id, crew_id)
);
create index trip_packed_crew on public.trip_packed (crew_id);
-- area: docs – dokumentai muitinei ir sienai, arrival – darbai atvykus
create table public.trip_tasks (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null,
  no smallint not null,
  version integer not null default 1,
  area text not null check (area in ('docs', 'arrival')),
  name text not null check (length(name) between 1 and 200),
  state text not null default 'todo' check (state in ('todo', 'doing', 'done', 'skip')),
  owner_id text references public.crew(id),
  ref text not null default '' check (length(ref) <= 120),
  note text not null default '' check (length(note) <= 500),
  active boolean not null default true,
  at timestamptz,
  by_name text,
  sort bigint generated always as identity,
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index trip_tasks_rotation on public.trip_tasks (mission_id, no);
create index trip_tasks_owner on public.trip_tasks (owner_id);

alter table public.trip_legs enable row level security;
alter table public.trip_info enable row level security;
alter table public.trip_bags enable row level security;
alter table public.trip_items enable row level security;
alter table public.trip_packed enable row level security;
alter table public.trip_tasks enable row level security;
revoke all on public.trip_legs, public.trip_info, public.trip_bags, public.trip_items, public.trip_packed, public.trip_tasks from anon, authenticated;

-- ============ Bendra ============
create function private.trip_edit(p_id text, p_no integer) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.item_level(p_id) >= 1 and exists (select 1 from public.rotations where mission_id = p_id and no = p_no), 'mission_not_found');
  perform private.need(private.item_level(p_id) >= 2, 'denied');
end $$;
create function private.trip_note(p_id text, p_no integer, what text, d jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  select private.mission_log(p_id, 'edited', jsonb_build_object('trip', jsonb_build_object('no', p_no, 'what', what) || d))
$$;
create function private.trip_text(d jsonb, k text) returns text language sql immutable set search_path = '' as $$ select trim(coalesce(d ->> k, '')) $$;
-- Vykstantieji: pateikto sąrašo nuorašas arba dar tik parinktieji
create function private.trip_people(p_id text, p_no integer) returns table (id text, post text) language sql stable security definer set search_path = '' as $$
  select x ->> 'id', x ->> 'post' from public.team_sheets s, jsonb_array_elements(s.list) x where s.mission_id = p_id and s.no = p_no and s.status <> 'draft'
    and not exists (select 1 from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.crew_id = x ->> 'id' and p.state in ('declined', 'out'))
  union all
  select p.crew_id, p.post from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.state in ('picked', 'asked', 'confirmed')
    and not exists (select 1 from public.team_sheets s where s.mission_id = p_id and s.no = p_no and s.status <> 'draft')
$$;
create function private.trip_member(p_id text, p_no integer, p_crew text) returns void language sql stable security definer set search_path = '' as $$
  select private.need(exists (select 1 from private.trip_people(p_id, p_no) where id = p_crew), 'not_going')
$$;
-- Dėžės svoris kg; null – kai kurių duomenų trūksta
create function private.box_weight(b public.inv_boxes) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(b.gross, b.tare + (select case when count(*) filter (where p.weight is null or (o.pack and p.pack is null)) > 0 then null else coalesce(sum(o.qty * case when o.pack then p.pack else 1 end * p.weight), 0) / 1000 end
    from public.inv_lots o join public.inv_products p on p.id = o.product_id where o.box_id = b.id and o.qty > 0))
$$;

-- ============ Langas ============
create function public.trip_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); m public.missions; t text;
begin
  select * into m from public.missions where id = p_id;
  perform private.need(l >= 1 and m.id is not null, 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object('level', l, 'name', (select name from public.module_items where id = p_id), 'team', (select name from public.teams where id = t), 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'today', private.today(),
    'groups', (select jsonb_object_agg(id, grp) from public.crew_roles),
    'first_patient', (select min(arrived_at) from public.clinic_visits where mission_id = p_id),
    -- krovinys: tik svoris ir dėžių skaičius, turinys lieka Inventoriuje
    'ships', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'boxes', q.n, 'kg', q.kg, 'full', q.full_kg, 'checked', q.checked) order by s.created_at) from public.inv_ships s
      cross join lateral (select count(*) n, coalesce(sum(private.box_weight(b)), 0) kg, count(*) = count(private.box_weight(b)) full_kg, count(b.checked_at) checked from public.inv_ship_boxes x join public.inv_boxes b on b.id = x.box_id where x.ship_id = s.id and x.is_in) q
      where s.mission_id = p_id), '[]'),
    'rotations', (select jsonb_agg(jsonb_build_object('no', r.no, 'from', r.starts_on, 'to', r.ends_on, 'status', coalesce((select status from public.team_sheets where mission_id = p_id and no = r.no), 'draft'),
        'n', (select count(*) from private.trip_people(p_id, r.no)),
        'bags', (select jsonb_build_object('n', count(*), 'kg', coalesce(sum(b.weight), 0), 'hold', coalesce(sum(b.weight) filter (where b.hold), 0), 'unweighed', count(*) filter (where b.weight is null), 'people', count(distinct b.crew_id))
          from public.trip_bags b join private.trip_people(p_id, r.no) z on z.id = b.crew_id where b.mission_id = p_id and b.no = r.no and b.active),
        'info', (select jsonb_build_object('text', i.info, 'limit', i.bag_limit, 'version', i.version) from public.trip_info i where i.mission_id = p_id and i.no = r.no),
        'legs', coalesce((select jsonb_agg(case when l >= 2 then to_jsonb(g) else to_jsonb(g) - 'skip' end - 'mission_id' - 'no' || jsonb_build_object('n', (select count(*) from private.trip_people(p_id, r.no) z where z.id <> all (g.skip))) order by coalesce(g.left_at, g.depart_at) nulls last, g.arrive_at nulls last, g.id)
          from public.trip_legs g where g.mission_id = p_id and g.no = r.no), '[]'),
        'items', coalesce((select jsonb_agg(to_jsonb(i) - 'mission_id' - 'no' - 'sort' order by i.sort) from public.trip_items i where i.mission_id = p_id and i.no = r.no and i.active), '[]'),
        'tasks', coalesce((select jsonb_agg(case when l >= 2 then to_jsonb(k) else to_jsonb(k) - 'owner_id' - 'by_name' end - 'mission_id' - 'no' - 'sort' || case when l >= 2 then jsonb_build_object('owner', (select name from public.crew where id = k.owner_id)) else '{}' end order by k.sort)
          from public.trip_tasks k where k.mission_id = p_id and k.no = r.no and k.active), '[]'))
      || case when l < 2 then '{}' else jsonb_build_object('people', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'post', z.post, 'ok', private.docs_ok(c),
          'docs', (select coalesce(jsonb_agg(jsonb_build_object('kind', d ->> 'kind', 'state', d ->> 'state', 'until', d ->> 'until', 'travel', d -> 'travel')), '[]') from jsonb_array_elements(private.member_docs(c)) d),
          'bags', coalesce((select jsonb_agg(to_jsonb(b) - 'mission_id' - 'no' - 'crew_id' - 'active' order by b.at, b.id) from public.trip_bags b where b.mission_id = p_id and b.no = r.no and b.crew_id = c.id and b.active), '[]'),
          'packed', coalesce((select jsonb_agg(p.item_id) from public.trip_packed p join public.trip_items i on i.id = p.item_id where p.crew_id = c.id and p.has and i.active and i.mission_id = p_id and i.no = r.no), '[]')) order by c.name)
        from private.trip_people(p_id, r.no) z join public.crew c on c.id = z.id), '[]')) end order by r.no)
      from public.rotations r where r.mission_id = p_id));
end $$;

-- ============ Kelionė ============
create function public.trip_save_leg(p_id text, p_no integer, p_leg text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare o text := private.trip_text(p, 'origin'); g text := private.trip_text(p, 'target'); x public.trip_legs; s text[] := coalesce((select array_agg(v) from jsonb_array_elements_text(coalesce(p -> 'skip', '[]')) v), '{}');
begin
  perform private.trip_edit(p_id, p_no);
  perform private.need(o <> '' and g <> '', 'need_places');
  perform private.need(private.good_zones(array[p ->> 'depart_tz', p ->> 'arrive_tz']), 'bad_zone');
  perform private.need(coalesce((p ->> 'arrive_at')::timestamptz > (p ->> 'depart_at')::timestamptz, true), 'bad_times');
  perform private.need(not exists (select 1 from unnest(s) v where not exists (select 1 from private.trip_people(p_id, p_no) z where z.id = v) and not exists (select 1 from public.trip_legs where id = p_leg and v = any (skip))), 'not_going');
  if p_leg is null then
    insert into public.trip_legs (mission_id, no, what, way, origin, target, depart_at, arrive_at, depart_tz, arrive_tz, carrier, organizer, note, skip)
      values (p_id, p_no, p ->> 'what', p ->> 'way', o, g, (p ->> 'depart_at')::timestamptz, (p ->> 'arrive_at')::timestamptz, p ->> 'depart_tz', p ->> 'arrive_tz', private.trip_text(p, 'carrier'), private.trip_text(p, 'organizer'), private.trip_text(p, 'note'), s);
  else
    select * into x from public.trip_legs where id = p_leg and mission_id = p_id and no = p_no for update;
    perform private.need(x.version = p_version, 'conflict');
    update public.trip_legs set version = version + 1, what = p ->> 'what', way = p ->> 'way', origin = o, target = g, depart_at = (p ->> 'depart_at')::timestamptz, arrive_at = (p ->> 'arrive_at')::timestamptz, depart_tz = p ->> 'depart_tz', arrive_tz = p ->> 'arrive_tz',
      carrier = private.trip_text(p, 'carrier'), organizer = private.trip_text(p, 'organizer'), note = private.trip_text(p, 'note'), skip = s where id = p_leg;
  end if;
  perform private.trip_note(p_id, p_no, case when p_leg is null then 'leg_new' else 'leg_edit' end, jsonb_build_object('from', o, 'to', g));
end $$;
-- left – išvyko, came – atvyko, undo – atšaukia paskutinę žymą, off ir on – atkarpa atšaukta arba vėl galioja
create function public.trip_mark_leg(p_leg text, p_version integer, p_what text, p_at timestamptz) returns void language plpgsql security definer set search_path = '' as $$
declare x public.trip_legs; w timestamptz := coalesce(p_at, now());
begin
  select * into x from public.trip_legs where id = p_leg for update;
  perform private.need(x.id is not null, 'mission_not_found');
  perform private.trip_edit(x.mission_id, x.no);
  perform private.need(x.version = p_version, 'conflict');
  perform private.need(case p_what when 'left' then x.left_at is null and not x.cancelled when 'came' then x.left_at is not null and x.came_at is null when 'undo' then x.left_at is not null when 'off' then x.left_at is null and not x.cancelled when 'on' then x.cancelled else false end, 'conflict');
  if p_what in ('left', 'came') then perform private.need(w <= now() + interval '5 minutes' and (p_what = 'left' or w >= x.left_at), 'bad_times'); end if;
  update public.trip_legs set version = version + 1, cancelled = case p_what when 'off' then true when 'on' then false else cancelled end,
    left_at = case when p_what = 'left' then w when p_what = 'undo' and x.came_at is null then null else left_at end, came_at = case p_what when 'came' then w when 'undo' then null else came_at end where id = p_leg;
  perform private.trip_note(x.mission_id, x.no, 'leg_' || p_what, jsonb_build_object('from', x.origin, 'to', x.target) || case when p_what in ('left', 'came') then jsonb_build_object('at', w) else '{}' end);
end $$;

-- ============ Vykstantieji ============
create function public.trip_save_info(p_id text, p_no integer, p_version integer, p_info text, p_limit numeric) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.trip_edit(p_id, p_no);
  if p_version is null then insert into public.trip_info (mission_id, no, info, bag_limit) values (p_id, p_no, trim(coalesce(p_info, '')), p_limit) on conflict do nothing;
  else update public.trip_info set version = version + 1, info = trim(coalesce(p_info, '')), bag_limit = p_limit where mission_id = p_id and no = p_no and version = p_version; end if;
  perform private.need(found, 'conflict');
  perform private.trip_note(p_id, p_no, 'info');
end $$;
create function public.trip_save_bag(p_id text, p_no integer, p_crew text, p_bag text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare a boolean := coalesce((p ->> 'active')::boolean, true); w numeric := (p ->> 'weight')::numeric;
begin
  perform private.trip_edit(p_id, p_no);
  perform private.need(w is null or (w > 0 and w <= 500), 'bad_weight');
  if p_bag is null then
    perform private.trip_member(p_id, p_no, p_crew);
    perform private.need((select count(*) from public.trip_bags where mission_id = p_id and no = p_no and crew_id = p_crew and active) < 20, 'bad_request');
    insert into public.trip_bags (mission_id, no, crew_id, kind, hold, weight, note, by_name) values (p_id, p_no, p_crew, p ->> 'kind', coalesce((p ->> 'hold')::boolean, true), w, private.trip_text(p, 'note'), private.name_of(auth.uid()));
  else
    update public.trip_bags set version = version + 1, kind = p ->> 'kind', hold = coalesce((p ->> 'hold')::boolean, true), weight = w, note = private.trip_text(p, 'note'), active = a, by_name = private.name_of(auth.uid())
      where id = p_bag and mission_id = p_id and no = p_no and crew_id = p_crew and version = p_version and active;
    perform private.need(found, 'conflict');
  end if;
  perform private.trip_note(p_id, p_no, 'bag');
end $$;
create function public.trip_pack(p_item text, p_crew text, p_has boolean) returns void language plpgsql security definer set search_path = '' as $$
declare i public.trip_items;
begin
  select * into i from public.trip_items where id = p_item and active;
  perform private.need(i.id is not null, 'conflict');
  perform private.trip_edit(i.mission_id, i.no);
  perform private.trip_member(i.mission_id, i.no, p_crew);
  insert into public.trip_packed (item_id, crew_id, has, by_name) values (p_item, p_crew, p_has, private.name_of(auth.uid())) on conflict (item_id, crew_id) do update set has = excluded.has, at = now(), by_name = excluded.by_name;
end $$;

-- ============ Sąrašai ============
-- p_kind: item – ką pasiimti, docs arba arrival – darbai; pridedami tik tie, kurių sąraše dar nėra
create function public.trip_add(p_id text, p_no integer, p_kind text, p_names text[]) returns integer language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  perform private.trip_edit(p_id, p_no);
  perform private.need(p_kind in ('item', 'docs', 'arrival') and cardinality(p_names) between 1 and 60, 'bad_request');
  if p_kind = 'item' then
    insert into public.trip_items (mission_id, no, name) select p_id, p_no, trim(v) from (select distinct on (lower(trim(y.v))) y.v, y.o from unnest(p_names) with ordinality y(v, o) order by lower(trim(y.v)), y.o) u where trim(v) <> '' and not exists (select 1 from public.trip_items i where i.mission_id = p_id and i.no = p_no and i.active and lower(i.name) = lower(trim(v))) order by o;
  else
    insert into public.trip_tasks (mission_id, no, area, name) select p_id, p_no, p_kind, trim(v) from (select distinct on (lower(trim(y.v))) y.v, y.o from unnest(p_names) with ordinality y(v, o) order by lower(trim(y.v)), y.o) u where trim(v) <> '' and not exists (select 1 from public.trip_tasks i where i.mission_id = p_id and i.no = p_no and i.area = p_kind and i.active and lower(i.name) = lower(trim(v))) order by o;
  end if;
  get diagnostics n = row_count;
  if n > 0 then perform private.trip_note(p_id, p_no, 'list_' || p_kind, jsonb_build_object('n', n)); end if;
  return n;
end $$;
create function public.trip_save_item(p_item text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare i public.trip_items;
begin
  select * into i from public.trip_items where id = p_item for update;
  perform private.need(i.id is not null, 'conflict');
  perform private.trip_edit(i.mission_id, i.no);
  perform private.need(i.version = p_version and i.active, 'conflict');
  perform private.need(private.trip_text(p, 'name') <> '', 'need_name');
  update public.trip_items set version = version + 1, name = private.trip_text(p, 'name'), note = private.trip_text(p, 'note'), must = coalesce((p ->> 'must')::boolean, true), grp = nullif(p ->> 'grp', ''), active = coalesce((p ->> 'active')::boolean, true) where id = p_item;
  perform private.trip_note(i.mission_id, i.no, case when coalesce((p ->> 'active')::boolean, true) then 'item_edit' else 'item_off' end, jsonb_build_object('name', i.name));
end $$;
create function public.trip_save_task(p_task text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare k public.trip_tasks; o text := nullif(p ->> 'owner', ''); a boolean := coalesce((p ->> 'active')::boolean, true);
begin
  select * into k from public.trip_tasks where id = p_task for update;
  perform private.need(k.id is not null, 'conflict');
  perform private.trip_edit(k.mission_id, k.no);
  perform private.need(k.version = p_version and k.active, 'conflict');
  perform private.need(private.trip_text(p, 'name') <> '', 'need_name');
  if o is distinct from k.owner_id and o is not null then perform private.trip_member(k.mission_id, k.no, o); end if;
  update public.trip_tasks set version = version + 1, name = private.trip_text(p, 'name'), state = p ->> 'state', owner_id = o, ref = private.trip_text(p, 'ref'), note = private.trip_text(p, 'note'), active = a,
    at = case when p ->> 'state' is distinct from k.state then now() else at end, by_name = case when p ->> 'state' is distinct from k.state then private.name_of(auth.uid()) else by_name end where id = p_task;
  perform private.trip_note(k.mission_id, k.no, case when not a then 'task_off' when p ->> 'state' is distinct from k.state then 'task_' || (p ->> 'state') else 'task_edit' end, jsonb_build_object('name', k.name));
end $$;

revoke execute on function private.trip_edit(text, integer), private.trip_note(text, integer, text, jsonb), private.trip_text(jsonb, text), private.trip_people(text, integer), private.trip_member(text, integer, text), private.box_weight(public.inv_boxes),
  public.trip_state(text), public.trip_save_leg(text, integer, text, integer, jsonb), public.trip_mark_leg(text, integer, text, timestamptz), public.trip_save_info(text, integer, integer, text, numeric), public.trip_save_bag(text, integer, text, text, integer, jsonb),
  public.trip_pack(text, text, boolean), public.trip_add(text, integer, text, text[]), public.trip_save_item(text, integer, jsonb), public.trip_save_task(text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.trip_state(text), public.trip_save_leg(text, integer, text, integer, jsonb), public.trip_mark_leg(text, integer, text, timestamptz), public.trip_save_info(text, integer, integer, text, numeric), public.trip_save_bag(text, integer, text, text, integer, jsonb),
  public.trip_pack(text, text, boolean), public.trip_add(text, integer, text, text[]), public.trip_save_item(text, integer, jsonb), public.trip_save_task(text, integer, jsonb) to authenticated;
