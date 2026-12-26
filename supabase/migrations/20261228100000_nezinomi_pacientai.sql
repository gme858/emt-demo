-- Klinika: pacientas be vardo gauna eilės numerį („Nežinomas 3“), kuris misijoje nesikartoja.
-- Paleidžiama vieną kartą po 20261228000000_klinikos_valdymas.sql.
--
-- Numeris suteikiamas įrašant, todėl du žmonės vienu metu to paties negauna. Sužinojus vardą, numeris lieka kortelėje ir kitam nebeduodamas.

alter table public.clinic_visits add column unknown_no integer;
create unique index clinic_visits_unknown on public.clinic_visits (mission_id, unknown_no);

-- Registruojant eilutė pirma sukuriama tuščia, o vardas įrašomas po jos, todėl kuriant numeris duodamas tik skubiam
create function private.clinic_unknown() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.name is null and new.unknown_no is null and (tg_op = 'UPDATE' or new.urgent) then
    perform 1 from public.clinics where mission_id = new.mission_id for update;
    new.unknown_no := (select coalesce(max(unknown_no), 0) + 1 from public.clinic_visits where mission_id = new.mission_id);
  end if;
  return new;
end $$;
revoke execute on function private.clinic_unknown() from public, anon, authenticated;
create trigger clinic_visits_unknown before insert or update on public.clinic_visits for each row execute function private.clinic_unknown();
-- Jau įrašyti pacientai be vardo sunumeruojami iš eilės
do $$ declare i uuid; begin
  for i in select id from public.clinic_visits where name is null order by arrived_at, no loop update public.clinic_visits set name = null where id = i; end loop;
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
  return res || jsonb_build_object('now', now(), 'next_unknown', (select coalesce(max(unknown_no), 0) + 1 from public.clinic_visits where mission_id = p_id),
    'template', (select jsonb_build_object('version', version, 'fields', fields, 'at', at, 'by', by_name) from public.clinic_templates where team_id = t and version = private.clinic_template(t)),
    'queue', (select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'no', v.no, 'name', v.name, 'unknown_no', v.unknown_no, 'age', v.age, 'sex', v.sex, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'arrived', v.arrived_at, 'since', v.waiting_at,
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
  return jsonb_build_object('id', v.id, 'no', v.no, 'unknown_no', v.unknown_no, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'version', v.version, 'arrived', v.arrived_at, 'since', v.waiting_at, 'template', v.template,
    'medic', medic, 'edit', r <> 'valdymas', 'missing', to_jsonb(private.clinic_missing(v)), 'data', private.clinic_view(v, medic),
    'fields', (select jsonb_agg(value order by ordinality) from public.clinic_templates t, jsonb_array_elements(t.fields) with ordinality where t.team_id = v.team_id and t.version = v.template and (medic or value ->> 'sec' = 'reg')),
    'log', case when r = 'vadovas' then (select jsonb_agg(jsonb_build_object('at', at, 'by', by_name, 'action', action, 'detail', detail) order by id desc) from public.clinic_log where visit_id = p_visit) end);
end $$;
