-- Mokymai, 2 dalis: programos, tęstiniai ir praktiniai mokymai, išoriniai kursai, instruktoriaus įrašas „baigė“.
-- Paleidžiama vieną kartą po 20270722000000_ivykiu_registras.sql. Mokymų grupių (20270722000000_mokymu_grupes.sql) nereikia, bet su jomis veikia.
--
-- Taisyklės:
--  * training_passes yra vienintelis įrašas, kad žmogus baigė mokymus; jį rodo nario kortelė. Kandidatui tapus nariu įrašai lieka jam.
--    Žmogus nurodomas nario arba kandidato id, todėl paskyros nereikia;
--  * praktinę dalį („meet“) patvirtina tik instruktorius: jis pažymi, kas ir kada kursą baigė. Taip pažymimi ir nariai be paskyros;
--  * instruktoriaus įrašą galima atšaukti, paties žmogaus baigto kurso – ne;
--  * programa yra kursų rinkinys. Kam skirta programa, tam prieinami ir visi jos kursai, o privalomos programos kursai tampa privalomi;
--  * tęstinė programa (months) savo žmonėms sutrumpina kursų galiojimą. Jis skaičiuojamas rodant, todėl galioja ir seniau baigtiems kursams.

-- ============ Lentelės ============
alter table public.trainings drop constraint trainings_who_check, add constraint trainings_who_check check (who in ('all', 'medic', 'logist', 'lead', 'cand')),
  add column hours numeric(5, 1) check (hours > 0 and hours <= 999);
alter table public.training_parts drop constraint training_parts_kind_check, add constraint training_parts_kind_check check (kind in ('text', 'file', 'link', 'live', 'meet', 'quiz', 'video'));
-- Ištrynus paskyrą įrašas lieka nario kortelėje
alter table public.training_passes drop constraint training_passes_user_id_fkey, add constraint training_passes_user_id_fkey foreign key (user_id) references auth.users(id) on delete set null,
  alter column user_id drop not null,
  add column crew_id text references public.crew(id),
  add column candidate_id text references public.candidates(id),
  add column hours numeric(5, 1),
  -- kas patvirtino; null – kursą baigė pats žmogus sistemoje
  add column by_name text,
  -- kieno rezultatas (pavyzdžiui, mokymų grupės); tokį įrašą pakeičia ar atšaukia tik jo šaltinis
  add column ref text;
create unique index training_passes_crew on public.training_passes (training_id, crew_id, round) where crew_id is not null;
create unique index training_passes_candidate on public.training_passes (training_id, candidate_id, round) where candidate_id is not null;
update public.training_passes p set crew_id = k.id from public.crew k where k.user_id = p.user_id and k.team_id = p.team_id;
update public.training_passes p set candidate_id = d.id from public.candidates d where d.user_id = p.user_id and d.team_id = p.team_id and p.crew_id is null;

create table public.training_programs (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  title text not null check (title <> '' and length(title) <= 120),
  about text not null default '' check (length(about) <= 1000),
  who text not null default 'all' check (who in ('all', 'medic', 'logist', 'lead', 'cand')),
  must boolean not null default false,
  due date,
  -- tęstinė: kas kiek mėnesių kursai kartojami; null – vienkartinė
  months integer check (months between 1 and 120),
  state text not null default 'draft' check (state in ('draft', 'open', 'closed')),
  by_name text not null,
  created_at timestamptz not null default now(),
  check (must or due is null)
);
create index training_programs_team on public.training_programs (team_id);
create table public.training_program_items (
  program_id text not null references public.training_programs(id),
  training_id text not null references public.trainings(id),
  team_id text not null references public.teams(id),
  sort integer not null,
  primary key (program_id, training_id)
);
create index training_program_items_course on public.training_program_items (training_id);
alter table public.training_programs enable row level security;
alter table public.training_program_items enable row level security;
revoke all on public.training_programs, public.training_program_items from public, anon, authenticated;
create trigger action_traced after insert or update or delete on public.training_programs for each row execute function private.trace('training_program', 'mok');

-- Kandidatui tapus nariu arba susiejus paskyrą su nariu, seniau baigti kursai priskiriami nario kortelei
create function private.training_joined() returns trigger language plpgsql security definer set search_path = '' as $$
declare k text := case tg_table_name when 'crew' then to_jsonb(new) ->> 'id' else to_jsonb(new) ->> 'crew_id' end; d text := case tg_table_name when 'candidates' then to_jsonb(new) ->> 'id' end;
begin
  if k is not null then
    update public.training_passes p set crew_id = k where (p.user_id = new.user_id or p.candidate_id = d) and p.team_id = new.team_id and p.crew_id is null
      and not exists (select 1 from public.training_passes o where o.crew_id = k and o.training_id = p.training_id and o.round = p.round);
  end if;
  return null;
end $$;
create trigger training_joined after insert or update of user_id on public.crew for each row execute function private.training_joined();
create trigger training_joined after update of crew_id on public.candidates for each row execute function private.training_joined();

-- ============ Kam skirta ============
-- Žmonės, kuriems skirtas kursas ar programa; id – nario arba kandidato. Narys be paskyros pats kurso baigti negali, bet sąraše matomas
create function private.training_aud(p_team text, p_who text) returns table (id text, user_id uuid, name text, role text) language sql stable security definer set search_path = '' as $$
  select k.id, k.user_id, k.name, k.role from public.crew k
    where p_who <> 'cand' and k.team_id = p_team and k.active and (p_who = 'all' or exists (select 1 from public.crew_roles r where r.id = any (k.also || k.role) and case p_who when 'medic' then r.medic when 'lead' then r.grp = 'valdymo' else r.grp = 'logistikos' end))
  union all select d.id, d.user_id, d.name, null from public.candidates d where p_who = 'cand' and d.team_id = p_team and d.status = 'active'
$$;
create function private.training_fit(p_team text, p_who text, u uuid, k text) returns boolean language sql stable security definer set search_path = '' as $$
  select case when p_who = 'cand' then exists (select 1 from public.candidates d where (d.id = k or d.user_id = u) and d.team_id = p_team and d.status = 'active')
    else exists (select 1 from public.crew c where (c.id = k or c.user_id = u) and c.team_id = p_team and c.active and (p_who = 'all' or exists (select 1 from public.crew_roles r where r.id = any (c.also || c.role) and case p_who when 'medic' then r.medic when 'lead' then r.grp = 'valdymo' else r.grp = 'logistikos' end))) end
$$;
create or replace function private.training_people(c public.trainings) returns table (crew_id text, user_id uuid, name text, role text) language sql stable security definer set search_path = '' as $$
  select case when c.who <> 'cand' then a.id end, a.user_id, a.name, a.role from private.training_aud(c.team_id, c.who) a
$$;
-- Paskelbtos programos, pagal kurias šis kursas skirtas šiam žmogui
create function private.training_progs(p_course text, u uuid, k text) returns setof public.training_programs language sql stable security definer set search_path = '' as $$
  select g.* from public.training_program_items i join public.training_programs g on g.id = i.program_id where i.training_id = p_course and g.state = 'open' and private.training_fit(g.team_id, g.who, u, k)
$$;
create or replace function private.training_mine(c public.trainings) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(c.state = 'open' and case private.training_me(c.team_id) when 'crew' then c.who <> 'cand' or exists (select 1 from private.training_progs(c.id, auth.uid(), null)) when 'cand' then c.who = 'cand' or exists (select 1 from private.training_progs(c.id, auth.uid(), null)) end, false)
$$;

-- ============ Baigimo įrašas ============
create function private.training_last(p_course text, u uuid, k text) returns public.training_passes language sql stable security definer set search_path = '' as $$
  select p.* from public.training_passes p where p.training_id = p_course and (p.user_id = u or p.crew_id = k or p.candidate_id = k) order by p.at desc, p.id desc limit 1
$$;
-- Iki kada galioja: kurso galiojimas arba trumpesnis tęstinės programos laikas
create function private.training_end(p public.training_passes) returns date language sql stable security definer set search_path = '' as $$
  select least(p.until, (select ((p.at at time zone 'Europe/Vilnius')::date + make_interval(months => min(g.months)))::date from private.training_progs(p.training_id, p.user_id, coalesce(p.crew_id, p.candidate_id)) g))
$$;
create or replace function private.training_round(p_course text, u uuid) returns integer language sql stable security definer set search_path = '' as $$
  select case when x.id is null then 1 when e.d < private.today() + least(60, (e.d - (x.at at time zone 'Europe/Vilnius')::date) / 4) then (select max(q.round) + 1 from public.training_passes q where q.training_id = p_course and (q.user_id = u or q.crew_id = x.crew_id)) end
  from (select 1) o left join lateral private.training_last(p_course, u, null) x on true left join lateral (select private.training_end(x) d) e on true
$$;
-- Vienintelė vieta, kur įrašoma, kad kursas baigtas. k – nario arba kandidato id. p_by null – baigė pats žmogus sistemoje.
-- Su p_ref kviečiant pakartotinai antro įrašo nekuriama
create function private.training_give(c public.trainings, u uuid, k text, p_at timestamptz, p_by text, p_ref text default null) returns void language plpgsql security definer set search_path = '' as $$
declare m text; d text; a uuid; r integer;
begin
  select x.id, x.user_id into m, a from public.crew x where x.team_id = c.team_id and (x.id = k or k is null and x.user_id = u);
  if m is null then select x.id, x.user_id into d, a from public.candidates x where x.team_id = c.team_id and (x.id = k or k is null and x.user_id = u); end if;
  perform private.need(m is not null or d is not null, 'bad_request'); u := coalesce(u, a);
  perform pg_advisory_xact_lock(860, hashtext(c.id || coalesce(u::text, m, d)));
  if p_ref is not null and exists (select 1 from public.training_passes p where p.training_id = c.id and p.ref = p_ref and (p.user_id = u or p.crew_id = m or p.candidate_id = d)) then return; end if;
  r := coalesce(case when u is not null then private.training_round(c.id, u) end, (select max(p.round) + 1 from public.training_passes p where p.training_id = c.id and (p.user_id = u or p.crew_id = m or p.candidate_id = d)), 1);
  insert into public.training_passes (team_id, training_id, user_id, crew_id, candidate_id, round, at, until, hours, by_name, ref)
    values (c.team_id, c.id, u, m, d, r, p_at, ((p_at at time zone 'Europe/Vilnius')::date + make_interval(months => c.months))::date, c.hours, p_by, p_ref);
end $$;
-- Šaltinis atšaukia savo įrašą (pavyzdžiui, grupės rezultatas pataisytas į „nebaigė“)
create function private.training_untake(p_course text, k text, p_ref text) returns void language sql security definer set search_path = '' as $$
  delete from public.training_passes p where p.training_id = p_course and p.ref = p_ref and (p.crew_id = k or p.candidate_id = k)
$$;

-- ============ Nario langas ============
-- Ar kursas šiam žmogui privalomas ir iki kada: pagal patį kursą arba pagal programą
create function private.training_need(c public.trainings, u uuid, k text) returns table (must boolean, due date, months integer) language sql stable security definer set search_path = '' as $$
  select own.o or coalesce(g.must, false), least(case when own.o then c.due end, g.due), least(c.months, g.months)
  from (select c.must and private.training_fit(c.team_id, c.who, u, k) o) own, (select bool_or(x.must) must, min(x.due) filter (where x.must) due, min(x.months) months from private.training_progs(c.id, u, k) x) g
$$;
create or replace function private.training_part(p public.training_parts, p_keys boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_strip_nulls(jsonb_build_object('id', p.id, 'version', p.version, 'kind', p.kind, 'title', p.title, 'file', nullif(p.file_name, ''), 'type', nullif(p.file_type, ''), 'at', p.data -> 'at', 'host', p.data -> 'host', 'url', p.data -> 'url', 'place', p.data -> 'place', 'text', p.data -> 'text',
    'items', (select jsonb_agg(case when p_keys then x else x - 'ok' end order by n) from jsonb_array_elements(p.data -> 'items') with ordinality q(x, n))))
$$;
create or replace function public.my_training() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'about', c.about, 'who', c.who, 'due', w.due, 'months', w.months, 'hours', c.hours, 'at', c.opened_at, 'today', private.today(), 'reminded', c.reminded_at,
      'must', w.must, 'open', r.n is not null,
      'pass', case when l.id is not null then jsonb_build_object('at', (l.at at time zone 'Europe/Vilnius')::date, 'until', private.training_end(l), 'by', l.by_name) end,
      'parts', coalesce((select jsonb_agg(private.training_part(p, false) || jsonb_build_object(
          'done', r.n is null or exists (select 1 from public.training_marks m where m.part_id = p.id and m.user_id = auth.uid() and m.round = r.n),
          'going', exists (select 1 from public.training_going g where g.part_id = p.id and g.user_id = auth.uid() and g.going)) order by p.sort)
        from public.training_parts p where p.training_id = c.id and p.active), '[]')) order by w.due nulls last, c.title), '[]')
  from public.trainings c cross join lateral private.training_need(c, auth.uid(), null) w cross join lateral (select private.training_round(c.id, auth.uid()) n) r left join lateral private.training_last(c.id, auth.uid(), null) l on true
  where c.team_id in (select private.my_teams()) and c.state = 'open' and private.training_mine(c)
$$;
-- Paties žmogaus programos; kursai yra my_training sąraše
create function public.my_programs() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'title', g.title, 'about', g.about, 'must', g.must, 'due', g.due, 'months', g.months,
      'items', (select coalesce(jsonb_agg(i.training_id order by i.sort), '[]') from public.training_program_items i join public.trainings c on c.id = i.training_id where i.program_id = g.id and c.state = 'open')) order by g.due nulls last, g.title), '[]')
  from public.training_programs g where g.state = 'open' and g.team_id in (select private.my_teams()) and private.training_me(g.team_id) is not null and private.training_fit(g.team_id, g.who, auth.uid(), null)
$$;
create or replace function public.my_training_mark(p_part text, p_answers integer[] default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.training_parts; c public.trainings; r integer; wrong jsonb;
begin
  select * into p from public.training_parts where id = p_part and active;
  select * into c from public.trainings where id = p.training_id for share;
  perform private.need(c.id is not null and private.training_mine(c), 'training_gone');
  -- praktinę dalį patvirtina instruktorius
  perform private.need(p.kind not in ('video', 'meet'), 'bad_request');
  perform pg_advisory_xact_lock(860, hashtext(c.id || auth.uid()::text));
  r := private.training_round(c.id, auth.uid());
  perform private.need(r is not null, 'training_done');
  if p.kind = 'live' then perform private.need((p.data ->> 'at')::timestamptz <= now(), 'training_early'); end if;
  if p.kind = 'quiz' and not exists (select 1 from public.training_marks where part_id = p.id and user_id = auth.uid() and round = r) then
    select jsonb_agg(n - 1 order by n) into wrong from jsonb_array_elements(p.data -> 'items') with ordinality q(x, n) where (x ->> 'ok')::int is distinct from p_answers[n];
    if wrong is not null then return jsonb_build_object('wrong', wrong, 'done', false); end if;
  end if;
  insert into public.training_marks (part_id, user_id, round, team_id) values (p.id, auth.uid(), r, c.team_id) on conflict do nothing;
  if exists (select 1 from public.training_parts x where x.training_id = c.id and x.active and x.kind <> 'video' and not exists (select 1 from public.training_marks m where m.part_id = x.id and m.user_id = auth.uid() and m.round = r)) then
    return jsonb_build_object('done', false);
  end if;
  perform private.training_give(c, auth.uid(), null, now(), null);
  return jsonb_build_object('done', true, 'until', private.training_end(private.training_last(c.id, auth.uid(), null)));
end $$;
create or replace function public.my_training_going(p_part text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare p public.training_parts; c public.trainings;
begin
  select * into p from public.training_parts where id = p_part and active and kind in ('live', 'meet');
  select * into c from public.trainings where id = p.training_id;
  perform private.need(c.id is not null and private.training_mine(c), 'training_gone');
  insert into public.training_going (part_id, user_id, team_id, going) values (p.id, auth.uid(), c.team_id, coalesce(p_on, false))
    on conflict (part_id, user_id) do update set going = excluded.going;
end $$;

-- ============ Instruktoriaus langas ============
-- own – kursas skirtas žmogui tiesiogiai, ne per programą
create function private.training_all(c public.trainings) returns table (id text, user_id uuid, name text, role text, own boolean) language sql stable security definer set search_path = '' as $$
  select x.id, x.user_id, x.name, x.role, bool_or(x.own) from (
    select a.*, true own from private.training_aud(c.team_id, c.who) a
    union all select a.*, false from public.training_program_items i join public.training_programs g on g.id = i.program_id and g.state = 'open' cross join lateral private.training_aud(g.team_id, g.who) a where i.training_id = c.id) x
  group by 1, 2, 3, 4
$$;
create or replace function public.training_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lv smallint := private.my_level(p_team, 'mok');
begin
  perform private.need(lv >= 1, 'denied');
  return jsonb_build_object('level', lv, 'today', private.today(), 'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'version', c.version, 'title', c.title, 'about', c.about, 'who', c.who, 'must', c.must, 'due', c.due, 'months', c.months, 'hours', c.hours, 'state', c.state,
      'at', c.opened_at, 'reminded', c.reminded_at, 'by', c.by_name, 'aud', (select count(*) from private.training_people(c)),
      'parts', coalesce((select jsonb_agg(private.training_part(p, lv >= 2) || jsonb_build_object('going', (select count(*) from public.training_going g where g.part_id = p.id and g.going)) order by p.sort) from public.training_parts p where p.training_id = c.id and p.active), '[]'),
      'people', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'role', x.role, 'own', x.own, 'account', x.user_id is not null, 'at', (s.at at time zone 'Europe/Vilnius')::date, 'until', private.training_end(s), 'pass', case when s.by_name is not null and s.ref is null then s.id end, 'by', s.by_name,
          'part', case when x.user_id is null then 0 else (select count(*) from public.training_marks m join public.training_parts p on p.id = m.part_id and p.active where p.training_id = c.id and m.user_id = x.user_id and m.round = private.training_round(c.id, x.user_id)) end) order by x.name)
        from private.training_all(c) x left join lateral private.training_last(c.id, x.user_id, x.id) s on true where c.state <> 'draft'), '[]')
    ) order by c.created_at desc) from public.trainings c where c.team_id = p_team), '[]'),
    'programs', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'version', g.version, 'title', g.title, 'about', g.about, 'who', g.who, 'must', g.must, 'due', g.due, 'months', g.months, 'state', g.state, 'by', g.by_name, 'aud', (select count(*) from private.training_aud(g.team_id, g.who)),
      'items', (select coalesce(jsonb_agg(i.training_id order by i.sort), '[]') from public.training_program_items i where i.program_id = g.id),
      'people', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'role', x.role, 'account', x.user_id is not null, 'n', private.program_done(g.id, x.user_id, x.id)) order by x.name) from private.training_aud(g.team_id, g.who) x where g.state <> 'draft'), '[]')
    ) order by g.created_at desc) from public.training_programs g where g.team_id = p_team), '[]'));
end $$;
-- Kiek paskelbtų programos kursų žmogus yra baigęs ir jie dar galioja
create function private.program_done(p_program text, u uuid, k text) returns integer language sql stable security definer set search_path = '' as $$
  select count(*)::integer from public.training_program_items i join public.trainings c on c.id = i.training_id and c.state = 'open' cross join lateral private.training_last(c.id, u, k) l cross join lateral (select private.training_end(l) d) e
  where i.program_id = p_program and l.id is not null and (e.d is null or e.d >= private.today())
$$;

create or replace function public.training_save(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare c public.trainings; n public.trainings;
begin
  if p_id is not null then select * into c from public.trainings where id = p_id for update; end if;
  perform private.need(private.my_level(coalesce(c.team_id, p_team), 'mok') >= 2 and (p_id is null or c.team_id = p_team), 'denied');
  perform private.need(p_id is null or c.version = p_version, 'conflict');
  perform private.need(length(trim(p ->> 'title')) between 1 and 120, 'need_title');
  perform private.need(coalesce(p ->> 'hours', '1') ~ '^\d{1,3}(\.\d)?$' and coalesce((p ->> 'hours')::numeric, 1) > 0, 'bad_hours');
  n.must := coalesce((p ->> 'must')::boolean, false); n.due := case when n.must then nullif(p ->> 'due', '')::date end; n.months := (p ->> 'months')::int; n.hours := (p ->> 'hours')::numeric;
  perform private.need(not n.must or n.due is not null, 'need_due');
  perform private.need(n.due is null or n.due >= private.today() or n.due is not distinct from c.due, 'past_due');
  perform private.need(length(coalesce(p ->> 'about', '')) <= 1000 and coalesce(p ->> 'who', '') in ('all', 'medic', 'logist', 'lead', 'cand') and (n.months is null or n.months between 1 and 120), 'bad_request');
  if p_id is null then
    insert into public.trainings (team_id, title, about, who, must, due, months, hours, by_name)
      values (p_team, trim(p ->> 'title'), trim(coalesce(p ->> 'about', '')), p ->> 'who', n.must, n.due, n.months, n.hours, private.name_of(auth.uid())) returning id into p_id;
  else
    update public.trainings set title = trim(p ->> 'title'), about = trim(coalesce(p ->> 'about', '')), who = p ->> 'who', must = n.must, due = n.due, months = n.months, hours = n.hours, version = version + 1 where id = p_id;
  end if;
  return p_id;
end $$;
create or replace function private.training_data(p_kind text, p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare u text := trim(coalesce(p ->> 'url', '')); a timestamptz; x jsonb; r jsonb := '[]'; opts jsonb;
begin
  if p_kind in ('live', 'meet', 'link') then
    perform private.need(u = '' or (u ~ '^https://[^\s"<>]+$' and length(u) <= 500), 'bad_url');
  end if;
  if p_kind = 'text' then
    perform private.need(length(trim(coalesce(p ->> 'text', ''))) between 1 and 20000, 'need_text');
    return jsonb_build_object('text', trim(p ->> 'text'));
  elsif p_kind = 'link' then
    perform private.need(u <> '', 'bad_url');
    return jsonb_build_object('url', u);
  elsif p_kind in ('live', 'meet') then
    begin a := (p ->> 'at')::timestamptz; exception when others then a := null; end;
    -- praktinių mokymų data gali būti dar nežinoma
    perform private.need(a is not null or p_kind = 'meet' and coalesce(p ->> 'at', '') = '', 'need_time');
    return jsonb_strip_nulls(jsonb_build_object('at', a, 'host', left(trim(coalesce(p ->> 'host', '')), 120), 'url', case when p_kind = 'live' then u end, 'place', case when p_kind = 'meet' then left(trim(coalesce(p ->> 'place', '')), 300) end));
  elsif p_kind = 'quiz' then
    perform private.need(jsonb_typeof(p -> 'items') = 'array' and jsonb_array_length(p -> 'items') between 1 and 50, 'need_items');
    for x in select value from jsonb_array_elements(p -> 'items') loop
      select jsonb_agg(trim(v) order by n) into opts from jsonb_array_elements_text(x -> 'a') with ordinality q(v, n);
      perform private.need(length(trim(x ->> 'q')) between 1 and 500 and jsonb_array_length(opts) between 2 and 6 and (x ->> 'ok')::int between 0 and jsonb_array_length(opts) - 1
        and not exists (select 1 from jsonb_array_elements_text(opts) v where length(v) not between 1 and 300), 'need_items');
      r := r || jsonb_build_object('q', trim(x ->> 'q'), 'a', opts, 'ok', (x ->> 'ok')::int);
    end loop;
    return jsonb_build_object('items', r);
  end if;
  return '{}';
end $$;
create or replace function public.training_save_part(p_course text, p_id text, p_version integer, p jsonb, p_name text default '', p_data text default '') returns text language plpgsql security definer set search_path = '' as $$
declare c public.trainings := private.training_edit(p_course); o public.training_parts; k text := p ->> 'kind'; f bytea; ft text; d jsonb;
begin
  if p_id is not null then
    select * into o from public.training_parts where id = p_id and training_id = c.id and active;
    perform private.need(o.id is not null and o.version = p_version, 'conflict'); k := o.kind;
  end if;
  perform private.need(coalesce(k, '') in ('text', 'file', 'link', 'live', 'meet', 'quiz', 'video'), 'bad_request');
  perform private.need(length(trim(p ->> 'title')) between 1 and 120, 'need_title');
  d := private.training_data(k, p);
  if k = 'file' then
    perform private.need(p_id is not null or coalesce(p_data, '') <> '', 'need_file');
    if coalesce(p_data, '') <> '' then
      perform private.need(length(p_data) <= 7000000, 'big_file');
      begin f := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
      -- Tas pats atpažinimas kaip misijos dokumentams, tik iš nešifruoto failo pradžios
      ft := private.training_type(f, p_name);
      perform private.need(ft is not null and length(trim(p_name)) between 1 and 200, 'bad_file');
      perform private.need(length(f) <= 5242880, 'big_file');
      -- Duomenų bazės vieta bendra visiems moduliams
      perform private.need(length(f) + coalesce((select sum(length(data)) from public.training_files where team_id = c.team_id and part_id is distinct from p_id), 0) <= 157286400, 'training_full');
    end if;
  end if;
  if p_id is null then
    perform private.need((select count(*) from public.training_parts where training_id = c.id and active) < 40, 'bad_request');
    insert into public.training_parts (team_id, training_id, sort, kind, title, data, file_name, file_type)
      values (c.team_id, c.id, coalesce((select max(sort) from public.training_parts where training_id = c.id), 0) + 1, k, trim(p ->> 'title'), d, case when f is null then '' else trim(p_name) end, coalesce(ft, '')) returning id into p_id;
  else
    update public.training_parts set title = trim(p ->> 'title'), data = d, version = version + 1, file_name = case when f is null then file_name else trim(p_name) end, file_type = coalesce(ft, file_type) where id = p_id;
  end if;
  if f is not null then insert into public.training_files values (p_id, c.team_id, f) on conflict (part_id) do update set data = excluded.data; end if;
  return p_id;
end $$;

-- Pažymi, kad žmonės kursą baigė. p_who – narių arba kandidatų id
create function public.training_record(p_course text, p_who text[], p_at date) returns integer language plpgsql security definer set search_path = '' as $$
declare c public.trainings := private.training_edit(p_course); x record; l public.training_passes; n integer := 0;
begin
  perform private.need(c.state <> 'draft', 'conflict');
  perform private.need(p_at between private.today() - 3650 and private.today(), 'record_date');
  perform private.need(cardinality(p_who) between 1 and 500, 'record_who');
  for x in select k.id k, k.user_id u from public.crew k where k.id = any (p_who) and k.team_id = c.team_id and k.active
      union all select d.id, d.user_id from public.candidates d where d.id = any (p_who) and d.team_id = c.team_id and d.status = 'active' order by 1, 2 loop
    l := private.training_last(c.id, x.u, x.k); n := n + 1;
    -- tą pačią dieną antro įrašo nekuriama
    if l.id is null or (l.at at time zone 'Europe/Vilnius')::date <> p_at then perform private.training_give(c, x.u, x.k, (p_at + time '12:00') at time zone 'Europe/Vilnius', private.name_of(auth.uid())); end if;
  end loop;
  perform private.need(n = cardinality(p_who), 'conflict');
  return n;
end $$;
create function public.training_unrecord(p_pass bigint) returns void language plpgsql security definer set search_path = '' as $$
declare p public.training_passes; c public.trainings;
begin
  select * into p from public.training_passes where id = p_pass; c := private.training_edit(p.training_id);
  perform private.need(p.by_name is not null and p.ref is null, 'bad_request');
  delete from public.training_passes where id = p_pass;
end $$;

-- ============ Programos ============
create function public.program_save(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare g public.training_programs; n public.training_programs; ids text[];
begin
  if p_id is not null then select * into g from public.training_programs where id = p_id for update; end if;
  perform private.need(private.my_level(coalesce(g.team_id, p_team), 'mok') >= 2 and (p_id is null or g.team_id = p_team), 'denied');
  perform private.need(p_id is null or g.version = p_version, 'conflict');
  perform private.need(length(trim(p ->> 'title')) between 1 and 120, 'need_title');
  n.must := coalesce((p ->> 'must')::boolean, false); n.due := case when n.must then nullif(p ->> 'due', '')::date end; n.months := (p ->> 'months')::int;
  perform private.need(not n.must or n.due is not null, 'need_due');
  perform private.need(n.due is null or n.due >= private.today() or n.due is not distinct from g.due, 'past_due');
  perform private.need(length(coalesce(p ->> 'about', '')) <= 1000 and coalesce(p ->> 'who', '') in ('all', 'medic', 'logist', 'lead', 'cand') and (n.months is null or n.months between 1 and 120) and jsonb_typeof(p -> 'items') = 'array', 'bad_request');
  select coalesce(array_agg(x order by i), '{}') into ids from jsonb_array_elements_text(p -> 'items') with ordinality q(x, i);
  perform private.need(cardinality(ids) <= 60 and (select count(distinct c.id) from public.trainings c where c.id = any (ids) and c.team_id = p_team) = cardinality(ids), 'bad_request');
  if g.state = 'open' then
    -- paskelbtoje programoje jau esantis kursas gali būti laikinai nuimtas, bet nauji turi būti paskelbti
    perform private.need(cardinality(ids) > 0, 'program_empty');
    perform private.need(not exists (select 1 from public.trainings c where c.id = any (ids) and c.state <> 'open' and not exists (select 1 from public.training_program_items i where i.program_id = p_id and i.training_id = c.id)), 'program_draft');
  end if;
  if p_id is null then
    insert into public.training_programs (team_id, title, about, who, must, due, months, by_name) values (p_team, trim(p ->> 'title'), trim(coalesce(p ->> 'about', '')), p ->> 'who', n.must, n.due, n.months, private.name_of(auth.uid())) returning id into p_id;
  else
    update public.training_programs set title = trim(p ->> 'title'), about = trim(coalesce(p ->> 'about', '')), who = p ->> 'who', must = n.must, due = n.due, months = n.months, version = version + 1 where id = p_id;
    delete from public.training_program_items where program_id = p_id and training_id <> all (ids);
  end if;
  insert into public.training_program_items (program_id, training_id, team_id, sort) select p_id, x, p_team, i from unnest(ids) with ordinality q(x, i) on conflict (program_id, training_id) do update set sort = excluded.sort;
  return p_id;
end $$;
create function public.program_set_state(p_id text, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare g public.training_programs;
begin
  select * into g from public.training_programs where id = p_id for update;
  perform private.need(g.id is not null and private.my_level(g.team_id, 'mok') >= 2, 'denied');
  perform private.need(g.version = p_version, 'conflict');
  perform private.need(p_to in ('open', 'closed') and g.state <> p_to, 'bad_request');
  if p_to = 'closed' then perform private.need(g.state = 'draft' or private.my_level(g.team_id, 'mok') >= 3, 'denied');
  else
    perform private.need(exists (select 1 from public.training_program_items where program_id = p_id), 'program_empty');
    perform private.need(not exists (select 1 from public.training_program_items i join public.trainings c on c.id = i.training_id where i.program_id = p_id and c.state <> 'open'), 'program_draft');
    perform private.need(g.due is null or g.due >= private.today(), 'past_due');
  end if;
  update public.training_programs set state = p_to, version = version + 1 where id = p_id;
end $$;

-- ============ Nario kortelė ============
create or replace function public.member_training(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare k public.crew;
begin
  select * into k from public.crew where id = p_crew;
  perform private.need(k.id is not null and greatest(private.my_level(k.team_id, 'kom'), private.my_level(k.team_id, 'mok')) >= 1, 'denied');
  if not private.module_on(k.team_id, 'mok') then return null; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'must', q.must, 'due', q.due, 'at', (s.at at time zone 'Europe/Vilnius')::date, 'until', private.training_end(s), 'hours', s.hours, 'by', s.by_name) order by s.at is not null, s.at desc, c.title)
    from public.trainings c cross join lateral (select c.state = 'open' and w.must must, w.due from private.training_need(c, k.user_id, k.id) w) q left join lateral private.training_last(c.id, k.user_id, k.id) s on true
    where c.team_id = k.team_id and (s.id is not null or q.must)), '[]');
end $$;
-- Programos ir per pastaruosius 12 mėnesių sukauptos valandos
create function public.member_programs(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare k public.crew;
begin
  select * into k from public.crew where id = p_crew;
  perform private.need(k.id is not null and greatest(private.my_level(k.team_id, 'kom'), private.my_level(k.team_id, 'mok')) >= 1, 'denied');
  if not private.module_on(k.team_id, 'mok') then return null; end if;
  return jsonb_build_object('hours', (select coalesce(sum(p.hours), 0) from public.training_passes p where p.team_id = k.team_id and (p.crew_id = k.id or p.user_id = k.user_id) and p.at > now() - interval '12 months'),
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'title', g.title, 'must', g.must, 'due', g.due, 'months', g.months, 'n', private.program_done(g.id, k.user_id, k.id),
      'all', (select count(*) from public.training_program_items i join public.trainings c on c.id = i.training_id where i.program_id = g.id and c.state = 'open')) order by g.title)
      from public.training_programs g where g.team_id = k.team_id and g.state = 'open' and private.training_fit(g.team_id, g.who, k.user_id, k.id)), '[]'));
end $$;

do $do$ begin if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if; end $do$;

revoke execute on function private.training_joined(), private.training_aud(text, text), private.training_fit(text, text, uuid, text), private.training_progs(text, uuid, text), private.training_last(text, uuid, text), private.training_end(public.training_passes),
  private.training_give(public.trainings, uuid, text, timestamptz, text, text), private.training_untake(text, text, text), private.training_need(public.trainings, uuid, text), private.training_all(public.trainings), private.program_done(text, uuid, text),
  public.my_programs(), public.training_record(text, text[], date), public.training_unrecord(bigint), public.program_save(text, text, integer, jsonb), public.program_set_state(text, integer, text), public.member_programs(text) from public, anon, authenticated;
grant execute on function public.my_programs(), public.training_record(text, text[], date), public.training_unrecord(bigint), public.program_save(text, text, integer, jsonb), public.program_set_state(text, integer, text), public.member_programs(text) to authenticated;
