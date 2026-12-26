-- „LEMTis dėžė“: misijos duomenų perdavimas tarp debesies ir bazės serverio.
-- Šis failas vienodas abiem pusėms. Po jo debesyje paleidžiamas debesis.sql, dėžėje – baze.sql.
--
-- Pagrindinė taisyklė: kiekvienu metu misijos duomenis keičia tik viena pusė.
--   Kol dėžė misijoje, debesis tos misijos keisti neleidžia (mission_at_base).
--   Grįžus ir sutikrinus duomenis, keisti neleidžia dėžė (mission_returned).
create schema deze;
revoke all on schema deze from public;

-- Kas keliauja iš dėžės į debesį: tik vienos misijos įrašai. scope – stulpelis, kuriame yra misijos numeris.
-- log – žurnalas: įrašai tik pridedami. patient – pacientų duomenys, jie siunčiami tik atskirai leidus.
-- Komandai bendrų dalykų (nariai, sudėtis, kortelės laukai) čia nėra: jie keičiami tik debesyje, todėl kelios
-- tos pačios komandos dėžės skirtingose misijose viena kitai netrukdo.
create table deze.tables (name text primary key, sort smallint not null unique, scope text not null, log boolean not null default false, patient boolean not null default false);
insert into deze.tables values
  ('module_items', 1, 'id', false, false),
  ('missions', 2, 'id', false, false),
  ('mission_log', 3, 'mission_id', true, false),
  ('callouts', 4, 'mission_id', true, false),
  ('rotations', 5, 'mission_id', false, false),
  ('rotation_answers', 6, 'mission_id', false, false),
  ('team_sheets', 7, 'mission_id', false, false),
  ('team_picks', 8, 'mission_id', false, false),
  ('team_notices', 9, 'mission_id', true, false),
  ('clinics', 10, 'mission_id', false, false),
  ('clinic_staff', 11, 'mission_id', false, false),
  ('clinic_visits', 12, 'mission_id', false, true),
  ('clinic_log', 13, 'mission_id', true, true),
  ('rotation_locks', 14, 'mission_id', false, false),
  ('team_changes', 15, 'mission_id', false, false),
  ('outing_rules', 16, 'mission_id', false, false),
  ('mission_duty', 17, 'mission_id', false, false),
  ('outings', 18, 'mission_id', false, false),
  ('outing_people', 19, 'mission_id', false, false),
  ('outing_events', 20, 'mission_id', true, false),
  ('away_rules', 21, 'mission_id', false, false),
  ('away', 22, 'mission_id', false, false),
  ('mission_jobs', 23, 'mission_id', false, false),
  ('mission_job_marks', 24, 'mission_id', false, false),
  ('mission_events', 25, 'mission_id', false, false),
  ('mission_event_old', 26, 'mission_id', true, false),
  ('mission_incidents', 27, 'mission_id', false, false),
  ('mission_incident_notes', 28, 'mission_id', true, false);

-- Ar abi pusės naudoja tą pačią LEMTis versiją: skiriantis lentelėms duomenų perduoti negalima
create function deze.version() returns text language sql stable set search_path = '' as $$
  select md5(string_agg(c.table_name || '.' || c.column_name || ':' || c.data_type, ',' order by c.table_name collate "C", c.column_name collate "C"))
  from information_schema.columns c
  where c.table_schema = 'public' and c.table_name in (select name from deze.tables union all select unnest(array['teams', 'members', 'team_people', 'rights', 'item_rights', 'crew', 'crew_docs', 'stock_checks', 'team_comp', 'clinic_templates']))
$$;

create function deze.pk(p_table text) returns text[] language sql stable set search_path = '' as $$
  select array_agg(a.attname::text order by a.attnum) from pg_catalog.pg_constraint c join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
  where c.contype = 'p' and c.conrelid = ('public.' || quote_ident(p_table))::regclass
$$;

create function deze.key(p_table text, p_row jsonb) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_object_agg(k, p_row -> k) from unnest(deze.pk(p_table)) k
$$;

-- Įrašo vieną eilutę. p_scope – misija, kuriai eilutė privalo priklausyti.
-- Pirma bandoma pakeisti, tik tada kurti: kuriant veikia automatiniai veiksmai (pvz., įrašoma standartinė sudėtis).
create function deze.put(p_table text, p_op text, p_row jsonb, p_scope text) returns void language plpgsql set search_path = '' as $$
declare t deze.tables; keys text[] := deze.pk(p_table); cols text; sets text; same text; n integer;
begin
  select * into strict t from deze.tables where name = p_table;
  if p_row ->> t.scope is distinct from p_scope then raise exception 'wrong_mission'; end if;
  if t.log and p_op = 'D' then raise exception 'log_locked'; end if;
  select string_agg(quote_ident(column_name), ', ' order by ordinal_position), string_agg(format('%I = r.%1$I', column_name), ', ' order by ordinal_position) filter (where column_name <> all(keys))
    into cols, sets from information_schema.columns where table_schema = 'public' and table_name = p_table;
  same := (select string_agg(format('t.%I = r.%1$I', k), ' and ') from unnest(keys) k) || format(' and t.%I = $2', t.scope);
  if p_op = 'D' then
    execute format('delete from public.%I t using jsonb_populate_record(null::public.%1$I, $1) r where %s', p_table, same) using p_row, p_scope;
    return;
  end if;
  if not t.log then
    execute format('update public.%I t set %s from jsonb_populate_record(null::public.%1$I, $1) r where %3$s', p_table, sets, same) using p_row, p_scope;
    get diagnostics n = row_count;
    if n > 0 then return; end if;
  end if;
  execute format('insert into public.%I (%s) overriding system value select %2$s from jsonb_populate_record(null::public.%1$I, $1) %3$s', p_table, cols,
    case when t.log then 'on conflict (' || (select string_agg(quote_ident(k), ', ') from unnest(keys) k) || ') do nothing' else '' end) using p_row;
end $$;

-- Kiek įrašų ir ar jie visiškai vienodi: abi pusės suskaičiuoja ir palygina prieš grąžinant misiją
create function deze.sums(p_mission text, p_patients boolean) returns jsonb language plpgsql stable set search_path = '' set timezone = 'UTC' as $$
declare t deze.tables; res jsonb := '{}'; one jsonb;
begin
  for t in select * from deze.tables where p_patients or not patient order by sort loop
    execute format('select jsonb_build_object(''n'', count(*), ''sum'', coalesce(md5(string_agg(h, '''' order by h)), '''')) from (select md5(to_jsonb(x)::text) h from public.%I x where x.%I = $1) y', t.name, t.scope)
      into one using p_mission;
    res := res || jsonb_build_object(t.name, one);
  end loop;
  return res;
end $$;
-- Misijos žurnale matyti, kada dėžė ruošta ar prarasta
alter table public.mission_log drop constraint mission_log_action_check;
alter table public.mission_log add constraint mission_log_action_check check (action in ('created', 'edited', 'stage', 'rotation', 'callout', 'base_prepared', 'base_lost'));
-- Iš kitos pusės atėjusi išvyka trumpų išėjimų pati neužbaigia: jų pabaiga atkeliauja atskirai, su tikru laiku ir vardu
create or replace trigger outings_away after update on public.outings for each row
  when (new.state = 'out' and old.state <> 'out' and coalesce(current_setting('deze.apply', true), '') <> 'on') execute function private.away_left();

revoke execute on all functions in schema deze from public, anon, authenticated;
