-- Svečio prisijungimas: samdomas lektorius ar kita organizacija siūlo komandai savo mokymus.
-- Svečias NĖRA komandos žmogus: eilutės team_people jis neturi, todėl private.my_teams() jam tuščia ir visos kitos dalys uždarytos.
-- Jis pasiekia tik funkcijas my_guest ir guest_call_*, o jose – tik savo mokymus. Nariams juos parodo tik komanda, patvirtinusi.

create table public.training_guests (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  name text not null check (length(name) between 1 and 100),
  org text not null check (length(org) between 1 and 120),
  until date not null,
  active boolean not null default true,
  user_id uuid unique references auth.users(id) on delete set null,
  invite_hash text unique,
  invite_until timestamptz,
  by_name text not null,
  created_at timestamptz not null default now()
);
create index training_guests_team on public.training_guests (team_id);
alter table public.training_guests enable row level security;
revoke all on public.training_guests from public, anon, authenticated;
create trigger action_traced after insert or update on public.training_guests for each row execute function private.trace('training_guest', 'mok');

alter table public.invites add column guest_id text references public.training_guests(id);
alter table public.training_calls add column guest_id text references public.training_guests(id), add column back_note text not null default '' check (length(back_note) <= 500), add column share_names boolean not null default false;
create index training_calls_guest on public.training_calls (guest_id);
alter table public.training_calls drop constraint training_calls_state_check;
alter table public.training_calls add constraint training_calls_state_check check (state in ('draft', 'offered', 'open', 'done', 'cancelled'));

-- Prisijungęs svečias, kurio prieiga dar galioja
create function private.me_guest() returns public.training_guests language sql stable security definer set search_path = '' as $$
  select * from public.training_guests where user_id = auth.uid() and active and until >= private.today() and private.module_on(team_id, 'mok') and private.gate()
$$;
-- Paskyra tik svečio: jokios komandos ir jokių teisių. Kitaip nauja nuoroda leistų pakeisti komandos žmogaus slaptažodį
create function private.only_guest(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.team_people where user_id = u) and not exists (select 1 from public.rights where user_id = u) and not exists (select 1 from public.item_rights where user_id = u)
     and not exists (select 1 from public.platform_admins where user_id = u)
$$;
create function private.guest_invite(p_hash text) returns public.training_guests language plpgsql security definer set search_path = '' as $$
declare g public.training_guests;
begin
  select * into g from public.training_guests where invite_hash = p_hash and invite_until > now() and active and until >= private.today() for update;
  if g.id is null then return null; end if;
  perform private.need(g.user_id is null or private.only_guest(g.user_id), 'bad_link');
  perform private.need(private.module_on(g.team_id, 'mok'), 'module_off');
  return g;
end $$;

create function private.guest_admin(p_team text) returns void language sql stable security definer set search_path = '' as $$ select private.need(private.my_level(p_team, 'mok') >= 3, 'denied') $$;

create function public.training_guest_save(p_team text, p_id text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare g public.training_guests; n text := trim(coalesce(p ->> 'name', '')); o text := trim(coalesce(p ->> 'org', '')); u date := nullif(p ->> 'until', '')::date;
begin
  perform private.guest_admin(p_team);
  perform private.need(length(n) between 1 and 100, 'bad_name');
  perform private.need(length(o) between 1 and 120, 'need_guest_org');
  perform private.need(u is not null and u between private.today() and private.today() + 366, 'guest_until');
  if p_id is null then
    insert into public.training_guests (team_id, name, org, until, by_name) values (p_team, n, o, u, private.name_of(auth.uid())) returning id into p_id;
  else
    select * into g from public.training_guests where id = p_id and team_id = p_team for update;
    perform private.need(g.id is not null and g.version = p_version, 'conflict');
    update public.training_guests set name = n, org = o, until = u, version = version + 1 where id = p_id;
    update public.members set name = n, org = o where user_id = g.user_id;
  end if;
  return p_id;
end $$;

create function public.training_guest_invite(p_id text) returns text language plpgsql security definer set search_path = '' as $$
declare g public.training_guests; k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  select * into g from public.training_guests where id = p_id for update;
  perform private.guest_admin(g.team_id);
  perform private.need(g.active and g.until >= private.today(), 'guest_over');
  perform private.need(g.user_id is null or private.only_guest(g.user_id), 'has_rights');
  update public.training_guests set invite_hash = encode(sha256(convert_to(k, 'UTF8')), 'hex'), invite_until = now() + interval '7 days', version = version + 1 where id = p_id;
  return k;
end $$;

create function public.training_guest_active(p_id text, p_version integer, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare g public.training_guests;
begin
  select * into g from public.training_guests where id = p_id for update;
  perform private.guest_admin(g.team_id);
  perform private.need(g.version = p_version and g.active <> p_on, 'conflict');
  update public.training_guests set active = p_on, invite_hash = null, invite_until = null, version = version + 1 where id = p_id;
end $$;

create function public.training_guests_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.guest_admin(p_team);
  return coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'version', g.version, 'name', g.name, 'org', g.org, 'until', g.until, 'active', g.active, 'over', g.until < private.today(), 'today', private.today(), 'joined', g.user_id is not null, 'invited', g.invite_until > now(),
      'username', (select username from public.members where user_id = g.user_id), 'calls', (select count(*) from public.training_calls c where c.guest_id = g.id)) order by g.active desc, g.until desc, g.name)
    from public.training_guests g where g.team_id = p_team), '[]');
end $$;

/* ---------- pats svečias ---------- */
create function public.my_guest() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare g public.training_guests := private.me_guest();
begin
  if g.id is null then return null; end if;
  -- Kas nori dalyvauti, svečias mato tik skaičiumi. Vykstančių vardus – tik komandai leidus ir pranešus, kas atrinktas
  return jsonb_build_object('name', g.name, 'org', g.org, 'until', g.until, 'today', private.today(), 'team', (select name from public.teams where id = g.team_id),
    'lang', coalesce((select lang from public.user_look where user_id = g.user_id), (select lang from public.teams where id = g.team_id)),
    'calls', coalesce((select jsonb_agg(private.call_json(c) || jsonb_build_object('version', c.version, 'back', c.back_note,
        'n', case when c.state in ('open', 'done') then jsonb_build_object('yes', count_of.yes, 'maybe', count_of.maybe, 'picked', case when c.told_at is not null then count_of.picked end, 'went', case when c.state = 'done' then (select count(*) from public.training_passes q where q.training_id = c.training_id and q.ref = 'call:' || c.id) end) end,
        'names', case when c.share_names and c.told_at is not null and c.state = 'open' then (select jsonb_agg(k.name order by k.name) from public.training_call_answers a join public.crew k on k.id = a.crew_id where a.call_id = c.id and a.picked)
          when c.share_names and c.state = 'done' then (select jsonb_agg(k.name order by k.name) from public.training_passes q join public.crew k on k.id = q.crew_id where q.training_id = c.training_id and q.ref = 'call:' || c.id) end) order by c.starts_on desc)
      from public.training_calls c cross join lateral (select count(*) filter (where a.answer = 'yes') yes, count(*) filter (where a.answer = 'maybe') maybe, count(*) filter (where a.picked) picked from public.training_call_answers a where a.call_id = c.id) count_of
      where c.guest_id = g.id), '[]'));
end $$;

create function private.guest_call(p_id text, p_version integer) returns public.training_calls language plpgsql security definer set search_path = '' as $$
declare g public.training_guests := private.me_guest(); c public.training_calls;
begin
  select * into c from public.training_calls where id = p_id for update;
  perform private.need(g.id is not null and c.guest_id = g.id, 'denied');
  perform private.need(c.version = p_version, 'conflict');
  return c;
end $$;

create function public.guest_call_save(p_id text, p_version integer, p jsonb, p_name text default '', p_data text default '') returns text language plpgsql security definer set search_path = '' as $$
declare g public.training_guests := private.me_guest(); c public.training_calls;
begin
  perform private.need(g.id is not null, 'denied');
  if p_id is not null then c := private.guest_call(p_id, p_version); perform private.need(c.state = 'draft', 'bad_request');
  else perform private.need((select count(*) from public.training_calls where guest_id = g.id and state in ('draft', 'offered')) < 20, 'guest_full'); end if;
  -- Organizacija visada svečio, o kam mokymai skirti, nusprendžia komanda
  p_id := private.call_put(g.team_id, c, p || jsonb_build_object('org', g.org, 'who', coalesce(c.who, 'all')), p_name, p_data);
  update public.training_calls set guest_id = g.id where id = p_id and guest_id is null;
  return p_id;
end $$;

create function public.guest_call_to(p_id text, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.guest_call(p_id, p_version);
begin
  perform private.need(c.state = 'draft' and p_to in ('offered', 'cancelled') or c.state = 'offered' and p_to = 'draft', 'bad_request');
  perform private.need(p_to <> 'offered' or c.answer_by >= private.today(), 'past_due');
  update public.training_calls set state = p_to, back_note = '', version = version + 1 where id = c.id;
end $$;

create function public.guest_call_file(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare g public.training_guests := private.me_guest(); c public.training_calls;
begin
  select * into c from public.training_calls where id = p_id;
  perform private.need(g.id is not null and c.guest_id = g.id, 'denied');
  return (select jsonb_build_object('name', c.file_name, 'type', c.file_type, 'data', private.b64(f.data)) from public.training_call_files f where f.call_id = c.id);
end $$;

/* ---------- komanda: svečio pasiūlymai ---------- */
create function public.training_call_back(p_id text, p_version integer, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id, p_version); n text := trim(coalesce(p_note, ''));
begin
  perform private.need(c.state = 'offered', 'bad_request');
  perform private.need(length(n) between 1 and 500, 'proof_note');
  update public.training_calls set state = 'draft', back_note = n, version = version + 1 where id = c.id;
end $$;
create function public.training_call_share(p_id text, p_version integer, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.training_calls := private.call_edit(p_id, p_version);
begin
  perform private.need(c.guest_id is not null and c.state in ('offered', 'open', 'done') and p_on is not null, 'bad_request');
  update public.training_calls set share_names = p_on, version = version + 1 where id = c.id;
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> 1 then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  -- Svečio juodraščio komanda nemato ir nekeičia, kol jis nepateiktas; pateiktą gali pataisyti, paskelbti arba grąžinti
  perform pg_temp.patch('private.call_edit(text, integer)', $a$private.my_level(c.team_id, 'mok') >= 2, 'denied');$a$, $a$private.my_level(c.team_id, 'mok') >= 2 and (c.guest_id is null or c.opened_at is not null or c.state = 'offered'), 'denied');$a$);
  perform pg_temp.patch('public.training_call_save(text, text, integer, jsonb, text, text)', $a$c.state in ('draft', 'open'), 'bad_request');$a$, $a$c.state in ('draft', 'offered', 'open'), 'bad_request');
    if c.guest_id is not null then p := p || jsonb_build_object('org', c.org); end if;$a$);
  perform pg_temp.patch('public.training_call_to(text, integer, text)', $a$c.state = 'draft' and p_to in ('open', 'cancelled')$a$, $a$c.state = 'draft' and p_to in ('open', 'cancelled') or c.state = 'offered' and p_to = 'open'$a$);
  perform pg_temp.patch('public.training_call_file(text)', $a$(private.my_level(c.team_id, 'mok') >= 1 or c.state <> 'draft' and$a$, $a$(private.my_level(c.team_id, 'mok') >= 1 and (c.guest_id is null or c.opened_at is not null or c.state = 'offered') or c.opened_at is not null and$a$);
  perform pg_temp.patch('public.training_calls_state(text)', $a$from public.training_calls c where c.team_id = p_team)$a$, $a$from public.training_calls c where c.team_id = p_team and (c.guest_id is null or c.opened_at is not null or c.state = 'offered'))$a$);
  perform pg_temp.patch('public.training_calls_state(text)', $a$case when c.state = 'draft' then '[]'$a$, $a$case when c.state in ('draft', 'offered') then '[]'$a$);
  perform pg_temp.patch('public.training_calls_state(text)', $a$'made', c.by_name,$a$, $a$'made', c.by_name, 'guest', (select g.name from public.training_guests g where g.id = c.guest_id), 'share', c.share_names,$a$);
  perform pg_temp.patch('private.work_calls(text)', $a$case when c.ends_on$a$, $a$case when c.state = 'offered' then 'check' when c.ends_on$a$);
  perform pg_temp.patch('private.work_calls(text)', $a$c.team_id = p_team and c.state = 'open'
    and (c.ends_on$a$, $a$c.team_id = p_team and (c.state = 'offered' or c.state = 'open')
    and (c.state = 'offered' or c.ends_on$a$);
  -- Paskyra pagal svečio nuorodą: žmogus į komandą neįtraukiamas
  perform pg_temp.patch('public.on_new_user()', $a$  insert into public.team_people$a$, $a$  if i.guest_id is not null then
    update public.training_guests set user_id = new.id, invite_hash = null, invite_until = null, version = version + 1 where id = i.guest_id and user_id is null and invite_until > now() and active;
    if not found then raise exception 'bad_link'; end if;
    perform private.log(i.team_id, new.id, new.id, 'account_created', null, jsonb_build_object('guest', true));
    return new;
  end if;
  insert into public.team_people$a$);
  perform pg_temp.patch('public.join_info(text)', $a$declare c public.candidates := private.by_invite(p_hash);
begin$a$, $a$declare c public.candidates; g public.training_guests := private.guest_invite(p_hash);
begin
  if g.id is not null then return jsonb_build_object('name', g.name, 'org', g.org, 'guest', true, 'team', (select name from public.teams where id = g.team_id), 'lang', (select lang from public.teams where id = g.team_id), 'username', (select username from public.members where user_id = g.user_id)); end if;
  c := private.by_invite(p_hash);$a$);
  perform pg_temp.patch('public.join_start(text, text)', $a$declare c public.candidates := private.by_invite(p_hash);
begin$a$, $a$declare c public.candidates; g public.training_guests := private.guest_invite(p_hash);
begin
  if g.id is not null then
    if g.user_id is not null then return jsonb_build_object('user_id', g.user_id, 'username', (select username from public.members where user_id = g.user_id)); end if;
    perform private.need(coalesce(p_username, '') ~ '^[a-z0-9][a-z0-9._-]{2,39}$', 'bad_username');
    perform private.need(not exists (select 1 from public.members where username = p_username) and not exists (select 1 from public.invites where username = p_username and guest_id is distinct from g.id), 'taken');
    insert into public.invites (username, name, org, team_id, sys, must_change, guest_id) values (p_username, g.name, g.org, g.team_id, false, false, g.id) on conflict (username) do update set name = excluded.name, org = excluded.org;
    return jsonb_build_object('user_id', null, 'username', p_username);
  end if;
  c := private.by_invite(p_hash);$a$);
  perform pg_temp.patch('public.join_reset(text)', $a$declare c public.candidates := private.by_invite(p_hash);
begin$a$, $a$declare c public.candidates; g public.training_guests := private.guest_invite(p_hash);
begin
  if g.id is not null then
    perform private.need(g.user_id is not null, 'bad_link');
    update public.training_guests set invite_hash = null, invite_until = null, version = version + 1 where id = g.id;
    update public.members set must_change = false where user_id = g.user_id;
    return;
  end if;
  c := private.by_invite(p_hash);$a$);
  if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if;
end $do$;

revoke execute on function private.me_guest(), private.only_guest(uuid), private.guest_invite(text), private.guest_admin(text), private.guest_call(text, integer), public.training_guest_save(text, text, integer, jsonb), public.training_guest_invite(text), public.training_guest_active(text, integer, boolean),
  public.training_guests_state(text), public.my_guest(), public.guest_call_save(text, integer, jsonb, text, text), public.guest_call_to(text, integer, text), public.guest_call_file(text), public.training_call_back(text, integer, text), public.training_call_share(text, integer, boolean) from public, anon, authenticated;
grant execute on function public.training_guest_save(text, text, integer, jsonb), public.training_guest_invite(text), public.training_guest_active(text, integer, boolean), public.training_guests_state(text),
  public.my_guest(), public.guest_call_save(text, integer, jsonb, text, text), public.guest_call_to(text, integer, text), public.guest_call_file(text), public.training_call_back(text, integer, text), public.training_call_share(text, integer, boolean) to authenticated;
