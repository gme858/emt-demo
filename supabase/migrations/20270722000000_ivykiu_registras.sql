-- Misijos įvykių registras, susitikimų užrašai ir incidentai.
-- Paleidžiama vieną kartą po 20270721000000_misijos_uzduotys.sql.
--
-- Tai komandos veiklos registras (laiškai, skambučiai, vizitai, susitikimai), o ne vartotojų veiksmų žurnalas auditui.
--
-- Taisyklės:
--  * įrašą pridėti gali kiekvienas misijos narys, budintis ir galintis keisti misiją; laikas ir autorius įsirašo patys;
--  * visą registrą mato valdymo grupė, budintis, misijos vadovas ir galintys keisti misiją; kitas narys – tik savo įrašus;
--  * išvykimai ir grįžimai, budėjimas, kelionės atkarpos, etapai ir incidentai į registrą nerašomi antrą kartą: jie paimami iš savo lentelių;
--  * taisoma tik paliekant ankstesnį variantą (mission_event_old), išimtas įrašas lieka lentelėje;
--  * visus incidentus mato tik misijos vadovas, pavaduotojas ir saugumo karininkas, pranešęs narys – savo pranešimą ir jo eigą;
--  * sistema nieko nesiunčia: apie skubų dalyką vis tiek pranešama balsu.

create table public.mission_events (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  version integer not null default 1,
  at timestamptz not null,           -- kada įvyko; kada įrašyta – made_at
  kind text not null check (kind in ('mail', 'call', 'visit', 'meet', 'report', 'note', 'start', 'end')),
  dir text check (dir in ('in', 'out')),
  party text not null default '' check (length(party) <= 200),      -- su kuo
  subject text not null default '' check (length(subject) <= 200),
  body text not null default '' check (length(body) <= 10000),      -- susitikimo – užrašai
  decisions text not null default '' check (length(decisions) <= 5000),
  report boolean not null default false,                            -- įtraukti į dienos ataskaitą
  active boolean not null default true,
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_at timestamptz not null default now(),
  check ((dir is not null) = (kind in ('mail', 'call', 'visit'))),
  check (kind in ('start', 'end') or subject <> ''),
  check (decisions = '' or kind = 'meet')
);
create index mission_events_mission on public.mission_events (mission_id, at);
create index mission_events_made_by on public.mission_events (made_by);
create table public.mission_event_old (
  event_id text not null references public.mission_events(id),
  version integer not null,
  mission_id text not null references public.missions(id),
  data jsonb not null,
  by_name text not null,
  at timestamptz not null default now(),
  primary key (event_id, version)
);
create index mission_event_old_mission on public.mission_event_old (mission_id);

create table public.mission_incidents (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  at timestamptz not null,
  kind text not null check (kind in ('health', 'security', 'traffic', 'fire', 'gear', 'other')),
  place text not null default '' check (length(place) <= 200),
  what text not null check (length(what) between 1 and 5000),
  who text not null default '' check (length(who) <= 500),
  did text not null default '' check (length(did) <= 5000),
  help text not null default '' check (length(help) <= 1000),       -- kokios pagalbos reikia; tuščia: nereikia
  state text not null default 'open' check (state in ('open', 'closed')),
  told_at timestamptz,                                              -- kada pranešta koordinavimo centrui
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_at timestamptz not null default now()
);
create index mission_incidents_mission on public.mission_incidents (mission_id, at);
create index mission_incidents_made_by on public.mission_incidents (made_by);
-- Incidento eiga: pirmas pranešimas nekeičiamas, viskas papildoma nauju įrašu
create table public.mission_incident_notes (
  id bigint generated always as identity primary key,
  incident_id text not null references public.mission_incidents(id),
  mission_id text not null references public.missions(id),
  what text not null check (what in ('note', 'told', 'closed', 'reopened')),
  note text not null default '' check (length(note) <= 5000),
  by_name text not null,
  at timestamptz not null default now()
);
create index mission_incident_notes_incident on public.mission_incident_notes (incident_id, id);
create index mission_incident_notes_mission on public.mission_incident_notes (mission_id);

do $$ declare t text; begin
  foreach t in array array['mission_events', 'mission_event_old', 'mission_incidents', 'mission_incident_notes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
    if to_regprocedure('deze.cloud_lock()') is not null then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t, 'mission_id');
    end if;
  end loop;
end $$;
create trigger mission_event_old_locked before update or delete on public.mission_event_old for each row execute function private.log_locked();
create trigger mission_incident_notes_locked before update or delete on public.mission_incident_notes for each row execute function private.log_locked();

-- full – visas registras, inc – visi incidentai, own – gali įrašyti
create function private.event_who(p_id text, out crew text, out edit boolean, out full_view boolean, out inc boolean, out own boolean) language plpgsql stable security definer set search_path = '' as $$
declare w record; post text;
begin
  select * into w from private.outing_who(p_id);
  select z.post into post from private.outing_crew(p_id) z where z.id = w.crew;
  crew := w.crew; edit := w.edit or w.duty or w.boss;
  full_view := edit or coalesce((select g.grp = 'valdymo' from public.crew_roles g where g.id = post), false);
  inc := w.boss or coalesce(post in ('vadovas', 'pavaduotojas', 'saugumas'), false);
  own := full_view or w.crew is not null;
end $$;

-- Kas į registrą patenka iš kitų langų. Trumpi išėjimai (away) čia sąmoningai neįtraukti
create function private.event_auto(p_id text, p_from timestamptz, p_to timestamptz) returns table (at timestamptz, data jsonb) language sql stable security definer set search_path = '' as $$
  select * from (
    select e.at, jsonb_build_object('src', 'outing', 'what', e.what, 'ref', o.id, 'place', o.place, 'by', e.by_name,
      'names', (select coalesce(jsonb_agg(c.name order by c.name), '[]') from public.outing_people x join public.crew c on c.id = x.crew_id where x.outing_id = o.id and x.on_list)) as data
    from public.outing_events e join public.outings o on o.id = e.outing_id where e.mission_id = p_id and e.what in ('left', 'returned', 'help', 'recall')
    union all
    select d.accepted_at, jsonb_build_object('src', 'duty', 'by', d.name) from public.mission_duty d where d.mission_id = p_id and d.accepted_at is not null
    union all
    select l.at, jsonb_build_object('src', 'stage', 'by', l.by_name, 'to', l.detail -> 'to') from public.mission_log l where l.mission_id = p_id and l.action = 'stage'
    union all
    select v.t, jsonb_build_object('src', 'trip', 'what', v.w, 'from', g.origin, 'to', g.target) from public.trip_legs g cross join lateral (values (g.left_at, 'left'), (g.came_at, 'came')) v(t, w)
      where g.mission_id = p_id and v.t is not null and not g.cancelled and private.mission_on(p_id, 'vyk')
  ) z where z.at >= p_from and z.at < p_to
$$;
create function private.incident_json(i public.mission_incidents) returns jsonb language sql stable security definer set search_path = '' as $$
  select to_jsonb(i) - 'mission_id' - 'made_by' || jsonb_build_object('mine', i.made_by is not distinct from auth.uid(),
    'notes', (select coalesce(jsonb_agg(jsonb_build_object('at', n.at, 'by', n.by_name, 'what', n.what, 'note', n.note) order by n.id), '[]') from public.mission_incident_notes n where n.incident_id = i.id))
$$;

-- Vienos dienos registras (misijos vietos diena) arba paieška per visą misiją
create function public.event_state(p_id text, p_day date default null, p_find text default '') returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; t date := private.job_day(p_id); d date := coalesce(p_day, t); z text; a timestamptz; b timestamptz; q text := lower(trim(coalesce(p_find, '')));
begin
  select * into w from private.event_who(p_id);
  perform private.need(length(q) <= 100, 'bad_request');
  select coalesce(tz, 'Europe/Vilnius') into z from public.missions where id = p_id;
  a := d::timestamp at time zone z; b := (d + 1)::timestamp at time zone z;
  if q <> '' then a := '-infinity'; b := 'infinity'; end if;
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'tz', m.tz, 'now', now(), 'today', t, 'day', d,
      'me', jsonb_build_object('crew', w.crew, 'edit', w.edit, 'full', w.full_view, 'inc', w.inc, 'add', w.own))
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object(
    'events', (select coalesce(jsonb_agg(x.v order by x.at desc, x.made_at desc), '[]') from (
        select e.at, e.made_at, to_jsonb(e) - 'mission_id' - 'made_by' - 'active' || jsonb_build_object('can', w.full_view or e.made_by = auth.uid()) v from public.mission_events e
        where e.mission_id = p_id and e.active and e.at >= a and e.at < b and (w.full_view or e.made_by = auth.uid())
          and (q = '' or position(q in lower(concat_ws(' ', e.party, e.subject, e.body, e.decisions, e.made_name))) > 0)
        order by e.at desc limit 500) x),
    'auto', case when w.full_view and q = '' then (select coalesce(jsonb_agg(x.data || jsonb_build_object('at', x.at) order by x.at desc), '[]') from private.event_auto(p_id, a, b) x) else '[]' end,
    -- Neužbaigti rodomi visada, užbaigti – tą dieną, kada įvyko
    'incidents', (select coalesce(jsonb_agg(private.incident_json(i) order by i.at desc), '[]') from public.mission_incidents i
      where i.mission_id = p_id and (w.inc or i.made_by = auth.uid()) and (i.state = 'open' and q = '' or i.at >= a and i.at < b)
        and (q = '' or position(q in lower(concat_ws(' ', i.place, i.what, i.who, i.did, i.made_name))) > 0)));
end $$;
-- Skaičiai misijos puslapiui; incidentų skaičius – tik tiems, kas juos mato
create function public.event_brief(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; t date := private.job_day(p_id);
begin
  select * into w from private.event_who(p_id);
  return jsonb_build_object('today', case when w.full_view then (select count(*) from public.mission_events e join public.missions m on m.id = e.mission_id where e.mission_id = p_id and e.active and (e.at at time zone coalesce(m.tz, 'Europe/Vilnius'))::date = t) end,
    'open', case when w.inc then (select count(*) from public.mission_incidents where mission_id = p_id and state = 'open') end);
end $$;
create function public.event_old(p_event text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e public.mission_events; w record;
begin
  select * into e from public.mission_events where id = p_event;
  perform private.need(e.id is not null, 'mission_not_found');
  select * into w from private.event_who(e.mission_id);
  perform private.need(w.full_view or w.own and e.made_by = auth.uid(), 'denied');
  return (select coalesce(jsonb_agg(o.data || jsonb_build_object('by', o.by_name, 'till', o.at) order by o.version desc), '[]') from public.mission_event_old o where o.event_id = p_event);
end $$;

create function public.event_save(p_id text, p_event text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; e public.mission_events; v_kind text := p ->> 'kind'; v_at timestamptz := coalesce(nullif(p ->> 'at', '')::timestamptz, now()); v_active boolean := coalesce((p ->> 'active')::boolean, true);
begin
  select * into w from private.event_who(p_id);
  perform private.need(w.own, 'denied');
  if p_event is not null then
    select * into e from public.mission_events where id = p_event and mission_id = p_id for update;
    perform private.need(e.id is not null and (w.full_view or e.made_by = auth.uid()), 'denied');
    perform private.need(e.version = p_version and e.active, 'conflict');
    insert into public.mission_event_old (event_id, version, mission_id, data, by_name)
      values (e.id, e.version, p_id, to_jsonb(e) - 'id' - 'mission_id' - 'made_by' - 'active', private.name_of(auth.uid()));
    v_kind := e.kind;
  end if;
  if not v_active then
    perform private.need(e.id is not null, 'bad_request');
    update public.mission_events set active = false, version = version + 1 where id = e.id;
    perform private.mission_log(p_id, 'edited', jsonb_build_object('event', jsonb_build_object('what', 'removed', 'kind', e.kind)));
    return;
  end if;
  perform private.need(coalesce(v_kind in ('mail', 'call', 'visit', 'meet', 'report', 'note', 'start', 'end'), false), 'bad_request');
  perform private.need((v_kind in ('mail', 'call', 'visit')) = (nullif(p ->> 'dir', '') is not null) and coalesce(p ->> 'dir', '') in ('', 'in', 'out'), 'bad_request');
  perform private.need(v_at <= now() + interval '5 minutes', 'event_future');
  perform private.need(v_kind in ('start', 'end') or private.trip_text(p, 'subject') <> '', 'event_subject');
  perform private.need(length(private.trip_text(p, 'subject')) <= 200 and length(private.trip_text(p, 'party')) <= 200 and length(private.trip_text(p, 'body')) <= 10000 and length(private.trip_text(p, 'decisions')) <= 5000, 'too_long');
  if e.id is null then
    insert into public.mission_events (mission_id, at, kind, dir, party, subject, body, decisions, report, made_by, made_name)
      values (p_id, v_at, v_kind, nullif(p ->> 'dir', ''), private.trip_text(p, 'party'), private.trip_text(p, 'subject'), private.trip_text(p, 'body'), case when v_kind = 'meet' then private.trip_text(p, 'decisions') else '' end,
        coalesce((p ->> 'report')::boolean, false), auth.uid(), private.name_of(auth.uid()));
  else
    update public.mission_events set version = version + 1, at = v_at, dir = nullif(p ->> 'dir', ''), party = private.trip_text(p, 'party'), subject = private.trip_text(p, 'subject'), body = private.trip_text(p, 'body'),
      decisions = case when v_kind = 'meet' then private.trip_text(p, 'decisions') else '' end, report = coalesce((p ->> 'report')::boolean, false) where id = e.id;
    -- Naujų įrašų misijos pakeitimų žurnale nėra: jie patys yra registras. Taisymas pažymimas be turinio
    perform private.mission_log(p_id, 'edited', jsonb_build_object('event', jsonb_build_object('what', 'changed', 'kind', e.kind)));
  end if;
end $$;

create function public.incident_add(p_id text, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare w record; v_at timestamptz := coalesce(nullif(p ->> 'at', '')::timestamptz, now()); i text;
begin
  select * into w from private.event_who(p_id);
  perform private.need(w.own, 'denied');
  perform private.need(coalesce(p ->> 'kind' in ('health', 'security', 'traffic', 'fire', 'gear', 'other'), false), 'incident_kind');
  perform private.need(private.trip_text(p, 'what') <> '', 'incident_what');
  perform private.need(v_at <= now() + interval '5 minutes', 'event_future');
  perform private.need(length(private.trip_text(p, 'what')) <= 5000 and length(private.trip_text(p, 'did')) <= 5000 and length(private.trip_text(p, 'help')) <= 1000 and length(private.trip_text(p, 'who')) <= 500 and length(private.trip_text(p, 'place')) <= 200, 'too_long');
  insert into public.mission_incidents (mission_id, at, kind, place, what, who, did, help, made_by, made_name)
    values (p_id, v_at, p ->> 'kind', private.trip_text(p, 'place'), private.trip_text(p, 'what'), private.trip_text(p, 'who'), private.trip_text(p, 'did'), private.trip_text(p, 'help'), auth.uid(), private.name_of(auth.uid())) returning id into i;
  return i;
end $$;
-- Papildyti gali ir pranešęs narys; pranešta centrui, užbaigti ir vėl atidaryti – tik matantys visus incidentus
create function public.incident_act(p_incident text, p_what text, p_note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare i public.mission_incidents; w record; v_note text := trim(coalesce(p_note, ''));
begin
  select * into i from public.mission_incidents where id = p_incident for update;
  perform private.need(i.id is not null, 'mission_not_found');
  select * into w from private.event_who(i.mission_id);
  perform private.need(w.inc or w.own and i.made_by = auth.uid() and p_what = 'note', 'denied');
  perform private.need(coalesce(p_what in ('note', 'told', 'closed', 'reopened'), false), 'bad_request');
  perform private.need(length(v_note) <= 5000, 'too_long');
  perform private.need(case p_what when 'reopened' then i.state = 'closed' when 'told' then i.told_at is null else i.state = 'open' end, 'conflict');
  perform private.need(p_what = 'told' or v_note <> '', 'incident_note');
  insert into public.mission_incident_notes (incident_id, mission_id, what, note, by_name) values (i.id, i.mission_id, p_what, v_note, private.name_of(auth.uid()));
  update public.mission_incidents set state = case p_what when 'closed' then 'closed' when 'reopened' then 'open' else state end, told_at = case when p_what = 'told' then now() else told_at end where id = i.id;
end $$;

-- „Mano darbuose“: neužbaigti incidentai tiems, kas juos sprendžia
create function private.work_incidents(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb := '[]'; x record;
begin
  if not private.module_on(p_team, 'mis') then return r; end if;
  for x in select n.id, n.kind, n.at, n.mission_id, m.tz, i.name from public.mission_incidents n join public.missions m on m.id = n.mission_id join public.module_items i on i.id = m.id
      where n.state = 'open' and i.team_id = p_team and not private.is_closed(m.id) order by n.at loop
    -- Teisė tikrinama tik kai atvirų incidentų yra; ne misijos žmogui event_who grąžina klaidą
    begin
      if (private.event_who(x.mission_id)).inc then r := r || jsonb_build_object('id', x.id, 'kind', x.kind, 'at', x.at, 'tz', x.tz, 'ref', x.mission_id, 'mission', x.name); end if;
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
  perform pg_temp.patch('public.my_work(text)', $a$'tasks', private.work_tasks(p_team)$a$, $a$'tasks', private.work_tasks(p_team), 'incidents', nullif(private.work_incidents(p_team), '[]')$a$);
  perform pg_temp.patch('private.closing_open(text)', $a$'ships', $a$, $a$'incidents', (select count(*) from public.mission_incidents where mission_id = p_id and state = 'open'),
    'ships', $a$);
end $do$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname = 'private' and p.proname in ('event_who', 'event_auto', 'incident_json', 'work_incidents')) or (n.nspname = 'public' and p.proname in ('event_state', 'event_brief', 'event_old', 'event_save', 'incident_add', 'incident_act')) loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
    if f::text !~ '^private\.' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;

-- Užšaldytoje aplinkoje šios lentelės taip pat nesikeičia
select private.lock_teams();
