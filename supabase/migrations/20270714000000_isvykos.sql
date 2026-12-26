-- Išvykos į užduotis: dalis komandos misijos metu išsiunčiama iš bazės ir grįžta. Tai ne komandos kelionė iš Lietuvos (trip_*).
-- Paleidžiama vieną kartą po 20270713000000_dienos_ataskaita.sql.
--
-- Taisyklės:
--  * registruoja misijos narys (savo grupę), budintis arba galintis keisti misiją; leidžia budintis;
--  * misijos vadovo leidimo reikia, kai vyksta vienas žmogus arba vieta nauja (antrą sąlygą galima išjungti taisyklėse).
--    Kol misijos vadovas neįrašytas, už jį leidžia Misijų modulio ar sistemos administratorius;
--  * išvykti galima tik turint leidimą, visiems atsakius, ar turi reikalingus daiktus, ir kai kas nors budi;
--  * išvykę pasižymi kas nustatytą laiką; vėlavimas skaičiuojamas iš laikų, pati sistema nieko nesiunčia ir neskelbia;
--  * grįžimą patvirtina budintis arba vadovas, bet ne tas, kuris pats vyko;
--  * atšaukus išvykusių žmonių išvyką, ji lieka atvira, kol budintis patvirtina grįžimą;
--  * nieko netrinama; kiekvienas veiksmas įrašomas į outing_events, svarbiausi – ir į misijos žurnalą;
--  * stebėtojas (lygis „Mato“, ne misijos narys) gauna tik skaičius, be vardų ir vietų.

create table public.outing_rules (
  mission_id text primary key references public.missions(id),
  version integer not null default 1,
  check_min smallint not null default 30 check (check_min between 5 and 240),      -- kas kiek pasižymėti
  contact_min smallint not null default 15 check (contact_min between 1 and 240),  -- po kiek vėlavimo susisiekia budintis
  boss_min smallint not null default 30 check (boss_min between 1 and 480),        -- po kiek vėlavimo grįžti sprendžia vadovas
  crit_min smallint not null default 60 check (crit_min between 1 and 720),        -- po kiek vėlavimo grįžti siūloma ieškoti
  new_place boolean not null default true,
  kit text[] not null default '{}' check (cardinality(kit) <= 40),
  check (contact_min < boss_min and boss_min < crit_min)
);
-- Budėjimas: priimtas – accepted_at, baigtas – to_at. hand_from – kieno budėjimas perimamas.
create table public.mission_duty (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  user_id uuid references public.members(user_id) on delete set null,
  name text not null,
  at timestamptz not null default now(),
  by_name text not null,
  accepted_at timestamptz,
  to_at timestamptz,
  hand_from bigint references public.mission_duty(id)
);
create index mission_duty_mission on public.mission_duty (mission_id);
create index mission_duty_user on public.mission_duty (user_id);
create index mission_duty_from on public.mission_duty (hand_from);
create unique index mission_duty_one on public.mission_duty (mission_id, user_id) where to_at is null;

create table public.outings (
  id text primary key default gen_random_uuid()::text,
  mission_id text not null references public.missions(id),
  version integer not null default 1,
  state text not null default 'plan' check (state in ('plan', 'asked', 'allowed', 'refused', 'out', 'done', 'cancelled')),
  origin text not null check (length(origin) between 1 and 120),
  origin_lat numeric(8, 5) check (origin_lat between -90 and 90),
  origin_lng numeric(8, 5) check (origin_lng between -180 and 180),
  place text not null check (length(place) between 1 and 120),
  place_lat numeric(8, 5) check (place_lat between -90 and 90),
  place_lng numeric(8, 5) check (place_lng between -180 and 180),
  purpose text not null check (length(purpose) between 1 and 500),
  way text not null check (way in ('car', 'local', 'foot', 'other')),
  vehicle text not null default '' check (length(vehicle) <= 120),
  contact text not null default '' check (length(contact) <= 120),   -- racijos šaukinys, telefonas ar prietaisas
  leader_id text not null references public.crew(id),
  leave_at timestamptz,        -- tuščia: atidėta, laikas dar nežinomas
  back_at timestamptz,
  kit text[] not null default '{}',
  made_by uuid references public.members(user_id) on delete set null,
  made_name text not null,
  made_at timestamptz not null default now(),
  permit_name text,
  permit_at timestamptz,
  permit_note text not null default '' check (length(permit_note) <= 500),
  left_at timestamptz,
  last_ok timestamptz,
  reported_at timestamptz,     -- grupė pranešė, kad grįžo
  recall_at timestamptz,       -- atšaukta jau išvykus
  recall_note text not null default '' check (length(recall_note) <= 500),
  recall_ok_at timestamptz,
  help_at timestamptz,
  help_note text not null default '' check (length(help_note) <= 500),
  ended_at timestamptz,
  check ((origin_lat is null) = (origin_lng is null) and (place_lat is null) = (place_lng is null)),
  check (back_at > leave_at),
  check (state not in ('asked', 'allowed', 'out') or (leave_at is not null and back_at is not null)),
  check (state <> 'out' or (left_at is not null and last_ok is not null))
);
create index outings_mission on public.outings (mission_id, state);
create index outings_leader on public.outings (leader_id);
create index outings_made on public.outings (made_by);
-- kit_at tuščia: dar neatsakė; missing – ko neturi, reason – kodėl vis tiek vyksta
create table public.outing_people (
  outing_id text not null references public.outings(id),
  crew_id text not null references public.crew(id),
  mission_id text not null references public.missions(id),
  on_list boolean not null default true,
  kit_at timestamptz,
  kit_by text,
  missing text[] not null default '{}',
  reason text not null default '' check (length(reason) <= 300),
  primary key (outing_id, crew_id)
);
create index outing_people_crew on public.outing_people (crew_id);
create index outing_people_mission on public.outing_people (mission_id);
create table public.outing_events (
  id bigint generated always as identity primary key,
  outing_id text not null references public.outings(id),
  mission_id text not null references public.missions(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  what text not null,
  detail jsonb not null default '{}'
);
create index outing_events_outing on public.outing_events (outing_id, id);
create index outing_events_mission on public.outing_events (mission_id);

do $$ declare t text; begin
  foreach t in array array['outing_rules', 'mission_duty', 'outings', 'outing_people', 'outing_events'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
    -- Kol misija yra misijos serveryje, debesyje ji nekeičiama, kaip ir kitos jos dalys
    if to_regprocedure('deze.cloud_lock()') is not null then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t, 'mission_id');
    end if;
  end loop;
end $$;
create trigger outing_events_locked before update or delete on public.outing_events for each row execute function private.log_locked();
create trigger outing_events_locked_all before truncate on public.outing_events for each statement execute function private.log_locked();

-- ============ Bendra ============
-- Kas yra prisijungęs žmogus šioje misijoje. Tuščia eilutė – misijos jis nemato.
create function private.outing_who(p_id text, out crew text, out edit boolean, out duty boolean, out boss boolean, out see boolean) language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id);
begin
  perform private.need(exists (select 1 from public.module_items i join public.missions m on m.id = i.id where i.id = p_id and i.team_id in (select private.my_teams())), 'mission_not_found');
  perform private.need_part(p_id, 'mis');  -- nariai čia patenka ir be Misijų teisės, todėl jungiklis tikrinamas atskirai
  select c.id into crew from public.crew c where c.user_id = auth.uid() and c.active and c.id in (select private.mission_crew(p_id)) limit 1;
  duty := exists (select 1 from public.mission_duty where mission_id = p_id and user_id = auth.uid() and accepted_at is not null and to_at is null);
  boss := private.boss(p_id) or (private.can_set_lead(p_id) and not exists (select 1 from public.mission_leads where mission_id = p_id and user_id is not null));
  edit := l >= 2; see := l >= 1;
  perform private.need(see or duty or crew is not null, 'mission_not_found');
end $$;
create function private.outing_rule(p_id text) returns public.outing_rules language plpgsql stable security definer set search_path = '' as $$
declare r public.outing_rules;
begin
  select * into r from public.outing_rules where mission_id = p_id;
  if r.mission_id is null then
    -- Pradinės reikšmės tos pačios kaip lentelėje; daiktų sąrašas – pavyzdys, keičiamas taisyklėse
    r := row(p_id, 0, 30, 15, 30, 60, true, array['Racija arba palydovinis prietaisas', 'Įkrautas telefonas', 'Asmens dokumentas', 'Vanduo', 'Pirmosios pagalbos rinkinys']);
  end if;
  return r;
end $$;
-- Vėlavimo laipsnis: 0 gerai, 1 laikas pasižymėti, 2 susisiekia budintis, 3 sprendžia vadovas, 4 siūloma ieškoti, 5 prašo pagalbos. Tą patį skaičiuoja isvykos.js.
create function private.outing_alert(o public.outings, r public.outing_rules, t timestamptz) returns integer language sql immutable set search_path = '' as $$
  select case when o.state <> 'out' then 0 when o.help_at is not null then 5
    when o.reported_at is not null then case when t >= o.reported_at + make_interval(mins => r.contact_min) then 2 else 0 end
    when t >= o.back_at + make_interval(mins => r.crit_min) then 4
    when t >= o.back_at + make_interval(mins => r.boss_min) then 3
    when t >= o.back_at + make_interval(mins => r.contact_min) or t >= o.last_ok + make_interval(mins => r.check_min + r.contact_min)
      or (o.recall_ok_at is null and t >= o.recall_at + make_interval(mins => r.contact_min)) then 2
    when t >= o.back_at or t >= o.last_ok + make_interval(mins => r.check_min) then 1 else 0 end
$$;
create function private.outing_note(o public.outings, what text, d jsonb default '{}') returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.outing_events (outing_id, mission_id, by_user, by_name, what, detail) values (o.id, o.mission_id, auth.uid(), private.name_of(auth.uid()), what, d);
  -- Pasižymėjimai ir skambučiai lieka tik išvykos istorijoje, kad neužgožtų misijos žurnalo. Vietos ir priežasties žurnale nėra: jį mato ir stebėtojai
  if what not in ('ok', 'call', 'kit', 'edited') then
    perform private.mission_log(o.mission_id, 'edited', jsonb_build_object('outing', jsonb_build_object('what', what, 'id', o.id, 'n', (select count(*) from public.outing_people where outing_id = o.id and on_list))));
  end if;
end $$;
create function private.outing_on(p_outing text, p_crew text) returns boolean language sql stable security definer set search_path = '' as $$
  select p_crew is not null and exists (select 1 from public.outing_people where outing_id = p_outing and crew_id = p_crew and on_list)
$$;
-- Kodėl reikia vadovo leidimo: alone, place arba tuščia
create function private.outing_boss_why(o public.outings) returns text language sql stable security definer set search_path = '' as $$
  select case when (select count(*) from public.outing_people where outing_id = o.id and on_list) < 2 then 'alone'
    when (private.outing_rule(o.mission_id)).new_place and not exists (select 1 from public.outings x where x.mission_id = o.mission_id and x.id <> o.id and x.left_at is not null and lower(x.place) = lower(o.place)) then 'place' end
$$;
-- Kas gali budėti: galintys keisti misiją ir jos valdymo grupės nariai, turintys paskyrą
create function private.duty_people(p_id text) returns setof uuid language sql stable security definer set search_path = '' as $$
  select private.mission_editors(p_id)
  union
  select c.user_id from public.rotations r cross join lateral private.trip_told(p_id, r.no) z join public.crew c on c.id = z.id join public.crew_roles g on g.id = z.post
  where r.mission_id = p_id and g.grp = 'valdymo' and c.active and c.user_id is not null
$$;
-- Misijos žmonės, kuriuos dabar galima siųsti: vykstantys rotacijose, kurios dar nesibaigė
create function private.outing_crew(p_id text) returns table (id text, post text) language sql stable security definer set search_path = '' as $$
  select distinct on (z.id) z.id, z.post from public.rotations r cross join lateral private.trip_told(p_id, r.no) z join public.crew c on c.id = z.id
  where r.mission_id = p_id and c.active and coalesce(r.ends_on, 'infinity') >= private.today() order by z.id, r.no
$$;

-- ============ Langui ============
create function public.outing_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; r public.outing_rules := private.outing_rule(p_id); full_view boolean; out_n integer; all_n integer;
begin
  select * into w from private.outing_who(p_id);
  full_view := w.edit or w.duty or w.boss;
  select count(*) into out_n from public.outings o join public.outing_people p on p.outing_id = o.id and p.on_list where o.mission_id = p_id and o.state = 'out';
  select count(*) into all_n from private.outing_crew(p_id);
  return (select jsonb_build_object('name', i.name, 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'now', now(), 'lead', private.lead_name(p_id),
      'me', jsonb_build_object('crew', w.crew, 'edit', w.edit, 'duty', w.duty, 'boss', w.boss, 'full', full_view), 'out', out_n, 'all', all_n)
    from public.module_items i join public.missions m on m.id = i.id where i.id = p_id)
  || jsonb_build_object('duty', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'mine', d.user_id = auth.uid(), 'since', d.accepted_at, 'by', d.by_name, 'from', f.name) order by d.accepted_at nulls last, d.id)
      from public.mission_duty d left join public.mission_duty f on f.id = d.hand_from where d.mission_id = p_id and d.to_at is null), '[]'))
  || case when not full_view and w.crew is null then '{}' else jsonb_build_object('rules', to_jsonb(r) - 'mission_id',
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'post', z.post,
        'out', (select o.id from public.outings o join public.outing_people p on p.outing_id = o.id and p.on_list where o.mission_id = p_id and o.state = 'out' and p.crew_id = c.id limit 1)) order by c.name, c.id), '[]')
      from private.outing_crew(p_id) z join public.crew c on c.id = z.id),
    'outings', (select coalesce(jsonb_agg(case when full_view or private.outing_on(o.id, w.crew) or o.made_by = auth.uid() then
        to_jsonb(o) - 'mission_id' - 'made_by' || jsonb_build_object('mine', private.outing_on(o.id, w.crew), 'made', coalesce(o.made_by = auth.uid(), false), 'leader', l.name,
          'why', case when o.state in ('asked', 'plan', 'allowed') then private.outing_boss_why(o) end,
          'people', (select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'post', (select z.post from private.outing_crew(p_id) z where z.id = c.id), 'kit_at', p.kit_at, 'kit_by', p.kit_by, 'missing', p.missing, 'reason', p.reason) order by c.id <> o.leader_id, c.name)
            from public.outing_people p join public.crew c on c.id = p.crew_id where p.outing_id = o.id and p.on_list))
        -- Kitų grupių planai nariui: tik vieta, laikas ir skaičius
        else jsonb_build_object('id', o.id, 'state', o.state, 'place', o.place, 'leave_at', o.leave_at, 'back_at', o.back_at, 'other', true, 'n', (select count(*) from public.outing_people p where p.outing_id = o.id and p.on_list)) end order by o.leave_at nulls last, o.made_at), '[]')
      from (select * from public.outings x where x.mission_id = p_id and (x.state in ('plan', 'asked', 'allowed', 'out') or x.id in (select y.id from public.outings y where y.mission_id = p_id and y.state in ('done', 'cancelled', 'refused') order by coalesce(y.ended_at, y.made_at) desc limit 100))) o
        join public.crew l on l.id = o.leader_id
      where full_view or private.outing_on(o.id, w.crew) or o.made_by = auth.uid() or o.state in ('plan', 'asked', 'allowed'))) end
  || case when w.edit or w.duty then jsonb_build_object('can_duty', (select coalesce(jsonb_agg(jsonb_build_object('id', u, 'name', private.name_of(u)) order by private.name_of(u)), '[]') from private.duty_people(p_id) u
      where not exists (select 1 from public.mission_duty d where d.mission_id = p_id and d.user_id = u and d.to_at is null))) else '{}' end;
end $$;
create function public.outing_events(p_outing text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare o public.outings; w record;
begin
  select * into o from public.outings where id = p_outing;
  select * into w from private.outing_who(o.mission_id);
  perform private.need(w.edit or w.duty or w.boss or private.outing_on(o.id, w.crew) or o.made_by = auth.uid(), 'denied');
  return (select coalesce(jsonb_agg(jsonb_build_object('at', at, 'by', by_name, 'what', what, 'd', detail) order by id desc), '[]') from public.outing_events where outing_id = p_outing);
end $$;
-- Skaičiai misijos puslapiui
create function public.outing_brief(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r public.outing_rules := private.outing_rule(p_id);
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  return (select jsonb_build_object('out', count(*) filter (where state = 'out'), 'late', count(*) filter (where private.outing_alert(o, r, now()) between 2 and 4), 'help', count(*) filter (where private.outing_alert(o, r, now()) = 5),
    'asked', count(*) filter (where state = 'asked'), 'duty', (select count(*) from public.mission_duty where mission_id = p_id and accepted_at is not null and to_at is null)) from public.outings o where mission_id = p_id);
end $$;

-- ============ Registravimas ============
create function public.outing_save(p_id text, p_outing text, p_version integer, p jsonb, p_ask boolean) returns text language plpgsql security definer set search_path = '' as $$
declare w record; o public.outings; n public.outings; ids text[]; k text[]; r public.outing_rules := private.outing_rule(p_id); fresh boolean := p_outing is null; same boolean;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss or w.crew is not null, 'denied');
  select array_agg(distinct x) into ids from jsonb_array_elements_text(p -> 'people') x;
  if not fresh then
    select * into o from public.outings where id = p_outing and mission_id = p_id for update;
    perform private.need(o.id is not null, 'conflict');
    perform private.need(w.edit or w.duty or w.boss or o.made_by = auth.uid() or o.leader_id = w.crew, 'denied');
    perform private.need(o.version = p_version and o.state in ('plan', 'asked', 'allowed', 'refused'), 'conflict');
  end if;
  perform private.need(cardinality(ids) between 1 and 60, 'outing_people');
  -- Narys registruoja tik grupę, kurioje vyksta pats
  perform private.need(w.edit or w.duty or w.boss or w.crew = any (ids), 'outing_self');
  perform private.need(not exists (select 1 from unnest(ids) x where x not in (select id from private.outing_crew(p_id))), 'not_going');
  perform private.need(p ->> 'leader' = any (ids), 'outing_leader');
  n := o;
  n.origin := private.trip_text(p, 'origin'); n.place := private.trip_text(p, 'place'); n.purpose := private.trip_text(p, 'purpose');
  n.way := p ->> 'way'; n.vehicle := private.trip_text(p, 'vehicle'); n.contact := private.trip_text(p, 'contact'); n.leader_id := p ->> 'leader';
  n.origin_lat := (p ->> 'origin_lat')::numeric; n.origin_lng := (p ->> 'origin_lng')::numeric; n.place_lat := (p ->> 'place_lat')::numeric; n.place_lng := (p ->> 'place_lng')::numeric;
  n.leave_at := (p ->> 'leave_at')::timestamptz; n.back_at := (p ->> 'back_at')::timestamptz;
  perform private.need(length(n.origin) between 1 and 120 and length(n.place) between 1 and 120 and length(n.purpose) between 1 and 500, 'outing_fields');
  perform private.need(length(n.vehicle) <= 120 and length(n.contact) <= 120 and n.way in ('car', 'local', 'foot', 'other'), 'bad_request');
  perform private.need((n.origin_lat is null) = (n.origin_lng is null) and (n.place_lat is null) = (n.place_lng is null) and coalesce(abs(n.origin_lat) <= 90 and abs(n.origin_lng) <= 180, true) and coalesce(abs(n.place_lat) <= 90 and abs(n.place_lng) <= 180, true), 'bad_coords');
  perform private.need(n.way <> 'local' or n.vehicle <> '', 'need_plate');
  perform private.need((n.leave_at is null) = (n.back_at is null) and coalesce(n.back_at > n.leave_at, true) and (n.leave_at is not null or not p_ask), 'outing_times');
  perform private.need(not p_ask or n.back_at > now(), 'outing_times');
  k := case when p_ask then r.kit else '{}' end;
  if fresh then
    insert into public.outings (mission_id, state, origin, origin_lat, origin_lng, place, place_lat, place_lng, purpose, way, vehicle, contact, leader_id, leave_at, back_at, kit, made_by, made_name)
    values (p_id, case when p_ask then 'asked' else 'plan' end, n.origin, n.origin_lat, n.origin_lng, n.place, n.place_lat, n.place_lng, n.purpose, n.way, n.vehicle, n.contact, n.leader_id, n.leave_at, n.back_at, k, auth.uid(), private.name_of(auth.uid())) returning * into o;
  else
    same := o.kit = k;
    -- Pakeitus duomenis ankstesnis leidimas nebegalioja
    update public.outings set version = version + 1, state = case when p_ask then 'asked' else 'plan' end, origin = n.origin, origin_lat = n.origin_lat, origin_lng = n.origin_lng, place = n.place, place_lat = n.place_lat, place_lng = n.place_lng,
      purpose = n.purpose, way = n.way, vehicle = n.vehicle, contact = n.contact, leader_id = n.leader_id, leave_at = n.leave_at, back_at = n.back_at, kit = k, permit_name = null, permit_at = null, permit_note = '' where id = o.id returning * into o;
    update public.outing_people set on_list = crew_id = any (ids), kit_at = case when same and on_list then kit_at end, kit_by = case when same and on_list then kit_by end, missing = case when same and on_list then missing else '{}' end, reason = case when same and on_list then reason else '' end where outing_id = o.id;
  end if;
  insert into public.outing_people (outing_id, crew_id, mission_id) select o.id, x, p_id from unnest(ids) x on conflict (outing_id, crew_id) do nothing;
  perform private.outing_note(o, case when p_ask then 'asked' when fresh then 'planned' else 'edited' end, jsonb_build_object('n', cardinality(ids)));
  return o.id;
end $$;

-- ============ Veiksmai ============
-- Saugumui svarbūs veiksmai versijos neprašo: „viskas gerai“ ar pagalbos prašymas neturi strigti dėl to, kad kitas ką tik kažką pakeitė.
create function public.outing_act(p_outing text, p_what text, p jsonb default '{}') returns void language plpgsql security definer set search_path = '' as $$
declare o public.outings; w record; note text := private.trip_text(p, 'note'); t timestamptz := coalesce((p ->> 'at')::timestamptz, now()); mine boolean; desk boolean; who text; miss text[]; d jsonb := '{}';
begin
  select * into o from public.outings where id = p_outing for update;
  perform private.need(o.id is not null, 'mission_not_found');
  select * into w from private.outing_who(o.mission_id);
  mine := private.outing_on(o.id, w.crew); desk := w.duty or w.boss;
  perform private.need(mine or desk or (o.made_by = auth.uid() and p_what = 'cancel'), 'denied');
  perform private.need(length(note) <= 500, 'bad_request');
  if note <> '' then d := jsonb_build_object('note', note); end if;

  if p_what in ('allow', 'refuse') then
    perform private.need(desk, 'denied');
    perform private.need(o.state = 'asked' and o.version = (p ->> 'version')::integer, 'conflict');
    if p_what = 'allow' then
      perform private.need(w.boss or private.outing_boss_why(o) is null, 'need_lead');
      perform private.need(w.boss or not mine, 'own_outing');
      perform private.need(o.back_at > now(), 'outing_times');
    else perform private.need(note <> '', 'need_reason'); end if;
    update public.outings set state = case p_what when 'allow' then 'allowed' else 'refused' end, version = version + 1, permit_name = private.name_of(auth.uid()), permit_at = now(), permit_note = note where id = o.id;
  elsif p_what = 'kit' then
    who := coalesce(p ->> 'crew', w.crew);
    perform private.need(who = w.crew or desk or o.leader_id = w.crew, 'denied');
    perform private.need(o.state in ('asked', 'allowed') and private.outing_on(o.id, who), 'conflict');
    select coalesce(array_agg(x), '{}') into miss from jsonb_array_elements_text(coalesce(p -> 'missing', '[]')) x;
    perform private.need(miss <@ o.kit, 'conflict');
    perform private.need(cardinality(miss) = 0 or length(note) between 1 and 300, 'need_reason');
    update public.outing_people set kit_at = now(), kit_by = private.name_of(auth.uid()), missing = miss, reason = case when cardinality(miss) > 0 then note else '' end where outing_id = o.id and crew_id = who;
    d := d || jsonb_build_object('who', (select name from public.crew where id = who), 'missing', to_jsonb(miss));
  elsif p_what = 'left' then
    perform private.need(o.state = 'allowed', 'conflict');
    perform private.need(exists (select 1 from public.mission_duty where mission_id = o.mission_id and accepted_at is not null and to_at is null), 'no_duty');
    perform private.need(not exists (select 1 from public.outing_people where outing_id = o.id and on_list and kit_at is null), 'kit_open');
    -- Tas pats žmogus vienu metu negali būti dviejose išvykose; užraktas saugo nuo dviejų išvykimų tą pačią akimirką
    perform pg_advisory_xact_lock(hashtext('outing:' || o.mission_id));
    perform private.need(not exists (select 1 from public.outing_people a join public.outing_people b on b.crew_id = a.crew_id and b.on_list and b.outing_id <> a.outing_id join public.outings x on x.id = b.outing_id and x.state = 'out'
      where a.outing_id = o.id and a.on_list), 'already_out');
    perform private.need(t between now() - interval '12 hours' and now() and t >= o.made_at - interval '12 hours' and (desk or p ->> 'at' is null) and o.back_at > now(), 'outing_times');
    update public.outings set state = 'out', left_at = t, last_ok = t where id = o.id;
    d := d || jsonb_build_object('at', t);
  elsif p_what = 'cancel' then
    perform private.need(note <> '', 'need_reason');
    if o.state = 'out' then
      perform private.need(desk, 'denied'); perform private.need(o.recall_at is null, 'conflict');
      update public.outings set recall_at = now(), recall_note = note where id = o.id;
      p_what := 'recall';
    else
      perform private.need(o.state in ('plan', 'asked', 'allowed') and (desk or o.made_by = auth.uid() or o.leader_id = w.crew), 'conflict');
      update public.outings set state = 'cancelled', version = version + 1, ended_at = now() where id = o.id;
    end if;
  elsif p_what in ('ok', 'later', 'help', 'helped', 'call', 'report', 'recalled', 'returned') then
    perform private.need(o.state = 'out', 'conflict');
    if p_what = 'ok' then update public.outings set last_ok = now() where id = o.id;
    elsif p_what = 'later' then
      t := (p ->> 'back_at')::timestamptz;
      perform private.need(t > now() and t < now() + interval '3 days', 'outing_times');
      update public.outings set back_at = t, last_ok = now(), reported_at = null where id = o.id;
      d := d || jsonb_build_object('from', o.back_at, 'to', t);
    elsif p_what = 'help' then update public.outings set help_at = coalesce(help_at, now()), help_note = case when note <> '' then note else help_note end where id = o.id;
    elsif p_what = 'helped' then
      perform private.need(desk, 'denied'); perform private.need(o.help_at is not null, 'conflict'); perform private.need(note <> '', 'need_reason');
      update public.outings set help_at = null, help_note = '', last_ok = now() where id = o.id;
    elsif p_what = 'call' then
      perform private.need(desk, 'denied');
      if (p ->> 'answered')::boolean then update public.outings set last_ok = now() where id = o.id; end if;
      d := d || jsonb_build_object('answered', coalesce((p ->> 'answered')::boolean, false));
    elsif p_what = 'report' then update public.outings set reported_at = coalesce(reported_at, now()), last_ok = now() where id = o.id;
    elsif p_what = 'recalled' then
      perform private.need(o.recall_at is not null, 'conflict');
      update public.outings set recall_ok_at = coalesce(recall_ok_at, now()), last_ok = now() where id = o.id;
    else
      perform private.need(desk, 'denied'); perform private.need(not mine, 'own_return'); perform private.need(o.help_at is null, 'help_open');
      update public.outings set state = 'done', version = version + 1, ended_at = now(), reported_at = coalesce(reported_at, now()) where id = o.id;
    end if;
  else perform private.need(false, 'bad_request'); end if;
  select * into o from public.outings where id = o.id;
  perform private.outing_note(o, p_what, d);
end $$;

-- ============ Budėjimas ir taisyklės ============
create function private.duty_note(p_id text, what text, who text) returns void language sql security definer set search_path = '' as $$
  select private.mission_log(p_id, 'edited', jsonb_build_object('duty', jsonb_build_object('what', what, 'name', who)))
$$;
create function public.duty_act(p_id text, p_what text, p_user uuid default null, p_duty bigint default null) returns void language plpgsql security definer set search_path = '' as $$
declare w record; d public.mission_duty; mine public.mission_duty; me uuid := auth.uid();
begin
  select * into w from private.outing_who(p_id);
  perform 1 from public.missions where id = p_id for update;
  select * into mine from public.mission_duty where mission_id = p_id and user_id = me and accepted_at is not null and to_at is null;
  if p_what = 'start' then
    -- Pats pradėti gali tik galintis keisti misiją; kitus paskiria jis arba perduoda budintis
    perform private.need(w.edit and me in (select private.duty_people(p_id)), 'denied'); perform private.need(mine.id is null, 'conflict');
    update public.mission_duty set to_at = now() where mission_id = p_id and user_id = me and to_at is null;
    insert into public.mission_duty (mission_id, user_id, name, by_name, accepted_at) values (p_id, me, private.name_of(me), private.name_of(me), now());
    perform private.duty_note(p_id, 'start', private.name_of(me));
  elsif p_what in ('ask', 'hand') then
    perform private.need(case p_what when 'ask' then w.edit else mine.id is not null end, 'denied');
    perform private.need(p_user in (select private.duty_people(p_id)) and not exists (select 1 from public.mission_duty where mission_id = p_id and user_id = p_user and to_at is null), 'conflict');
    if p_what = 'hand' then perform private.need(not exists (select 1 from public.mission_duty where hand_from = mine.id and to_at is null), 'conflict'); end if;
    insert into public.mission_duty (mission_id, user_id, name, by_name, hand_from) values (p_id, p_user, private.name_of(p_user), private.name_of(me), case p_what when 'hand' then mine.id end);
    perform private.duty_note(p_id, p_what, private.name_of(p_user));
  else
    select * into d from public.mission_duty where id = p_duty and mission_id = p_id and to_at is null for update;
    perform private.need(d.id is not null, 'conflict');
    if p_what = 'accept' then
      perform private.need(d.user_id = me, 'denied'); perform private.need(d.accepted_at is null, 'conflict');
      update public.mission_duty set accepted_at = now() where id = d.id;
      -- Ankstesnis budintis budi, kol naujas priima
      update public.mission_duty set to_at = now() where id = d.hand_from and to_at is null;
    elsif p_what = 'end' then
      perform private.need(d.user_id = me or w.edit or d.hand_from = mine.id, 'denied');
      perform private.need(d.accepted_at is null or not exists (select 1 from public.outings where mission_id = p_id and state = 'out')
        or exists (select 1 from public.mission_duty x where x.mission_id = p_id and x.id <> d.id and x.accepted_at is not null and x.to_at is null), 'last_duty');
      update public.mission_duty set to_at = now() where id = d.id or (hand_from = d.id and accepted_at is null and to_at is null);
      p_what := case when d.accepted_at is null then 'declined' else 'end' end;
    else perform private.need(false, 'bad_request'); end if;
    perform private.duty_note(p_id, p_what, d.name);
  end if;
end $$;
create function public.outing_save_rules(p_id text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; r public.outing_rules := private.outing_rule(p_id); k text[]; n integer[];
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit, 'denied');
  perform 1 from public.missions where id = p_id for update;
  r := private.outing_rule(p_id);
  perform private.need(r.version = p_version, 'conflict');
  select coalesce(array_agg(trim(x) order by i), '{}') into k from jsonb_array_elements_text(p -> 'kit') with ordinality q(x, i) where trim(x) <> '';
  perform private.need(cardinality(k) <= 40 and not exists (select 1 from unnest(k) x where length(x) > 120) and cardinality(k) = (select count(distinct x) from unnest(k) x), 'bad_kit');
  n := array[(p ->> 'check_min')::integer, (p ->> 'contact_min')::integer, (p ->> 'boss_min')::integer, (p ->> 'crit_min')::integer];
  perform private.need(n[1] between 5 and 240 and n[2] between 1 and 240 and n[3] between 1 and 480 and n[4] between 1 and 720 and n[2] < n[3] and n[3] < n[4], 'bad_rules');
  insert into public.outing_rules (mission_id, check_min, contact_min, boss_min, crit_min, new_place, kit) values (p_id, n[1], n[2], n[3], n[4], (p ->> 'new_place')::boolean, k)
  on conflict (mission_id) do update set version = public.outing_rules.version + 1, check_min = excluded.check_min, contact_min = excluded.contact_min, boss_min = excluded.boss_min, crit_min = excluded.crit_min, new_place = excluded.new_place, kit = excluded.kit;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('outing', jsonb_build_object('what', 'rules', 'from', to_jsonb(r) - 'mission_id' - 'version', 'to', to_jsonb(private.outing_rule(p_id)) - 'mission_id' - 'version')));
end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure::text s, n.nspname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where (n.nspname = 'public' and p.proname in ('outing_state', 'outing_events', 'outing_brief', 'outing_save', 'outing_act', 'duty_act', 'outing_save_rules'))
      or (n.nspname = 'private' and p.proname in ('outing_who', 'outing_rule', 'outing_alert', 'outing_note', 'outing_on', 'outing_boss_why', 'duty_people', 'outing_crew', 'duty_note')) loop
    execute 'revoke execute on function ' || f.s || ' from public, anon, authenticated';
    if f.nspname = 'public' then execute 'grant execute on function ' || f.s || ' to authenticated'; end if;
  end loop;
end $$;
