-- Atranka: kandidatai, jų kelias etapais, dokumentų pateikimas, vienkartinė prisijungimo nuoroda, tapimas nariu.
--
-- Taisyklės:
--  * teisė „atr“: 1 mato kandidatų sąrašą ir etapus, 2 veda atranką (kviečia, tikrina dokumentus), 3 dar ir nustato etapus bei dokumentų sąrašą;
--  * etapus ir dokumentus kiekviena komanda nusistato pati (selection_setup), kode jų nėra;
--  * kandidatas mato tik savo puslapį; tapus nariu jo paskyra lieka ta pati;
--  * įkelta dokumento kopija po patikros pašalinama, nebent komanda nustatė kitaip (keep).

insert into public.modules values ('atr', 6);

-- Vedantis atranką mato svetimus asmens dokumentus, todėl jam irgi privalomas kodas iš telefono
create or replace function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and (r.level = 3 or (r.module = 'atr' and r.level = 2)))
$$;

create table public.selection_setup (team_id text primary key references public.teams(id), data jsonb not null);
create table public.candidates (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  name text not null check (name <> '' and length(name) <= 100),
  role text references public.crew_roles(id),
  -- phone, email, licence_no, note
  data jsonb not null default '{}',
  stage text not null,
  status text not null default 'active' check (status in ('active', 'ended', 'member')),
  user_id uuid unique references public.members(user_id) on delete set null,
  crew_id text unique references public.crew(id),
  -- saugoma tik nuorodos maiša
  invite_hash text unique,
  invite_until timestamptz,
  created_at timestamptz not null default now()
);
create index candidates_team on public.candidates (team_id);
create index candidates_role on public.candidates (role);
create table public.candidate_docs (
  candidate_id text not null references public.candidates(id) on delete cascade,
  doc text not null,
  version integer not null default 1,
  -- sent: laukia patikros, ok: priimta, back: grąžinta, gone: kopija pašalinta, reikia pateikti iš naujo
  status text not null check (status in ('sent', 'ok', 'back', 'gone')),
  answer text not null default '',
  valid_until date,
  comment text not null default '',
  file bytea,
  file_name text not null default '',
  file_type text not null default '',
  sent_at timestamptz,
  checked_on date,
  checked_by text not null default '',
  primary key (candidate_id, doc)
);
create table public.candidate_log (
  id bigint generated always as identity primary key,
  candidate_id text not null references public.candidates(id),
  at timestamptz not null default now(),
  by_name text not null,
  action text not null,
  detail jsonb not null default '{}'
);
create index candidate_log_one on public.candidate_log (candidate_id, id desc);
create trigger candidate_log_locked before update or delete on public.candidate_log for each row execute function private.log_locked();
create trigger candidate_log_locked_all before truncate on public.candidate_log for each statement execute function private.log_locked();

-- Narys ir jo paskyra: kol kas įrašoma tapus nariu iš kandidato
alter table public.crew add column user_id uuid unique references public.members(user_id) on delete set null;
alter table public.invites add column candidate_id text references public.candidates(id);
create index invites_candidate on public.invites (candidate_id);

-- Lietuvos EMT komandos pradinis kelias. Keičiamas Atrankos nustatymuose.
insert into public.selection_setup values ('lt-emt', '{
  "keep": false,
  "stages": [
    {"id": "prasymas", "name": "Prašymas gautas", "info": "Jūsų anketa gauta. Susisieksime dėl kitų žingsnių."},
    {"id": "dokumentai", "name": "Dokumentai", "info": "Pateikite žemiau išvardytus dokumentus. Kiekvieną patikrinsime ir parašysime, jei ką nors reikės pataisyti."},
    {"id": "pokalbis", "name": "Pokalbis", "info": "Pakviesime Jus į pokalbį gyvai arba nuotoliu."},
    {"id": "mokymai", "name": "Įvadiniai mokymai", "info": "24 val. įvadiniai mokymai. Apie datą ir vietą pranešime atskirai."},
    {"id": "anketa", "name": "Nario anketa", "info": "Reikės užpildyti pilną nario anketą."},
    {"id": "pratybos", "name": "Pilnos pratybos", "info": "Dalyvausite pilnose komandos pratybose."},
    {"id": "tvirtinimas", "name": "Tvirtinimas", "info": "Jūsų kandidatūra teikiama GMPT generaliniam direktoriui."}
  ],
  "docs": [
    {"id": "prasymas", "name": "Prašymas tapti komandos nariu", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": "Pasirašytas"},
    {"id": "pasas", "name": "Paso kopija", "stage": "dokumentai", "type": "file", "must": true, "dated": true, "medic": false, "kind": "pasas", "note": "Puslapis su nuotrauka"},
    {"id": "licencija", "name": "Medicinos licencijos numeris", "stage": "dokumentai", "type": "text", "must": true, "dated": false, "medic": true, "kind": "licencija", "note": ""},
    {"id": "vaikai", "name": "QR kodas darbui su vaikais", "stage": "dokumentai", "type": "file", "must": true, "dated": true, "medic": false, "kind": "vaikai", "note": ""},
    {"id": "cv", "name": "CV", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": "cv", "note": ""},
    {"id": "anglu", "name": "Anglų kalbos B1 ar aukštesnio lygio įrodymas", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": ""},
    {"id": "neteistumas", "name": "Neteistumo pažyma", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": ""},
    {"id": "patirtis", "name": "Darbo patirties pažyma", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": "Išduoda darbdavys"},
    {"id": "vairuotojo", "name": "Vairuotojo pažymėjimas", "stage": "dokumentai", "type": "file", "must": false, "dated": true, "medic": false, "kind": "vairuotojo", "note": "Jei turite"}
  ]
}');

-- ============ Pagalbinės ============
create function private.sel_setup(t text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select data from public.selection_setup where team_id = t), '{"keep": false, "stages": [], "docs": []}')
$$;
-- Etapo vieta eilėje; pašalintų etapų būti negali, tai tikrina save_selection
create function private.stage_no(s jsonb, stage text) returns integer language sql immutable set search_path = '' as $$
  select o::int from jsonb_array_elements(s -> 'stages') with ordinality x(e, o) where e ->> 'id' = stage
$$;
create function private.sel_log(c text, act text, d jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  insert into public.candidate_log (candidate_id, by_name, action, detail) values (c, private.name_of(auth.uid()), act, d)
$$;
-- Kandidatui taikomi dokumentai ir jų būsena. all_stages: ir tų etapų, iki kurių dar nenueita
create function private.sel_docs(c public.candidates, s jsonb, all_stages boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(e || jsonb_build_object('status', coalesce(d.status, 'none'), 'version', coalesce(d.version, 0), 'answer', coalesce(d.answer, ''), 'until', d.valid_until,
      'comment', coalesce(d.comment, ''), 'file', d.file is not null, 'file_name', coalesce(d.file_name, ''), 'sent_at', d.sent_at, 'checked', d.checked_on, 'by', coalesce(d.checked_by, '')) order by o), '[]')
  from jsonb_array_elements(s -> 'docs') with ordinality x(e, o)
  left join public.candidate_docs d on d.candidate_id = c.id and d.doc = e ->> 'id'
  where (not (e ->> 'medic')::boolean or exists (select 1 from public.crew_roles r where r.id = c.role and r.medic))
    and (all_stages or private.stage_no(s, e ->> 'stage') <= private.stage_no(s, c.stage))
$$;
create function private.candidate_data(c public.candidates) returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object('name', c.name, 'role', c.role, 'data', c.data)
$$;
create function private.invite_state(c public.candidates) returns text language sql stable set search_path = '' as $$
  select case when c.invite_hash is not null and c.invite_until > now() then 'sent' when c.user_id is not null then 'joined' when c.invite_hash is not null then 'expired' else 'none' end
$$;
-- Eilutė užrakinama, kad du žmonės vienu metu nepadarytų prieštaringų pakeitimų
create function private.my_candidate(p_id text) returns public.candidates language plpgsql security definer set search_path = '' as $$
declare c public.candidates;
begin
  select * into c from public.candidates where id = p_id for update;
  perform private.need(c.id is not null and private.my_level(c.team_id, 'atr') >= 2, 'denied');
  return c;
end $$;
-- Ar tai tik kandidato paskyra: jokių teisių, ne administratorius, viena komanda
create function private.only_candidate(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.rights where user_id = u) and not exists (select 1 from public.item_rights where user_id = u)
     and (select count(*) = 1 and not bool_or(sys) from public.team_people where user_id = u)
$$;

-- ============ Nustatymai ============
create function private.clean_setup(d jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
    or jsonb_typeof(e -> 'must') is distinct from 'boolean' or jsonb_typeof(e -> 'dated') is distinct from 'boolean' or jsonb_typeof(e -> 'medic') is distinct from 'boolean'), 'bad_request');
  perform private.need((select count(distinct e ->> 'id') = count(*) and count(distinct e ->> 'kind') = count(e ->> 'kind') from jsonb_array_elements(d -> 'docs') e), 'bad_kind');
  select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'info', trim(coalesce(e ->> 'info', ''))) order by n) into s from jsonb_array_elements(d -> 'stages') with ordinality x(e, n);
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'note', trim(coalesce(e ->> 'note', '')), 'stage', e ->> 'stage', 'type', e ->> 'type', 'kind', e ->> 'kind',
    'must', e -> 'must', 'dated', e -> 'dated', 'medic', e -> 'medic') order by n), '[]') into o from jsonb_array_elements(d -> 'docs') with ordinality x(e, n);
  return jsonb_build_object('keep', d -> 'keep', 'stages', s, 'docs', o);
end $$;
create function public.save_selection(p_team text, p_from jsonb, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare was jsonb; s jsonb;
begin
  perform private.need(private.my_level(p_team, 'atr') = 3, 'denied');
  perform pg_advisory_xact_lock(859);
  was := private.sel_setup(p_team);
  perform private.need(was = p_from, 'conflict');
  s := private.clean_setup(p);
  if s = was then return; end if;
  perform private.need(not exists (select 1 from public.candidates where team_id = p_team and private.stage_no(s, stage) is null), 'stage_used');
  insert into public.selection_setup values (p_team, s) on conflict (team_id) do update set data = excluded.data;
  -- Nebereikalingų dokumentų kopijos nesaugomos
  update public.candidate_docs d set file = null, status = case when d.status = 'sent' then 'gone' else d.status end from public.candidates c
    where c.id = d.candidate_id and c.team_id = p_team and d.file is not null
      and ((d.status <> 'sent' and not (s ->> 'keep')::boolean) or not exists (select 1 from jsonb_array_elements(s -> 'docs') e where e ->> 'id' = d.doc));
  perform private.log(p_team, auth.uid(), null, 'selection_setup', 'atr', '{}', '');
end $$;

-- ============ Atrankos langas ============
create function public.selection_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'atr'); s jsonb := private.sel_setup(p_team);
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'setup', s, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles), 'medics', (select jsonb_agg(id) from public.crew_roles where medic),
    'kinds', (select jsonb_agg(id order by sort) from public.doc_kinds),
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'status', c.status, 'invite', private.invite_state(c), 'created', c.created_at,
        'docs', (select jsonb_build_object('all', count(*), 'ok', count(*) filter (where d ->> 'status' = 'ok'), 'sent', count(*) filter (where d ->> 'status' = 'sent'))
                 from jsonb_array_elements(private.sel_docs(c, s, false)) d where (d ->> 'must')::boolean or d ->> 'status' <> 'none')) order by c.name)
      from public.candidates c where c.team_id = p_team), '[]'));
end $$;
create function public.candidate_card(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  return jsonb_build_object('id', c.id, 'data', private.candidate_data(c), 'docs', private.sel_docs(c, private.sel_setup(c.team_id), true),
    'invite_until', c.invite_until, 'crew_id', c.crew_id, 'username', (select username from public.members where user_id = c.user_id),
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', q.at, 'by', q.by_name, 'action', q.action, 'detail', q.detail) order by q.id desc) from (select * from public.candidate_log where candidate_id = p_id order by id desc limit 100) q), '[]'));
end $$;
create function private.clean_candidate(d jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
declare r jsonb := '{}'; k text; v text;
begin
  perform private.need(jsonb_typeof(d) = 'object', 'bad_request');
  for k, v in select * from jsonb_each_text(d) loop
    v := trim(coalesce(v, ''));
    perform private.need(k in ('phone', 'email', 'licence_no', 'note') and length(v) <= case k when 'note' then 2000 else 200 end, 'bad_request');
    continue when v = '';
    perform private.need(k <> 'phone' or v ~ '^\+?[0-9][0-9 ()-]{4,24}$', 'bad_phone');
    perform private.need(k <> 'email' or v ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$', 'bad_email');
    r := r || jsonb_build_object(k, v);
  end loop;
  return r;
end $$;
-- p_from: ką žmogus matė prieš keisdamas; naujam kandidatui p_id ir p_from yra null
create function public.save_candidate(p_team text, p_id text, p_from jsonb, p jsonb) returns text language plpgsql security definer set search_path = '' as $$
declare c public.candidates; n text := trim(coalesce(p ->> 'name', '')); r text := nullif(p ->> 'role', ''); d jsonb; i text;
begin
  perform private.need(private.my_level(p_team, 'atr') >= 2, 'denied');
  perform private.need(n <> '' and length(n) <= 100, 'bad_name');
  perform private.need(r is null or exists (select 1 from public.crew_roles where id = r), 'bad_request');
  d := private.clean_candidate(p -> 'data');
  if p_id is null then
    -- Tas pats užraktas kaip save_selection: etapas negali dingti tarp patikros ir įrašymo
    perform pg_advisory_xact_lock(859);
    perform private.need(private.sel_setup(p_team) #>> '{stages,0,id}' is not null, 'no_stages');
    insert into public.candidates (team_id, name, role, data, stage) values (p_team, n, r, d, private.sel_setup(p_team) #>> '{stages,0,id}') returning id into i;
    perform private.sel_log(i, 'created');
    return i;
  end if;
  c := private.my_candidate(p_id);
  perform private.need(c.team_id = p_team, 'denied');
  perform private.need(c.status <> 'member', 'is_member');
  perform private.need(private.candidate_data(c) = p_from, 'conflict');
  if c.name <> n or c.role is distinct from r or c.data <> d then
    update public.candidates set name = n, role = r, data = d where id = p_id;
    perform private.sel_log(p_id, 'edited');
  end if;
  return p_id;
end $$;
create function public.set_candidate_stage(p_id text, p_from text, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates; s jsonb;
begin
  perform pg_advisory_xact_lock(859);
  c := private.my_candidate(p_id); s := private.sel_setup(c.team_id);
  perform private.need(c.status = 'active' and c.stage = p_from, 'conflict');
  perform private.need(private.stage_no(s, p_to) is not null, 'bad_request');
  if p_to = p_from then return; end if;
  update public.candidates set stage = p_to where id = p_id;
  perform private.sel_log(p_id, 'stage', jsonb_build_object('from', s #>> array['stages', (private.stage_no(s, p_from) - 1)::text, 'name'], 'to', s #>> array['stages', (private.stage_no(s, p_to) - 1)::text, 'name']));
end $$;
-- Nutraukus atranką kopijos pašalinamos, nuoroda nustoja galioti, prieiga išjungiama; tęsiant viskas įjungiama
create function public.end_candidate(p_id text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id);
begin
  perform private.need(c.status = case when p_on then 'active' else 'ended' end, 'conflict');
  update public.candidates set status = case when p_on then 'ended' else 'active' end, invite_hash = null, invite_until = null where id = p_id;
  if p_on then
    update public.candidate_docs set file = null, status = case when status = 'sent' then 'gone' else status end, version = version + 1 where candidate_id = p_id and file is not null;
  end if;
  if c.user_id is not null and private.only_candidate(c.user_id) then
    update public.team_people set active = not p_on where team_id = c.team_id and user_id = c.user_id and active = p_on;
    if found then perform private.log(c.team_id, auth.uid(), c.user_id, 'active', null, jsonb_build_object('to', not p_on)); end if;
  end if;
  perform private.sel_log(p_id, case when p_on then 'ended' else 'resumed' end);
end $$;

-- ============ Nuoroda ============
-- Grąžina vienkartinį raktą, jis niekur nesaugomas. Ankstesnė nuoroda nustoja galioti.
create function public.invite_candidate(p_id text) returns text language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  perform private.need(c.status = 'active', 'conflict');
  -- Turinčiam paskyrą nauja nuoroda leidžia susikurti naują slaptažodį, todėl teisių turinčiam žmogui ji neduodama
  perform private.need(c.user_id is null or private.only_candidate(c.user_id), 'has_rights');
  update public.candidates set invite_hash = encode(sha256(convert_to(k, 'UTF8')), 'hex'), invite_until = now() + interval '7 days' where id = p_id;
  perform private.sel_log(p_id, 'invited');
  return k;
end $$;
-- Šias kviečia tik serverio funkcija „team“
create function private.by_invite(p_hash text) returns public.candidates language plpgsql security definer set search_path = '' as $$
declare c public.candidates;
begin
  select * into c from public.candidates where invite_hash = p_hash and invite_until > now() and status = 'active' for update;
  perform private.need(c.id is not null and (c.user_id is null or private.only_candidate(c.user_id)), 'bad_link');
  return c;
end $$;
create function public.join_info(p_hash text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.by_invite(p_hash);
begin
  return jsonb_build_object('name', c.name, 'team', (select name from public.teams where id = c.team_id), 'username', (select username from public.members where user_id = c.user_id));
end $$;
-- Naujam žmogui paruošia leidimą sukurti paskyrą, turinčiam paskyrą grąžina ją (keičiamas tik slaptažodis)
create function public.join_start(p_hash text, p_username text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.by_invite(p_hash);
begin
  if c.user_id is not null then return jsonb_build_object('user_id', c.user_id, 'username', (select username from public.members where user_id = c.user_id)); end if;
  perform private.need(coalesce(p_username, '') ~ '^[a-z0-9][a-z0-9._-]{2,39}$', 'bad_username');
  perform private.need(not exists (select 1 from public.members where username = p_username) and not exists (select 1 from public.invites where username = p_username and candidate_id is distinct from c.id), 'taken');
  insert into public.invites (username, name, team_id, sys, must_change, candidate_id) values (p_username, c.name, c.team_id, false, false, c.id)
  on conflict (username) do update set name = excluded.name;
  return jsonb_build_object('user_id', null, 'username', p_username);
end $$;
create function public.join_reset(p_hash text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.by_invite(p_hash);
begin
  perform private.need(c.user_id is not null, 'bad_link');
  update public.candidates set invite_hash = null, invite_until = null where id = c.id;
  update public.members set must_change = false where user_id = c.user_id;
  insert into public.candidate_log (candidate_id, by_name, action) values (c.id, c.name, 'password');
end $$;
-- Paskyra ir kandidatas susiejami toje pačioje transakcijoje, todėl nuoroda tikrai veikia vieną kartą
create function private.join_candidate() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.candidate_id is null then return null; end if;
  update public.candidates set user_id = (select user_id from public.members where username = old.username), invite_hash = null, invite_until = null
    where id = old.candidate_id and user_id is null and invite_until > now() and status = 'active' and exists (select 1 from public.members where username = old.username);
  if found then insert into public.candidate_log (candidate_id, by_name, action) values (old.candidate_id, old.name, 'joined');
  -- Leidimas pašalintas nesukūrus paskyros (pvz., per silpnas slaptažodis): nuoroda lieka galioti
  elsif exists (select 1 from public.members where username = old.username) then raise exception 'bad_link'; end if;
  return null;
end $$;
-- Vykdoma transakcijos pabaigoje, kai paskyra jau sukurta
create constraint trigger invites_candidate_joined after delete on public.invites deferrable initially deferred for each row execute function private.join_candidate();

-- ============ Dokumentai ============
-- Kopija po patikros nebereikalinga, nebent komanda nustatė ją palikti
create function public.check_candidate_doc(p_id text, p_doc text, p_version integer, p_ok boolean, p_until date, p_comment text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); s jsonb := private.sel_setup(c.team_id); e jsonb; m text := trim(coalesce(p_comment, ''));
begin
  perform private.need(c.status = 'active', 'conflict');
  select d into e from jsonb_array_elements(private.sel_docs(c, s, true)) d where d ->> 'id' = p_doc;
  perform private.need(e is not null and p_ok is not null and length(m) <= 1000, 'bad_request');
  perform private.need((e ->> 'version')::int = p_version, 'conflict');
  perform private.need(p_ok or (m <> '' and e ->> 'status' <> 'none'), 'need_comment');
  perform private.need(not p_ok or not (e ->> 'dated')::boolean or p_until is not null, 'need_date');
  insert into public.candidate_docs (candidate_id, doc, status, valid_until, comment, checked_on, checked_by)
    values (p_id, p_doc, 'ok', p_until, m, private.today(), private.name_of(auth.uid()))
  on conflict (candidate_id, doc) do update set version = candidate_docs.version + 1, status = case when p_ok then 'ok' else 'back' end, valid_until = p_until, comment = m,
    checked_on = private.today(), checked_by = private.name_of(auth.uid()), file = case when p_ok and (s ->> 'keep')::boolean then candidate_docs.file end;
  perform private.sel_log(p_id, case when p_ok then 'doc_ok' else 'doc_back' end, jsonb_build_object('doc', e ->> 'name'));
end $$;
-- Kiekvienas atidarymas įrašomas į žurnalą
create function public.candidate_file(p_id text, p_doc text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); d public.candidate_docs;
begin
  select * into d from public.candidate_docs where candidate_id = p_id and doc = p_doc and file is not null;
  perform private.need(d.doc is not null, 'no_file');
  perform private.sel_log(p_id, 'viewed', jsonb_build_object('doc', (select e ->> 'name' from jsonb_array_elements(private.sel_setup(c.team_id) -> 'docs') e where e ->> 'id' = p_doc)));
  return jsonb_build_object('name', d.file_name, 'type', d.file_type, 'data', translate(encode(d.file, 'base64'), E'\n', ''));
end $$;

-- ============ Kandidato puslapis ============
create function private.me_candidate() returns public.candidates language sql stable security definer set search_path = '' as $$
  select * from public.candidates where user_id = auth.uid() and team_id in (select private.my_teams())
$$;
create function public.my_selection() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb;
begin
  if c.id is null then return null; end if;
  s := private.sel_setup(c.team_id);
  -- Vidinės pastabos ir tikrintojų vardai kandidatui neatiduodami
  return jsonb_build_object('name', c.name, 'team', (select name from public.teams where id = c.team_id), 'role', c.role, 'status', c.status, 'stage', c.stage, 'stages', s -> 'stages', 'keep', s -> 'keep',
    'docs', case when c.status = 'active' then coalesce((select jsonb_agg(d - array['by', 'checked', 'kind', 'medic', 'file'] order by o) from jsonb_array_elements(private.sel_docs(c, s, false)) with ordinality x(d, o)), '[]') else '[]' end);
end $$;
create function public.send_my_doc(p_doc text, p_version integer, p_answer text, p_until date, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates; e jsonb; f bytea; h text; mime text := ''; a text := trim(coalesce(p_answer, ''));
begin
  select * into c from public.candidates where id = (private.me_candidate()).id for update;
  perform private.need(c.status = 'active', 'denied');
  select d into e from jsonb_array_elements(private.sel_docs(c, private.sel_setup(c.team_id), false)) d where d ->> 'id' = p_doc;
  perform private.need(e is not null, 'bad_request');
  perform private.need((e ->> 'version')::int = p_version and e ->> 'status' <> 'ok', 'conflict');
  perform private.need(not (e ->> 'dated')::boolean or p_until is not null, 'need_date');
  if e ->> 'type' = 'text' then
    perform private.need(a <> '' and length(a) <= 500, 'need_answer');
  else
    a := '';
    perform private.need(coalesce(p_data, '') <> '', 'need_file');
    perform private.need(length(p_data) <= 7000000, 'big_file');
    begin f := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
    perform private.need(length(f) <= 5242880, 'big_file');
    -- Tipas nustatomas pagal turinį, ne pagal pavadinimą
    h := encode(substring(f from 1 for 8), 'hex');
    mime := case when h like '255044462d%' then 'application/pdf' when h like 'ffd8ff%' then 'image/jpeg' when h = '89504e470d0a1a0a' then 'image/png' end;
    perform private.need(mime is not null, 'bad_file');
  end if;
  insert into public.candidate_docs (candidate_id, doc, status, answer, valid_until, file, file_name, file_type, sent_at)
    values (c.id, p_doc, 'sent', a, p_until, f, left(coalesce(p_name, ''), 200), mime, now())
  on conflict (candidate_id, doc) do update set version = candidate_docs.version + 1, status = 'sent', answer = excluded.answer, valid_until = excluded.valid_until, comment = '', file = excluded.file,
    file_name = excluded.file_name, file_type = excluded.file_type, sent_at = excluded.sent_at, checked_on = null, checked_by = '';
  perform private.sel_log(c.id, 'doc_sent', jsonb_build_object('doc', e ->> 'name'));
end $$;

-- ============ Tapimas nariu ============
create function public.make_member(p_id text, p_approved_by text, p_approved_on date) returns text language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); s jsonb := private.sel_setup(c.team_id); i text; who text := trim(coalesce(p_approved_by, ''));
begin
  perform private.need(c.status = 'active', 'conflict');
  perform private.need(private.stage_no(s, c.stage) = jsonb_array_length(s -> 'stages'), 'not_last');
  perform private.need(c.role is not null, 'need_role');
  perform private.need(who <> '' and length(who) <= 200 and p_approved_on <= private.today(), 'need_approval');
  insert into public.crew (team_id, name, role, user_id) values (c.team_id, c.name, c.role, c.user_id) returning id into i;
  insert into public.crew_cards values (i, (c.data - 'note') || coalesce((select jsonb_build_object('licence_no', d.answer) from jsonb_array_elements(s -> 'docs') e
    join public.candidate_docs d on d.candidate_id = p_id and d.doc = e ->> 'id' where e ->> 'kind' = 'licencija' and e ->> 'type' = 'text' and d.status = 'ok' and d.answer <> '' and length(d.answer) <= 200), '{}'));
  insert into public.crew_docs (crew_id, kind, valid_until, checked_on, checked_by)
    select i, e ->> 'kind', d.valid_until, d.checked_on, d.checked_by from jsonb_array_elements(s -> 'docs') e
    join public.candidate_docs d on d.candidate_id = p_id and d.doc = e ->> 'id' where e ->> 'kind' is not null and d.status = 'ok';
  update public.candidates set status = 'member', crew_id = i, invite_hash = null, invite_until = null where id = p_id;
  update public.candidate_docs set file = null where candidate_id = p_id and file is not null and not (s ->> 'keep')::boolean;
  perform private.sel_log(p_id, 'member', jsonb_build_object('by', who, 'on', p_approved_on));
  return i;
end $$;

alter table public.selection_setup enable row level security;
alter table public.candidates enable row level security;
alter table public.candidate_docs enable row level security;
alter table public.candidate_log enable row level security;
revoke all on public.selection_setup, public.candidates, public.candidate_docs, public.candidate_log from anon, authenticated;
revoke execute on function private.sel_setup(text), private.stage_no(jsonb, text), private.sel_log(text, text, jsonb), private.sel_docs(public.candidates, jsonb, boolean), private.candidate_data(public.candidates),
  private.invite_state(public.candidates), private.my_candidate(text), private.only_candidate(uuid), private.clean_setup(jsonb), private.clean_candidate(jsonb), private.by_invite(text), private.join_candidate(), private.me_candidate(),
  public.save_selection(text, jsonb, jsonb), public.selection_list(text), public.candidate_card(text), public.save_candidate(text, text, jsonb, jsonb), public.set_candidate_stage(text, text, text), public.end_candidate(text, boolean),
  public.invite_candidate(text), public.join_info(text), public.join_start(text, text), public.join_reset(text), public.check_candidate_doc(text, text, integer, boolean, date, text), public.candidate_file(text, text),
  public.my_selection(), public.send_my_doc(text, integer, text, date, text, text), public.make_member(text, text, date) from public, anon, authenticated;
grant execute on function public.save_selection(text, jsonb, jsonb), public.selection_list(text), public.candidate_card(text), public.save_candidate(text, text, jsonb, jsonb), public.set_candidate_stage(text, text, text),
  public.end_candidate(text, boolean), public.invite_candidate(text), public.check_candidate_doc(text, text, integer, boolean, date, text), public.candidate_file(text, text), public.my_selection(),
  public.send_my_doc(text, integer, text, date, text, text), public.make_member(text, text, date) to authenticated;
grant execute on function public.join_info(text), public.join_start(text, text), public.join_reset(text) to service_role;
