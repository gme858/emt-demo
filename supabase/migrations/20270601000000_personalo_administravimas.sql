-- Personalo administravimas: visiems nariams ir kandidatams bendros dokumentų taisyklės, nauji komandos dokumentai, data, nuo kurios dokumentas būtinas.
-- Paleidžiama vieną kartą po 20270502000000_pradzios_misija.sql.
--
-- Taisyklės:
--  * bendrieji dokumentai lieka doc_kinds; doc_rules – kuo komandos taisyklė skiriasi. Komandos pačios pridėtas dokumentas turi doc_kinds.team_id ir kitoms komandoms nematomas;
--  * iki from_on dokumento trūkumas tik primenamas (būsena „laukiama“), vykti netrukdo;
--  * nebereikalaujamo dokumento įrašai ir kopijos lieka, jį galima grąžinti;
--  * ar dokumentas laikomas sveikatos dokumentu, vėliau nekeičiama: nuo to priklauso, kas atidaro jau įkeltas kopijas.

alter table public.doc_kinds add column name text not null default '' check (length(name) <= 120), add column from_on date, add column team_id text references public.teams(id);
create index doc_kinds_team on public.doc_kinds (team_id);
create table public.doc_rules (
  team_id text not null references public.teams(id),
  kind text not null references public.doc_kinds(id),
  active boolean not null default true,
  medic boolean not null, travel boolean not null, optional boolean not null, dated boolean not null, yearly boolean not null,
  warn_months smallint not null check (warn_months between 0 and 24),
  from_on date,
  version integer not null default 1,
  primary key (team_id, kind),
  check (not (travel and optional) and not (dated and yearly))
);
create index doc_rules_kind on public.doc_rules (kind);
alter table public.doc_rules enable row level security;
revoke all on public.doc_rules from public, anon, authenticated;

-- Komandos dokumentai su jos taisyklėmis; p_all – ir nebereikalaujami
create function private.team_kinds(t text, p_all boolean default false) returns setof public.doc_kinds language sql stable security definer set search_path = '' as $$
  select k.id, k.sort, coalesce(r.medic, k.medic), coalesce(r.yearly, k.yearly), k.least_months, coalesce(r.warn_months, k.warn_months), coalesce(r.travel, k.travel), coalesce(r.dated, k.dated),
    coalesce(r.optional, k.optional), k.health, k.filed, k.name, r.from_on, k.team_id
  from public.doc_kinds k left join public.doc_rules r on r.kind = k.id and r.team_id = t
  where (k.team_id is null or k.team_id = t) and (p_all or coalesce(r.active, true))
$$;
create function private.kind_names(t text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(id, name), '{}') from public.doc_kinds where team_id = t
$$;
create or replace function private.member_docs(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', k.id, 'name', k.name, 'from', k.from_on, 'until', d.valid_until, 'checked', d.checked_on, 'by', d.checked_by, 'travel', k.travel and q.due, 'dated', k.dated, 'yearly', k.yearly,
    'state', case when q.due or q.state in ('gerai', 'baigiasi', 'neturi') then q.state else 'laukiama' end) order by k.sort), '[]')
  from private.team_kinds(c.team_id) k join public.crew_roles r on r.id = c.role left join public.crew_docs d on d.crew_id = c.id and d.kind = k.id
  cross join lateral (select private.doc_state(d.valid_until, d.checked_on, private.today(), k) state, coalesce(k.from_on <= private.today(), true) due) q
  where r.medic or not k.medic
$$;
-- Atrankos nustatymai keičiami dviejose vietose, todėl užraktas tas pats kaip save_selection
create function public.crew_setup(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb := private.sel_setup(p_team); a boolean := private.my_level(p_team, 'atr') >= 1;
begin
  perform private.need(private.my_level(p_team, 'kom') >= 3, 'denied');
  return jsonb_build_object('atr', private.my_level(p_team, 'atr'), 'medics', (select jsonb_agg(id) from public.crew_roles where medic),
    'docs', (select jsonb_agg(jsonb_build_object('id', k.id, 'own', k.team_id is not null, 'name', k.name, 'medic', k.medic, 'travel', k.travel, 'optional', k.optional, 'dated', k.dated, 'yearly', k.yearly, 'least', k.least_months, 'warn', k.warn_months,
        'health', k.health, 'from', k.from_on, 'active', coalesce(r.active, true), 'version', coalesce(r.version, 0),
        'stage', case when a then (select e ->> 'stage' from jsonb_array_elements(s -> 'docs') e where e ->> 'kind' = k.id) end) order by k.sort)
      from private.team_kinds(p_team, true) k left join public.doc_rules r on r.team_id = p_team and r.kind = k.id),
    'stages', case when a then (select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', e ->> 'name') order by n) from jsonb_array_elements(s -> 'stages') with ordinality x(e, n)) else '[]' end,
    -- tik kandidatų dokumentai, į nario kortelę neperkeliami
    'only', case when a then (select coalesce(jsonb_agg(jsonb_build_object('name', e ->> 'name', 'must', e -> 'must', 'from', e ->> 'from', 'stage', e ->> 'stage') order by n), '[]') from jsonb_array_elements(s -> 'docs') with ordinality x(e, n) where e ->> 'kind' is null) else '[]' end);
end $$;
-- p: name (tik komandos dokumentui), need (travel, must, optional), valid (date, free, year), medic, health (tik naujam), warn, from, active, stage (kuriame etape prašyti iš kandidatų; null – neprašyti)
create function public.save_doc_rule(p_team text, p_kind text, p_version integer, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare k public.doc_kinds; r public.doc_rules; i text := p_kind; n text := trim(coalesce(p ->> 'name', '')); need text := p ->> 'need'; valid text := p ->> 'valid'; f date; s jsonb; e jsonb; st text := p ->> 'stage';
begin
  perform private.need(private.my_level(p_team, 'kom') >= 3, 'denied');
  perform private.need(need in ('travel', 'must', 'optional') and valid in ('date', 'free', 'year') and jsonb_typeof(p -> 'medic') = 'boolean' and jsonb_typeof(p -> 'active') = 'boolean'
    and coalesce(p ->> 'warn', '') ~ '^[0-9]{1,2}$' and (p ->> 'warn')::int <= 24, 'bad_request');
  begin f := nullif(p ->> 'from', '')::date; exception when others then raise exception 'bad_from'; end;
  perform private.need(f is null or f between date '2020-01-01' and private.today() + 3660, 'bad_from');
  if need = 'optional' then f := null; end if;
  perform pg_advisory_xact_lock(859);
  if i is null then
    perform private.need(length(n) between 1 and 120, 'need_title');
    perform private.need((select count(*) < 60 from public.doc_kinds where team_id = p_team), 'many_docs');
    perform private.need(not exists (select 1 from public.doc_kinds where team_id = p_team and lower(name) = lower(n)), 'same_doc');
    -- sort bendras visoms komandoms ir nesikartoja
    lock table public.doc_kinds in share row exclusive mode;
    insert into public.doc_kinds (id, sort, health, name, team_id) values ('k' || replace(gen_random_uuid()::text, '-', ''), (select max(sort) + 1 from public.doc_kinds), coalesce((p ->> 'health')::boolean, false), n, p_team) returning * into k;
    i := k.id;
  else
    select * into k from public.doc_kinds where id = i and (team_id is null or team_id = p_team) for update;
    perform private.need(k.id is not null, 'bad_request');
    if k.team_id is not null then
      perform private.need(length(n) between 1 and 120, 'need_title');
      perform private.need(not exists (select 1 from public.doc_kinds where team_id = p_team and id <> i and lower(name) = lower(n)), 'same_doc');
      update public.doc_kinds set name = n where id = i;
    end if;
  end if;
  select * into r from public.doc_rules where team_id = p_team and kind = i;
  perform private.need(coalesce(r.version, 0) = coalesce(p_version, 0), 'conflict');
  insert into public.doc_rules (team_id, kind, active, medic, travel, optional, dated, yearly, warn_months, from_on)
    values (p_team, i, (p ->> 'active')::boolean, (p ->> 'medic')::boolean, need = 'travel', need = 'optional', valid = 'date', valid = 'year', (p ->> 'warn')::int, f)
  on conflict (team_id, kind) do update set active = excluded.active, medic = excluded.medic, travel = excluded.travel, optional = excluded.optional, dated = excluded.dated, yearly = excluded.yearly,
    warn_months = excluded.warn_months, from_on = excluded.from_on, version = doc_rules.version + 1;
  -- Kandidatų sąrašas: dokumentas pridedamas į pasirinktą etapą; jau esančio keičiama data, o komandos dokumento – ir kitos taisyklės. Iš ten pašalinama tik Atrankos nustatymuose, nes kartu dingsta kopijos.
  if private.my_level(p_team, 'atr') = 3 then
    s := private.sel_setup(p_team);
    select x into e from jsonb_array_elements(s -> 'docs') x where x ->> 'kind' = i;
    if e is not null then
      e := (e - 'from') || case when f is null then '{}' else jsonb_build_object('from', f) end
        || case when k.team_id is null then '{}' else jsonb_build_object('name', n, 'must', need <> 'optional', 'dated', valid = 'date', 'medic', p -> 'medic') end;
      s := jsonb_set(s, '{docs}', (select jsonb_agg(case when x ->> 'kind' = i then e else x end order by o) from jsonb_array_elements(s -> 'docs') with ordinality z(x, o)));
    elsif st is not null and (p ->> 'active')::boolean then
      perform private.need(private.stage_no(s, st) is not null, 'bad_request');
      perform private.need(n <> '', 'need_title');
      s := jsonb_set(s, '{docs}', (s -> 'docs') || jsonb_build_array(jsonb_build_object('id', i, 'name', n, 'note', '', 'stage', st, 'type', 'file', 'kind', i, 'must', need <> 'optional', 'dated', valid = 'date', 'medic', p -> 'medic')
        || case when f is null then '{}' else jsonb_build_object('from', f) end));
    end if;
    if s is distinct from private.sel_setup(p_team) then
      insert into public.selection_setup values (p_team, private.clean_setup(s)) on conflict (team_id) do update set data = excluded.data;
      perform private.log(p_team, auth.uid(), null, 'selection_setup', 'atr', '{}', '');
    end if;
  else perform private.need(st is null, 'denied');
  end if;
  perform private.log(p_team, auth.uid(), null, 'crew_setup', 'kom', '{}', '');
  return i;
end $$;

-- ============ Esamos funkcijos: komandos taisyklės vietoje bendrųjų, dokumento pavadinimas ir data ============
create or replace function public.crew_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'kom');
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles),
    'kind_names', private.kind_names(p_team), 'crew', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'active', c.active, 'ok', private.docs_ok(c), 'docs', private.member_docs(c)) order by c.name)
      from public.crew c where c.team_id = p_team), '[]'));
end $$;

create or replace function public.check_doc(p_member text, p_kind text, p_until date) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  select * into c from public.crew where id = p_member;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.need(exists (select 1 from private.team_kinds(c.team_id) where id = p_kind), 'bad_request');
  insert into public.crew_docs values (p_member, p_kind, p_until, private.today(), private.name_of(auth.uid()))
  on conflict (crew_id, kind) do update set valid_until = excluded.valid_until, checked_on = excluded.checked_on, checked_by = excluded.checked_by;
end $$;

create or replace function public.add_crew_file(p_id text, p_kind text, p_title text, p_name text, p_data text) returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.crew; f public.crew_files; b bytea; mime text; n text := case when p_kind is null then trim(coalesce(p_title, '')) else '' end;
begin
  -- Eilutė užrakinama, kad vienu metu įkeliant nebūtų viršytas failų skaičius
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.need(p_kind is null or exists (select 1 from private.team_kinds(c.team_id) where id = p_kind and filed), 'bad_request');
  perform private.need(p_kind is not null or length(n) between 1 and 120, 'need_title');
  perform private.need((select count(*) < 40 from public.crew_files where crew_id = p_id), 'many_files');
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880 + 37, 'big_file');
  mime := private.sealed_type(b);
  perform private.need(mime is not null, 'bad_file');
  insert into public.crew_files (crew_id, kind, title, name, type, data, by_name) values (p_id, p_kind, n, left(coalesce(p_name, ''), 200), mime, b, private.name_of(auth.uid())) returning * into f;
  perform private.file_log(f, 'file');
  return f.id;
end $$;

create or replace function public.selection_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'atr'); s jsonb := private.sel_setup(p_team);
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'setup', s, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles), 'medics', (select jsonb_agg(id) from public.crew_roles where medic),
    'kinds', (select jsonb_agg(id order by sort) from private.team_kinds(p_team)), 'kind_names', private.kind_names(p_team),
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'status', c.status, 'invite', private.invite_state(c), 'created', c.created_at, 'form', private.form_state(c, s),
        'docs', (select jsonb_build_object('all', count(*), 'ok', count(*) filter (where d ->> 'status' = 'ok'), 'sent', count(*) filter (where d ->> 'status' = 'sent'))
                 from jsonb_array_elements(private.sel_docs(c, s, false)) d where (d ->> 'must')::boolean or d ->> 'status' <> 'none')) order by c.name)
      from public.candidates c where c.team_id = p_team), '[]'));
end $$;

create or replace function private.sel_docs(c candidates, s jsonb, all_stages boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(e || jsonb_build_object('status', coalesce(d.status, 'none'), 'version', coalesce(d.version, 0), 'answer', coalesce(d.answer, ''), 'until', d.valid_until,
      'comment', coalesce(d.comment, ''), 'file', d.file is not null, 'must', (e ->> 'must')::boolean and coalesce((e ->> 'from')::date <= private.today(), true), 'file_name', coalesce(d.file_name, ''), 'sent_at', d.sent_at, 'checked', d.checked_on, 'by', coalesce(d.checked_by, '')) order by o), '[]')
  from jsonb_array_elements(s -> 'docs') with ordinality x(e, o)
  left join public.candidate_docs d on d.candidate_id = c.id and d.doc = e ->> 'id'
  where (not (e ->> 'medic')::boolean or exists (select 1 from public.crew_roles r where r.id = c.role and r.medic))
    and (all_stages or private.stage_no(s, e ->> 'stage') <= private.stage_no(s, c.stage))
$$;

create or replace function private.clean_setup(d jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb; o jsonb;
begin
  perform private.need(jsonb_typeof(d -> 'stages') = 'array' and jsonb_typeof(d -> 'docs') = 'array' and jsonb_typeof(d -> 'keep') = 'boolean', 'bad_request');
  perform private.need(jsonb_array_length(d -> 'stages') between 1 and 20 and jsonb_array_length(d -> 'docs') <= 60, 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(d -> 'stages') e where coalesce(e ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$'
    or length(trim(coalesce(e ->> 'name', ''))) not between 1 and 80 or length(coalesce(e ->> 'info', '')) > 1000), 'bad_setup');
  perform private.need((select count(distinct e ->> 'id') = count(*) from jsonb_array_elements(d -> 'stages') e), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(d -> 'docs') e where coalesce(e ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$'
    or length(trim(coalesce(e ->> 'name', ''))) not between 1 and 120 or length(coalesce(e ->> 'note', '')) > 500), 'bad_setup');
  perform private.need(not exists (select 1 from jsonb_array_elements(d -> 'docs') e where coalesce(e ->> 'type', '') not in ('file', 'text')
    or private.stage_no(d, e ->> 'stage') is null or (e ->> 'kind' is not null and not exists (select 1 from public.doc_kinds where id = e ->> 'kind'))
    or coalesce(e ->> 'from', '2027-01-01') !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' or jsonb_typeof(e -> 'must') is distinct from 'boolean' or jsonb_typeof(e -> 'dated') is distinct from 'boolean' or jsonb_typeof(e -> 'medic') is distinct from 'boolean'), 'bad_request');
  perform private.need((select count(distinct e ->> 'id') = count(*) and count(distinct e ->> 'kind') = count(e ->> 'kind') from jsonb_array_elements(d -> 'docs') e), 'bad_kind');
  select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'info', trim(coalesce(e ->> 'info', ''))) order by n) into s from jsonb_array_elements(d -> 'stages') with ordinality x(e, n);
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'note', trim(coalesce(e ->> 'note', '')), 'stage', e ->> 'stage', 'type', e ->> 'type', 'kind', e ->> 'kind',
    'must', e -> 'must', 'dated', e -> 'dated', 'medic', e -> 'medic')
    || case when e ->> 'from' is null then '{}' else jsonb_build_object('from', (e ->> 'from')::date) end order by n), '[]') into o from jsonb_array_elements(d -> 'docs') with ordinality x(e, n);
  perform private.need(d ->> 'form_stage' is null or private.stage_no(d, d ->> 'form_stage') is not null, 'bad_request');
  return jsonb_build_object('keep', d -> 'keep', 'stages', s, 'docs', o, 'form_stage', d ->> 'form_stage', 'form', private.clean_form(d -> 'form'));
end $$;

create or replace function public.trip_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); m public.missions; t text;
begin
  select * into m from public.missions where id = p_id;
  perform private.need(l >= 1 and m.id is not null, 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object('level', l, 'name', (select name from public.module_items where id = p_id), 'team', (select name from public.teams where id = t), 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'today', private.today(),
    'groups', (select jsonb_object_agg(id, grp) from public.crew_roles),
    'first_patient', (select min(arrived_at) from public.clinic_visits where mission_id = p_id),
    -- krovinys: tik svoris ir dėžių skaičius, turinys lieka Inventoriuje
    'ships', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'boxes', q.n, 'kg', q.kg, 'full', q.full_kg, 'checked', q.checked) order by s.created_at) from public.inv_ships s
      cross join lateral (select count(*) n, coalesce(sum(private.box_weight(b)), 0) kg, count(*) = count(private.box_weight(b)) full_kg, count(b.checked_at) checked from public.inv_ship_boxes x join public.inv_boxes b on b.id = x.box_id where x.ship_id = s.id and x.is_in) q
      where s.mission_id = p_id), '[]'),
    'rotations', (select jsonb_agg(jsonb_build_object('no', r.no, 'from', r.starts_on, 'to', r.ends_on, 'status', coalesce((select status from public.team_sheets where mission_id = p_id and no = r.no), 'draft'),
        'n', (select count(*) from private.trip_people(p_id, r.no)),
        'bags', (select jsonb_build_object('n', count(*), 'kg', coalesce(sum(b.weight), 0), 'hold', coalesce(sum(b.weight) filter (where b.hold), 0), 'unweighed', count(*) filter (where b.weight is null), 'people', count(distinct b.crew_id))
          from public.trip_bags b join private.trip_people(p_id, r.no) z on z.id = b.crew_id where b.mission_id = p_id and b.no = r.no and b.active),
        'info', (select jsonb_build_object('text', i.info, 'limit', i.bag_limit, 'version', i.version) from public.trip_info i where i.mission_id = p_id and i.no = r.no),
        'legs', coalesce((select jsonb_agg(case when l >= 2 then to_jsonb(g) else to_jsonb(g) - 'skip' end - 'mission_id' - 'no' || jsonb_build_object('n', (select count(*) from private.trip_people(p_id, r.no) z where z.id <> all (g.skip))) order by coalesce(g.left_at, g.depart_at) nulls last, g.arrive_at nulls last, g.id)
          from public.trip_legs g where g.mission_id = p_id and g.no = r.no), '[]'),
        'items', coalesce((select jsonb_agg(to_jsonb(i) - 'mission_id' - 'no' - 'sort' order by i.sort) from public.trip_items i where i.mission_id = p_id and i.no = r.no and i.active), '[]'),
        'tasks', coalesce((select jsonb_agg(case when l >= 2 then to_jsonb(k) else to_jsonb(k) - 'owner_id' - 'by_name' end - 'mission_id' - 'no' - 'sort' || case when l >= 2 then jsonb_build_object('owner', (select name from public.crew where id = k.owner_id)) else '{}' end order by k.sort)
          from public.trip_tasks k where k.mission_id = p_id and k.no = r.no and k.active), '[]'))
      || case when l < 2 then '{}' else jsonb_build_object('people', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'post', z.post, 'ok', private.docs_ok(c),
          'docs', (select coalesce(jsonb_agg(jsonb_build_object('kind', d ->> 'kind', 'name', d ->> 'name', 'from', d ->> 'from', 'state', d ->> 'state', 'until', d ->> 'until', 'travel', d -> 'travel')), '[]') from jsonb_array_elements(private.member_docs(c)) d),
          'bags', coalesce((select jsonb_agg(to_jsonb(b) - 'mission_id' - 'no' - 'crew_id' - 'active' order by b.at, b.id) from public.trip_bags b where b.mission_id = p_id and b.no = r.no and b.crew_id = c.id and b.active), '[]'),
          'packed', coalesce((select jsonb_agg(p.item_id) from public.trip_packed p join public.trip_items i on i.id = p.item_id where p.crew_id = c.id and p.has and i.active and i.mission_id = p_id and i.no = r.no), '[]')) order by c.name)
        from private.trip_people(p_id, r.no) z join public.crew c on c.id = z.id), '[]')) end order by r.no)
      from public.rotations r where r.mission_id = p_id));
end $$;

create or replace function private.home_mine(c crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('all', count(*), 'bad', count(*) filter (where d ->> 'state' not in ('gerai', 'baigiasi', 'neturi', 'laukiama')), 'soon', count(*) filter (where d ->> 'state' in ('baigiasi', 'laukiama')),
    'ok', private.docs_ok(c), 'kinds', coalesce(jsonb_agg(coalesce(nullif(d ->> 'name', ''), d ->> 'kind')) filter (where d ->> 'state' not in ('gerai', 'neturi')), '[]'),
    'polls', (select count(distinct o.mission_id) from public.callouts o join public.missions m on m.id = o.mission_id join public.module_items i on i.id = m.id
      where i.team_id = c.team_id and m.stage in ('pranesimas', 'mobilizacija') and not exists (select 1 from public.rotation_answers a where a.mission_id = o.mission_id and a.crew_id = c.id)))
  from jsonb_array_elements(private.member_docs(c)) d
$$;

revoke execute on function private.team_kinds(text, boolean), private.kind_names(text), public.crew_setup(text), public.save_doc_rule(text, text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.crew_setup(text), public.save_doc_rule(text, text, integer, jsonb) to authenticated;
