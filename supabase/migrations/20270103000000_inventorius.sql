-- Inventorius, 1 dalis: prekės, partijos, dėžės, normos, padėklai, siuntos, skenavimas.
-- Paleidžiama vieną kartą po 20270102000000_komandos_sudarymas.sql.
--
-- Taisyklės:
--  * vienas bendras komandos sąrašas, prie kiekvienos partijos nurodyta, kuri tarnyba yra savininkė;
--  * teisė „inv“: 1 mato, 2 pildo ir skenuoja, 3 dar tvirtina supakuotas dėžes ir keičia nustatymus;
--  * kontroliuojamas prekes mato ir keičia tik turintys teisę „kvs“ (tik nemato arba mato, būtinas kodas iš telefono); kiti sužino tik tai, kad siuntoje jų yra;
--  * pakeitus patikrintos dėžės turinį, patikra nebegalioja ir dėžę reikia tikrinti iš naujo;
--  * kiekis skaičiuojamas vienetais arba, pažymėjus pack, pakuotėmis; pakuotės dydis (products.pack) nebūtinas;
--  * niekas netrinama: išimta partija lieka su nuliniu kiekiu, siuntos dėžė – su is_in = false.

insert into public.modules values ('kvs', 8);
alter table public.rights add constraint kvs_tik_mato check (module <> 'kvs' or level <= 1);
create or replace function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and (r.level = 3 or (r.module = 'atr' and r.level = 2) or r.module in ('svk', 'kvs')))
$$;

-- data: owners – tarnybos, warn – už kiek dienų įspėti apie galiojimą
create table public.inv_setup (team_id text primary key references public.teams(id), version integer not null default 1, data jsonb not null);
insert into public.inv_setup (team_id, data) values ('lt-emt', '{"owners": ["GMPT", "ESSC", "PAGD"], "warn": 90}');

create table public.inv_products (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  lt text not null check (lt <> '' and length(lt) <= 200),
  en text not null default '' check (length(en) <= 200),
  code text not null default '' check (length(code) <= 60),
  -- kiek vienetų pakuotėje; null – nežinoma arba nepakuojama
  pack integer check (pack between 2 and 100000),
  -- vieno vieneto svoris gramais
  weight numeric(12, 3) check (weight >= 0),
  controlled boolean not null default false,
  active boolean not null default true
);
create index inv_products_team on public.inv_products (team_id);
create table public.inv_boxes (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  code text not null check (code <> '' and length(code) <= 30),
  lt text not null default '' check (length(lt) <= 200),
  en text not null default '' check (length(en) <= 200),
  tare numeric(8, 2) check (tare >= 0),
  -- pasvertas bendras svoris; tuščias – skaičiuojama iš turinio
  gross numeric(8, 2) check (gross >= 0),
  l integer check (l between 1 and 2000), w integer check (w between 1 and 2000), h integer check (h between 1 and 2000),
  un text not null default '' check (length(un) <= 60),
  place text not null default '' check (length(place) <= 120),
  seal text not null default '' check (length(seal) <= 60),
  checked_at timestamptz,
  checked_by text,
  active boolean not null default true
);
create unique index inv_boxes_code on public.inv_boxes (team_id, lower(code)) where active;
create table public.inv_lots (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  product_id text not null references public.inv_products(id),
  box_id text references public.inv_boxes(id),
  place text not null default '' check (length(place) <= 120),
  batch text not null default '' check (length(batch) <= 60),
  expires date,
  qty integer not null check (qty between 0 and 10000000),
  pack boolean not null default false,
  owner text not null check (length(owner) between 1 and 60),
  fund text not null default '' check (length(fund) <= 120),
  -- vieno vieneto arba, pažymėjus pack, vienos pakuotės kaina eurais
  price numeric(12, 2) check (price >= 0),
  check (box_id is null or place = '')
);
create index inv_lots_team on public.inv_lots (team_id) where qty > 0;
create index inv_lots_box on public.inv_lots (box_id);
create index inv_lots_product on public.inv_lots (product_id);
create table public.inv_norms (
  box_id text not null references public.inv_boxes(id),
  product_id text not null references public.inv_products(id),
  qty integer not null check (qty between 0 and 10000000),
  pack boolean not null default false,
  primary key (box_id, product_id)
);
create index inv_norms_product on public.inv_norms (product_id);
create table public.inv_ships (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  mission_id text references public.missions(id),
  name text not null check (name <> '' and length(name) <= 120),
  origin text not null default '' check (length(origin) <= 120),
  target text not null default '' check (length(target) <= 120),
  carrier text not null default '' check (length(carrier) <= 200),
  closed boolean not null default false,
  created_at timestamptz not null default now()
);
create index inv_ships_team on public.inv_ships (team_id);
create index inv_ships_mission on public.inv_ships (mission_id);
create table public.inv_ship_boxes (
  ship_id text not null references public.inv_ships(id),
  box_id text not null references public.inv_boxes(id),
  pallet text not null default '' check (length(pallet) <= 30),
  is_in boolean not null default true,
  primary key (ship_id, box_id)
);
create index inv_ship_boxes_box on public.inv_ship_boxes (box_id);
create table public.inv_moves (
  id bigint generated always as identity primary key,
  box_id text not null references public.inv_boxes(id),
  ship_id text references public.inv_ships(id),
  action text not null check (action in ('loaded', 'handed', 'received', 'moved')),
  place text not null check (length(place) between 1 and 120),
  at timestamptz not null default now(),
  by_name text not null
);
create index inv_moves_box on public.inv_moves (box_id, id desc);
create index inv_moves_ship on public.inv_moves (ship_id, id);
create table public.inv_log (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  action text not null,
  box_id text references public.inv_boxes(id),
  product_id text references public.inv_products(id),
  ship_id text references public.inv_ships(id),
  detail jsonb not null default '{}'
);
create index inv_log_box on public.inv_log (box_id, id desc);
create index inv_log_product on public.inv_log (product_id, id desc);
create index inv_log_ship on public.inv_log (ship_id, id desc);
create index inv_log_team on public.inv_log (team_id, id desc);

alter table public.inv_setup enable row level security;
alter table public.inv_products enable row level security;
alter table public.inv_boxes enable row level security;
alter table public.inv_lots enable row level security;
alter table public.inv_norms enable row level security;
alter table public.inv_ships enable row level security;
alter table public.inv_ship_boxes enable row level security;
alter table public.inv_moves enable row level security;
alter table public.inv_log enable row level security;
revoke all on public.inv_setup, public.inv_products, public.inv_boxes, public.inv_lots, public.inv_norms, public.inv_ships, public.inv_ship_boxes, public.inv_moves, public.inv_log from anon, authenticated;

-- ============ Bendra ============
create function private.inv_note(t text, act text, box text, product text, ship text, d jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  insert into public.inv_log (team_id, by_user, by_name, action, box_id, product_id, ship_id, detail) values (t, auth.uid(), private.name_of(auth.uid()), act, box, product, ship, d)
$$;
create function private.inv_controlled(t text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.my_level(t, 'inv') >= 1 and private.my_level(t, 'kvs') >= 1
$$;
-- Prekė, kurią žmogus gali matyti; kontroliuojama be teisės – lyg jos nebūtų
create function private.inv_product(t text, i text) returns public.inv_products language plpgsql stable security definer set search_path = '' as $$
declare p public.inv_products;
begin
  select * into p from public.inv_products where id = i and team_id = t;
  perform private.need(p.id is not null and (not p.controlled or private.inv_controlled(t)), 'product_not_found');
  return p;
end $$;
create function private.inv_box(i text, lev integer) returns public.inv_boxes language plpgsql security definer set search_path = '' as $$
declare b public.inv_boxes;
begin
  select * into b from public.inv_boxes where id = i and active for update;
  perform private.need(b.id is not null and private.my_level(b.team_id, 'inv') >= 1, 'box_not_found');
  perform private.need(private.my_level(b.team_id, 'inv') >= lev, 'denied');
  return b;
end $$;
-- Turinys pasikeitė: ankstesnė patikra ir plomba nebegalioja
create function private.inv_touch(i text) returns void language sql security definer set search_path = '' as $$
  update public.inv_boxes set version = version + 1, checked_at = null, checked_by = null, seal = '' where id = i
$$;
create function private.inv_text(d jsonb, k text) returns text language sql immutable set search_path = '' as $$ select trim(coalesce(d ->> k, '')) $$;

-- ============ Langas ============
create function public.inv_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'inv'); c boolean := private.inv_controlled(p_team);
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'controlled', c, 'today', private.today(), 'team', (select name from public.teams where id = p_team),
    'setup', (select data || jsonb_build_object('version', version) from public.inv_setup where team_id = p_team),
    'products', coalesce((select jsonb_agg(to_jsonb(p) - 'team_id' order by p.lt) from public.inv_products p where p.team_id = p_team and p.active and (c or not p.controlled)), '[]'),
    'lots', coalesce((select jsonb_agg(to_jsonb(x) - 'team_id' order by x.expires nulls last, x.id) from public.inv_lots x join public.inv_products p on p.id = x.product_id where x.team_id = p_team and x.qty > 0 and (c or not p.controlled)), '[]'),
    'norms', coalesce((select jsonb_agg(to_jsonb(n)) from public.inv_norms n join public.inv_products p on p.id = n.product_id where p.team_id = p_team and n.qty > 0 and p.active and (c or not p.controlled)), '[]'),
    'boxes', coalesce((select jsonb_agg(to_jsonb(b) - 'team_id' || jsonb_build_object('last', (select jsonb_build_object('action', m.action, 'place', m.place, 'at', m.at, 'by', m.by_name) from public.inv_moves m where m.box_id = b.id order by m.id desc limit 1)) order by b.code)
      from public.inv_boxes b where b.team_id = p_team and b.active), '[]'),
    'ships', coalesce((select jsonb_agg(to_jsonb(s) - 'team_id' || jsonb_build_object('mission', (select name from public.module_items where id = s.mission_id and private.item_level(id) >= 1),
        'boxes', coalesce((select jsonb_agg(jsonb_build_object('id', x.box_id, 'pallet', x.pallet)) from public.inv_ship_boxes x where x.ship_id = s.id and x.is_in), '[]'),
        -- siuntoje yra prekių, kurių šis žmogus nemato
        'hidden', not c and exists (select 1 from public.inv_ship_boxes x join public.inv_lots o on o.box_id = x.box_id and o.qty > 0 join public.inv_products p on p.id = o.product_id where x.ship_id = s.id and x.is_in and p.controlled),
        'moves', coalesce((select jsonb_agg(jsonb_build_object('box', q.box_id, 'action', q.action, 'place', q.place, 'at', q.at, 'by', q.by_name) order by q.id) from public.inv_moves q where q.ship_id = s.id), '[]')) order by s.closed, s.created_at desc)
      from public.inv_ships s where s.team_id = p_team), '[]'),
    'missions', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'name', i.name) order by i.name) from public.module_items i where i.team_id = p_team and i.module = 'mis' and private.item_level(i.id) >= 1), '[]'));
end $$;
-- Dėžės, prekės arba siuntos istorija; kontroliuojamų prekių įrašai tik turintiems teisę
create function public.inv_history(p_team text, p_kind text, p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c boolean := private.inv_controlled(p_team);
begin
  perform private.need(private.my_level(p_team, 'inv') >= 1, 'denied');
  return coalesce((select jsonb_agg(jsonb_build_object('at', q.at, 'by', q.by_name, 'action', q.action, 'detail', q.detail, 'product', q.product, 'box', q.box) order by q.id desc) from (
    select g.*, p.lt product, b.code box from public.inv_log g left join public.inv_products p on p.id = g.product_id left join public.inv_boxes b on b.id = g.box_id
    where g.team_id = p_team and (c or not coalesce(p.controlled, false)) and p_id = case p_kind when 'box' then g.box_id when 'product' then g.product_id when 'ship' then g.ship_id end
    order by g.id desc limit 100) q), '[]');
end $$;

-- ============ Prekės ir partijos ============
create function public.inv_save_product(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare o public.inv_products; i text; c boolean := coalesce((p ->> 'controlled')::boolean, false); a boolean := coalesce((p ->> 'active')::boolean, true);
begin
  perform private.need(private.my_level(p_team, 'inv') >= 2, 'denied');
  perform private.need(private.inv_text(p, 'lt') <> '', 'need_name');
  perform private.need(not c or private.inv_controlled(p_team), 'denied');
  if p_id is null then
    insert into public.inv_products (team_id, lt, en, code, pack, weight, controlled) values (p_team, private.inv_text(p, 'lt'), private.inv_text(p, 'en'), private.inv_text(p, 'code'), (p ->> 'pack')::int, (p ->> 'weight')::numeric, c) returning id into i;
    perform private.inv_note(p_team, 'product_new', null, i, null);
    return i;
  end if;
  o := private.inv_product(p_team, p_id);
  perform private.need(a or not exists (select 1 from public.inv_lots where product_id = p_id and qty > 0), 'product_in_use');
  update public.inv_products set version = version + 1, lt = private.inv_text(p, 'lt'), en = private.inv_text(p, 'en'), code = private.inv_text(p, 'code'), pack = (p ->> 'pack')::int, weight = (p ->> 'weight')::numeric, controlled = c, active = a
    where id = p_id and version = p_version;
  perform private.need(found, 'conflict');
  perform private.inv_note(p_team, case when a then 'product_edit' else 'product_off' end, null, p_id, null, jsonb_build_object('from', o.lt));
  return p_id;
end $$;
-- Įrašo partiją. Tokia pati partija toje pačioje vietoje sudedama, o ne kartojama
create function private.inv_put(x public.inv_lots) returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.inv_lots set qty = qty + x.qty, version = version + 1 where id = (select id from public.inv_lots o where o.team_id = x.team_id and o.product_id = x.product_id and o.qty > 0 and o.id <> x.id and o.box_id is not distinct from x.box_id and o.place = x.place
    and o.batch = x.batch and o.expires is not distinct from x.expires and o.pack = x.pack and o.owner = x.owner and o.fund = x.fund and o.price is not distinct from x.price limit 1);
  if found then update public.inv_lots set qty = 0, version = version + 1 where id = x.id;
  else
    insert into public.inv_lots values (x.*) on conflict (id) do update set version = public.inv_lots.version + 1, batch = x.batch, expires = x.expires, qty = x.qty, pack = x.pack, owner = x.owner, fund = x.fund, price = x.price;
  end if;
end $$;
create function private.inv_lot_note(x public.inv_lots) returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('qty', x.qty, 'pack', x.pack, 'batch', x.batch, 'expires', x.expires)
$$;
-- p: product, box arba place, batch, expires, qty, pack, owner, fund, price. Kiekis 0 reiškia, kad prekė išimta
create function public.inv_save_lot(p_team text, p_id text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare o public.inv_lots; x public.inv_lots; b public.inv_boxes;
begin
  perform private.need(private.my_level(p_team, 'inv') >= 2, 'denied');
  if p_id is not null then
    select * into o from public.inv_lots where id = p_id and team_id = p_team for update;
    perform private.need(o.version = p_version and o.qty > 0, 'conflict');
    perform private.inv_product(p_team, o.product_id);
    x := o;
  else
    x.id := gen_random_uuid()::text; x.team_id := p_team; x.version := 1; x.product_id := (private.inv_product(p_team, p ->> 'product')).id;
    x.box_id := nullif(p ->> 'box', ''); x.place := case when x.box_id is null then private.inv_text(p, 'place') else '' end;
    if x.box_id is not null then b := private.inv_box(x.box_id, 2); perform private.need(b.team_id = p_team, 'box_not_found'); end if;
  end if;
  x.batch := private.inv_text(p, 'batch'); x.expires := nullif(p ->> 'expires', '')::date; x.qty := (p ->> 'qty')::int; x.pack := coalesce((p ->> 'pack')::boolean, false);
  x.owner := private.inv_text(p, 'owner'); x.fund := private.inv_text(p, 'fund'); x.price := (p ->> 'price')::numeric;
  perform private.need(x.qty >= case when p_id is null then 1 else 0 end, 'need_qty');
  perform private.need(x.owner = o.owner or exists (select 1 from public.inv_setup where team_id = p_team and data -> 'owners' ? x.owner), 'need_owner');
  if x.qty = 0 then update public.inv_lots set qty = 0, version = version + 1 where id = x.id; else perform private.inv_put(x); end if;
  if x.box_id is not null then perform private.inv_touch(x.box_id); end if;
  perform private.inv_note(p_team, case when p_id is null then 'lot_new' when x.qty = 0 then 'lot_out' else 'lot_edit' end, x.box_id, x.product_id, null, private.inv_lot_note(x) || jsonb_build_object('place', x.place) || case when p_id is null then '{}' else jsonb_build_object('from', private.inv_lot_note(o)) end);
end $$;
-- Perkelia visą partiją arba jos dalį į kitą dėžę (p_box) arba vietą (p_place)
create function public.inv_move_lot(p_id text, p_version integer, p_qty integer, p_box text, p_place text) returns void language plpgsql security definer set search_path = '' as $$
declare o public.inv_lots; x public.inv_lots; b public.inv_boxes; w text := trim(coalesce(p_place, ''));
begin
  select * into o from public.inv_lots where id = p_id for update;
  perform private.need(private.my_level(o.team_id, 'inv') >= 2, 'denied');
  perform private.inv_product(o.team_id, o.product_id);
  perform private.need(o.version = p_version and o.qty > 0, 'conflict');
  perform private.need(p_qty between 1 and o.qty, 'need_qty');
  if p_box is not null then b := private.inv_box(p_box, 2); perform private.need(b.team_id = o.team_id, 'box_not_found'); w := ''; end if;
  perform private.need(p_box is distinct from o.box_id or w <> o.place, 'same_place');
  x := o; x.id := gen_random_uuid()::text; x.version := 1; x.qty := p_qty; x.box_id := p_box; x.place := w;
  update public.inv_lots set qty = qty - p_qty, version = version + 1 where id = p_id;
  perform private.inv_put(x);
  if o.box_id is not null then perform private.inv_touch(o.box_id); perform private.inv_note(o.team_id, 'lot_away', o.box_id, o.product_id, null, private.inv_lot_note(x) || jsonb_build_object('to', coalesce(b.code, w))); end if;
  if p_box is not null then
    perform private.inv_touch(p_box);
    perform private.inv_note(o.team_id, 'lot_into', p_box, o.product_id, null, private.inv_lot_note(x) || jsonb_build_object('from', coalesce((select code from public.inv_boxes where id = o.box_id), o.place)));
  end if;
end $$;

-- ============ Dėžės ============
create function public.inv_save_box(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare o public.inv_boxes; i text; k text := private.inv_text(p, 'code'); a boolean := coalesce((p ->> 'active')::boolean, true); w text := private.inv_text(p, 'place');
begin
  perform private.need(private.my_level(p_team, 'inv') >= 2, 'denied');
  perform private.need(k <> '', 'need_code');
  perform private.need(not a or not exists (select 1 from public.inv_boxes where team_id = p_team and active and lower(code) = lower(k) and id is distinct from p_id), 'box_code');
  if p_id is null then
    insert into public.inv_boxes (team_id, code, lt, en, tare, gross, l, w, h, un, place) values (p_team, k, private.inv_text(p, 'lt'), private.inv_text(p, 'en'), (p ->> 'tare')::numeric, (p ->> 'gross')::numeric, (p ->> 'l')::int, (p ->> 'w')::int, (p ->> 'h')::int, private.inv_text(p, 'un'), w) returning id into i;
    if w <> '' then insert into public.inv_moves (box_id, action, place, by_name) values (i, 'moved', w, private.name_of(auth.uid())); end if;
    perform private.inv_note(p_team, 'box_new', i, null, null);
    return i;
  end if;
  o := private.inv_box(p_id, 2);
  perform private.need(o.team_id = p_team, 'box_not_found');
  perform private.need(o.version = p_version, 'conflict');
  if not a then
    perform private.need(not exists (select 1 from public.inv_lots where box_id = p_id and qty > 0), 'box_not_empty');
    perform private.need(not exists (select 1 from public.inv_ship_boxes x join public.inv_ships s on s.id = x.ship_id where x.box_id = p_id and x.is_in and not s.closed), 'box_in_ship');
  end if;
  update public.inv_boxes set version = version + 1, code = k, lt = private.inv_text(p, 'lt'), en = private.inv_text(p, 'en'), tare = (p ->> 'tare')::numeric, gross = (p ->> 'gross')::numeric, l = (p ->> 'l')::int, w = (p ->> 'w')::int, h = (p ->> 'h')::int, un = private.inv_text(p, 'un'), active = a where id = p_id;
  perform private.inv_note(p_team, case when a then 'box_edit' else 'box_off' end, p_id, null, null, jsonb_build_object('from', o.code));
  return p_id;
end $$;
-- Dėžės norma vienai prekei; 0 – normos nebėra
create function public.inv_set_norm(p_box text, p_product text, p_qty integer, p_pack boolean) returns void language plpgsql security definer set search_path = '' as $$
declare b public.inv_boxes := private.inv_box(p_box, 2);
begin
  perform private.inv_product(b.team_id, p_product);
  perform private.need(p_qty >= 0, 'need_qty');
  insert into public.inv_norms values (p_box, p_product, p_qty, coalesce(p_pack, false)) on conflict (box_id, product_id) do update set qty = excluded.qty, pack = excluded.pack;
  perform private.inv_note(b.team_id, 'norm', p_box, p_product, null, jsonb_build_object('qty', p_qty, 'pack', coalesce(p_pack, false)));
end $$;
-- Vadovas patvirtina, kad dėžė supakuota; p_on = false patikrą atšaukia
create function public.inv_check_box(p_id text, p_version integer, p_on boolean, p_seal text, p_gross numeric) returns void language plpgsql security definer set search_path = '' as $$
declare b public.inv_boxes := private.inv_box(p_id, 3); z text := trim(coalesce(p_seal, ''));
begin
  perform private.need(b.version = p_version and p_on = (b.checked_at is null), 'conflict');
  if p_on then update public.inv_boxes set version = version + 1, checked_at = now(), checked_by = private.name_of(auth.uid()), seal = z, gross = coalesce(p_gross, gross) where id = p_id;
  else perform private.inv_touch(p_id); end if;
  perform private.inv_note(b.team_id, case when p_on then 'checked' else 'unchecked' end, p_id, null, null, jsonb_build_object('seal', z));
end $$;

-- ============ Siuntos ir skenavimas ============
create function private.inv_ship(i text, v integer) returns public.inv_ships language plpgsql security definer set search_path = '' as $$
declare s public.inv_ships;
begin
  select * into s from public.inv_ships where id = i for update;
  perform private.need(s.id is not null and private.my_level(s.team_id, 'inv') >= 1, 'ship_not_found');
  perform private.need(private.my_level(s.team_id, 'inv') >= 2, 'denied');
  perform private.need(v is null or s.version = v, 'conflict');
  return s;
end $$;
create function public.inv_save_ship(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare o public.inv_ships; i text; m text := nullif(p ->> 'mission', ''); c boolean := coalesce((p ->> 'closed')::boolean, false);
begin
  perform private.need(private.my_level(p_team, 'inv') >= 2, 'denied');
  perform private.need(private.inv_text(p, 'name') <> '', 'need_name');
  if p_id is not null then o := private.inv_ship(p_id, p_version); perform private.need(o.team_id = p_team, 'ship_not_found'); end if;
  perform private.need(m is null or m = o.mission_id or (private.item_level(m) >= 1 and exists (select 1 from public.module_items where id = m and team_id = p_team and module = 'mis')), 'mission_not_found');
  if p_id is null then
    insert into public.inv_ships (team_id, mission_id, name, origin, target, carrier) values (p_team, m, private.inv_text(p, 'name'), private.inv_text(p, 'origin'), private.inv_text(p, 'target'), private.inv_text(p, 'carrier')) returning id into i;
  else
    update public.inv_ships set version = version + 1, mission_id = m, name = private.inv_text(p, 'name'), origin = private.inv_text(p, 'origin'), target = private.inv_text(p, 'target'), carrier = private.inv_text(p, 'carrier'), closed = c where id = p_id;
    i := p_id;
  end if;
  perform private.inv_note(p_team, case when p_id is null then 'ship_new' when c and not o.closed then 'ship_closed' when o.closed and not c then 'ship_open' else 'ship_edit' end, null, null, i);
  return i;
end $$;
-- Įdeda dėžes į siuntą, pakeičia padėklą arba (p_in = false) išima. Jei dėžė jau kitoje nebaigtoje siuntoje, reikia p_force
create function public.inv_ship_boxes(p_id text, p_version integer, p_boxes text[], p_pallet text, p_in boolean, p_force boolean) returns void language plpgsql security definer set search_path = '' as $$
declare s public.inv_ships := private.inv_ship(p_id, p_version); b text;
begin
  perform private.need(not s.closed, 'ship_closed');
  perform private.need(cardinality(p_boxes) between 1 and 500, 'bad_request');
  foreach b in array p_boxes loop
    perform private.need((private.inv_box(b, 2)).team_id = s.team_id, 'box_not_found');
    perform private.need(not p_in or p_force or not exists (select 1 from public.inv_ship_boxes x join public.inv_ships o on o.id = x.ship_id where x.box_id = b and x.is_in and not o.closed and o.id <> p_id), 'box_taken');
    insert into public.inv_ship_boxes values (p_id, b, trim(coalesce(p_pallet, '')), p_in) on conflict (ship_id, box_id) do update set pallet = excluded.pallet, is_in = excluded.is_in;
    perform private.inv_note(s.team_id, case when p_in then 'ship_in' else 'ship_out' end, b, null, p_id, jsonb_build_object('ship', s.name, 'pallet', trim(coalesce(p_pallet, ''))));
  end loop;
  update public.inv_ships set version = version + 1 where id = p_id;
end $$;
-- Nuskaityta dėžė. Grąžina, kas ji ir ar priklauso siuntai: ok – įrašyta, again – ši vieta jau pažymėta, foreign – ne iš šios siuntos, neįrašyta
create function public.inv_scan(p_ship text, p_box text, p_action text, p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b public.inv_boxes := private.inv_box(p_box, 2); s public.inv_ships; spot text := trim(coalesce(p_place, '')); r text := 'ok'; m public.inv_moves;
begin
  perform private.need(spot <> '', 'need_place');
  perform private.need(p_action in ('loaded', 'handed', 'received', 'moved'), 'bad_request');
  if p_ship is not null then
    s := private.inv_ship(p_ship, null);
    perform private.need(s.team_id = b.team_id, 'box_not_found');
    perform private.need(not s.closed, 'ship_closed');
    if not exists (select 1 from public.inv_ship_boxes where ship_id = p_ship and box_id = p_box and is_in) then r := 'foreign'; end if;
  end if;
  if r = 'ok' then
    select * into m from public.inv_moves where box_id = p_box order by id desc limit 1;
    if m.ship_id is not distinct from p_ship and m.action = p_action and m.place = spot then r := 'again';
    else
      insert into public.inv_moves (box_id, ship_id, action, place, by_name) values (p_box, p_ship, p_action, spot, private.name_of(auth.uid()));
      update public.inv_boxes set place = spot where id = p_box;
      perform private.inv_note(b.team_id, p_action, p_box, null, p_ship, jsonb_build_object('place', spot));
    end if;
  end if;
  return jsonb_build_object('result', r, 'code', b.code, 'name', b.lt);
end $$;
create function public.inv_save_setup(p_team text, p_version integer, p_owners text[], p_warn integer) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'inv') = 3, 'denied');
  perform private.need(cardinality(p_owners) between 1 and 20 and not exists (select 1 from unnest(p_owners) o where length(trim(o)) not between 1 and 60) and p_warn between 1 and 1000, 'bad_request');
  if p_version is null then insert into public.inv_setup (team_id, data) values (p_team, jsonb_build_object('owners', p_owners, 'warn', p_warn)) on conflict do nothing;
  else update public.inv_setup set version = version + 1, data = jsonb_build_object('owners', p_owners, 'warn', p_warn) where team_id = p_team and version = p_version; end if;
  perform private.need(found, 'conflict');
  perform private.inv_note(p_team, 'setup', null, null, null, jsonb_build_object('owners', p_owners, 'warn', p_warn));
end $$;

revoke execute on function private.inv_note(text, text, text, text, text, jsonb), private.inv_controlled(text), private.inv_product(text, text), private.inv_box(text, integer), private.inv_touch(text), private.inv_text(jsonb, text), private.inv_put(public.inv_lots), private.inv_lot_note(public.inv_lots), private.inv_ship(text, integer),
  public.inv_state(text), public.inv_history(text, text, text), public.inv_save_product(text, text, integer, jsonb), public.inv_save_lot(text, text, integer, jsonb), public.inv_move_lot(text, integer, integer, text, text), public.inv_save_box(text, text, integer, jsonb),
  public.inv_set_norm(text, text, integer, boolean), public.inv_check_box(text, integer, boolean, text, numeric), public.inv_save_ship(text, text, integer, jsonb), public.inv_ship_boxes(text, integer, text[], text, boolean, boolean), public.inv_scan(text, text, text, text), public.inv_save_setup(text, integer, text[], integer) from public, anon, authenticated;
grant execute on function public.inv_state(text), public.inv_history(text, text, text), public.inv_save_product(text, text, integer, jsonb), public.inv_save_lot(text, text, integer, jsonb), public.inv_move_lot(text, integer, integer, text, text), public.inv_save_box(text, text, integer, jsonb),
  public.inv_set_norm(text, text, integer, boolean), public.inv_check_box(text, integer, boolean, text, numeric), public.inv_save_ship(text, text, integer, jsonb), public.inv_ship_boxes(text, integer, text[], text, boolean, boolean), public.inv_scan(text, text, text, text), public.inv_save_setup(text, integer, text[], integer) to authenticated;
