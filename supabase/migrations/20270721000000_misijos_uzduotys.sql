-- Misijos užduotys: vienkartiniai ir kasdien pasikartojantys darbai vietoje. Vykimo ir atvykimo darbai (trip_tasks) yra atskirai.
-- Paleidžiama vieną kartą po 20270717000000_bendri_dokumentai.sql.
--
-- Taisyklės:
--  * užduotis skiriama rolei (tada pasikeitus pamainai ji nepasimeta), konkrečiam žmogui arba visai komandai;
--  * skiria ir keičia galintis keisti misiją, misijos vadovas ir budintis;
--  * pažymi tas, kam skirta, arba tas, kas gali skirti; neatliktai būtina priežastis;
--  * kasdienė užduotis kiekvieną misijos vietos dieną pažymima iš naujo; pažymėti galima šiandienos ir vakarykštę;
--  * niekas netrinama: nereikalinga užduotis išjungiama, žymėjimai lieka;
--  * sistema nieko nesiunčia, tik parodo, kas vėluoja.

create table public.mission_jobs (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  version integer not null default 1,
  name text not null check (length(name) between 1 and 200),
  note text not null default '' check (length(note) <= 1000),
  daily boolean not null,
  role text references public.crew_roles(id),
  crew_id text references public.crew(id),
  due_at timestamptz,          -- vienkartinės terminas; tuščia: be termino
  at_time time,                -- kasdienės laikas misijos vietoje
  from_day date not null,      -- kasdienė galioja nuo; vienkartinės – sukūrimo diena, ja įrašomas ir žymėjimas
  to_day date,
  active boolean not null default true,
  made_name text not null,
  made_at timestamptz not null default now(),
  check (role is null or crew_id is null),
  check (case when daily then due_at is null and at_time is not null else at_time is null and to_day is null end),
  check (to_day >= from_day)
);
create index mission_jobs_mission on public.mission_jobs (mission_id, active);
create index mission_jobs_role on public.mission_jobs (role);
create index mission_jobs_crew on public.mission_jobs (crew_id);
create table public.mission_job_marks (
  job_id text not null references public.mission_jobs(id),
  day date not null,
  mission_id text not null references public.missions(id),
  state text not null check (state in ('done', 'not', 'open')),
  note text not null default '' check (length(note) <= 500),
  by_name text not null,
  at timestamptz not null default now(),
  primary key (job_id, day),
  check (state <> 'not' or note <> '')
);
create index mission_job_marks_mission on public.mission_job_marks (mission_id, day);

do $$ declare t text; begin
  foreach t in array array['mission_jobs', 'mission_job_marks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
    if to_regprocedure('deze.cloud_lock()') is not null then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t, 'mission_id');
    end if;
  end loop;
end $$;

create function private.job_day(p_id text) returns date language sql stable security definer set search_path = '' as $$
  select (now() at time zone coalesce((select tz from public.missions where id = p_id), 'Europe/Vilnius'))::date
$$;
create function private.job_mine(j public.mission_jobs, p_crew text) returns boolean language sql stable security definer set search_path = '' as $$
  select p_crew is not null and (j.crew_id = p_crew or j.crew_id is null and (j.role is null or exists (select 1 from private.outing_crew(j.mission_id) z where z.id = p_crew and z.post = j.role)))
$$;
-- Dabar laukiančios užduotys: vienkartinės nepažymėtos ir šios dienos kasdienės. late – laikas jau praėjo.
create function private.jobs_open(p_id text) returns table (id text, late boolean, due timestamptz) language sql stable security definer set search_path = '' as $$
  select j.id, coalesce(d.due < now(), false), d.due from public.mission_jobs j join public.missions m on m.id = j.mission_id cross join private.job_day(p_id) t
    cross join lateral (select case when j.daily then (t + j.at_time) at time zone coalesce(m.tz, 'Europe/Vilnius') else j.due_at end due) d
    left join public.mission_job_marks k on k.job_id = j.id and k.day = case when j.daily then t else j.from_day end
  where j.mission_id = p_id and j.active and coalesce(k.state, 'open') = 'open' and (not j.daily or t between j.from_day and coalesce(j.to_day, 'infinity'))
$$;

create function public.job_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; t date := private.job_day(p_id); v_edit boolean; v_all boolean;
begin
  select * into w from private.outing_who(p_id);
  v_edit := w.edit or w.duty or w.boss; v_all := v_edit or w.see;
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'now', now(), 'today', t,
      'me', jsonb_build_object('crew', w.crew, 'edit', v_edit, 'all', v_all))
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object(
    'people', case when v_edit then (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'post', z.post) order by c.name, c.id), '[]') from private.outing_crew(p_id) z join public.crew c on c.id = z.id) end,
    'jobs', (select coalesce(jsonb_agg(to_jsonb(j) - 'mission_id' || jsonb_build_object('mine', private.job_mine(j, w.crew), 'who', c.name,
        'marks', (select coalesce(jsonb_object_agg(k.day, jsonb_build_object('state', k.state, 'note', k.note, 'by', k.by_name, 'at', k.at)), '{}') from public.mission_job_marks k where k.job_id = j.id and (not j.daily or k.day >= t - 7))) order by j.at_time, j.due_at nulls last, j.name, j.id), '[]')
      from public.mission_jobs j left join public.crew c on c.id = j.crew_id where j.mission_id = p_id and j.active and (v_all or private.job_mine(j, w.crew))));
end $$;
-- Skaičiai misijos puslapiui
create function public.job_brief(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  return (select jsonb_build_object('open', count(*), 'late', count(*) filter (where late)) from private.jobs_open(p_id));
end $$;

create function public.job_save(p_id text, p_job text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; j public.mission_jobs; t date := private.job_day(p_id); v_daily boolean := coalesce((p ->> 'daily')::boolean, false); v_role text := nullif(p ->> 'role', ''); v_crew text := nullif(p ->> 'crew', '');
  v_name text := private.trip_text(p, 'name'); v_note text := private.trip_text(p, 'note'); v_active boolean := coalesce((p ->> 'active')::boolean, true); v_due timestamptz; v_time time; v_to date; v_next integer := 0;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss, 'denied');
  if p_job is not null then
    select * into j from public.mission_jobs where id = p_job and mission_id = p_id for update;
    perform private.need(j.id is not null and j.version = p_version and j.active, 'conflict');
    v_daily := j.daily;
  end if;
  if not v_active then
    perform private.need(j.id is not null, 'bad_request');
    update public.mission_jobs set active = false, version = version + 1 where id = j.id;
    perform private.mission_log(p_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', 'removed', 'name', j.name)));
    return;
  end if;
  perform private.need(length(v_name) between 1 and 200 and length(v_note) <= 1000, 'job_name');
  perform private.need(v_role is null or v_crew is null and exists (select 1 from public.crew_roles where id = v_role), 'bad_request');
  perform private.need(v_crew is null or v_crew in (select id from private.outing_crew(p_id)) or v_crew = j.crew_id, 'not_going');
  if v_daily then
    v_time := nullif(p ->> 'at_time', '')::time; v_to := nullif(p ->> 'to_day', '')::date;
    perform private.need(v_time is not null, 'job_time');
    -- Jei šios dienos laikas jau praėjo, nauja kasdienė prasideda rytoj, kad neatsirastų iškart vėluojanti
    if (now() at time zone coalesce((select tz from public.missions where id = p_id), 'Europe/Vilnius'))::time > v_time then v_next := 1; end if;
    perform private.need(coalesce(v_to >= coalesce(j.from_day, t + v_next), true), 'job_to');
  else v_due := nullif(p ->> 'due_at', '')::timestamptz; end if;
  if j.id is null then
    insert into public.mission_jobs (mission_id, name, note, daily, role, crew_id, due_at, at_time, from_day, to_day, made_name) values (p_id, v_name, v_note, v_daily, v_role, v_crew, v_due, v_time, t + v_next, v_to, private.name_of(auth.uid()));
  else
    update public.mission_jobs set version = version + 1, name = v_name, note = v_note, role = v_role, crew_id = v_crew, due_at = v_due, at_time = v_time, to_day = v_to where id = j.id;
  end if;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', case when j.id is null then 'added' else 'changed' end, 'name', v_name)));
end $$;
-- Kelios kasdienės iš karto: arba visos, arba nė viena
create function public.job_add(p_id text, p_list jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare x jsonb;
begin
  perform private.need(jsonb_typeof(p_list) = 'array' and jsonb_array_length(p_list) between 1 and 40, 'bad_request');
  for x in select value from jsonb_array_elements(p_list) loop perform public.job_save(p_id, null, null, x - 'active'); end loop;
end $$;
create function public.job_mark(p_job text, p_day date, p_state text, p_note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare j public.mission_jobs; w record; t date; v_note text := trim(coalesce(p_note, '')); was text;
begin
  select * into j from public.mission_jobs where id = p_job for update;
  perform private.need(j.id is not null, 'mission_not_found');
  select * into w from private.outing_who(j.mission_id);
  perform private.need(w.edit or w.duty or w.boss or private.job_mine(j, w.crew), 'denied');
  perform private.need(j.active, 'conflict');
  t := private.job_day(j.mission_id);
  if j.daily then perform private.need(coalesce(p_day between greatest(j.from_day, t - 1) and least(coalesce(j.to_day, t), t), false), 'job_day'); else p_day := j.from_day; end if;
  perform private.need(coalesce(p_state in ('done', 'not', 'open'), false) and length(v_note) <= 500, 'bad_request');
  perform private.need(p_state <> 'not' or v_note <> '', 'need_reason');
  select state into was from public.mission_job_marks where job_id = j.id and day = p_day;
  -- Kitas žmogus jau pažymėjo tą patį: lieka pirmojo vardas ir laikas
  if coalesce(was, 'open') = p_state and p_state <> 'not' then return; end if;
  insert into public.mission_job_marks (job_id, day, mission_id, state, note, by_name) values (j.id, p_day, j.mission_id, p_state, v_note, private.name_of(auth.uid()))
    on conflict (job_id, day) do update set state = excluded.state, note = excluded.note, by_name = excluded.by_name, at = now();
  -- Kasdienių „atlikta“ žurnale nėra, kad neužgožtų svarbesnių įrašų
  if not j.daily or p_state <> 'done' then perform private.mission_log(j.mission_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', p_state, 'name', j.name))); end if;
end $$;

-- „Mano darbuose“: man ar mano rolei skirtos užduotys, kurių dabar laukiama. Visai komandai skirtos čia nerodomos.
create function private.work_jobs(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', j.id, 'name', j.name, 'mission', i.name, 'ref', i.id, 'due', o.due, 'late', o.late, 'tz', m.tz) order by o.due nulls last, j.name), '[]')
  from public.crew c join public.module_items i on i.team_id = c.team_id join public.missions m on m.id = i.id cross join lateral private.jobs_open(m.id) o join public.mission_jobs j on j.id = o.id
  where c.user_id = auth.uid() and c.active and c.team_id = p_team and m.stage <> 'po' and private.module_on(p_team, 'mis') and not private.is_closed(m.id) and (j.role is not null or j.crew_id is not null) and private.job_mine(j, c.id)
$$;
create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.my_work(text)', $a$'tasks', private.work_tasks(p_team)$a$, $a$'tasks', private.work_tasks(p_team), 'jobs', nullif(private.work_jobs(p_team), '[]')$a$);
  perform pg_temp.patch('private.closing_open(text)', $a$'ships', $a$, $a$'jobs', (select count(*) from private.jobs_open(p_id) o join public.mission_jobs j on j.id = o.id where not j.daily),
    'ships', $a$);
end $do$;

revoke execute on function private.job_day(text), private.job_mine(public.mission_jobs, text), private.jobs_open(text), private.work_jobs(text), public.job_state(text), public.job_brief(text), public.job_save(text, text, integer, jsonb), public.job_add(text, jsonb), public.job_mark(text, date, text, text) from public, anon, authenticated;
grant execute on function public.job_state(text), public.job_brief(text), public.job_save(text, text, integer, jsonb), public.job_add(text, jsonb), public.job_mark(text, date, text, text) to authenticated;

-- Užšaldytoje aplinkoje šios lentelės taip pat nesikeičia
select private.lock_teams();
