-- Misijos laiko juosta ir laikrodžiai.
-- Paleidžiama vieną kartą po 20261228100000_nezinomi_pacientai.sql.
--
--  * tz: misijos vietos laikas, pagal jį prasideda klinikos diena (paciento numeris, skaičius „šiandien“);
--  * clocks: kiti misijos lange rodomi laikrodžiai, bendri visiems, kas mato misiją; vietos laikas rodomas visada.
-- Narių dokumentų galiojimas toliau skaičiuojamas Lietuvos laiku (private.today).

alter table public.missions add column tz text not null default 'Europe/Vilnius', add column clocks text[] not null default '{Europe/Vilnius,Europe/Brussels}';

create function private.good_zones(z text[]) returns boolean language sql stable set search_path = '' as $$
  select coalesce(bool_and(x is not null and x in (select name from pg_catalog.pg_timezone_names)), true) from unnest(z) x
$$;
create function private.mission_today(p_id text) returns date language sql stable security definer set search_path = '' as $$
  select (now() at time zone tz)::date from public.missions where id = p_id
$$;

-- Nauja misija kuriama iškart su laiko juosta
create function public.create_mission(p_team text, p_kind text, p_name text, p_country text, p_place text, p_notified date, p_situation text, p_tz text) returns text
language plpgsql security definer set search_path = '' as $$
declare i text;
begin
  perform private.need(private.good_zones(array[p_tz]), 'bad_zone');
  i := public.create_mission(p_team, p_kind, p_name, p_country, p_place, p_notified, p_situation);
  update public.missions set tz = p_tz where id = i;
  return i;
end $$;
-- p_from: ką žmogus matė prieš keisdamas, kad neperrašytų kito žmogaus pakeitimo
create function public.set_mission_time(p_id text, p_from jsonb, p_tz text, p_clocks text[]) returns void language plpgsql security definer set search_path = '' as $$
declare m public.missions; d jsonb := '{}';
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(p_clocks is not null and cardinality(p_clocks) <= 6 and private.good_zones(p_clocks || p_tz), 'bad_zone');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  perform private.need(p_from = jsonb_build_object('tz', m.tz, 'clocks', to_jsonb(m.clocks)), 'conflict');
  if m.tz <> p_tz then d := d || jsonb_build_object('tz', jsonb_build_object('from', m.tz, 'to', p_tz)); end if;
  if m.clocks <> p_clocks then d := d || jsonb_build_object('clocks', jsonb_build_object('from', to_jsonb(m.clocks), 'to', to_jsonb(p_clocks))); end if;
  if d = '{}' then return; end if;
  update public.missions set tz = p_tz, clocks = p_clocks where id = p_id;
  perform private.mission_log(p_id, 'edited', d);
end $$;

-- ============ Papildytos ankstesnės funkcijos ============
create or replace function public.mission_poll(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); t text;
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object(
    'rotations', private.poll_counts(p_id),
    'roles', (select jsonb_agg(id order by sort) from public.crew_roles),
    'groups', (select jsonb_object_agg(id, grp) from public.crew_roles),
    'comp', (select comp from public.missions where id = p_id),
    'least', (select c.least from public.team_comp c join public.missions m on m.id = p_id and m.kind = 'misija' where c.team_id = t),
    'requested', (select requested_at from public.missions where id = p_id),
    'deadline', (select requested_at + interval '72 hours' from public.missions where id = p_id),
    'time', (select jsonb_build_object('tz', tz, 'clocks', to_jsonb(clocks)) from public.missions where id = p_id),
    'total', (select count(*) from public.crew where team_id = t and active),
    'demo', to_regclass('public.demo_aplinka') is not null,
    'callouts', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('at', o.sent_at, 'by', o.by_name, 'channels', o.channels, 'message', o.message, 'people', o.people) order by o.id desc) from public.callouts o where o.mission_id = p_id), '[]') end,
    'crew', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'ok', private.docs_ok(c),
        'answers', (select coalesce(jsonb_object_agg(a.no, jsonb_build_object('answer', a.answer, 'channel', a.channel, 'at', a.at)), '{}') from public.rotation_answers a where a.mission_id = p_id and a.crew_id = c.id)) order by r.sort, c.name)
        from public.crew c join public.crew_roles r on r.id = c.role where c.team_id = t and c.active), '[]') end);
end $$;

create or replace function private.clinic_new(p_id text, p_key uuid, stat text, urg boolean) returns public.clinic_visits language plpgsql security definer set search_path = '' as $$
declare c public.clinics; v public.clinic_visits; t text; d date := private.mission_today(p_id);
begin
  select * into c from public.clinics where mission_id = p_id for update;
  perform private.need(c.mission_id is not null, 'clinic_closed');
  select team_id into t from public.module_items where id = p_id;
  select coalesce(max(seq), 0) + 1 into v.seq from public.clinic_visits where mission_id = p_id and day = d;
  insert into public.clinic_visits (id, mission_id, day, seq, no, team_id, template, status, urgent, triage)
  values (p_key, p_id, d, v.seq, c.code || '-' || to_char(d, 'YYMMDD') || '-' || lpad(v.seq::text, greatest(3, length(v.seq::text)), '0'), t, private.clinic_template(t), stat, urg, case when urg then 'raudona' end)
  returning * into v;
  return v;
end $$;
-- Gimimo data negali būti ateityje; tikrinama pagal anksčiausiai prasidedančią dieną pasaulyje, kad tiktų bet kuriai misijos vietai
create or replace function private.clinic_value(f jsonb, v text) returns text language plpgsql stable set search_path = '' as $$
declare ty text := f ->> 'type'; good boolean; d date;
begin
  if v = '' then return null; end if;
  if ty = 'num' then v := replace(v, ',', '.'); end if;
  if ty = 'num' and v ~ '^\d{1,6}(\.\d{1,3})?$' then
    good := v::numeric >= coalesce((f ->> 'lo')::numeric, 0) and v::numeric <= coalesce((f ->> 'hi')::numeric, 999999);
  elsif ty = 'date' and v ~ '^\d{4}-\d{2}-\d{2}$' then
    begin d := v::date; exception when others then d := null; end;
    good := d is not null and d >= '1890-01-01' and (f ->> 'id' <> 'gimimo_data' or d <= (now() at time zone 'UTC' + interval '14 hours')::date);
  else
    good := case ty when 'text' then length(v) <= 300 when 'area' then length(v) <= 4000 when 'yn' then v in ('taip', 'ne')
      when 'pick' then f -> 'opts' ? v when 'bp' then v ~ '^\d{2,3}/\d{1,3}$' when 'gks' then v ~ '^[1-4]/[1-5]/[1-6]$' else false end;
  end if;
  perform private.need(good, 'bad_value:' || (f ->> 'id'));
  return v;
end $$;
create or replace function public.clinic_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); r text := private.clinic_role(p_id); c public.clinics; t text; d date := private.mission_today(p_id); res jsonb; medic boolean := coalesce(r in ('medikas', 'vadovas', 'valdymas'), false);
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  select * into c from public.clinics where mission_id = p_id;
  select team_id into t from public.module_items where id = p_id;
  res := jsonb_build_object('mission', (select jsonb_build_object('id', i.id, 'name', i.name, 'kind', m.kind, 'tz', m.tz) from public.module_items i join public.missions m on m.id = i.id where i.id = p_id),
    'open', c.mission_id is not null, 'demo', to_regclass('public.demo_aplinka') is not null, 'admin', l = 3, 'role', r);
  if l = 3 or r = 'vadovas' then
    res := res || jsonb_build_object('people', (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'name', p.name,
      'role', (select s.role from public.clinic_staff s where s.mission_id = p_id and s.user_id = p.user_id)) order by p.name), '[]') from private.clinic_people(p_id) p));
  end if;
  if c.mission_id is null then return res; end if;
  res := res || jsonb_build_object('code', c.code, 'counts', (select jsonb_build_object('today', count(*) filter (where day = d), 'rusiavimas', count(*) filter (where status = 'rusiavimas'),
    'gydytojas', count(*) filter (where status = 'gydytojas'), 'vyksta', count(*) filter (where status = 'vyksta'), 'isejo', count(*) filter (where status = 'isejo' and day = d))
    from public.clinic_visits where mission_id = p_id));
  if r is null then return res; end if;
  return res || jsonb_build_object('now', now(), 'next_unknown', (select coalesce(max(unknown_no), 0) + 1 from public.clinic_visits where mission_id = p_id),
    'template', (select jsonb_build_object('version', version, 'fields', fields, 'at', at, 'by', by_name) from public.clinic_templates where team_id = t and version = private.clinic_template(t)),
    'queue', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'no', v.no, 'name', v.name, 'unknown_no', v.unknown_no, 'age', v.age, 'sex', v.sex, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'arrived', v.arrived_at, 'since', v.waiting_at,
        'missing', to_jsonb(private.clinic_missing(v))) || case when medic then jsonb_build_object('allergy', v.allergy, 'isolate', coalesce(v.data ->> 'izoliacija' = 'taip', false)) else '{}' end order by v.day, v.seq), '[]')
      from public.clinic_visits v where v.mission_id = p_id and (v.status <> 'isejo' or v.day = d)));
end $$;

revoke execute on function private.good_zones(text[]), private.mission_today(text), public.create_mission(text, text, text, text, text, date, text, text), public.set_mission_time(text, jsonb, text, text[]) from public, anon, authenticated;
grant execute on function public.create_mission(text, text, text, text, text, date, text, text), public.set_mission_time(text, jsonb, text, text[]) to authenticated;
