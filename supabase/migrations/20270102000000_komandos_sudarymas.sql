-- Komandos sudarymas: žmonės parenkami į pareigas iš tų, kas gali vykti, praneša jiems, sudėtis pateikiama ir patvirtinama.
-- Paleidžiama vieną kartą po 20270101000000_anketa.sql.
--
-- Taisyklės:
--  * kiekviena rotacija turi savo komandą; vienas žmogus rotacijoje eina vienas pareigas;
--  * parinkti galima tik atsakiusį „gali“ ir tik į pareigas, kurios yra nario kortelėje (pagrindinės arba papildomos); į „kitas pareigas“ – bet kurį;
--  * misijos sudėties pateikti tvirtinti negalima, kol joje yra žmogus be galiojančių dokumentų; pratybose tik įspėjama;
--  * pateikta ir patvirtinta sudėtis užrakinta (list – jos nuorašas); norint keisti, ji atrakinama ir tvirtinama iš naujo;
--  * vardus mato tik galintys keisti misiją, kiti – skaičius; misijos žurnale vardų nėra.

create table public.team_sheets (
  mission_id text not null,
  no smallint not null,
  status text not null default 'draft' check (status in ('draft', 'sent', 'approved')),
  version integer not null default 0,
  list jsonb,
  sent_at timestamptz,
  sent_by text,
  approved_by text,
  approved_no text,
  approved_on date,
  recorded_by text,
  file bytea,
  file_name text,
  file_type text,
  primary key (mission_id, no),
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
-- post: pareigų id arba „x:“ ir kitų pareigų pavadinimas (missions.comp.extra)
-- state 'out': nebeparinktas, eilutė lieka, kad niekas nebūtų trinama
create table public.team_picks (
  mission_id text not null,
  no smallint not null,
  crew_id text not null references public.crew(id),
  post text not null check (length(post) <= 70),
  state text not null default 'picked' check (state in ('picked', 'asked', 'confirmed', 'declined', 'out')),
  at timestamptz not null default now(),
  by_name text not null,
  primary key (mission_id, no, crew_id),
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index team_picks_crew on public.team_picks (crew_id);
create table public.team_notices (
  id bigint generated always as identity primary key,
  mission_id text not null,
  no smallint not null,
  channels text[] not null,
  message text not null,
  rest_message text not null default '',
  people integer not null,
  rest integer not null,
  sent_at timestamptz not null default now(),
  by_name text not null,
  foreign key (mission_id, no) references public.rotations(mission_id, no)
);
create index team_notices_rotation on public.team_notices (mission_id, no, id desc);
alter table public.team_sheets enable row level security;
alter table public.team_picks enable row level security;
alter table public.team_notices enable row level security;
revoke all on public.team_sheets, public.team_picks, public.team_notices from anon, authenticated;

-- ============ Bendra ============
-- Užrakina rotacijos lapą ir patikrina teisę bei versiją; p_status – būsenos, kuriose veiksmas leidžiamas
create function private.sheet(p_id text, p_no integer, p_version integer, p_status text[]) returns public.team_sheets language plpgsql security definer set search_path = '' as $$
declare s public.team_sheets;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  perform private.need(exists (select 1 from public.rotations where mission_id = p_id and no = p_no), 'bad_request');
  insert into public.team_sheets (mission_id, no) values (p_id, p_no) on conflict do nothing;
  select * into s from public.team_sheets where mission_id = p_id and no = p_no for update;
  perform private.need(s.version = p_version and s.status = any (p_status), 'conflict');
  update public.team_sheets set version = version + 1 where mission_id = p_id and no = p_no;
  return s;
end $$;
create function private.team_log(p_id text, p_no integer, what text, d jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  select private.mission_log(p_id, 'edited', jsonb_build_object('team', jsonb_build_object('no', p_no, 'what', what) || d))
$$;
-- Kiek žmonių reikia toms pareigoms; null – tokių pareigų sudėtyje nėra
create function private.post_size(p_id text, p_post text) returns integer language sql stable security definer set search_path = '' as $$
  select case when p_post like 'x:%' then (select sum((e ->> 'n')::int)::int from jsonb_array_elements(m.comp -> 'extra') e where 'x:' || (e ->> 'name') = p_post)
    else (m.comp -> 'roles' ->> p_post)::int end from public.missions m where m.id = p_id
$$;
-- Parinktieji su dabartine būkle; atsisakę vietos nebeužima
create function private.team_list(p_id text, p_no integer) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'post', p.post, 'state', p.state, 'at', p.at, 'by', p.by_name, 'active', c.active, 'ok', private.docs_ok(c),
    'answer', (select a.answer from public.rotation_answers a where a.mission_id = p_id and a.no = p_no and a.crew_id = c.id)) order by coalesce(r.sort, 1000), p.post, c.name), '[]')
  from public.team_picks p join public.crew c on c.id = p.crew_id left join public.crew_roles r on r.id = p.post
  where p.mission_id = p_id and p.no = p_no and p.state <> 'out'
$$;

-- ============ Langas ============
create function public.team_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.item_level(p_id); t text; m public.missions;
begin
  select * into m from public.missions where id = p_id;
  perform private.need(l >= 1 and m.id is not null, 'mission_not_found');
  select team_id into t from public.module_items where id = p_id;
  return jsonb_build_object('level', l, 'name', (select name from public.module_items where id = p_id), 'team', (select name from public.teams where id = t), 'kind', m.kind, 'country', m.country, 'place', m.place, 'comp', m.comp,
    'least', (select least from public.team_comp where team_id = t and m.kind = 'misija'),
    'roles', (select jsonb_agg(jsonb_build_object('id', id, 'grp', grp) order by sort) from public.crew_roles),
    'demo', to_regclass('public.demo_aplinka') is not null,
    'rotations', (select jsonb_agg(jsonb_build_object('no', r.no, 'from', r.starts_on, 'to', r.ends_on, 'status', coalesce(s.status, 'draft'), 'version', coalesce(s.version, 0),
        'counts', (select coalesce(jsonb_object_agg(post, n), '{}') from (select post, count(*) n from public.team_picks where mission_id = p_id and no = r.no and state in ('picked', 'asked', 'confirmed') group by post) q),
        'confirmed', (select count(*) from public.team_picks where mission_id = p_id and no = r.no and state = 'confirmed'))
      || case when l >= 2 then jsonb_build_object('picks', private.team_list(p_id, r.no), 'list', s.list, 'sent_at', s.sent_at, 'sent_by', s.sent_by, 'approved_by', s.approved_by, 'approved_no', s.approved_no, 'approved_on', s.approved_on, 'recorded_by', s.recorded_by, 'file', s.file_name,
        'notice', (select jsonb_build_object('at', o.sent_at, 'by', o.by_name, 'channels', o.channels, 'people', o.people, 'rest', o.rest) from public.team_notices o where o.mission_id = p_id and o.no = r.no order by o.id desc limit 1)) else '{}' end order by r.no)
      from public.rotations r left join public.team_sheets s on s.mission_id = r.mission_id and s.no = r.no where r.mission_id = p_id),
    'crew', case when l >= 2 then coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'ok', private.docs_ok(c),
        'answers', (select coalesce(jsonb_object_agg(a.no, a.answer), '{}') from public.rotation_answers a where a.mission_id = p_id and a.crew_id = c.id)) order by c.name)
      from public.crew c where c.team_id = t and c.active), '[]') end);
end $$;

-- ============ Parinkimas ============
-- p_list: [{"crew": id, "post": pareigos}]; jau parinktas žmogus perkeliamas į kitas pareigas
create function public.team_pick(p_id text, p_no integer, p_version integer, p_list jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; c public.crew; o text; t text;
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  perform private.need(jsonb_typeof(p_list) = 'array' and jsonb_array_length(p_list) between 1 and 200, 'bad_request');
  select team_id into t from public.module_items where id = p_id;
  for e in select x from jsonb_array_elements(p_list) x loop
    o := e ->> 'post';
    select * into c from public.crew where id = e ->> 'crew' and team_id = t and active;
    perform private.need(c.id is not null, 'member_not_found');
    perform private.need(private.post_size(p_id, o) > 0 and (o like 'x:%' or o = c.role or o = any (c.also)), 'wrong_post');
    perform private.need(exists (select 1 from public.rotation_answers where mission_id = p_id and no = p_no and crew_id = c.id and answer = 'gali'), 'cannot_go');
    insert into public.team_picks (mission_id, no, crew_id, post, by_name) values (p_id, p_no, c.id, o, private.name_of(auth.uid()))
    -- pakeitus pareigas, ankstesnis žmogaus patvirtinimas nebetinka
    on conflict (mission_id, no, crew_id) do update set post = excluded.post, state = 'picked', at = now(), by_name = excluded.by_name;
    perform private.need((select count(*) from public.team_picks where mission_id = p_id and no = p_no and post = o and state in ('picked', 'asked', 'confirmed')) <= private.post_size(p_id, o), 'post_full');
  end loop;
  perform private.team_log(p_id, p_no, 'picked', jsonb_build_object('n', jsonb_array_length(p_list)));
end $$;
create function public.team_unpick(p_id text, p_no integer, p_version integer, p_crew text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  update public.team_picks set state = 'out', at = now(), by_name = private.name_of(auth.uid()) where mission_id = p_id and no = p_no and crew_id = p_crew and state <> 'out';
  perform private.need(found, 'conflict');
  perform private.team_log(p_id, p_no, 'unpicked');
end $$;
-- Nario atsakymas, ar tikrai vyks. Įrašomas ir užrakinus sudėtį: žmogus gali atsisakyti bet kada
create function public.team_answer(p_id text, p_no integer, p_version integer, p_crew text, p_state text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['draft', 'sent', 'approved']);
  perform private.need(p_state in ('asked', 'confirmed', 'declined'), 'bad_request');
  update public.team_picks p set state = p_state, at = now(), by_name = private.name_of(auth.uid()) where mission_id = p_id and no = p_no and crew_id = p_crew and state <> 'out';
  perform private.need(found, 'conflict');
  perform private.need((select count(*) from public.team_picks a join public.team_picks b using (mission_id, no, post) where a.mission_id = p_id and a.no = p_no and a.crew_id = p_crew and a.state <> 'declined' and b.state in ('picked', 'asked', 'confirmed'))
    <= coalesce((select private.post_size(p_id, post) from public.team_picks where mission_id = p_id and no = p_no and crew_id = p_crew), 0), 'post_full');
  perform private.team_log(p_id, p_no, 'answer', jsonb_build_object('to', p_state));
end $$;

-- Parodomasis pranešimas, veikia tik DEMO bazėje: niekas neišsiunčiama, atsakymai sugalvojami.
-- Klausiama dar nepatvirtinusių parinktųjų; p_rest – tekstas kitiems, kurie galėjo vykti, bet neparinkti (tuščias – jiems nesiunčiama)
create function public.demo_team_notice(p_id text, p_no integer, p_version integer, p_channels text[], p_message text, p_rest text) returns void language plpgsql security definer set search_path = '' as $$
declare n integer; r integer := 0; m text := trim(coalesce(p_message, '')); o text := trim(coalesce(p_rest, ''));
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  perform private.need(to_regclass('public.demo_aplinka') is not null, 'only_demo');
  perform private.need(cardinality(p_channels) between 1 and 4 and p_channels <@ array['sms', 'pastas', 'whatsapp', 'skambutis'] and length(m) between 1 and 600 and length(o) <= 600, 'bad_request');
  update public.team_picks set state = case when random() < 0.7 then 'confirmed' when random() < 0.4 then 'declined' else 'asked' end, at = now(), by_name = 'DEMO' where mission_id = p_id and no = p_no and state in ('picked', 'asked');
  get diagnostics n = row_count;
  perform private.need(n > 0, 'nobody');
  if o <> '' then
    select count(*) into r from public.rotation_answers a join public.crew c on c.id = a.crew_id where a.mission_id = p_id and a.no = p_no and a.answer = 'gali' and c.active
      and not exists (select 1 from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.crew_id = a.crew_id and p.state <> 'out');
  end if;
  insert into public.team_notices (mission_id, no, channels, message, rest_message, people, rest, by_name) values (p_id, p_no, p_channels, m, o, n, r, private.name_of(auth.uid()));
  perform private.team_log(p_id, p_no, 'notice', jsonb_build_object('n', n, 'rest', r));
end $$;

-- ============ Tvirtinimas ============
create function public.team_submit(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare x jsonb;
begin
  perform private.sheet(p_id, p_no, p_version, array['draft']);
  select coalesce(jsonb_agg(d order by n), '[]') into x from jsonb_array_elements(private.team_list(p_id, p_no)) with ordinality y(d, n) where d ->> 'state' <> 'declined';
  perform private.need(jsonb_array_length(x) > 0, 'nobody');
  perform private.need(not exists (select 1 from jsonb_array_elements(x) d where not (d ->> 'active')::boolean or d ->> 'answer' is distinct from 'gali'), 'cannot_go');
  perform private.need((select kind from public.missions where id = p_id) = 'pratybos' or not exists (select 1 from jsonb_array_elements(x) d where not (d ->> 'ok')::boolean), 'team_docs');
  perform private.need(not exists (select 1 from jsonb_array_elements(x) d group by d ->> 'post' having count(*) > coalesce(private.post_size(p_id, d ->> 'post'), 0)), 'post_full');
  update public.team_sheets set status = 'sent', sent_at = now(), sent_by = private.name_of(auth.uid()), list = (select jsonb_agg(jsonb_build_object('id', d ->> 'id', 'name', d ->> 'name', 'post', d ->> 'post') order by n) from jsonb_array_elements(x) with ordinality y(d, n))
    where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'sent', jsonb_build_object('n', jsonb_array_length(x)));
end $$;
-- Įrašoma, kas, kada ir kokiu dokumentu patvirtino; pasirašyto dokumento kopija nebūtina
create function public.team_approve(p_id text, p_no integer, p_version integer, p_by text, p_doc text, p_on date, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare f bytea; mime text; b text := trim(coalesce(p_by, '')); d text := trim(coalesce(p_doc, '')); h text;
begin
  perform private.sheet(p_id, p_no, p_version, array['sent', 'approved']);
  -- patvirtinus vėliau galima tik pridėti arba pakeisti kopiją
  perform private.need(b <> '' and length(b) <= 200 and length(d) <= 100 and p_on <= private.today(), 'need_approval');
  if coalesce(p_data, '') <> '' then
    perform private.need(length(p_data) <= 7000000, 'big_file');
    begin f := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
    perform private.need(length(f) <= 5242880, 'big_file');
    h := encode(substring(f from 1 for 8), 'hex');
    mime := case when h like '255044462d%' then 'application/pdf' when h like 'ffd8ff%' then 'image/jpeg' when h = '89504e470d0a1a0a' then 'image/png' end;
    perform private.need(mime is not null, 'bad_file');
  end if;
  update public.team_sheets set status = 'approved', approved_by = b, approved_no = d, approved_on = p_on, recorded_by = private.name_of(auth.uid()),
    file = coalesce(f, file), file_type = coalesce(mime, file_type), file_name = case when f is null then file_name else left(coalesce(nullif(trim(p_name), ''), 'dokumentas'), 200) end where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'approved', jsonb_build_object('by', b, 'doc', d, 'on', p_on, 'file', f is not null));
end $$;
-- Atrakinus ankstesnis patvirtinimas nebegalioja, jo įrašas lieka misijos žurnale
create function public.team_reopen(p_id text, p_no integer, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sheet(p_id, p_no, p_version, array['sent', 'approved']);
  update public.team_sheets set status = 'draft', list = null, sent_at = null, sent_by = null, approved_by = null, approved_no = null, approved_on = null, recorded_by = null, file = null, file_name = null, file_type = null where mission_id = p_id and no = p_no;
  perform private.team_log(p_id, p_no, 'reopened');
end $$;
create function public.team_file(p_id text, p_no integer) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s public.team_sheets;
begin
  perform private.need(private.item_level(p_id) >= 2, 'denied');
  select * into s from public.team_sheets where mission_id = p_id and no = p_no;
  perform private.need(s.file is not null, 'no_file');
  return jsonb_build_object('name', s.file_name, 'type', s.file_type, 'data', translate(encode(s.file, 'base64'), E'\n', ''));
end $$;

revoke execute on function private.sheet(text, integer, integer, text[]), private.team_log(text, integer, text, jsonb), private.post_size(text, text), private.team_list(text, integer), public.team_state(text), public.team_pick(text, integer, integer, jsonb),
  public.team_unpick(text, integer, integer, text), public.team_answer(text, integer, integer, text, text), public.demo_team_notice(text, integer, integer, text[], text, text), public.team_submit(text, integer, integer),
  public.team_approve(text, integer, integer, text, text, date, text, text), public.team_reopen(text, integer, integer), public.team_file(text, integer) from public, anon, authenticated;
grant execute on function public.team_state(text), public.team_pick(text, integer, integer, jsonb), public.team_unpick(text, integer, integer, text), public.team_answer(text, integer, integer, text, text), public.demo_team_notice(text, integer, integer, text[], text, text),
  public.team_submit(text, integer, integer), public.team_approve(text, integer, integer, text, text, date, text, text), public.team_reopen(text, integer, integer), public.team_file(text, integer) to authenticated;
