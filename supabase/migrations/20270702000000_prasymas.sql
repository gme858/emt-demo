-- Pildomas prašymas: atrankos dokumentas gali turėti formą (paper), kurią kandidatas užpildo savo puslapyje, atsisiunčia PDF, pasirašo ir įkelia.
-- Paleidžiama vieną kartą po 20270601000000_personalo_administravimas.sql.
--
-- Taisyklės:
--  * forma yra komandos nustatymas (selection_setup, docs[].paper), kode ir migracijose jos teksto nėra;
--  * į formą įrašyti duomenys (ir asmens kodas) į duomenų bazę nepatenka: PDF sukuriamas naršyklėje. Saugomas tik įkeltas pasirašytas failas, kaip ir kiti – užšifruotas.

create function private.paper_ok(p jsonb) returns boolean language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(p) = 'object' and length(p::text) <= 20000
    and not exists (select 1 from jsonb_each(p) x where x.key not in ('to', 'title', 'date', 'place', 'ask', 'mine', 'fields', 'text', 'sign') or (x.key <> 'fields' and jsonb_typeof(x.value) <> 'string'))
    and p ?& array['to', 'title', 'date', 'place', 'ask', 'mine', 'fields', 'text', 'sign'] and trim(p ->> 'title') <> ''
    and case when jsonb_typeof(p -> 'fields') = 'array' then jsonb_array_length(p -> 'fields') between 1 and 20
      and not exists (select 1 from jsonb_array_elements(p -> 'fields') f where coalesce(f ->> 'id', '') !~ '^[a-z0-9_]{1,40}$' or length(trim(coalesce(f ->> 'label', ''))) not between 1 and 100)
      and (select count(distinct f ->> 'id') = count(*) from jsonb_array_elements(p -> 'fields') f) else false end, false)
$$;
create or replace function private.clean_setup(d jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
    or coalesce(e ->> 'from', '2027-01-01') !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$' or jsonb_typeof(e -> 'must') is distinct from 'boolean' or jsonb_typeof(e -> 'dated') is distinct from 'boolean' or jsonb_typeof(e -> 'medic') is distinct from 'boolean'), 'bad_request');
  perform private.need((select count(distinct e ->> 'id') = count(*) and count(distinct e ->> 'kind') = count(e ->> 'kind') from jsonb_array_elements(d -> 'docs') e), 'bad_kind');
  perform private.need(not exists (select 1 from jsonb_array_elements(d -> 'docs') e where e -> 'paper' is not null and e -> 'paper' <> 'null' and (e ->> 'type' <> 'file' or not private.paper_ok(e -> 'paper'))), 'bad_paper');
  select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'info', trim(coalesce(e ->> 'info', ''))) order by n) into s from jsonb_array_elements(d -> 'stages') with ordinality x(e, n);
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'note', trim(coalesce(e ->> 'note', '')), 'stage', e ->> 'stage', 'type', e ->> 'type', 'kind', e ->> 'kind',
    'must', e -> 'must', 'dated', e -> 'dated', 'medic', e -> 'medic')
    || case when e ->> 'from' is null then '{}' else jsonb_build_object('from', (e ->> 'from')::date) end
    || case when coalesce(e -> 'paper', 'null') = 'null' then '{}' else jsonb_build_object('paper', e -> 'paper') end order by n), '[]') into o from jsonb_array_elements(d -> 'docs') with ordinality x(e, n);
  perform private.need(d ->> 'form_stage' is null or private.stage_no(d, d ->> 'form_stage') is not null, 'bad_request');
  return jsonb_build_object('keep', d -> 'keep', 'stages', s, 'docs', o, 'form_stage', d ->> 'form_stage', 'form', private.clean_form(d -> 'form'));
end $$;
-- start: tai, ką komanda jau žino apie patį kandidatą, kad jam nereikėtų rašyti iš naujo
create or replace function public.my_selection() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb;
begin
  if c.id is null then return null; end if;
  s := private.sel_setup(c.team_id);
  -- Vidinės pastabos ir tikrintojų vardai kandidatui neatiduodami
  return jsonb_build_object('name', c.name, 'team', (select name from public.teams where id = c.team_id), 'role', c.role, 'status', c.status, 'stage', c.stage, 'stages', s -> 'stages', 'keep', s -> 'keep',
    'start', (c.data - 'note'),
    'form', case when c.status = 'active' then private.form_state(c, s) end, 'form_comment', (select comment from public.member_forms where candidate_id = c.id and status in ('draft', 'back')), 'form_parts', jsonb_array_length(s #> '{form,sections}'),
    'docs', case when c.status = 'active' then coalesce((select jsonb_agg(d - array['by', 'checked', 'kind', 'medic', 'file'] order by o) from jsonb_array_elements(private.sel_docs(c, s, false)) with ordinality x(d, o)), '[]') else '[]' end);
end $$;

revoke execute on function private.paper_ok(jsonb) from public, anon, authenticated;
