-- Mokymai, 1 dalis: kursai iš dokumentų, vaizdo seminarų nuorodų ir klausimų, kas juos baigė.
-- Paleidžiama vieną kartą po 20270714000000_isvykos.sql.
--
-- Taisyklės:
--  * teisė „mok“: 1 mato kursus ir kas juos baigė, 2 kuria, skelbia ir primena, 3 dar nuima nuo skelbimo;
--  * nariui ir kandidatui teisės nereikia: jis mato tik paskelbtus savo komandos kursus (kandidatas – tik skirtus kandidatams);
--  * kursas baigtas, kai pažymėtos visos jo dalys, išskyrus vaizdo įrašus: jiems kol kas palikta tik vieta;
--  * klausimų teisingų atsakymų narys negauna, atsakymus tikrina duomenų bazė;
--  * baigimo įrašas nekeičiamas ir netrinamas. Pasibaigus galiojimui (arba likus 60 dienų, trumpam galiojimui – ketvirčiui laiko) kursą galima baigti iš naujo;
--  * paskelbto kurso papildymas jau baigusiems jo neatšaukia;
--  * mokymų medžiaga nėra jautri, todėl nešifruojama. Asmens duomenų ir pacientų nuotraukų į ją nekelti.

insert into public.modules values ('mok', 10);
insert into public.module_switches (id, under, sort) values ('mok', '{mok}', 13);

create table public.trainings (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  title text not null check (title <> '' and length(title) <= 120),
  about text not null default '' check (length(about) <= 1000),
  -- kam skirtas: nariai, medikai, logistai arba kandidatai
  who text not null default 'all' check (who in ('all', 'medic', 'logist', 'cand')),
  must boolean not null default false,
  due date,
  -- kiek mėnesių galioja baigus; null – neribotai
  months integer check (months between 1 and 120),
  state text not null default 'draft' check (state in ('draft', 'open', 'closed')),
  opened_at timestamptz,
  reminded_at timestamptz,
  by_name text not null,
  created_at timestamptz not null default now(),
  check (must or due is null)
);
create index trainings_team on public.trainings (team_id);
create table public.training_parts (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  training_id text not null references public.trainings(id),
  version integer not null default 1,
  sort integer not null,
  kind text not null check (kind in ('file', 'live', 'quiz', 'video')),
  title text not null check (title <> '' and length(title) <= 120),
  -- live: at, host, url; quiz: items [{q, a: [..], ok}]
  data jsonb not null default '{}',
  file_name text not null default '',
  file_type text not null default '',
  active boolean not null default true
);
create index training_parts_course on public.training_parts (training_id, sort);
-- Turinys atskirai, kad sąrašai ir žurnalas jo neskaitytų
create table public.training_files (
  part_id text primary key references public.training_parts(id),
  team_id text not null references public.teams(id),
  data bytea not null
);
create index training_files_team on public.training_files (team_id);
-- round – kelintą kartą žmogus eina kursą
create table public.training_marks (
  part_id text not null references public.training_parts(id),
  user_id uuid not null references auth.users(id) on delete cascade,
  round integer not null,
  team_id text not null references public.teams(id),
  at timestamptz not null default now(),
  primary key (part_id, user_id, round)
);
create index training_marks_user on public.training_marks (user_id);
create table public.training_going (
  part_id text not null references public.training_parts(id),
  user_id uuid not null references auth.users(id) on delete cascade,
  team_id text not null references public.teams(id),
  going boolean not null default true,
  primary key (part_id, user_id)
);
create table public.training_passes (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  training_id text not null references public.trainings(id),
  user_id uuid not null references auth.users(id) on delete cascade,
  round integer not null,
  at timestamptz not null default now(),
  until date,
  unique (training_id, user_id, round)
);
create index training_passes_user on public.training_passes (user_id);

alter table public.trainings enable row level security;
alter table public.training_parts enable row level security;
alter table public.training_files enable row level security;
alter table public.training_marks enable row level security;
alter table public.training_going enable row level security;
alter table public.training_passes enable row level security;
revoke all on public.trainings, public.training_parts, public.training_files, public.training_marks, public.training_going, public.training_passes from anon, authenticated;

create trigger action_traced after insert or update or delete on public.trainings for each row execute function private.trace('training', 'mok');
create trigger action_traced after insert or update or delete on public.training_parts for each row execute function private.trace('training_part', 'mok');
create trigger action_traced after insert or update or delete on public.training_passes for each row execute function private.trace('training_pass', 'mok');

-- ============ Kas mokosi ============
-- Kam kursas skirtas. Narys be paskyros kurso baigti negali, bet sąraše matomas
create function private.training_people(c public.trainings) returns table (crew_id text, user_id uuid, name text, role text) language sql stable security definer set search_path = '' as $$
  select k.id, k.user_id, k.name, k.role from public.crew k
    where c.who <> 'cand' and k.team_id = c.team_id and k.active and (c.who = 'all' or exists (select 1 from public.crew_roles r where r.id = any (k.also || k.role) and case c.who when 'medic' then r.medic else r.grp = 'logistikos' end))
  union all select null, d.user_id, d.name, null from public.candidates d where c.who = 'cand' and d.team_id = c.team_id and d.status = 'active'
$$;
-- Prisijungęs žmogus komandoje: crew, cand arba null
create function private.training_me(t text) returns text language sql stable security definer set search_path = '' as $$
  select case when t not in (select private.my_teams()) or not private.module_on(t, 'mok') then null
    when exists (select 1 from public.crew where team_id = t and user_id = auth.uid() and active) then 'crew'
    when exists (select 1 from public.candidates where team_id = t and user_id = auth.uid() and status = 'active') then 'cand' end
$$;
-- Ar jis šį kursą gali mokytis
create function private.training_mine(c public.trainings) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(c.state = 'open' and case private.training_me(c.team_id) when 'crew' then c.who <> 'cand' when 'cand' then c.who = 'cand' end, false)
$$;
-- Kelintą kartą kursas einamas dabar; null – baigtas ir dar galioja
create function private.training_round(p_course text, u uuid) returns integer language sql stable security definer set search_path = '' as $$
  select case when p.round is null then 1 when p.until is not null and p.until < private.today() + least(60, (p.until - p.at::date) / 4) then p.round + 1 end
  from (select 1) x left join lateral (select round, until, at from public.training_passes where training_id = p_course and user_id = u order by round desc limit 1) p on true
$$;
-- Klausimai be teisingų atsakymų
create function private.training_part(p public.training_parts, p_keys boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_strip_nulls(jsonb_build_object('id', p.id, 'version', p.version, 'kind', p.kind, 'title', p.title, 'file', nullif(p.file_name, ''), 'type', nullif(p.file_type, ''), 'at', p.data -> 'at', 'host', p.data -> 'host', 'url', p.data -> 'url',
    'items', (select jsonb_agg(case when p_keys then x else x - 'ok' end order by n) from jsonb_array_elements(p.data -> 'items') with ordinality q(x, n))))
$$;

create function public.my_training() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'about', c.about, 'who', c.who, 'due', c.due, 'months', c.months, 'at', c.opened_at, 'today', private.today(), 'reminded', c.reminded_at,
      'must', c.must and exists (select 1 from private.training_people(c) x where x.user_id = auth.uid()),
      'open', private.training_round(c.id, auth.uid()) is not null,
      'pass', (select jsonb_build_object('at', (p.at at time zone 'Europe/Vilnius')::date, 'until', p.until) from public.training_passes p where p.training_id = c.id and p.user_id = auth.uid() order by p.round desc limit 1),
      'parts', coalesce((select jsonb_agg(private.training_part(p, false) || jsonb_build_object(
          'done', exists (select 1 from public.training_marks m where m.part_id = p.id and m.user_id = auth.uid() and m.round = coalesce(private.training_round(c.id, auth.uid()), (select max(round) from public.training_passes where training_id = c.id and user_id = auth.uid()))),
          'going', exists (select 1 from public.training_going g where g.part_id = p.id and g.user_id = auth.uid() and g.going)) order by p.sort)
        from public.training_parts p where p.training_id = c.id and p.active), '[]')) order by c.due nulls last, c.title), '[]')
  from public.trainings c where c.team_id in (select private.my_teams()) and c.state = 'open' and private.training_mine(c)
$$;

-- Pažymima viena dalis. Klausimams p_answers – pasirinktų atsakymų numeriai nuo 0; wrong – kurie klausimai neteisingi
create function public.my_training_mark(p_part text, p_answers integer[] default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.training_parts; c public.trainings; r integer; wrong jsonb; u date;
begin
  select * into p from public.training_parts where id = p_part and active;
  select * into c from public.trainings where id = p.training_id for share;
  perform private.need(c.id is not null and private.training_mine(c), 'training_gone');
  perform private.need(p.kind <> 'video', 'bad_request');
  -- Du skirtukai vienu metu neturi baigti kurso du kartus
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
  u := (private.today() + make_interval(months => c.months))::date;
  insert into public.training_passes (team_id, training_id, user_id, round, until) values (c.team_id, c.id, auth.uid(), r, u);
  return jsonb_build_object('done', true, 'until', u);
end $$;
create function public.my_training_going(p_part text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare p public.training_parts; c public.trainings;
begin
  select * into p from public.training_parts where id = p_part and active and kind = 'live';
  select * into c from public.trainings where id = p.training_id;
  perform private.need(c.id is not null and private.training_mine(c), 'training_gone');
  insert into public.training_going (part_id, user_id, team_id, going) values (p.id, auth.uid(), c.team_id, coalesce(p_on, false))
    on conflict (part_id, user_id) do update set going = excluded.going;
end $$;
create function public.training_file(p_part text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.training_parts; c public.trainings;
begin
  select * into p from public.training_parts where id = p_part and active;
  select * into c from public.trainings where id = p.training_id;
  perform private.need(c.id is not null and (private.training_mine(c) or private.my_level(c.team_id, 'mok') >= 1), 'training_gone');
  return (select jsonb_build_object('name', p.file_name, 'type', p.file_type, 'data', private.b64(f.data)) from public.training_files f where f.part_id = p.id);
end $$;

-- ============ Instruktorius ============
create function public.training_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lv smallint := private.my_level(p_team, 'mok');
begin
  perform private.need(lv >= 1, 'denied');
  return jsonb_build_object('level', lv, 'today', private.today(), 'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'version', c.version, 'title', c.title, 'about', c.about, 'who', c.who, 'must', c.must, 'due', c.due, 'months', c.months, 'state', c.state,
      'at', c.opened_at, 'reminded', c.reminded_at, 'by', c.by_name, 'aud', (select count(*) from private.training_people(c)),
      'parts', coalesce((select jsonb_agg(private.training_part(p, lv >= 2) || jsonb_build_object('going', (select count(*) from public.training_going g where g.part_id = p.id and g.going)) order by p.sort) from public.training_parts p where p.training_id = c.id and p.active), '[]'),
      -- part: kiek dalių jau pažymėta; until praeityje reiškia, kad kursas nebegalioja
      'people', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'role', x.role, 'account', x.user_id is not null, 'at', (s.at at time zone 'Europe/Vilnius')::date, 'until', s.until,
          'part', (select count(*) from public.training_marks m join public.training_parts p on p.id = m.part_id and p.active where p.training_id = c.id and m.user_id = x.user_id and m.round = private.training_round(c.id, x.user_id))) order by x.name)
        from private.training_people(c) x left join lateral (select at, until from public.training_passes where training_id = c.id and user_id = x.user_id order by round desc limit 1) s on true where c.state <> 'draft'), '[]')
    ) order by c.created_at desc) from public.trainings c where c.team_id = p_team), '[]'));
end $$;

create function public.training_save(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare c public.trainings; n public.trainings;
begin
  if p_id is not null then select * into c from public.trainings where id = p_id for update; end if;
  perform private.need(private.my_level(coalesce(c.team_id, p_team), 'mok') >= 2 and (p_id is null or c.team_id = p_team), 'denied');
  perform private.need(p_id is null or c.version = p_version, 'conflict');
  perform private.need(length(trim(p ->> 'title')) between 1 and 120, 'need_title');
  n.must := coalesce((p ->> 'must')::boolean, false); n.due := case when n.must then nullif(p ->> 'due', '')::date end; n.months := (p ->> 'months')::int;
  perform private.need(not n.must or n.due is not null, 'need_due');
  -- Praėjusį terminą galima palikti, bet ne įrašyti naują
  perform private.need(n.due is null or n.due >= private.today() or n.due is not distinct from c.due, 'past_due');
  perform private.need(length(coalesce(p ->> 'about', '')) <= 1000 and coalesce(p ->> 'who', '') in ('all', 'medic', 'logist', 'cand') and (n.months is null or n.months between 1 and 120), 'bad_request');
  if p_id is null then
    insert into public.trainings (team_id, title, about, who, must, due, months, by_name)
      values (p_team, trim(p ->> 'title'), trim(coalesce(p ->> 'about', '')), p ->> 'who', n.must, n.due, n.months, private.name_of(auth.uid())) returning id into p_id;
  else
    update public.trainings set title = trim(p ->> 'title'), about = trim(coalesce(p ->> 'about', '')), who = p ->> 'who', must = n.must, due = n.due, months = n.months, version = version + 1 where id = p_id;
  end if;
  return p_id;
end $$;

-- Dalies duomenys sutvarkomi čia, kad lange nepatikrinta reikšmė neliktų bazėje
create function private.training_data(p_kind text, p jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare u text := trim(coalesce(p ->> 'url', '')); a timestamptz; x jsonb; r jsonb := '[]'; opts jsonb;
begin
  if p_kind = 'live' then
    begin a := (p ->> 'at')::timestamptz; exception when others then a := null; end;
    perform private.need(a is not null, 'need_time');
    perform private.need(u = '' or (u ~ '^https://[^\s"<>]+$' and length(u) <= 500), 'bad_url');
    return jsonb_build_object('at', a, 'host', left(trim(coalesce(p ->> 'host', '')), 120), 'url', u);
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
create function private.training_edit(p_course text) returns public.trainings language plpgsql security definer set search_path = '' as $$
declare c public.trainings;
begin
  select * into c from public.trainings where id = p_course for update;
  perform private.need(c.id is not null and private.my_level(c.team_id, 'mok') >= 2, 'denied');
  return c;
end $$;
-- p_data – failo turinys base64; keičiant tik pavadinimą, jo siųsti nereikia
create function public.training_save_part(p_course text, p_id text, p_version integer, p jsonb, p_name text default '', p_data text default '') returns text language plpgsql security definer set search_path = '' as $$
declare c public.trainings := private.training_edit(p_course); o public.training_parts; k text := p ->> 'kind'; f bytea; ft text; d jsonb;
begin
  if p_id is not null then
    select * into o from public.training_parts where id = p_id and training_id = c.id and active;
    perform private.need(o.id is not null and o.version = p_version, 'conflict'); k := o.kind;
  end if;
  perform private.need(coalesce(k, '') in ('file', 'live', 'quiz', 'video'), 'bad_request');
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
create function private.training_type(b bytea, p_name text) returns text language sql immutable set search_path = '' as $$
  select case when h like '255044462d%' then 'application/pdf' when h like 'ffd8ff%' then 'image/jpeg' when h = '89504e470d0a1a0a' then 'image/png'
    when h like '504b0304%' then 'application/vnd.openxmlformats-officedocument.' || case lower(substring(p_name from '\.([A-Za-z]+)$')) when 'docx' then 'wordprocessingml.document' when 'xlsx' then 'spreadsheetml.sheet' when 'pptx' then 'presentationml.presentation' end
  end from (select encode(substring(b from 1 for 8), 'hex') h) x
$$;
-- p_to: up, down arba drop
create function public.training_move_part(p_id text, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.trainings; o public.training_parts; z public.training_parts;
begin
  c := private.training_edit((select training_id from public.training_parts where id = p_id));
  select * into o from public.training_parts where id = p_id and active;
  perform private.need(o.id is not null and o.version = p_version, 'conflict');
  if p_to = 'drop' then
    -- Paskelbtas kursas negali likti be to, ką reikia baigti
    perform private.need(c.state <> 'open' or exists (select 1 from public.training_parts where training_id = c.id and active and kind <> 'video' and id <> o.id), 'training_empty');
    update public.training_parts set active = false, version = version + 1 where id = o.id;
    delete from public.training_files where part_id = o.id;
    return;
  end if;
  perform private.need(p_to in ('up', 'down'), 'bad_request');
  if p_to = 'up' then select * into z from public.training_parts where training_id = c.id and active and sort < o.sort order by sort desc limit 1;
  else select * into z from public.training_parts where training_id = c.id and active and sort > o.sort order by sort limit 1; end if;
  if z.id is null then return; end if;
  update public.training_parts set sort = case id when o.id then z.sort else o.sort end where id in (o.id, z.id);
end $$;
create function public.training_set_state(p_id text, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.trainings := private.training_edit(p_id);
begin
  perform private.need(c.version = p_version, 'conflict');
  perform private.need(p_to in ('open', 'closed') and c.state <> p_to, 'bad_request');
  if p_to = 'closed' then perform private.need(c.state = 'draft' or private.my_level(c.team_id, 'mok') >= 3, 'denied');
  else
    perform private.need(exists (select 1 from public.training_parts where training_id = c.id and active and kind <> 'video'), 'training_empty');
    perform private.need(c.due is null or c.due >= private.today(), 'past_due');
  end if;
  update public.trainings set state = p_to, version = version + 1, opened_at = case when p_to = 'open' then now() else opened_at end, reminded_at = null where id = c.id;
end $$;
-- Priminimas matomas kurso dar nebaigusio žmogaus pradžios lange; laiškai nesiunčiami. Ne dažniau kaip kartą per dieną
create function public.training_remind(p_id text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare c public.trainings := private.training_edit(p_id);
begin
  perform private.need(c.version = p_version, 'conflict');
  perform private.need(c.state = 'open' and c.must, 'bad_request');
  perform private.need(c.reminded_at is null or (c.reminded_at at time zone 'Europe/Vilnius')::date < private.today(), 'training_reminded');
  update public.trainings set reminded_at = now(), version = version + 1 where id = c.id;
end $$;

-- Nario kortelei: jo baigti kursai ir privalomi, kurių dar trūksta
create function public.member_training(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare k public.crew;
begin
  select * into k from public.crew where id = p_crew;
  perform private.need(k.id is not null and greatest(private.my_level(k.team_id, 'kom'), private.my_level(k.team_id, 'mok')) >= 1, 'denied');
  if not private.module_on(k.team_id, 'mok') then return null; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'must', q.must, 'due', c.due, 'at', (s.at at time zone 'Europe/Vilnius')::date, 'until', s.until) order by s.at is not null, c.title)
    from public.trainings c cross join lateral (select c.state = 'open' and c.must and exists (select 1 from private.training_people(c) x where x.crew_id = k.id) must) q
      left join lateral (select at, until from public.training_passes where training_id = c.id and user_id = k.user_id order by round desc limit 1) s on true
    where c.team_id = k.team_id and (s.at is not null or q.must)), '[]');
end $$;

-- Užšaldomų aplinkų užraktas (20270716000000_aplinkos.sql), jei jis šioje bazėje jau yra
do $do$ begin if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if; end $do$;

revoke execute on function private.training_people(public.trainings), private.training_me(text), private.training_mine(public.trainings), private.training_round(text, uuid), private.training_part(public.training_parts, boolean),
  private.training_data(text, jsonb), private.training_edit(text), private.training_type(bytea, text),
  public.my_training(), public.my_training_mark(text, integer[]), public.my_training_going(text, boolean), public.training_file(text), public.training_state(text), public.training_save(text, text, integer, jsonb),
  public.training_save_part(text, text, integer, jsonb, text, text), public.training_move_part(text, integer, text), public.training_set_state(text, integer, text), public.training_remind(text, integer), public.member_training(text) from public, anon, authenticated;
grant execute on function public.my_training(), public.my_training_mark(text, integer[]), public.my_training_going(text, boolean), public.training_file(text), public.training_state(text), public.training_save(text, text, integer, jsonb),
  public.training_save_part(text, text, integer, jsonb, text, text), public.training_move_part(text, integer, text), public.training_set_state(text, integer, text), public.training_remind(text, integer), public.member_training(text) to authenticated;
