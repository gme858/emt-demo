-- Platformos lenta: aplinkų naudojimas, klausimai platformos administratoriui ir pasiūlymai.
-- Paleidžiama vieną kartą po 20270716000000_aplinkos.sql.
--
-- Taisyklės:
--  * platformos administratorius mato tik skaičius: kiek žmonių jungėsi ir kurie moduliai atidaromi. Kas konkrečiai, lenta nerodo;
--  * naudojimas pildomas vienu įrašu žmogui per savaitę; senesni nei 26 savaičių įrašai pašalinami;
--  * klausia ir siūlo komandos sistemos administratoriai. Klausimą mato tik jo komanda ir platformos administratorius;
--  * kitos komandos pasiūlymą mato tik jam paviešinus ir niekada nemato, kuri komanda pasiūlė ar balsavo;
--  * klausti galima ir užšaldytoje aplinkoje, siūlyti ir balsuoti – ne.

create table public.use_people (
  team_id text not null references public.teams(id),
  week date not null,
  user_id uuid not null references public.members(user_id) on delete cascade,
  primary key (team_id, week, user_id)
);
create index use_people_user on public.use_people (user_id);
create table public.use_modules (
  team_id text not null references public.teams(id),
  week date not null,
  module text not null references public.modules(id),
  n integer not null default 1,
  primary key (team_id, week, module)
);
-- Didžiausias įjungtų paskyrų skaičius per mėnesį: vėliau jo atkurti nebūtų iš ko
create table public.use_months (
  team_id text not null references public.teams(id),
  month date not null,
  people integer not null,
  primary key (team_id, month)
);

create table public.ideas (
  id bigint generated always as identity primary key,
  -- null – pasiūlė pats platformos administratorius
  team_id text references public.teams(id),
  by_user uuid,
  by_name text not null,
  module text references public.modules(id),
  title text not null,
  text text not null default '',
  state text not null default 'new' check (state in ('new', 'thinking', 'planned', 'done', 'no')),
  public boolean not null default false,
  -- platformos administratoriaus atsakymas, matomas visiems, kas mato pasiūlymą
  note text not null default '',
  ver integer not null default 1,
  created_at timestamptz not null default now()
);
create index ideas_team on public.ideas (team_id);
create table public.idea_votes (
  idea_id bigint not null references public.ideas(id),
  team_id text not null references public.teams(id),
  by_user uuid,
  at timestamptz not null default now(),
  primary key (idea_id, team_id)
);
create index idea_votes_team on public.idea_votes (team_id);

create table public.support_questions (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  module text references public.modules(id),
  title text not null,
  -- new – laukia platformos administratoriaus, wait – laukia komandos, done – išspręsta
  state text not null default 'new' check (state in ('new', 'wait', 'done')),
  team_seen boolean not null default true,
  idea_id bigint references public.ideas(id),
  created_at timestamptz not null default now(),
  last_at timestamptz not null default now()
);
create index support_questions_team on public.support_questions (team_id, last_at desc);
create index support_questions_idea on public.support_questions (idea_id);
create table public.support_msgs (
  id bigint generated always as identity primary key,
  question_id bigint not null references public.support_questions(id),
  team_id text not null references public.teams(id),
  platform boolean not null,
  by_user uuid,
  by_name text not null,
  text text not null,
  at timestamptz not null default now()
);
create index support_msgs_question on public.support_msgs (question_id, id);
create index support_msgs_team on public.support_msgs (team_id);

alter table public.use_people enable row level security;
alter table public.use_modules enable row level security;
alter table public.use_months enable row level security;
alter table public.ideas enable row level security;
alter table public.idea_votes enable row level security;
alter table public.support_questions enable row level security;
alter table public.support_msgs enable row level security;
revoke all on public.use_people, public.use_modules, public.use_months, public.ideas, public.idea_votes, public.support_questions, public.support_msgs from anon, authenticated;

-- ============ Naudojimas ============
create function private.this_week() returns date language sql stable set search_path = '' as $$ select date_trunc('week', private.today()::timestamp)::date $$;

-- Kviečia kiekvienas langas atsidarydamas. p_module – atidarytas modulis arba null
create function public.use_note(p_team text, p_module text default null) returns void language plpgsql security definer set search_path = '' as $$
declare w date := private.this_week(); n integer;
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  -- Skaičiuojama ir užšaldytoje aplinkoje: ji tebeskaitoma
  perform set_config('lemtis.env', 'on', true);
  insert into public.use_people (team_id, week, user_id) values (p_team, w, auth.uid()) on conflict do nothing;
  if found then
    delete from public.use_people where team_id = p_team and week < w - 26 * 7;
    select count(*) into n from public.team_people where team_id = p_team and active;
    insert into public.use_months as m (team_id, month, people) values (p_team, date_trunc('month', private.today()::timestamp)::date, n)
      on conflict (team_id, month) do update set people = excluded.people where m.people < excluded.people;
  end if;
  if exists (select 1 from public.modules where id = p_module) then
    insert into public.use_modules as u (team_id, week, module) values (p_team, w, p_module) on conflict (team_id, week, module) do update set n = u.n + 1;
  end if;
  perform set_config('lemtis.env', '', true);
end $$;

-- Pradžiai – jau žurnale esantys prisijungimai
insert into public.use_people (team_id, week, user_id)
  select distinct a.team_id, date_trunc('week', a.at at time zone 'Europe/Vilnius')::date, a.by_user from public.action_log a
  join public.team_people p on p.team_id = a.team_id and p.user_id = a.by_user where a.action = 'login';

-- Kiekvienos aplinkos skaičiai: 12 savaičių, paskutinė – dabartinė
create function public.platform_board() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w date := private.this_week();
begin
  perform private.need_platform(false);
  return jsonb_build_object('since', (select min(week) from public.use_people), 'week', w, 'envs', coalesce((select jsonb_agg(jsonb_build_object('id', t.id,
      'weeks', (select jsonb_agg((select count(*) from public.use_people u where u.team_id = t.id and u.week = w - 7 * g) order by g desc) from generate_series(0, 11) g),
      'active', (select count(distinct u.user_id) from public.use_people u join public.team_people p on p.team_id = u.team_id and p.user_id = u.user_id and p.active where u.team_id = t.id and u.week >= w - 21),
      'modules', coalesce((select jsonb_object_agg(module, n) from (select module, sum(n) n from public.use_modules where team_id = t.id and week >= w - 21 group by module) x), '{}'),
      'months', coalesce((select jsonb_object_agg(to_char(month, 'YYYY-MM'), people) from public.use_months where team_id = t.id and month > private.today() - 366), '{}')
    ) order by t.created_at) from public.teams t), '[]'));
end $$;

-- ============ Klausimai ============
create function private.support_text(p text, p_min integer, p_max integer, code text) returns text language plpgsql immutable set search_path = '' as $$
declare t text := trim(coalesce(p, ''));
begin
  perform private.need(length(t) between p_min and p_max, code);
  return t;
end $$;
create function private.support_module(p text) returns text language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(p is null or exists (select 1 from public.modules where id = p), 'bad_request');
  return p;
end $$;

create function private.support_say(q bigint, t text, p_platform boolean, p_text text) returns void language sql security definer set search_path = '' as $$
  insert into public.support_msgs (question_id, team_id, platform, by_user, by_name, text) values (q, t, p_platform, auth.uid(), private.name_of(auth.uid()), p_text)
$$;

create function public.support_ask(p_team text, p_module text, p_title text, p_text text) returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint; s text;
begin
  perform private.need(private.is_sys(p_team), 'denied');
  s := private.support_text(p_title, 3, 120, 'bad_title');
  perform set_config('lemtis.env', 'on', true);
  insert into public.support_questions (team_id, module, title) values (p_team, private.support_module(p_module), s) returning id into n;
  perform private.support_say(n, p_team, false, private.support_text(p_text, 5, 4000, 'bad_text'));
  perform set_config('lemtis.env', '', true);
  perform private.log(p_team, auth.uid(), null, 'sup_ask', null, jsonb_build_object('name', s));
  return n;
end $$;

-- Randa klausimą ir pasako, kieno vardu veikiama. p_platform sprendžia pats langas, nes žmogus gali būti ir viena, ir kita
create function private.support_open(p_id bigint, p_platform boolean) returns public.support_questions language plpgsql security definer set search_path = '' as $$
declare q public.support_questions;
begin
  perform private.need(p_platform is not null, 'bad_request');
  if p_platform then perform private.need_platform(false); end if;
  select * into q from public.support_questions where id = p_id for update;
  perform private.need(q.id is not null and (p_platform or private.is_sys(q.team_id)), 'denied');
  return q;
end $$;

create function public.support_reply(p_id bigint, p_platform boolean, p_text text) returns void language plpgsql security definer set search_path = '' as $$
declare q public.support_questions := private.support_open(p_id, p_platform);
begin
  perform set_config('lemtis.env', 'on', true);
  perform private.support_say(q.id, q.team_id, p_platform, private.support_text(p_text, 1, 4000, 'bad_text'));
  update public.support_questions set state = case when p_platform then 'wait' else 'new' end, team_seen = not p_platform, last_at = now() where id = q.id;
  perform set_config('lemtis.env', '', true);
  perform private.log(q.team_id, auth.uid(), null, 'sup_reply', null, jsonb_build_object('name', q.title));
end $$;

-- Išspręsta arba vėl atidaryta
create function public.support_done(p_id bigint, p_platform boolean, p_done boolean) returns void language plpgsql security definer set search_path = '' as $$
declare q public.support_questions := private.support_open(p_id, p_platform);
begin
  perform private.need(p_done is not null, 'bad_request');
  if (q.state = 'done') = p_done then return; end if;
  perform set_config('lemtis.env', 'on', true);
  update public.support_questions set state = case when p_done then 'done' when p_platform then 'wait' else 'new' end, team_seen = team_seen or not p_platform where id = q.id;
  perform set_config('lemtis.env', '', true);
  perform private.log(q.team_id, auth.uid(), null, case when p_done then 'sup_done' else 'sup_open' end, null, jsonb_build_object('name', q.title));
end $$;

create function public.support_seen(p_team text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform set_config('lemtis.env', 'on', true);
  update public.support_questions set team_seen = true where team_id = p_team and not team_seen;
  perform set_config('lemtis.env', '', true);
end $$;

-- p_team null – visų komandų klausimai platformos administratoriui
create function public.support_list(p_team text default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if p_team is null then perform private.need_platform(false); else perform private.need(private.is_sys(p_team), 'denied'); end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'team', t.name, 'module', q.module, 'title', q.title, 'state', q.state, 'seen', q.team_seen, 'idea', q.idea_id, 'at', q.last_at,
      'msgs', (select jsonb_agg(jsonb_build_object('id', m.id, 'platform', m.platform, 'by', m.by_name, 'text', m.text, 'at', m.at) order by m.id) from public.support_msgs m where m.question_id = q.id)
    ) order by q.state = 'done', q.last_at desc) from (
      select * from public.support_questions where p_team is null or team_id = p_team order by state = 'done', last_at desc limit 300) q join public.teams t on t.id = q.team_id), '[]');
end $$;

-- Kas laukia prisijungusiojo: „Mano darbams“
create function public.support_due() returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'questions', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title, 'team', t.name) order by q.last_at) from public.support_questions q join public.teams t on t.id = q.team_id where q.state = 'new' and private.is_platform()), '[]'),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title) order by q.last_at) from public.support_questions q where not q.team_seen and private.is_sys(q.team_id)), '[]'),
    'ideas', (select count(*) from public.ideas i where i.state = 'new' and i.team_id is not null and private.is_platform()))
$$;

-- ============ Pasiūlymai ============
-- p_team null – pasiūlymą įrašo platformos administratorius
create function public.idea_add(p_team text, p_module text, p_title text, p_text text) returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint; s text;
begin
  if p_team is null then perform private.need_platform(false); else perform private.need(private.is_sys(p_team), 'denied'); end if;
  s := private.support_text(p_title, 3, 120, 'bad_title');
  insert into public.ideas (team_id, by_user, by_name, module, title, text) values (p_team, auth.uid(), private.name_of(auth.uid()), private.support_module(p_module), s, private.support_text(p_text, 0, 4000, 'bad_text')) returning id into n;
  if p_team is not null then
    insert into public.idea_votes (idea_id, team_id, by_user) values (n, p_team, auth.uid());
    perform private.log(p_team, auth.uid(), null, 'idea_new', null, jsonb_build_object('name', s));
  end if;
  return n;
end $$;

-- Klausimas tampa pasiūlymu tos komandos vardu, vieną kartą
create function public.support_to_idea(p_id bigint, p_title text, p_text text) returns bigint language plpgsql security definer set search_path = '' as $$
declare q public.support_questions := private.support_open(p_id, true); n bigint; s text := private.support_text(p_title, 3, 120, 'bad_title'); m public.support_msgs;
begin
  perform private.need(q.idea_id is null, 'conflict');
  select * into m from public.support_msgs where question_id = q.id order by id limit 1;
  perform set_config('lemtis.env', 'on', true);
  insert into public.ideas (team_id, by_user, by_name, module, title, text) values (q.team_id, m.by_user, m.by_name, q.module, s, private.support_text(p_text, 0, 4000, 'bad_text')) returning id into n;
  insert into public.idea_votes (idea_id, team_id, by_user) values (n, q.team_id, m.by_user);
  update public.support_questions set idea_id = n where id = q.id;
  perform set_config('lemtis.env', '', true);
  perform private.log(q.team_id, auth.uid(), null, 'idea_from', null, jsonb_build_object('name', s));
  return n;
end $$;

create function public.idea_vote(p_team text, p_id bigint, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform private.need(p_on is not null, 'bad_request');
  -- Savo komandos pasiūlymui balsas jau įskaitytas ir neatimamas
  perform private.need(exists (select 1 from public.ideas where id = p_id and public and team_id is distinct from p_team and state not in ('done', 'no')), 'denied');
  if p_on then insert into public.idea_votes (idea_id, team_id, by_user) values (p_id, p_team, auth.uid()) on conflict do nothing;
  else delete from public.idea_votes where idea_id = p_id and team_id = p_team; end if;
end $$;

create function public.idea_save(p_id bigint, p_ver integer, p_title text, p_text text, p_state text, p_public boolean, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare i public.ideas;
begin
  perform private.need_platform(false);
  select * into i from public.ideas where id = p_id for update;
  perform private.need(i.id is not null, 'not_found');
  perform private.need(i.ver = p_ver, 'conflict');
  perform private.need(p_state in ('new', 'thinking', 'planned', 'done', 'no') and p_public is not null, 'bad_request');
  perform set_config('lemtis.env', 'on', true);
  update public.ideas set title = private.support_text(p_title, 3, 120, 'bad_title'), text = private.support_text(p_text, 0, 4000, 'bad_text'), state = p_state, public = p_public, note = private.support_text(p_note, 0, 1000, 'bad_text'), ver = ver + 1 where id = p_id;
  perform set_config('lemtis.env', '', true);
  if i.team_id is not null and (i.state <> p_state or i.public <> p_public) then
    perform private.log(i.team_id, auth.uid(), null, 'idea_state', null, jsonb_build_object('name', trim(p_title), 'from', i.state, 'to', p_state, 'public', p_public));
  end if;
end $$;

create function public.idea_list(p_team text default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if p_team is null then
    perform private.need_platform(false);
    return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'ver', i.ver, 'team', t.name, 'by', i.by_name, 'module', i.module, 'title', i.title, 'text', i.text, 'state', i.state, 'public', i.public, 'note', i.note, 'at', i.created_at,
        'votes', cardinality(v.teams), 'teams', v.teams) order by i.state in ('done', 'no'), cardinality(v.teams) desc, i.id desc)
      from public.ideas i left join public.teams t on t.id = i.team_id
      cross join lateral (select coalesce(array_agg(x.name order by x.name), '{}') teams from public.idea_votes y join public.teams x on x.id = y.team_id where y.idea_id = i.id) v), '[]');
  end if;
  perform private.need(private.is_sys(p_team), 'denied');
  return coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'module', i.module, 'title', i.title, 'text', i.text, 'state', i.state, 'note', i.note, 'at', i.created_at, 'public', i.public,
      'mine', i.team_id is not distinct from p_team, 'voted', exists (select 1 from public.idea_votes y where y.idea_id = i.id and y.team_id = p_team), 'votes', n) order by i.state in ('done', 'no'), n desc, i.id desc)
    from public.ideas i cross join lateral (select count(*) n from public.idea_votes y where y.idea_id = i.id) v where i.public or i.team_id = p_team), '[]');
end $$;

revoke all on function private.this_week(), private.support_text(text, integer, integer, text), private.support_module(text), private.support_say(bigint, text, boolean, text), private.support_open(bigint, boolean) from public, anon, authenticated;
revoke all on function public.use_note(text, text), public.platform_board(), public.support_ask(text, text, text, text), public.support_reply(bigint, boolean, text), public.support_done(bigint, boolean, boolean), public.support_seen(text),
  public.support_list(text), public.support_due(), public.support_to_idea(bigint, text, text), public.idea_add(text, text, text, text), public.idea_vote(text, bigint, boolean), public.idea_save(bigint, integer, text, text, text, boolean, text), public.idea_list(text) from public, anon;
grant execute on function public.use_note(text, text), public.platform_board(), public.support_ask(text, text, text, text), public.support_reply(bigint, boolean, text), public.support_done(bigint, boolean, boolean), public.support_seen(text),
  public.support_list(text), public.support_due(), public.support_to_idea(bigint, text, text), public.idea_add(text, text, text, text), public.idea_vote(text, bigint, boolean), public.idea_save(bigint, integer, text, text, text, boolean, text), public.idea_list(text) to authenticated;
select private.lock_teams();
