-- Pokalbis su kandidatu: ar jo reikia, kada ir kas kalbina, kas pažymėta po pokalbio, klausimų šablonas.
-- Paleidžiama vieną kartą po 20270706000000_pradzios_misijos.sql.
--
-- Taisyklės:
--  * kuriame etape vyksta pokalbis ir ko klausiama, nustato komanda (selection_setup: talk_stage, talk);
--  * planuoja ir vertina vedantys atranką (atr 2), kalbinti gali tik jie, nes kiti kandidato kortelės nemato;
--  * kandidatas mato laiką, vietą ir kas kalbins, bet ne įvertinimą, išvadą ar priežastį, kodėl pokalbio nereikia;
--  * nutraukus atranką pokalbio įrašai ištrinami, lieka tik išvada.

create table public.interviews (
  candidate_id text primary key references public.candidates(id) on delete cascade,
  version integer not null default 1,
  -- skip: nereikia, planned: suplanuotas, missed: neįvyko, done: įvyko
  status text not null check (status in ('skip', 'planned', 'missed', 'done')),
  reason text not null default '',
  at timestamptz,
  minutes integer not null default 45 check (minutes between 5 and 480),
  remote boolean not null default false,
  place text not null default '',
  people uuid[] not null default '{}',
  names text[] not null default '{}',
  others text not null default '',
  -- [{id, name, mark: good | doubt | bad | null, note}]: temos vardas įrašomas, kad pakeitus šabloną senas įvertinimas liktų suprantamas
  marks jsonb not null default '[]',
  summary text not null default '',
  clarify text not null default '',
  outcome text check (outcome in ('yes', 'maybe', 'no')),
  done_by text not null default '',
  done_at timestamptz,
  check (status in ('skip', 'missed') or at is not null),
  check (status <> 'done' or outcome is not null)
);
create index interviews_at on public.interviews (at) where status = 'planned';
alter table public.interviews enable row level security;
revoke all on public.interviews from public, anon, authenticated;

-- ============ Šablonas ============
-- Siūlomas šablonas: nauja komanda gali jį įsikelti nustatymuose ir pakeisti
create function private.talk_template() returns jsonb language sql immutable set search_path = '' as $$
  select '[
    {"id": "motyvacija", "name": "Motyvacija", "ask": "Kodėl norite į komandą? Kaip įsivaizduojate jos darbą misijoje?"},
    {"id": "patirtis", "name": "Profesinė patirtis ir ribos", "ask": "Ką darote savarankiškai, o kada kviečiatės pagalbos?"},
    {"id": "isvykimas", "name": "Galimybė išvykti", "ask": "Ar galėtumėte išvykti per 48–72 valandas? Ar išleistų darbdavys? Kiek ilgiausiai galėtumėte būti išvykę?"},
    {"id": "salygos", "name": "Darbas sunkiomis sąlygomis", "ask": "Papasakokite apie atvejį, kai trūko priemonių ar sąlygų. Ką darėte?"},
    {"id": "komanda", "name": "Darbas komandoje", "ask": "Papasakokite apie nesutarimą komandoje. Kaip jį išsprendėte? Ką darote, kai nepritariate vadovo sprendimui?"},
    {"id": "itampa", "name": "Įtampa ir atsigavimas", "ask": "Kokia darbo situacija buvo sunkiausia? Kas padėjo atsigauti?"},
    {"id": "saugumas", "name": "Saugumas", "ask": "Žmogui skubiai reikia pagalbos, bet vieta nesaugi. Ką darysite?"},
    {"id": "etika", "name": "Kita kultūra, etika ir viešumas", "ask": "Kaip elgsitės, jei vietos papročiai kitokie nei Jūsų? Ką iš misijos galima fotografuoti ir skelbti?"},
    {"id": "anglu", "name": "Anglų kalba", "ask": "Kelias minutes kalbėkitės angliškai, pavyzdžiui: Tell us about your work. How would you hand over a patient to another team?"},
    {"id": "igudziai", "name": "Kiti įgūdžiai", "ask": "Vairavimas, kitos kalbos, technika, ryšys, logistika. Kuo dar galėtumėte padėti?"},
    {"id": "klausimai", "name": "Kandidato klausimai", "ask": "Ko norėtumėte paklausti mūsų?"}
  ]'::jsonb
$$;
create or replace function private.sel_setup(t text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select data from public.selection_setup where team_id = t), '{"keep": false, "stages": [], "docs": [], "form_stage": null, "form": {"consent": "", "sections": []}, "talk_stage": null, "talk": []}')
$$;
create or replace function private.clean_setup(d jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb; o jsonb; q jsonb := coalesce(d -> 'talk', '[]');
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
  perform private.need(not exists (select 1 from jsonb_array_elements(d -> 'docs') e where e -> 'paper' is not null and e -> 'paper' <> 'null' and (e ->> 'type' <> 'file' or not private.paper_ok(e -> 'paper'))), 'bad_paper');
  select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'info', trim(coalesce(e ->> 'info', ''))) order by n) into s from jsonb_array_elements(d -> 'stages') with ordinality x(e, n);
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'note', trim(coalesce(e ->> 'note', '')), 'stage', e ->> 'stage', 'type', e ->> 'type', 'kind', e ->> 'kind',
    'must', e -> 'must', 'dated', e -> 'dated', 'medic', e -> 'medic')
    || case when e ->> 'from' is null then '{}' else jsonb_build_object('from', (e ->> 'from')::date) end
    || case when coalesce(e -> 'paper', 'null') = 'null' then '{}' else jsonb_build_object('paper', e -> 'paper') end order by n), '[]') into o from jsonb_array_elements(d -> 'docs') with ordinality x(e, n);
  perform private.need(d ->> 'form_stage' is null or private.stage_no(d, d ->> 'form_stage') is not null, 'bad_request');
  perform private.need(d ->> 'talk_stage' is null or private.stage_no(d, d ->> 'talk_stage') is not null, 'bad_request');
  perform private.need(jsonb_typeof(q) = 'array' and jsonb_array_length(q) <= 30, 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(q) e where coalesce(e ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$')
    and (select count(distinct e ->> 'id') = count(*) from jsonb_array_elements(q) e), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(q) e where length(trim(coalesce(e ->> 'name', ''))) not between 1 and 120 or length(coalesce(e ->> 'ask', '')) > 1000), 'bad_talk');
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'ask', trim(coalesce(e ->> 'ask', ''))) order by n), '[]') into q from jsonb_array_elements(q) with ordinality x(e, n);
  return jsonb_build_object('keep', d -> 'keep', 'stages', s, 'docs', o, 'form_stage', d ->> 'form_stage', 'form', private.clean_form(d -> 'form'), 'talk_stage', d ->> 'talk_stage', 'talk', q);
end $$;

-- Komandoms, kurios jau turi pokalbio etapą, šablonas įjungiamas iš karto
update public.selection_setup set data = data || case when private.stage_no(data, 'pokalbis') is null then '{"talk_stage": null, "talk": []}' else jsonb_build_object('talk_stage', 'pokalbis', 'talk', private.talk_template()) end;

-- ============ Veiksmai ============
-- Kas gali kalbinti: vedantys atranką
create function private.talk_people(t text) returns table (id uuid, name text) language sql stable security definer set search_path = '' as $$
  select r.user_id, private.name_of(r.user_id) from public.rights r join public.team_people p using (team_id, user_id) where r.team_id = t and r.module = 'atr' and r.level >= 2 and p.active
$$;
-- Kandidatas užrakinamas my_candidate, todėl dviejų žmonių pakeitimai nesusimaišo
create function private.talk_open(p_id text, p_version integer) returns public.interviews language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); i public.interviews;
begin
  perform private.need(c.status = 'active' and private.sel_setup(c.team_id) ->> 'talk_stage' is not null, 'conflict');
  select * into i from public.interviews where candidate_id = p_id;
  perform private.need(coalesce(i.version, 0) = p_version, 'conflict');
  return i;
end $$;
create function public.plan_talk(p_id text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare was public.interviews := private.talk_open(p_id, p_version); t text := (select team_id from public.candidates where id = p_id);
  w timestamptz; m integer; who uuid[]; n text[]; pl text := trim(coalesce(p ->> 'place', '')); o text := trim(coalesce(p ->> 'others', ''));
begin
  perform private.need(pg_input_is_valid(coalesce(p ->> 'at', ''), 'timestamptz') and coalesce(p ->> 'at', '') ~ '^20\d\d-', 'need_time');
  perform private.need(coalesce(p ->> 'minutes', '') ~ '^\d{1,3}$' and jsonb_typeof(p -> 'remote') = 'boolean' and jsonb_typeof(p -> 'people') = 'array' and length(pl) <= 500 and length(o) <= 200, 'bad_request');
  w := (p ->> 'at')::timestamptz; m := (p ->> 'minutes')::integer;
  perform private.need(m between 5 and 480, 'bad_request');
  select array_agg(x.id order by x.name), array_agg(x.name order by x.name) into who, n from private.talk_people(t) x where x.id::text in (select jsonb_array_elements_text(p -> 'people'));
  perform private.need(who is not null, 'need_people');
  perform private.need(cardinality(who) = (select count(distinct x) from jsonb_array_elements_text(p -> 'people') x), 'bad_people');
  -- Tas pats žmogus negali kalbinti dviejų kandidatų vienu metu
  perform pg_advisory_xact_lock(860);
  perform private.need(not exists (select 1 from public.interviews i join public.candidates c on c.id = i.candidate_id where c.team_id = t and c.status = 'active' and i.candidate_id <> p_id and i.status = 'planned' and i.people && who
    and tstzrange(i.at, i.at + make_interval(mins => i.minutes)) && tstzrange(w, w + make_interval(mins => m))), 'talk_busy');
  insert into public.interviews (candidate_id, status, at, minutes, remote, place, people, names, others) values (p_id, 'planned', w, m, (p ->> 'remote')::boolean, pl, who, n, o)
    on conflict (candidate_id) do update set version = interviews.version + 1, status = 'planned', reason = '', at = w, minutes = m, remote = excluded.remote, place = pl, people = who, names = n, others = o;
  perform private.sel_log(p_id, case when was.status = 'planned' then 'talk_moved' else 'talk_planned' end, jsonb_build_object('at', w));
end $$;
create function public.skip_talk(p_id text, p_version integer, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare was public.interviews := private.talk_open(p_id, p_version); r text := trim(coalesce(p_reason, ''));
begin
  perform private.need(was.status is distinct from 'done', 'conflict');
  perform private.need(length(r) between 1 and 500, 'need_reason');
  insert into public.interviews (candidate_id, status, reason) values (p_id, 'skip', r) on conflict (candidate_id) do update set version = interviews.version + 1, status = 'skip', reason = r;
  perform private.sel_log(p_id, 'talk_skip');
end $$;
create function public.miss_talk(p_id text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare was public.interviews := private.talk_open(p_id, p_version);
begin
  perform private.need(was.status = 'planned', 'conflict');
  update public.interviews set version = version + 1, status = 'missed' where candidate_id = p_id;
  perform private.sel_log(p_id, 'talk_missed');
end $$;
-- p_done false: užrašai įrašomi, bet pokalbis dar nebaigtas
create function public.save_talk(p_id text, p_version integer, p jsonb, p_done boolean) returns integer language plpgsql security definer set search_path = '' as $$
declare was public.interviews := private.talk_open(p_id, p_version); k jsonb := p -> 'marks'; r text := nullif(p ->> 'outcome', ''); s text := trim(coalesce(p ->> 'summary', '')); l text := trim(coalesce(p ->> 'clarify', ''));
begin
  perform private.need(was.status in ('planned', 'done') and p_done is not null and (p_done or was.status = 'planned'), 'conflict');
  perform private.need(jsonb_typeof(k) = 'array' and jsonb_array_length(k) <= 30 and length(s) <= 4000 and length(l) <= 2000 and (r is null or r in ('yes', 'maybe', 'no')), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(k) e where coalesce(e ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$' or length(coalesce(e ->> 'name', '')) not between 1 and 120
    or coalesce(e ->> 'mark', 'good') not in ('good', 'doubt', 'bad') or length(coalesce(e ->> 'note', '')) > 1000), 'bad_request');
  perform private.need(not p_done or s <> '', 'need_summary');
  perform private.need(not p_done or r is not null, 'need_outcome');
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', e ->> 'name', 'mark', e ->> 'mark', 'note', trim(coalesce(e ->> 'note', ''))) order by n), '[]') into k from jsonb_array_elements(k) with ordinality x(e, n);
  update public.interviews set version = version + 1, marks = k, summary = s, clarify = l, outcome = r, status = case when p_done then 'done' else status end,
    done_by = case when p_done then private.name_of(auth.uid()) else done_by end, done_at = case when p_done then now() else done_at end where candidate_id = p_id;
  if p_done then perform private.sel_log(p_id, case when was.status = 'done' then 'talk_edited' else 'talk_done' end); end if;
  return was.version + 1;
end $$;

-- ============ Kur pokalbis matomas ============
create or replace function public.candidate_card(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  return jsonb_build_object('id', c.id, 'data', private.candidate_data(c), 'docs', private.sel_docs(c, private.sel_setup(c.team_id), true),
    'form', private.form_state(c, private.sel_setup(c.team_id)), 'form_no', coalesce((select version from public.member_forms where candidate_id = c.id), 0), 'invite_until', c.invite_until,
    'talk', (select to_jsonb(i) - 'candidate_id' from public.interviews i where i.candidate_id = c.id), 'talk_people', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'me', x.id = auth.uid()) order by x.name), '[]') from private.talk_people(c.team_id) x), 'crew_id', c.crew_id, 'username', (select username from public.members where user_id = c.user_id),
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', q.at, 'by', q.by_name, 'action', q.action, 'detail', q.detail) order by q.id desc) from (select * from public.candidate_log where candidate_id = p_id order by id desc limit 100) q), '[]'));
end $$;
create or replace function public.selection_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'atr'); s jsonb := private.sel_setup(p_team);
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'setup', s, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles), 'medics', (select jsonb_agg(id) from public.crew_roles where medic),
    'kinds', (select jsonb_agg(id order by sort) from private.team_kinds(p_team)), 'kind_names', private.kind_names(p_team), 'talk_template', case when l = 3 then private.talk_template() end,
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'status', c.status, 'invite', private.invite_state(c), 'created', c.created_at, 'form', private.form_state(c, s),
        'talk', (select jsonb_build_object('status', i.status, 'at', i.at) from public.interviews i where i.candidate_id = c.id),
        'docs', (select jsonb_build_object('all', count(*), 'ok', count(*) filter (where d ->> 'status' = 'ok'), 'sent', count(*) filter (where d ->> 'status' = 'sent'))
                 from jsonb_array_elements(private.sel_docs(c, s, false)) d where (d ->> 'must')::boolean or d ->> 'status' <> 'none')) order by c.name)
      from public.candidates c where c.team_id = p_team), '[]'));
end $$;
create or replace function public.my_selection() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb;
begin
  if c.id is null then return null; end if;
  s := private.sel_setup(c.team_id);
  -- Vidinės pastabos ir tikrintojų vardai kandidatui neatiduodami
  return jsonb_build_object('name', c.name, 'team', (select name from public.teams where id = c.team_id), 'role', c.role, 'status', c.status, 'stage', c.stage, 'stages', s -> 'stages', 'keep', s -> 'keep',
    'start', (c.data - 'note'),
    'talk', (select jsonb_build_object('status', i.status, 'version', i.version, 'at', i.at, 'minutes', i.minutes, 'remote', i.remote, 'place', i.place, 'names', to_jsonb(i.names), 'others', i.others)
      from public.interviews i where i.candidate_id = c.id and c.status = 'active' and s ->> 'talk_stage' is not null and i.status <> 'skip'),
    'form', case when c.status = 'active' then private.form_state(c, s) end, 'form_comment', (select comment from public.member_forms where candidate_id = c.id and status in ('draft', 'back')), 'form_parts', jsonb_array_length(s #> '{form,sections}'),
    'docs', case when c.status = 'active' then coalesce((select jsonb_agg(d - array['by', 'checked', 'kind', 'medic', 'file'] order by o) from jsonb_array_elements(private.sel_docs(c, s, false)) with ordinality x(d, o)), '[]') else '[]' end);
end $$;
create or replace function public.end_candidate(p_id text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id);
begin
  perform private.need(c.status = case when p_on then 'active' else 'ended' end, 'conflict');
  update public.candidates set status = case when p_on then 'ended' else 'active' end, invite_hash = null, invite_until = null where id = p_id;
  if p_on then
    update public.candidate_docs set file = null, status = case when status = 'sent' then 'gone' else status end, version = version + 1 where candidate_id = p_id and file is not null;
    update public.member_forms set data = '{}', sealed = null, sealed_health = null, status = 'draft', version = version + 1 where candidate_id = p_id;
    update public.interviews set version = version + 1, status = case when status = 'planned' then 'missed' else status end, marks = '[]', summary = '', clarify = '', reason = '', place = '', others = '' where candidate_id = p_id;
  end if;
  if c.user_id is not null and private.only_candidate(c.user_id) then
    update public.team_people set active = not p_on where team_id = c.team_id and user_id = c.user_id and active = p_on;
    if found then perform private.log(c.team_id, auth.uid(), c.user_id, 'active', null, jsonb_build_object('to', not p_on)); end if;
  end if;
  perform private.sel_log(p_id, case when p_on then 'ended' else 'resumed' end);
end $$;
create or replace function private.home_days(p_team text, c public.crew) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare t date := private.today(); e date := t + 13; z text := 'Europe/Vilnius'; v_kom boolean := private.my_level(p_team, 'kom') >= 1; v_inv boolean := private.my_level(p_team, 'inv') >= 1; seen boolean := private.inv_controlled(p_team); res jsonb; undated integer;
begin
  with ms as materialized (
    select m.id, i.name, m.stage, m.requested_at, private.item_level(m.id) >= 2 edit from public.missions m join public.module_items i on i.id = m.id
    where i.team_id = p_team and m.stage <> 'po' and m.id in (select private.my_items('mis', 1))
  ), tasks as (
    select k.*, ms.name mission, ms.edit or private.my_task(k) edit, ms.id link from public.trip_tasks k join ms on ms.id = k.mission_id where k.active and k.state <> 'skip'
    -- man paskirtas darbas rodomas ir tada, kai pačios misijos nematau; nuorodos (link) tada nėra
    union all select k.*, i.name, true, null::text from public.trip_tasks k join public.missions m on m.id = k.mission_id join public.module_items i on i.id = m.id
      where i.team_id = p_team and m.stage <> 'po' and k.active and k.state <> 'skip' and k.owner_id = c.id and k.mission_id not in (select id from ms) and private.my_task(k)
  ), docs as materialized (
    select (d ->> 'until')::date until from public.crew x cross join lateral jsonb_array_elements(private.member_docs(x)) d where v_kom and x.team_id = p_team and x.active and d ->> 'until' is not null
  ), lots as materialized (
    select l.expires from public.inv_lots l join public.inv_products p on p.id = l.product_id where v_inv and l.team_id = p_team and l.qty > 0 and l.expires <= e and (seen or not p.controlled)
  ), own as (
    -- name ir „laukiama“ (dokumentas bus privalomas nuo from) atsiras su Personalo administravimu; iki tol jie tušti
    select d ->> 'kind' kind, nullif(d ->> 'name', '') name, d ->> 'state' = 'laukiama' need, (case when d ->> 'state' = 'laukiama' then d ->> 'from' else d ->> 'until' end)::date until
    from jsonb_array_elements(case when c.id is null then '[]' else private.member_docs(c) end) d
  ), rows as (
    select greatest(due, t) d, 'mis' module, jsonb_strip_nulls(jsonb_build_object('k', 'task', 'text', name, 'place', mission, 'ref', link, 'no', no, 'id', id, 'ver', version, 'edit', edit, 'done', state = 'done', 'me', owner_id = c.id, 'late', case when due < t and state <> 'done' then due end)) x
      -- padaryta vėluojanti eilutė iki dienos pabaigos lieka, kad pažymėjus ji nedingtų iš akių
      from tasks where due <= e and (due >= t or state <> 'done' or (at at time zone z)::date = t)
    union all select (g.depart_at at time zone z)::date, 'mis', jsonb_build_object('k', 'go', 'what', g.what, 'text', g.origin || ' – ' || g.target, 'at', g.depart_at, 'place', ms.name, 'ref', ms.id, 'no', g.no)
      from public.trip_legs g join ms on ms.id = g.mission_id where not g.cancelled and g.left_at is null and (g.depart_at at time zone z)::date between t and e
    union all select q.d, 'mis', jsonb_build_object('k', q.k, 'no', r.no, 'place', ms.name, 'ref', ms.id)
      from public.rotations r join ms on ms.id = r.mission_id cross join lateral (values (r.starts_on, 'from'), (r.ends_on, 'to')) q(d, k) where q.d between t and e
    union all select ((requested_at + interval '72 hours') at time zone z)::date, 'mis', jsonb_build_object('k', 'limit', 'at', requested_at + interval '72 hours', 'place', name, 'ref', id)
      from ms where stage in ('pranesimas', 'mobilizacija') and ((requested_at + interval '72 hours') at time zone z)::date between t and e
    union all select (i.at at time zone z)::date, 'atr', jsonb_build_object('k', 'talk', 'at', i.at, 'text', q.name, 'place', i.place, 'remote', i.remote, 'ref', q.id, 'me', coalesce(auth.uid() = any (i.people), false))
      from public.interviews i join public.candidates q on q.id = i.candidate_id where q.team_id = p_team and private.my_level(p_team, 'atr') >= 2 and q.status = 'active' and i.status = 'planned' and (i.at at time zone z)::date between t and e
    union all select greatest(until, t), 'kom', jsonb_strip_nulls(jsonb_build_object('k', 'docs', 'n', count(*), 'late', min(until) filter (where until < t))) from docs where until <= e group by greatest(until, t), until < t
    union all select greatest(expires, t), 'inv', jsonb_strip_nulls(jsonb_build_object('k', 'lots', 'n', count(*), 'late', min(expires) filter (where expires < t))) from lots group by greatest(expires, t), expires < t
    union all select greatest(until, t), 'man', jsonb_strip_nulls(jsonb_build_object('k', case when need then 'need' else 'own' end, 'kind', kind, 'text', name, 'late', case when until < t then until end)) from own where until <= e
  )
  select jsonb_agg(jsonb_build_object('d', d, 'mod', module) || x order by d, module, x ->> 'late', x ->> 'text'), (select count(*) from tasks where due is null and state <> 'done') into res, undated from rows;
  return jsonb_build_object('today', t, 'items', coalesce(res, '[]'), 'undated', undated);
end $$;
-- Pokalbiai: mano suplanuoti (due – laikas praėjo, trūksta rezultato) ir kandidatai, dėl kurių pokalbio dar nenuspręsta (plan)
create function private.work_talks(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', c.id, 'name', c.name, 'at', i.at, 'minutes', i.minutes, 'remote', i.remote, 'place', i.place, 'plan', i.status is distinct from 'planned', 'missed', i.status = 'missed',
      'due', i.status = 'planned' and i.at + make_interval(mins => i.minutes) <= now())) order by i.status is distinct from 'planned', i.at, c.name), '[]')
  from public.candidates c left join (select candidate_id, status, people, minutes, case when status = 'planned' then at end at, case when status = 'planned' then place end place, case when status = 'planned' then remote end remote from public.interviews) i on i.candidate_id = c.id
  where c.team_id = p_team and c.status = 'active' and (i.status = 'planned' and auth.uid() = any (i.people) and private.sel_setup(p_team) ->> 'talk_stage' is not null
    or (i.status is null or i.status = 'missed') and c.stage = private.sel_setup(p_team) ->> 'talk_stage')
$$;
create or replace function public.my_work(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  return jsonb_strip_nulls(jsonb_build_object('atr', case when private.my_level(p_team, 'atr') >= 2 then private.work_selection(p_team) end, 'talks', case when private.my_level(p_team, 'atr') >= 2 then nullif(private.work_talks(p_team), '[]') end, 'tasks', private.work_tasks(p_team)));
end $$;

revoke execute on function private.talk_template(), private.talk_people(text), private.talk_open(text, integer), private.work_talks(text), public.plan_talk(text, integer, jsonb), public.skip_talk(text, integer, text), public.miss_talk(text, integer),
  public.save_talk(text, integer, jsonb, boolean) from public, anon, authenticated;
grant execute on function public.plan_talk(text, integer, jsonb), public.skip_talk(text, integer, text), public.miss_talk(text, integer), public.save_talk(text, integer, jsonb, boolean) to authenticated;
