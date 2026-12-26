-- Pacientų skundai (ANNEX17 ir 18), blaivumo patikra (ANNEX69) ir savas darbas paruoštame užduočių sąraše.
-- Paleidžiama vieną kartą po 20270810000000_platformos_lenta.sql.
--
-- Skundai:
--  * užpildyti gali kiekvienas misijos narys; jis mato savo užpildytus skundus ir jų būseną, bet ne tyrimą;
--  * visus skundus mato ir tiria misijos vadovas, pavaduotojas ir medicinos vadovas;
--  * numeris: šalies raidės/metai/mėnuo/eilės numeris misijoje; numeris nesikeičia ir kitam neatiduodamas;
--  * pats skundas nekeičiamas, papildomas pastabomis; kiekvienas tyrimo variantas lieka eigoje;
--  * paciento vardo sistemoje nėra: jis įrašomas ranka atspausdintoje formoje.
-- Blaivumo patikra:
--  * įrašo misijos vadovas, pavaduotojas, saugumo karininkas, budintis ar galintis keisti misiją: kiek žmonių vietoje, kiek patikrinta;
--  * įvykių registre eilutė atsiranda pati, be vardų; kiekvienam pažeidimui iš karto sukuriamas incidentas, jį mato tik matantys visus incidentus ir įrašęs žmogus;
--  * tikslus matavimo rezultatas nesaugomas, jis lieka popieriniame žurnale;
--  * įrašas netrinamas: klaidingas pažymimas klaidingu, nurodant priežastį.

create table public.mission_complaints (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  no integer not null check (no > 0),
  ref text not null check (ref ~ '^[A-Z]{2}/\d\d/\d\d/\d{2,}$'),
  at timestamptz not null,                                          -- kada įvyko
  made_on date not null,                                            -- kada užpildyta (misijos vietos diena)
  who text not null default '' check (length(who) <= 500),
  place text not null check (length(place) between 1 and 200),
  what text not null check (length(what) between 1 and 5000),
  study jsonb,                                                      -- naujausias tyrimo variantas; tuščia: dar netirta
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_post text not null default '',
  made_at timestamptz not null default now(),
  unique (mission_id, no)
);
create index mission_complaints_made_by on public.mission_complaints (made_by);
create table public.mission_complaint_notes (
  id bigint generated always as identity primary key,
  complaint_id text not null references public.mission_complaints(id),
  mission_id text not null references public.missions(id),
  what text not null check (what in ('note', 'study')),
  note text not null default '' check (length(note) <= 5000),
  data jsonb,
  by_name text not null,
  at timestamptz not null default now(),
  check ((data is not null) = (what = 'study') and (note <> '') = (what = 'note'))
);
create index mission_complaint_notes_complaint on public.mission_complaint_notes (complaint_id, id);
create index mission_complaint_notes_mission on public.mission_complaint_notes (mission_id);

create table public.sobriety_checks (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  at timestamptz not null,
  kind text not null check (kind in ('daily', 'extra')),            -- kasdienė arba neplaninė
  how text not null check (how in ('alcohol', 'drugs')),            -- alkotesteriu arba greituoju testu
  present integer not null check (present between 1 and 1000),
  tested integer not null check (tested between 0 and present),
  note text not null default '' check (length(note) <= 1000),       -- kodėl ne visi arba kodėl neplaninė
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_at timestamptz not null default now(),
  void_at timestamptz,
  void_name text,
  void_note text check (length(void_note) between 1 and 1000),
  check (note <> '' or tested = present and kind = 'daily'),
  check (num_nonnulls(void_at, void_name, void_note) in (0, 3))
);
create index sobriety_checks_mission on public.sobriety_checks (mission_id, at);
create index sobriety_checks_made_by on public.sobriety_checks (made_by);
-- Pažeidimas: susieja patikrą, žmogų ir iš jos sukurtą incidentą
create table public.sobriety_breaches (
  incident_id text primary key references public.mission_incidents(id),
  check_id text not null references public.sobriety_checks(id),
  mission_id text not null references public.missions(id),
  crew_id text not null references public.crew(id),
  what text not null check (what in ('positive', 'refused')),
  unique (check_id, crew_id)
);
create index sobriety_breaches_mission on public.sobriety_breaches (mission_id);
create index sobriety_breaches_crew on public.sobriety_breaches (crew_id);

do $$ declare t text; begin
  foreach t in array array['mission_complaints', 'mission_complaint_notes', 'sobriety_checks', 'sobriety_breaches'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
    if to_regprocedure('deze.cloud_lock()') is not null then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t, 'mission_id');
    end if;
  end loop;
end $$;
create trigger mission_complaint_notes_locked before update or delete on public.mission_complaint_notes for each row execute function private.log_locked();
create trigger sobriety_breaches_locked before update or delete on public.sobriety_breaches for each row execute function private.log_locked();

-- ---------- skundai ----------
-- lead – mato ir tiria visus, own – gali užpildyti
create function private.complaint_who(p_id text, out lead boolean, out own boolean, out post text) language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.event_who(p_id);
  select z.post into post from private.outing_crew(p_id) z where z.id = w.crew;
  lead := (private.outing_who(p_id)).boss or coalesce(post in ('vadovas', 'pavaduotojas', 'med_vadovas'), false);
  own := lead or w.own;
end $$;
create function public.complaint_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.complaint_who(p_id);
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'tz', m.tz, 'now', now(), 'today', private.job_day(p_id), 'me', jsonb_build_object('lead', w.lead, 'add', w.own),
      'country', (select left(c.ref, 2) from public.mission_complaints c where c.mission_id = p_id order by c.no desc limit 1))
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object('list', (select coalesce(jsonb_agg(to_jsonb(c) - array['mission_id', 'made_by', 'study'] || jsonb_build_object(
      'state', case when c.study is null then 'new' when jsonb_array_length(c.study -> 'outcomes') = 0 then 'study' else 'done' end, 'study', case when w.lead then c.study end,
      'notes', (select coalesce(jsonb_agg(jsonb_build_object('at', n.at, 'by', n.by_name, 'what', n.what, 'note', n.note, 'data', n.data) order by n.id), '[]') from public.mission_complaint_notes n where n.complaint_id = c.id and w.lead)) order by c.no desc), '[]')
    from public.mission_complaints c where c.mission_id = p_id and (w.lead or c.made_by = auth.uid())));
end $$;
create function public.complaint_add(p_id text, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare w record; v_at timestamptz := nullif(p ->> 'at', '')::timestamptz; v_land text := upper(private.trip_text(p, 'country')); v_no integer; v_ref text; t date := private.job_day(p_id);
begin
  select * into w from private.complaint_who(p_id);
  perform private.need(w.own, 'denied');
  perform private.need(coalesce(v_land ~ '^[A-Z]{2}$', false), 'complaint_country');
  perform private.need(v_at is not null, 'event_at');
  perform private.need(v_at <= now() + interval '5 minutes', 'event_future');
  perform private.need(private.trip_text(p, 'place') <> '', 'complaint_place');
  perform private.need(private.trip_text(p, 'what') <> '', 'complaint_what');
  perform private.need(length(private.trip_text(p, 'what')) <= 5000 and length(private.trip_text(p, 'who')) <= 500 and length(private.trip_text(p, 'place')) <= 200, 'too_long');
  perform pg_advisory_xact_lock(hashtextextended('mission_complaint:' || p_id, 0));
  select coalesce(max(no), 0) + 1 into v_no from public.mission_complaints where mission_id = p_id;
  v_ref := v_land || to_char(t, '/YY/MM/') || lpad(v_no::text, greatest(2, length(v_no::text)), '0');
  insert into public.mission_complaints (mission_id, no, ref, at, made_on, who, place, what, made_by, made_name, made_post)
    values (p_id, v_no, v_ref, v_at, t, private.trip_text(p, 'who'), private.trip_text(p, 'place'), private.trip_text(p, 'what'), auth.uid(), private.name_of(auth.uid()), coalesce(w.post, ''));
  return v_ref;
end $$;
create function public.complaint_note(p_complaint text, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.mission_complaints; w record; v_note text := trim(coalesce(p_note, ''));
begin
  select * into c from public.mission_complaints where id = p_complaint;
  perform private.need(c.id is not null, 'mission_not_found');
  select * into w from private.complaint_who(c.mission_id);
  perform private.need(w.lead or w.own and c.made_by = auth.uid(), 'denied');
  perform private.need(v_note <> '', 'incident_note'); perform private.need(length(v_note) <= 5000, 'too_long');
  insert into public.mission_complaint_notes (complaint_id, mission_id, what, note, by_name) values (c.id, c.mission_id, 'note', v_note, private.name_of(auth.uid()));
end $$;
-- Tyrimas. Be išvados jis lieka nebaigtas. p_seen – kiek eigos įrašų žmogus matė, kad du žmonės vienas kito neperrašytų
create function public.complaint_study(p_complaint text, p_seen integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare c public.mission_complaints; w record; d jsonb; o integer[]; v_on date := nullif(p ->> 'on', '')::date;
begin
  select * into c from public.mission_complaints where id = p_complaint for update;
  perform private.need(c.id is not null, 'mission_not_found');
  select * into w from private.complaint_who(c.mission_id);
  perform private.need(w.lead, 'denied');
  perform private.need(p_seen = (select count(*) from public.mission_complaint_notes where complaint_id = c.id), 'conflict');
  perform private.need(coalesce(jsonb_typeof(p -> 'outcomes'), 'array') = 'array', 'bad_request');
  select coalesce(array_agg(distinct x::integer order by x::integer), '{}') into o from jsonb_array_elements_text(p -> 'outcomes') x;
  perform private.need(o <@ array[1, 2, 3, 4], 'bad_request');
  perform private.need(v_on is not null and v_on <= private.job_day(c.mission_id), 'complaint_on');
  perform private.need(private.trip_text(p, 'by') <> '', 'complaint_by');
  perform private.need(cardinality(o) = 0 or private.trip_text(p, 'summary') <> '', 'complaint_summary');
  perform private.need(not o @> array[1, 2], 'complaint_both');
  perform private.need(not 2 = any (o) or private.trip_text(p, 'actions') <> '', 'complaint_actions');
  perform private.need(length(private.trip_text(p, 'by')) <= 500 and length(private.trip_text(p, 'summary')) <= 5000 and length(private.trip_text(p, 'actions')) <= 5000, 'too_long');
  d := jsonb_build_object('on', v_on, 'by', private.trip_text(p, 'by'), 'summary', private.trip_text(p, 'summary'), 'outcomes', to_jsonb(o), 'actions', private.trip_text(p, 'actions'));
  if d = c.study - 'done_on' then return; end if;
  d := d || jsonb_build_object('done_on', private.job_day(c.mission_id));
  insert into public.mission_complaint_notes (complaint_id, mission_id, what, data, by_name) values (c.id, c.mission_id, 'study', d, private.name_of(auth.uid()));
  update public.mission_complaints set study = d where id = c.id;
end $$;

-- ---------- blaivumo patikra ----------
create function private.sober_who(p_id text, out inc boolean, out may boolean) language sql stable security definer set search_path = '' as $$
  select w.inc, w.inc or w.edit from private.event_who(p_id) w
$$;
create function public.sober_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.sober_who(p_id);
  perform private.need(w.may, 'denied');
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'tz', m.tz, 'now', now(), 'today', private.job_day(p_id), 'me', jsonb_build_object('add', w.may, 'inc', w.inc))
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object(
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.name), '[]') from private.outing_crew(p_id) z join public.crew c on c.id = z.id),
    -- Vardus prie pažeidimų mato tik tie, kas mato patį incidentą
    'list', (select coalesce(jsonb_agg(to_jsonb(s) - array['mission_id', 'made_by'] || jsonb_build_object('mine', coalesce(s.made_by = auth.uid(), false),
        'bad', (select count(*) from public.sobriety_breaches b where b.check_id = s.id),
        'breaches', (select coalesce(jsonb_agg(jsonb_build_object('incident', n.id, 'name', c.name, 'what', b.what, 'state', n.state) order by c.name), '[]') from public.sobriety_breaches b join public.mission_incidents n on n.id = b.incident_id join public.crew c on c.id = b.crew_id where b.check_id = s.id and (w.inc or n.made_by = auth.uid()))) order by s.at desc), '[]')
      from public.sobriety_checks s where s.mission_id = p_id));
end $$;
-- p.breaches: [{crew, what, about, did}]; about – pranešimo tekstas naudotojo kalba
create function public.sober_add(p_id text, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare w record; v_at timestamptz := coalesce(nullif(p ->> 'at', '')::timestamptz, now()); v_note text := private.trip_text(p, 'note'); v_present integer; v_tested integer; s text; b jsonb; n text; v_refused integer := 0; v_positive integer := 0;
begin
  select * into w from private.sober_who(p_id);
  perform private.need(w.may, 'denied');
  perform private.need(coalesce(p ->> 'kind' in ('daily', 'extra') and p ->> 'how' in ('alcohol', 'drugs'), false), 'bad_request');
  perform private.need(v_at <= now() + interval '5 minutes', 'event_future');
  perform private.need(coalesce(p ->> 'present', '') ~ '^\d{1,3}$' and coalesce(p ->> 'tested', '') ~ '^\d{1,3}$', 'sober_count');
  v_present := (p ->> 'present')::integer; v_tested := (p ->> 'tested')::integer;
  perform private.need(v_present > 0 and v_tested <= v_present, 'sober_count');
  perform private.need(p ->> 'kind' = 'daily' or v_note <> '', 'sober_why');
  perform private.need(v_tested = v_present or v_note <> '', 'sober_rest');
  perform private.need(length(v_note) <= 1000, 'too_long');
  perform private.need(coalesce(jsonb_typeof(p -> 'breaches'), 'array') = 'array', 'bad_request');
  insert into public.sobriety_checks (mission_id, at, kind, how, present, tested, note, made_by, made_name)
    values (p_id, v_at, p ->> 'kind', p ->> 'how', v_present, v_tested, v_note, auth.uid(), private.name_of(auth.uid())) returning id into s;
  for b in select value from jsonb_array_elements(p -> 'breaches') loop
    perform private.need(b ->> 'crew' in (select id from private.outing_crew(p_id)), 'not_going');
    perform private.need(coalesce(b ->> 'what' in ('positive', 'refused'), false), 'sober_what');
    perform private.need(private.trip_text(b, 'did') <> '', 'sober_did');
    if b ->> 'what' = 'refused' then v_refused := v_refused + 1; else v_positive := v_positive + 1; end if;
    n := public.incident_add(p_id, jsonb_build_object('kind', 'other', 'at', v_at, 'what', private.trip_text(b, 'about'), 'who', (select name from public.crew where id = b ->> 'crew'), 'did', private.trip_text(b, 'did'), 'hurt', '0'));
    insert into public.sobriety_breaches (incident_id, check_id, mission_id, crew_id, what) values (n, s, p_id, b ->> 'crew', b ->> 'what');
  end loop;
  -- Atsisakiusio patikrinti nepavyko, o testas nustatytas tik patikrintam
  perform private.need(v_positive <= v_tested and v_refused <= v_present - v_tested, 'sober_match');
  return s;
end $$;
create function public.sober_void(p_check text, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare s public.sobriety_checks; w record; v_note text := trim(coalesce(p_note, ''));
begin
  select * into s from public.sobriety_checks where id = p_check for update;
  perform private.need(s.id is not null, 'mission_not_found');
  select * into w from private.sober_who(s.mission_id);
  perform private.need(w.inc or w.may and s.made_by = auth.uid(), 'denied');
  perform private.need(s.void_at is null, 'conflict');
  perform private.need(v_note <> '', 'need_reason'); perform private.need(length(v_note) <= 1000, 'too_long');
  perform private.need(not exists (select 1 from public.sobriety_breaches b join public.mission_incidents n on n.id = b.incident_id where b.check_id = s.id and n.state = 'open'), 'sober_open');
  update public.sobriety_checks set void_at = now(), void_name = private.name_of(auth.uid()), void_note = v_note where id = s.id;
end $$;

-- ---------- savas darbas paruoštame sąraše ----------
create function public.job_list_add(p_id text, p_list text, p_after integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; v_name text := private.trip_text(p, 'name'); v_note text := private.trip_text(p, 'note'); v_roles text[] := private.job_pick(p, 'roles', 'role'); v_crew text[] := private.job_pick(p, 'crew_ids', 'crew'); n integer; m integer;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss, 'denied');
  perform private.need(length(v_name) between 1 and 200 and length(v_note) <= 1000, 'job_name');
  perform private.need(v_roles <@ (select array_agg(id) from public.crew_roles), 'bad_request');
  perform private.need(v_crew <@ (select coalesce(array_agg(id), '{}') from private.outing_crew(p_id)), 'not_going');
  perform 1 from public.missions where id = p_id for update;
  select count(*), max(step) into n, m from public.mission_jobs where mission_id = p_id and active and list = p_list;
  perform private.need(n > 0 and p_after between 0 and m, 'conflict');
  perform private.need(m < 99, 'job_list_full');
  update public.mission_jobs set step = step + 1, version = version + 1 where mission_id = p_id and active and list = p_list and step > p_after;
  insert into public.mission_jobs (mission_id, name, note, daily, roles, crew_ids, from_day, made_name, list, step) values (p_id, v_name, v_note, false, v_roles, v_crew, private.job_day(p_id), private.name_of(auth.uid()), p_list, p_after + 1);
  perform private.mission_log(p_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', 'added', 'name', v_name)));
end $$;

-- ---------- sąsajos su kitais langais ----------
-- „Mano darbuose“: skundai be išvados tiems, kas juos tiria
create function private.work_complaints(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb := '[]'; x record;
begin
  if not private.module_on(p_team, 'mis') then return r; end if;
  for x in select c.id, c.ref, c.mission_id, i.name from public.mission_complaints c join public.module_items i on i.id = c.mission_id
      where i.team_id = p_team and (c.study is null or c.study -> 'outcomes' = '[]') and not private.is_closed(c.mission_id) order by c.made_at loop
    begin
      if (private.complaint_who(x.mission_id)).lead then r := r || jsonb_build_object('id', x.id, 'no', x.ref, 'ref', x.mission_id, 'mission', x.name); end if;
    exception when raise_exception then null; end;
  end loop;
  return r;
end $$;
create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('private.event_auto(text,timestamptz,timestamptz)', $a$  ) z where z.at >=$a$, $a$    union all
    select s.at, jsonb_build_object('src', 'sober', 'what', s.how, 'by', s.made_name, 'tested', s.tested, 'present', s.present, 'bad', (select count(*) from public.sobriety_breaches b where b.check_id = s.id)) from public.sobriety_checks s where s.mission_id = p_id and s.void_at is null
    union all
    select c.made_at, jsonb_build_object('src', 'complaint', 'no', c.ref) from public.mission_complaints c where c.mission_id = p_id
  ) z where z.at >=$a$);
  perform pg_temp.patch('private.incident_json(public.mission_incidents)', $a$'mine', $a$, $a$'breach', (select jsonb_build_object('what', b.what, 'how', s.how, 'kind', s.kind, 'by', s.made_name) from public.sobriety_breaches b join public.sobriety_checks s on s.id = b.check_id where b.incident_id = i.id), 'mine', $a$);
  perform pg_temp.patch('private.closing_open(text)', $a$    'ships', $a$, $a$    'complaints', (select count(*) from public.mission_complaints where mission_id = p_id and (study is null or study -> 'outcomes' = '[]')),
    'ships', $a$);
  perform pg_temp.patch('public.my_work(text)', $a$'jobs', $a$, $a$'complaints', nullif(private.work_complaints(p_team), '[]'), 'jobs', $a$);
  perform pg_temp.patch('public.event_brief(text)', $a$  return jsonb_build_object($a$, $a$  return jsonb_build_object('sober', case when w.inc or w.edit then (select jsonb_build_object('tested', s.tested, 'present', s.present) from public.sobriety_checks s join public.missions m on m.id = s.mission_id where s.mission_id = p_id and s.void_at is null and (s.at at time zone coalesce(m.tz, 'Europe/Vilnius'))::date = t order by s.kind = 'daily' desc, s.at desc limit 1) end,
    'complaints', case when (private.complaint_who(p_id)).lead then (select count(*) from public.mission_complaints where mission_id = p_id and (study is null or study -> 'outcomes' = '[]')) end, 'check', w.inc or w.edit, $a$);
end $do$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname = 'private' and p.proname in ('complaint_who', 'sober_who', 'work_complaints')) or (n.nspname = 'public' and p.proname in ('complaint_state', 'complaint_add', 'complaint_note', 'complaint_study', 'sober_state', 'sober_add', 'sober_void', 'job_list_add')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
    if f::text !~ '^private\.' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;
select private.lock_teams();
