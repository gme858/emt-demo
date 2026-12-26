-- Jautrių duomenų peržiūra: kodas iš telefono prieš atidarant, atidarymų riba ir pranešimas kitam administratoriui.
-- Paleidžiama vieną kartą po 20270301000000_aplankai.sql.
--
-- Taisyklės:
--  * dokumento kopija, pilna anketa ir sveikatos duomenys atiduodami tik per 10 min. nuo įvesto kodo;
--    kodo laiką pasirašo prisijungimo tarnyba (JWT „amr“), todėl naršyklėje jo suklastoti negalima;
--  * vienas žmogus gali atidaryti ne daugiau kaip 30 kartų per valandą ir 100 per parą;
--  * pasiekus ribą įrašoma į žurnalą ir pranešama kitiems sistemos administratoriams.
-- Teisių šios taisyklės nesuteikia: kas ką gali atidaryti, toliau tikrina kiekviena funkcija.
-- Naujam moduliui: patikrinti teisę ir prieš grąžinant turinį iškviesti private.open_gate(komanda).

create table private.views (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  user_id uuid not null references public.members(user_id) on delete cascade,
  at timestamptz not null default now()
);
create index views_user on private.views (user_id, at);
create index views_team on private.views (team_id);
revoke all on private.views from public, anon, authenticated;

create function private.fresh_code() returns boolean language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() ->> 'aal', '') = 'aal2' and exists (
    select 1 from jsonb_array_elements(case when jsonb_typeof(auth.jwt() -> 'amr') = 'array' then auth.jwt() -> 'amr' else '[]' end) a
    where a ->> 'method' in ('totp', 'mfa/webauthn') and to_timestamp((a ->> 'timestamp')::bigint) > now() - interval '10 minutes')
$$;
create function private.open_gate(p_team text) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid(); h integer; d integer; n bigint;
begin
  perform private.need(private.fresh_code(), 'fresh_code');
  -- To paties žmogaus užklausos eina viena po kitos, kad kelios vienu metu neapeitų ribos
  perform pg_advisory_xact_lock(860, hashtext(u::text));
  delete from private.views where user_id = u and at < now() - interval '1 day';
  select count(*) filter (where at > now() - interval '1 hour'), count(*) into h, d from private.views where user_id = u;
  perform private.need(h < 30 and d < 100, 'view_limit');
  insert into private.views (team_id, user_id) values (p_team, u);
  -- Pranešama su paskutiniu leistinu atidarymu: atmesta užklausa atšaukiama kartu su savo įrašais
  if h = 29 or d = 99 then
    n := private.log(p_team, u, u, 'view_limit', null, '{}');
    insert into public.notices (user_id, log_id) select user_id, n from public.team_people p
      where team_id = p_team and sys and active and (user_id <> u or not exists (select 1 from public.team_people where team_id = p_team and sys and active and user_id <> u));
  end if;
end $$;

-- ============ Nario dokumentai ============
-- Kodą ir ribą tikrina čia, todėl jie galioja ir misijos aplankams. TEISIŲ NETIKRINA: jas tikrina kviečianti funkcija.
create or replace function private.crew_file_data(f public.crew_files) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.open_gate((select team_id from public.crew where id = f.crew_id));
  perform private.file_log(f, 'file_open');
  return jsonb_build_object('name', f.name, 'type', f.type, 'data', translate(encode(f.data, 'base64'), E'\n', ''));
end $$;

-- ============ Kandidato dokumentai ============
create or replace function public.candidate_file(p_id text, p_doc text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); d public.candidate_docs;
begin
  select * into d from public.candidate_docs where candidate_id = p_id and doc = p_doc and file is not null;
  perform private.need(d.doc is not null, 'no_file');
  perform private.open_gate(c.team_id);
  perform private.sel_log(p_id, 'viewed', jsonb_build_object('doc', (select e ->> 'name' from jsonb_array_elements(private.sel_setup(c.team_id) -> 'docs') e where e ->> 'id' = p_doc)));
  return jsonb_build_object('name', d.file_name, 'type', d.file_type, 'data', translate(encode(d.file, 'base64'), E'\n', ''));
end $$;

-- ============ Pilna anketa ============
create or replace function public.candidate_form(p_id text) returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare c public.candidates; f public.member_forms;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  select * into f from public.member_forms where candidate_id = p_id and status <> 'draft';
  perform private.need(f.id is not null, 'no_form');
  perform private.open_gate(c.team_id);
  perform private.sel_log(p_id, 'form_viewed');
  return jsonb_build_object('id', f.id, 'status', f.status, 'version', f.version, 'comment', f.comment, 'checked', f.checked_on, 'by', f.checked_by, 'parts', private.form_part(private.sel_setup(c.team_id), f, false),
    'health', f.health <> '{}', 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
-- Nario kortelėje – tik ar anketa yra (answers: ar šis žmogus gali atidaryti atsakymus)
create or replace function public.crew_form(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; f public.member_forms; l smallint;
begin
  select * into c from public.crew where id = p_crew; l := private.my_level(c.team_id, 'kom');
  perform private.need(l >= 1, 'denied');
  select * into f from public.member_forms where crew_id = p_crew and status = 'ok';
  if f.id is null then return null; end if;
  return jsonb_build_object('id', f.id, 'checked', f.checked_on, 'answers', l >= 2, 'health', f.health <> '{}', 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
alter table public.crew_log drop constraint crew_log_action_check;
alter table public.crew_log add constraint crew_log_action_check check (action in ('created', 'edited', 'doc', 'file', 'file_open', 'file_gone', 'form_open'));
create function public.crew_form_parts(p_crew text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.crew; f public.member_forms;
begin
  select * into c from public.crew where id = p_crew;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  select * into f from public.member_forms where crew_id = p_crew and status = 'ok';
  perform private.need(f.id is not null, 'no_form');
  perform private.open_gate(c.team_id);
  insert into public.crew_log (crew_id, by_name, action) values (p_crew, private.name_of(auth.uid()), 'form_open');
  return private.form_part(private.sel_setup(c.team_id), f, false);
end $$;
create or replace function public.form_health(p_form uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.member_forms; t text;
begin
  select * into f from public.member_forms where id = p_form and status <> 'draft';
  select team_id into t from public.candidates where id = f.candidate_id;
  perform private.need(private.my_level(t, 'svk') >= 1, 'denied');
  perform private.open_gate(t);
  perform private.sel_log(f.candidate_id, 'health_viewed');
  return private.form_part(private.sel_setup(t), f, true);
end $$;
-- Priimtos anketos atsakymų pačiam kandidatui neberodo: keisti jos nebegalima, o pavogus prisijungimą jie būtų matomi
create or replace function public.my_form() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb; f public.member_forms;
begin
  s := private.sel_setup(c.team_id);
  perform private.need(c.status = 'active' and private.form_state(c, s) is not null, 'denied');
  select * into f from public.member_forms where candidate_id = c.id;
  return jsonb_build_object('form', s -> 'form', 'status', coalesce(f.status, 'draft'), 'version', coalesce(f.version, 0), 'comment', coalesce(f.comment, ''),
    'answers', case when f.status = 'ok' then '{}' else coalesce(f.data || f.health, '{}') end, 'start', c.data - 'note');
end $$;

-- ============ Misijos aplankai ============
-- Griežto aplanko (pasai, vairuotojo pažymėjimai) įkeltiems failams galioja tas pats. Iš Personalo paimtiems tikrina private.crew_file_data.
create or replace function public.doc_file(p_doc text, p_no integer) returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare d public.mission_docs; g text; r jsonb;
begin
  select * into d from public.mission_docs where id = p_doc and active;
  -- Ištrintas ir svetimas dokumentas atsako vienodai
  perform private.need(private.folder_level(d.folder_id) >= 1, 'no_file');
  perform private.folder_code(d.folder_id);
  select jsonb_build_object('name', x.name, 'type', x.type, 'data', translate(encode(x.data, 'base64'), E'\n', '')) into r from public.mission_doc_files x where x.doc_id = p_doc and x.no = p_no;
  perform private.need(r is not null, 'no_file');
  select i.team_id into g from public.mission_folders x join public.module_items i on i.id = x.mission_id where x.id = d.folder_id and x.strict;
  if g is not null then
    perform private.open_gate(g);
    perform private.doc_log(d, 'doc_open', jsonb_build_object('no', p_no));
  end if;
  return r;
end $$;

revoke execute on function private.fresh_code(), private.open_gate(text), public.crew_form_parts(text) from public, anon, authenticated;
grant execute on function public.crew_form_parts(text) to authenticated;
