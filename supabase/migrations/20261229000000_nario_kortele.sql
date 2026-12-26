-- Personalas, 1 dalis: nario kortelė (pareigos, kontaktai, dokumentai) ir jos pakeitimų žurnalas.
-- Paleidžiama vieną kartą po 20261228200000_laikas.sql.
--
-- Taisyklės:
--  * narių sąrašas vienas (public.crew): jį tvarko Personalas, Misijos ima pareigas ir išvadą, ar narys gali vykti;
--  * vardus, pareigas ir dokumentų būseną mato modulio „kom“ teisę turintys žmonės, kontaktus ir žurnalą – tik galintys keisti (2 lygis);
--  * travel: be šio dokumento narys vykti negali; kiti dokumentai tik primenami;
--  * žurnale rašoma, kas pakeista, bet ne pačios asmens duomenų reikšmės.

alter table public.doc_kinds add column travel boolean not null default true, add column dated boolean not null default false, add column optional boolean not null default false;
update public.doc_kinds set dated = true where id = 'pasas';
insert into public.doc_kinds (id, sort, medic, yearly, travel, dated, optional) values
  ('sveikata', 4, false, false, false, true, false), ('vaikai', 5, false, false, false, true, false), ('vairuotojo', 6, false, false, false, true, true),
  ('kontaktai', 7, false, true, false, false, false), ('cv', 8, false, true, false, false, false);

-- also: kitos pareigos, kurias narys taip pat gali eiti
alter table public.crew add column also text[] not null default '{}';
create table public.crew_cards (crew_id text primary key references public.crew(id) on delete cascade, data jsonb not null default '{}');
create table public.crew_log (
  id bigint generated always as identity primary key,
  crew_id text not null references public.crew(id),
  at timestamptz not null default now(),
  by_name text not null,
  action text not null check (action in ('created', 'edited', 'doc')),
  detail jsonb not null default '{}'
);
create index crew_log_crew on public.crew_log (crew_id, id desc);
create trigger crew_log_locked before update or delete on public.crew_log for each row execute function private.log_locked();
create trigger crew_log_locked_all before truncate on public.crew_log for each statement execute function private.log_locked();

-- Žurnalą pildo trigeriai, todėl pakeitimas įrašomas, kad ir kuria funkcija būtų padarytas
create function private.crew_changed() returns trigger language plpgsql security definer set search_path = '' as $$
declare d jsonb := '{}';
begin
  if tg_op = 'INSERT' then insert into public.crew_log (crew_id, by_name, action) values (new.id, private.name_of(auth.uid()), 'created'); return null; end if;
  if new.name <> old.name then d := d || '{"name": true}'; end if;
  if new.role <> old.role then d := d || jsonb_build_object('role', jsonb_build_object('from', old.role, 'to', new.role)); end if;
  if new.also <> old.also then d := d || jsonb_build_object('also', to_jsonb(new.also)); end if;
  if new.active <> old.active then d := d || jsonb_build_object('active', new.active); end if;
  if d <> '{}' then insert into public.crew_log (crew_id, by_name, action, detail) values (new.id, private.name_of(auth.uid()), 'edited', d); end if;
  return null;
end $$;
create trigger crew_changed after insert or update on public.crew for each row execute function private.crew_changed();
create function private.card_changed() returns trigger language plpgsql security definer set search_path = '' as $$
declare was jsonb := case when tg_op = 'UPDATE' then old.data else '{}' end; k jsonb;
begin
  select jsonb_agg(x order by x) into k from (select jsonb_object_keys(was || new.data) x) q where was -> x is distinct from new.data -> x;
  if k is not null then insert into public.crew_log (crew_id, by_name, action, detail) values (new.crew_id, private.name_of(auth.uid()), 'edited', jsonb_build_object('card', k)); end if;
  return null;
end $$;
create trigger card_changed after insert or update on public.crew_cards for each row execute function private.card_changed();
create function private.doc_changed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.crew_log (crew_id, by_name, action, detail) values (new.crew_id, private.name_of(auth.uid()), 'doc', jsonb_build_object('kind', new.kind, 'until', new.valid_until));
  return null;
end $$;
create trigger doc_changed after insert or update on public.crew_docs for each row execute function private.doc_changed();

-- ============ Dokumentų būsena ============
create or replace function private.doc_state(until date, checked date, d date, k public.doc_kinds) returns text language sql stable set search_path = '' as $$
  select case when checked is null then case when k.optional then 'neturi' else 'nera' end when until < d then 'pasibaiges'
    when k.dated and until is null then 'be_datos'
    when k.least_months > 0 and until < d + make_interval(months => k.least_months) then 'trumpas'
    when k.yearly and checked < make_date(extract(year from d)::int - case when extract(month from d) = 1 then 1 else 0 end, 1, 1) then 'atnaujinti'
    when until < d + make_interval(months => k.warn_months) then 'baigiasi' else 'gerai' end
$$;
create or replace function private.member_docs(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', k.id, 'until', d.valid_until, 'checked', d.checked_on, 'by', d.checked_by, 'travel', k.travel, 'dated', k.dated, 'yearly', k.yearly,
    'state', private.doc_state(d.valid_until, d.checked_on, private.today(), k)) order by k.sort), '[]')
  from public.doc_kinds k join public.crew_roles r on r.id = c.role left join public.crew_docs d on d.crew_id = c.id and d.kind = k.id
  where r.medic or not k.medic
$$;
create or replace function private.docs_ok(c public.crew) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from jsonb_array_elements(private.member_docs(c)) x where (x ->> 'travel')::boolean and x ->> 'state' not in ('gerai', 'baigiasi'))
$$;

-- ============ Personalo langas ============
create function private.crew_data(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'active', c.active, 'card', coalesce((select data from public.crew_cards where crew_id = c.id), '{}'))
$$;
create function public.crew_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'kom');
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles),
    'crew', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'active', c.active, 'ok', private.docs_ok(c), 'docs', private.member_docs(c)) order by c.name)
      from public.crew c where c.team_id = p_team), '[]'));
end $$;
create function public.crew_card(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew;
begin
  select * into c from public.crew where id = p_id;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  return jsonb_build_object('data', private.crew_data(c),
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', q.at, 'by', q.by_name, 'action', q.action, 'detail', q.detail) order by q.id desc) from (select * from public.crew_log where crew_id = p_id order by id desc limit 100) q), '[]'));
end $$;
create function private.clean_card(d jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
declare r jsonb := '{}'; k text; v text;
begin
  perform private.need(jsonb_typeof(d) = 'object', 'bad_request');
  for k, v in select * from jsonb_each_text(d) loop
    v := trim(coalesce(v, ''));
    perform private.need(k = any (array['phone', 'email', 'workplace', 'position', 'langs', 'licence_no', 'kin1_name', 'kin1_rel', 'kin1_phone', 'kin2_name', 'kin2_rel', 'kin2_phone']) and length(v) <= 200, 'bad_request');
    continue when v = '';
    perform private.need(k not in ('phone', 'kin1_phone', 'kin2_phone') or v ~ '^\+?[0-9][0-9 ()-]{4,24}$', 'bad_phone');
    perform private.need(k <> 'email' or v ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$', 'bad_email');
    r := r || jsonb_build_object(k, v);
  end loop;
  return r;
end $$;
-- p_from: ką žmogus matė prieš keisdamas, kad neperrašytų kito žmogaus pakeitimo; naujam nariui p_id ir p_from yra null
create function public.save_crew(p_team text, p_id text, p_from jsonb, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare c public.crew; n text := trim(coalesce(p ->> 'name', '')); r text := p ->> 'role'; o text[]; card jsonb; i text := p_id;
begin
  perform private.need(private.my_level(p_team, 'kom') >= 2, 'denied');
  perform private.need(n <> '' and length(n) <= 100, 'bad_name');
  perform private.need(jsonb_typeof(p -> 'also') = 'array' and jsonb_typeof(p -> 'active') = 'boolean' and exists (select 1 from public.crew_roles where id = r), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements_text(p -> 'also') x where x not in (select id from public.crew_roles)), 'bad_request');
  select coalesce(array_agg(id order by sort), '{}') into o from public.crew_roles where p -> 'also' ? id and id <> r;
  card := private.clean_card(p -> 'card');
  if i is null then insert into public.crew (team_id, name, role, active, also) values (p_team, n, r, (p ->> 'active')::boolean, o) returning id into i;
  else
    select * into c from public.crew where id = i and team_id = p_team for update;
    perform private.need(c.id is not null, 'member_not_found');
    perform private.need(private.crew_data(c) = p_from, 'conflict');
    update public.crew set name = n, role = r, active = (p ->> 'active')::boolean, also = o where id = i;
  end if;
  insert into public.crew_cards values (i, card) on conflict (crew_id) do update set data = excluded.data;
  return i;
end $$;

alter table public.crew_cards enable row level security;
alter table public.crew_log enable row level security;
revoke all on public.crew_cards, public.crew_log from anon, authenticated;
revoke execute on function private.crew_changed(), private.card_changed(), private.doc_changed(), private.crew_data(public.crew), private.clean_card(jsonb), public.crew_list(text), public.crew_card(text), public.save_crew(text, text, jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.crew_list(text), public.crew_card(text), public.save_crew(text, text, jsonb, jsonb) to authenticated;
