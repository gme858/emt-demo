-- „Misijos serveris“, debesies pusė: perdavimas dalimis, pradėjimas be ryšio ir priminimas prieš išvykstant.
-- Paleidžiama vieną kartą po debesis-veikla.sql ir bendra-dalys.sql, kai nė viena misija nėra serveryje.
-- Anksčiau įdiegtus serverius po to reikia įdiegti iš naujo.
do $$ begin
  if exists (select 1 from deze.boxes where state = 'misijoje') then raise exception 'mission_at_base'; end if;
end $$;
-- parts – dalys, kurias dabar keičia serveris. clash – dalys, kurios be ryšio keistos ir serveryje, ir debesyje: kol nenuspręsta, debesyje jos užrakintos.
-- Kai serveris nieko nebeturi, jis vėl tik parengtas (ruosiama), ir tą pačią misiją jam galima perduoti iš naujo.
alter table deze.boxes add column parts text[] not null default '{}', add column clash text[] not null default '{}', add column want_parts text[] not null default '{}',
  add column took jsonb not null default '{}',                 -- {"dalis": kada serveris ją perėmė be ryšio}
  add column clinic_out boolean not null default false;        -- klinika grąžinta be kortelių: jos liko serveryje, todėl numeriai kartotųsi
do $$ declare c text; begin
  select conname into c from pg_catalog.pg_constraint where conrelid = 'deze.boxes'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%perimti%';
  execute format('alter table deze.boxes drop constraint %I', c);
end $$;
-- serveris, debesis – kurio variantą palikti nesutapus
alter table deze.boxes add constraint boxes_want_check check (want in ('perimti', 'grazinti', 'serveris', 'debesis'));
create table deze.clashes (
  id bigint generated always as identity primary key, box integer not null references deze.boxes(id), part text not null,
  took_at timestamptz not null, took_by text, at timestamptz not null default now(),
  base jsonb not null, mine jsonb not null,           -- ką serveris turėjo pradėdamas be ryšio ir ką nuo tada pakeitė
  keep text check (keep in ('serveris', 'debesis')), done_at timestamptz, done_by text
);
create unique index clashes_one on deze.clashes (box, part) where done_at is null;
alter table deze.clashes enable row level security;

create or replace function deze.cloud_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end); p text := (select part from deze.tables where name = tg_table_name);
begin
  -- į serverį nekeliaujančias lenteles ir bendrą žurnalą debesis pildo visada
  if p <> 'log' and coalesce(current_setting('deze.apply', true), '') <> 'on' and exists (select 1 from deze.boxes b where b.state = 'misijoje'
      and b.mission_id = r ->> tg_argv[0] and p = any(b.parts || b.clash)) then raise exception 'mission_at_base'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
-- Misijos uždaryti negalima, kol serveris ką nors turi arba dar laukia išvykimo. Viską grąžinusi misija uždaroma.
create or replace function private.on_base(p_id text) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare r boolean;
begin
  if to_regnamespace('deze') is null then return false; end if;
  if to_regclass('deze.boxes') is null then return true; end if;
  execute 'select exists (select 1 from deze.boxes where mission_id = $1 and (state = ''misijoje'' or state = ''ruosiama'' and back_at is null))' into r using p_id;
  return r;
end $$;

-- ============ Žmogus ============
create or replace function public.base_prepare(p_id text, p_name text, p_patients boolean default false) returns text language plpgsql security definer set search_path = '' as $$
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
  update deze.boxes set state = case when back_at is null then 'prarasta' else 'grizo' end, back_at = coalesce(back_at, now()), want = null, want_parts = '{}' where mission_id = p_id and state = 'ruosiama';
  insert into deze.boxes (name, team_id, mission_id, code_hash, patients, made_by) values (trim(p_name), t, p_id, encode(sha256(convert_to(code, 'UTF8')), 'hex'), p_patients, private.name_of(auth.uid()));
  perform private.mission_log(p_id, 'base_prepared', jsonb_build_object('box', trim(p_name)));
  return code;
end $$;
-- Serveris dingo arba jo nebereikia: kodas nustoja galioti, visa misija vėl keičiama debesyje. Viską grąžinęs serveris tik atsiejamas.
create or replace function public.base_lost(p_id text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes; clean boolean;
begin
  select * into b from deze.boxes where mission_id = p_id and state in ('ruosiama', 'misijoje') for update;
  perform private.need(b.id is not null and private.is_sys(b.team_id), 'denied');
  clean := b.state = 'ruosiama' and b.back_at is not null;
  update deze.boxes set state = case when clean then 'grizo' else 'prarasta' end, back_at = case when clean then b.back_at else now() end, parts = '{}', clash = '{}', want = null, want_parts = '{}' where id = b.id;
  update deze.clashes set done_at = now(), done_by = private.name_of(auth.uid()) where box = b.id and done_at is null;
  if not clean then perform private.mission_log(p_id, 'base_lost', jsonb_build_object('box', b.name, 'waiting', b.waiting)); end if;
end $$;
-- Prašymą įvykdo pats serveris, kai kitą kartą susisiekia. p_parts null – visos tinkamos dalys, p_want null – atšaukti.
create function deze.askable(p_want text, p_parts text[], p_held text[], p_clash text[]) returns text[] language sql immutable set search_path = '' as $$
  select case p_want when 'perimti' then deze.minus(coalesce(p_parts, deze.all_parts()), case when p_parts is null then p_held || p_clash else '{}' end)
    when 'grazinti' then coalesce(p_parts, p_held) else coalesce(p_parts, p_clash) end
$$;
drop function public.base_ask(text, text);
create function public.base_ask(p_id text, p_want text, p_parts text[]) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes; p text[] := '{}';
begin
  perform private.need(deze.may(p_id), 'denied');
  select * into b from deze.boxes where mission_id = p_id and state in ('ruosiama', 'misijoje') for update;
  perform private.need(b.id is not null, 'box_state');
  perform private.need(b.can_ask, 'box_old');
  if p_want is not null then
    p := deze.askable(p_want, p_parts, b.parts, b.clash);
    perform private.need(p <> '{}' or p_parts is not null, 'box_state'); p := deze.good_parts(p);
    perform private.need(case p_want when 'perimti' then not p && (b.parts || b.clash) when 'grazinti' then p <@ b.parts else p <@ b.clash end, 'box_state');
    perform private.need(p_want <> 'perimti' or not b.clinic_out or not 'kli' = any(p), 'clinic_out');
  end if;
  update deze.boxes set want = p_want, want_parts = p, want_by = case when p_want is not null then private.name_of(auth.uid()) end, want_error = null where id = b.id;
end $$;

-- Kas be ryšio pakeista kurioje pusėje. Iš serverio atkeliauja tik pavadinimai, patys įrašai lieka jame iki sprendimo.
create function deze.clash_info(b deze.boxes) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c deze.clashes; one jsonb; res jsonb := '[]';
begin
  for c in select * from deze.clashes where box = b.id and done_at is null order by part loop
    with z as (select 'mine' side, x.key t, y.key k, y.value ->> 'op' op, y.value ->> 'title' title, y.value ->> 'h' h from jsonb_each(c.mine) x, jsonb_each(x.value) y
        union all select 'theirs', d.t, d.k::text, d.op, deze.title(d.t, coalesce(d.r, d.k)), deze.hash(d.r) from deze.diff(b.mission_id, c.part, b.patients, c.base) d),
      u as (select t, k, max(title) title, max(op) filter (where side = 'mine') mine, max(op) filter (where side = 'theirs') theirs from z join deze.tables s on s.name = z.t and not s.log group by t, k
        having not (count(*) = 2 and count(distinct coalesce(h, '')) = 1)),
      l as (select *, row_number() over (order by mine is null or theirs is null, t, title, k) n from u)
    select jsonb_build_object('part', c.part, 'at', c.took_at, 'by', c.took_by, 'mine', count(mine), 'theirs', count(theirs), 'both', count(*) filter (where mine is not null and theirs is not null),
      'rows', coalesce(jsonb_agg(jsonb_build_object('table', t, 'title', title, 'mine', mine, 'theirs', theirs) order by n) filter (where n <= 100), '[]')) into one from l;
    res := res || one;
  end loop;
  return res;
end $$;
-- Priminimas: serveris susietas, bet nieko dar neperimta, o iki išvykimo liko ne daugiau kaip 3 dienos (rodoma iki 3 dienų po jo)
create function deze.soon(b deze.boxes) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(b.state = 'ruosiama' and b.left_at is null and deze.leave_on(b.mission_id) between private.mission_today(b.mission_id) - 3 and private.mission_today(b.mission_id) + 3, false)
$$;
create or replace function public.base_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare b deze.boxes;
begin
  perform private.need(private.item_level(p_id) >= 1, 'mission_not_found');
  select * into b from deze.boxes where mission_id = p_id and state <> 'prarasta' order by id desc limit 1;
  return case when b.id is not null then jsonb_build_object('name', b.name, 'state', b.state, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'now', now(), 'back_at', b.back_at, 'waiting', b.waiting, 'patients', b.patients, 'counts', b.counts,
    'mission', (select i.name from public.module_items i where i.id = p_id), 'may', deze.may(p_id), 'can_ask', b.can_ask, 'want', b.want, 'want_by', b.want_by, 'want_error', b.want_error, 'want_parts', b.want_parts,
    'parts', b.parts, 'clash', case when deze.may(p_id) then deze.clash_info(b) else (select coalesce(jsonb_agg(jsonb_build_object('part', x)), '[]') from unnest(b.clash) x) end,
    'clinic_out', b.clinic_out, 'leave_on', deze.leave_on(p_id), 'soon', deze.soon(b)) end;
end $$;
create or replace function public.base_boxes(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return jsonb_build_object('now', now(),
    'boxes', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'mission', b.mission_id, 'mission_name', i.name, 'state', b.state, 'spare', b.gen > 1, 'made_at', b.made_at, 'left_at', b.left_at, 'seen_at', b.seen_at, 'fresh_at', b.fresh_at, 'back_at', b.back_at,
        'waiting', b.waiting, 'can_ask', b.can_ask, 'want', b.want, 'want_by', b.want_by, 'want_error', b.want_error, 'want_parts', b.want_parts, 'parts', b.parts, 'clash', b.clash, 'clinic_out', b.clinic_out, 'leave_on', deze.leave_on(b.mission_id), 'soon', deze.soon(b),
        'left_by', b.left_by, 'back_by', b.back_by, 'patients', (select sum((x ->> 'all')::int) from jsonb_array_elements(b.counts) x)) order by array_position(array['misijoje', 'ruosiama', 'grizo', 'prarasta'], b.state), b.id desc)
      from deze.boxes b join public.module_items i on i.id = b.mission_id where b.team_id = p_team), '[]'),
    'missions', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'name', i.name) order by i.name) from public.module_items i join public.missions m on m.id = i.id
      where i.team_id = p_team and not exists (select 1 from deze.boxes b where b.mission_id = i.id and b.state in ('ruosiama', 'misijoje'))), '[]'));
end $$;

-- ============ Serveris (atpažįstamas pagal raktą) ============
create function deze.table_rows(b deze.boxes, t deze.tables) returns jsonb language plpgsql stable security definer set search_path = '' set timezone = 'UTC' as $$
declare res jsonb;
begin
  execute format('select coalesce(jsonb_agg(to_jsonb(x) order by to_jsonb(x)::text), ''[]'') from public.%I x where x.%I = $1 %s', t.name, t.scope,
    -- savo žurnalo įrašų serveriui grąžinti nereikia
    case when t.part = 'log' then format('and x.id not between %s and %s', deze.first_id(b.id), deze.first_id(b.id + 1) - 1) else '' end) into res using b.mission_id;
  return res;
end $$;
-- Komandos duomenys ir misijos dalys, kurių serveris nekeičia (p_skip – dalys, kurias keičia jis pats)
create function deze.package(b deze.boxes, p_skip text[]) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t deze.tables; data jsonb := '[]';
begin
  for t in select * from deze.tables where (b.patients or not patient) and part <> all(p_skip) order by sort loop
    data := data || jsonb_build_object('table', t.name, 'rows', deze.table_rows(b, t));
  end loop;
  return deze.team_part(b) || jsonb_build_object('data', data);
end $$;
create or replace function deze.package(b deze.boxes) returns jsonb language sql stable security definer set search_path = '' as $$ select deze.package(b, b.parts || b.clash) $$;

-- Serveris klausia kas minutę. p_parts – dalys, kurias jis keičia; p_have – jau turimų lentelių sumos: siunčiamos tik pasikeitusios.
drop function public.base_refresh(text, integer, text, text);
create function public.base_refresh(p_code text, p_gen integer, p_version text, p_check text, p_parts text[], p_have jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); p jsonb; have jsonb; c text;
begin
  perform private.need(p_version = deze.version(), 'other_version');
  -- 0: ką tik įvestas kodas, serveris savo eilės numerio dar nežino
  perform private.need(p_gen = b.gen or p_gen = 0 and b.state = 'ruosiama', 'box_replaced');
  p := deze.package(b, coalesce(p_parts, '{}'));
  select coalesce(jsonb_object_agg(x ->> 'table', md5((x -> 'rows')::text)), '{}') into have from jsonb_array_elements(p -> 'data') x;
  c := md5((p - 'data')::text || have::text);
  update deze.boxes set seen_at = now(), fresh_at = case when c = p_check then now() else fresh_at end where id = b.id;
  p := p || jsonb_build_object('have', have, 'data', (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(p -> 'data') x where p_have ->> (x ->> 'table') is distinct from have ->> (x ->> 'table')));
  return case when c = p_check then '{}' else p end || jsonb_build_object('check', c, 'same', c is not distinct from p_check, 'gen', b.gen, 'parts', b.parts, 'clash', deze.clash_info(b), 'took', b.took, 'clinic_out', b.clinic_out,
    'want', b.want, 'want_by', b.want_by, 'want_parts', b.want_parts);
end $$;

create function deze.lock_parts(p_parts text[]) returns void language plpgsql set search_path = '' as $$
declare n text;
begin
  -- palaukiama jau pradėtų pakeitimų, o nauji sulauks šio veiksmo pabaigos
  for n in select name from deze.tables where part = any(p_parts) order by sort loop execute format('lock table public.%I in share row exclusive mode', n); end loop;
end $$;
-- Serveris perduodamų dalių duomenis jau turi (p_have). Jei per tą laiką kas nors pasikeitė, juos reikia paimti iš naujo.
drop function public.base_start(text, text);
create function public.base_start(p_code text, p_gen integer, p_version text, p_parts text[], p_have jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); t deze.tables; p text[];
begin
  perform private.need(p_version = deze.version(), 'other_version');
  perform private.need(p_gen = b.gen, 'box_replaced');
  p := deze.minus(deze.good_parts(p_parts), b.parts);
  if p = '{}' then return; end if;   -- pakartota užklausa, kai pirmas atsakymas pasimetė
  perform private.need(not p && b.clash, 'box_state');
  perform private.need(not b.clinic_out or not 'kli' = any(p), 'clinic_out');
  perform private.need(not private.is_closed(b.mission_id), 'mission_closed');
  perform deze.lock_parts(p);
  for t in select * from deze.tables where part = any(p) and (b.patients or not patient) loop
    perform private.need(p_have ->> t.name is not distinct from md5(deze.table_rows(b, t)::text), 'changed');
  end loop;
  update deze.boxes set state = 'misijoje', parts = deze.plus(b.parts, p), left_at = now(), seen_at = now(), waiting = coalesce(waiting, 0),
    left_by = case when want = 'perimti' then want_by end, want = null, want_by = null, want_parts = '{}', want_error = null where id = b.id;
end $$;

-- Be ryšio serveryje pradėta keisti dalis. Jei debesyje ji per tą laiką nekeista, tiesiog perduodama; jei keista, laukiama žmogaus sprendimo (p_keep).
-- Grąžina debesies pakeitimus: juos serveris įsirašo pas save ir toliau siunčia bendrą rezultatą. Nauji abiejų pusių įrašai lieka visada,
-- p_keep galioja tik tiems, kurie pakeisti abiejose. Kitas variantas padedamas į deze.set_aside.
create function public.base_claim(p_code text, p_gen integer, p_version text, p_part text, p_at timestamptz, p_by text, p_base jsonb, p_mine jsonb, p_keep text) returns jsonb language plpgsql security definer set search_path = '' set timezone = 'UTC' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); c deze.clashes; kept text; done boolean;
begin
  perform private.need(p_version = deze.version(), 'other_version');
  perform private.need(p_gen = b.gen, 'box_replaced');
  perform private.need(p_part = any(deze.all_parts()) and p_at is not null and jsonb_typeof(p_base) = 'object' and jsonb_typeof(p_mine) = 'object' and (p_keep is null or p_keep in ('serveris', 'debesis')), 'bad_request');
  perform private.need(not b.clinic_out or p_part <> 'kli', 'clinic_out');
  perform deze.lock_parts(array[p_part]);
  select * into c from deze.clashes where box = b.id and part = p_part and done_at is null;
  done := p_part = any(b.parts) and (b.took ->> p_part)::timestamptz = p_at;   -- jau perduota, tik atsakymas pasimetė
  if done then kept := (select keep from deze.clashes where box = b.id and part = p_part and took_at = p_at order by id desc limit 1);
  elsif p_keep is null and (c.id is not null or exists (select 1 from deze.diff(b.mission_id, p_part, b.patients, p_base) d join deze.tables t on t.name = d.t
      where not t.log and not (coalesce(p_mine -> d.t ? d.k::text, false) and p_mine -> d.t -> d.k::text ->> 'h' is not distinct from deze.hash(d.r)))) then
    if c.id is null then insert into deze.clashes (box, part, took_at, took_by, base, mine) values (b.id, p_part, p_at, left(p_by, 100), p_base, p_mine);
    else update deze.clashes set took_at = p_at, base = p_base, mine = p_mine where id = c.id; end if;
    update deze.boxes set state = 'misijoje', parts = deze.minus(b.parts, array[p_part]), clash = deze.plus(b.clash, array[p_part]), seen_at = now() where id = b.id;
    return '{"clash": true}';
  else
    kept := p_keep;
    insert into deze.set_aside (mission_id, side, tbl, key, row)
      select b.mission_id, case when kept = 'debesis' then 'serveris' else 'debesis' end, d.t, d.k, case when kept = 'debesis' then p_mine -> d.t -> d.k::text -> 'row' else d.r end
        from deze.diff(b.mission_id, p_part, b.patients, p_base) d join deze.tables t on t.name = d.t where not t.log and p_mine -> d.t ? d.k::text;
    update deze.clashes set keep = kept, done_at = now(), done_by = b.want_by where id = c.id;
    update deze.boxes set state = 'misijoje', parts = deze.plus(b.parts, array[p_part]), clash = deze.minus(b.clash, array[p_part]), took = took || jsonb_build_object(p_part, p_at), left_at = coalesce(case when b.state = 'misijoje' then b.left_at end, p_at), left_by = left(p_by, 100),
      waiting = coalesce(waiting, 0), seen_at = now(), want = case when p_keep is null then want end, want_by = case when p_keep is null then want_by end, want_parts = case when p_keep is null then want_parts else '{}' end, want_error = null where id = b.id;
  end if;
  return jsonb_build_object('part', p_part, 'keep', coalesce(kept, 'serveris'), 'rows', (select coalesce(jsonb_agg(jsonb_build_object('table', d.t, 'key', d.k, 'op', d.op, 'row', d.r) order by t.sort, d.k), '[]')
    from deze.diff(b.mission_id, p_part, b.patients, p_base) d join deze.tables t on t.name = d.t));
end $$;

create or replace function public.base_receive(p_code text, p_gen integer, p_version text, p_changes jsonb, p_waiting integer, p_counts jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); c record; t deze.tables;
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
    -- serveris keičia tik jam perduotas dalis, o į bendrą žurnalą prideda tik savo numerių įrašus
    perform private.need(case when t.part = 'log' then (c.r ->> 'id')::bigint between deze.first_id(b.id) and deze.first_id(b.id + 1) - 1 else t.part = any(b.parts) end, 'part_not_at_base');
    perform deze.put(c.tbl, c.op, c.r, b.mission_id);
  end loop;
  perform set_config('deze.apply', '', true);
  -- iš skaičių paimami tik žinomi laukai, kad kartu neatkeliautų nieko daugiau
  update deze.boxes set seen_at = now(), waiting = p_waiting, counts = coalesce((select jsonb_agg(jsonb_build_object('day', (x ->> 'day')::date, 'all', (x ->> 'all')::int, 'left', (x ->> 'left')::int) order by x ->> 'day')
    from jsonb_array_elements(case when jsonb_typeof(p_counts) = 'array' then p_counts else '[]' end) x), '[]') where id = b.id;
  return coalesce((select jsonb_agg((x ->> 'seq')::bigint) from jsonb_array_elements(p_changes) x), '[]');
end $$;
-- Serveris atkurtas iš kopijos. Grąžinama tik tai, kas priklauso jo dalims; visa kita ateina su įprastu atnaujinimu.
create or replace function public.base_missed(p_code text, p_gen integer, p_from bigint, p_have jsonb) returns jsonb language plpgsql security definer set search_path = '' set timezone = 'UTC' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); m record; r jsonb; res jsonb := '[]';
begin
  perform private.need(p_gen >= b.gen, 'box_replaced');
  update deze.boxes set gen = p_gen, seen_at = now() where id = b.id;
  for m in select x.tbl, x.key, max(x.seq) seq from deze.received x join deze.tables t on t.name = x.tbl
      where x.box = b.id and x.seq >= p_from and t.part = any(b.parts || '{log}') and not coalesce(p_have, '[]') @> to_jsonb(x.seq) group by x.tbl, x.key, t.sort order by t.sort, 3 loop
    execute format('select to_jsonb(x) from public.%I x where deze.key(%L, to_jsonb(x)) = $1', m.tbl, m.tbl) into r using m.key;
    res := res || jsonb_build_object('table', m.tbl, 'key', m.key, 'seq', m.seq, 'row', r);
  end loop;
  return res;
end $$;
-- Grąžinamos dalys: tik jei abiejose pusėse visi jų įrašai vienodi, jos vėl keičiamos debesyje
drop function public.base_finish(text, jsonb);
create function public.base_finish(p_code text, p_gen integer, p_parts text[], p_sums jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']); p text[] := deze.good_parts(p_parts); names text[];
begin
  perform private.need(p_gen = b.gen, 'box_replaced');
  if not p && b.parts then return; end if;   -- jau grąžinta, tik atsakymas pasimetė
  perform private.need(p <@ b.parts, 'box_state');
  perform private.need(deze.sums(b.mission_id, b.patients, p, b.id) = p_sums, 'not_same');
  update deze.boxes set parts = deze.minus(b.parts, p), state = case when deze.minus(b.parts, p) = '{}' and b.clash = '{}' then 'ruosiama' else 'misijoje' end, back_at = now(), seen_at = now(), waiting = 0,
    clinic_out = clinic_out or 'kli' = any(p) and not patients, took = took - p,
    back_by = case when want = 'grazinti' then want_by end, want = null, want_by = null, want_parts = '{}', want_error = null where id = b.id returning * into b;
  -- šias eilutes serveris jau turi, todėl istorijoje jos nerodomos kaip nusiųstos
  names := array(select name from deze.tables where part = any(p));
  update deze.synced set parts = (parts - names) || coalesce((select jsonb_object_agg(x.key, x.value) from jsonb_each(deze.sync_parts(b)) x where x.key = any(names)), '{}') where box = b.id;
end $$;
drop function public.base_note(text, integer, text, text, text);
create function public.base_note(p_code text, p_gen integer, p_want text, p_parts text[], p_by text, p_error text) returns void language plpgsql security definer set search_path = '' as $$
declare b deze.boxes := deze.box(p_code, array['ruosiama', 'misijoje']);
begin
  perform private.need(p_gen = b.gen, 'box_replaced');
  perform private.need(p_want is null or p_want in ('perimti', 'grazinti', 'serveris', 'debesis'), 'bad_request');
  update deze.boxes set can_ask = true, seen_at = now(), want = p_want, want_parts = case when p_want is null then '{}' else deze.good_parts(p_parts) end, want_by = left(p_by, 100), want_error = left(p_error, 40) where id = b.id;
end $$;

-- ============ Istorija: skaičiuojama tik tai, kas iš debesies tikrai keliavo ============
create or replace function deze.sync_parts(b deze.boxes) returns jsonb language sql stable security definer set search_path = '' as $$
  with p as (select deze.package(b) j),
    rows as (select k part, x.value r from p, unnest(array['crew', 'docs', 'stock', 'templates', 'people']) k, jsonb_array_elements(p.j -> k) x
      union all select 'comp', x from p, unnest(array[p.j -> 'team', p.j -> 'comp']) x where jsonb_typeof(x) = 'object'
      union all select t.value ->> 'table', x.value from p, jsonb_array_elements(p.j -> 'data') t, jsonb_array_elements(t.value -> 'rows') x)
  select coalesce(jsonb_object_agg(part, h), '{}') from (select part, jsonb_agg(md5(r::text) order by md5(r::text)) h from rows group by part) y
$$;
create or replace function deze.sync_out() returns trigger language plpgsql security definer set search_path = '' as $$
declare was jsonb; parts jsonb;
begin
  if new.fresh_at is distinct from old.fresh_at then
    parts := deze.sync_parts(new);
    select s.parts into was from deze.synced s where box = new.id;
    if was is distinct from parts then
      perform deze.sync_note(new.id, 'i_deze', (select jsonb_object_agg(k, n) from (
          select k, (select count(*) from jsonb_array_elements_text(coalesce(parts -> k, '[]')) h where not coalesce(was -> k, '[]') ? h)
            + greatest(0, jsonb_array_length(coalesce(was -> k, '[]')) - jsonb_array_length(coalesce(parts -> k, '[]'))) n
          from jsonb_object_keys(coalesce(was, '{}') || parts) k
          -- dalys, kurias keičia serveris, iš debesies nekeliauja
          where not exists (select 1 from deze.tables t where t.name = k and t.part = any(new.parts || new.clash))) x where n > 0), was is null);
      insert into deze.synced values (new.id, parts) on conflict (box) do update set parts = excluded.parts;
    end if;
  end if;
  -- kortelės be leidimo nekeliauja, bet naujų pacientų skaičius žinomas
  if not new.patients and new.counts is distinct from old.counts then
    perform deze.sync_note(new.id, 'is_dezes', (select jsonb_build_object('patients', n) from (select coalesce((select sum((x ->> 'all')::int) from jsonb_array_elements(new.counts) x), 0) - coalesce((select sum((x ->> 'all')::int) from jsonb_array_elements(old.counts) x), 0) n) y where n > 0));
  end if;
  return null;
end $$;

revoke execute on all functions in schema deze from public, anon, authenticated;
revoke execute on function public.base_ask(text, text, text[]), public.base_refresh(text, integer, text, text, text[], jsonb), public.base_start(text, integer, text, text[], jsonb), public.base_claim(text, integer, text, text, timestamptz, text, jsonb, jsonb, text),
  public.base_finish(text, integer, text[], jsonb), public.base_note(text, integer, text, text[], text, text) from public, anon, authenticated;
grant execute on function public.base_ask(text, text, text[]) to authenticated;
grant execute on function public.base_refresh(text, integer, text, text, text[], jsonb), public.base_start(text, integer, text, text[], jsonb), public.base_claim(text, integer, text, text, timestamptz, text, jsonb, jsonb, text),
  public.base_finish(text, integer, text[], jsonb), public.base_note(text, integer, text, text[], text, text) to anon;
