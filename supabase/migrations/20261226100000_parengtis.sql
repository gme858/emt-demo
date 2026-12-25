-- Parengtis ir rotacijų apklausa: komandos nariai, jų dokumentai, įranga bei atsargos, kas gali vykti kurioje rotacijoje.
-- Paleidžiama vieną kartą po 20261226000000_misijos.sql.
--
-- Taisyklės:
--  * narių vardus ir dokumentus mato modulio „Komanda“ teisę turintys žmonės, keičia – galintys jį keisti;
--  * kiti, matantys visas misijas, gauna tik skaičius;
--  * dokumentas tvarkingas, jei nepasibaigęs ir patikrintas šiais metais; sausį dar galioja praėjusių metų patikra;
--  * apklausos vardus mato galintys keisti tą misiją, matantys – tik skaičius.

create table public.crew_roles (id text primary key, sort smallint not null unique, medic boolean not null default false);
insert into public.crew_roles values ('vadovas', 1, false), ('gydytojas', 2, true), ('slaugytojas', 3, true), ('logistas', 4, false), ('wash', 5, false), ('rysiai', 6, false);
-- medic: reikalingas tik medikams
create table public.doc_kinds (id text primary key, sort smallint not null unique, medic boolean not null default false);
insert into public.doc_kinds values ('pasas', 1, false), ('skiepai', 2, false), ('licencija', 3, true);

create table public.crew (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  name text not null check (name <> '' and length(name) <= 100),
  role text not null references public.crew_roles(id),
  active boolean not null default true
);
create index crew_team on public.crew (team_id);
create index crew_role on public.crew (role);
create table public.crew_docs (
  crew_id text not null references public.crew(id) on delete cascade,
  kind text not null references public.doc_kinds(id),
  valid_until date,
  checked_on date not null,
  checked_by text not null,
  primary key (crew_id, kind)
);
create index crew_docs_kind on public.crew_docs (kind);
-- Kol nėra Inventoriaus modulio, paruošimas žymimas ranka
create table public.stock_checks (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  area text not null check (area in ('iranga', 'atsargos')),
  name text not null check (name <> '' and length(name) <= 160),
  ok boolean not null default false,
  note text not null default '' check (length(note) <= 300),
  changed_at timestamptz not null default now(),
  changed_by text not null
);
create index stock_checks_team on public.stock_checks (team_id);

create table public.rotations (
  mission_id text not null references public.missions(id),
  no smallint not null check (no between 1 and 9),
  starts_on date,
  ends_on date,
  primary key (mission_id, no),
  check (ends_on >= starts_on)
);
create table public.rotation_answers (
  mission_id text not null,
  no smallint not null,
  crew_id text not null references public.crew(id),
  answer text not null check (answer in ('gali', 'negali', 'nezino')),
  at timestamptz not null default now(),
  by_name text not null,
  -- kuriuo būdu atsakyta; ranka – įrašė žmogus
  channel text not null default 'ranka' check (channel in ('ranka', 'sms', 'pastas', 'whatsapp', 'skambutis')),
  primary key (mission_id, no, crew_id),
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index rotation_answers_crew on public.rotation_answers (crew_id);
-- Išsiųstos apklausos. Kol nėra žinučių tiekėjo, siuntimas tik parodomasis: niekas neišsiunčiama
create table public.callouts (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  channels text[] not null check (cardinality(channels) between 1 and 4 and channels <@ array['sms', 'pastas', 'whatsapp', 'skambutis']),
  message text not null check (length(message) between 1 and 600),
  people integer not null,
  sent_at timestamptz not null default now(),
  by_name text not null
);
create index callouts_mission on public.callouts (mission_id, id desc);

alter table public.mission_log drop constraint mission_log_action_check;
alter table public.mission_log add constraint mission_log_action_check check (action in ('created', 'edited', 'stage', 'rotation', 'callout'));

-- Kiekviena misija prasideda dviem rotacijomis: antroji prireikus pakeičia pirmąją
create function private.first_rotations() returns trigger language plpgsql security definer set search_path = '' as $$
begin insert into public.rotations (mission_id, no) values (new.id, 1), (new.id, 2); return null; end $$;
create trigger missions_rotations after insert on public.missions for each row execute function private.first_rotations();
insert into public.rotations (mission_id, no) select m.id, n from public.missions m, generate_series(1, 2) n;

-- ============ Dokumentų būsena ============
create function private.today() returns date language sql stable set search_path = '' as $$ select (now() at time zone 'Europe/Vilnius')::date $$;
create function private.doc_state(until date, checked date, d date) returns text language sql immutable set search_path = '' as $$
  select case when checked is null then 'nera' when until < d then 'pasibaiges'
    when checked < make_date(extract(year from d)::int - case when extract(month from d) = 1 then 1 else 0 end, 1, 1) then 'atnaujinti'
    when until < d + 60 then 'baigiasi' else 'gerai' end
$$;
create function private.member_docs(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', k.id, 'until', d.valid_until, 'checked', d.checked_on, 'by', d.checked_by,
    'state', private.doc_state(d.valid_until, d.checked_on, private.today())) order by k.sort), '[]')
  from public.doc_kinds k join public.crew_roles r on r.id = c.role left join public.crew_docs d on d.crew_id = c.id and d.kind = k.id
  where r.medic or not k.medic
$$;
create function private.docs_ok(c public.crew) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from jsonb_array_elements(private.member_docs(c)) x where x ->> 'state' in ('nera', 'pasibaiges', 'atnaujinti'))
$$;

-- Kiek žmonių kaip atsakė kiekvienai rotacijai, be vardų
create function private.poll_counts(p_id text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_agg(jsonb_build_object('no', r.no, 'from', r.starts_on, 'to', r.ends_on,
        'roles', (select jsonb_object_agg(x.id, (select count(*) from public.rotation_answers a join public.crew c on c.id = a.crew_id where a.mission_id = p_id and a.no = r.no and a.answer = 'gali' and c.active and c.role = x.id)) from public.crew_roles x),
        'answers', (select coalesce(jsonb_object_agg(answer, n), '{}') from (select a.answer, count(*) n from public.rotation_answers a join public.crew c on c.id = a.crew_id where a.mission_id = p_id and a.no = r.no and c.active group by a.answer) q)) order by r.no)
        from public.rotations r where r.mission_id = p_id
$$;

-- ============ Parengties langas ============
create function public.readiness(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare kom smallint := private.my_level(p_team, 'kom');
begin
  perform private.need(private.my_level(p_team, 'mis') >= 1, 'denied');
  return jsonb_build_object(
    'crew_level', kom,
    'roles', (select jsonb_agg(jsonb_build_object('id', r.id, 'medic', r.medic,
        'all', (select count(*) from public.crew c where c.team_id = p_team and c.active and c.role = r.id),
        'ok', (select count(*) from public.crew c where c.team_id = p_team and c.active and c.role = r.id and private.docs_ok(c))) order by r.sort) from public.crew_roles r),
    'crew', case when kom >= 1 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'active', c.active, 'ok', private.docs_ok(c), 'docs', private.member_docs(c)) order by c.name)
        from public.crew c where c.team_id = p_team), '[]') end,
    'stock', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'area', s.area, 'name', s.name, 'ok', s.ok, 'note', s.note, 'at', s.changed_at, 'by', s.changed_by) order by s.ok, s.name)
        from public.stock_checks s where s.team_id = p_team), '[]'),
    -- apklausos misijų, į kurias dar neišvykta
    'polls', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', i.name, 'kind', m.kind, 'rotations', private.poll_counts(m.id)) order by m.notified_on desc, m.created_at desc)
        from public.missions m join public.module_items i on i.id = m.id where i.team_id = p_team and m.stage in ('pranesimas', 'mobilizacija') and m.id in (select private.my_items('mis', 1))), '[]'),
    'total', (select count(*) from public.crew where team_id = p_team and active));
end $$;

create function public.save_member(p_team text, p_id text, p_name text, p_role text, p_active boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare n text := trim(coalesce(p_name, '')); i text := p_id;
begin
  perform private.need(private.my_level(p_team, 'kom') >= 2, 'denied');
  perform private.need(n <> '' and length(n) <= 100 and p_active is not null and exists (select 1 from public.crew_roles where id = p_role), 'bad_name');
  if i is null then insert into public.crew (team_id, name, role, active) values (p_team, n, p_role, p_active) returning id into i;
  else
    update public.crew set name = n, role = p_role, active = p_active where id = i and team_id = p_team;
    perform private.need(found, 'member_not_found');
  end if;
  return i;
end $$;
-- Įrašoma, kad dokumentas šiandien patikrintas
create function public.check_doc(p_member text, p_kind text, p_until date) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  select * into c from public.crew where id = p_member;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.need(exists (select 1 from public.doc_kinds where id = p_kind), 'bad_request');
  insert into public.crew_docs values (p_member, p_kind, p_until, private.today(), private.name_of(auth.uid()))
  on conflict (crew_id, kind) do update set valid_until = excluded.valid_until, checked_on = excluded.checked_on, checked_by = excluded.checked_by;
end $$;

create function public.save_stock(p_team text, p_id text, p_area text, p_name text, p_ok boolean, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare n text := trim(coalesce(p_name, '')); w text := private.name_of(auth.uid());
begin
  perform private.need(private.my_level(p_team, 'mis') >= 2, 'denied');
  perform private.need(n <> '' and length(n) <= 160 and p_ok is not null and p_area in ('iranga', 'atsargos'), 'bad_stock');
  if p_id is null then insert into public.stock_checks (team_id, area, name, ok, note, changed_by) values (p_team, p_area, n, p_ok, trim(coalesce(p_note, '')), w);
  else
    update public.stock_checks set name = n, ok = p_ok, note = trim(coalesce(p_note, '')), changed_at = now(), changed_by = w where id = p_id and team_id = p_team;
    perform private.need(found, 'stock_not_found');
  end if;
end $$;
create function public.delete_stock(p_team text, p_id text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'mis') >= 2, 'denied');
  delete from public.stock_checks where id = p_id and team_id = p_team;
end $$;

-- ============ Rotacijų apklausa ============
create function public.mission_poll(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); t text;
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object(
    'rotations', private.poll_counts(p_id),
    'roles', (select jsonb_agg(id order by sort) from public.crew_roles),
    'total', (select count(*) from public.crew where team_id = t and active),
    'demo', to_regclass('public.demo_aplinka') is not null,
    'callouts', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('at', o.sent_at, 'by', o.by_name, 'channels', o.channels, 'message', o.message, 'people', o.people) order by o.id desc) from public.callouts o where o.mission_id = p_id), '[]') end,
    'crew', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'ok', private.docs_ok(c),
        'answers', (select coalesce(jsonb_object_agg(a.no, jsonb_build_object('answer', a.answer, 'channel', a.channel, 'at', a.at)), '{}') from public.rotation_answers a where a.mission_id = p_id and a.crew_id = c.id)) order by r.sort, c.name)
        from public.crew c join public.crew_roles r on r.id = c.role where c.team_id = t and c.active), '[]') end);
end $$;
-- p_no null: pridedama kita rotacija
create function public.save_rotation(p_id text, p_no integer, p_from date, p_to date) returns void
language plpgsql security definer set search_path = '' as $$
declare n integer := p_no; o public.rotations;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(p_from is null or p_to is null or p_to >= p_from, 'bad_dates');
  perform 1 from public.missions where id = p_id for update;
  perform private.need(found, 'mission_not_found');
  if n is null then
    select max(no) + 1 into n from public.rotations where mission_id = p_id;
    perform private.need(n <= 9, 'bad_request');
    insert into public.rotations values (p_id, n, p_from, p_to);
  else
    select * into o from public.rotations where mission_id = p_id and no = n;
    perform private.need(o.no is not null, 'bad_request');
    if o.starts_on is not distinct from p_from and o.ends_on is not distinct from p_to then return; end if;
    update public.rotations set starts_on = p_from, ends_on = p_to where mission_id = p_id and no = n;
  end if;
  perform private.mission_log(p_id, 'rotation', jsonb_build_object('no', n, 'new', p_no is null, 'from', p_from, 'to', p_to));
end $$;
-- p_answer null: atsakymo dar nėra
create function public.set_answer(p_id text, p_no integer, p_member text, p_answer text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(exists (select 1 from public.rotations where mission_id = p_id and no = p_no)
    and exists (select 1 from public.crew c join public.module_items i on i.team_id = c.team_id where i.id = p_id and c.id = p_member and c.active)
    and (p_answer is null or p_answer in ('gali', 'negali', 'nezino')), 'bad_request');
  if p_answer is null then delete from public.rotation_answers where mission_id = p_id and no = p_no and crew_id = p_member;
  else
    insert into public.rotation_answers (mission_id, no, crew_id, answer, by_name) values (p_id, p_no, p_member, p_answer, private.name_of(auth.uid()))
    on conflict (mission_id, no, crew_id) do update set answer = excluded.answer, at = now(), by_name = excluded.by_name, channel = 'ranka';
  end if;
end $$;

-- Parodomasis siuntimas, veikia tik DEMO bazėje: įrašoma, kas būtų išsiųsta, ir neatsakiusiems sugalvojami atsakymai
create function public.demo_callout(p_id text, p_channels text[], p_message text) returns void
language plpgsql security definer set search_path = '' as $$
declare t text; n integer;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(to_regclass('public.demo_aplinka') is not null, 'only_demo');
  perform private.need(cardinality(p_channels) between 1 and 4 and p_channels <@ array['sms', 'pastas', 'whatsapp', 'skambutis'] and length(trim(coalesce(p_message, ''))) between 1 and 600, 'bad_request');
  select i.team_id into t from public.missions m join public.module_items i on i.id = m.id where m.id = p_id for update of m;
  perform private.need(t is not null, 'mission_not_found');
  select count(*) into n from public.crew where team_id = t and active;
  insert into public.callouts (mission_id, channels, message, people, by_name) values (p_id, p_channels, trim(p_message), n, private.name_of(auth.uid()));
  insert into public.rotation_answers (mission_id, no, crew_id, answer, by_name, channel)
  select p_id, x.no, x.id, case when x.a < 0.55 then 'gali' when x.a < 0.8 then 'negali' else 'nezino' end, 'DEMO', x.ch
  -- žmogus atsako vienu būdu visoms rotacijoms; maždaug kas penktas neatsako
  from (select r.no, c.id, random() a, c.ch from public.rotations r,
          (select id, random() s, p_channels[1 + floor(random() * cardinality(p_channels))::int] ch from public.crew where team_id = t and active) c
        where r.mission_id = p_id and c.s < 0.8) x
  on conflict do nothing;
  perform private.mission_log(p_id, 'callout', jsonb_build_object('channels', p_channels, 'people', n));
end $$;

-- Lentelės tiesiogiai neprieinamos, tik per šias funkcijas
alter table public.crew_roles enable row level security;
alter table public.doc_kinds enable row level security;
alter table public.crew enable row level security;
alter table public.crew_docs enable row level security;
alter table public.stock_checks enable row level security;
alter table public.rotations enable row level security;
alter table public.rotation_answers enable row level security;
alter table public.callouts enable row level security;
revoke all on public.crew_roles, public.doc_kinds, public.crew, public.crew_docs, public.stock_checks, public.rotations, public.rotation_answers, public.callouts from anon, authenticated;

revoke execute on function private.first_rotations(), private.today(), private.doc_state(date, date, date), private.member_docs(public.crew), private.docs_ok(public.crew), private.poll_counts(text), public.demo_callout(text, text[], text),
  public.readiness(text), public.save_member(text, text, text, text, boolean), public.check_doc(text, text, date), public.save_stock(text, text, text, text, boolean, text), public.delete_stock(text, text),
  public.mission_poll(text), public.save_rotation(text, integer, date, date), public.set_answer(text, integer, text, text) from public, anon, authenticated;
grant execute on function public.demo_callout(text, text[], text), public.readiness(text), public.save_member(text, text, text, text, boolean), public.check_doc(text, text, date), public.save_stock(text, text, text, text, boolean, text), public.delete_stock(text, text),
  public.mission_poll(text), public.save_rotation(text, integer, date, date), public.set_answer(text, integer, text, text) to authenticated;
