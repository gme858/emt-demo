-- „Mano profilis“: narys mato savo kortelę, pats taiso kontaktus ir pateikia naujus dokumentus.
-- Paleidžiama vieną kartą po 20270806000000_uzduotis_keliems.sql. Prieš tai įdiegti funkciją saugykla (send_my_crew_doc, crew_sent_file).
--
-- Taisyklės:
--  * narys mato ir keičia tik kortelę, su kuria susieta jo paskyra (crew.user_id); vardą, pareigas ir licencijos numerį keičia Personalas;
--  * pateiktas dokumentas negalioja, kol jo nepriėmė galintis atidaryti kopiją (private.can_open_file); iki tol lieka galioti ankstesnis;
--  * įkelto failo narys atidaryti nebegali, bet gali pateikti kitą arba atsiimti;
--  * artimųjų kontaktų išsaugojimas laikomas kasmetiniu jų patvirtinimu.
-- Atskira lentelė, o ne crew_docs stulpeliai: juos tikrina misijos serveris (deze.version).

create table public.crew_doc_sends (
  -- pateikus iš naujo numeris pasikeičia, todėl tikrinantis negali priimti kito failo, nei matė
  id uuid primary key default gen_random_uuid(),
  crew_id text not null references public.crew(id),
  -- kind null: kitas dokumentas, tada title pasako, koks
  kind text references public.doc_kinds(id),
  title text not null default '' check (length(title) <= 120),
  status text not null default 'sent' check (status in ('sent', 'back', 'done')),
  valid_until date,
  name text not null default '',
  data bytea check (data is null or private.sealed_type(data) is not null),
  comment text not null default '' check (length(comment) <= 1000),
  sent_at timestamptz not null default now(),
  check (kind is not null or title <> ''),
  check ((status = 'sent') = (data is not null))
);
create unique index crew_doc_sends_kind on public.crew_doc_sends (crew_id, kind) where kind is not null;
create index crew_doc_sends_open on public.crew_doc_sends (crew_id) where status <> 'done';
alter table public.crew_doc_sends enable row level security;
revoke all on public.crew_doc_sends from anon, authenticated;

create function private.me_crew() returns public.crew language sql stable security definer set search_path = '' as $$
  select * from public.crew where user_id = auth.uid() and active and team_id in (select private.my_teams()) and private.module_on(team_id, 'kom')
$$;
create function private.own_fields() returns text[] language sql immutable set search_path = '' as $$
  select array['phone', 'email', 'workplace', 'position', 'langs', 'kin1_name', 'kin1_rel', 'kin1_phone', 'kin2_name', 'kin2_rel', 'kin2_phone']
$$;
create function private.send_log(s public.crew_doc_sends, what text) returns void language sql security definer set search_path = '' as $$
  insert into public.crew_log (crew_id, by_name, action, detail) values (s.crew_id, private.name_of(auth.uid()), 'edited', jsonb_build_object(what, jsonb_build_object('kind', s.kind, 'title', s.title)))
$$;

/* ---------- pats narys ---------- */
create function public.my_profile() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew := private.me_crew();
begin
  if c.id is null then return null; end if;
  -- Tikrintojų vardai ir failų turinys nariui neatiduodami
  return jsonb_build_object('name', c.name, 'role', c.role, 'also', to_jsonb(c.also), 'team', (select name from public.teams where id = c.team_id), 'ok', private.docs_ok(c), 'today', private.today(),
    'card', coalesce((select data from public.crew_cards where crew_id = c.id), '{}'),
    'docs', (select coalesce(jsonb_agg((d - 'by') || jsonb_build_object('filed', k.filed, 'health', k.health, 'files', (select count(*) from public.crew_files f where f.crew_id = c.id and f.kind = k.id)) order by o), '[]')
      from jsonb_array_elements(private.member_docs(c)) with ordinality x(d, o) join public.doc_kinds k on k.id = d ->> 'kind'),
    'others', (select coalesce(jsonb_agg(jsonb_build_object('title', f.title, 'at', f.at) order by f.at), '[]') from public.crew_files f where f.crew_id = c.id and f.kind is null),
    'sends', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'kind', s.kind, 'title', s.title, 'status', s.status, 'until', s.valid_until, 'file', s.name, 'comment', s.comment, 'at', s.sent_at) order by s.sent_at), '[]')
      from public.crew_doc_sends s where s.crew_id = c.id and s.status <> 'done'));
end $$;

-- p_from – kortelė, kurią žmogus matė; p_part: contacts arba kin
create function public.save_my_card(p_from jsonb, p_part text, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew; was jsonb; own text[]; next jsonb;
begin
  select * into c from public.crew where id = (private.me_crew()).id for update;
  perform private.need(c.id is not null, 'denied');
  perform private.need(p_part in ('contacts', 'kin') and jsonb_typeof(p) = 'object', 'bad_request');
  select array_agg(f) into own from unnest(private.own_fields()) f where (f like 'kin%') = (p_part = 'kin');
  perform private.need(not exists (select 1 from jsonb_object_keys(p) k where k <> all (own)), 'bad_request');
  was := coalesce((select data from public.crew_cards where crew_id = c.id), '{}');
  perform private.need(was = p_from, 'conflict');
  next := private.clean_card(p);
  perform private.need(p_part <> 'kin' or (next ? 'kin1_name' and next ? 'kin1_phone'), 'need_kin');
  insert into public.crew_cards (crew_id, data) values (c.id, (was - own) || next) on conflict (crew_id) do update set data = excluded.data;
  if p_part = 'kin' and exists (select 1 from private.team_kinds(c.team_id) where id = 'kontaktai') then
    insert into public.crew_docs (crew_id, kind, checked_on, checked_by) values (c.id, 'kontaktai', private.today(), private.name_of(auth.uid()))
    on conflict (crew_id, kind) do update set valid_until = null, checked_on = excluded.checked_on, checked_by = excluded.checked_by;
  end if;
end $$;

-- p_from – ankstesnio pateikimo numeris (null, jei nebuvo); p_kind null – kitas dokumentas su pavadinimu
create function public.send_my_crew_doc(p_from uuid, p_kind text, p_title text, p_until date, p_name text, p_data text) returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.crew; k public.doc_kinds; s public.crew_doc_sends; b bytea; n text := case when p_kind is null then trim(coalesce(p_title, '')) else '' end;
begin
  select * into c from public.crew where id = (private.me_crew()).id for update;
  perform private.need(c.id is not null, 'denied');
  if p_kind is null then
    perform private.need(length(n) between 1 and 120, 'need_title');
    if p_from is not null then select * into s from public.crew_doc_sends where id = p_from and crew_id = c.id and kind is null and status <> 'done'; perform private.need(s.id is not null, 'conflict'); end if;
    perform private.need(s.id is not null or (select count(*) < 10 from public.crew_doc_sends where crew_id = c.id and kind is null and status <> 'done'), 'many_files');
  else
    select q.* into k from private.team_kinds(c.team_id) q join public.crew_roles r on r.id = c.role where q.id = p_kind and q.filed and (r.medic or not q.medic);
    perform private.need(k.id is not null, 'bad_request');
    select * into s from public.crew_doc_sends where crew_id = c.id and kind = p_kind;
    perform private.need((case when s.status <> 'done' then s.id end) is not distinct from p_from, 'conflict');
    perform private.need(k.yearly or not k.dated or p_until is not null, 'need_date');
    perform private.need(p_until is null or p_until >= private.today(), 'old_until');
  end if;
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880 + 37, 'big_file');
  perform private.need(private.sealed_type(b) is not null, 'bad_file');
  if s.id is null then
    insert into public.crew_doc_sends (crew_id, kind, title, valid_until, name, data) values (c.id, p_kind, n, case when not k.yearly then p_until end, left(coalesce(p_name, ''), 200), b) returning * into s;
  else
    update public.crew_doc_sends set id = gen_random_uuid(), title = n, status = 'sent', valid_until = case when not k.yearly then p_until end, name = left(coalesce(p_name, ''), 200), data = b, comment = '', sent_at = now() where id = s.id returning * into s;
  end if;
  perform private.send_log(s, 'sent');
  return s.id;
end $$;

create function public.take_back_doc(p_send uuid) returns void language plpgsql security definer set search_path = '' as $$
declare s public.crew_doc_sends;
begin
  select * into s from public.crew_doc_sends where id = p_send and crew_id = (private.me_crew()).id for update;
  perform private.need(s.id is not null and s.status <> 'done', 'conflict');
  update public.crew_doc_sends set status = 'done', data = null where id = p_send;
  perform private.send_log(s, 'taken');
end $$;

/* ---------- Personalas ---------- */
-- can – ar prisijungęs žmogus gali pats atidaryti ir patikrinti: sveikatos dokumentus – tik turintis teisę „Narių sveikata“
create function private.sends(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'crew', c.id, 'who', c.name, 'kind', s.kind, 'title', s.title, 'until', s.valid_until, 'kind_name', (select name from public.doc_kinds where id = s.kind), 'file', s.name, 'at', s.sent_at,
    'pdf', private.sealed_type(s.data) = 'application/pdf', 'can', private.can_open_file(p_team, s.kind)) order by s.sent_at), '[]')
  from public.crew_doc_sends s join public.crew c on c.id = s.crew_id where c.team_id = p_team and c.active and s.status = 'sent'
$$;
create function public.crew_sends(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'kom') >= 1, 'denied');
  return private.sends(p_team);
end $$;
create function private.work_sends(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('crew', q.crew, 'who', q.who, 'docs', q.docs, 'since', q.since) order by q.since), '[]') from (
    select x ->> 'crew' crew, x ->> 'who' who, jsonb_agg(jsonb_build_object('kind', x -> 'kind', 'title', x ->> 'title', 'name', (select name from public.doc_kinds where id = x ->> 'kind')) order by x ->> 'at') docs, min(x ->> 'at') since
    from jsonb_array_elements(private.sends(p_team)) x where private.my_level(p_team, 'kom') >= 1 and (x ->> 'can')::boolean group by 1, 2) q
$$;

create function private.my_send(p_send uuid, lock boolean) returns public.crew_doc_sends language plpgsql security definer set search_path = '' as $$
declare s public.crew_doc_sends; c public.crew;
begin
  if lock then select * into s from public.crew_doc_sends where id = p_send for update; else select * into s from public.crew_doc_sends where id = p_send; end if;
  select * into c from public.crew where id = s.crew_id;
  -- Pasikeitęs numeris reiškia, kad narys tuo metu pateikė kitą failą
  perform private.need(s.id is not null, 'conflict');
  perform private.need(private.can_open_file(c.team_id, s.kind), 'denied');
  perform private.need(s.status = 'sent' and c.active, 'conflict');
  return s;
end $$;

create function public.crew_sent_file(p_send uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.crew_doc_sends := private.my_send(p_send, false);
begin
  perform private.open_gate((select team_id from public.crew where id = s.crew_id));
  insert into public.crew_log (crew_id, by_name, action, detail) values (s.crew_id, private.name_of(auth.uid()), 'file_open', jsonb_build_object('kind', s.kind, 'title', s.title));
  return jsonb_build_object('name', s.name, 'type', private.sealed_type(s.data), 'data', translate(encode(s.data, 'base64'), E'\n', ''));
end $$;

create function public.check_crew_send(p_send uuid, p_ok boolean, p_until date, p_comment text) returns void language plpgsql security definer set search_path = '' as $$
declare s public.crew_doc_sends := private.my_send(p_send, true); c public.crew; k public.doc_kinds; m text := trim(coalesce(p_comment, '')); f public.crew_files;
begin
  perform private.need(p_ok is not null and length(m) <= 1000, 'bad_request');
  if not p_ok then
    perform private.need(m <> '', 'need_comment');
    update public.crew_doc_sends set status = 'back', data = null, comment = m where id = s.id;
    perform private.send_log(s, 'back');
    return;
  end if;
  select * into c from public.crew where id = s.crew_id;
  perform private.need((select count(*) < 40 from public.crew_files where crew_id = c.id), 'many_files');
  if s.kind is not null then
    select * into k from private.team_kinds(c.team_id) where id = s.kind;
    perform private.need(k.id is not null, 'bad_request');
    perform private.need(k.yearly or not k.dated or p_until is not null, 'need_date');
    insert into public.crew_docs (crew_id, kind, valid_until, checked_on, checked_by) values (c.id, s.kind, case when not k.yearly then p_until end, private.today(), private.name_of(auth.uid()))
    on conflict (crew_id, kind) do update set valid_until = excluded.valid_until, checked_on = excluded.checked_on, checked_by = excluded.checked_by;
  end if;
  insert into public.crew_files (crew_id, kind, title, name, type, data, at, by_name) values (c.id, s.kind, s.title, s.name, private.sealed_type(s.data), s.data, s.sent_at, c.name) returning * into f;
  update public.crew_doc_sends set status = 'done', data = null where id = s.id;
  perform private.send_log(s, 'accepted');
end $$;

-- „Mano darbai“: prie dabartinės funkcijos pridedama viena dalis, kitos lieka nepaliestos
do $do$
declare d text := pg_get_functiondef('public.my_work(text)'::regprocedure); was text := $a$'tasks', private.work_tasks(p_team)$a$;
begin
  if position(was in d) = 0 then raise exception 'my_work pasikeitė'; end if;
  execute replace(d, was, $a$'kom', nullif(private.work_sends(p_team), '[]'), $a$ || was);
end $do$;

revoke execute on function private.me_crew(), private.own_fields(), private.send_log(public.crew_doc_sends, text), private.sends(text), private.work_sends(text), private.my_send(uuid, boolean) from public, anon, authenticated;
revoke execute on function public.my_profile(), public.save_my_card(jsonb, text, jsonb), public.send_my_crew_doc(uuid, text, text, date, text, text), public.take_back_doc(uuid), public.crew_sends(text), public.crew_sent_file(uuid), public.check_crew_send(uuid, boolean, date, text) from public, anon;
grant execute on function public.my_profile(), public.save_my_card(jsonb, text, jsonb), public.send_my_crew_doc(uuid, text, text, date, text, text), public.take_back_doc(uuid), public.crew_sends(text), public.crew_sent_file(uuid), public.check_crew_send(uuid, boolean, date, text) to authenticated;
select private.lock_teams();
