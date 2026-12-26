-- „Misijos serveris“, debesies pusė: misija perduodama dėžei ir grąžinama mygtukais. Paleidžiama vieną kartą po debesis-istorija-visa.sql.
-- Mygtukas tik įrašo prašymą (want). Jį įvykdo pati dėžė, kai kitą kartą susisiekia, nes iš interneto prie jos prisijungti negalima.
-- can_ask: dėžė įdiegta su versija, kuri prašymus supranta.
alter table deze.boxes add column can_ask boolean not null default false,
  add column want text check (want in ('perimti', 'grazinti')), add column want_by text, add column want_error text,
  add column left_by text, add column back_by text;

-- Misiją perduoti ir grąžinti gali jos vadovas ir sistemos administratorius
create function deze.may(p_id text) returns boolean language sql stable security definer set search_path = '' as $$
  select private.boss(p_id) or exists (select 1 from public.module_items i where i.id = p_id and i.module = 'mis' and private.is_sys(i.team_id))
$$;

-- p_want: perimti, grazinti arba null (atšaukti)
create function public.base_ask(p_id text, p_want text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes;
begin
  perform private.need(deze.may(p_id), 'denied');
  select * into b from deze.boxes where mission_id = p_id and state in ('ruosiama', 'misijoje') for update;
  perform private.need(b.id is not null and (p_want is null or (p_want = 'perimti' and b.state = 'ruosiama') or (p_want = 'grazinti' and b.state = 'misijoje')), 'box_state');
  perform private.need(b.can_ask, 'box_old');
  update deze.boxes set want = p_want, want_by = case when p_want is not null then private.name_of(auth.uid()) end, want_error = null where id = b.id;
end $$;
-- Dėžė praneša, ko paprašyta joje pačioje arba kodėl nepavyko
create function public.base_note(p_code text, p_gen integer, p_want text, p_by text, p_error text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']);
begin
  perform private.need(b.state = 'ruosiama' or p_gen = b.gen, 'box_replaced');
  perform private.need(p_want is null or p_want in ('perimti', 'grazinti'), 'bad_request');
  update deze.boxes set can_ask = true, seen_at = now(), want = p_want, want_by = left(p_by, 100), want_error = left(p_error, 40) where id = b.id;
end $$;

-- Dėžė žino ir misijos vadovą, kad mygtukai jam veiktų bazėje
create or replace function deze.team_part(b deze.boxes) returns jsonb language sql stable security definer set search_path = '' set timezone = 'UTC' as $$
  select jsonb_build_object('version', deze.version(), 'box', b.id, 'name', b.name, 'mission', b.mission_id, 'patients', b.patients,
    'demo', to_regclass('public.demo_aplinka') is not null,
    'team', (select to_jsonb(x) from public.teams x where x.id = b.team_id),
    'lead', (select to_jsonb(x) from public.mission_leads x where x.mission_id = b.mission_id),
    'comp', (select to_jsonb(x) from public.team_comp x where x.team_id = b.team_id),
    'crew', coalesce((select jsonb_agg(to_jsonb(x) order by x.id) from public.crew x where x.team_id = b.team_id), '[]'),
    'docs', coalesce((select jsonb_agg(to_jsonb(d) order by d.crew_id, d.kind) from public.crew_docs d join public.crew x on x.id = d.crew_id where x.team_id = b.team_id), '[]'),
    'stock', coalesce((select jsonb_agg(to_jsonb(x) order by x.id) from public.stock_checks x where x.team_id = b.team_id), '[]'),
    'templates', coalesce((select jsonb_agg(to_jsonb(x) order by x.version) from public.clinic_templates x where x.team_id = b.team_id), '[]'),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('user', to_jsonb(m) - 'must_change', 'place', to_jsonb(p),
        'rights', coalesce((select jsonb_agg(to_jsonb(r) order by r.module) from public.rights r where r.team_id = b.team_id and r.user_id = m.user_id and r.module in ('mis', 'kom')), '[]'),
        'item', (select to_jsonb(i) from public.item_rights i where i.item_id = b.mission_id and i.user_id = m.user_id)) order by m.username), '[]')
      from public.team_people p join public.members m using (user_id) where p.team_id = b.team_id and p.active
        -- tik tie, kam misijoje yra ką veikti: kandidatai ir kiti komandos žmonės paskyrų dėžėje negauna
        and (p.sys or exists (select 1 from public.rights r where r.team_id = b.team_id and r.user_id = m.user_id and r.module in ('mis', 'kom') and r.level > 0)
          or exists (select 1 from public.item_rights i where i.item_id = b.mission_id and i.user_id = m.user_id and i.level > 0))))
$$;

create or replace function public.base_refresh(p_code text, p_gen integer, p_version text, p_check text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); p jsonb; c text;
begin
  perform private.need(p_version = deze.version(), 'other_version');
  perform private.need(b.state = 'ruosiama' or p_gen = b.gen, 'box_replaced');
  p := case when b.state = 'ruosiama' then deze.package(b) else deze.team_part(b) end; c := md5(p::text);
  update deze.boxes set seen_at = now(), fresh_at = case when c = p_check then now() else fresh_at end where id = b.id;
  return case when c = p_check then '{}' else p end || jsonb_build_object('check', c, 'state', b.state, 'same', c is not distinct from p_check, 'want', b.want, 'want_by', b.want_by);
end $$;

create or replace function public.base_start(p_code text, p_check text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); n text;
begin
  if b.state = 'misijoje' then return; end if;   -- pakartota užklausa, kai pirmas atsakymas pasimetė
  -- palaukiama jau pradėtų pakeitimų, o nauji sulauks šios funkcijos pabaigos ir bus sustabdyti
  for n in select name from deze.tables order by sort loop execute format('lock table public.%I in share row exclusive mode', n); end loop;
  perform private.need(md5(deze.package(b)::text) = p_check, 'changed');
  update deze.boxes set state = 'misijoje', left_at = now(), seen_at = now(), fresh_at = now(), waiting = 0,
    left_by = case when want = 'perimti' then want_by end, want = null, want_by = null, want_error = null where id = b.id;
end $$;

create or replace function public.base_finish(p_code text, p_sums jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['misijoje', 'grizo']);
begin
  if b.state = 'grizo' then return; end if;
  perform private.need(deze.sums(b.mission_id, b.patients) = p_sums, 'not_same');
  update deze.boxes set state = 'grizo', back_at = now(), seen_at = now(), waiting = 0,
    back_by = case when want = 'grazinti' then want_by end, want = null, want_by = null, want_error = null where id = b.id;
end $$;

create or replace function public.base_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare b deze.boxes;
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  select * into b from deze.boxes where mission_id = p_id and state <> 'prarasta' order by id desc limit 1;
  return case when b.id is not null then jsonb_build_object('name', b.name, 'state', b.state, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'now', now(), 'back_at', b.back_at, 'waiting', b.waiting, 'patients', b.patients, 'counts', b.counts,
    'mission', (select i.name from public.module_items i where i.id = p_id), 'may', deze.may(p_id), 'can_ask', b.can_ask, 'want', b.want, 'want_by', b.want_by, 'want_error', b.want_error) end;
end $$;

create or replace function public.base_boxes(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return jsonb_build_object('now', now(),
    'boxes', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'mission', b.mission_id, 'mission_name', i.name, 'state', b.state, 'spare', b.gen > 1, 'made_at', b.made_at, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'back_at', b.back_at,
        'waiting', b.waiting, 'can_ask', b.can_ask, 'want', b.want, 'want_by', b.want_by, 'want_error', b.want_error, 'left_by', b.left_by, 'back_by', b.back_by, 'patients', (select sum((x ->> 'all')::int) from jsonb_array_elements(b.counts) x)) order by array_position(array['misijoje', 'ruosiama', 'grizo', 'prarasta'], b.state), b.id desc)
      from deze.boxes b join public.module_items i on i.id = b.mission_id where b.team_id = p_team), '[]'),
    'missions', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'name', i.name) order by i.name) from public.module_items i join public.missions m on m.id = i.id
      where i.team_id = p_team and not exists (select 1 from deze.boxes b where b.mission_id = i.id and b.state in ('ruosiama', 'misijoje'))), '[]'));
end $$;

revoke execute on function deze.may(text), deze.team_part(deze.boxes) from public, anon, authenticated;
revoke execute on function public.base_ask(text, text), public.base_note(text, integer, text, text, text) from public, anon, authenticated;
grant execute on function public.base_ask(text, text) to authenticated;
grant execute on function public.base_note(text, integer, text, text, text) to anon;
