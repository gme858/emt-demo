-- Klinika: viena iš misijos dalių. Pacientų registracija, eilė, rūšiavimas ir nustatomi kortelės laukai.
-- Paleidžiama vieną kartą po 20261227000000_sudetis.sql.
--
-- Taisyklės:
--  * pacientų nemato niekas, kas nepaskirtas į tos misijos klinikos komandą, net ir administratoriai; kiti matantys misiją gauna tik skaičius;
--  * kliniką atidaro ir jos vadovą skiria Misijų modulio administratorius, kitus žmones – ir klinikos vadovas;
--  * registracija mato tik registracijos dalį, rūšiavimo duomenis – tik medikai ir klinikos vadovas;
--  * kortelės laukus komanda nusirodo pati; kiekvienas pakeitimas yra nauja versija, o pradėta kortelė lieka su savo versija;
--  * lentelės tiesiogiai neskaitomos ir nekeičiamos, viskas tik šio failo funkcijomis; keitimai ir kortelių atidarymai įrašomi į žurnalą;
--  * kol kas veikia tik DEMO bazėje (public.demo_aplinka): tikriems pacientams reikia įstaigos sprendimo ir saugumo patikros.

-- ============ Lentelės ============
create table public.clinics (
  mission_id text primary key references public.missions(id),
  code text not null check (code ~ '^[A-Z]{3}$'),
  opened_at timestamptz not null default now()
);
-- role null: žmogus iš klinikos komandos išimtas
create table public.clinic_staff (
  mission_id text not null references public.clinics(mission_id),
  user_id uuid not null references public.members(user_id) on delete cascade,
  role text check (role in ('vadovas', 'medikas', 'registracija')),
  primary key (mission_id, user_id)
);
create index clinic_staff_user on public.clinic_staff (user_id);

-- Visi galimi kortelės laukai pagal LEMT paciento kortelę. Pavadinimai yra klinika.tekstai.js.
-- block: dalis, kuri kortelėje dar nepildoma; lo ir hi atmeta tik neįmanomus skaičius
create table public.clinic_field_defs (
  id text primary key,
  sort smallint not null unique,
  sec text not null check (sec in ('reg', 'tri', 'doc', 'proc', 'ref')),
  type text not null check (type in ('text', 'area', 'num', 'date', 'yn', 'pick', 'bp', 'gks', 'block')),
  lo numeric, hi numeric,
  opts text[],
  shown boolean not null default true,
  req boolean not null default false
);
insert into public.clinic_field_defs (id, sort, sec, type, lo, hi, opts, shown, req) values
  ('gimimo_data', 1, 'reg', 'date', null, null, null, true, false),
  ('gyvena', 2, 'reg', 'text', null, null, null, true, false),
  ('isvykos_vieta', 3, 'reg', 'text', null, null, null, true, false),
  ('sutikimas', 4, 'reg', 'pick', null, null, '{rastu,negali}', true, true),
  ('lydintis', 5, 'reg', 'text', null, null, null, false, false),
  ('nusiskundimai', 10, 'tri', 'area', null, null, null, true, false),
  ('nuolat_vaistai', 11, 'tri', 'text', null, null, null, true, false),
  ('izoliacija', 12, 'tri', 'yn', null, null, null, true, false),
  ('gks', 13, 'tri', 'gks', null, null, null, true, false),
  ('spo2', 14, 'tri', 'num', 0, 100, null, true, false),
  ('kvepavimas', 15, 'tri', 'num', 0, 150, null, true, false),
  ('pulsas', 16, 'tri', 'num', 0, 350, null, true, false),
  ('kraujospudis', 17, 'tri', 'bp', null, null, null, true, false),
  ('temperatura', 18, 'tri', 'num', 10, 47, null, true, false),
  ('gliukoze', 19, 'tri', 'num', 0, 100, null, true, false),
  ('skausmas', 20, 'tri', 'num', 0, 10, null, true, false),
  ('svoris', 21, 'tri', 'num', 0.2, 500, null, true, false),
  ('suzalojimai', 30, 'doc', 'block', null, null, null, true, false),
  ('diagnoze', 31, 'doc', 'text', null, null, null, true, false),
  ('gretutines', 32, 'doc', 'text', null, null, null, true, false),
  ('rekomendacijos', 33, 'doc', 'area', null, null, null, true, false),
  ('duoti_vaistai', 40, 'proc', 'block', null, null, null, true, false),
  ('deguonis', 41, 'proc', 'pick', null, null, '{neduotas,kauke,rezervuaras,kaniules,ventiliatorius}', true, false),
  ('deguonies_srautas', 42, 'proc', 'num', 0, 100, null, true, false),
  ('perd_vieta', 50, 'ref', 'text', null, null, null, true, false),
  ('perd_kontaktas', 51, 'ref', 'text', null, null, null, true, false),
  ('perd_tikslas', 52, 'ref', 'pick', null, null, '{stacionarus,ambulatorinis,bendruomenes}', true, false),
  ('perd_isvyko', 53, 'ref', 'text', null, null, null, true, false);

-- Kortelės laukų versijos. Senos versijos nekeičiamos, nes pagal jas pildytos kortelės
create table public.clinic_templates (
  team_id text not null references public.teams(id),
  version integer not null,
  fields jsonb not null check (jsonb_typeof(fields) = 'array'),
  at timestamptz not null default now(),
  by_name text not null,
  primary key (team_id, version)
);
create trigger clinic_templates_locked before update or delete on public.clinic_templates for each row execute function private.log_locked();

create table public.clinic_visits (
  id uuid primary key,
  mission_id text not null references public.clinics(mission_id),
  day date not null,
  seq integer not null,
  no text not null,
  team_id text not null,
  template integer not null,
  status text not null check (status in ('rusiavimas', 'gydytojas', 'vyksta', 'isejo')),
  urgent boolean not null default false,
  name text check (length(name) between 1 and 120),
  age smallint check (age between 0 and 130),
  sex text check (sex in ('vyras', 'moteris', 'nescia')),
  why text check (why in ('trauma', 'infekcija', 'liga', 'nestumas', 'kontrole')),
  informed boolean not null default false,
  allergy text check (allergy in ('nera', 'yra', 'neaisku')),
  allergy_text text not null default '' check (length(allergy_text) <= 300),
  triage text check (triage in ('raudona', 'geltona', 'zalia')),
  data jsonb not null default '{}',
  version integer not null default 1,
  arrived_at timestamptz not null default now(),
  waiting_at timestamptz not null default now(),
  left_at timestamptz,
  unique (mission_id, day, seq),
  foreign key (team_id, template) references public.clinic_templates(team_id, version)
);
create index clinic_visits_status on public.clinic_visits (mission_id, status);

create table public.clinic_log (
  id bigint generated always as identity primary key,
  mission_id text not null references public.clinics(mission_id),
  visit_id uuid references public.clinic_visits(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  action text not null,
  detail jsonb not null default '{}'
);
create index clinic_log_mission on public.clinic_log (mission_id, id desc);
create index clinic_log_visit on public.clinic_log (visit_id, id desc);
create trigger clinic_log_locked before update or delete on public.clinic_log for each row execute function private.log_locked();
create trigger clinic_log_locked_all before truncate on public.clinic_log for each statement execute function private.log_locked();

-- ============ Kas ką gali ============
-- Klinikos pareigos galioja tik tol, kol žmogus mato pačią misiją
create function private.clinic_role(m text) returns text language sql stable security definer set search_path = '' as $$
  select s.role from public.clinic_staff s where s.mission_id = m and s.user_id = auth.uid() and private.item_level(m) >= 1
$$;
create function private.clinic_demo() returns void language sql stable set search_path = '' as $$
  select private.need(to_regclass('public.demo_aplinka') is not null, 'only_demo')
$$;
create function private.clinic_log(m text, v uuid, act text, d jsonb) returns void language sql security definer set search_path = '' as $$
  insert into public.clinic_log (mission_id, visit_id, by_user, by_name, action, detail) values (m, v, auth.uid(), private.name_of(auth.uid()), act, d)
$$;
-- Kas komandoje mato šią misiją, tą galima skirti į kliniką
create function private.clinic_people(m text) returns table (user_id uuid, name text) language sql stable security definer set search_path = '' as $$
  select p.user_id, private.name_of(p.user_id)
  from public.module_items i join public.team_people p on p.team_id = i.team_id and p.active
    left join public.rights r on r.team_id = i.team_id and r.user_id = p.user_id and r.module = 'mis'
    left join public.item_rights e on e.item_id = i.id and e.user_id = p.user_id
  where i.id = m and case when r.level = 3 then 3 else coalesce(e.level, r.level, 0) end >= 1
$$;

-- ============ Kortelės laukai ============
create function private.clinic_first() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', id, 'sec', sec, 'type', type, 'lo', lo, 'hi', hi, 'opts', to_jsonb(opts), 'on', shown, 'req', req)) order by sort) from public.clinic_field_defs
$$;
create function private.clinic_template(t text) returns integer language sql stable security definer set search_path = '' as $$
  select max(version) from public.clinic_templates where team_id = t
$$;
-- Iš naršyklės imama tik tvarka, „rodyti“, „privalomas“ ir savi laukai; visa kita – iš clinic_field_defs arba ankstesnės versijos
create function private.clinic_clean(p jsonb, old jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare f jsonb; o jsonb; res jsonb := '[]'; i text; nm text; ty text; op jsonb; vis boolean; r boolean;
begin
  perform private.need(jsonb_typeof(p) = 'array' and jsonb_array_length(p) <= 100, 'bad_fields');
  for f in select value from jsonb_array_elements(p) loop
    i := f ->> 'id'; vis := coalesce((f ->> 'on')::boolean, false); r := vis and coalesce((f ->> 'req')::boolean, false);
    select value into o from jsonb_array_elements(old) where value ->> 'id' = i;
    if o is not null and i !~ '^x' then
      res := res || jsonb_build_array(o || jsonb_build_object('on', vis, 'req', r and o ->> 'type' <> 'block'));
      continue;
    end if;
    nm := trim(coalesce(f ->> 'name', '')); ty := coalesce(o, f) ->> 'type'; op := null;
    perform private.need((o is not null or i is null) and nm <> '' and length(nm) <= 80 and ty in ('text', 'area', 'num', 'date', 'yn', 'pick')
      and coalesce(o, f) ->> 'sec' in ('reg', 'tri', 'doc', 'proc', 'ref'), 'bad_fields');
    if ty = 'pick' then
      select jsonb_agg(v order by n) into op from (select trim(value) v, min(ordinality) n from jsonb_array_elements_text(f -> 'opts') with ordinality where trim(value) <> '' group by 1) x;
      perform private.need(jsonb_array_length(op) between 2 and 20 and length(op::text) <= 2000, 'bad_opts');
    end if;
    res := res || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', coalesce(i, 'x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)),
      'sec', coalesce(o, f) ->> 'sec', 'type', ty, 'name', nm, 'opts', op, 'on', vis, 'req', r)));
  end loop;
  -- komandos kortelės laukai paslepiami, bet neišmetami; joks laukas nesikartoja
  perform private.need((select count(*) = count(distinct value ->> 'id') from jsonb_array_elements(res))
    and not exists (select 1 from public.clinic_field_defs d where not exists (select 1 from jsonb_array_elements(res) where value ->> 'id' = d.id)), 'bad_fields');
  return res;
end $$;
create function private.clinic_value(f jsonb, v text) returns text language plpgsql stable set search_path = '' as $$
declare ty text := f ->> 'type'; good boolean; d date;
begin
  if v = '' then return null; end if;
  if ty = 'num' then v := replace(v, ',', '.'); end if;
  if ty = 'num' and v ~ '^\d{1,6}(\.\d{1,3})?$' then
    good := v::numeric >= coalesce((f ->> 'lo')::numeric, 0) and v::numeric <= coalesce((f ->> 'hi')::numeric, 999999);
  elsif ty = 'date' and v ~ '^\d{4}-\d{2}-\d{2}$' then
    begin d := v::date; exception when others then d := null; end;
    good := d is not null and d >= '1890-01-01' and (f ->> 'id' <> 'gimimo_data' or d <= private.today());
  else
    good := case ty when 'text' then length(v) <= 300 when 'area' then length(v) <= 4000 when 'yn' then v in ('taip', 'ne')
      when 'pick' then f -> 'opts' ? v when 'bp' then v ~ '^\d{2,3}/\d{1,3}$' when 'gks' then v ~ '^[1-4]/[1-5]/[1-6]$' else false end;
  end if;
  perform private.need(good, 'bad_value:' || (f ->> 'id'));
  return v;
end $$;
-- Vienos kortelės dalies reikšmės pagal kortelės versiją; paslėpti ir nežinomi laukai nepriimami
create function private.clinic_data(fields jsonb, s text, p jsonb) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_object_agg(id, v) filter (where v is not null), '{}') from (
    select value ->> 'id' id, private.clinic_value(value, trim(coalesce(p ->> (value ->> 'id'), ''))) v
    from jsonb_array_elements(fields) where value ->> 'sec' = s and (value ->> 'on')::boolean and value ->> 'type' <> 'block') x
$$;
create function private.clinic_lack(fields jsonb, s text, d jsonb) returns text[] language sql immutable set search_path = '' as $$
  select coalesce(array_agg(value ->> 'id' order by ordinality), '{}') from jsonb_array_elements(fields) with ordinality
  where value ->> 'sec' = s and (value ->> 'on')::boolean and (value ->> 'req')::boolean and not d ? (value ->> 'id')
$$;
create function private.clinic_missing(v public.clinic_visits) returns text[] language sql stable security definer set search_path = '' as $$
  select array_remove(array[case when v.name is null then 'name' end, case when v.age is null then 'age' end, case when v.sex is null then 'sex' end,
      case when v.why is null then 'why' end, case when not v.informed then 'informed' end], null)
    || private.clinic_lack((select fields from public.clinic_templates where team_id = v.team_id and version = v.template), 'reg', v.data)
$$;

-- ============ Klinikos atidarymas ir komanda ============
create function public.clinic_open(p_id text, p_code text, p_lead uuid) returns void language plpgsql security definer set search_path = '' as $$
declare t text; c text := upper(trim(coalesce(p_code, '')));
begin
  perform private.need(private.item_level(p_id) = 3 and exists (select 1 from public.missions where id = p_id), 'denied');
  perform private.clinic_demo();
  perform private.need(c ~ '^[A-Z]{3}$', 'bad_clinic_code');
  perform private.need(p_lead in (select user_id from private.clinic_people(p_id)), 'bad_staff');
  select team_id into t from public.module_items where id = p_id;
  perform pg_advisory_xact_lock(859, hashtext(t));
  perform private.need(not exists (select 1 from public.clinics where mission_id = p_id), 'conflict');
  if private.clinic_template(t) is null then
    insert into public.clinic_templates (team_id, version, fields, by_name) values (t, 1, private.clinic_first(), private.name_of(auth.uid()));
  end if;
  insert into public.clinics (mission_id, code) values (p_id, c);
  insert into public.clinic_staff values (p_id, p_lead, 'vadovas');
  perform private.clinic_log(p_id, null, 'open', jsonb_build_object('code', c, 'who', private.name_of(p_lead)));
end $$;

-- p_role null: išimti iš klinikos komandos. Vadovą skiria ir keičia tik modulio administratorius
create function public.set_clinic_staff(p_id text, p_user uuid, p_from text, p_role text) returns void language plpgsql security definer set search_path = '' as $$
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
  perform private.need(p_role is null or (p_role in ('vadovas', 'medikas', 'registracija') and p_user in (select user_id from private.clinic_people(p_id))), 'bad_staff');
  perform private.need(old is distinct from 'vadovas' or exists (select 1 from public.clinic_staff where mission_id = p_id and role = 'vadovas' and user_id <> p_user), 'one_lead');
  insert into public.clinic_staff values (p_id, p_user, p_role) on conflict (mission_id, user_id) do update set role = excluded.role;
  perform private.clinic_log(p_id, null, 'staff', jsonb_build_object('who', private.name_of(p_user), 'from', old, 'to', p_role));
end $$;

create function public.save_clinic_fields(p_id text, p_from integer, p_fields jsonb) returns integer language plpgsql security definer set search_path = '' as $$
declare t text; old jsonb; new jsonb; now_v integer;
begin
  perform private.need(private.clinic_role(p_id) = 'vadovas', 'denied');
  perform private.clinic_demo();
  select team_id into t from public.module_items where id = p_id;
  perform pg_advisory_xact_lock(859, hashtext(t));
  now_v := private.clinic_template(t);
  perform private.need(now_v = p_from, 'conflict');
  select fields into old from public.clinic_templates where team_id = t and version = now_v;
  new := private.clinic_clean(p_fields, old);
  if new = old then return now_v; end if;
  insert into public.clinic_templates (team_id, version, fields, by_name) values (t, now_v + 1, new, private.name_of(auth.uid()));
  perform private.clinic_log(p_id, null, 'fields', jsonb_build_object('version', now_v + 1));
  return now_v + 1;
end $$;

-- ============ Pacientai ============
-- Naujas numeris: misijos raidės, diena, eilės numeris; klinikos eilutė užrakinama, kad numeriai nesikartotų
create function private.clinic_new(p_id text, p_key uuid, stat text, urg boolean) returns public.clinic_visits language plpgsql security definer set search_path = '' as $$
declare c public.clinics; v public.clinic_visits; t text; d date := private.today();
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

-- Registracijos dalis: {name, unknown, age, sex, why, informed, fields: {}}; be „strict“ leidžiama palikti tuščių vietų
create function private.clinic_reg(v public.clinic_visits, p jsonb, strict boolean) returns public.clinic_visits language plpgsql stable security definer set search_path = '' as $$
declare f jsonb; a text := trim(coalesce(p ->> 'age', '')); lack text[];
begin
  select fields into f from public.clinic_templates where team_id = v.team_id and version = v.template;
  perform private.need(a ~ '^\d{0,3}$' and (a = '' or a::int <= 130), 'bad_value:age');
  perform private.need(length(coalesce(p ->> 'name', '')) <= 120, 'bad_value:name');
  perform private.need(coalesce(p ->> 'sex', 'vyras') in ('vyras', 'moteris', 'nescia') and coalesce(p ->> 'why', 'liga') in ('trauma', 'infekcija', 'liga', 'nestumas', 'kontrole'), 'bad_request');
  v.name := nullif(trim(coalesce(p ->> 'name', '')), ''); v.age := nullif(a, '')::smallint; v.sex := p ->> 'sex'; v.why := p ->> 'why';
  v.informed := coalesce((p ->> 'informed')::boolean, false);
  v.data := (v.data - array(select value ->> 'id' from jsonb_array_elements(f) where value ->> 'sec' = 'reg')) || private.clinic_data(f, 'reg', coalesce(p -> 'fields', '{}'));
  if strict then
    lack := private.clinic_missing(v);
    -- vardas gali būti nežinomas, bet tai turi būti pažymėta
    if (p ->> 'unknown')::boolean then lack := array_remove(lack, 'name'); end if;
    perform private.need(cardinality(lack) = 0, 'missing:' || coalesce(lack[1], ''));
  end if;
  return v;
end $$;

-- p_key sugalvoja naršyklė: pakartojus užklausą dėl prasto ryšio, antras pacientas neatsiranda
create function public.clinic_register(p_id text, p_key uuid, p_template integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  perform private.need(private.clinic_role(p_id) is not null, 'denied');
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
-- Skubus pacientas iškart patenka pas gydytoją, duomenys užpildomi vėliau
create function public.clinic_urgent(p_id text, p_key uuid) returns text language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  perform private.need(private.clinic_role(p_id) is not null, 'denied');
  perform private.clinic_demo();
  select * into v from public.clinic_visits where id = p_key and mission_id = p_id;
  if found then return v.no; end if;
  v := private.clinic_new(p_id, p_key, 'gydytojas', true);
  perform private.clinic_log(p_id, v.id, 'urgent', '{}');
  return v.no;
end $$;

-- Kortelė, kurią keisti leista; p_version: kurią versiją žmogus matė
create function private.clinic_take(p_visit uuid, p_version integer) returns public.clinic_visits language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits;
begin
  select * into v from public.clinic_visits where id = p_visit for update;
  perform private.need(private.clinic_role(v.mission_id) is not null, 'denied');
  perform private.clinic_demo();
  perform private.need(v.version = p_version, 'conflict');
  return v;
end $$;
create function private.clinic_view(v public.clinic_visits, medic boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', v.name, 'age', v.age, 'sex', v.sex, 'why', v.why, 'informed', v.informed)
    || case when medic then jsonb_build_object('allergy', v.allergy, 'allergy_text', v.allergy_text, 'triage', v.triage) else '{}' end
    || coalesce((select jsonb_object_agg(d.key, d.value) from jsonb_each(v.data) d join public.clinic_templates t on t.team_id = v.team_id and t.version = v.template
         join lateral jsonb_array_elements(t.fields) f on f.value ->> 'id' = d.key where medic or f.value ->> 'sec' = 'reg'), '{}')
$$;
create function private.clinic_store(old public.clinic_visits, v public.clinic_visits, act text) returns void language plpgsql security definer set search_path = '' as $$
declare a jsonb := private.clinic_view(old, true); b jsonb := private.clinic_view(v, true); d jsonb;
begin
  select jsonb_object_agg(k, jsonb_build_object('from', a -> k, 'to', b -> k)) into d
    from (select jsonb_object_keys(a || b) k) x where coalesce(a -> k, 'null') <> coalesce(b -> k, 'null');
  if d is null and old.status = v.status then return; end if;
  update public.clinic_visits set name = v.name, age = v.age, sex = v.sex, why = v.why, informed = v.informed, data = v.data, allergy = v.allergy, allergy_text = v.allergy_text,
    triage = v.triage, status = v.status, waiting_at = v.waiting_at, left_at = v.left_at, version = old.version + 1 where id = v.id;
  perform private.clinic_log(v.mission_id, v.id, act, jsonb_strip_nulls(jsonb_build_object('fields', d, 'status', case when old.status <> v.status then jsonb_build_object('from', old.status, 'to', v.status) end)));
end $$;

create function public.clinic_save_reg(p_visit uuid, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version);
begin
  perform private.clinic_store(old, private.clinic_reg(old, p, not old.urgent), 'reg');
end $$;

-- Rūšiavimas: {allergy, allergy_text, triage, fields: {}}. Raudonam pacientui privalomi laukai nestabdo
create function public.clinic_save_triage(p_visit uuid, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old; f jsonb; lack text[];
begin
  perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(old.status <> 'isejo', 'conflict');
  select fields into f from public.clinic_templates where team_id = v.team_id and version = v.template;
  perform private.need(coalesce(p ->> 'triage' in ('raudona', 'geltona', 'zalia'), false), 'missing:triage');
  perform private.need(p ->> 'triage' = 'raudona' or p ->> 'allergy' is not null, 'missing:allergy');
  perform private.need(coalesce(p ->> 'allergy', 'nera') in ('nera', 'yra', 'neaisku'), 'bad_request');
  v.triage := p ->> 'triage'; v.allergy := p ->> 'allergy'; v.allergy_text := case when v.allergy = 'yra' then trim(coalesce(p ->> 'allergy_text', '')) else '' end;
  perform private.need(v.allergy is distinct from 'yra' or v.allergy_text <> '', 'missing:allergy_text');
  perform private.need(length(v.allergy_text) <= 300, 'bad_value:allergy_text');
  v.data := (v.data - array(select value ->> 'id' from jsonb_array_elements(f) where value ->> 'sec' = 'tri')) || private.clinic_data(f, 'tri', coalesce(p -> 'fields', '{}'));
  lack := private.clinic_lack(f, 'tri', v.data);
  perform private.need(v.triage = 'raudona' or cardinality(lack) = 0, 'missing:' || coalesce(lack[1], ''));
  if v.status = 'rusiavimas' then v.status := 'gydytojas'; v.waiting_at := now(); end if;
  perform private.clinic_store(old, v, 'triage');
end $$;

-- Eiga: gydytojas priima, grąžina į eilę, pacientas išėjo nelaukęs, sugrįžo
create function public.clinic_move(p_visit uuid, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old;
begin
  if p_to = 'isejo' then
    perform private.need(old.status in ('rusiavimas', 'gydytojas'), 'conflict');
    v.left_at := now();
  elsif p_to = 'grizo' then
    perform private.need(old.status = 'isejo', 'conflict');
    p_to := case when old.triage is null then 'rusiavimas' else 'gydytojas' end; v.left_at := null; v.waiting_at := now();
  else
    perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
    perform private.need((old.status, p_to) in (('gydytojas', 'vyksta'), ('vyksta', 'gydytojas')), 'conflict');
    v.waiting_at := now();
  end if;
  v.status := p_to;
  perform private.clinic_store(old, v, 'move');
end $$;

-- ============ Ką mato ============
-- Klinikos langas: matantiems misiją – skaičiai, paskirtiems – eilė ir kortelės laukai, skiriantiems – žmonės
create function public.clinic_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); r text := private.clinic_role(p_id); c public.clinics; t text; d date := private.today(); res jsonb; medic boolean := coalesce(r in ('medikas', 'vadovas'), false);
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

-- Kortelė. Atidarymas įrašomas į žurnalą; to paties žmogaus kartojimas per 10 min. laikomas vienu atidarymu
create function public.clinic_card(p_visit uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits; r text; medic boolean;
begin
  select * into v from public.clinic_visits where id = p_visit;
  r := private.clinic_role(v.mission_id); medic := r in ('medikas', 'vadovas');
  perform private.need(r is not null, 'visit_not_found');
  if not exists (select 1 from public.clinic_log where visit_id = p_visit and by_user = auth.uid() and action = 'opened' and at > now() - interval '10 minutes') then
    perform private.clinic_log(v.mission_id, p_visit, 'opened', '{}');
  end if;
  return jsonb_build_object('id', v.id, 'no', v.no, 'status', v.status, 'urgent', v.urgent, 'triage', v.triage, 'version', v.version, 'arrived', v.arrived_at, 'since', v.waiting_at, 'template', v.template,
    'medic', medic, 'missing', to_jsonb(private.clinic_missing(v)), 'data', private.clinic_view(v, medic),
    'fields', (select jsonb_agg(value order by ordinality) from public.clinic_templates t, jsonb_array_elements(t.fields) with ordinality where t.team_id = v.team_id and t.version = v.template and (medic or value ->> 'sec' = 'reg')),
    'log', case when r = 'vadovas' then (select jsonb_agg(jsonb_build_object('at', at, 'by', by_name, 'action', action, 'detail', detail) order by id desc) from public.clinic_log where visit_id = p_visit) end);
end $$;

-- Klinikos žurnalas. Modulio administratorius, nepaskirtas į kliniką, mato tik nustatymų ir žmonių pakeitimus
create function public.clinic_history(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lead boolean := coalesce(private.clinic_role(p_id) = 'vadovas', false);
begin
  perform private.need(lead or private.item_level(p_id) = 3, 'denied');
  return (select coalesce(jsonb_agg(jsonb_build_object('at', x.at, 'by', x.by_name, 'action', x.action, 'no', x.no,
      'detail', case when x.visit_id is null then x.detail else jsonb_strip_nulls(jsonb_build_object('status', x.detail -> 'status')) end) order by x.id desc), '[]')
    from (select l.*, v.no from public.clinic_log l left join public.clinic_visits v on v.id = l.visit_id
          where l.mission_id = p_id and (lead or l.visit_id is null) order by l.id desc limit 200) x);
end $$;

-- ============ Prieiga ============
alter table public.clinics enable row level security;
alter table public.clinic_staff enable row level security;
alter table public.clinic_field_defs enable row level security;
alter table public.clinic_templates enable row level security;
alter table public.clinic_visits enable row level security;
alter table public.clinic_log enable row level security;
revoke all on public.clinics, public.clinic_staff, public.clinic_field_defs, public.clinic_templates, public.clinic_visits, public.clinic_log from anon, authenticated;
revoke update, delete, truncate on public.clinic_log, public.clinic_templates from service_role;

revoke execute on function private.clinic_role(text), private.clinic_demo(), private.clinic_log(text, uuid, text, jsonb), private.clinic_people(text), private.clinic_first(), private.clinic_template(text),
  private.clinic_clean(jsonb, jsonb), private.clinic_value(jsonb, text), private.clinic_data(jsonb, text, jsonb), private.clinic_lack(jsonb, text, jsonb), private.clinic_missing(public.clinic_visits),
  private.clinic_new(text, uuid, text, boolean), private.clinic_reg(public.clinic_visits, jsonb, boolean), private.clinic_take(uuid, integer), private.clinic_view(public.clinic_visits, boolean),
  private.clinic_store(public.clinic_visits, public.clinic_visits, text),
  public.clinic_open(text, text, uuid), public.set_clinic_staff(text, uuid, text, text), public.save_clinic_fields(text, integer, jsonb), public.clinic_register(text, uuid, integer, jsonb),
  public.clinic_urgent(text, uuid), public.clinic_save_reg(uuid, integer, jsonb), public.clinic_save_triage(uuid, integer, jsonb), public.clinic_move(uuid, integer, text),
  public.clinic_state(text), public.clinic_card(uuid), public.clinic_history(text) from public, anon, authenticated;
grant execute on function public.clinic_open(text, text, uuid), public.set_clinic_staff(text, uuid, text, text), public.save_clinic_fields(text, integer, jsonb), public.clinic_register(text, uuid, integer, jsonb),
  public.clinic_urgent(text, uuid), public.clinic_save_reg(uuid, integer, jsonb), public.clinic_save_triage(uuid, integer, jsonb), public.clinic_move(uuid, integer, text),
  public.clinic_state(text), public.clinic_card(uuid), public.clinic_history(text) to authenticated;
