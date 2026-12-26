-- „Misijos serveris“, abi pusės: misija perduodama ne visa iš karto, o dalimis. Serveryje paleidžiama po bendra.sql, debesyje – prieš debesis-dalys.sql.
--
-- Pagrindinė taisyklė lieka: kiekvieną dalį vienu metu keičia tik viena pusė.
--   mis – Administravimas: misijos duomenys ir eiga, rotacijos, komandos sudarymas
--   vei – Veikla vietoje: išvykos ir budėjimas, trumpi išėjimai, užduotys, įvykiai ir incidentai
--   kli – Klinika
--   log – misijos žurnalas: jį pildo abi pusės, įrašai tik pridedami, serverio įrašai turi savo numerių ruožą
alter table deze.tables add column part text not null default 'mis' check (part in ('mis', 'vei', 'kli', 'log'));
update deze.tables set part = case when name in ('clinics', 'clinic_staff', 'clinic_visits', 'clinic_log') then 'kli' when name = 'mission_log' then 'log'
  when name in ('module_items', 'missions', 'callouts', 'rotations', 'rotation_answers', 'team_sheets', 'team_picks', 'team_notices', 'rotation_locks', 'team_changes') then 'mis' else 'vei' end where true;
alter table deze.tables alter column part drop default;   -- nauja lentelė privalo turėti dalį

create function deze.all_parts() returns text[] language sql immutable set search_path = '' as $$ select array['mis', 'vei', 'kli'] $$;
create function deze.plus(a text[], b text[]) returns text[] language sql immutable set search_path = '' as $$ select coalesce(array_agg(x order by array_position(deze.all_parts(), x)), '{}') from (select unnest(a) x union select unnest(b)) y $$;
create function deze.minus(a text[], b text[]) returns text[] language sql immutable set search_path = '' as $$ select coalesce(array_agg(x order by array_position(deze.all_parts(), x)), '{}') from unnest(a) x where x <> all(b) $$;
-- Tušti ar nežinomi dalių pavadinimai nepriimami, null reiškia visas dalis
create function deze.good_parts(p text[]) returns text[] language plpgsql immutable set search_path = '' as $$ begin
  p := deze.plus(coalesce(p, deze.all_parts()), '{}');
  if p = '{}' or not p <@ deze.all_parts() then raise exception 'bad_request'; end if;
  return p;
end $$;

-- „dalys“ – duomenų perdavimo tvarkos žyma: su ankstesne tvarka įdiegti serveriai nebetinka
create or replace function deze.version() returns text language sql stable set search_path = '' as $$
  select md5('dalys|' || string_agg(c.table_name || '.' || c.column_name || ':' || c.data_type, ',' order by c.table_name collate "C", c.column_name collate "C"))
  from information_schema.columns c
  where c.table_schema = 'public' and c.table_name in (select name from deze.tables union all select unnest(array['teams', 'members', 'team_people', 'rights', 'item_rights', 'crew', 'crew_docs', 'stock_checks', 'team_comp', 'clinic_templates']))
$$;

create function deze.hash(p_row jsonb) returns text language sql immutable set search_path = '' as $$ select md5(p_row::text) $$;
-- Misijos dalies eilutės: raktas ir kontrolinė suma, prireikus ir pati eilutė
create function deze.rows(p_mission text, p_table text, p_full boolean) returns table (k jsonb, h text, r jsonb) language plpgsql stable set search_path = '' set timezone = 'UTC' as $$
declare s text := (select scope from deze.tables where name = p_table);
begin
  return query execute format('select deze.key(%L, j), deze.hash(j), case when $2 then j end from (select to_jsonb(x) j from public.%I x where x.%I = $1) y', p_table, p_table, s) using p_mission, p_full;
end $$;
-- Prieš grąžinant palyginamos grąžinamos dalys. Iš bendro žurnalo – tik serverio įrašai (p_box).
drop function deze.sums(text, boolean);
create function deze.sums(p_mission text, p_patients boolean, p_parts text[] default null, p_box integer default null) returns jsonb language plpgsql stable set search_path = '' set timezone = 'UTC' as $$
declare t deze.tables; res jsonb := '{}'; one jsonb;
begin
  for t in select * from deze.tables where (p_patients or not patient) and (p_parts is null or part = any(p_parts) or part = 'log') order by sort loop
    execute format('select jsonb_build_object(''n'', count(*), ''sum'', coalesce(md5(string_agg(h, '''' order by h)), '''')) from (select md5(to_jsonb(x)::text) h from public.%I x where x.%I = $1 %s) y', t.name, t.scope,
      case when t.part = 'log' and p_box is not null then format('and x.id between %s and %s', deze.first_id(p_box), deze.first_id(p_box + 1) - 1) else '' end) into one using p_mission;
    res := res || jsonb_build_object(t.name, one);
  end loop;
  return res;
end $$;
-- Serverio kuriamų numerių ruožo pradžia
create function deze.first_id(p_box integer) returns bigint language sql immutable set search_path = '' as $$ select p_box::bigint * 1000000000000 $$;

-- Kaip įrašą pavadinti žmogui. Pacientas – tik kortelės numeris.
create function deze.title(p_table text, p_row jsonb) returns text language sql stable set search_path = '' as $$
  select left(coalesce(nullif(concat_ws(', ', case when p_table = 'clinic_visits' then p_row ->> 'no' end,
    case when p_row ? 'no' and p_table in ('rotations', 'rotation_answers', 'team_sheets', 'team_picks', 'rotation_locks', 'team_changes') then '#' || (p_row ->> 'no') end,
    (select c.name from public.crew c where c.id = coalesce(p_row ->> 'crew_id', p_row ->> 'crew')), (select m.name from public.members m where m.user_id::text = p_row ->> 'user_id' and not p_row ? 'crew_id'),
    case when p_table not in ('clinic_visits', 'clinics', 'clinic_staff') then coalesce(p_row ->> 'subject', p_row ->> 'name', p_row ->> 'what', p_row ->> 'place') end), ''), ''), 120)
$$;
-- Kas dalyje pasikeitė nuo įsimintos būsenos. p_base: {"lentelė": {"raktas": kontrolinė suma}}. op: N – naujas, W – pakeistas, D – ištrintas.
create function deze.base_of(p_mission text, p_part text, p_patients boolean) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_object_agg(t.name, coalesce((select jsonb_object_agg(x.k::text, x.h) from deze.rows(p_mission, t.name, false) x), '{}')), '{}') from deze.tables t where t.part = p_part and (p_patients or not t.patient)
$$;
create function deze.diff(p_mission text, p_part text, p_patients boolean, p_base jsonb) returns table (t text, k jsonb, op text, r jsonb) language sql stable set search_path = '' as $$
  select a.name, x.k, case when p_base -> a.name ? x.k::text then 'W' else 'N' end, x.r from deze.tables a, deze.rows(p_mission, a.name, true) x
    where a.part = p_part and (p_patients or not a.patient) and p_base -> a.name ->> x.k::text is distinct from x.h
  union all select a.name, y.key::jsonb, 'D', null from deze.tables a, jsonb_each(coalesce(p_base -> a.name, '{}')) y
    where a.part = p_part and (p_patients or not a.patient) and not exists (select 1 from deze.rows(p_mission, a.name, false) x where x.k = y.key::jsonb)
$$;
-- Kada išvykstama; po misijos nebeaktualu
create function deze.leave_on(p_id text) returns date language sql stable security definer set search_path = '' as $$
  select min(r.starts_on) from public.rotations r join public.missions m on m.id = r.mission_id where r.mission_id = p_id and m.stage <> 'po'
$$;
-- Dviejų variantų nesutapimas: nepasirinktas variantas neištrinamas, o padedamas čia
create table deze.set_aside (id bigint generated always as identity primary key, at timestamptz not null default now(), mission_id text not null, side text not null check (side in ('serveris', 'debesis')), tbl text not null, key jsonb not null, row jsonb);
alter table deze.set_aside enable row level security;

revoke execute on all functions in schema deze from public, anon, authenticated;
