-- Misijos vadovas ir išvykusios rotacijos užraktas.
-- Paleidžiama vieną kartą po 20270502000000_pradzios_misija.sql.
--
-- Taisyklės:
--  * misijos vadovą įrašo Misijų modulio arba sistemos administratorius; vadovu gali būti tik galintis keisti tą misiją;
--  * rotacija užsirakina, kai pažymima, kad išvyko (pirma žmonių kelionės atkarpa arba mygtukas lange „Rotacijos“); kitos rotacijos lieka laisvos;
--  * užrakintos rotacijos žmones keičia tik misijos vadovas arba kiti jam leidus, visada įrašant priežastį;
--  * pasirašytos sudėties nuorašas ir kopija lieka nepakeisti, pakeitimai saugomi atskirai (team_changes);
--  * atšaukus kelionės žymą užraktas lieka, jį nuima misijos vadovas, jei rotacija iš tikrųjų dar neišvyko.

create table public.mission_leads (
  mission_id text primary key references public.missions(id),
  user_id uuid references public.members(user_id) on delete set null,
  at timestamptz not null default now(),
  by_name text not null
);
create index mission_leads_user on public.mission_leads (user_id);
-- gone_at null: užraktas nuimtas
create table public.rotation_locks (
  mission_id text not null,
  no smallint not null,
  gone_at timestamptz,
  by_name text not null,
  primary key (mission_id, no),
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create table public.team_changes (
  id bigint generated always as identity primary key,
  mission_id text not null,
  no smallint not null,
  kind text not null check (kind in ('add', 'remove')),
  crew_id text not null references public.crew(id),
  post text not null check (length(post) <= 70),
  reason text not null check (length(reason) between 1 and 500),
  state text not null default 'asked' check (state in ('asked', 'done', 'refused')),
  asked_by uuid references public.members(user_id) on delete set null,
  asked_name text not null,
  asked_at timestamptz not null default now(),
  done_name text,
  done_at timestamptz,
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create unique index team_changes_one on public.team_changes (mission_id, no, crew_id) where state = 'asked';
create index team_changes_crew on public.team_changes (crew_id);
create index team_changes_asked_by on public.team_changes (asked_by);
alter table public.mission_leads enable row level security;
alter table public.rotation_locks enable row level security;
alter table public.team_changes enable row level security;
revoke all on public.mission_leads, public.rotation_locks, public.team_changes from anon, authenticated;

-- ============ Bendra ============
create function private.rotation_gone(p_id text, p_no integer) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.rotation_locks where mission_id = p_id and no = p_no and gone_at is not null)
$$;
-- Ar prisijungęs žmogus yra šios misijos vadovas
create function private.boss(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.item_level(p_id) >= 2 and exists (select 1 from public.mission_leads where mission_id = p_id and user_id = auth.uid())
$$;
create function private.lead_name(p_id text) returns text language sql stable security definer set search_path = '' as $$
  select private.name_of(user_id) from public.mission_leads where mission_id = p_id and user_id is not null
$$;
create function private.can_set_lead(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.module_items i where i.id = p_id and i.module = 'mis' and (private.my_level(i.team_id, 'mis') = 3 or private.is_sys(i.team_id)))
$$;
-- Komandos žmonės, galintys keisti šią misiją
create function private.mission_editors(p_id text) returns setof uuid language sql stable security definer set search_path = '' as $$
  select p.user_id from public.module_items i join public.team_people p on p.team_id = i.team_id and p.active
    left join public.rights r on r.team_id = i.team_id and r.user_id = p.user_id and r.module = 'mis'
    left join public.item_rights e on e.item_id = i.id and e.user_id = p.user_id
  where i.id = p_id and (case when r.level = 3 then 3 else coalesce(e.level, r.level, 0) end) >= 2
$$;
create function private.change_list(p_id text, p_no integer) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', h.id, 'kind', h.kind, 'crew', h.crew_id, 'name', c.name, 'post', h.post, 'reason', h.reason, 'state', h.state, 'mine', h.asked_by is not distinct from auth.uid(),
    'asked_by', h.asked_name, 'asked_at', h.asked_at, 'done_by', h.done_name, 'done_at', h.done_at) order by h.id), '[]')
  from public.team_changes h join public.crew c on c.id = h.crew_id where h.mission_id = p_id and h.no = p_no
$$;
-- Pirmą kartą pažymėjus, kad atkarpa išvyko, rotacija užrakinama
create function private.leg_gone() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.rotation_locks (mission_id, no, gone_at, by_name) values (new.mission_id, new.no, new.left_at, private.name_of(auth.uid()))
  on conflict (mission_id, no) do update set gone_at = excluded.gone_at, by_name = excluded.by_name where public.rotation_locks.gone_at is null;
  return new;
end $$;
create trigger trip_legs_gone after update of left_at on public.trip_legs for each row when (old.left_at is null and new.left_at is not null and new.what <> 'cargo') execute function private.leg_gone();
insert into public.rotation_locks (mission_id, no, gone_at, by_name) select mission_id, no, min(left_at), '' from public.trip_legs where left_at is not null and what <> 'cargo' group by mission_id, no;

-- ============ Misijos vadovas ============
create function public.set_mission_lead(p_id text, p_from uuid, p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare was uuid;
begin
  perform private.need(private.can_set_lead(p_id), 'denied');
  perform 1 from public.missions where id = p_id for update;
  perform private.need(found, 'mission_not_found');
  select user_id into was from public.mission_leads where mission_id = p_id;
  perform private.need(was is not distinct from p_from, 'conflict');
  perform private.need(p_user is null or p_user in (select private.mission_editors(p_id)), 'lead_rights');
  if was is not distinct from p_user then return; end if;
  insert into public.mission_leads (mission_id, user_id, by_name) values (p_id, p_user, private.name_of(auth.uid()))
  on conflict (mission_id) do update set user_id = excluded.user_id, at = now(), by_name = excluded.by_name;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('lead', jsonb_build_object('from', nullif(private.name_of(was), ''), 'to', nullif(private.name_of(p_user), ''))));
end $$;
-- Trumpa misijos puslapio santrauka: vadovas ir rotacijų būsenos, be narių vardų
create function public.mission_brief(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); s boolean := private.can_set_lead(p_id);
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  return jsonb_build_object('lead', private.lead_name(p_id), 'boss', private.boss(p_id), 'can_set', s,
    'need', (select coalesce((select sum(v::int) from jsonb_each_text(m.comp -> 'roles') z(k, v)), 0) + coalesce((select sum((e ->> 'n')::int) from jsonb_array_elements(m.comp -> 'extra') e), 0) from public.missions m where m.id = p_id),
    'rotations', (select jsonb_agg(jsonb_build_object('no', r.no, 'status', coalesce(t.status, 'draft'), 'gone', k.gone_at,
        'have', (select count(*) from public.team_picks p where p.mission_id = p_id and p.no = r.no and p.state in ('picked', 'asked', 'confirmed')),
        'asks', (select count(*) from public.team_changes h where h.mission_id = p_id and h.no = r.no and h.state = 'asked')) order by r.no)
      from public.rotations r left join public.team_sheets t on t.mission_id = r.mission_id and t.no = r.no left join public.rotation_locks k on k.mission_id = r.mission_id and k.no = r.no where r.mission_id = p_id))
    || case when s then jsonb_build_object('lead_id', (select user_id from public.mission_leads where mission_id = p_id),
        'people', coalesce((select jsonb_agg(jsonb_build_object('id', u, 'name', private.name_of(u)) order by private.name_of(u)) from private.mission_editors(p_id) u), '[]')) else '{}' end;
end $$;

-- ============ Užraktas ============
create function public.team_depart(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft', 'sent', 'approved']);
  perform private.need(not private.rotation_gone(p_id, p_no), 'rotation_gone');
  insert into public.rotation_locks (mission_id, no, gone_at, by_name) values (p_id, p_no, now(), private.name_of(auth.uid()))
  on conflict (mission_id, no) do update set gone_at = excluded.gone_at, by_name = excluded.by_name;
  perform private.team_log(p_id, p_no, 'gone');
end $$;
-- Klaidingai pažymėtą išvykimą atšaukia tik misijos vadovas ir tik tada, kai nė viena atkarpa neišvykusi
create function public.team_undepart(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft', 'sent', 'approved']);
  perform private.need(private.boss(p_id), 'only_lead');
  perform private.need(private.rotation_gone(p_id, p_no), 'conflict');
  perform private.need(not exists (select 1 from public.trip_legs where mission_id = p_id and no = p_no and left_at is not null and what <> 'cargo'), 'leg_gone');
  update public.rotation_locks set gone_at = null, by_name = private.name_of(auth.uid()) where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'back');
end $$;

-- ============ Išvykusios rotacijos pakeitimai ============
create function private.change_apply(h public.team_changes) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  if h.kind = 'remove' then
    update public.team_picks set state = 'out', at = now(), by_name = private.name_of(auth.uid()) where mission_id = h.mission_id and no = h.no and crew_id = h.crew_id and state in ('picked', 'asked', 'confirmed');
    perform private.need(found, 'conflict');
  else
    select * into c from public.crew where id = h.crew_id;
    perform private.need(c.active and exists (select 1 from public.rotation_answers where mission_id = h.mission_id and no = h.no and crew_id = c.id and answer = 'gali'), 'cannot_go');
    perform private.need((select kind from public.missions where id = h.mission_id) = 'pratybos' or private.docs_ok(c), 'team_docs');
    insert into public.team_picks (mission_id, no, crew_id, post, by_name) values (h.mission_id, h.no, h.crew_id, h.post, private.name_of(auth.uid()))
    on conflict (mission_id, no, crew_id) do update set post = excluded.post, state = 'picked', at = now(), by_name = excluded.by_name;
  end if;
  update public.team_changes set state = 'done', done_name = private.name_of(auth.uid()), done_at = now() where id = h.id;
  perform private.team_log(h.mission_id, h.no, 'change_done', jsonb_build_object('kind', h.kind));
end $$;
-- Vadovo pakeitimas įsigalioja iškart, kitų laukia jo leidimo
create function public.team_change(p_id text, p_no integer, p_version integer, p_kind text, p_crew text, p_post text, p_reason text) returns text language plpgsql security definer set search_path = '' as $$
declare c public.crew; h public.team_changes; o text := p_post; w text := trim(coalesce(p_reason, '')); was public.team_picks;
begin
  perform private.sheet(p_id, p_no, p_version, array['draft', 'sent', 'approved']);
  perform private.need(private.rotation_gone(p_id, p_no), 'conflict');
  perform private.need(p_kind in ('add', 'remove'), 'bad_request');
  perform private.need(length(w) between 1 and 500, 'need_reason');
  select x.* into c from public.crew x join public.module_items i on i.team_id = x.team_id and i.id = p_id where x.id = p_crew;
  perform private.need(c.id is not null, 'member_not_found');
  select * into was from public.team_picks where mission_id = p_id and no = p_no and crew_id = c.id and state in ('picked', 'asked', 'confirmed');
  if p_kind = 'remove' then
    perform private.need(was.crew_id is not null, 'conflict'); o := was.post;
  else
    -- papildant leidžiama viršyti suplanuotą skaičių
    perform private.need(was.crew_id is null, 'already_in');
    perform private.need(private.post_size(p_id, o) > 0 and (o like 'x:%' or o = c.role or o = any (c.also)), 'wrong_post');
    perform private.need(c.active and exists (select 1 from public.rotation_answers where mission_id = p_id and no = p_no and crew_id = c.id and answer = 'gali'), 'cannot_go');
    perform private.need((select kind from public.missions where id = p_id) = 'pratybos' or private.docs_ok(c), 'team_docs');
  end if;
  perform private.need(not exists (select 1 from public.team_changes where mission_id = p_id and no = p_no and crew_id = c.id and state = 'asked'), 'already_asked');
  insert into public.team_changes (mission_id, no, kind, crew_id, post, reason, asked_by, asked_name) values (p_id, p_no, p_kind, c.id, o, w, auth.uid(), private.name_of(auth.uid())) returning * into h;
  if private.boss(p_id) then perform private.change_apply(h); return 'done'; end if;
  perform private.team_log(p_id, p_no, 'change_asked', jsonb_build_object('kind', p_kind));
  return 'asked';
end $$;
-- Leidžia tik vadovas; prašymą atmesti gali vadovas, o atsiimti – pats prašęs
create function public.team_decide(p_change bigint, p_version integer, p_yes boolean) returns void language plpgsql security definer set search_path = '' as $$
declare h public.team_changes;
begin
  select * into h from public.team_changes where id = p_change;
  perform private.need(h.id is not null and private.item_level(h.mission_id) >= 2, 'denied');
  perform private.sheet(h.mission_id, h.no, p_version, array['draft', 'sent', 'approved']);
  select * into h from public.team_changes where id = p_change for update;
  perform private.need(h.state = 'asked', 'conflict');
  perform private.need(private.boss(h.mission_id) or (p_yes is false and h.asked_by = auth.uid()), 'only_lead');
  if p_yes then perform private.change_apply(h); return; end if;
  update public.team_changes set state = 'refused', done_name = private.name_of(auth.uid()), done_at = now() where id = h.id;
  perform private.team_log(h.mission_id, h.no, 'change_refused', jsonb_build_object('kind', h.kind));
end $$;

-- ============ Ankstesnės funkcijos, papildytos užraktu ============
-- Vykstantieji: pateiktos sudėties nuorašas ir misijos vadovo leisti papildymai
create or replace function private.trip_people(p_id text, p_no integer) returns table (id text, post text) language sql stable security definer set search_path = '' as $$
  select x ->> 'id', coalesce((select p.post from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.crew_id = x ->> 'id'), x ->> 'post')
  from public.team_sheets s, jsonb_array_elements(s.list) x where s.mission_id = p_id and s.no = p_no and s.status <> 'draft'
    and not exists (select 1 from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.crew_id = x ->> 'id' and p.state in ('declined', 'out'))
  union all
  select p.crew_id, p.post from public.team_picks p left join public.team_sheets s on s.mission_id = p.mission_id and s.no = p.no and s.status <> 'draft'
  where p.mission_id = p_id and p.no = p_no and p.state in ('picked', 'asked', 'confirmed')
    and (s.no is null or (not exists (select 1 from jsonb_array_elements(s.list) x where x ->> 'id' = p.crew_id)
      and exists (select 1 from public.team_changes h where h.mission_id = p_id and h.no = p_no and h.crew_id = p.crew_id and h.kind = 'add' and h.state = 'done')))
$$;

create or replace function public.team_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); t text; m public.missions;
begin
  select * into m from public.missions where id = p_id;
  perform private.need(l >= 1 and m.id is not null, 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object('level', l, 'lead', private.lead_name(p_id), 'boss', private.boss(p_id), 'name', (select name from public.module_items where id = p_id), 'team', (select name from public.teams where id = t), 'kind', m.kind, 'country', m.country, 'place', m.place, 'comp', m.comp,
    'least', (select least from public.team_comp where team_id = t and m.kind = 'misija'),
    'roles', (select jsonb_agg(jsonb_build_object('id', id, 'grp', grp) order by sort) from public.crew_roles),
    'demo', to_regclass('public.demo_aplinka') is not null,
    'rotations', (select jsonb_agg(jsonb_build_object('no', r.no, 'from', r.starts_on, 'to', r.ends_on, 'status', coalesce(s.status, 'draft'), 'version', coalesce(s.version, 0), 'gone', (select k.gone_at from public.rotation_locks k where k.mission_id = p_id and k.no = r.no),
        'counts', (select coalesce(jsonb_object_agg(post, n), '{}') from (select post, count(*) n from public.team_picks where mission_id = p_id and no = r.no and state in ('picked', 'asked', 'confirmed') group by post) q),
        'confirmed', (select count(*) from public.team_picks where mission_id = p_id and no = r.no and state = 'confirmed'))
      || case when l >= 2 then jsonb_build_object('picks', private.team_list(p_id, r.no), 'list', s.list, 'sent_at', s.sent_at, 'sent_by', s.sent_by, 'approved_by', s.approved_by, 'approved_no', s.approved_no, 'approved_on', s.approved_on, 'recorded_by', s.recorded_by, 'file', s.file_name,
        'moved', exists (select 1 from public.trip_legs g where g.mission_id = p_id and g.no = r.no and g.left_at is not null and g.what <> 'cargo'), 'changes', private.change_list(p_id, r.no),
        'notice', (select jsonb_build_object('at', o.sent_at, 'by', o.by_name, 'channels', o.channels, 'people', o.people, 'rest', o.rest) from public.team_notices o where o.mission_id = p_id and o.no = r.no order by o.id desc limit 1)) else '{}' end order by r.no)
      from public.rotations r left join public.team_sheets s on s.mission_id = r.mission_id and s.no = r.no where r.mission_id = p_id),
    'crew', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'ok', private.docs_ok(c),
        'answers', (select coalesce(jsonb_object_agg(a.no, a.answer), '{}') from public.rotation_answers a where a.mission_id = p_id and a.crew_id = c.id)) order by c.name)
      from public.crew c where c.team_id = t and c.active), '[]') end);
end $$;
create or replace function public.team_pick(p_id text, p_no integer, p_version integer, p_list jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; c public.crew; o text; t text;
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  perform private.need(not private.rotation_gone(p_id, p_no), 'rotation_gone');
  perform private.need(jsonb_typeof(p_list) = 'array' and jsonb_array_length(p_list) between 1 and 200, 'bad_request');
  select team_id into t from public.module_items where id = p_id;
  for e in select x from jsonb_array_elements(p_list) x loop
    o := e ->> 'post';
    select * into c from public.crew where id = e ->> 'crew' and team_id = t and active;
    perform private.need(c.id is not null, 'member_not_found');
    perform private.need(private.post_size(p_id, o) > 0 and (o like 'x:%' or o = c.role or o = any (c.also)), 'wrong_post');
    perform private.need(exists (select 1 from public.rotation_answers where mission_id = p_id and no = p_no and crew_id = c.id and answer = 'gali'), 'cannot_go');
    insert into public.team_picks (mission_id, no, crew_id, post, by_name) values (p_id, p_no, c.id, o, private.name_of(auth.uid()))
    -- pakeitus pareigas, ankstesnis žmogaus patvirtinimas nebetinka
    on conflict (mission_id, no, crew_id) do update set post = excluded.post, state = 'picked', at = now(), by_name = excluded.by_name;
    perform private.need((select count(*) from public.team_picks where mission_id = p_id and no = p_no and post = o and state in ('picked', 'asked', 'confirmed')) <= private.post_size(p_id, o), 'post_full');
  end loop;
  perform private.team_log(p_id, p_no, 'picked', jsonb_build_object('n', jsonb_array_length(p_list)));
end $$;
create or replace function public.team_unpick(p_id text, p_no integer, p_version integer, p_crew text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  perform private.need(not private.rotation_gone(p_id, p_no), 'rotation_gone');
  update public.team_picks set state = 'out', at = now(), by_name = private.name_of(auth.uid()) where mission_id = p_id and no = p_no and crew_id = p_crew and state <> 'out';
  perform private.need(found, 'conflict');
  perform private.team_log(p_id, p_no, 'unpicked');
end $$;
create or replace function public.team_answer(p_id text, p_no integer, p_version integer, p_crew text, p_state text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft', 'sent', 'approved']);
  perform private.need(p_state in ('asked', 'confirmed', 'declined'), 'bad_request');
  -- išvykusioje rotacijoje atsakyti gali tik dar nepatvirtinęs; kitus išbraukia misijos vadovas
  perform private.need(not private.rotation_gone(p_id, p_no) or exists (select 1 from public.team_picks where mission_id = p_id and no = p_no and crew_id = p_crew and state in ('picked', 'asked')), 'rotation_gone');
  update public.team_picks p set state = p_state, at = now(), by_name = private.name_of(auth.uid()) where mission_id = p_id and no = p_no and crew_id = p_crew and state <> 'out';
  perform private.need(found, 'conflict');
  perform private.need(private.rotation_gone(p_id, p_no) or (select count(*) from public.team_picks a join public.team_picks b using (mission_id, no, post) where a.mission_id = p_id and a.no = p_no and a.crew_id = p_crew and a.state <> 'declined' and b.state in ('picked', 'asked', 'confirmed'))
    <= coalesce((select private.post_size(p_id, post) from public.team_picks where mission_id = p_id and no = p_no and crew_id = p_crew), 0), 'post_full');
  perform private.team_log(p_id, p_no, 'answer', jsonb_build_object('to', p_state));
end $$;
create or replace function public.team_submit(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare x jsonb;
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  select coalesce(jsonb_agg(d order by n), '[]') into x from jsonb_array_elements(private.team_list(p_id, p_no)) with ordinality y(d, n) where d ->> 'state' <> 'declined';
  perform private.need(jsonb_array_length(x) > 0, 'nobody');
  perform private.need(not exists (select 1 from jsonb_array_elements(x) d where not (d ->> 'active')::boolean or d ->> 'answer' is distinct from 'gali'), 'cannot_go');
  perform private.need((select kind from public.missions where id = p_id) = 'pratybos' or not exists (select 1 from jsonb_array_elements(x) d where not (d ->> 'ok')::boolean), 'team_docs');
  perform private.need(private.rotation_gone(p_id, p_no) or not exists (select 1 from jsonb_array_elements(x) d group by d ->> 'post' having count(*) > coalesce(private.post_size(p_id, d ->> 'post'), 0)), 'post_full');
  update public.team_sheets set status = 'sent', sent_at = now(), sent_by = private.name_of(auth.uid()), list = (select jsonb_agg(jsonb_build_object('id', d ->> 'id', 'name', d ->> 'name', 'post', d ->> 'post') order by n) from jsonb_array_elements(x) with ordinality y(d, n))
    where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'sent', jsonb_build_object('n', jsonb_array_length(x)));
end $$;
create or replace function public.team_reopen(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['sent', 'approved']);
  perform private.need(not private.rotation_gone(p_id, p_no), 'rotation_gone');
  update public.team_sheets set status = 'draft', list = null, sent_at = null, sent_by = null, approved_by = null, approved_no = null, approved_on = null, recorded_by = null, file = null, file_name = null, file_type = null where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'reopened');
end $$;

revoke execute on function private.rotation_gone(text, integer), private.boss(text), private.lead_name(text), private.can_set_lead(text), private.mission_editors(text), private.change_list(text, integer), private.leg_gone(), private.change_apply(public.team_changes),
  public.set_mission_lead(text, uuid, uuid), public.mission_brief(text), public.team_depart(text, integer, integer), public.team_undepart(text, integer, integer), public.team_change(text, integer, integer, text, text, text, text), public.team_decide(bigint, integer, boolean) from public, anon, authenticated;
grant execute on function public.set_mission_lead(text, uuid, uuid), public.mission_brief(text), public.team_depart(text, integer, integer), public.team_undepart(text, integer, integer), public.team_change(text, integer, integer, text, text, text, text), public.team_decide(bigint, integer, boolean) to authenticated;
