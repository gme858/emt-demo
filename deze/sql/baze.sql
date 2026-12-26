-- „Misijos serveris“, bazės serverio pusė. Paleidžiama vieną kartą po bendra-dalys.sql.
create table deze.me (
  one boolean primary key default true check (one),
  box integer not null, name text not null, mission_id text not null, team_id text not null, patients boolean not null,
  -- parts – dalys, kurias debesis perdavė šiam serveriui; back – dalys, kurios grąžinamos: keisti nebegalima, laukiama debesies patvirtinimo.
  -- Dar yra deze.claims – dalys, pradėtos keisti be ryšio. Visa kita čia yra tik debesies kopija.
  parts text[] not null default '{}', back text[] not null default '{}',
  -- ruosiama: serveris nieko nekeičia, misijoje: keičia bent vieną dalį (nustatoma pagal dalis), pakeista: darbą perėmė kitas serveris
  state text not null default 'ruosiama' check (state in ('ruosiama', 'misijoje', 'pakeista')),
  gen integer not null default 1,   -- 0: įvestas naujas kodas, numerį pasakys debesis
  sent_at timestamptz, error text, error_at timestamptz,
  -- fresh_check – kokius debesies duomenis dėžė turi, fresh_at – kada debesis paskutinį kartą patvirtino, kad jie naujausi
  fresh_check text, fresh_at timestamptz,
  have jsonb not null default '{}',                    -- debesies lentelių sumos: ką serveris jau turi
  seen_at timestamptz, left_at timestamptz,            -- paskutinis debesies atsakymas; kada pirmą kartą kas nors perimta
  clash jsonb not null default '[]',                   -- be ryšio abiejose pusėse keistos dalys, dėl kurių laukiama žmogaus sprendimo
  clinic_out boolean not null default false,           -- klinika grąžinta be kortelių, todėl vėl perimti jos negalima
  -- mygtuko prašymas ir dalys, kurioms jis skirtas; want_told – ar debesis apie jį jau žino, back_at – kada debesis patvirtino grąžinimą
  want text check (want in ('perimti', 'grazinti', 'serveris', 'debesis')), want_parts text[] not null default '{}', want_by text, want_error text, want_told boolean not null default false, back_at timestamptz,
  missed_after bigint   -- atkurta iš kopijos: paskutinis kopijoje buvęs pakeitimas. Kol nesužinota, ko trūksta, nieko nesiunčiama
);
-- Dalys, kurias misijos vadovas pradėjo keisti nesant ryšio. base – kaip jos atrodė tuo metu: pagal tai ryšiui grįžus matyti, kas keista kurioje pusėje.
create table deze.claims (part text primary key check (part in ('mis', 'vei', 'kli')), at timestamptz not null default now(), by_name text not null, base jsonb not null);
create function deze.me_state() returns trigger language plpgsql set search_path = '' as $$ begin
  if new.state <> 'pakeista' then new.state := case when new.parts || new.back = '{}' and not exists (select 1 from deze.claims) then 'ruosiama' else 'misijoje' end; end if;
  if new.state = 'misijoje' then new.left_at := coalesce(new.left_at, now()); end if;
  return new;
end $$;
create trigger me_state before insert or update on deze.me for each row execute function deze.me_state();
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
-- Kita misija arba debesyje keičiama dalis serveryje nekeičiama
create function deze.base_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare m deze.me; r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); p text;
begin
  if coalesce(current_setting('deze.apply', true), '') = 'on' then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into m from deze.me; select part into p from deze.tables where name = tg_table_name;
  if m.state = 'pakeista' then raise exception 'box_replaced'; end if;
  if m.state is distinct from 'misijoje' then raise exception 'not_started'; end if;
  if r ->> tg_argv[0] is distinct from m.mission_id then raise exception 'other_mission'; end if;
  if p <> 'log' and p <> all(m.parts) and not exists (select 1 from deze.claims c where c.part = p) then raise exception 'part_in_cloud'; end if;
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
  begin
  execute format('delete from public.%I t where not exists (select 1 from %s where %s)', p_table, src, same) using p_rows;
  if sets is not null then execute format('update public.%I t set %s from %s where %s and to_jsonb(t) <> to_jsonb(r)', p_table, sets, src, same) using p_rows; end if;
  execute format('insert into public.%I overriding system value select r.* from %s where not exists (select 1 from public.%1$I t where %3$s)', p_table, src, same) using p_rows;
  exception when unique_violation then   -- eilutės susikeitė reikšmėmis, kurios negali kartotis: lentelė įrašoma iš naujo
    execute format('delete from public.%I where true', p_table); execute format('insert into public.%I overriding system value select r.* from %s', p_table, src) using p_rows;
  end;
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
-- Debesies atsakymas įrašomas vienu veiksmu. Vykdo supabase_admin, nes išjungiami visi automatiniai veiksmai.
-- Dalys, kurias keičia pats serveris, neliečiamos; kitos sulyginamos su debesimi.
create function deze.refresh(p jsonb) returns void language plpgsql set search_path = '' as $$
declare m deze.me; d jsonb; r jsonb; t deze.tables; n text; held text[]; x text;
begin
  select * into m from deze.me for update;
  if not (p ->> 'same')::boolean then
    perform set_config('session_replication_role', 'replica', true);
    if m.box is distinct from (p ->> 'box')::int then   -- pirmas kartas arba naujas kodas
      if m.state <> 'ruosiama' then raise exception 'box_not_empty'; end if;
      -- kortelės, kurios į debesį nesiųstos, yra tik čia
      if not m.patients and exists (select 1 from public.clinic_visits) then raise exception 'cards_only_here'; end if;
      delete from deze.outbox where true; delete from deze.me where true;
      for n in select name from deze.tables order by sort desc loop execute format('delete from public.%I where true', n); end loop;
      -- Žurnalų numeriai serveryje prasideda nuo savo ruožo, kad nesutaptų su debesyje sukurtais
      for n in select a.name from deze.tables a join information_schema.columns c on c.table_schema = 'public' and c.table_name = a.name and c.is_identity = 'YES' loop
        execute format('alter table public.%I alter column id restart with %s', n, deze.first_id((p ->> 'box')::int) + 1);
      end loop;
      insert into deze.me (box, name, mission_id, team_id, patients) values ((p ->> 'box')::int, p ->> 'name', p ->> 'mission', p -> 'team' ->> 'id', (p ->> 'patients')::boolean) returning * into m;
    end if;
    perform deze.put_team(p);
    held := m.parts || m.back || array(select part from deze.claims);
    for d in select value from jsonb_array_elements(p -> 'data') loop
      select * into strict t from deze.tables where name = d ->> 'table';
      continue when t.part = any(held);
      if t.part = 'log' then for r in select value from jsonb_array_elements(d -> 'rows') loop perform deze.put(t.name, 'W', r, m.mission_id); end loop;
      else perform deze.mirror(t.name, d -> 'rows'); end if;
      update deze.me set have = have || jsonb_build_object(t.name, p -> 'have' ->> t.name) where true;
    end loop;
    update deze.me set fresh_check = p ->> 'check' where true;
  end if;
  -- Debesis dalį jau perdavė, tik atsakymas pasimetė (arba serveris atkurtas iš senesnės kopijos): duomenys ką tik sulyginti, todėl galima dirbti
  held := deze.minus(array(select jsonb_array_elements_text(p -> 'parts')), m.parts || m.back || array(select part from deze.claims));
  m.parts := m.parts || held;
  -- Iš kopijos atkurtas serveris mano turintis dalį, kuri jau grąžinta. Jei joje spėta dirbti, sprendžiama kaip pradėjus be ryšio.
  foreach x in array deze.minus(m.parts, array(select jsonb_array_elements_text(p -> 'parts'))) loop
    if exists (select 1 from deze.outbox o join deze.tables a on a.name = o.tbl where a.part = x and o.sent_at is null and (m.patients or not a.patient)) then
      insert into deze.claims (part, by_name, base) values (x, m.name, '{}');
    end if;
    m.parts := deze.minus(m.parts, array[x]); perform deze.forget(x);
  end loop;
  update deze.me set parts = deze.plus(m.parts, '{}'), clash = p -> 'clash', clinic_out = (p ->> 'clinic_out')::boolean, gen = (p ->> 'gen')::int, fresh_at = now(), seen_at = now(),
    want = case when want_told then p ->> 'want' else want end, want_by = case when want_told then p ->> 'want_by' else want_by end,
    want_parts = case when want_told then array(select jsonb_array_elements_text(p -> 'want_parts')) else want_parts end where true;
end $$;
-- Dalis nebe serverio: jos lentelės kitą kartą paimamos iš debesies iš naujo
create function deze.forget(p_part text) returns void language sql set search_path = '' as $$
  update deze.me set fresh_check = null, have = have - array(select name from deze.tables where part = p_part) where true
$$;
create function deze.ask() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', coalesce((select gen from deze.me), 0), 'p_version', deze.version(), 'p_check', (select fresh_check from deze.me), 'p_have', coalesce((select have from deze.me), '{}'),
    'p_parts', coalesce((select to_jsonb(parts || back) from deze.me), '[]') || (select coalesce(jsonb_agg(part), '[]') from deze.claims))
$$;
create function deze.start_ask(p_parts text[]) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_version', deze.version(), 'p_parts', p_parts, 'p_have', have) from deze.me
$$;
-- Langams: kurio laiko duomenis žmogus mato. Debesyje ta pati funkcija pasako, kada atsiliepė serveris.
create function public.base_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  return (select jsonb_build_object('here', true, 'linked', m.box > 0, 'name', m.name, 'state', m.state, 'now', now(), 'sent_at', m.sent_at, 'fresh_at', m.fresh_at, 'seen_at', m.seen_at,
    'parts', m.parts, 'back', m.back, 'alone', (select coalesce(jsonb_agg(jsonb_build_object('part', c.part, 'at', c.at, 'by', c.by_name)), '[]') from deze.claims c),
    'clash', case when deze.may(p_id) then m.clash else (select coalesce(jsonb_agg(jsonb_build_object('part', x -> 'part')), '[]') from jsonb_array_elements(m.clash) x) end,
    'offline', deze.offline(m), 'cut', coalesce(m.error ~ 'box_(prarasta|grizo)', false), 'clinic_out', m.clinic_out, 'leave_on', deze.leave_on(p_id),
    'soon', coalesce(m.box > 0 and m.left_at is null and deze.leave_on(p_id) between private.mission_today(p_id) - 3 and private.mission_today(p_id) + 3, false),
    'mission', (select i.name from public.module_items i where i.id = p_id), 'may', m.box > 0 and deze.may(p_id), 'can_ask', true, 'want', m.want, 'want_by', m.want_by, 'want_error', m.want_error, 'want_parts', m.want_parts, 'back_at', m.back_at,
    'waiting', (select count(*) from deze.outbox o join deze.tables t on t.name = o.tbl where o.sent_at is null and (m.patients or not t.patient))) from deze.me m where m.mission_id = p_id);
end $$;
-- Ryšio nėra, jei debesis neatsakė 5 min.
create function deze.offline(m deze.me) returns boolean language sql stable set search_path = '' as $$ select coalesce(m.seen_at, '-infinity') < now() - interval '5 minutes' $$;
-- Misiją perduoti ir grąžinti gali jos vadovas ir sistemos administratorius
create function deze.may(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.boss(p_id) or exists (select 1 from public.module_items i where i.id = p_id and i.module = 'mis' and private.is_sys(i.team_id))
$$;
-- Prašymas perduoti ar grąžinti dalis (null – atšaukti) arba sprendimas, kurį variantą palikti. Įvykdo siuntejas, kai yra ryšys. p_parts null – visos tinkamos.
create function public.base_ask(p_id text, p_want text, p_parts text[]) returns void language plpgsql security definer set search_path = '' as $$
declare m deze.me; p text[] := '{}'; own text[] := array(select part from deze.claims); split text[];
begin
  perform private.need(deze.may(p_id), 'denied');
  select * into m from deze.me where mission_id = p_id for update;
  split := array(select x ->> 'part' from jsonb_array_elements(m.clash) x);
  perform private.need(m.box > 0 and m.state <> 'pakeista', 'box_state');
  if p_want is not null then
    p := case p_want when 'perimti' then coalesce(p_parts, deze.minus(deze.all_parts(), m.parts || m.back || own)) when 'grazinti' then coalesce(p_parts, m.parts) else coalesce(p_parts, split) end;
    perform private.need(p <> '{}' or p_parts is not null, 'box_state'); p := deze.good_parts(p);
    perform private.need(case p_want when 'perimti' then not p && (m.parts || m.back || own) when 'grazinti' then p <@ m.parts else p <@ split end, 'box_state');
    perform private.need(p_want <> 'perimti' or not m.clinic_out or not 'kli' = any(p), 'clinic_out');
  end if;
  update deze.me set want = p_want, want_parts = p, want_by = case when p_want is not null then private.name_of(auth.uid()) end, want_error = null, want_told = false where mission_id = p_id;
end $$;
-- Dingus internetui misijos vadovas ar sistemos administratorius pradeda keisti dalis čia, debesies nelaukdamas.
-- Ryšiui grįžus paaiškėja, ar tos pačios dalies tuo metu niekas nekeitė debesyje.
create function public.base_alone(p_id text, p_parts text[]) returns void language plpgsql security definer set search_path = '' as $$
declare m deze.me; p text[] := deze.good_parts(p_parts);
begin
  perform private.need(deze.may(p_id), 'denied');
  select * into m from deze.me where mission_id = p_id for update;
  perform private.need(m.box > 0 and m.state <> 'pakeista' and not p && (m.parts || m.back || array(select part from deze.claims)), 'box_state');
  perform private.need(deze.offline(m), 'still_online');
  perform private.need(not m.clinic_out or not 'kli' = any(p), 'clinic_out');
  insert into deze.claims (part, by_name, base) select x, private.name_of(auth.uid()), deze.base_of(p_id, x, m.patients) from unnest(p) x;
  -- atnaujinama ir būsena; perduoti nebeprašoma, nes jau pradėta
  update deze.me set want = null, want_by = null, want_parts = '{}', want_error = null, want_told = false where mission_id = p_id;
end $$;
revoke execute on function public.base_state(text), public.base_ask(text, text, text[]), public.base_alone(text, text[]) from public, anon;
grant execute on function public.base_state(text), public.base_ask(text, text, text[]), public.base_alone(text, text[]) to authenticated;
create function deze.note() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_want', want, 'p_parts', want_parts, 'p_by', want_by, 'p_error', want_error) from deze.me where not want_told and state <> 'pakeista' and gen > 0
$$;
-- Ką galima siųsti: perduotų dalių pakeitimus ir žurnalą. Be ryšio pradėtų dalių pakeitimai laukia, kol debesis dalį perduos.
create view deze.sendable as select o.seq, o.tbl, o.op, o.row from deze.outbox o join deze.tables t on t.name = o.tbl, deze.me m
  where o.sent_at is null and (m.patients or not t.patient) and (t.part = 'log' or t.part = any(m.parts || m.back));
create function deze.lock_parts(p_parts text[]) returns void language plpgsql set search_path = '' as $$
declare n text;
begin
  for n in select name from deze.tables where part = any(p_parts) order by sort loop execute format('lock table public.%I in share row exclusive mode', n); end loop;
end $$;
-- Prieš grąžinant dalys užrakinamos. Palaukiama jau pradėtų įrašų; jei tarp jų buvo naujas, grąžina false ir pirma išsiunčiama.
create function deze.finish_lock(p_parts text[]) returns boolean language plpgsql set search_path = '' as $$
begin
  perform deze.lock_parts(p_parts || '{log}');
  if exists (select 1 from deze.sendable) then return false; end if;
  update deze.me set parts = deze.minus(parts, p_parts), back = deze.plus(back, p_parts), back_at = null where p_parts <@ parts and p_parts <> '{}';
  return found;
end $$;
create function deze.finish_ask() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_parts', back, 'p_sums', deze.sums(mission_id, patients, back, box)) from deze.me
$$;
create function deze.finished(p_ok boolean) returns void language plpgsql set search_path = '' as $$
declare x text;
begin
  if p_ok then
    for x in select unnest(back) from deze.me loop perform deze.forget(x); end loop;
    update deze.me set back = '{}', back_at = now(), clinic_out = clinic_out or 'kli' = any(back) and not patients, want = null, want_by = null, want_parts = '{}', want_error = null, error = null, error_at = null where true;
  else
    update deze.me set parts = deze.plus(parts, back), back = '{}', want = null, want_by = null, want_parts = '{}', want_error = 'not_same', want_told = false where true;
  end if;
end $$;

-- ============ Be ryšio pradėtos dalys ============
-- Ką debesiui pasakyti apie vieną dalį. Patys įrašai pridedami tik tada, kai jau nuspręsta, kurį variantą palikti.
create function deze.claim_ask(p_part text) returns jsonb language sql stable set search_path = '' as $$
  with m as (select *, case when want in ('serveris', 'debesis') and p_part = any(want_parts) then want end keep from deze.me)
  select jsonb_build_object('p_gen', m.gen, 'p_version', deze.version(), 'p_part', c.part, 'p_at', c.at, 'p_by', c.by_name, 'p_base', c.base, 'p_keep', m.keep,
    'p_mine', (select coalesce(jsonb_object_agg(t, x), '{}') from (select d.t, jsonb_object_agg(d.k::text, jsonb_build_object('op', d.op, 'h', deze.hash(d.r), 'title', deze.title(d.t, coalesce(d.r, d.k))) || case when m.keep is null then '{}' else jsonb_build_object('row', d.r) end) x
      from deze.diff(m.mission_id, p_part, m.patients, c.base) d join deze.tables a on a.name = d.t where not a.log group by d.t) y))
  from m, deze.claims c where c.part = p_part
$$;
-- Debesis dalį perdavė ir atsiuntė, kas joje per tą laiką pasikeitė. Pakeitimai sujungiami čia, o į debesį siunčiamas skirtumas.
create function deze.settled(p jsonb) returns void language plpgsql set search_path = '' as $$
declare m deze.me; c deze.claims; mine jsonb; x jsonb; r jsonb; t deze.tables; cloud jsonb; fix jsonb; twice boolean;
begin
  if p ? 'clash' then return; end if;
  perform deze.lock_parts(array[p ->> 'part']);
  select * into strict m from deze.me for update;
  select * into c from deze.claims where part = p ->> 'part';
  if c.part is null then return; end if;
  cloud := c.base;
  select coalesce(jsonb_object_agg(z.t, z.x), '{}') into mine from (select d.t, jsonb_object_agg(d.k::text, d.r) x from deze.diff(m.mission_id, c.part, m.patients, c.base) d group by d.t) z;
  delete from deze.outbox o using deze.tables a where a.name = o.tbl and a.part = c.part and o.sent_at is null and (m.patients or not a.patient);
  perform set_config('deze.apply', 'on', true);
  for x in select value from jsonb_array_elements(p -> 'rows') loop
    select * into strict t from deze.tables where name = x ->> 'table'; r := nullif(x -> 'row', 'null');
    -- ką debesis dabar turi
    if not cloud ? t.name then cloud := cloud || jsonb_build_object(t.name, '{}'::jsonb); end if;
    cloud := jsonb_set(cloud, array[t.name], case when r is null then (cloud -> t.name) - (x -> 'key')::text else (cloud -> t.name) || jsonb_build_object((x -> 'key')::text, deze.hash(r)) end);
    twice := coalesce(mine -> t.name ? (x -> 'key')::text, false);
    continue when twice and deze.hash(r) is not distinct from deze.hash(nullif(mine -> t.name -> (x -> 'key')::text, 'null'));   -- abi pusės pakeitė vienodai
    if twice and not t.log then
      if p ->> 'keep' = 'debesis' then insert into deze.set_aside (mission_id, side, tbl, key, row) values (m.mission_id, 'serveris', t.name, x -> 'key', mine -> t.name -> (x -> 'key')::text);
      else insert into deze.set_aside (mission_id, side, tbl, key, row) values (m.mission_id, 'debesis', t.name, x -> 'key', r); continue; end if;
    end if;
    if r is null then perform deze.put(t.name, 'D', x -> 'key' || jsonb_build_object(t.scope, m.mission_id), m.mission_id); continue; end if;
    fix := deze.fit(t.name, r, p -> 'rows');
    -- į debesį pakeistas numeris turi patekti anksčiau už serverio įrašus
    if fix is not null then insert into deze.outbox (tbl, op, row) values (t.name, 'W', fix); end if;
    perform deze.put(t.name, 'W', coalesce(fix, r), m.mission_id);
  end loop;
  perform set_config('deze.apply', '', true);
  insert into deze.outbox (tbl, op, row) select a.name, 'D', k.key::jsonb || jsonb_build_object(a.scope, m.mission_id) from deze.tables a, jsonb_each(coalesce(cloud -> a.name, '{}')) k
    where a.part = c.part and (m.patients or not a.patient) and not exists (select 1 from deze.rows(m.mission_id, a.name, false) y where y.k = k.key::jsonb) order by a.sort desc;
  insert into deze.outbox (tbl, op, row) select a.name, 'W', y.r from deze.tables a, deze.rows(m.mission_id, a.name, true) y
    where a.part = c.part and (m.patients or not a.patient) and cloud -> a.name ->> y.k::text is distinct from y.h order by a.sort;
  delete from deze.claims where part = c.part;
  perform deze.forget(c.part);
  update deze.me set parts = deze.plus(parts, array[c.part]), clash = (select coalesce(jsonb_agg(z), '[]') from jsonb_array_elements(clash) z where z ->> 'part' <> c.part),
    want = case when want in ('serveris', 'debesis') and deze.minus(want_parts, array[c.part]) = '{}' then null else want end, want_parts = case when want in ('serveris', 'debesis') then deze.minus(want_parts, array[c.part]) else want_parts end where true;
end $$;

-- Kitas siuntinys: iki 200 pakeitimų ir ne daugiau kaip apie 4 MB (didesnis įrašas, pvz., su dokumento kopija, keliauja vienas).
-- Pacientų įrašai be leidimo nesiunčiami, siunčiami tik dienos skaičiai.
create function deze.next() returns jsonb language sql stable set search_path = '' as $$
  with w as (select * from deze.sendable order by seq limit 200),
    s as (select *, sum(octet_length(row::text)) over (order by seq) size, row_number() over (order by seq) i from w),
    x as (select * from s where i = 1 or size <= 4000000)
  select jsonb_build_object('p_gen', (select gen from deze.me), 'p_version', deze.version(),
    'p_waiting', (select count(*) from deze.sendable) - (select count(*) from x),
    'p_changes', coalesce((select jsonb_agg(jsonb_build_object('seq', seq, 'table', tbl, 'op', op, 'row', row) order by seq) from x), '[]'),
    'p_counts', coalesce((select jsonb_agg(c order by c ->> 'day') from (select jsonb_build_object('day', day, 'all', count(*), 'left', count(*) filter (where status = 'isejo')) c from public.clinic_visits group by day) y), '[]'))
$$;
create function deze.done(p_seqs jsonb) returns integer language plpgsql set search_path = '' as $$
declare n integer;
begin
  update deze.outbox set sent_at = now() where sent_at is null and seq in (select value::bigint from jsonb_array_elements_text(p_seqs));
  get diagnostics n = row_count;
  update deze.me set sent_at = now(), error = null, error_at = null where true;
  return n;
end $$;
-- ============ Atsarginė dėžė, atkurta iš kopijos ============
-- Kopija gali būti minutės senumo, o debesis per tą minutę galėjo gauti naujesnių pakeitimų.
-- Todėl numeriai pratęsiami su tarpu, kad nauji pakeitimai nebūtų palaikyti jau gautais. Vykdo supabase_admin.
create function deze.restored() returns void language plpgsql set search_path = '' as $$
declare last bigint := coalesce((select max(seq) from deze.outbox), 0); n text; m bigint;
begin
  update deze.me set missed_after = coalesce(missed_after, last), gen = gen + 1 where true;
  execute format('alter table deze.outbox alter column seq restart with %s', last + 1000001);
  for n in select t.name from deze.tables t join information_schema.columns c on c.table_schema = 'public' and c.table_name = t.name and c.is_identity = 'YES' loop
    execute format('select greatest(coalesce(max(id), 0), deze.first_id((select box from deze.me))) + 1000001 from public.%I', n) into m;
    execute format('alter table public.%I alter column id restart with %s', n, m);
  end loop;
end $$;
create function deze.missed() returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('p_gen', gen, 'p_from', greatest(missed_after - 1000, 0), 'p_have', coalesce((select jsonb_agg(seq) from deze.outbox where seq between greatest(missed_after - 1000, 0) and missed_after), '[]')) from deze.me where missed_after is not null
$$;
-- Ar iš debesies atėjusi eilutė nesikerta su jau esančiomis: tas pats numeris dviem pacientams ar laiškams, tas pats žmogus dviejose vietose.
-- Grąžina pataisytą eilutę arba null, jei taisyti nereikia. p_all – visos tuo pačiu metu įrašomos eilutės.
create function deze.fit(p_table text, p_row jsonb, p_all jsonb) returns jsonb language plpgsql stable set search_path = '' set timezone = 'UTC' as $$
declare v public.clinic_visits;
begin
  if p_table = 'clinic_visits' then
    v := jsonb_populate_record(null::public.clinic_visits, p_row);
    -- Tą patį dienos numerį šis serveris jau davė kitam pacientui: atėjęs gauna kitą laisvą
    if not exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and (c.day = v.day and c.seq = v.seq or c.unknown_no = v.unknown_no)) then return null; end if;
    if exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and c.day = v.day and c.seq = v.seq) then
      v.seq := 1 + greatest((select max(c.seq) from public.clinic_visits c where c.mission_id = v.mission_id and c.day = v.day), (select max((y -> 'row' ->> 'seq')::int) from jsonb_array_elements(p_all) y where y ->> 'table' = 'clinic_visits' and y -> 'row' ->> 'day' = v.day::text));
      v.no := regexp_replace(v.no, '\d+$', lpad(v.seq::text, greatest(3, length(v.seq::text)), '0'));
    end if;
    if exists (select 1 from public.clinic_visits c where c.mission_id = v.mission_id and c.id <> v.id and c.unknown_no = v.unknown_no) then
      v.unknown_no := 1 + greatest((select max(c.unknown_no) from public.clinic_visits c where c.mission_id = v.mission_id), (select max((y -> 'row' ->> 'unknown_no')::int) from jsonb_array_elements(p_all) y where y ->> 'table' = 'clinic_visits'));
    end if;
    return to_jsonb(v);
  elsif p_table = 'mission_events' then
    if p_row ->> 'kind' = 'mail' and exists (select 1 from public.mission_events e where e.kind = 'mail' and e.id <> p_row ->> 'id' and e.dir = p_row ->> 'dir' and e.no = (p_row ->> 'no')::int) then
      return p_row || jsonb_build_object('no', 1 + greatest((select max(e.no) from public.mission_events e where e.kind = 'mail' and e.dir = p_row ->> 'dir'),
        (select max((y -> 'row' ->> 'no')::int) from jsonb_array_elements(p_all) y where y ->> 'table' = 'mission_events' and y -> 'row' ->> 'dir' = p_row ->> 'dir')));
    end if;
  elsif p_table = 'away' then   -- žmogus vienu metu yra vienoje vietoje: galioja serverio įrašas
    if p_row ->> 'ended_at' is null and exists (select 1 from public.away a where a.ended_at is null and a.id <> (p_row ->> 'id')::bigint and a.crew_id = p_row ->> 'crew_id') then
      return p_row || jsonb_build_object('ended_at', now(), 'ended_how', 'next');
    end if;
  elsif p_table = 'mission_duty' then
    if p_row ->> 'to_at' is null and exists (select 1 from public.mission_duty d where d.to_at is null and d.id <> (p_row ->> 'id')::bigint and d.user_id::text = p_row ->> 'user_id') then return p_row || jsonb_build_object('to_at', now()); end if;
  elsif p_table = 'team_changes' then
    if p_row ->> 'state' = 'asked' and exists (select 1 from public.team_changes a where a.state = 'asked' and a.id <> (p_row ->> 'id')::bigint and a.no = (p_row ->> 'no')::int and a.crew_id = p_row ->> 'crew_id') then return p_row || '{"state": "refused"}'; end if;
  end if;
  return null;
end $$;
-- Įrašo tai, ko trūko. Jei tą patį įrašą atkurta dėžė jau pakeitė, lieka jos variantas.
create function deze.recover(p jsonb) returns integer language plpgsql set search_path = '' as $$
declare m deze.me; x jsonb; t deze.tables; fix jsonb; n integer := 0; s bigint;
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
      fix := deze.fit(t.name, x -> 'row', p);
      if fix is not null then
        s := s + 1;   -- į debesį šis pakeitimas turi patekti anksčiau už naujuosius, todėl dedamas į numerių tarpą
        insert into deze.outbox (seq, tbl, op, row) overriding system value values (s, t.name, 'W', fix);
      end if;
      perform deze.put(t.name, 'W', coalesce(fix, x -> 'row'), m.mission_id);
    end if;
    n := n + 1;
  end loop;
  perform set_config('deze.apply', '', true);
  update deze.me set missed_after = null where true;
  return n;
end $$;
revoke execute on all functions in schema deze from public, anon, authenticated;
