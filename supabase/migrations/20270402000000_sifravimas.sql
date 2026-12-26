-- Jautrių duomenų šifravimas: duomenų bazėje lieka tik užšifruotos kopijos ir anketų atsakymai.
-- Paleidžiama vieną kartą po 20270401000000_perziuros_kodas.sql, kai jau įdiegta funkcija „saugykla“ ir įrašytas jos raktas.
--
-- Taisyklės:
--  * šifruoja ir iššifruoja tik serverio funkcija „saugykla“, raktas yra jos aplinkoje; duomenų bazė rakto niekada negauna;
--  * nešifruoto failo ar atsakymo įrašyti negalima: tikrina lentelių apribojimai;
--  * teises, kodą iš telefono ir ribas toliau tikrina duomenų bazė, tik turinį ji atiduoda užšifruotą;
--  * nešifruojama tai, ko reikia sąrašams ir patikroms: vardai, pareigos, kontaktai, dokumentų galiojimo datos, failų pavadinimai, nuotraukos.

-- Užšifruoto įrašo pradžia: „LXS1“, 4 baitai rakto atpažinimo, 1 baitas rūšies (p, j, n, z – failai, g, h – anketos dalys)
create function private.sealed_kind(b bytea) returns text language sql immutable set search_path = '' as $$
  select case when length(b) >= 37 and substring(b from 1 for 4) = '\x4c585331'::bytea and get_byte(b, 8) between 97 and 122 then chr(get_byte(b, 8)) end
$$;
create function private.sealed_type(b bytea) returns text language sql immutable set search_path = '' as $$
  select case private.sealed_kind(b) when 'p' then 'application/pdf' when 'j' then 'image/jpeg' when 'n' then 'image/png' end
$$;
create function private.b64(b bytea) returns text language sql immutable set search_path = '' as $$ select translate(encode(b, 'base64'), E'\n', '') $$;

-- Iki šiol DEMO įkeltos pramanytos kopijos nešifruotos, todėl pašalinamos: jas reikia įkelti iš naujo
update public.candidate_docs set file = null, status = case when status = 'sent' then 'gone' else status end, version = version + 1 where file is not null;
delete from public.crew_files;
delete from public.mission_doc_files;
delete from public.mission_docs;
update public.member_forms set data = '{}', health = '{}', status = 'draft', version = version + 1;

alter table public.crew_files add constraint crew_files_sealed check (private.sealed_type(data) is not null);
alter table public.mission_doc_files add constraint mission_doc_files_sealed check (coalesce(private.sealed_kind(data) in ('p', 'j', 'n', 'z'), false));
alter table public.candidate_docs add constraint candidate_docs_sealed check (file is null or private.sealed_type(file) is not null);
alter table public.member_forms add column sealed bytea check (sealed is null or private.sealed_kind(sealed) is not distinct from 'g'),
  add column sealed_health bytea check (sealed_health is null or private.sealed_kind(sealed_health) is not distinct from 'h');

-- ============ Failai ============
create or replace function public.send_my_doc(p_doc text, p_version integer, p_answer text, p_until date, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates; e jsonb; f bytea; mime text := ''; a text := trim(coalesce(p_answer, ''));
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
    perform private.need(length(f) <= 5242880 + 37, 'big_file');
    mime := private.sealed_type(f);
    perform private.need(mime is not null, 'bad_file');
  end if;
  insert into public.candidate_docs (candidate_id, doc, status, answer, valid_until, file, file_name, file_type, sent_at)
    values (c.id, p_doc, 'sent', a, p_until, f, left(coalesce(p_name, ''), 200), mime, now())
  on conflict (candidate_id, doc) do update set version = candidate_docs.version + 1, status = 'sent', answer = excluded.answer, valid_until = excluded.valid_until, comment = '', file = excluded.file,
    file_name = excluded.file_name, file_type = excluded.file_type, sent_at = excluded.sent_at, checked_on = null, checked_by = '';
  perform private.sel_log(c.id, 'doc_sent', jsonb_build_object('doc', e ->> 'name'));
end $$;
-- Misijos aplankai: be PDF ir nuotraukų priimami Word, Excel ir PowerPoint (rūšis z), kuris iš jų – pagal pavadinimą
create or replace function private.file_type(b bytea, p_name text) returns text language sql immutable set search_path = '' as $$
  select case when private.sealed_kind(b) = 'z' then 'application/vnd.openxmlformats-officedocument.' || case lower(substring(p_name from '\.([A-Za-z]+)$')) when 'docx' then 'wordprocessingml.document' when 'xlsx' then 'spreadsheetml.sheet' when 'pptx' then 'presentationml.presentation' end
    else private.sealed_type(b) end
$$;
create or replace function private.add_doc_file(p_doc text, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare b bytea; mime text; n text := left(trim(coalesce(p_name, '')), 200);
begin
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880 + 37, 'big_file');
  mime := private.file_type(b, n);
  perform private.need(mime is not null, 'bad_file');
  -- size – tikrasis failo dydis, be 37 šifravimo baitų
  insert into public.mission_doc_files (doc_id, no, name, type, size, data, by_name) values (p_doc, (select coalesce(max(no), 0) + 1 from public.mission_doc_files where doc_id = p_doc), n, mime, length(b) - 37, b, private.name_of(auth.uid()));
end $$;
create or replace function public.add_crew_file(p_id text, p_kind text, p_title text, p_name text, p_data text) returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.crew; f public.crew_files; b bytea; mime text; n text := case when p_kind is null then trim(coalesce(p_title, '')) else '' end;
begin
  -- Eilutė užrakinama, kad vienu metu įkeliant nebūtų viršytas failų skaičius
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.need(p_kind is null or exists (select 1 from public.doc_kinds where id = p_kind and filed), 'bad_request');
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

-- ============ Anketa ============
-- Klausimai be atsakymų: juos sudeda „saugykla“
create function private.form_parts(s jsonb, p_health boolean) returns jsonb language sql immutable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', e ->> 'name', 'fields', (select coalesce(jsonb_agg(jsonb_build_object('id', q ->> 'id', 'label', q ->> 'label', 'type', q ->> 'type') order by m), '[]')
    from jsonb_array_elements(e -> 'fields') with ordinality z(q, m))) order by n), '[]')
  from jsonb_array_elements(s #> '{form,sections}') with ordinality x(e, n) where (e ->> 'health')::boolean = p_health
$$;
-- Tikrina ir sutvarko atsakymus, bet nieko neįrašo. p_send: false – juodraštis, privalomi klausimai dar netikrinami
create function public.check_my_form(p_version integer, p_answers jsonb, p_send boolean) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates; s jsonb; f public.member_forms; e jsonb; q jsonb; v jsonb; t text; g jsonb := '{}'; h jsonb := '{}'; o jsonb := '{}';
begin
  select * into c from public.candidates where id = (private.me_candidate()).id;
  s := private.sel_setup(c.team_id);
  perform private.need(c.status = 'active' and private.form_state(c, s) is not null, 'denied');
  select * into f from public.member_forms where candidate_id = c.id;
  perform private.need(coalesce(f.version, 0) = p_version and coalesce(f.status, 'draft') <> 'ok', 'conflict');
  perform private.need(jsonb_typeof(p_answers) = 'object' and p_send is not null, 'bad_request');
  for e, q in select x, y from jsonb_array_elements(s #> '{form,sections}') x, jsonb_array_elements(x -> 'fields') y loop
    v := p_answers -> (q ->> 'id');
    if q ->> 'type' = 'multi' then
      v := coalesce(v, '[]');
      perform private.need(jsonb_typeof(v) = 'array' and q -> 'options' @> v, 'bad_request');
      if v = '[]' then v := null; end if;
    else
      t := trim(coalesce(v #>> '{}', ''));
      perform private.need(length(t) <= case when q ->> 'type' = 'long' then 4000 else 300 end, 'too_long');
      if t <> '' then
        case q ->> 'type'
          when 'date' then
            perform private.need(t ~ '^\d{4}-\d{2}-\d{2}$', 'bad_date');
            begin perform t::date; exception when others then raise exception 'bad_date'; end;
          when 'number' then t := replace(t, ',', '.'); perform private.need(t ~ '^\d{1,6}(\.\d{1,2})?$', 'bad_number');
          when 'select' then perform private.need(q -> 'options' ? t, 'bad_request');
          else null;
        end case;
        perform private.need(q ->> 'map' is null or q ->> 'map' not in ('phone', 'kin1_phone', 'kin2_phone') or t ~ '^\+?[0-9][0-9 ()-]{4,24}$', 'bad_phone');
        perform private.need(q ->> 'map' is distinct from 'email' or t ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$', 'bad_email');
      end if;
      v := case when t = '' then null else to_jsonb(t) end;
    end if;
    perform private.need(not p_send or v is not null or not (q ->> 'must')::boolean, 'form_lack');
    if v is null then continue; end if;
    -- Į nario kortelę perkeliami atsakymai (kontaktai, artimieji) lieka ir nešifruoti: kortelėje jų reikia be rakto
    if q ->> 'map' is not null then o := o || jsonb_build_object(q ->> 'id', v); end if;
    if (e ->> 'health')::boolean then h := h || jsonb_build_object(q ->> 'id', v); else g := g || jsonb_build_object(q ->> 'id', v); end if;
  end loop;
  return jsonb_build_object('open', o, 'data', g, 'health', h);
end $$;
-- Įrašo užšifruotus atsakymus. Kviečia tik „saugykla“, prieš tai iškvietusi check_my_form žmogaus vardu
create function public.store_form(p_user uuid, p_version integer, p_open jsonb, p_sealed text, p_health text, p_send boolean) returns integer language plpgsql security definer set search_path = '' as $$
declare c public.candidates; f public.member_forms; n integer;
begin
  select * into c from public.candidates where user_id = p_user and status = 'active' for update;
  perform private.need(c.id is not null, 'denied');
  select * into f from public.member_forms where candidate_id = c.id;
  perform private.need(coalesce(f.version, 0) = p_version and coalesce(f.status, 'draft') <> 'ok', 'conflict');
  insert into public.member_forms (candidate_id, data, sealed, sealed_health, status, sent_at) values (c.id, p_open, decode(p_sealed, 'base64'), decode(p_health, 'base64'), case when p_send then 'sent' else 'draft' end, case when p_send then now() end)
  on conflict (candidate_id) do update set data = excluded.data, sealed = excluded.sealed, sealed_health = excluded.sealed_health, version = member_forms.version + 1, sent_at = coalesce(excluded.sent_at, member_forms.sent_at),
    -- Išsaugant pateiktą arba grąžintą anketą kaip juodraštį, ji vėl laukia pateikimo
    status = excluded.status, comment = case when p_send then '' else member_forms.comment end, checked_on = null, checked_by = '' returning version into n;
  if p_send then insert into public.candidate_log (candidate_id, by_name, action) values (c.id, private.name_of(p_user), 'form_sent'); end if;
  return n;
end $$;
drop function public.save_my_form(integer, jsonb, boolean);
create or replace function public.my_form() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb; f public.member_forms;
begin
  s := private.sel_setup(c.team_id);
  perform private.need(c.status = 'active' and private.form_state(c, s) is not null, 'denied');
  select * into f from public.member_forms where candidate_id = c.id;
  return jsonb_build_object('form', s -> 'form', 'status', coalesce(f.status, 'draft'), 'version', coalesce(f.version, 0), 'comment', coalesce(f.comment, ''),
    'sealed', case when f.status <> 'ok' then private.b64(f.sealed) end, 'sealed_health', case when f.status <> 'ok' then private.b64(f.sealed_health) end, 'start', c.data - 'note');
end $$;
create or replace function public.candidate_form(p_id text) returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare c public.candidates; f public.member_forms;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  select * into f from public.member_forms where candidate_id = p_id and status <> 'draft';
  perform private.need(f.id is not null, 'no_form');
  perform private.open_gate(c.team_id);
  perform private.sel_log(p_id, 'form_viewed');
  return jsonb_build_object('id', f.id, 'status', f.status, 'version', f.version, 'comment', f.comment, 'checked', f.checked_on, 'by', f.checked_by, 'parts', private.form_parts(private.sel_setup(c.team_id), false), 'sealed', private.b64(f.sealed),
    'health', f.sealed_health is not null, 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
create or replace function public.crew_form(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; f public.member_forms; l smallint;
begin
  select * into c from public.crew where id = p_crew; l := private.my_level(c.team_id, 'kom');
  perform private.need(l >= 1, 'denied');
  select * into f from public.member_forms where crew_id = p_crew and status = 'ok';
  if f.id is null then return null; end if;
  return jsonb_build_object('id', f.id, 'checked', f.checked_on, 'answers', l >= 2, 'health', f.sealed_health is not null, 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
create or replace function public.crew_form_parts(p_crew text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c public.crew; f public.member_forms;
begin
  select * into c from public.crew where id = p_crew;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  select * into f from public.member_forms where crew_id = p_crew and status = 'ok';
  perform private.need(f.id is not null, 'no_form');
  perform private.open_gate(c.team_id);
  insert into public.crew_log (crew_id, by_name, action) values (p_crew, private.name_of(auth.uid()), 'form_open');
  return jsonb_build_object('parts', private.form_parts(private.sel_setup(c.team_id), false), 'sealed', private.b64(f.sealed));
end $$;
create or replace function public.form_health(p_form uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.member_forms; t text;
begin
  select * into f from public.member_forms where id = p_form and status <> 'draft';
  select team_id into t from public.candidates where id = f.candidate_id;
  perform private.need(private.my_level(t, 'svk') >= 1, 'denied');
  perform private.open_gate(t);
  perform private.sel_log(f.candidate_id, 'health_viewed');
  return jsonb_build_object('parts', private.form_parts(private.sel_setup(t), true), 'sealed', private.b64(f.sealed), 'sealed_health', private.b64(f.sealed_health));
end $$;
create or replace function public.end_candidate(p_id text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id);
begin
  perform private.need(c.status = case when p_on then 'active' else 'ended' end, 'conflict');
  update public.candidates set status = case when p_on then 'ended' else 'active' end, invite_hash = null, invite_until = null where id = p_id;
  if p_on then
    update public.candidate_docs set file = null, status = case when status = 'sent' then 'gone' else status end, version = version + 1 where candidate_id = p_id and file is not null;
    update public.member_forms set data = '{}', sealed = null, sealed_health = null, status = 'draft', version = version + 1 where candidate_id = p_id;
  end if;
  if c.user_id is not null and private.only_candidate(c.user_id) then
    update public.team_people set active = not p_on where team_id = c.team_id and user_id = c.user_id and active = p_on;
    if found then perform private.log(c.team_id, auth.uid(), c.user_id, 'active', null, jsonb_build_object('to', not p_on)); end if;
  end if;
  perform private.sel_log(p_id, case when p_on then 'ended' else 'resumed' end);
end $$;
drop function private.form_part(jsonb, public.member_forms, boolean);
alter table public.member_forms drop column health;

revoke execute on function private.sealed_kind(bytea), private.sealed_type(bytea), private.b64(bytea), private.form_parts(jsonb, boolean), public.check_my_form(integer, jsonb, boolean),
  public.store_form(uuid, integer, jsonb, text, text, boolean) from public, anon, authenticated;
grant execute on function public.check_my_form(integer, jsonb, boolean) to authenticated;
grant execute on function public.store_form(uuid, integer, jsonb, text, text, boolean) to service_role;
