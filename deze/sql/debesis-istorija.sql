-- „LEMTis dėžė“, debesies pusė: sinchronizavimo istorija. Paleidžiama vieną kartą po debesis.sql; dėžėse nieko keisti nereikia.
-- Saugoma tik kada, kuria kryptimi ir kiek kokios rūšies įrašų keliavo. Vardų ir turinio čia nėra.
create table deze.syncs (
  id bigint generated always as identity primary key,
  box integer not null references deze.boxes(id),
  at timestamptz not null default now(),
  dir text not null check (dir in ('is_dezes', 'i_deze')),
  first boolean not null default false,   -- visa misija įrašyta pirmą kartą
  items jsonb not null                     -- {"lentelė": kiek įrašų}
);
create index syncs_box on deze.syncs (box, id desc);
-- Ką dėžė jau turi: tik eilučių kontrolinės sumos, kad būtų galima suskaičiuoti pasikeitusias
create table deze.synced (box integer primary key references deze.boxes(id), parts jsonb not null);
alter table deze.syncs enable row level security;
alter table deze.synced enable row level security;

create function deze.sync_note(p_box integer, p_dir text, p_items jsonb, p_first boolean default false) returns void language plpgsql set search_path = '' as $$
declare s deze.syncs;
begin
  if p_items is null or p_items = '{}' then return; end if;
  -- vieno siuntimo dalys (ne daugiau kaip 200 pakeitimų kiekviena) rodomos kartu
  select * into s from deze.syncs where box = p_box order by id desc limit 1;
  if s.dir = p_dir and not s.first and not p_first and s.at > now() - interval '30 seconds' then
    update deze.syncs set at = now(), items = (select jsonb_object_agg(k, coalesce((s.items ->> k)::int, 0) + coalesce((p_items ->> k)::int, 0)) from jsonb_object_keys(s.items || p_items) k) where id = s.id;
  else
    insert into deze.syncs (box, dir, first, items) values (p_box, p_dir, p_first, p_items);
    delete from deze.syncs where box = p_box and id not in (select x.id from deze.syncs x where x.box = p_box order by x.id desc limit 200);
  end if;
end $$;

-- Iš dėžės: pakartoti siuntiniai į deze.received nepatenka, todėl ir čia neskaičiuojami
create function deze.sync_in() returns trigger language plpgsql security definer set search_path = '' as $$
declare b integer;
begin
  for b in select distinct box from fresh loop
    perform deze.sync_note(b, 'is_dezes', (select jsonb_object_agg(tbl, n) from (select tbl, count(distinct key) n from fresh where box = b group by tbl) x));
  end loop;
  return null;
end $$;
create trigger sync_in after insert on deze.received referencing new table as fresh for each statement execute function deze.sync_in();

create function deze.sync_parts(b deze.boxes) returns jsonb language sql stable security definer set search_path = '' as $$
  with p as (select case when b.state = 'ruosiama' then deze.package(b) else deze.team_part(b) end j),
    rows as (select k part, x.value r from p, unnest(array['crew', 'docs', 'stock', 'templates', 'people']) k, jsonb_array_elements(p.j -> k) x
      union all select 'comp', x from p, unnest(array[p.j -> 'team', p.j -> 'comp']) x where jsonb_typeof(x) = 'object'
      union all select t.value ->> 'table', x.value from p, jsonb_array_elements(coalesce(p.j -> 'data', '[]')) t, jsonb_array_elements(t.value -> 'rows') x)
  select coalesce(jsonb_object_agg(part, h), '{}') from (select part, jsonb_agg(md5(r::text) order by md5(r::text)) h from rows group by part) y
$$;
-- Į dėžę: kai ji patvirtina, kad turi naujausius debesies duomenis, suskaičiuojama, kiek jų pasikeitė nuo praėjusio karto
create function deze.sync_out() returns trigger language plpgsql security definer set search_path = '' as $$
declare was jsonb; parts jsonb;
begin
  if new.fresh_at is distinct from old.fresh_at then
    parts := deze.sync_parts(new);
    select s.parts into was from deze.synced s where box = new.id;
    if was is distinct from parts then
      perform deze.sync_note(new.id, 'i_deze', (select jsonb_object_agg(k, n) from (
          select k, (select count(*) from jsonb_array_elements_text(coalesce(parts -> k, '[]')) h where not coalesce(was -> k, '[]') ? h)
            + greatest(0, jsonb_array_length(coalesce(was -> k, '[]')) - jsonb_array_length(coalesce(parts -> k, '[]'))) n
          from jsonb_object_keys(coalesce(was, '{}') || parts) k
          -- perdavus misiją jos pačios įrašai iš debesies nebekeliauja
          where new.state = 'ruosiama' or k in ('crew', 'docs', 'stock', 'templates', 'people', 'comp')) x where n > 0), was is null);
      insert into deze.synced values (new.id, parts) on conflict (box) do update set parts = excluded.parts;
    end if;
  end if;
  -- kortelės be leidimo nekeliauja, bet naujų pacientų skaičius žinomas
  if not new.patients and new.counts is distinct from old.counts then
    perform deze.sync_note(new.id, 'is_dezes', (select jsonb_build_object('patients', n) from (select coalesce((select sum((x ->> 'all')::int) from jsonb_array_elements(new.counts) x), 0) - coalesce((select sum((x ->> 'all')::int) from jsonb_array_elements(old.counts) x), 0) n) y where n > 0));
  end if;
  return null;
end $$;
create trigger sync_out after update on deze.boxes for each row execute function deze.sync_out();
-- Jau susietų dėžių dabartinė būsena: pirmas įkėlimas buvo anksčiau, todėl istorijoje jo nebus
insert into deze.synced select b.id, deze.sync_parts(b) from deze.boxes b where b.state in ('ruosiama', 'misijoje') and b.fresh_at is not null;

-- Administravimo langui: kiekvienos dėžės 20 naujausių sinchronizavimų, kai kas nors keliavo
create function public.base_syncs(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return coalesce((select jsonb_object_agg(b.id, (select coalesce(jsonb_agg(jsonb_build_object('at', s.at, 'dir', s.dir, 'first', s.first, 'items', s.items) order by s.id desc), '[]')
    from (select * from deze.syncs where box = b.id order by id desc limit 20) s)) from deze.boxes b where b.team_id = p_team), '{}');
end $$;
revoke execute on all functions in schema deze from public, anon, authenticated;
revoke execute on function public.base_syncs(text) from public, anon, authenticated;
grant execute on function public.base_syncs(text) to authenticated;
