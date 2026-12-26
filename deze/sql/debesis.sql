-- „LEMTis dėžė“, debesies pusė. Paleidžiama vieną kartą po bendra.sql.
create table deze.boxes (
  id integer generated always as identity primary key,
  name text not null check (length(trim(name)) between 1 and 60),
  team_id text not null references public.teams(id),
  mission_id text not null references public.missions(id),
  code_hash text not null unique,               -- pačios dėžės raktas nesaugomas
  patients boolean not null default false,      -- ar į debesį keliauja pacientų kortelės
  state text not null default 'ruosiama' check (state in ('ruosiama', 'misijoje', 'grizo', 'prarasta')),
  made_at timestamptz not null default now(), made_by text not null,
  gen integer not null default 1,               -- kelinta dėžė: atsarginei perėmus darbą, senosios siuntiniai nebepriimami
  left_at timestamptz, seen_at timestamptz, back_at timestamptz,
  fresh_at timestamptz,                         -- kada dėžė paskutinį kartą turėjo naujausius debesies duomenis
  waiting integer,                              -- kiek pakeitimų dėžėje dar laukė siuntimo
  counts jsonb not null default '[]'            -- pacientų skaičiai pagal dieną, be asmens duomenų
);
create unique index boxes_one on deze.boxes (mission_id) where state in ('ruosiama', 'misijoje');
-- Kurie dėžės pakeitimai jau gauti: pakartoti praleidžiami, o iš kopijos atkurta dėžė sužino, ko jai trūksta
create table deze.received (box integer not null references deze.boxes(id), seq bigint not null, tbl text not null, key jsonb not null, primary key (box, seq));
alter table deze.boxes enable row level security;
alter table deze.received enable row level security;

-- ============ Kol dėžė misijoje, debesyje misija tik skaitoma ============
create function deze.cloud_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); s text := tg_argv[0];
begin
  if coalesce(current_setting('deze.apply', true), '') <> 'on' and exists (select 1 from deze.boxes b where b.state = 'misijoje'
      and b.mission_id = r ->> s) then raise exception 'mission_at_base'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
do $$ declare t deze.tables; begin
  for t in select * from deze.tables loop
    execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t.name, t.scope);
  end loop;
end $$;

create function deze.box(p_code text, p_states text[]) returns deze.boxes language plpgsql security definer set search_path = '' as $$
declare b deze.boxes;
begin
  select * into b from deze.boxes where code_hash = encode(sha256(convert_to(coalesce(p_code, ''), 'UTF8')), 'hex') for update;
  if b.id is null then raise exception 'bad_box'; end if;
  if b.state <> all(p_states) then raise exception 'box_%', b.state; end if;
  return b;
end $$;

-- ============ Administratorius ============
-- Grąžina dėžės raktą. Jis parodomas vieną kartą ir įvedamas dėžėje.
create function public.base_prepare(p_id text, p_name text, p_patients boolean default false) returns text language plpgsql security definer set search_path = '' as $$
declare t text; code text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  select team_id into t from public.module_items where id = p_id and module = 'mis';
  perform private.need(t is not null and private.is_sys(t), 'denied');
  -- Pacientų duomenų siuntimui reikia įstaigos sprendimo. Kol jo nėra, leidžiama tik DEMO aplinkoje.
  perform private.need(not p_patients or to_regclass('public.demo_aplinka') is not null, 'only_demo');
  perform private.need(length(trim(coalesce(p_name, ''))) between 1 and 60, 'bad_name');
  perform private.need(not exists (select 1 from deze.boxes where mission_id = p_id and state = 'misijoje'), 'mission_at_base');
  -- kortelės laukai dėžėje nekuriami, todėl turi būti iš anksto, net jei klinika bus atidaryta tik bazėje
  if not exists (select 1 from public.clinic_templates where team_id = t) then insert into public.clinic_templates (team_id, version, fields, by_name) values (t, 1, private.clinic_first(), private.name_of(auth.uid())); end if;
  update deze.boxes set state = 'prarasta', back_at = now() where mission_id = p_id and state = 'ruosiama';
  insert into deze.boxes (name, team_id, mission_id, code_hash, patients, made_by) values (trim(p_name), t, p_id, encode(sha256(convert_to(code, 'UTF8')), 'hex'), p_patients, private.name_of(auth.uid()));
  perform private.mission_log(p_id, 'base_prepared', jsonb_build_object('box', trim(p_name)));
  return code;
end $$;
-- Dėžė dingo ar sudegė: jos raktas nustoja galioti, misija vėl keičiama debesyje. Neišsiųsti įrašai lieka tik dėžės kopijose.
create function public.base_lost(p_id text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes;
begin
  select * into b from deze.boxes where mission_id = p_id and state in ('ruosiama', 'misijoje') for update;
  perform private.need(b.id is not null and private.is_sys(b.team_id), 'denied');
  update deze.boxes set state = 'prarasta', back_at = now() where id = b.id;
  perform private.mission_log(p_id, 'base_lost', jsonb_build_object('box', b.name, 'waiting', b.waiting));
end $$;
-- Ką mato Lietuva: ar dėžė misijoje, kada paskutinį kartą atsiliepė, kiek pacientų
create function public.base_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare b deze.boxes;
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  select * into b from deze.boxes where mission_id = p_id and state <> 'prarasta' order by id desc limit 1;
  return case when b.id is not null then jsonb_build_object('name', b.name, 'state', b.state, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'now', now(), 'back_at', b.back_at, 'waiting', b.waiting, 'patients', b.patients, 'counts', b.counts) end;
end $$;

-- Administravimo langui: visos komandos dėžės ir misijos, kurias dar galima perduoti
create function public.base_boxes(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return jsonb_build_object('now', now(),
    'boxes', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'mission', b.mission_id, 'mission_name', i.name, 'state', b.state, 'spare', b.gen > 1, 'made_at', b.made_at, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'back_at', b.back_at,
        'waiting', b.waiting, 'patients', (select sum((x ->> 'all')::int) from jsonb_array_elements(b.counts) x)) order by array_position(array['misijoje', 'ruosiama', 'grizo', 'prarasta'], b.state), b.id desc)
      from deze.boxes b join public.module_items i on i.id = b.mission_id where b.team_id = p_team), '[]'),
    'missions', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'name', i.name) order by i.name) from public.module_items i join public.missions m on m.id = i.id
      where i.team_id = p_team and not exists (select 1 from deze.boxes b where b.mission_id = i.id and b.state in ('ruosiama', 'misijoje'))), '[]'));
end $$;

-- ============ Dėžė (atpažįstama pagal raktą) ============
-- Tai, kas visada tvarkoma debesyje: komanda, paskyros ir teisės, nariai ir jų dokumentų galiojimas, kortelės laukai.
-- Slaptažodžiai ir narių kortelės (kontaktai, sveikata) nekeliauja.
create function deze.team_part(b deze.boxes) returns jsonb language sql stable security definer set search_path = '' set timezone = 'UTC' as $$
  select jsonb_build_object('version', deze.version(), 'box', b.id, 'name', b.name, 'mission', b.mission_id, 'patients', b.patients,
    'demo', to_regclass('public.demo_aplinka') is not null,
    'team', (select to_jsonb(x) from public.teams x where x.id = b.team_id),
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
-- Kol misija dar debesyje, kartu keliauja ir ji pati
create function deze.package(b deze.boxes) returns jsonb language plpgsql stable security definer set search_path = '' set timezone = 'UTC' as $$
declare t deze.tables; rows jsonb; data jsonb := '[]';
begin
  for t in select * from deze.tables where b.patients or not patient order by sort loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x) order by to_jsonb(x)::text), ''[]'') from public.%I x where x.%I = $1', t.name, t.scope)
      into rows using b.mission_id;
    data := data || jsonb_build_object('table', t.name, 'rows', rows);
  end loop;
  return deze.team_part(b) || jsonb_build_object('data', data);
end $$;
-- Dėžė klausia kas minutę: p_check – ką ji jau turi. Jei niekas nepasikeitė, atsakymas trumpas.
-- Ruošiama dėžė gauna viską, misijoje esanti – tik tai, kas tvarkoma debesyje.
create function public.base_refresh(p_code text, p_gen integer, p_version text, p_check text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); p jsonb; c text;
begin
  perform private.need(p_version = deze.version(), 'other_version');
  perform private.need(b.state = 'ruosiama' or p_gen = b.gen, 'box_replaced');
  p := case when b.state = 'ruosiama' then deze.package(b) else deze.team_part(b) end; c := md5(p::text);
  update deze.boxes set seen_at = now(), fresh_at = case when c = p_check then now() else fresh_at end where id = b.id;
  return case when c = p_check then '{}' else p end || jsonb_build_object('check', c, 'state', b.state, 'same', c is not distinct from p_check);
end $$;
-- Dėžė viską įsirašė. Jei debesyje per tą laiką kas nors pasikeitė, paketą reikia paimti iš naujo.
create function public.base_start(p_code text, p_check text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); n text;
begin
  if b.state = 'misijoje' then return; end if;   -- pakartota užklausa, kai pirmas atsakymas pasimetė
  -- palaukiama jau pradėtų pakeitimų, o nauji sulauks šios funkcijos pabaigos ir bus sustabdyti
  for n in select name from deze.tables order by sort loop execute format('lock table public.%I in share row exclusive mode', n); end loop;
  perform private.need(md5(deze.package(b)::text) = p_check, 'changed');
  update deze.boxes set state = 'misijoje', left_at = now(), seen_at = now(), fresh_at = now(), waiting = 0 where id = b.id;
end $$;

-- Pakeitimai iš dėžės. Tą patį siuntinį galima gauti kelis kartus: jau priimti įrašai praleidžiami.
create function public.base_receive(p_code text, p_gen integer, p_version text, p_changes jsonb, p_waiting integer, p_counts jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['misijoje']); c record; t deze.tables;
begin
  perform private.need(p_gen = b.gen, 'box_replaced');
  perform private.need(p_version = deze.version(), 'other_version');
  perform private.need(jsonb_typeof(p_changes) = 'array' and jsonb_array_length(p_changes) <= 500, 'bad_request');
  perform set_config('deze.apply', 'on', true);
  for c in select (value ->> 'seq')::bigint seq, value ->> 'table' tbl, value ->> 'op' op, value -> 'row' r from jsonb_array_elements(p_changes) order by 1 loop
    select * into t from deze.tables where name = c.tbl;
    perform private.need(c.seq is not null and t.name is not null and c.op in ('W', 'D'), 'bad_request');
    perform private.need(b.patients or not t.patient, 'no_patients');
    insert into deze.received values (b.id, c.seq, c.tbl, deze.key(c.tbl, c.r)) on conflict do nothing;
    continue when not found;
    perform deze.put(c.tbl, c.op, c.r, b.mission_id);
  end loop;
  perform set_config('deze.apply', '', true);
  -- iš skaičių paimami tik žinomi laukai, kad kartu neatkeliautų nieko daugiau
  update deze.boxes set seen_at = now(), waiting = p_waiting, counts = coalesce((select jsonb_agg(jsonb_build_object('day', (x ->> 'day')::date, 'all', (x ->> 'all')::int, 'left', (x ->> 'left')::int) order by x ->> 'day')
    from jsonb_array_elements(case when jsonb_typeof(p_counts) = 'array' then p_counts else '[]' end) x), '[]') where id = b.id;
  return coalesce((select jsonb_agg((x ->> 'seq')::bigint) from jsonb_array_elements(p_changes) x), '[]');
end $$;
-- Dėžė atkurta iš kopijos. Grąžinami įrašai, kuriuos debesis gavo jau po tos kopijos (p_have – ką dėžė turi nuo p_from).
create function public.base_missed(p_code text, p_gen integer, p_from bigint, p_have jsonb) returns jsonb language plpgsql security definer set search_path = '' set timezone = 'UTC' as $$
declare b deze.boxes := deze.box(p_code, array['misijoje']); m record; r jsonb; res jsonb := '[]';
begin
  perform private.need(p_gen >= b.gen, 'box_replaced');
  update deze.boxes set gen = p_gen, seen_at = now() where id = b.id;
  for m in select x.tbl, x.key, max(x.seq) seq from deze.received x join deze.tables t on t.name = x.tbl
      where x.box = b.id and x.seq >= p_from and not coalesce(p_have, '[]') @> to_jsonb(x.seq) group by x.tbl, x.key, t.sort order by t.sort, 3 loop
    execute format('select to_jsonb(x) from public.%I x where deze.key(%L, to_jsonb(x)) = $1', m.tbl, m.tbl) into r using m.key;
    res := res || jsonb_build_object('table', m.tbl, 'key', m.key, 'seq', m.seq, 'row', r);
  end loop;
  return res;
end $$;
-- Grįžus: tik jei abiejose pusėse visi įrašai vienodi, misija vėl keičiama debesyje
create function public.base_finish(p_code text, p_sums jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['misijoje', 'grizo']);
begin
  if b.state = 'grizo' then return; end if;
  perform private.need(deze.sums(b.mission_id, b.patients) = p_sums, 'not_same');
  update deze.boxes set state = 'grizo', back_at = now(), seen_at = now(), waiting = 0 where id = b.id;
end $$;

revoke execute on all functions in schema deze from public, anon, authenticated;
revoke execute on function public.base_prepare(text, text, boolean), public.base_lost(text), public.base_state(text), public.base_boxes(text),
  public.base_refresh(text, integer, text, text), public.base_start(text, text), public.base_receive(text, integer, text, jsonb, integer, jsonb), public.base_missed(text, integer, bigint, jsonb), public.base_finish(text, jsonb) from public, anon, authenticated;
grant execute on function public.base_prepare(text, text, boolean), public.base_lost(text), public.base_state(text), public.base_boxes(text) to authenticated;
grant execute on function public.base_refresh(text, integer, text, text), public.base_start(text, text), public.base_receive(text, integer, text, jsonb, integer, jsonb), public.base_missed(text, integer, bigint, jsonb), public.base_finish(text, jsonb) to anon;
