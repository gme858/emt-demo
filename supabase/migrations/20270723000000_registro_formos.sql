-- Įvykių registras pagal LEMT SOP formas: incidento ataskaita (ANNEX7), misijos žurnalas (ANNEX53), susitikimo protokolas (ANNEX55 ir 56).
-- * Laiškai numeruojami atskirai gauti ir išsiųsti. Numeris duodamas įrašant ir nesikeičia; išėmus įrašą jo numeris kitam neatiduodamas.
-- * Susitikimas papildomas vieta, trukme, vedusiu žmogumi ir kito susitikimo laiku.
-- * Pirmas pranešimas apie incidentą nekeičiamas. Ataskaitos duomenys (sužeistieji, žala, liudytojai) įrašomi vėliau, kiekvienas pakeitimas lieka eigoje.
-- * Visos misijos žurnalą spausdinti gali tie, kas mato visą registrą. Incidentų jame nėra: juos mato mažiau žmonių.

alter table public.mission_events
  add column no integer,
  add column place text not null default '' check (length(place) <= 200),
  add column minutes integer check (minutes between 1 and 1440),
  add column chair text not null default '' check (length(chair) <= 200),
  add column next_at timestamptz,
  add constraint mission_events_meet check (kind = 'meet' or (place = '' and chair = '' and minutes is null and next_at is null));
update public.mission_events e set no = x.n from (select id, row_number() over (partition by mission_id, dir order by made_at, id) n from public.mission_events where kind = 'mail') x where x.id = e.id;
alter table public.mission_events add constraint mission_events_no check ((no is not null) = (kind = 'mail'));
create unique index mission_events_mail_no on public.mission_events (mission_id, dir, no) where kind = 'mail';

alter table public.mission_incidents
  add column hurt integer check (hurt between 0 and 1000),                      -- tuščia: dar neįrašyta
  add column damage text not null default '' check (length(damage) <= 1000),    -- kokia žala
  add column witnesses text not null default '' check (length(witnesses) <= 1000),
  drop constraint mission_incidents_kind_check,
  add constraint mission_incidents_kind_check check (kind in ('health', 'security', 'traffic', 'fire', 'environment', 'gear', 'other'));
alter table public.mission_incident_notes
  add column data jsonb,
  drop constraint mission_incident_notes_what_check,
  add constraint mission_incident_notes_what_check check (what in ('note', 'told', 'closed', 'reopened', 'form')),
  add constraint mission_incident_notes_data check ((data is not null) = (what = 'form'));

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ declare s regprocedure := 'public.event_save(text,text,integer,jsonb)'; a regprocedure := 'public.incident_add(text,jsonb)'; begin
  perform pg_temp.patch(s, $a$v_active boolean := $a$, $a$v_dir text := nullif(p ->> 'dir', ''); v_no integer; v_meet boolean; v_active boolean := $a$);
  perform pg_temp.patch(s, $a$    v_kind := e.kind;
$a$, $a$    v_kind := e.kind; v_no := e.no;
    if v_kind = 'mail' then v_dir := e.dir; end if;   -- numeris priklauso nuo krypties
$a$);
  perform pg_temp.patch(s, $a$(nullif(p ->> 'dir', '') is not null) and coalesce(p ->> 'dir', '') in ('', 'in', 'out')$a$, $a$(v_dir is not null) and coalesce(v_dir, 'in') in ('in', 'out')$a$);
  perform pg_temp.patch(s, $a$  if e.id is null then
$a$, $a$  v_meet := v_kind = 'meet';
  perform private.need(length(private.trip_text(p, 'place')) <= 200 and length(private.trip_text(p, 'chair')) <= 200, 'too_long');
  perform private.need(not v_meet or coalesce(p ->> 'minutes', '') ~ '^\d{0,4}$' and coalesce(nullif(p ->> 'minutes', '')::integer, 1) between 1 and 1440, 'event_minutes');
  if e.id is null and v_kind = 'mail' then
    perform pg_advisory_xact_lock(hashtextextended('mission_mail:' || p_id, 0));
    select coalesce(max(no), 0) + 1 into v_no from public.mission_events where mission_id = p_id and kind = 'mail' and dir = v_dir;
  end if;
  if e.id is null then
$a$);
  perform pg_temp.patch(s, $a$decisions, report, made_by, made_name)
      values (p_id, v_at, v_kind, nullif(p ->> 'dir', ''),$a$, $a$decisions, no, place, minutes, chair, next_at, report, made_by, made_name)
      values (p_id, v_at, v_kind, v_dir,$a$);
  perform pg_temp.patch(s, $a$else '' end,
        coalesce($a$, $a$else '' end,
        v_no, case when v_meet then private.trip_text(p, 'place') else '' end, case when v_meet then nullif(p ->> 'minutes', '')::integer end, case when v_meet then private.trip_text(p, 'chair') else '' end, case when v_meet then nullif(p ->> 'next_at', '')::timestamptz end,
        coalesce($a$);
  perform pg_temp.patch(s, $a$dir = nullif(p ->> 'dir', ''), party$a$, $a$dir = v_dir, place = case when v_meet then private.trip_text(p, 'place') else '' end, minutes = case when v_meet then nullif(p ->> 'minutes', '')::integer end,
      chair = case when v_meet then private.trip_text(p, 'chair') else '' end, next_at = case when v_meet then nullif(p ->> 'next_at', '')::timestamptz end, party$a$);
  perform pg_temp.patch(a, $a$'fire', 'gear'$a$, $a$'fire', 'environment', 'gear'$a$);
  perform pg_temp.patch(a, $a$  insert into public.mission_incidents (mission_id, at, kind, place, what, who, did, help, made_by$a$, $a$  perform private.need(coalesce(p ->> 'hurt', '') ~ '^\d{0,4}$' and coalesce(nullif(p ->> 'hurt', '')::integer, 0) <= 1000, 'incident_hurt');
  insert into public.mission_incidents (mission_id, at, kind, hurt, place, what, who, did, help, made_by$a$);
  perform pg_temp.patch(a, $a$values (p_id, v_at, p ->> 'kind',$a$, $a$values (p_id, v_at, p ->> 'kind', nullif(p ->> 'hurt', '')::integer,$a$);
  perform pg_temp.patch('private.incident_json(public.mission_incidents)', $a$'note', n.note)$a$, $a$'note', n.note, 'data', n.data)$a$);
  perform pg_temp.patch('public.event_state(text,date,text)', $a$i.did, i.made_name$a$, $a$i.did, i.damage, i.made_name$a$);
end $do$;

-- Incidento ataskaitos duomenys. p_seen – kiek eigos įrašų žmogus matė, kad du žmonės vienas kito neperrašytų
create function public.incident_form(p_incident text, p_seen integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare i public.mission_incidents; w record; d jsonb;
begin
  select * into i from public.mission_incidents where id = p_incident for update;
  perform private.need(i.id is not null, 'mission_not_found');
  select * into w from private.event_who(i.mission_id);
  perform private.need(w.inc or w.own and i.made_by = auth.uid(), 'denied');
  perform private.need(i.state = 'open' and p_seen = (select count(*) from public.mission_incident_notes where incident_id = i.id), 'conflict');
  perform private.need(coalesce(p ->> 'hurt', '') ~ '^\d{0,4}$' and coalesce(nullif(p ->> 'hurt', '')::integer, 0) <= 1000, 'incident_hurt');
  perform private.need(length(private.trip_text(p, 'damage')) <= 1000 and length(private.trip_text(p, 'witnesses')) <= 1000, 'too_long');
  d := jsonb_build_object('hurt', nullif(p ->> 'hurt', '')::integer, 'damage', private.trip_text(p, 'damage'), 'witnesses', private.trip_text(p, 'witnesses'));
  if d = jsonb_build_object('hurt', i.hurt, 'damage', i.damage, 'witnesses', i.witnesses) then return; end if;
  insert into public.mission_incident_notes (incident_id, mission_id, what, data, by_name) values (i.id, i.mission_id, 'form', d, private.name_of(auth.uid()));
  update public.mission_incidents set hurt = (d ->> 'hurt')::integer, damage = d ->> 'damage', witnesses = d ->> 'witnesses' where id = i.id;
end $$;

-- Visos misijos žurnalas spausdinti
create function public.event_book(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need((private.event_who(p_id)).full_view, 'denied');
  return jsonb_build_object(
    'mission', (select jsonb_build_object('country', m.country, 'place', m.place, 'from', m.notified_on, 'to', case when c.closed_at is not null then c.ended_on end) from public.missions m left join public.mission_closings c on c.mission_id = m.id where m.id = p_id),
    'team', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name, 'post', x.post) order by x.no, x.sort, x.name), '[]') from (
      select distinct on (z.id) c.name, z.post, r.no, g.sort from public.rotations r cross join lateral private.trip_told(p_id, r.no) z join public.crew c on c.id = z.id left join public.crew_roles g on g.id = z.post where r.mission_id = p_id order by z.id, r.no) x),
    'events', (select coalesce(jsonb_agg(to_jsonb(e) - 'mission_id' - 'made_by' - 'active' order by e.at, e.made_at), '[]') from public.mission_events e where e.mission_id = p_id and e.active),
    'auto', (select coalesce(jsonb_agg(x.data || jsonb_build_object('at', x.at) order by x.at), '[]') from private.event_auto(p_id, '-infinity', 'infinity') x));
end $$;
do $$ declare f text; begin
  foreach f in array array['public.incident_form(text, integer, jsonb)', 'public.event_book(text)'] loop
    execute format('revoke execute on function %s from public, anon', f); execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
