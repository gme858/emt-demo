-- Misijos vietų planai: operacijų bazės ir klinikos brėžinys, vieta žemėlapyje, nuotraukos, gaisrinė sauga, ženklai.
-- Paleidžiama vieną kartą po 20270808000000_gimimai_mirtys_skysciai.sql.
--
-- Taisyklės:
--  * bazės planą kuria valdymo grupė, misijos vadovas ir galintys keisti misiją;
--  * klinikos planą – tie patys ir tos dienos išvykos vadovas (tą dieną, kuriai skirtas planas);
--  * komanda mato tik patvirtintą variantą (pub). Taisomas juodraštis (doc) matomas tik galintiems jį keisti;
--  * patvirtinus iš naujo ankstesnis patvirtintas variantas lieka mission_plan_old;
--  * klinikos planas komandai matomas iškart, o valdymo grupei pažymimas, kol kas nors iš jos jo neperžiūri (seen_at);
--  * ženklų kiekius nustato logistikos grandies vadovas, misijos vadovas ir galintys keisti misiją;
--  * stebėtojas (lygis „Mato“, ne misijos narys) planų ir vietų nemato;
--  * niekas neištrinama: planas perkeliamas į archyvą, nuotrauka išimama.
-- Komandos turimi daiktai ir pavyzdiniai planai laikomi plan_kits. Jų turinio čia sąmoningai nėra: saugykla vieša.
-- Į misijos serverį planai dar nekeliauja, todėl deze lentelių sąraše jų nėra ir debesies užrakto jie neturi.

create table public.mission_plans (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  version integer not null default 1,
  kind text not null check (kind in ('base', 'clinic')),
  name text not null check (length(name) between 1 and 120),
  day date not null,                 -- bazės – nuo kada, klinikos – kurią dieną
  lat numeric(8, 5) check (lat between -90 and 90),
  lng numeric(8, 5) check (lng between -180 and 180),
  doc jsonb not null check (jsonb_typeof(doc) = 'object' and length(doc::text) <= 300000),
  signs jsonb not null default '{}' check (jsonb_typeof(signs) = 'object' and length(signs::text) <= 60000),
  signs_version integer not null default 1,
  pub jsonb,                         -- patvirtintas variantas: name, day, lat, lng, doc
  pub_no integer not null default 0,
  pub_at timestamptz,
  pub_by text,
  seen_at timestamptz,
  seen_by text,
  active boolean not null default true,
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_at timestamptz not null default now(),
  changed_name text not null,
  changed_at timestamptz not null default now(),
  check ((lat is null) = (lng is null)),
  check ((pub is null) = (pub_at is null) and (pub is null) = (pub_no = 0))
);
create index mission_plans_mission on public.mission_plans (mission_id);
create index mission_plans_made on public.mission_plans (made_by);
create table public.mission_plan_old (
  plan_id text not null references public.mission_plans(id),
  no integer not null,
  mission_id text not null references public.missions(id),
  pub jsonb not null,
  by_name text not null,
  at timestamptz not null,
  primary key (plan_id, no)
);
create index mission_plan_old_mission on public.mission_plan_old (mission_id);
create table public.mission_plan_photos (
  id text primary key default gen_random_uuid()::text,
  plan_id text not null references public.mission_plans(id),
  mission_id text not null references public.missions(id),
  data bytea not null check (length(data) <= 1200000),
  active boolean not null default true,
  by_name text not null,
  at timestamptz not null default now()
);
create index mission_plan_photos_plan on public.mission_plan_photos (plan_id);
create index mission_plan_photos_mission on public.mission_plan_photos (mission_id);
-- data: {"base": {"items": [...], "stock": {...}, "people": 24, "examples": [...]}, "clinic": {...}}. Sandara – planai.skaiciai.js pradžioje
create table public.plan_kits (
  team_id text primary key references public.teams(id),
  data jsonb not null check (jsonb_typeof(data) = 'object')
);
alter table public.plan_kits enable row level security;
revoke all on public.plan_kits from anon, authenticated;

do $$ declare t text; begin
  foreach t in array array['mission_plans', 'mission_plan_old', 'mission_plan_photos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
  end loop;
end $$;
create trigger mission_plan_old_locked before update or delete on public.mission_plan_old for each row execute function private.log_locked();

-- ============ Teisės ============
-- see – mato patvirtintus, base – kuria bazės planus, clinic – visus klinikos planus, sign – nustato ženklų kiekius, grp – valdymo grupė
create function private.plan_who(p_id text, out crew text, out see boolean, out base boolean, out clinic boolean, out sign boolean, out grp boolean) language plpgsql stable security definer set search_path = '' as $$
declare w record; post text;
begin
  select * into w from private.outing_who(p_id);
  select z.post into post from private.outing_crew(p_id) z where z.id = w.crew;
  crew := w.crew;
  grp := w.boss or coalesce((select g.grp = 'valdymo' from public.crew_roles g where g.id = post), false);
  base := grp or w.edit; clinic := base;
  sign := w.boss or w.edit or coalesce(post = 'log_vadovas', false);
  see := base or w.duty or w.crew is not null;
end $$;
-- Tos dienos išvykos vadovas: jo išvyka tą dieną (misijos vietos laiku) suplanuota arba vyksta
create function private.plan_leads(p_id text, p_crew text, p_day date) returns boolean language sql stable security definer set search_path = '' as $$
  select p_crew is not null and exists (select 1 from public.outings o join public.missions m on m.id = o.mission_id
    where o.mission_id = p_id and o.leader_id = p_crew and o.state in ('plan', 'asked', 'allowed', 'out') and o.leave_at is not null
      and p_day between (o.leave_at at time zone coalesce(m.tz, 'Europe/Vilnius'))::date and (coalesce(o.back_at, o.leave_at) at time zone coalesce(m.tz, 'Europe/Vilnius'))::date)
$$;
create function private.plan_can(p_id text, p_kind text, p_day date) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.plan_who(p_id);
  return case p_kind when 'base' then w.base when 'clinic' then w.clinic or private.plan_leads(p_id, w.crew, p_day) else false end;
end $$;
create function private.plan_get(p_plan text) returns public.mission_plans language plpgsql stable security definer set search_path = '' as $$
declare r public.mission_plans;
begin
  select * into r from public.mission_plans where id = p_plan;
  perform private.need(r.id is not null, 'mission_not_found');
  return r;
end $$;

-- ============ Langui ============
create function public.plan_list(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; t date := private.job_day(p_id);
begin
  select * into w from private.plan_who(p_id);
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'today', t,
      'me', jsonb_build_object('see', w.see, 'base', w.base, 'clinic', w.clinic, 'lead_today', private.plan_leads(p_id, w.crew, t), 'lead', w.crew is not null and exists (select 1 from public.outings o where o.mission_id = p_id and o.leader_id = w.crew and o.state in ('plan', 'asked', 'allowed', 'out')), 'sign', w.sign, 'grp', w.grp),
      'kit', case when w.see then (select k.data from public.plan_kits k where k.team_id = i.team_id) end)
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object('plans', (select coalesce(jsonb_agg(
      case when x.can then jsonb_build_object('name', x.name, 'day', x.day, 'lat', x.lat, 'lng', x.lng, 'active', x.active, 'draft', x.pub is null or x.pub -> 'doc' is distinct from x.doc or x.pub ->> 'name' is distinct from x.name or x.pub ->> 'day' is distinct from x.day::text or x.pub -> 'lat' is distinct from to_jsonb(x.lat) or x.pub -> 'lng' is distinct from to_jsonb(x.lng))
        else x.pub - 'doc' || jsonb_build_object('active', x.active) end
      || jsonb_build_object('id', x.id, 'kind', x.kind, 'can', x.can, 'pub_at', x.pub_at, 'pub_by', x.pub_by, 'pub_no', x.pub_no, 'made_name', x.made_name, 'made_at', x.made_at, 'changed_at', x.changed_at, 'changed_name', x.changed_name,
        'unseen', x.kind = 'clinic' and x.pub is not null and x.seen_at is null, 'photos', (select count(*) from public.mission_plan_photos f where f.plan_id = x.id and f.active)) order by x.day desc, x.made_at desc), '[]')
    from (select q.*, private.plan_can(p_id, q.kind, q.day) as can from public.mission_plans q where q.mission_id = p_id) x where w.see and (x.can or x.pub is not null and x.active)));
end $$;
-- Vienas planas. p_no: ankstesnis patvirtintas variantas
create function public.plan_state(p_plan text, p_no integer default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r public.mission_plans := private.plan_get(p_plan); w record; can boolean; v jsonb;
begin
  select * into w from private.plan_who(r.mission_id);
  can := private.plan_can(r.mission_id, r.kind, r.day);
  perform private.need(w.see and (can or r.pub is not null and r.active), 'denied');
  if p_no is not null and p_no <> r.pub_no then
    select o.pub into v from public.mission_plan_old o where o.plan_id = r.id and o.no = p_no;
    perform private.need(v is not null, 'mission_not_found');
    can := false;
  elsif can and p_no is null then v := jsonb_build_object('name', r.name, 'day', r.day, 'lat', r.lat, 'lng', r.lng, 'doc', r.doc);
  else v := r.pub; can := false; end if;
  return v || jsonb_build_object('id', r.id, 'mission_id', r.mission_id, 'kind', r.kind, 'version', r.version, 'active', r.active, 'can', can and r.active, 'may', private.plan_can(r.mission_id, r.kind, r.day), 'sign', w.sign, 'grp', w.grp, 'signs', r.signs, 'signs_version', r.signs_version,
    'pub_at', r.pub_at, 'pub_by', r.pub_by, 'pub_no', r.pub_no, 'no', p_no, 'same', r.pub is not null and r.pub = jsonb_build_object('name', r.name, 'day', r.day, 'lat', r.lat, 'lng', r.lng, 'doc', r.doc),
    'seen_at', r.seen_at, 'seen_by', r.seen_by, 'made_name', r.made_name, 'changed_name', r.changed_name, 'changed_at', r.changed_at,
    'photos', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'by', f.by_name, 'at', f.at) order by f.at, f.id), '[]') from public.mission_plan_photos f where f.plan_id = r.id and f.active),
    'old', (select coalesce(jsonb_agg(jsonb_build_object('no', o.no, 'by', o.by_name, 'at', o.at) order by o.no desc), '[]') from public.mission_plan_old o where o.plan_id = r.id));
end $$;
create function private.plan_fields(p jsonb) returns void language plpgsql immutable set search_path = '' as $$
begin
  perform private.need(length(trim(coalesce(p ->> 'name', ''))) between 1 and 120, 'plan_name');
  perform private.need(coalesce(p ->> 'day', '') ~ '^\d{4}-\d{2}-\d{2}$', 'plan_day');
  perform private.need((nullif(p ->> 'lat', '') is null) = (nullif(p ->> 'lng', '') is null) and coalesce(nullif(p ->> 'lat', '')::numeric between -90 and 90, true) and coalesce(nullif(p ->> 'lng', '')::numeric between -180 and 180, true), 'plan_spot');
  perform private.need(coalesce(jsonb_typeof(p -> 'doc') = 'object', false), 'bad_request');
  perform private.need(length((p -> 'doc')::text) <= 300000, 'plan_big');
end $$;
create function public.plan_add(p_id text, p_kind text, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare i text;
begin
  perform private.need(coalesce(p_kind in ('base', 'clinic'), false), 'bad_request');
  perform private.plan_fields(p);
  perform private.need(private.plan_can(p_id, p_kind, (p ->> 'day')::date), 'plan_denied');
  perform private.need((select count(*) from public.mission_plans where mission_id = p_id) < 200, 'plan_many');
  insert into public.mission_plans (mission_id, kind, name, day, lat, lng, doc, made_by, made_name, changed_name)
    values (p_id, p_kind, trim(p ->> 'name'), (p ->> 'day')::date, nullif(p ->> 'lat', '')::numeric, nullif(p ->> 'lng', '')::numeric, p -> 'doc', auth.uid(), private.name_of(auth.uid()), private.name_of(auth.uid())) returning id into i;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('plan', jsonb_build_object('what', 'made', 'kind', p_kind)));
  return i;
end $$;
-- Taisoma automatiškai kas kelias sekundes, todėl į misijos žurnalą įrašomas tik sukūrimas, patvirtinimas ir archyvas
create function public.plan_save(p_plan text, p_version integer, p jsonb) returns integer language plpgsql security definer set search_path = '' as $$
declare r public.mission_plans;
begin
  select * into r from public.mission_plans where id = p_plan for update;
  perform private.need(r.id is not null, 'mission_not_found');
  perform private.plan_fields(p);
  perform private.need(private.plan_can(r.mission_id, r.kind, r.day) and private.plan_can(r.mission_id, r.kind, (p ->> 'day')::date), 'plan_denied');
  perform private.need(r.active and r.version = p_version, 'conflict');
  update public.mission_plans set version = version + 1, name = trim(p ->> 'name'), day = (p ->> 'day')::date, lat = nullif(p ->> 'lat', '')::numeric, lng = nullif(p ->> 'lng', '')::numeric, doc = p -> 'doc',
    changed_name = private.name_of(auth.uid()), changed_at = now() where id = r.id;
  return r.version + 1;
end $$;
-- confirm – parodyti komandai, seen – valdymo grupė peržiūrėjo, archive ir restore – archyvas
create function public.plan_act(p_plan text, p_version integer, p_what text) returns void language plpgsql security definer set search_path = '' as $$
declare r public.mission_plans; w record; me text := private.name_of(auth.uid());
begin
  select * into r from public.mission_plans where id = p_plan for update;
  perform private.need(r.id is not null, 'mission_not_found');
  select * into w from private.plan_who(r.mission_id);
  if p_what = 'seen' then
    perform private.need(w.grp, 'denied');
    perform private.need(r.kind = 'clinic' and r.pub is not null and r.seen_at is null, 'conflict');
    update public.mission_plans set seen_at = now(), seen_by = me where id = r.id;
    return;
  end if;
  perform private.need(private.plan_can(r.mission_id, r.kind, r.day), 'plan_denied');
  perform private.need(coalesce(p_what in ('confirm', 'archive', 'restore'), false), 'bad_request');
  perform private.need(r.version = p_version and r.active = (p_what <> 'restore'), 'conflict');
  if p_what = 'confirm' then
    if r.pub is not null then insert into public.mission_plan_old (plan_id, no, mission_id, pub, by_name, at) values (r.id, r.pub_no, r.mission_id, r.pub, r.pub_by, r.pub_at); end if;
    update public.mission_plans set version = version + 1, pub = jsonb_build_object('name', name, 'day', day, 'lat', lat, 'lng', lng, 'doc', doc), pub_no = pub_no + 1, pub_at = now(), pub_by = me,
      seen_at = case when w.grp then now() end, seen_by = case when w.grp then me end where id = r.id;
  else
    update public.mission_plans set version = version + 1, active = p_what = 'restore', changed_name = me, changed_at = now() where id = r.id;
  end if;
  perform private.mission_log(r.mission_id, 'edited', jsonb_build_object('plan', jsonb_build_object('what', p_what, 'kind', r.kind)));
end $$;
create function public.plan_signs(p_plan text, p_version integer, p jsonb) returns integer language plpgsql security definer set search_path = '' as $$
declare r public.mission_plans; w record;
begin
  select * into r from public.mission_plans where id = p_plan for update;
  perform private.need(r.id is not null, 'mission_not_found');
  select * into w from private.plan_who(r.mission_id);
  perform private.need(w.sign, 'denied');
  perform private.need(r.active and r.signs_version = p_version, 'conflict');
  perform private.need(coalesce(jsonb_typeof(p) = 'object' and length(p::text) <= 60000, false), 'plan_big');
  update public.mission_plans set signs = p, signs_version = signs_version + 1 where id = r.id;
  return r.signs_version + 1;
end $$;

-- Nuotraukos: JPG, langas jas sumažina ir pašalina vietos bei įrenginio duomenis
create function public.plan_photo(p_photo text) returns text language plpgsql stable security definer set search_path = '' as $$
declare f public.mission_plan_photos; r public.mission_plans; w record;
begin
  select * into f from public.mission_plan_photos where id = p_photo and active;
  perform private.need(f.id is not null, 'mission_not_found');
  r := private.plan_get(f.plan_id);
  select * into w from private.plan_who(r.mission_id);
  perform private.need(w.see and (r.pub is not null and r.active or private.plan_can(r.mission_id, r.kind, r.day)), 'denied');
  return translate(encode(f.data, 'base64'), E'\n', '');
end $$;
create function public.plan_photo_add(p_plan text, p_data text) returns text language plpgsql security definer set search_path = '' as $$
declare r public.mission_plans; b bytea; i text;
begin
  select * into r from public.mission_plans where id = p_plan for update;
  perform private.need(r.id is not null, 'mission_not_found');
  perform private.need(private.plan_can(r.mission_id, r.kind, r.day), 'plan_denied');
  perform private.need(r.active, 'conflict');
  perform private.need(length(coalesce(p_data, '')) between 1 and 1600000, 'big_photo');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_photo'; end;
  perform private.need(length(b) <= 1200000, 'big_photo');
  perform private.need(substring(b from 1 for 3) = '\xffd8ff'::bytea, 'bad_photo');
  perform private.need((select count(*) from public.mission_plan_photos where plan_id = r.id and active) < 8, 'plan_photos');
  insert into public.mission_plan_photos (plan_id, mission_id, data, by_name) values (r.id, r.mission_id, b, private.name_of(auth.uid())) returning id into i;
  return i;
end $$;
create function public.plan_photo_off(p_photo text) returns void language plpgsql security definer set search_path = '' as $$
declare f public.mission_plan_photos; r public.mission_plans;
begin
  select * into f from public.mission_plan_photos where id = p_photo for update;
  perform private.need(f.id is not null, 'mission_not_found');
  r := private.plan_get(f.plan_id);
  perform private.need(r.active and private.plan_can(r.mission_id, r.kind, r.day), 'plan_denied');
  update public.mission_plan_photos set active = false where id = f.id;
end $$;
-- Skaičiai misijos puslapiui
create function public.plan_brief(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.plan_who(p_id);
  return case when w.see then (select jsonb_build_object('n', count(*) filter (where pub is not null), 'unseen', case when w.grp then count(*) filter (where kind = 'clinic' and pub is not null and seen_at is null) end) from public.mission_plans where mission_id = p_id and active) end;
end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname = 'private' and p.proname in ('plan_who', 'plan_leads', 'plan_can', 'plan_get', 'plan_fields'))
      or (n.nspname = 'public' and p.proname in ('plan_list', 'plan_state', 'plan_add', 'plan_save', 'plan_act', 'plan_signs', 'plan_photo', 'plan_photo_add', 'plan_photo_off', 'plan_brief')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
    if f::text !~ '^private\.' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;

-- Užšaldytoje aplinkoje šios lentelės taip pat nesikeičia
select private.lock_teams();
