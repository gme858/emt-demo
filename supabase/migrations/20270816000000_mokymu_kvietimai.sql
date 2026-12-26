-- Kvietimai į mokymus: kita organizacija kviečia, nariai atsako, ar nori dalyvauti, instruktorius atrenka vykstančius.
-- Po mokymų kiekvienam dalyviui atsiranda įprastas baigtų mokymų įrašas (training_passes), todėl jis matomas nario kortelėje.

create table public.training_calls (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  state text not null default 'draft' check (state in ('draft', 'open', 'done', 'cancelled')),
  title text not null check (length(title) between 1 and 120),
  org text not null check (length(org) between 1 and 120),
  about text not null default '' check (length(about) <= 3000),
  place text not null default '' check (length(place) <= 200),
  url text not null default '' check (url = '' or url ~ '^https://\S+$' and length(url) <= 500),
  starts_on date not null,
  ends_on date not null check (ends_on >= starts_on),
  answer_by date not null,
  places integer check (places between 1 and 500),
  hours numeric(5,1) check (hours > 0),
  pays text not null default 'ask' check (pays in ('org', 'team', 'part', 'self', 'ask')),
  who text not null default 'all' check (who in ('all', 'medic', 'logist', 'lead')),
  file_name text not null default '',
  file_type text not null default '',
  opened_at timestamptz,
  moved_at timestamptz, -- paskutinį kartą pakeista data ar vieta: ankstesnius atsakymus reikia patvirtinti
  told_at timestamptz,  -- nuo kada nariai mato, kas atrinktas
  training_id text references public.trainings(id), -- atsiranda pažymėjus dalyvavusius
  by_name text not null,
  created_at timestamptz not null default now()
);
create index training_calls_team on public.training_calls (team_id, state);
create index training_calls_training on public.training_calls (training_id);
create table public.training_call_files (
  call_id text primary key references public.training_calls(id) on delete cascade,
  team_id text not null references public.teams(id),
  data bytea not null
);
create table public.training_call_answers (
  call_id text not null references public.training_calls(id) on delete cascade,
  crew_id text not null references public.crew(id) on delete cascade,
  team_id text not null references public.teams(id),
  answer text not null check (answer in ('yes', 'maybe', 'no')),
  note text not null default '' check (length(note) <= 500),
  picked boolean not null default false check (not picked or answer <> 'no'),
  at timestamptz not null default now(),
  primary key (call_id, crew_id)
);
create index training_call_answers_crew on public.training_call_answers (crew_id);
alter table public.training_calls enable row level security;
alter table public.training_call_files enable row level security;
alter table public.training_call_answers enable row level security;
revoke all on public.training_calls, public.training_call_files, public.training_call_answers from public, anon, authenticated;
create trigger action_traced after insert or update or delete on public.training_calls for each row execute function private.trace('training_call', 'mok');
create trigger action_traced after insert or update or delete on public.training_call_answers for each row execute function private.trace('training_call_answer', 'mok');

create function private.call_edit(p_id text, p_version integer default null) returns public.training_calls language plpgsql security definer set search_path = '' as $$
declare c public.training_calls;
begin
  select * into c from public.training_calls where id = p_id for update;
  perform private.need(c.id is not null and private.my_level(c.team_id, 'mok') >= 2, 'denied');
  perform private.need(p_version is null or c.version = p_version, 'conflict');
  return c;
end $$;

create function private.call_json(c public.training_calls) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'state', c.state, 'title', c.title, 'org', c.org, 'about', c.about, 'place', c.place, 'url', c.url, 'from', c.starts_on, 'to', c.ends_on, 'by', c.answer_by,
    'places', c.places, 'hours', c.hours, 'pays', c.pays, 'who', c.who, 'file', nullif(c.file_name, ''), 'type', c.file_type, 'told', c.told_at is not null, 'today', private.today())
$$;

-- Paties nario eilutė, jei kvietimas skirtas ir jam
create function private.call_me(c public.training_calls) returns text language sql stable security definer set search_path = '' as $$
  select a.id from private.training_aud(c.team_id, c.who) a where a.user_id = auth.uid() and private.training_me(c.team_id) = 'crew' limit 1
$$;

-- Laukų patikra ir įrašymas; kas gali, sprendžia kviečianti funkcija
create function private.call_put(p_team text, c public.training_calls, p jsonb, p_name text, p_data text) returns text language plpgsql security definer set search_path = '' as $$
declare p_id text := c.id; n public.training_calls; f bytea; ft text; moved boolean;
begin
  n.title := trim(coalesce(p ->> 'title', '')); n.org := trim(coalesce(p ->> 'org', '')); n.about := trim(coalesce(p ->> 'about', '')); n.place := trim(coalesce(p ->> 'place', '')); n.url := trim(coalesce(p ->> 'url', ''));
  n.starts_on := nullif(p ->> 'from', '')::date; n.ends_on := coalesce(nullif(p ->> 'to', '')::date, n.starts_on); n.answer_by := nullif(p ->> 'by', '')::date; n.pays := coalesce(p ->> 'pays', 'ask'); n.who := coalesce(p ->> 'who', 'all');
  perform private.need(length(n.title) between 1 and 120, 'need_title');
  perform private.need(length(n.org) between 1 and 120, 'need_org');
  perform private.need(n.starts_on is not null and n.answer_by is not null, 'need_call_dates');
  perform private.need(n.ends_on >= n.starts_on and n.answer_by <= n.starts_on, 'bad_call_dates');
  perform private.need(n.answer_by >= private.today() or n.answer_by is not distinct from c.answer_by, 'past_due');
  perform private.need(n.url = '' or n.url ~ '^https://\S+$' and length(n.url) <= 500, 'bad_url');
  perform private.need(coalesce(p ->> 'hours', '1') ~ '^\d{1,3}(\.\d)?$' and coalesce((p ->> 'hours')::numeric, 1) > 0, 'bad_hours'); n.hours := (p ->> 'hours')::numeric;
  perform private.need(coalesce(p ->> 'places', '1') ~ '^\d{1,3}$' and coalesce((p ->> 'places')::int, 1) between 1 and 500, 'bad_places'); n.places := (p ->> 'places')::int;
  perform private.need(n.places is null or n.places >= (select count(*) from public.training_call_answers where call_id = p_id and picked), 'call_full');
  perform private.need(length(n.about) <= 3000 and length(n.place) <= 200 and n.pays in ('org', 'team', 'part', 'self', 'ask') and n.who in ('all', 'medic', 'logist', 'lead'), 'bad_request');
  if coalesce(p_data, '') <> '' then
    perform private.need(length(p_data) <= 7000000, 'big_file');
    begin f := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
    ft := private.training_type(f, p_name);
    perform private.need(ft is not null and length(trim(p_name)) between 1 and 200, 'bad_file');
    perform private.need(length(f) <= 5242880, 'big_file');
    -- Ta pati riba kaip kursų failams: vieta duomenų bazėje bendra
    perform private.need(length(f) + coalesce((select sum(length(data)) from public.training_files where team_id = p_team), 0) + coalesce((select sum(length(data)) from public.training_call_files where team_id = p_team and call_id is distinct from p_id), 0) <= 157286400, 'training_full');
  end if;
  if p_id is null then
    insert into public.training_calls (team_id, title, org, about, place, url, starts_on, ends_on, answer_by, places, hours, pays, who, by_name)
      values (p_team, n.title, n.org, n.about, n.place, n.url, n.starts_on, n.ends_on, n.answer_by, n.places, n.hours, n.pays, n.who, private.name_of(auth.uid())) returning id into p_id;
  else
    moved := c.state = 'open' and (c.starts_on, c.ends_on, c.place) is distinct from (n.starts_on, n.ends_on, n.place);
    update public.training_calls set title = n.title, org = n.org, about = n.about, place = n.place, url = n.url, starts_on = n.starts_on, ends_on = n.ends_on, answer_by = n.answer_by, places = n.places, hours = n.hours, pays = n.pays,
      who = n.who, moved_at = case when moved then now() else moved_at end, version = version + 1 where id = p_id;
  end if;
  if f is not null then
    update public.training_calls set file_name = trim(p_name), file_type = ft where id = p_id;
    insert into public.training_call_files values (p_id, p_team, f) on conflict (call_id) do update set data = excluded.data;
  end if;
  return p_id;
end $$;

create function public.training_call_save(p_team text, p_id text, p_version integer, p jsonb, p_name text default '', p_data text default '') returns text language plpgsql security definer set search_path = '' as $$
declare c public.training_calls;
begin
  if p_id is not null then
    c := private.call_edit(p_id, p_version);
    perform private.need(c.team_id = p_team and c.state in ('draft', 'open'), 'bad_request');
  else perform private.need(private.my_level(p_team, 'mok') >= 2, 'denied'); end if;
  return private.call_put(p_team, c, p, p_name, p_data);
end $$;

create function public.training_call_to(p_id text, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id, p_version);
begin
  perform private.need(c.state = 'draft' and p_to in ('open', 'cancelled') or c.state = 'open' and p_to = 'cancelled', 'bad_request');
  perform private.need(p_to <> 'open' or c.answer_by >= private.today(), 'past_due');
  update public.training_calls set state = p_to, opened_at = case when p_to = 'open' then now() else opened_at end, version = version + 1 where id = c.id;
end $$;

create function public.training_call_pick(p_id text, p_crew text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id);
begin
  perform private.need(c.state = 'open' and p_on is not null, 'bad_request');
  perform private.need(not p_on or c.places is null or (select count(*) from public.training_call_answers where call_id = c.id and picked and crew_id <> p_crew) < c.places, 'call_full');
  -- Atsisakęs žmogus neatrenkamas; jei atsisakė ką tik, langas parodo naujausią būseną
  update public.training_call_answers set picked = p_on where call_id = c.id and crew_id = p_crew and (answer <> 'no' or not p_on);
  perform private.need(found, 'conflict');
end $$;

create function public.training_call_tell(p_id text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id, p_version);
begin
  perform private.need(c.state = 'open' and c.told_at is null, 'bad_request');
  perform private.need(exists (select 1 from public.training_call_answers where call_id = c.id and picked), 'call_nobody');
  update public.training_calls set told_at = now(), version = version + 1 where id = c.id;
end $$;

-- Kas tikrai dalyvavo. Galima pataisyti: nuimtam žmogui įrašas atšaukiamas.
create function public.training_call_done(p_id text, p_version integer, p_who text[], p_hours numeric) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id, p_version); t public.trainings; k text; r text := 'call:' || p_id;
begin
  perform private.need(c.state in ('open', 'done'), 'bad_request');
  perform private.need(c.starts_on <= private.today(), 'call_early');
  perform private.need(p_hours is null or p_hours > 0 and p_hours < 1000, 'bad_hours');
  perform private.need(cardinality(p_who) > 0 and not exists (select 1 from unnest(p_who) w where not exists (select 1 from public.crew x where x.id = w and x.team_id = c.team_id and x.active)), 'record_who');
  if c.training_id is null then
    -- Kursas be dalių ir nepaskelbtas: jis tik laiko baigimo įrašus ir pažymėjimus
    insert into public.trainings (team_id, title, about, who, hours, state, by_name) values (c.team_id, c.title, c.org, 'all', p_hours, 'closed', private.name_of(auth.uid())) returning * into t;
  else update public.trainings set title = c.title, hours = p_hours, version = version + 1 where id = c.training_id returning * into t; end if;
  for k in select p.crew_id from public.training_passes p where p.training_id = t.id and p.ref = r and p.crew_id <> all (p_who) loop perform private.training_untake(t.id, k, r); end loop;
  foreach k in array p_who loop perform private.training_give(t, null, k, (least(c.ends_on, private.today()) + time '12:00') at time zone 'Europe/Vilnius', private.name_of(auth.uid()), r); end loop;
  update public.training_passes set hours = p_hours where training_id = t.id and ref = r and hours is distinct from p_hours;
  update public.training_calls set state = 'done', training_id = t.id, version = version + 1 where id = c.id;
end $$;

create function public.training_call_file(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.training_calls;
begin
  select * into c from public.training_calls where id = p_id;
  perform private.need(c.id is not null and (private.my_level(c.team_id, 'mok') >= 1 or c.state <> 'draft' and private.call_me(c) is not null), 'call_gone');
  return (select jsonb_build_object('name', c.file_name, 'type', c.file_type, 'data', private.b64(f.data)) from public.training_call_files f where f.call_id = c.id);
end $$;

create function public.training_calls_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lv smallint := private.my_level(p_team, 'mok'); docs boolean := private.my_level(p_team, 'kom') >= 1;
begin
  perform private.need(lv >= 1, 'denied');
  return coalesce((select jsonb_agg(private.call_json(c) || jsonb_build_object('version', c.version, 'made', c.by_name, 'training', c.training_id,
      'people', case when c.state = 'draft' then '[]' else coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', k.id, 'name', k.name, 'role', k.role, 'account', k.user_id is not null, 'own', w.id is not null,
          'answer', a.answer, 'note', case when lv >= 2 then nullif(a.note, '') end, 'picked', a.picked, 'stale', a.at < c.moved_at, 'went', q.id is not null,
          -- Ar tvarkingi kelionės dokumentai, rodoma tik matančiam Personalą
          'docs', case when docs and a.answer in ('yes', 'maybe') then private.docs_ok(k) end)) order by k.name)
        from public.crew k left join private.training_aud(c.team_id, c.who) w on w.id = k.id left join public.training_call_answers a on a.call_id = c.id and a.crew_id = k.id
          left join public.training_passes q on q.training_id = c.training_id and q.crew_id = k.id and q.ref = 'call:' || c.id
        where k.team_id = c.team_id and k.active and (w.id is not null or a.crew_id is not null or q.id is not null)), '[]') end) order by c.state in ('done', 'cancelled'), c.starts_on)
    from public.training_calls c where c.team_id = p_team), '[]');
end $$;

create function public.my_calls() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(private.call_json(c) || jsonb_build_object('answer', a.answer, 'note', a.note, 'stale', coalesce(a.at < c.moved_at, false),
      'can', c.state = 'open' and c.starts_on > private.today() and (c.answer_by >= private.today() or a.at < c.moved_at), 'quit', c.state = 'open' and c.starts_on > private.today() and a.answer in ('yes', 'maybe'),
      'picked', case when c.told_at is not null and a.answer in ('yes', 'maybe') then a.picked end, 'went', q.id is not null, 'training', case when q.id is not null then c.training_id end,
      'cert', (select jsonb_build_object('status', f.status, 'note', f.note, 'name', f.name) from public.training_proofs f where f.pass_id = q.id)) order by c.answer_by, c.starts_on), '[]')
  from public.training_calls c cross join lateral (select private.call_me(c) id) k left join public.training_call_answers a on a.call_id = c.id and a.crew_id = k.id
    left join public.training_passes q on q.training_id = c.training_id and q.crew_id = k.id and q.ref = 'call:' || c.id
  where c.team_id in (select private.my_teams()) and k.id is not null
    and (c.state = 'open' and (c.ends_on >= private.today() or a.picked) or c.state = 'done' and q.id is not null or c.state = 'cancelled' and c.opened_at is not null and a.answer in ('yes', 'maybe') and c.ends_on >= private.today())
$$;

create function public.my_call_answer(p_id text, p_answer text, p_note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls; k text; a public.training_call_answers; n text := trim(coalesce(p_note, ''));
begin
  -- Ta pati eilutė kaip instruktoriui atrenkant, todėl atsakymas ir atranka nesusikerta
  select * into c from public.training_calls where id = p_id for update;
  k := case when c.id is not null then private.call_me(c) end;
  perform private.need(k is not null and c.state = 'open', 'call_gone');
  perform private.need(coalesce(p_answer, '') in ('yes', 'maybe', 'no') and length(n) <= 500, 'bad_request');
  select * into a from public.training_call_answers where call_id = c.id and crew_id = k;
  perform private.need(c.starts_on > private.today(), 'call_late');
  -- Po termino galima tik atsisakyti, nebent po atsakymo pasikeitė data ar vieta
  perform private.need(c.answer_by >= private.today() or coalesce(a.at < c.moved_at, false) or p_answer = 'no' and a.answer is not null, 'call_late');
  insert into public.training_call_answers (call_id, crew_id, team_id, answer, note) values (c.id, k, c.team_id, p_answer, n)
    on conflict (call_id, crew_id) do update set answer = excluded.answer, note = excluded.note, at = now(), picked = training_call_answers.picked and excluded.answer <> 'no';
end $$;

-- „Mano darbai“: baigėsi atsakymų laikas, o atranka nepranešta; mokymai įvyko, o dalyvavę nepažymėti
create function private.work_calls(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.title, 'do', case when c.ends_on < private.today() then 'done' else 'pick' end) order by c.starts_on), '[]')
  from public.training_calls c where c.team_id = p_team and c.state = 'open'
    and (c.ends_on < private.today() or c.answer_by < private.today() and c.told_at is null and exists (select 1 from public.training_call_answers a where a.call_id = c.id and a.answer <> 'no'))
$$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> 1 then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.my_work(text)', $a$'groups', private.work_groups(p_team)$a$, $a$'calls', case when private.my_level(p_team, 'mok') >= 2 then nullif(private.work_calls(p_team), '[]') end, 'groups', private.work_groups(p_team)$a$);
  -- Kvietimo mokymų kursas nepaskelbtas, bet dalyvavęs narys pažymėjimą prisegti gali
  perform pg_temp.patch('public.my_proof_send(text, date, text, text)', 'private.training_mine(c)', $a$(private.training_mine(c) or private.training_me(c.team_id) = 'crew' and exists (select 1 from public.training_calls q join public.training_passes w on w.training_id = q.training_id and w.ref = 'call:' || q.id where q.training_id = c.id and w.user_id = auth.uid()))$a$);
  perform pg_temp.patch('public.training_state(text)', $a$'proof', c.proof, 'state', c.state,$a$, $a$'proof', c.proof, 'state', c.state, 'call', (select q.id from public.training_calls q where q.training_id = c.id),$a$);
  if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if;
end $do$;

revoke execute on function private.call_edit(text, integer), private.call_put(text, public.training_calls, jsonb, text, text), private.call_json(public.training_calls), private.call_me(public.training_calls), private.work_calls(text), public.training_call_save(text, text, integer, jsonb, text, text), public.training_call_to(text, integer, text),
  public.training_call_pick(text, text, boolean), public.training_call_tell(text, integer), public.training_call_done(text, integer, text[], numeric), public.training_call_file(text), public.training_calls_state(text), public.my_calls(), public.my_call_answer(text, text, text) from public, anon, authenticated;
grant execute on function public.training_call_save(text, text, integer, jsonb, text, text), public.training_call_to(text, integer, text), public.training_call_pick(text, text, boolean), public.training_call_tell(text, integer),
  public.training_call_done(text, integer, text[], numeric), public.training_call_file(text), public.training_calls_state(text), public.my_calls(), public.my_call_answer(text, text, text) to authenticated;
