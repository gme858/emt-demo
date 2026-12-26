-- Klinika: valdymo grandis (komandos vadovas ir pavaduotojas) mato pacientus ir korteles, bet nieko nekeičia.
-- Paleidžiama vieną kartą po 20261227200000_klinika.sql.
--
-- Giedrius 2026-12-26: pacientų duomenis turi galėti matyti komandos vadovas, pavaduotojas ir medicinos grandies vadovas.
-- Medicinos grandies vadovas yra klinikos vadovas, kiti du gauna pareigas „valdymas“. Kortelių atidarymai įrašomi kaip visų.

alter table public.clinic_staff drop constraint clinic_staff_role_check;
alter table public.clinic_staff add constraint clinic_staff_role_check check (role in ('vadovas', 'valdymas', 'medikas', 'registracija'));

create or replace function public.set_clinic_staff(p_id text, p_user uuid, p_from text, p_role text) returns void language plpgsql security definer set search_path = '' as $$
declare old text; adm boolean := private.item_level(p_id) = 3;
begin
  perform private.need(adm or private.clinic_role(p_id) = 'vadovas', 'denied');
  perform private.clinic_demo();
  perform 1 from public.clinics where mission_id = p_id for update;
  perform private.need(found, 'clinic_closed');
  select role into old from public.clinic_staff where mission_id = p_id and user_id = p_user;
  perform private.need(old is not distinct from p_from, 'conflict');
  if old is not distinct from p_role then return; end if;
  perform private.need(adm or (coalesce(old, '') <> 'vadovas' and coalesce(p_role, '') <> 'vadovas'), 'lead_by_admin');
  perform private.need(p_role is null or (p_role in ('vadovas', 'valdymas', 'medikas', 'registracija') and p_user in (select user_id from private.clinic_people(p_id))), 'bad_staff');
  perform private.need(old is distinct from 'vadovas' or exists (select 1 from public.clinic_staff where mission_id = p_id and role = 'vadovas' and user_id <> p_user), 'one_lead');
  insert into public.clinic_staff values (p_id, p_user, p_role) on conflict (mission_id, user_id) do update set role = excluded.role;
  perform private.clinic_log(p_id, null, 'staff', jsonb_build_object('who', private.name_of(p_user), 'from', old, 'to', p_role));
end $$;
create or replace function public.clinic_register(p_id text, p_key uuid, p_template integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  perform private.need(private.clinic_role(p_id) in ('vadovas', 'medikas', 'registracija'), 'denied');
  perform private.clinic_demo();
  select * into v from public.clinic_visits where id = p_key and mission_id = p_id;
  if found then return v.no; end if;
  v := private.clinic_new(p_id, p_key, 'rusiavimas', false);
  perform private.need(v.template = p_template, 'template_changed');
  v := private.clinic_reg(v, p, true);
  update public.clinic_visits set name = v.name, age = v.age, sex = v.sex, why = v.why, informed = v.informed, data = v.data where id = v.id;
  perform private.clinic_log(p_id, v.id, 'registered', '{}');
  return v.no;
end $$;
create or replace function public.clinic_urgent(p_id text, p_key uuid) returns text language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  perform private.need(private.clinic_role(p_id) in ('vadovas', 'medikas', 'registracija'), 'denied');
  perform private.clinic_demo();
  select * into v from public.clinic_visits where id = p_key and mission_id = p_id;
  if found then return v.no; end if;
  v := private.clinic_new(p_id, p_key, 'gydytojas', true);
  perform private.clinic_log(p_id, v.id, 'urgent', '{}');
  return v.no;
end $$;
create or replace function private.clinic_take(p_visit uuid, p_version integer) returns public.clinic_visits language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  select * into v from public.clinic_visits where id = p_visit for update;
  perform private.need(private.clinic_role(v.mission_id) in ('vadovas', 'medikas', 'registracija'), 'denied');
  perform private.clinic_demo();
  perform private.need(v.version = p_version, 'conflict');
  return v;
end $$;
create or replace function public.clinic_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); r text := private.clinic_role(p_id); c public.clinics; t text; d date := private.today(); res jsonb; medic boolean := coalesce(r in ('medikas', 'vadovas', 'valdymas'), false);
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  select * into c from public.clinics where mission_id = p_id;
  select team_id into t from public.module_items where id = p_id;
  res := jsonb_build_object('mission', (select jsonb_build_object('id', i.id, 'name', i.name, 'kind', m.kind) from public.module_items i join public.missions m on m.id = i.id where i.id = p_id),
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
  return res || jsonb_build_object('now', now(),
    'template', (select jsonb_build_object('version', version, 'fields', fields, 'at', at, 'by', by_name) from public.clinic_templates where team_id = t and version = private.clinic_template(t)),
    'queue', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'no', v.no, 'name', v.name, 'age', v.age, 'sex', v.sex, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'arrived', v.arrived_at, 'since', v.waiting_at,
        'missing', to_jsonb(private.clinic_missing(v))) || case when medic then jsonb_build_object('allergy', v.allergy, 'isolate', coalesce(v.data ->> 'izoliacija' = 'taip', false)) else '{}' end order by v.day, v.seq), '[]')
      from public.clinic_visits v where v.mission_id = p_id and (v.status <> 'isejo' or v.day = d)));
end $$;
create or replace function public.clinic_card(p_visit uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits; r text; medic boolean;
begin
  select * into v from public.clinic_visits where id = p_visit;
  r := private.clinic_role(v.mission_id); medic := r in ('medikas', 'vadovas', 'valdymas');
  perform private.need(r is not null, 'visit_not_found');
  if not exists (select 1 from public.clinic_log where visit_id = p_visit and by_user = auth.uid() and action = 'opened' and at > now() - interval '10 minutes') then
    perform private.clinic_log(v.mission_id, p_visit, 'opened', '{}');
  end if;
  return jsonb_build_object('id', v.id, 'no', v.no, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'version', v.version, 'arrived', v.arrived_at, 'since', v.waiting_at, 'template', v.template,
    'medic', medic, 'edit', r <> 'valdymas', 'missing', to_jsonb(private.clinic_missing(v)), 'data', private.clinic_view(v, medic),
    'fields', (select jsonb_agg(value order by ordinality) from public.clinic_templates t, jsonb_array_elements(t.fields) with ordinality where t.team_id = v.team_id and t.version = v.template and (medic or value ->> 'sec' = 'reg')),
    'log', case when r = 'vadovas' then (select jsonb_agg(jsonb_build_object('at', at, 'by', by_name, 'action', action, 'detail', detail) order by id desc) from public.clinic_log where visit_id = p_visit) end);
end $$;
