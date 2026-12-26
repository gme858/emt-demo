-- „Misijos serveris“, bazės serverio pusė. Paleidžiama vieną kartą po bendra.sql.
create table deze.me (
  one boolean primary key default true check (one),
  box integer not null, name text not null, mission_id text not null, team_id text not null, patients boolean not null,
  -- ruosiama: misija įrašyta, bet debesis jos dar neperdavė, todėl keisti negalima
  state text not null default 'ruosiama' check (state in ('ruosiama', 'misijoje', 'grizo', 'pakeista')),
  gen integer not null default 1,
  sent_at timestamptz, error text, error_at timestamptz,
  -- fresh_check – kokius debesies duomenis dėžė turi, fresh_at – kada debesis paskutinį kartą patvirtino, kad jie naujausi
  fresh_check text, fresh_at timestamptz,
  -- mygtuko prašymas: perimti arba grazinti; want_told – ar debesis apie jį jau žino, back_at – kada debesis patvirtino grąžinimą
  want text check (want in ('perimti', 'grazinti')), want_by text, want_error text, want_told boolean not null default false, back_at timestamptz,
  missed_after bigint   -- atkurta iš kopijos: paskutinis kopijoje buvęs pakeitimas. Kol nesužinota, ko trūksta, nieko nesiunčiama
);
-- Pakeitimų eilė. Įrašas lieka ir išsiųstas, kad būtų galima patikrinti.
create table deze.outbox (seq bigint generated always as identity primary key, tbl text not null, op text not null, row jsonb not null, at timestamptz not null default now(), sent_at timestamptz);
-- Laikini slaptažodžiai, kurių žmonėms dar neišdalinta (./lemtis.sh paskyros juos išrašo ir ištrina)
create table deze.passwords (username text primary key, pw text not null);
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
-- Nariai, jų dokumentai, teisės ir komandos sąrašai tvarkomi tik debesyje: bazėje įrašyti pakeitimai į Lietuvą nepatektų,
-- o dėžę pasiekęs atnaujinimas juos ištrintų
create function deze.base_cloud_only() returns trigger language plpgsql set search_path = '' as $$ begin
  if coalesce(current_setting('deze.apply', true), '') <> 'on' then raise exception 'only_in_cloud'; end if;
  return null;
end $$;
create function deze.base_no_invite() returns trigger language plpgsql set search_path = '' as $$ begin
  if new.by_user is not null then raise exception 'only_in_cloud'; end if;   -- pakvietė žmogus, o ne pats rinkinys
  return new;
end $$;

do $$ declare t deze.tables; n text; begin
  for t in select * from deze.tables loop
    execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.base_lock(%L)', t.name, t.scope);
    execute format('create trigger z_deze_note after insert or update or delete on public.%I for each row execute function deze.base_note()', t.name);
  end loop;
  foreach n in array array['teams', 'team_comp', 'mission_leads', 'crew', 'crew_cards', 'crew_docs', 'stock_checks', 'clinic_templates', 'rights', 'item_rights'] loop
    execute format('create trigger a_deze_cloud before insert or update or delete on public.%I for each statement execute function deze.base_cloud_only()', n);
  end loop;
end $$;
create trigger a_deze_cloud before update of name, org, username on public.members for each statement execute function deze.base_cloud_only();
create trigger a_deze_cloud before update on public.team_people for each statement execute function deze.base_cloud_only();
create trigger a_deze_invite before insert or update on public.invites for each row execute function deze.base_no_invite();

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
-- Sulygina lentelę su debesies sąrašu. Keičiamos tik pasikeitusios eilutės, kad tuo metu dirbantiems žmonėms netrukdytų.
create function deze.mirror(p_table text, p_rows jsonb) returns void language plpgsql set search_path = '' as $$
declare keys text[] := deze.pk(p_table); same text; sets text; src text := format('jsonb_populate_recordset(null::public.%I, $1) r', p_table);
begin
  p_rows := coalesce(p_rows, '[]');
  same := (select string_agg(format('t.%I = r.%1$I', k), ' and ') from unnest(keys) k);
  select string_agg(format('%I = r.%1$I', column_name), ', ') into sets from information_schema.columns where table_schema = 'public' and table_name = p_table and column_name <> all(keys);
  execute format('delete from public.%I t where not exists (select 1 from %s where %s)', p_table, src, same) using p_rows;
  if sets is not null then execute format('update public.%I t set %s from %s where %s and to_jsonb(t) <> to_jsonb(r)', p_table, sets, src, same) using p_rows; end if;
  execute format('insert into public.%I overriding system value select r.* from %s where not exists (select 1 from public.%1$I t where %3$s)', p_table, src, same) using p_rows;
end $$;
-- Tai, kas tvarkoma debesyje. Dėžėje tai tik kopija, todėl tiesiog sulyginama.
create function deze.put_team(p jsonb) returns void language plpgsql set search_path = '' as $$
declare r jsonb; team text := p -> 'team' ->> 'id';
begin
  if p ->> 'version' is distinct from deze.version() then raise exception 'other_version'; end if;
  if (p ->> 'demo')::boolean is distinct from (to_regclass('public.demo_aplinka') is not null) then raise exception 'demo_mismatch'; end if;
  for r in select value from jsonb_array_elements(p -> 'people') loop
    if not exists (select 1 from public.members where user_id = (r -> 'user' ->> 'user_id')::uuid) then raise exception 'no_account: %', r -> 'user' ->> 'username'; end if;
  end loop;
  insert into public.teams select * from jsonb_populate_record(null::public.teams, p -> 'team') on conflict (id) do update set name = excluded.name, lang = excluded.lang;
  perform deze.mirror('team_comp', case when jsonb_typeof(p -> 'comp') = 'object' then jsonb_build_array(p -> 'comp') end);
  perform deze.mirror('mission_leads', case when jsonb_typeof(p -> 'lead') = 'object' then jsonb_build_array(p -> 'lead') end);
  -- narys gali turėti debesies paskyrą, kurios dėžėje nėra
  perform deze.mirror('crew', (select jsonb_agg(case when exists (select 1 from public.members m where m.user_id::text = x ->> 'user_id') then x else x || '{"user_id": null}' end) from jsonb_array_elements(p -> 'crew') x));
  perform deze.mirror('crew_docs', p -> 'docs');
  perform deze.mirror('stock_checks', p -> 'stock');
  perform deze.mirror('clinic_templates', p -> 'templates');
  perform deze.mirror('rights', (select jsonb_agg(y) from jsonb_array_elements(p -> 'people') x, jsonb_array_elements(x -> 'rights') y));
  perform deze.mirror('item_rights', (select jsonb_agg(x -> 'item') from jsonb_array_elements(p -> 'people') x where jsonb_typeof(x -> 'item') = 'object'));
  update public.members m set name = u.name, org = u.org from jsonb_array_elements(p -> 'people') x, jsonb_populate_record(null::public.members, x -> 'user') u
    where m.user_id = u.user_id and (m.name, m.org) is distinct from (u.name, u.org);
  -- kam prieiga debesyje atimta, tas nebeprisijungia ir dėžėje
  update public.team_people t set active = y.active, sys = y.sys from (select m.user_id, u.user_id is not null active, coalesce(u.sys, false) sys from public.members m
      left join (select (x -> 'place' ->> 'user_id')::uuid user_id, (x -> 'place' ->> 'sys')::boolean sys from jsonb_array_elements(p -> 'people') x) u using (user_id)) y
    where t.team_id = team and t.user_id = y.user_id and (t.active, t.sys) is distinct from (y.active, y.sys);
end $$;
-- Viskas vienu veiksmu: arba įrašoma visa misija, arba nieko. Vykdo dėžės administratorius (supabase_admin), nes išjungiami visi automatiniai veiksmai.
-- Kol misija neperduota, kartojama kaskart, kai debesyje kas nors pasikeičia.
create function deze.load(p jsonb) returns void language plpgsql set search_path = '' as $$
declare d jsonb; r jsonb; mission text := p ->> 'mission'; n text; was deze.me;
begin
  if exists (select 1 from deze.me where state <> 'ruosiama') then raise exception 'box_not_empty'; end if;
  perform set_config('session_replication_role', 'replica', true);
  select * into was from deze.me for update;
  delete from deze.outbox; delete from deze.me;
  for n in select name from deze.tables order by sort desc loop execute format('delete from public.%I', n); end loop;
  perform deze.put_team(p);
  for d in select value from jsonb_array_elements(p -> 'data') loop
    for r in select value from jsonb_array_elements(d -> 'rows') loop
      perform deze.put(d ->> 'table', 'W', r, mission);
    end loop;
  end loop;
  -- Žurnalų numeriai dėžėje prasideda nuo savo ruožo, kad nesutaptų su debesyje sukurtais
  for n in select t.name from deze.tables t join information_schema.columns c on c.table_schema = 'public' and c.table_name = t.name and c.is_identity = 'YES' loop
    execute format('alter table public.%I alter column id restart with %s', n, (p ->> 'box')::bigint * 1000000000000 + 1);
  end loop;
  insert into deze.me (box, name, mission_id, team_id, patients, want, want_by, want_error, want_told, fresh_check, fresh_at) values ((p ->> 'box')::int, p ->> 'name', mission, p -> 'team' ->> 'id', (p ->> 'patients')::boolean,
    was.want, was.want_by, was.want_error, coalesce(was.want_told, false), p ->> 'check', now());
end $$;
-- Misijos metu iš debesies ateina tik tai, kas tvarkoma debesyje; misijos įrašai neliečiami
create function deze.refresh(p jsonb) returns void language plpgsql set search_path = '' as $$
begin
  perform 1 from deze.me where state = 'misijoje' and mission_id = p ->> 'mission' for update;
  if not found then raise exception 'wrong_mission'; end if;
  perform set_config('session_replication_role', 'replica', true);
  perform deze.put_team(p);
  update deze.me set fresh_check = p ->> 'check', fresh_at = now();
end $$;
create function deze.ask() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', coalesce((select gen from deze.me), 1), 'p_version', deze.version(), 'p_check', (select fresh_check from deze.me))
$$;
-- Langams: kurio laiko duomenis žmogus mato. Debesyje ta pati funkcija pasako, kada atsiliepė dėžė.
create function public.base_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  return (select jsonb_build_object('here', true, 'linked', m.box > 0, 'name', m.name, 'state', m.state, 'now', now(), 'sent_at', m.sent_at, 'fresh_at', m.fresh_at,
    'mission', (select i.name from public.module_items i where i.id = p_id), 'may', m.box > 0 and deze.may(p_id), 'can_ask', true, 'want', m.want, 'want_by', m.want_by, 'want_error', m.want_error, 'back_at', m.back_at,
    'waiting', (select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl where o.sent_at is null and (m.patients or not t.patient))) from deze.me m where m.mission_id = p_id);
end $$;
-- Misiją perduoti ir grąžinti gali jos vadovas ir sistemos administratorius
create function deze.may(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.boss(p_id) or exists (select 1 from public.module_items i where i.id = p_id and i.module = 'mis' and private.is_sys(i.team_id))
$$;
-- Prašymas perduoti ar grąžinti misiją (null – atšaukti). Įvykdo siuntejas, kai yra ryšys.
create function public.base_ask(p_id text, p_want text) returns void language plpgsql security definer set search_path = '' as $$
declare m deze.me;
begin
  perform private.need(deze.may(p_id), 'denied');
  select * into m from deze.me where mission_id = p_id for update;
  perform private.need(m.box > 0 and m.state in ('ruosiama', 'misijoje') and (p_want is null or (p_want = 'perimti' and m.state = 'ruosiama') or (p_want = 'grazinti' and m.state = 'misijoje')), 'box_state');
  update deze.me set want = p_want, want_by = case when p_want is not null then private.name_of(auth.uid()) end, want_error = null, want_told = false where mission_id = p_id;
end $$;
revoke execute on function public.base_state(text), public.base_ask(text, text) from public, anon;
grant execute on function public.base_state(text), public.base_ask(text, text) to authenticated;
create function deze.note() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_want', want, 'p_by', want_by, 'p_error', want_error) from deze.me where not want_told and state in ('ruosiama', 'misijoje')
$$;
-- Prieš grąžinant dėžė užrakinama. Palaukiama jau pradėtų įrašų; jei tarp jų buvo naujas, grąžina false ir pirma išsiunčiama.
create function deze.finish_lock() returns boolean language plpgsql set search_path = '' as $$
declare n text;
begin
  for n in select name from deze.tables order by sort loop execute format('lock table public.%I in share row exclusive mode', n); end loop;
  if exists (select 1 from deze.outbox o join deze.tables t on t.name = o.tbl, deze.me m where o.sent_at is null and (m.patients or not t.patient)) then return false; end if;
  update deze.me set state = 'grizo', back_at = null where state = 'misijoje';
  return found;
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
  -- dar neperduotai misijai to nereikia: ji iš debesies paimama iš naujo
  update deze.me set missed_after = coalesce(missed_after, last), gen = gen + 1 where state <> 'ruosiama';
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
declare m deze.me; x jsonb; t deze.tables; v public.clinic_visits; fix jsonb; n integer := 0; s bigint;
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
          fix := to_jsonb(v);
        end if;
      elsif t.name = 'mission_events' then   -- laiško numeris jau duotas kitam laiškui
        if x -> 'row' ->> 'kind' = 'mail' and exists (select 1 from public.mission_events e where e.kind = 'mail' and e.id <> x -> 'row' ->> 'id' and e.dir = x -> 'row' ->> 'dir' and e.no = (x -> 'row' ->> 'no')::int) then
          fix := x -> 'row' || jsonb_build_object('no', 1 + greatest((select max(e.no) from public.mission_events e where e.kind = 'mail' and e.dir = x -> 'row' ->> 'dir'),
            (select max((y -> 'row' ->> 'no')::int) from jsonb_array_elements(p) y where y ->> 'table' = 'mission_events' and y -> 'row' ->> 'dir' = x -> 'row' ->> 'dir')));
        end if;
      elsif t.name = 'away' then   -- žmogus vienu metu yra vienoje vietoje: galioja naujesnis įrašas
        if x -> 'row' ->> 'ended_at' is null and exists (select 1 from public.away a where a.ended_at is null and a.id <> (x -> 'row' ->> 'id')::bigint and a.crew_id = x -> 'row' ->> 'crew_id') then
          fix := x -> 'row' || jsonb_build_object('ended_at', now(), 'ended_how', 'next');
        end if;
      elsif t.name = 'mission_duty' then
        if x -> 'row' ->> 'to_at' is null and exists (select 1 from public.mission_duty d where d.to_at is null and d.id <> (x -> 'row' ->> 'id')::bigint and d.user_id::text = x -> 'row' ->> 'user_id') then
          fix := x -> 'row' || jsonb_build_object('to_at', now());
        end if;
      end if;
      if fix is not null then
        s := s + 1;   -- į debesį šis pakeitimas turi patekti anksčiau už naujuosius, todėl dedamas į numerių tarpą
        insert into deze.outbox (seq, tbl, op, row) overriding system value values (s, t.name, 'W', fix);
        x := jsonb_set(x, '{row}', fix); fix := null;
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
