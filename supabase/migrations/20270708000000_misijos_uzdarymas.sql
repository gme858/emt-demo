-- Misijos uždarymas ir archyvas.
-- Paleidžiama vieną kartą po 20270706000000_pradzios_misijos.sql.
--
-- Taisyklės:
--  * uždaryti galima tik misiją, kurios etapas „Po misijos“ ir kuri nėra misijos serveryje;
--  * uždaro ir vėl atidaro misijos vadovas arba Misijų modulio ar sistemos administratorius; atidarant būtina priežastis;
--  * uždarytos misijos duomenys tik skaitomi: tai užtikrina kiekvienos lentelės užraktas, ne langas;
--  * į archyvą uždaryta misija pereina praėjus 90 dienų nuo pabaigos (nuo etapo „Po misijos“ pradžios), jei iki tol neuždaryta – uždarymo dieną;
--  * archyvas yra tik būsena: niekas neperkeliama ir netrinama, automatinio trynimo nėra;
--  * nerakinama: žurnalai, kas gali matyti misiją ir jos aplankus, taip pat inventorius (siuntos grįžta ir po uždarymo).
-- Naujai lentelei, kurioje yra misijos duomenų, pridėti trigerį „closed_lock“ (žr. failo pabaigą).

-- Atskira lentelė, o ne missions stulpeliai: nuo jų priklauso misijos serverio versija
create table public.mission_closings (
  mission_id text primary key references public.missions(id),
  closed_at timestamptz,                  -- tuščia: misija vėl atidaryta
  ended_on date not null,
  by_name text not null,
  note text not null default '' check (length(note) <= 1000)
);
alter table public.mission_closings enable row level security;
revoke all on public.mission_closings from anon, authenticated;

create function private.is_closed(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.mission_closings where mission_id = p_id and closed_at is not null)
$$;
create function private.can_close(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.boss(p_id) or private.can_set_lead(p_id)
$$;
-- Misijos pabaiga: diena, kai paskutinį kartą pereita į etapą „Po misijos“
create function private.mission_ended(p_id text) returns date language sql stable security definer set search_path = '' as $$
  select coalesce((select (max(at) at time zone 'Europe/Vilnius')::date from public.mission_log where mission_id = p_id and action = 'stage' and detail ->> 'to' = 'po'), private.today())
$$;
create function private.archive_on(p_ended date, p_closed timestamptz) returns date language sql immutable set search_path = '' as $$
  select greatest(p_ended + 90, (p_closed at time zone 'Europe/Vilnius')::date)
$$;
-- Ar misija perduota misijos serveriui. Pačiame serveryje lentelės deze.boxes nėra, ten uždaryti negalima niekada.
create function private.on_base(p_id text) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare r boolean;
begin
  if to_regnamespace('deze') is null then return false; end if;
  if to_regclass('deze.boxes') is null then return true; end if;
  execute 'select exists (select 1 from deze.boxes where mission_id = $1 and state in (''ruosiama'', ''misijoje''))' into r using p_id;
  return r;
end $$;
-- Kas dar nebaigta. Tai tik įspėjimas, uždaryti netrukdo.
create function private.closing_open(p_id text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'patients', (select count(*) from public.clinic_visits where mission_id = p_id and status <> 'isejo'),
    'changes', (select count(*) from public.team_changes where mission_id = p_id and state = 'asked'),
    'tasks', (select count(*) from public.trip_tasks where mission_id = p_id and active and state in ('todo', 'doing')),
    'ships', (select count(*) from public.inv_ships where mission_id = p_id and not closed))
$$;

-- ============ Langui ============
-- Uždarytos misijos, kurias žmogus mato: { misija: { closed_at, ended_on, archive_on, archived } }
create function public.mission_closings(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(c.mission_id, jsonb_build_object('closed_at', c.closed_at, 'ended_on', c.ended_on, 'archive_on', private.archive_on(c.ended_on, c.closed_at),
    'archived', private.today() >= private.archive_on(c.ended_on, c.closed_at))), '{}')
  from public.mission_closings c join public.module_items i on i.id = c.mission_id
  where i.team_id = p_team and c.closed_at is not null and private.item_level(i.id) >= 1
$$;
-- Vienos misijos būsena. Kviečia ir kitų misijos dalių langai, todėl mato ir misijos nariai.
create function public.mission_closing(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.mission_closings; can boolean := private.can_close(p_id); ended date;
begin
  perform private.need(private.item_level(p_id) >= 1 or private.mission_member(p_id, auth.uid())
    or exists (select 1 from public.mission_folders f where f.mission_id = p_id and private.folder_level(f.id) > 0), 'mission_not_found');
  select * into c from public.mission_closings where mission_id = p_id and closed_at is not null;
  ended := coalesce(c.ended_on, private.mission_ended(p_id));
  return jsonb_build_object('closed_at', c.closed_at, 'by', c.by_name, 'note', coalesce(c.note, ''), 'can', can, 'ended_on', ended,
      'archive_on', private.archive_on(ended, coalesce(c.closed_at, now())), 'archived', c.closed_at is not null and private.today() >= private.archive_on(ended, c.closed_at))
    || case when can and c.closed_at is null then jsonb_build_object('at_base', private.on_base(p_id), 'open', private.closing_open(p_id)) else '{}' end;
end $$;

create function public.close_mission(p_id text, p_version integer, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare m public.missions; n text := trim(coalesce(p_note, '')); e date := private.mission_ended(p_id);
begin
  perform private.need(private.can_close(p_id), 'denied');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  perform private.need(m.version = p_version and not private.is_closed(p_id), 'conflict');
  perform private.need(m.stage = 'po', 'not_ended');
  perform private.need(not private.on_base(p_id), 'closing_at_base');
  perform private.need(length(n) <= 1000, 'bad_request');
  insert into public.mission_closings (mission_id, closed_at, ended_on, by_name, note) values (p_id, now(), e, private.name_of(auth.uid()), n)
  on conflict (mission_id) do update set closed_at = excluded.closed_at, ended_on = excluded.ended_on, by_name = excluded.by_name, note = excluded.note;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('closing', jsonb_build_object('what', 'closed', 'ended_on', e, 'note', n, 'open', private.closing_open(p_id))));
end $$;
create function public.reopen_mission(p_id text, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare r text := trim(coalesce(p_reason, ''));
begin
  perform private.need(private.can_close(p_id), 'denied');
  perform private.need(length(r) between 1 and 1000, 'need_reason');
  perform 1 from public.missions where id = p_id for update;
  update public.mission_closings set closed_at = null, by_name = private.name_of(auth.uid()) where mission_id = p_id and closed_at is not null;
  perform private.need(found, 'conflict');
  perform private.mission_log(p_id, 'edited', jsonb_build_object('closing', jsonb_build_object('what', 'reopened', 'note', r)));
end $$;

-- ============ Užraktas ============
create function private.closed_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); m text;
begin
  -- Gilesnis lygis – duomenų bazės pačios atliekami pakeitimai, pvz., pašalinus paskyrą išvaloma nuoroda į ją
  if pg_trigger_depth() = 1 then
    m := case tg_argv[0]
      when 'item_id' then (select mission_id from public.trip_items where id = r ->> 'item_id')
      when 'folder_id' then (select mission_id from public.mission_folders where id = r ->> 'folder_id')
      when 'doc_id' then (select f.mission_id from public.mission_docs d join public.mission_folders f on f.id = d.folder_id where d.id = r ->> 'doc_id')
      else r ->> tg_argv[0] end;
    if private.is_closed(m) then raise exception 'mission_closed'; end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
do $$ declare t text; c text; begin
  for t, c in select * from (values ('module_items', 'id'), ('missions', 'id'), ('trip_packed', 'item_id'), ('mission_docs', 'folder_id'), ('mission_doc_files', 'doc_id')) v
    union all select unnest(array['rotations', 'rotation_answers', 'callouts', 'clinics', 'clinic_staff', 'clinic_visits', 'team_sheets', 'team_picks', 'team_notices', 'team_changes', 'rotation_locks',
      'mission_leads', 'mission_folders', 'trip_legs', 'trip_info', 'trip_bags', 'trip_items', 'trip_tasks']), 'mission_id' loop
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, c);
  end loop;
  -- Uždarytos misijos misijos serveriui perduoti negalima
  if to_regclass('deze.boxes') is not null then
    create trigger closed_lock before insert on deze.boxes for each row execute function private.closed_lock('mission_id');
  end if;
end $$;

revoke execute on function private.is_closed(text), private.can_close(text), private.mission_ended(text), private.archive_on(date, timestamptz), private.on_base(text), private.closing_open(text), private.closed_lock(),
  public.mission_closings(text), public.mission_closing(text), public.close_mission(text, integer, text), public.reopen_mission(text, text) from public, anon, authenticated;
grant execute on function public.mission_closings(text), public.mission_closing(text), public.close_mission(text, integer, text), public.reopen_mission(text, text) to authenticated;
