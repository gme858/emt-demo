-- Pareigos pagal LEMT SOP, komandos sudėtis ir pagalbos pradžios terminas.
-- Paleidžiama vieną kartą po 20261226100000_parengtis.sql.
--
-- Taisyklės:
--  * komanda turi savo standartinę sudėtį, ją keičia Misijų modulio administratorius;
--  * nauja misija ar pratybos gauna jos kopiją, vėliau ją laisvai keičia galintys keisti tą misiją;
--  * žmonių skaičius neribojamas; teisės akto mažiausi skaičiai (team_comp.least) tik rodomi kaip įspėjimas misijose, pratybose – ne;
--  * sudėtis: {"roles": {"gydytojas": 3}, "extra": [{"name": "Stebėtojas", "n": 2}]}.

alter table public.crew_roles add column grp text not null default 'valdymo' check (grp in ('valdymo', 'klinikine', 'logistikos'));
update public.crew_roles set sort = sort + 100;
insert into public.crew_roles (id, sort, medic, grp) values
  ('pavaduotojas', 2, false, 'valdymo'), ('med_vadovas', 3, true, 'valdymo'), ('log_vadovas', 4, false, 'valdymo'), ('saugumas', 6, false, 'valdymo'),
  ('paramedikas', 9, true, 'klinikine'), ('med_logistas', 12, false, 'logistikos');
update public.crew_roles r set sort = x.sort, grp = x.grp
  from (values ('vadovas', 1, 'valdymo'), ('rysiai', 5, 'valdymo'), ('gydytojas', 7, 'klinikine'), ('slaugytojas', 8, 'klinikine'), ('logistas', 10, 'logistikos'), ('wash', 11, 'logistikos')) x(id, sort, grp)
  where r.id = x.id;

create table public.team_comp (
  team_id text primary key references public.teams(id),
  comp jsonb not null,
  least jsonb not null default '{}'
);
-- SOP V2: 24 žmonės; mažiausi skaičiai: SAM įsakymo V-933 aprašo 18 ir 23 punktai
insert into public.team_comp select id,
  '{"roles": {"vadovas": 1, "pavaduotojas": 1, "med_vadovas": 1, "log_vadovas": 1, "rysiai": 1, "saugumas": 1, "gydytojas": 3, "slaugytojas": 6, "paramedikas": 3, "logistas": 2, "wash": 2, "med_logistas": 2}, "extra": []}',
  '{"total": 18, "valdymo": 5, "klinikine": 8, "logistikos": 5}' from public.teams where id = 'lt-emt';

alter table public.missions add column comp jsonb not null default '{"roles": {}, "extra": []}', add column requested_at timestamptz;
update public.missions m set comp = c.comp from public.module_items i join public.team_comp c on c.team_id = i.team_id where i.id = m.id;

create function private.first_comp() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.comp := coalesce((select c.comp from public.module_items i join public.team_comp c on c.team_id = i.team_id where i.id = new.id), new.comp);
  return new;
end $$;
create trigger missions_comp before insert on public.missions for each row execute function private.first_comp();

-- Paliekami tik žinomi laukai ir pareigos, kurių reikia bent vieno žmogaus
create function private.clean_comp(c jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb; e jsonb;
begin
  perform private.need(jsonb_typeof(c -> 'roles') = 'object' and jsonb_typeof(c -> 'extra') = 'array', 'bad_comp');
  perform private.need(jsonb_array_length(c -> 'extra') <= 30
    and not exists (select 1 from jsonb_each_text(c -> 'roles') where value is null or value !~ '^\d{1,3}$' or key not in (select id from public.crew_roles))
    and not exists (select 1 from jsonb_array_elements(c -> 'extra') x where coalesce(x ->> 'n', '') !~ '^\d{1,3}$' or length(trim(coalesce(x ->> 'name', ''))) not between 1 and 60), 'bad_comp');
  select coalesce(jsonb_object_agg(key, value::int), '{}') into r from jsonb_each_text(c -> 'roles') where value::int > 0;
  select coalesce(jsonb_agg(jsonb_build_object('name', trim(x ->> 'name'), 'n', (x ->> 'n')::int) order by o), '[]') into e from jsonb_array_elements(c -> 'extra') with ordinality y(x, o) where (x ->> 'n')::int > 0;
  return jsonb_build_object('roles', r, 'extra', e);
end $$;

-- p_from: sudėtis, kurią žmogus matė; kito žmogaus pakeitimai neperrašomi
create function public.save_mission_comp(p_id text, p_from jsonb, p_comp jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.missions; c jsonb;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  perform private.need(m.comp = p_from, 'conflict');
  c := private.clean_comp(p_comp);
  if c = m.comp then return; end if;
  update public.missions set comp = c where id = p_id;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('comp', jsonb_build_object('from', m.comp, 'to', c)));
end $$;
create function public.save_team_comp(p_team text, p_from jsonb, p_comp jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare o jsonb; c jsonb;
begin
  perform private.need(private.my_level(p_team, 'mis') = 3, 'denied');
  c := private.clean_comp(p_comp);
  insert into public.team_comp (team_id, comp) values (p_team, '{"roles": {}, "extra": []}') on conflict do nothing;
  select comp into o from public.team_comp where team_id = p_team for update;
  perform private.need(o = p_from, 'conflict');
  update public.team_comp set comp = c where team_id = p_team;
end $$;

-- Kada gautas užsienio šalies pagalbos prašymas; nuo jo skaičiuojamos 72 val.
create function public.set_mission_request(p_id text, p_at timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.missions;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  select * into m from public.missions where id = p_id for update;
  perform private.need(m.id is not null, 'mission_not_found');
  if m.requested_at is not distinct from p_at then return; end if;
  update public.missions set requested_at = p_at where id = p_id;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('requested_at', jsonb_build_object('from', m.requested_at, 'to', p_at)));
end $$;

-- ============ Papildytos ankstesnės funkcijos ============
create or replace function public.readiness(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare kom smallint := private.my_level(p_team, 'kom');
begin
  perform private.need(private.my_level(p_team, 'mis') >= 1, 'denied');
  return jsonb_build_object(
    'crew_level', kom,
    'comp', coalesce((select comp from public.team_comp where team_id = p_team), '{"roles": {}, "extra": []}'),
    'roles', (select jsonb_agg(jsonb_build_object('id', r.id, 'medic', r.medic, 'grp', r.grp,
        'all', (select count(*) from public.crew c where c.team_id = p_team and c.active and c.role = r.id),
        'ok', (select count(*) from public.crew c where c.team_id = p_team and c.active and c.role = r.id and private.docs_ok(c))) order by r.sort) from public.crew_roles r),
    'crew', case when kom >= 1 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'active', c.active, 'ok', private.docs_ok(c), 'docs', private.member_docs(c)) order by c.name)
        from public.crew c where c.team_id = p_team), '[]') end,
    'stock', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'area', s.area, 'name', s.name, 'ok', s.ok, 'note', s.note, 'at', s.changed_at, 'by', s.changed_by) order by s.ok, s.name)
        from public.stock_checks s where s.team_id = p_team), '[]'),
    -- apklausos misijų, į kurias dar neišvykta
    'polls', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', i.name, 'kind', m.kind, 'comp', m.comp, 'rotations', private.poll_counts(m.id)) order by m.notified_on desc, m.created_at desc)
        from public.missions m join public.module_items i on i.id = m.id where i.team_id = p_team and m.stage in ('pranesimas', 'mobilizacija') and m.id in (select private.my_items('mis', 1))), '[]'),
    'total', (select count(*) from public.crew where team_id = p_team and active));
end $$;
create or replace function public.mission_poll(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); t text;
begin
  perform private.need(l >= 1 and exists (select 1 from public.missions where id = p_id), 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object(
    'rotations', private.poll_counts(p_id),
    'roles', (select jsonb_agg(id order by sort) from public.crew_roles),
    'groups', (select jsonb_object_agg(id, grp) from public.crew_roles),
    'comp', (select comp from public.missions where id = p_id),
    'least', (select c.least from public.team_comp c join public.missions m on m.id = p_id and m.kind = 'misija' where c.team_id = t),
    'requested', (select requested_at from public.missions where id = p_id),
    'deadline', (select requested_at + interval '72 hours' from public.missions where id = p_id),
    'total', (select count(*) from public.crew where team_id = t and active),
    'demo', to_regclass('public.demo_aplinka') is not null,
    'callouts', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('at', o.sent_at, 'by', o.by_name, 'channels', o.channels, 'message', o.message, 'people', o.people) order by o.id desc) from public.callouts o where o.mission_id = p_id), '[]') end,
    'crew', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'ok', private.docs_ok(c),
        'answers', (select coalesce(jsonb_object_agg(a.no, jsonb_build_object('answer', a.answer, 'channel', a.channel, 'at', a.at)), '{}') from public.rotation_answers a where a.mission_id = p_id and a.crew_id = c.id)) order by r.sort, c.name)
        from public.crew c join public.crew_roles r on r.id = c.role where c.team_id = t and c.active), '[]') end);
end $$;

alter table public.team_comp enable row level security;
revoke all on public.team_comp from anon, authenticated;
revoke execute on function private.first_comp(), private.clean_comp(jsonb), public.save_mission_comp(text, jsonb, jsonb), public.save_team_comp(text, jsonb, jsonb), public.set_mission_request(text, timestamptz) from public, anon, authenticated;
grant execute on function public.save_mission_comp(text, jsonb, jsonb), public.save_team_comp(text, jsonb, jsonb), public.set_mission_request(text, timestamptz) to authenticated;
