-- Mokymų grupės: iš kandidatų renkama viena įvadinių mokymų (vėliau ir pratybų) grupė. Tas pats įrašas rodomas Atrankoje ir Mokymuose.
-- Paleidžiama vieną kartą po 20270721000000_misijos_uzduotys.sql.
--
-- Taisyklės:
--  * kurių etapų kandidatai renkami į grupes, nustato komanda (selection_setup: stages[].group);
--  * grupę mato turintys teisę „atr“ arba „mok“, sudaro ir rezultatus pažymi turintys bent vieną iš jų 2 lygiu;
--  * į kitą atrankos etapą kandidatus perkelia tik vedantys atranką (atr 2);
--  * kandidatas vienu metu gali būti tik vienoje nebaigtoje grupėje;
--  * kandidatas mato laiką, vietą, kas moko ir ar baigė, bet ne kitų dalyvių vardus ir ne pastabas apie save;
--  * pakeitus laiką ar vietą, kandidatų atsakymai, ar dalyvaus, prašomi iš naujo;
--  * nutraukus atranką kandidatas išimamas iš nebaigtų grupių, o pastabos apie jį ištrinamos. Rezultatas lieka.

create table public.train_groups (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  name text not null check (name <> '' and length(name) <= 120),
  -- atrankos etapas, kurio kandidatams skirta grupė
  stage text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  place text not null default '' check (length(place) <= 500),
  teachers text not null default '' check (length(teachers) <= 300),
  info text not null default '' check (length(info) <= 2000),
  places integer check (places between 1 and 500),
  -- kursas, kurį reikia baigti iki mokymų
  training_id text references public.trainings(id),
  state text not null default 'open' check (state in ('open', 'done', 'cancelled')),
  by_name text not null,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index train_groups_team on public.train_groups (team_id, starts_at);
create table public.train_group_people (
  group_id text not null references public.train_groups(id),
  candidate_id text not null references public.candidates(id),
  team_id text not null references public.teams(id),
  -- ar dalyvaus: atsako pats kandidatas, null – dar neatsakė
  going boolean,
  result text check (result in ('passed', 'failed', 'absent')),
  note text not null default '' check (length(note) <= 1000),
  primary key (group_id, candidate_id)
);
create index train_group_people_candidate on public.train_group_people (candidate_id);
alter table public.train_groups enable row level security;
alter table public.train_group_people enable row level security;
revoke all on public.train_groups, public.train_group_people from public, anon, authenticated;
create trigger action_traced after insert or update or delete on public.train_groups for each row execute function private.trace('train_group', 'mok');

-- ============ Pagalbinės ============
create function private.group_level(t text) returns smallint language sql stable security definer set search_path = '' as $$
  select greatest(private.my_level(t, 'atr'), private.my_level(t, 'mok'))
$$;
create function private.group_stage(s jsonb, p_stage text) returns boolean language sql immutable set search_path = '' as $$
  select exists (select 1 from jsonb_array_elements(s -> 'stages') e where e ->> 'id' = p_stage and e -> 'group' = 'true')
$$;
-- Grupė, pagal kurią sprendžiama, ar kandidatas dar laukia: nebaigta, o jei jos nėra, paskutinė jo dabartinio etapo grupė
create function private.cand_group(c public.candidates) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', g.id, 'name', g.name, 'state', g.state, 'starts', g.starts_at, 'ends', g.ends_at, 'result', p.result, 'going', p.going)
  from public.train_group_people p join public.train_groups g on g.id = p.group_id
  where p.candidate_id = c.id and (g.state = 'open' or g.state = 'done' and g.stage = c.stage) order by g.state = 'open' desc, p.result = 'passed' desc nulls last, g.starts_at desc limit 1
$$;
create function private.group_waits(c public.candidates, s jsonb) returns boolean language sql stable security definer set search_path = '' as $$
  select c.status = 'active' and private.group_stage(s, c.stage) and not exists (select 1 from public.train_group_people p join public.train_groups g on g.id = p.group_id
    where p.candidate_id = c.id and (g.state = 'open' or g.state = 'done' and g.stage = c.stage and p.result = 'passed'))
$$;
-- Atidaroma keitimui: užrakinama, kad dviejų žmonių pakeitimai nesusimaišytų
create function private.group_open(p_id text, p_version integer) returns public.train_groups language plpgsql security definer set search_path = '' as $$
declare g public.train_groups;
begin
  perform pg_advisory_xact_lock(861);
  select * into g from public.train_groups where id = p_id for update;
  perform private.need(private.group_level(g.team_id) >= 2, 'denied');
  perform private.need(g.version = p_version, 'conflict');
  return g;
end $$;

-- ============ Langas ============
create function public.group_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lv smallint := private.group_level(p_team); atr boolean := private.my_level(p_team, 'atr') >= 2; s jsonb := private.sel_setup(p_team);
begin
  perform private.need(lv >= 1, 'denied');
  return jsonb_build_object('level', lv, 'atr', atr, 'stages', (select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', e ->> 'name', 'group', e -> 'group' = 'true') order by n), '[]') from jsonb_array_elements(s -> 'stages') with ordinality x(e, n)),
    'courses', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.title) from public.trainings t where t.team_id = p_team and t.who = 'cand' and t.state = 'open' and private.module_on(p_team, 'mok')), '[]'),
    'list', coalesce((select jsonb_agg(to_jsonb(g) - 'team_id' || jsonb_build_object('course', (select t.title from public.trainings t where t.id = g.training_id),
        'people', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'status', c.status, 'account', c.user_id is not null, 'going', p.going, 'result', p.result,
            'studied', case when g.training_id is not null then exists (select 1 from public.training_passes q where q.training_id = g.training_id and q.user_id = c.user_id) end)
          || case when lv >= 2 then jsonb_build_object('note', p.note) else '{}' end
          -- ko trūksta šio ir ankstesnių etapų dokumentuose, mato tik vedantys atranką
          || case when atr and c.status = 'active' and g.state = 'done' and c.stage = g.stage then jsonb_build_object('lack', (select coalesce(jsonb_agg(d ->> 'name'), '[]') from jsonb_array_elements(private.sel_docs(c, s, true)) d
              where (d ->> 'must')::boolean and d ->> 'status' <> 'ok' and private.stage_no(s, d ->> 'stage') <= private.stage_no(s, g.stage))) else '{}' end order by c.name)
          from public.train_group_people p join public.candidates c on c.id = p.candidate_id where p.group_id = g.id), '[]')) order by g.state = 'open' desc, case when g.state = 'open' then g.starts_at end, g.starts_at desc)
      from public.train_groups g where g.team_id = p_team), '[]'),
    -- kas gali būti įtrauktas; busy – jau kitoje nebaigtoje grupėje, passed – savo etapo mokymus jau baigė
    'free', case when lv >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'waits', private.group_waits(c, s), 'group', private.cand_group(c)) order by c.name)
      from public.candidates c where c.team_id = p_team and c.status = 'active'), '[]') end);
end $$;

-- ============ Veiksmai ============
create function public.group_save(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare g public.train_groups; s jsonb; a timestamptz; b timestamptz; n text := trim(coalesce(p ->> 'name', '')); pl text := trim(coalesce(p ->> 'place', '')); who text[]; course text := nullif(p ->> 'course', ''); c text; moved boolean;
begin
  if p_id is not null then g := private.group_open(p_id, p_version); else perform pg_advisory_xact_lock(861); end if;
  perform private.need(private.group_level(p_team) >= 2 and (p_id is null or g.team_id = p_team), 'denied');
  perform private.need(p_id is null or g.state = 'open', 'conflict');
  s := private.sel_setup(p_team);
  perform private.need(length(n) between 1 and 120, 'need_title');
  perform private.need(p ->> 'stage' is not null and (private.group_stage(s, p ->> 'stage') or p ->> 'stage' is not distinct from g.stage), 'bad_request');
  perform private.need(pg_input_is_valid(coalesce(p ->> 'starts', ''), 'timestamptz') and pg_input_is_valid(coalesce(p ->> 'ends', ''), 'timestamptz') and coalesce(p ->> 'starts', '') ~ '^20\d\d-' and coalesce(p ->> 'ends', '') ~ '^20\d\d-', 'group_time');
  a := (p ->> 'starts')::timestamptz; b := (p ->> 'ends')::timestamptz;
  perform private.need(b > a and b <= a + interval '31 days', 'group_order');
  perform private.need(length(pl) <= 500 and length(coalesce(p ->> 'teachers', '')) <= 300 and length(coalesce(p ->> 'info', '')) <= 2000 and coalesce(p ->> 'places', '1') ~ '^\d{1,3}$' and coalesce((p ->> 'places')::integer, 1) between 1 and 500 and jsonb_typeof(p -> 'people') = 'array', 'bad_request');
  perform private.need(course is null or course = g.training_id or exists (select 1 from public.trainings t where t.id = course and t.team_id = p_team and t.who = 'cand' and t.state = 'open'), 'bad_request');
  select coalesce(array_agg(distinct x), '{}') into who from jsonb_array_elements_text(p -> 'people') x;
  perform private.need(cardinality(who) <= coalesce((p ->> 'places')::integer, 500), 'group_full');
  -- Kandidatai užrakinami ta pačia tvarka, kad tuo metu nebūtų nutraukta jų atranka
  perform 1 from public.candidates x where x.id = any (who) order by x.id for share;
  perform private.need((select count(*) from public.candidates x where x.id = any (who) and x.team_id = p_team and x.status = 'active') = cardinality(who), 'conflict');
  perform private.need(not exists (select 1 from public.train_group_people q join public.train_groups o on o.id = q.group_id where o.state = 'open' and q.candidate_id = any (who) and o.id is distinct from p_id), 'group_busy');
  moved := g.starts_at is distinct from a or g.ends_at is distinct from b or g.place is distinct from pl;
  if p_id is null then
    insert into public.train_groups (team_id, name, stage, starts_at, ends_at, place, teachers, info, places, training_id, by_name)
      values (p_team, n, p ->> 'stage', a, b, pl, trim(coalesce(p ->> 'teachers', '')), trim(coalesce(p ->> 'info', '')), (p ->> 'places')::integer, course, private.name_of(auth.uid())) returning id into p_id;
  else
    update public.train_groups set version = version + 1, name = n, stage = p ->> 'stage', starts_at = a, ends_at = b, place = pl, teachers = trim(coalesce(p ->> 'teachers', '')), info = trim(coalesce(p ->> 'info', '')), places = (p ->> 'places')::integer, training_id = course where id = p_id;
    if moved then update public.train_group_people set going = null where group_id = p_id; end if;
  end if;
  for c in delete from public.train_group_people where group_id = p_id and candidate_id <> all (who) returning candidate_id loop perform private.sel_log(c, 'group_out', jsonb_build_object('name', n)); end loop;
  for c in insert into public.train_group_people (group_id, candidate_id, team_id) select p_id, x, p_team from unnest(who) x on conflict do nothing returning candidate_id loop perform private.sel_log(c, 'group_in', jsonb_build_object('name', n, 'at', a)); end loop;
  return p_id;
end $$;
-- p: [{id, result, note}]. p_done false: rezultatai įrašomi, bet mokymai dar nebaigti; pabaigus rezultatą dar galima pataisyti
create function public.group_mark(p_id text, p_version integer, p jsonb, p_done boolean) returns void language plpgsql security definer set search_path = '' as $$
declare g public.train_groups := private.group_open(p_id, p_version); x record;
begin
  perform private.need(g.state in ('open', 'done') and p_done is not null and (p_done or g.state = 'open'), 'conflict');
  perform private.need(g.starts_at <= now(), 'group_early');
  perform private.need(jsonb_typeof(p) = 'array' and not exists (select 1 from jsonb_array_elements(p) e where coalesce(e ->> 'result', 'passed') not in ('passed', 'failed', 'absent') or length(coalesce(e ->> 'note', '')) > 1000), 'bad_request');
  perform private.need(not p_done or exists (select 1 from public.train_group_people where group_id = p_id), 'group_empty');
  for x in select q.candidate_id c, q.result was, nullif(e ->> 'result', '') now, trim(coalesce(e ->> 'note', '')) note, d.status from public.train_group_people q join public.candidates d on d.id = q.candidate_id join jsonb_array_elements(p) e on e ->> 'id' = q.candidate_id where q.group_id = p_id for update of q loop
    -- nutrauktos atrankos kandidato pastabos nebeįrašomos
    update public.train_group_people set result = x.now, note = case when x.status = 'ended' then '' else x.note end where group_id = p_id and candidate_id = x.c;
    if p_done and (g.state = 'open' or x.was is distinct from x.now) and x.now is not null then perform private.sel_log(x.c, 'group_' || x.now, jsonb_build_object('name', g.name)); end if;
  end loop;
  perform private.need(not p_done or not exists (select 1 from public.train_group_people where group_id = p_id and result is null), 'group_results');
  update public.train_groups set version = version + 1, state = case when p_done then 'done' else state end where id = p_id;
end $$;
create function public.group_cancel(p_id text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare g public.train_groups := private.group_open(p_id, p_version); c text;
begin
  perform private.need(g.state = 'open', 'conflict');
  update public.train_groups set version = version + 1, state = 'cancelled' where id = p_id;
  for c in select candidate_id from public.train_group_people where group_id = p_id loop perform private.sel_log(c, 'group_cancelled', jsonb_build_object('name', g.name)); end loop;
end $$;
-- Baigusieji perkeliami į kitą etapą; kas tuo metu jau perkeltas ar nutrauktas, praleidžiamas
create function public.group_next(p_id text, p_version integer, p_who text[]) returns integer language plpgsql security definer set search_path = '' as $$
declare g public.train_groups := private.group_open(p_id, p_version); s jsonb; nxt text; c text; n integer := 0;
begin
  perform private.need(private.my_level(g.team_id, 'atr') >= 2, 'denied');
  s := private.sel_setup(g.team_id); nxt := s #>> array['stages', private.stage_no(s, g.stage)::text, 'id'];
  perform private.need(g.state = 'done' and nxt is not null, 'conflict');
  -- tas pats užraktas, kaip ir keičiant etapą ar atrankos nustatymus
  perform pg_advisory_xact_lock(859);
  for c in select d.id from public.train_group_people q join public.candidates d on d.id = q.candidate_id where q.group_id = p_id and q.result = 'passed' and d.id = any (p_who) and d.status = 'active' and d.stage = g.stage order by d.id loop
    perform public.set_candidate_stage(c, g.stage, nxt); n := n + 1;
  end loop;
  return n;
end $$;

-- ============ Paties kandidato puslapis ============
create function private.my_group(c public.candidates) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', g.id, 'version', g.version, 'name', g.name, 'state', g.state, 'starts', g.starts_at, 'ends', g.ends_at, 'place', g.place, 'teachers', g.teachers, 'info', g.info, 'going', p.going,
    'result', case when g.state = 'done' then p.result end,
    'course', (select jsonb_build_object('id', t.id, 'title', t.title, 'done', exists (select 1 from public.training_passes q where q.training_id = t.id and q.user_id = c.user_id)) from public.trainings t where t.id = g.training_id and t.state = 'open' and private.module_on(g.team_id, 'mok')))
  from public.train_group_people p join public.train_groups g on g.id = p.group_id
  where p.candidate_id = c.id and c.status = 'active' and (g.state = 'open' or g.stage = c.stage) order by g.state = 'open' desc, g.starts_at desc limit 1
$$;
create function public.my_group_going(p_id text, p_version integer, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); g public.train_groups;
begin
  select * into g from public.train_groups where id = p_id for share;
  perform private.need(c.id is not null and c.status = 'active' and p_on is not null and exists (select 1 from public.train_group_people where group_id = p_id and candidate_id = c.id), 'denied');
  -- pasikeitus laikui atsakymas į senąjį neįrašomas
  perform private.need(g.version = p_version and g.state = 'open' and g.starts_at > now(), 'conflict');
  update public.train_group_people set going = p_on where group_id = p_id and candidate_id = c.id;
end $$;

-- ============ „Mano darbai“ ============
create function private.work_groups(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select nullif(jsonb_strip_nulls(jsonb_build_object(
    'due', (select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by g.ends_at) from public.train_groups g where g.team_id = p_team and g.state = 'open' and g.ends_at <= now()),
    'wait', (select nullif(count(*), 0) from public.candidates c where private.my_level(p_team, 'atr') >= 2 and c.team_id = p_team and private.group_waits(c, private.sel_setup(p_team))))), '{}')
  where private.group_level(p_team) >= 2
$$;

-- ============ Esamų funkcijų papildymas ============
-- Keičiama tik nurodyta vieta, visa kita lieka kaip buvo. Jei vietos nėra arba jų ne tiek, migracija sustoja.
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('private.clean_setup(jsonb)', $a$'info', trim(coalesce(e ->> 'info', ''))) order by n) into s$a$, $a$'info', trim(coalesce(e ->> 'info', ''))) || case when e -> 'group' = 'true' then '{"group": true}'::jsonb else '{}' end order by n) into s$a$);
  perform pg_temp.patch('public.selection_list(text)', $a$'talk', (select jsonb_build_object('status', i.status$a$, $a$'group', private.cand_group(c), 'group_waits', private.group_waits(c, s), 'talk', (select jsonb_build_object('status', i.status$a$);
  perform pg_temp.patch('public.my_selection()', $a$'form', case when c.status = 'active' then private.form_state(c, s) end$a$, $a$'group', private.my_group(c), 'form', case when c.status = 'active' then private.form_state(c, s) end$a$);
  perform pg_temp.patch('public.end_candidate(text, boolean)', 'update public.interviews set version', $a$delete from public.train_group_people p using public.train_groups g where g.id = p.group_id and g.state = 'open' and p.candidate_id = c.id;
    update public.train_group_people set note = '' where candidate_id = c.id and note <> '';
    update public.interviews set version$a$);
  perform pg_temp.patch('public.my_work(text)', $a$'tasks', private.work_tasks(p_team)$a$, $a$'tasks', private.work_tasks(p_team), 'groups', private.work_groups(p_team)$a$);
  perform pg_temp.patch('private.home_days(text, public.crew)', $a$union all select greatest(until, t), 'kom',$a$, $a$union all select q.d::date, 'atr', jsonb_strip_nulls(jsonb_build_object('k', 'group', 'at', case when q.d::date = (g.starts_at at time zone z)::date then g.starts_at end, 'text', g.name, 'place', g.place, 'ref', g.id))
      from public.train_groups g cross join lateral generate_series(greatest((g.starts_at at time zone z)::date, t)::timestamp, least((g.ends_at at time zone z)::date, e)::timestamp, interval '1 day') q(d) where g.team_id = p_team and private.my_level(p_team, 'atr') >= 1 and g.state <> 'cancelled'
    union all select greatest(until, t), 'kom',$a$);
  -- Naujų komandų pradinė tvarka
  perform pg_temp.patch('private.first_selection()', 'pranešime atskirai."}', 'pranešime atskirai.", "group": true}');
end $do$;

-- Įvadinių mokymų etapą jau turinčioms komandoms grupės įjungiamos iš karto
update public.selection_setup set data = jsonb_set(data, '{stages}', (select jsonb_agg(case when e ->> 'id' = 'mokymai' then e || '{"group": true}' else e end order by n) from jsonb_array_elements(data -> 'stages') with ordinality x(e, n)))
  where private.stage_no(data, 'mokymai') is not null;

select private.lock_teams();

revoke execute on function private.group_level(text), private.group_stage(jsonb, text), private.cand_group(public.candidates), private.group_waits(public.candidates, jsonb), private.group_open(text, integer), private.my_group(public.candidates), private.work_groups(text),
  public.group_state(text), public.group_save(text, text, integer, jsonb), public.group_mark(text, integer, jsonb, boolean), public.group_cancel(text, integer), public.group_next(text, integer, text[]), public.my_group_going(text, integer, boolean) from public, anon, authenticated;
grant execute on function public.group_state(text), public.group_save(text, text, integer, jsonb), public.group_mark(text, integer, jsonb, boolean), public.group_cancel(text, integer), public.group_next(text, integer, text[]), public.my_group_going(text, integer, boolean) to authenticated;
