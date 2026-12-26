-- „LEMTis dėžė“, bazės serverio pusė. Paleidžiama vieną kartą po bendra.sql.
create table deze.me (
  one boolean primary key default true check (one),
  box integer not null, name text not null, mission_id text not null, team_id text not null, patients boolean not null,
  -- ruosiama: misija įrašyta, bet debesis jos dar neperdavė, todėl keisti negalima
  state text not null default 'ruosiama' check (state in ('ruosiama', 'misijoje', 'grizo', 'pakeista')),
  gen integer not null default 1,
  sent_at timestamptz, error text, error_at timestamptz,
  missed_after bigint   -- atkurta iš kopijos: paskutinis kopijoje buvęs pakeitimas. Kol nesužinota, ko trūksta, nieko nesiunčiama
);
-- Pakeitimų eilė. Įrašas lieka ir išsiųstas, kad būtų galima patikrinti.
create table deze.outbox (seq bigint generated always as identity primary key, tbl text not null, op text not null, row jsonb not null, at timestamptz not null default now(), sent_at timestamptz);
create index outbox_waiting on deze.outbox (seq) where sent_at is null;

create function deze.base_note() returns trigger language plpgsql security definer set search_path = '' set timezone = 'UTC' as $$
begin
  if coalesce(current_setting('deze.apply', true), '') = 'on' then return null; end if;
  insert into deze.outbox (tbl, op, row) values (tg_table_name, case when tg_op = 'DELETE' then 'D' else 'W' end, to_jsonb(case when tg_op = 'DELETE' then old else new end));
  return null;
end $$;
-- Kita misija arba jau grąžinta misija dėžėje nekeičiama
create function deze.base_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare m deze.me; r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); s text := tg_argv[0];
begin
  if coalesce(current_setting('deze.apply', true), '') = 'on' then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into m from deze.me;
  if m.state = 'grizo' then raise exception 'mission_returned'; end if;
  if m.state = 'pakeista' then raise exception 'box_replaced'; end if;
  if m.state is distinct from 'misijoje' then raise exception 'not_started'; end if;
  if r ->> s is distinct from m.mission_id then raise exception 'other_mission'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
-- Nariai, jų dokumentai ir komandos sąrašai tvarkomi tik debesyje: bazėje įrašyti pakeitimai į Lietuvą nepatektų
create function deze.base_cloud_only() returns trigger language plpgsql set search_path = '' as $$ begin raise exception 'only_in_cloud'; end $$;

do $$ declare t deze.tables; n text; begin
  for t in select * from deze.tables loop
    execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.base_lock(%L)', t.name, t.scope);
    execute format('create trigger z_deze_note after insert or update or delete on public.%I for each row execute function deze.base_note()', t.name);
  end loop;
  foreach n in array array['teams', 'team_comp', 'crew', 'crew_cards', 'crew_docs', 'stock_checks', 'clinic_templates'] loop
    execute format('create trigger a_deze_cloud before insert or update or delete on public.%I for each statement execute function deze.base_cloud_only()', n);
  end loop;
end $$;

-- Paskyros sukuriamos prieš įrašant paketą (jas kuria prisijungimo tarnyba), todėl pirma paruošiami kvietimai
create function deze.invite(p jsonb) returns void language plpgsql set search_path = '' as $$
begin
  perform set_config('session_replication_role', 'replica', true);
  insert into public.teams select * from jsonb_populate_record(null::public.teams, p -> 'team') on conflict (id) do nothing;
  insert into public.invites (username, name, team_id, org, sys, must_change)
    select x -> 'user' ->> 'username', x -> 'user' ->> 'name', p -> 'team' ->> 'id', x -> 'user' ->> 'org', (x -> 'place' ->> 'sys')::boolean, true from jsonb_array_elements(p -> 'people') x
    where not exists (select 1 from public.members m where m.user_id = (x -> 'user' ->> 'user_id')::uuid)
  on conflict (username) do nothing;
end $$;
-- Viskas vienu veiksmu: arba įrašoma visa misija, arba nieko. Vykdo dėžės administratorius (supabase_admin), nes išjungiami visi automatiniai veiksmai.
create function deze.load(p jsonb) returns text language plpgsql set search_path = '' as $$
declare d jsonb; r jsonb; team text := p -> 'team' ->> 'id'; mission text := p ->> 'mission'; n text;
begin
  if exists (select 1 from deze.me where state <> 'ruosiama') then raise exception 'box_not_empty'; end if;
  if p ->> 'version' is distinct from deze.version() then raise exception 'other_version'; end if;
  if (p ->> 'demo')::boolean is distinct from (to_regclass('public.demo_aplinka') is not null) then raise exception 'demo_mismatch'; end if;
  perform set_config('session_replication_role', 'replica', true);
  -- paketas imamas iš naujo: senas išvalomas
  delete from deze.outbox; delete from deze.me;
  for n in select name from deze.tables order by sort desc loop execute format('delete from public.%I', n); end loop;
  delete from public.clinic_templates; delete from public.crew_docs; delete from public.stock_checks; delete from public.crew; delete from public.item_rights; delete from public.rights;
  insert into public.teams select * from jsonb_populate_record(null::public.teams, p -> 'team') on conflict (id) do update set name = excluded.name, lang = excluded.lang;
  delete from public.team_comp where team_id = team;
  if jsonb_typeof(p -> 'comp') = 'object' then insert into public.team_comp select * from jsonb_populate_record(null::public.team_comp, p -> 'comp'); end if;
  insert into public.crew select * from jsonb_populate_recordset(null::public.crew, p -> 'crew');
  update public.crew set user_id = null where user_id is not null and not exists (select 1 from public.members m where m.user_id = crew.user_id);
  insert into public.clinic_templates select * from jsonb_populate_recordset(null::public.clinic_templates, p -> 'templates');
  insert into public.crew_docs select * from jsonb_populate_recordset(null::public.crew_docs, p -> 'docs');
  insert into public.stock_checks select * from jsonb_populate_recordset(null::public.stock_checks, p -> 'stock');
  for r in select value from jsonb_array_elements(p -> 'data' -> 0 -> 'rows') loop perform deze.put('module_items', 'W', r, mission); end loop;
  for r in select value from jsonb_array_elements(p -> 'people') loop
    if not exists (select 1 from public.members where user_id = (r -> 'user' ->> 'user_id')::uuid) then raise exception 'no_account: %', r -> 'user' ->> 'username'; end if;
    insert into public.rights select * from jsonb_populate_recordset(null::public.rights, r -> 'rights') on conflict do nothing;
    if jsonb_typeof(r -> 'item') = 'object' then insert into public.item_rights select * from jsonb_populate_record(null::public.item_rights, r -> 'item') on conflict do nothing; end if;
  end loop;
  for d in select value from jsonb_array_elements(p -> 'data') loop
    for r in select value from jsonb_array_elements(d -> 'rows') loop
      perform deze.put(d ->> 'table', 'W', r, mission);
    end loop;
  end loop;
  -- Žurnalų numeriai dėžėje prasideda nuo savo ruožo, kad nesutaptų su debesyje sukurtais
  for n in select t.name from deze.tables t join information_schema.columns c on c.table_schema = 'public' and c.table_name = t.name and c.is_identity = 'YES' loop
    execute format('alter table public.%I alter column id restart with %s', n, (p ->> 'box')::bigint * 1000000000000 + 1);
  end loop;
  insert into deze.me (box, name, mission_id, team_id, patients) values ((p ->> 'box')::int, p ->> 'name', mission, team, (p ->> 'patients')::boolean);
  perform set_config('session_replication_role', 'origin', true);
  return mission;
end $$;

-- Kitas siuntinys: iki 200 pakeitimų ir ne daugiau kaip apie 4 MB (didesnis įrašas, pvz., su dokumento kopija, keliauja vienas).
-- Pacientų įrašai be leidimo nesiunčiami, siunčiami tik dienos skaičiai.
create function deze.next() returns jsonb language sql stable set search_path = '' as $$
  with w as (select o.seq, o.tbl, o.op, o.row from deze.outbox o join deze.tables t on t.name = o.tbl, deze.me m where o.sent_at is null and (m.patients or not t.patient) order by o.seq limit 200),
    s as (select *, sum(octet_length(row::text)) over (order by seq) size, row_number() over (order by seq) i from w),
    x as (select * from s where i = 1 or size <= 4000000)
  select jsonb_build_object('p_gen', (select gen from deze.me), 'p_version', deze.version(),
    'p_waiting', (select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl, deze.me m where o.sent_at is null and (m.patients or not t.patient)) - (select count(*) from x),
    'p_changes', coalesce((select jsonb_agg(jsonb_build_object('seq', seq, 'table', tbl, 'op', op, 'row', row) order by seq) from x), '[]'),
    'p_counts', coalesce((select jsonb_agg(c order by c ->> 'day') from (select jsonb_build_object('day', day, 'all', count(*), 'left', count(*) filter (where status = 'isejo')) c from public.clinic_visits group by day) y), '[]'))
$$;
create function deze.done(p_seqs jsonb) returns integer language plpgsql set search_path = '' as $$
declare n integer;
begin
  update deze.outbox set sent_at = now() where sent_at is null and seq in (select value::bigint from jsonb_array_elements_text(p_seqs));
  get diagnostics n = row_count;
  update deze.me set sent_at = now(), error = null, error_at = null;
  return n;
end $$;
-- ============ Atsarginė dėžė, atkurta iš kopijos ============
-- Kopija gali būti minutės senumo, o debesis per tą minutę galėjo gauti naujesnių pakeitimų.
-- Todėl numeriai pratęsiami su tarpu, kad nauji pakeitimai nebūtų palaikyti jau gautais. Vykdo supabase_admin.
create function deze.restored() returns void language plpgsql set search_path = '' as $$
declare last bigint := coalesce((select max(seq) from deze.outbox), 0); n text; m bigint;
begin
  update deze.me set missed_after = coalesce(missed_after, last), gen = gen + 1;
  execute format('alter table deze.outbox alter column seq restart with %s', last + 1000001);
  for n in select t.name from deze.tables t join information_schema.columns c on c.table_schema = 'public' and c.table_name = t.name and c.is_identity = 'YES' loop
    execute format('select greatest(coalesce(max(id), 0), (select box from deze.me) * 1000000000000) + 1000001 from public.%I', n) into m;
    execute format('alter table public.%I alter column id restart with %s', n, m);
  end loop;
end $$;
create function deze.missed() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_from', greatest(missed_after - 1000, 0), 'p_have', coalesce((select jsonb_agg(seq) from deze.outbox where seq between greatest(missed_after - 1000, 0) and missed_after), '[]')) from deze.me where missed_after is not null
$$;
-- Įrašo tai, ko trūko. Jei tą patį įrašą atkurta dėžė jau pakeitė, lieka jos variantas.
create function deze.recover(p jsonb) returns integer language plpgsql set search_path = '' as $$
declare m deze.me; x jsonb; t deze.tables; v public.clinic_visits; n integer := 0; s bigint;
begin
  select * into strict m from deze.me for update;
  s := greatest(m.missed_after, coalesce((select max((value ->> 'seq')::bigint) from jsonb_array_elements(p)), 0));
  perform set_config('deze.apply', 'on', true);
  for x in select value from jsonb_array_elements(p) loop
    select * into strict t from deze.tables where name = x ->> 'table';
    continue when exists (select 1 from deze.outbox o where o.seq > m.missed_after + 1000000 and o.tbl = t.name and deze.key(t.name, o.row) = x -> 'key');
    if jsonb_typeof(x -> 'row') is distinct from 'object' then
      execute format('delete from public.%I y where deze.key(%L, to_jsonb(y)) = $1', t.name, t.name) using x -> 'key';
    else
      if t.name = 'clinic_visits' then
        v := jsonb_populate_record(null::public.clinic_visits, x -> 'row');
        -- Tą patį dienos numerį atkurta dėžė jau davė kitam pacientui: šis gauna kitą laisvą
        if exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and (c.day = v.day and c.seq = v.seq or c.unknown_no = v.unknown_no)) then
          if exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and c.day = v.day and c.seq = v.seq) then
            v.seq := 1 + greatest((select max(c.seq) from public.clinic_visits c where c.mission_id = v.mission_id and c.day = v.day), (select max((y -> 'row' ->> 'seq')::int) from jsonb_array_elements(p) y where y ->> 'table' = 'clinic_visits' and y -> 'row' ->> 'day' = v.day::text));
            v.no := regexp_replace(v.no, '\d+$', lpad(v.seq::text, greatest(3, length(v.seq::text)), '0'));
          end if;
          if exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and c.unknown_no = v.unknown_no) then
            v.unknown_no := 1 + greatest((select max(c.unknown_no) from public.clinic_visits c where c.mission_id = v.mission_id), (select max((y -> 'row' ->> 'unknown_no')::int) from jsonb_array_elements(p) y where y ->> 'table' = 'clinic_visits'));
          end if;
          s := s + 1;   -- į debesį šis pakeitimas turi patekti anksčiau už naujuosius, todėl dedamas į numerių tarpą
          insert into deze.outbox (seq, tbl, op, row) overriding system value values (s, t.name, 'W', to_jsonb(v));
          x := jsonb_set(x, '{row}', to_jsonb(v));
        end if;
      end if;
      perform deze.put(t.name, 'W', x -> 'row', m.mission_id);
    end if;
    n := n + 1;
  end loop;
  perform set_config('deze.apply', '', true);
  update deze.me set missed_after = null;
  return n;
end $$;
revoke execute on all functions in schema deze from public, anon, authenticated;
