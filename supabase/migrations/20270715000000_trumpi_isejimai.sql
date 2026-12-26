-- Trumpi išėjimai („Išeinu trumpam“) ir darbas klinikoje: kas dabar ne bazėje ir kas prie pacientų. Išvykos į užduotis yra atskirai (outings).
-- Paleidžiama vieną kartą po 20270714000000_isvykos.sql.
--
-- Taisyklės:
--  * žmogus pasižymi pats, leidimo ir grįžimo patvirtinimo nereikia; be telefono likusį pažymi budintis arba galintis keisti misiją;
--  * vienu metu žmogus yra vienoje vietoje: naujas įrašas užbaigia ankstesnį, o išvykus į užduotį trumpas išėjimas baigiasi savaime;
--  * trumpam išeinama iki 4 val., ilgiau – jau išvyka į užduotį;
--  * vėlavimas skaičiuojamas iš laikų, pati sistema nieko nesiunčia;
--  * nieko netrinama. Budintis lange mato dabartinius ir per pastarąją parą pasibaigusius, narys – tik savo; stebėtojas – tik skaičius;
--  * į misijos žurnalą rašomas tik taisyklių keitimas: kas kada ėjo į dušą, kitiems nerūpi.

create table public.away_rules (
  mission_id text primary key references public.missions(id),
  version integer not null default 1,
  places text[] not null check (cardinality(places) between 1 and 20),
  contact_min smallint not null default 15 check (contact_min between 1 and 240),  -- po kiek vėlavimo susisiekia budintis
  boss_min smallint not null default 30 check (boss_min between 1 and 480),        -- po kiek vėlavimo sprendžia vadovas
  check (contact_min < boss_min)
);
create table public.away (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  crew_id text not null references public.crew(id),
  kind text not null check (kind in ('short', 'clinic')),
  place text not null default '' check (length(place) <= 120),
  note text not null default '' check (length(note) <= 300),
  out_at timestamptz not null default now(),
  back_at timestamptz not null,
  by_name text not null,
  ended_at timestamptz,
  ended_by text,
  ended_how text check (ended_how in ('back', 'next', 'outing')),
  check (back_at > out_at),
  check ((ended_at is null) = (ended_how is null)),
  check (kind = 'clinic' or place <> '')
);
create unique index away_one on public.away (mission_id, crew_id) where ended_at is null;
create index away_mission on public.away (mission_id, ended_at);
create index away_crew on public.away (crew_id);

do $$ declare t text; begin
  foreach t in array array['away_rules', 'away'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger closed_lock before insert or update or delete on public.%I for each row execute function private.closed_lock(%L)', t, 'mission_id');
    if to_regprocedure('deze.cloud_lock()') is not null then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t, 'mission_id');
    end if;
  end loop;
end $$;

create function private.away_rule(p_id text) returns public.away_rules language plpgsql stable security definer set search_path = '' as $$
declare r public.away_rules;
begin
  select * into r from public.away_rules where mission_id = p_id;
  -- Vietų sąrašas – pavyzdys, keičiamas taisyklėse
  if r.mission_id is null then r := row(p_id, 0, array['Dušas', 'Tualetas', 'Valgykla', 'Bėgimas', 'Pasivaikščiojimas', 'Parduotuvė'], 15, 30); end if;
  return r;
end $$;

create function public.away_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record; r public.away_rules := private.away_rule(p_id); full_view boolean;
begin
  select * into w from private.outing_who(p_id);
  full_view := w.edit or w.duty or w.boss;
  return (select jsonb_build_object('short', count(*) filter (where kind = 'short'), 'clinic', count(*) filter (where kind = 'clinic')) from public.away where mission_id = p_id and ended_at is null)
    || case when not full_view and w.crew is null then '{}' else jsonb_build_object('rules', to_jsonb(r) - 'mission_id',
      'list', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'crew', a.crew_id, 'name', c.name, 'mine', coalesce(a.crew_id = w.crew, false), 'kind', a.kind, 'place', a.place, 'note', a.note, 'out_at', a.out_at, 'back_at', a.back_at, 'by', a.by_name, 'ended_at', a.ended_at) order by a.back_at, a.id), '[]')
        from public.away a join public.crew c on c.id = a.crew_id
        where a.mission_id = p_id and (full_view or a.crew_id = w.crew) and (a.ended_at is null or (full_view and a.ended_at > now() - interval '24 hours')))) end;
end $$;
create function public.away_start(p_id text, p_crew text, p_kind text, p_place text, p_note text, p_mins integer) returns void language plpgsql security definer set search_path = '' as $$
declare w record; v_crew text; v_place text := trim(coalesce(p_place, '')); v_note text := trim(coalesce(p_note, ''));
begin
  select * into w from private.outing_who(p_id);
  v_crew := coalesce(p_crew, w.crew);
  perform private.need(v_crew is not null and (v_crew = w.crew or w.edit or w.duty or w.boss), 'denied');
  perform private.need(v_crew in (select id from private.outing_crew(p_id)), 'not_going');
  perform private.need(coalesce(p_kind in ('short', 'clinic'), false) and length(v_place) <= 120 and length(v_note) <= 300, 'bad_request');
  perform private.need(p_kind = 'clinic' or v_place <> '', 'away_place');
  perform private.need(coalesce(p_mins between 5 and case p_kind when 'clinic' then 960 else 240 end, false), 'away_time');
  -- Tas pats užraktas kaip išvykstant į užduotį: žmogus negali vienu metu ir išvykti, ir išeiti trumpam
  perform pg_advisory_xact_lock(hashtext('outing:' || p_id));
  perform private.need(not exists (select 1 from public.outing_people p join public.outings o on o.id = p.outing_id where o.mission_id = p_id and o.state = 'out' and p.on_list and p.crew_id = v_crew), 'already_out');
  update public.away set ended_at = now(), ended_by = private.name_of(auth.uid()), ended_how = 'next' where mission_id = p_id and crew_id = v_crew and ended_at is null;
  insert into public.away (mission_id, crew_id, kind, place, note, back_at, by_name) values (p_id, v_crew, p_kind, case when p_kind = 'short' then v_place else '' end, v_note, now() + make_interval(mins => p_mins), private.name_of(auth.uid()));
end $$;
-- p_mins tuščia: grįžo. Kitu atveju grįš po tiek minučių nuo dabar.
create function public.away_act(p_away bigint, p_mins integer default null) returns void language plpgsql security definer set search_path = '' as $$
declare a public.away; w record;
begin
  select * into a from public.away where id = p_away for update;
  perform private.need(a.id is not null, 'mission_not_found');
  select * into w from private.outing_who(a.mission_id);
  perform private.need(a.crew_id = w.crew or w.edit or w.duty or w.boss, 'denied');
  if p_mins is null then
    -- Pakartotas „Grįžau“ nėra klaida: jau pažymėta
    update public.away set ended_at = now(), ended_by = private.name_of(auth.uid()), ended_how = 'back' where id = a.id and ended_at is null;
  else
    perform private.need(a.ended_at is null, 'conflict');
    perform private.need(p_mins between 5 and case a.kind when 'clinic' then 960 else 240 end, 'away_time');
    update public.away set back_at = now() + make_interval(mins => p_mins) where id = a.id;
  end if;
end $$;
create function public.away_save_rules(p_id text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; r public.away_rules; k text[]; a integer := (p ->> 'contact_min')::integer; b integer := (p ->> 'boss_min')::integer;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit, 'denied');
  perform 1 from public.missions where id = p_id for update;
  r := private.away_rule(p_id);
  perform private.need(r.version = p_version, 'conflict');
  select coalesce(array_agg(trim(x) order by i), '{}') into k from jsonb_array_elements_text(p -> 'places') with ordinality q(x, i) where trim(x) <> '';
  perform private.need(cardinality(k) between 1 and 20 and not exists (select 1 from unnest(k) x where length(x) > 120) and cardinality(k) = (select count(distinct lower(x)) from unnest(k) x), 'away_places');
  perform private.need(coalesce(a between 1 and 240 and b between 1 and 480 and a < b, false), 'away_rules');
  insert into public.away_rules (mission_id, places, contact_min, boss_min) values (p_id, k, a, b)
  on conflict (mission_id) do update set version = public.away_rules.version + 1, places = excluded.places, contact_min = excluded.contact_min, boss_min = excluded.boss_min;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('away', jsonb_build_object('from', to_jsonb(r) - 'mission_id' - 'version', 'to', to_jsonb(private.away_rule(p_id)) - 'mission_id' - 'version')));
end $$;
-- Grupei išvykus į užduotį jos žmonės nebėra išėję trumpam
create function private.away_left() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.away a set ended_at = now(), ended_by = private.name_of(auth.uid()), ended_how = 'outing' from public.outing_people p where p.outing_id = new.id and p.on_list and a.crew_id = p.crew_id and a.mission_id = new.mission_id and a.ended_at is null;
  return new;
end $$;
create trigger outings_away after update on public.outings for each row when (new.state = 'out' and old.state <> 'out') execute function private.away_left();

revoke execute on function private.away_rule(text), private.away_left(), public.away_state(text), public.away_start(text, text, text, text, text, integer), public.away_act(bigint, integer), public.away_save_rules(text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.away_state(text), public.away_start(text, text, text, text, text, integer), public.away_act(bigint, integer), public.away_save_rules(text, integer, jsonb) to authenticated;
