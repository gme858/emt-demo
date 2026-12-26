-- Pilna nario anketa: kandidatas pildo savo puslapyje, atranką vedantis patikrina, tapus nariu ji lieka prie nario kortelės.
--
-- Taisyklės:
--  * anketos dalis ir klausimus kiekviena komanda nusistato pati (selection_setup.form); form_stage – nuo kurio etapo ji pildoma;
--  * sveikatos dalis (health) saugoma atskirai ir matoma tik turint teisę „svk“ (Narių sveikata), net vedantis atranką jos nemato;
--  * kiekvienas sveikatos dalies atidarymas įrašomas į žurnalą.

insert into public.modules values ('svk', 7);
create or replace function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and (r.level = 3 or (r.module = 'atr' and r.level = 2) or r.module = 'svk'))
$$;
-- „svk“ turi tik du lygius: nemato ir mato
create or replace function public.set_right(p_team text, p_user uuid, p_module text, p_level integer) returns void
language plpgsql security definer set search_path = '' as $$
declare old integer;
begin
  perform private.need(private.can_grant(p_team, p_module), 'denied');
  perform private.need(p_level between 0 and case when p_module = 'svk' then 1 else 3 end and exists (select 1 from public.modules where id = p_module), 'bad_request');
  perform private.person(p_team, p_user);
  select level into old from public.rights where team_id = p_team and user_id = p_user and module = p_module;
  old := coalesce(old, 0);
  if old = p_level then return; end if;
  -- Modulio administratorių skiria ir atšaukia tik sistemos administratorius
  perform private.need(private.is_sys(p_team) or (old < 3 and p_level < 3), 'denied');
  if p_level = 0 then
    delete from public.rights where team_id = p_team and user_id = p_user and module = p_module;
  else
    insert into public.rights values (p_team, p_user, p_module, p_level)
    on conflict (team_id, user_id, module) do update set level = excluded.level;
  end if;
  perform private.log(p_team, auth.uid(), p_user, 'right', p_module, jsonb_build_object('from', old, 'to', p_level));
end $$;

create table public.member_forms (
  id uuid primary key default gen_random_uuid(),
  candidate_id text unique references public.candidates(id) on delete cascade,
  crew_id text unique references public.crew(id) on delete set null,
  data jsonb not null default '{}',
  health jsonb not null default '{}',
  status text not null default 'draft' check (status in ('draft', 'sent', 'back', 'ok')),
  version integer not null default 1,
  comment text not null default '',
  sent_at timestamptz,
  checked_on date,
  checked_by text not null default ''
);
alter table public.member_forms enable row level security;
revoke all on public.member_forms from anon, authenticated;

-- Pradinė anketa pagal LEMT nario anketos formą. Paso, licencijos ir skiepų galiojimas renkamas prie dokumentų, todėl čia nekartojamas.
update public.selection_setup set data = data || '{"form_stage": null, "form": {"consent": "", "sections": []}}';
update public.selection_setup set data = data || jsonb_build_object('form_stage', (select e ->> 'id' from jsonb_array_elements(data -> 'stages') e where e ->> 'id' = 'anketa'), 'form', '{
  "consent": "Patvirtinu, kad šie duomenys teisingi, ir sutinku, kad jie būtų registruoti komandos narių duomenų sąraše.",
  "sections": [
    {"id": "asmuo", "name": "Asmens duomenys", "health": false, "fields": [
      {"id": "ak", "label": "Asmens kodas", "type": "text", "options": [], "must": true, "map": null, "note": ""},
      {"id": "seima", "label": "Šeiminė padėtis", "type": "text", "options": [], "must": false, "map": null, "note": ""},
      {"id": "adresas", "label": "Namų adresas, miestas, pašto kodas", "type": "text", "options": [], "must": true, "map": null, "note": ""},
      {"id": "mob", "label": "Mobilusis telefonas", "type": "text", "options": [], "must": true, "map": "phone", "note": ""},
      {"id": "darbo_tel", "label": "Darbo telefonas", "type": "text", "options": [], "must": false, "map": null, "note": ""},
      {"id": "pastas", "label": "El. paštas", "type": "text", "options": [], "must": true, "map": "email", "note": ""},
      {"id": "darboviete", "label": "Pagrindinė darbovietė", "type": "text", "options": [], "must": true, "map": "workplace", "note": ""},
      {"id": "pareigos", "label": "Einamos pareigos", "type": "text", "options": [], "must": true, "map": "position", "note": ""}
    ]},
    {"id": "artimieji", "name": "Artimieji", "health": false, "fields": [
      {"id": "a1_v", "label": "Pirmo artimojo vardas ir pavardė", "type": "text", "options": [], "must": true, "map": "kin1_name", "note": ""},
      {"id": "a1_k", "label": "Kas jis Jums", "type": "text", "options": [], "must": false, "map": "kin1_rel", "note": ""},
      {"id": "a1_t", "label": "Pirmo artimojo telefonas", "type": "text", "options": [], "must": true, "map": "kin1_phone", "note": ""},
      {"id": "a2_v", "label": "Antro artimojo vardas ir pavardė", "type": "text", "options": [], "must": false, "map": "kin2_name", "note": ""},
      {"id": "a2_k", "label": "Kas jis Jums", "type": "text", "options": [], "must": false, "map": "kin2_rel", "note": ""},
      {"id": "a2_t", "label": "Antro artimojo telefonas", "type": "text", "options": [], "must": false, "map": "kin2_phone", "note": ""}
    ]},
    {"id": "pasas", "name": "Pasas ir vairuotojo pažymėjimas", "health": false, "fields": [
      {"id": "paso_nr", "label": "Paso serija ir numeris", "type": "text", "options": [], "must": true, "map": null, "note": ""},
      {"id": "vair", "label": "Vairuotojo pažymėjimo kategorijos", "type": "multi", "options": ["A", "A1", "B", "B1", "BE", "C", "C1", "C1E", "CE", "D", "D1", "DE", "D1E", "T"], "must": false, "map": null, "note": ""}
    ]},
    {"id": "kalbos", "name": "Kalbos", "health": false, "fields": [
      {"id": "en_k", "label": "Anglų: kalbėjimas", "type": "select", "options": ["A1", "A2", "B1", "B2", "C1", "C2"], "must": true, "map": null, "note": ""},
      {"id": "en_s", "label": "Anglų: skaitymas", "type": "select", "options": ["A1", "A2", "B1", "B2", "C1", "C2"], "must": true, "map": null, "note": ""},
      {"id": "en_r", "label": "Anglų: rašymas", "type": "select", "options": ["A1", "A2", "B1", "B2", "C1", "C2"], "must": true, "map": null, "note": ""},
      {"id": "kitos", "label": "Kitos kalbos ir jų lygis", "type": "long", "options": [], "must": false, "map": null, "note": ""}
    ]},
    {"id": "kvalifikacija", "name": "Kvalifikacija", "health": false, "fields": [
      {"id": "kval", "label": "Kvalifikacija", "type": "text", "options": [], "must": true, "map": null, "note": ""},
      {"id": "lic_data", "label": "Licencijos išdavimo data", "type": "date", "options": [], "must": false, "map": null, "note": ""},
      {"id": "rez", "label": "Ar studijuojate rezidentūroje?", "type": "select", "options": ["Taip", "Ne"], "must": false, "map": null, "note": ""},
      {"id": "rez_pav", "label": "Rezidentūros pavadinimas", "type": "text", "options": [], "must": false, "map": null, "note": ""},
      {"id": "kursai", "label": "Kursai, seminarai, pratybos", "type": "long", "options": [], "must": false, "map": null, "note": "Tema, vieta, data, trukmė"}
    ]},
    {"id": "dydziai", "name": "Aprangos ir avalynės dydžiai", "health": false, "fields": [
      {"id": "ugis", "label": "Ūgis (cm)", "type": "number", "options": [], "must": true, "map": null, "note": ""},
      {"id": "svoris", "label": "Svoris (kg)", "type": "number", "options": [], "must": false, "map": null, "note": ""},
      {"id": "krutine", "label": "Krūtinės apimtis (cm)", "type": "number", "options": [], "must": false, "map": null, "note": ""},
      {"id": "liemuo", "label": "Liemens apimtis (cm)", "type": "number", "options": [], "must": false, "map": null, "note": ""},
      {"id": "marskineliai", "label": "Marškinėlių dydis", "type": "select", "options": ["XS", "S", "M", "L", "XL", "XXL", "3XL"], "must": true, "map": null, "note": ""},
      {"id": "svarkas", "label": "Švarko arba bliuzono dydis", "type": "select", "options": ["XS", "S", "M", "L", "XL", "XXL", "3XL"], "must": false, "map": null, "note": ""},
      {"id": "striuke", "label": "Striukės dydis", "type": "select", "options": ["XS", "S", "M", "L", "XL", "XXL", "3XL"], "must": true, "map": null, "note": ""},
      {"id": "kelnes", "label": "Kelnių dydis", "type": "select", "options": ["XS", "S", "M", "L", "XL", "XXL", "3XL"], "must": true, "map": null, "note": ""},
      {"id": "galva", "label": "Galvos apimtis (cm)", "type": "number", "options": [], "must": false, "map": null, "note": ""},
      {"id": "pirstines", "label": "Pirštinių dydis", "type": "select", "options": ["XS", "S", "M", "L", "XL", "XXL"], "must": false, "map": null, "note": ""},
      {"id": "batai", "label": "Batų dydis", "type": "number", "options": [], "must": true, "map": null, "note": ""}
    ]},
    {"id": "mityba", "name": "Mityba", "health": false, "fields": [
      {"id": "mityba", "label": "Mitybos poreikiai ir netoleruojami produktai", "type": "long", "options": [], "must": false, "map": null, "note": ""}
    ]},
    {"id": "sveikata", "name": "Sveikata", "health": true, "fields": [
      {"id": "kraujas", "label": "Kraujo grupė", "type": "select", "options": ["0 Rh−", "0 Rh+", "A Rh−", "A Rh+", "B Rh−", "B Rh+", "AB Rh−", "AB Rh+", "Nežinau"], "must": true, "map": null, "note": ""},
      {"id": "skiepai", "label": "Visi turimi skiepai", "type": "long", "options": [], "must": false, "map": null, "note": ""},
      {"id": "vaistai", "label": "Vartojami vaistai", "type": "long", "options": [], "must": true, "map": null, "note": "Jei nevartojate, parašykite „nevartoju“"},
      {"id": "alergijos", "label": "Buvusios alerginės reakcijos", "type": "long", "options": [], "must": true, "map": null, "note": "Maistas, vaistai, kita. Jei nebuvo, parašykite „nebuvo“"},
      {"id": "akiniai", "label": "Akiniai arba lęšiai", "type": "text", "options": [], "must": false, "map": null, "note": "Jei nešiojate, kokie tiksliai"},
      {"id": "tikr_data", "label": "Paskutinio privalomo sveikatos tikrinimo data", "type": "date", "options": [], "must": false, "map": null, "note": ""},
      {"id": "tikr_isv", "label": "Tikrinimo išvados ir rekomendacijos", "type": "long", "options": [], "must": false, "map": null, "note": ""},
      {"id": "sv_kita", "label": "Kita svarbi informacija apie sveikatą", "type": "long", "options": [], "must": false, "map": null, "note": "Kas gali turėti įtakos komandai pratybų ir misijų metu"}
    ]}
  ]
}'::jsonb) where team_id = 'lt-emt';

-- ============ Anketos sandara ============
create function private.clean_form(f jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
declare r jsonb;
begin
  perform private.need(jsonb_typeof(f -> 'sections') = 'array' and length(coalesce(f ->> 'consent', '')) <= 2000, 'bad_request');
  perform private.need(jsonb_array_length(f -> 'sections') <= 30 and not exists (select 1 from jsonb_array_elements(f -> 'sections') s where jsonb_typeof(s -> 'fields') is distinct from 'array' or jsonb_typeof(s -> 'health') is distinct from 'boolean' or coalesce(s ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$'), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(f -> 'sections') s where length(trim(coalesce(s ->> 'name', ''))) not between 1 and 80), 'bad_form');
  perform private.need(not exists (select 1 from jsonb_array_elements(f -> 'sections') s, jsonb_array_elements(s -> 'fields') q where coalesce(q ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$'
    or coalesce(q ->> 'type', '') not in ('text', 'long', 'date', 'number', 'select', 'multi') or jsonb_typeof(q -> 'must') is distinct from 'boolean' or jsonb_typeof(q -> 'options') is distinct from 'array'
    or (q ->> 'map' is not null and ((s ->> 'health')::boolean or q ->> 'type' not in ('text', 'select') or q ->> 'map' not in ('phone', 'email', 'workplace', 'position', 'langs', 'kin1_name', 'kin1_rel', 'kin1_phone', 'kin2_name', 'kin2_rel', 'kin2_phone')))), 'bad_request');
  perform private.need(not exists (select 1 from jsonb_array_elements(f -> 'sections') s, jsonb_array_elements(s -> 'fields') q where length(trim(coalesce(q ->> 'label', ''))) not between 1 and 200 or length(coalesce(q ->> 'note', '')) > 500
    or (q ->> 'type' in ('select', 'multi') and not jsonb_array_length(q -> 'options') between 1 and 60) or exists (select 1 from jsonb_array_elements_text(q -> 'options') o where length(trim(o)) not between 1 and 100)), 'bad_form');
  perform private.need((select count(*) <= 300 and count(distinct q ->> 'id') = count(*) and count(distinct q ->> 'map') = count(q ->> 'map') from jsonb_array_elements(f -> 'sections') s, jsonb_array_elements(s -> 'fields') q), 'bad_map');
  select coalesce(jsonb_agg(jsonb_build_object('id', s ->> 'id', 'name', trim(s ->> 'name'), 'health', s -> 'health', 'fields', (select coalesce(jsonb_agg(jsonb_build_object('id', q ->> 'id', 'label', trim(q ->> 'label'), 'type', q ->> 'type',
      'must', q -> 'must', 'map', q ->> 'map', 'note', trim(coalesce(q ->> 'note', '')), 'options', case when q ->> 'type' in ('select', 'multi') then (select jsonb_agg(trim(o) order by k) from jsonb_array_elements_text(q -> 'options') with ordinality y(o, k)) else '[]' end) order by m), '[]')
    from jsonb_array_elements(s -> 'fields') with ordinality z(q, m))) order by n), '[]') into r from jsonb_array_elements(f -> 'sections') with ordinality x(s, n);
  return jsonb_build_object('consent', trim(coalesce(f ->> 'consent', '')), 'sections', r);
end $$;
create or replace function private.sel_setup(t text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select data from public.selection_setup where team_id = t), '{"keep": false, "stages": [], "docs": [], "form_stage": null, "form": {"consent": "", "sections": []}}')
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
    or jsonb_typeof(e -> 'must') is distinct from 'boolean' or jsonb_typeof(e -> 'dated') is distinct from 'boolean' or jsonb_typeof(e -> 'medic') is distinct from 'boolean'), 'bad_request');
  perform private.need((select count(distinct e ->> 'id') = count(*) and count(distinct e ->> 'kind') = count(e ->> 'kind') from jsonb_array_elements(d -> 'docs') e), 'bad_kind');
  select jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'info', trim(coalesce(e ->> 'info', ''))) order by n) into s from jsonb_array_elements(d -> 'stages') with ordinality x(e, n);
  select coalesce(jsonb_agg(jsonb_build_object('id', e ->> 'id', 'name', trim(e ->> 'name'), 'note', trim(coalesce(e ->> 'note', '')), 'stage', e ->> 'stage', 'type', e ->> 'type', 'kind', e ->> 'kind',
    'must', e -> 'must', 'dated', e -> 'dated', 'medic', e -> 'medic') order by n), '[]') into o from jsonb_array_elements(d -> 'docs') with ordinality x(e, n);
  perform private.need(d ->> 'form_stage' is null or private.stage_no(d, d ->> 'form_stage') is not null, 'bad_request');
  return jsonb_build_object('keep', d -> 'keep', 'stages', s, 'docs', o, 'form_stage', d ->> 'form_stage', 'form', private.clean_form(d -> 'form'));
end $$;

-- null: anketos dar neprašoma arba komanda jos neturi
create function private.form_state(c public.candidates, s jsonb) returns text language sql stable security definer set search_path = '' as $$
  select case when jsonb_array_length(s #> '{form,sections}') = 0 then null
    when exists (select 1 from public.member_forms where candidate_id = c.id and status <> 'draft') then (select status from public.member_forms where candidate_id = c.id)
    when private.stage_no(s, s ->> 'form_stage') <= private.stage_no(s, c.stage) then 'draft' end
$$;
-- Bendroje dalyje niekada negrąžinama tai, kas buvo įrašyta kaip sveikatos duomenys, net jei komanda vėliau pakeistų dalies žymą
create function private.form_part(s jsonb, f public.member_forms, p_health boolean) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', e ->> 'name', 'fields', (select coalesce(jsonb_agg(jsonb_build_object('label', q ->> 'label', 'type', q ->> 'type',
      'value', case when p_health then coalesce(f.health -> (q ->> 'id'), f.data -> (q ->> 'id')) else f.data -> (q ->> 'id') end) order by m), '[]') from jsonb_array_elements(e -> 'fields') with ordinality z(q, m))) order by n), '[]')
  from jsonb_array_elements(s #> '{form,sections}') with ordinality x(e, n) where (e ->> 'health')::boolean = p_health
$$;
-- Atsakymai, kurie tapus nariu įrašomi į nario kortelę; imami tik iš priimtos anketos
create function private.form_card(p_candidate text, s jsonb) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(q ->> 'map', left(f.data ->> (q ->> 'id'), 200)), '{}')
  from public.member_forms f, jsonb_array_elements(s #> '{form,sections}') e, jsonb_array_elements(e -> 'fields') q
  where f.candidate_id = p_candidate and f.status = 'ok' and q ->> 'map' is not null and f.data ->> (q ->> 'id') is not null
$$;

-- ============ Pildo pats kandidatas ============
create function public.my_form() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb; f public.member_forms;
begin
  s := private.sel_setup(c.team_id);
  perform private.need(c.status = 'active' and private.form_state(c, s) is not null, 'denied');
  select * into f from public.member_forms where candidate_id = c.id;
  return jsonb_build_object('form', s -> 'form', 'status', coalesce(f.status, 'draft'), 'version', coalesce(f.version, 0), 'comment', coalesce(f.comment, ''), 'answers', coalesce(f.data || f.health, '{}'), 'start', c.data - 'note');
end $$;
-- p_send: false – juodraštis, privalomi klausimai dar netikrinami
create function public.save_my_form(p_version integer, p_answers jsonb, p_send boolean) returns integer language plpgsql security definer set search_path = '' as $$
declare c public.candidates; s jsonb; f public.member_forms; e jsonb; q jsonb; v jsonb; t text; g jsonb := '{}'; h jsonb := '{}'; n integer;
begin
  select * into c from public.candidates where id = (private.me_candidate()).id for update;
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
    if (e ->> 'health')::boolean then h := h || jsonb_build_object(q ->> 'id', v); else g := g || jsonb_build_object(q ->> 'id', v); end if;
  end loop;
  insert into public.member_forms (candidate_id, data, health, status, sent_at) values (c.id, g, h, case when p_send then 'sent' else 'draft' end, case when p_send then now() end)
  on conflict (candidate_id) do update set data = excluded.data, health = excluded.health, version = member_forms.version + 1, sent_at = coalesce(excluded.sent_at, member_forms.sent_at),
    -- Išsaugant pateiktą arba grąžintą anketą kaip juodraštį, ji vėl laukia pateikimo
    status = excluded.status, comment = case when p_send then '' else member_forms.comment end, checked_on = null, checked_by = '' returning version into n;
  if p_send then perform private.sel_log(c.id, 'form_sent'); end if;
  return n;
end $$;

-- ============ Tikrina vedantis atranką ============
create function public.candidate_form(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates; f public.member_forms;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  select * into f from public.member_forms where candidate_id = p_id and status <> 'draft';
  perform private.need(f.id is not null, 'no_form');
  return jsonb_build_object('id', f.id, 'status', f.status, 'version', f.version, 'comment', f.comment, 'checked', f.checked_on, 'by', f.checked_by, 'parts', private.form_part(private.sel_setup(c.team_id), f, false),
    'health', f.health <> '{}', 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
create function public.check_form(p_id text, p_version integer, p_ok boolean, p_comment text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); f public.member_forms; m text := trim(coalesce(p_comment, ''));
begin
  select * into f from public.member_forms where candidate_id = p_id;
  perform private.need(c.status = 'active' and f.version = p_version and f.status in ('sent', 'ok'), 'conflict');
  perform private.need(p_ok is not null and length(m) <= 1000, 'bad_request');
  perform private.need(p_ok or m <> '', 'need_comment');
  update public.member_forms set status = case when p_ok then 'ok' else 'back' end, comment = m, version = version + 1, checked_on = private.today(), checked_by = private.name_of(auth.uid()) where id = f.id;
  perform private.sel_log(p_id, case when p_ok then 'form_ok' else 'form_back' end);
end $$;

-- ============ Nario anketa ir sveikata ============
create function public.crew_form(p_crew text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; f public.member_forms; l smallint;
begin
  select * into c from public.crew where id = p_crew; l := private.my_level(c.team_id, 'kom');
  perform private.need(l >= 1, 'denied');
  select * into f from public.member_forms where crew_id = p_crew and status = 'ok';
  if f.id is null then return null; end if;
  return jsonb_build_object('id', f.id, 'checked', f.checked_on, 'parts', case when l >= 2 then private.form_part(private.sel_setup(c.team_id), f, false) end, 'health', f.health <> '{}', 'see_health', private.my_level(c.team_id, 'svk') >= 1);
end $$;
-- Ir kandidato, ir nario; kiekvienas atidarymas lieka žurnale
create function public.form_health(p_form uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.member_forms; t text;
begin
  select * into f from public.member_forms where id = p_form and status <> 'draft';
  select team_id into t from public.candidates where id = f.candidate_id;
  perform private.need(private.my_level(t, 'svk') >= 1, 'denied');
  perform private.sel_log(f.candidate_id, 'health_viewed');
  return private.form_part(private.sel_setup(t), f, true);
end $$;

-- ============ Ankstesnės funkcijos papildomos anketa ============
create or replace function public.selection_list(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare l smallint := private.my_level(p_team, 'atr'); s jsonb := private.sel_setup(p_team);
begin
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('level', l, 'setup', s, 'roles', (select jsonb_agg(id order by sort) from public.crew_roles), 'medics', (select jsonb_agg(id) from public.crew_roles where medic),
    'kinds', (select jsonb_agg(id order by sort) from public.doc_kinds),
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'role', c.role, 'stage', c.stage, 'status', c.status, 'invite', private.invite_state(c), 'created', c.created_at, 'form', private.form_state(c, s),
        'docs', (select jsonb_build_object('all', count(*), 'ok', count(*) filter (where d ->> 'status' = 'ok'), 'sent', count(*) filter (where d ->> 'status' = 'sent'))
                 from jsonb_array_elements(private.sel_docs(c, s, false)) d where (d ->> 'must')::boolean or d ->> 'status' <> 'none')) order by c.name)
      from public.candidates c where c.team_id = p_team), '[]'));
end $$;
create or replace function public.candidate_card(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates;
begin
  select * into c from public.candidates where id = p_id;
  perform private.need(private.my_level(c.team_id, 'atr') >= 2, 'denied');
  return jsonb_build_object('id', c.id, 'data', private.candidate_data(c), 'docs', private.sel_docs(c, private.sel_setup(c.team_id), true),
    'form', private.form_state(c, private.sel_setup(c.team_id)), 'form_no', coalesce((select version from public.member_forms where candidate_id = c.id), 0), 'invite_until', c.invite_until, 'crew_id', c.crew_id, 'username', (select username from public.members where user_id = c.user_id),
    'log', coalesce((select jsonb_agg(jsonb_build_object('at', q.at, 'by', q.by_name, 'action', q.action, 'detail', q.detail) order by q.id desc) from (select * from public.candidate_log where candidate_id = p_id order by id desc limit 100) q), '[]'));
end $$;
create or replace function public.end_candidate(p_id text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id);
begin
  perform private.need(c.status = case when p_on then 'active' else 'ended' end, 'conflict');
  update public.candidates set status = case when p_on then 'ended' else 'active' end, invite_hash = null, invite_until = null where id = p_id;
  if p_on then
    update public.candidate_docs set file = null, status = case when status = 'sent' then 'gone' else status end, version = version + 1 where candidate_id = p_id and file is not null;
    update public.member_forms set data = '{}', health = '{}', status = 'draft', version = version + 1 where candidate_id = p_id;
  end if;
  if c.user_id is not null and private.only_candidate(c.user_id) then
    update public.team_people set active = not p_on where team_id = c.team_id and user_id = c.user_id and active = p_on;
    if found then perform private.log(c.team_id, auth.uid(), c.user_id, 'active', null, jsonb_build_object('to', not p_on)); end if;
  end if;
  perform private.sel_log(p_id, case when p_on then 'ended' else 'resumed' end);
end $$;
create or replace function public.my_selection() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.candidates := private.me_candidate(); s jsonb;
begin
  if c.id is null then return null; end if;
  s := private.sel_setup(c.team_id);
  -- Vidinės pastabos ir tikrintojų vardai kandidatui neatiduodami
  return jsonb_build_object('name', c.name, 'team', (select name from public.teams where id = c.team_id), 'role', c.role, 'status', c.status, 'stage', c.stage, 'stages', s -> 'stages', 'keep', s -> 'keep',
    'form', case when c.status = 'active' then private.form_state(c, s) end, 'form_comment', (select comment from public.member_forms where candidate_id = c.id and status in ('draft', 'back')), 'form_parts', jsonb_array_length(s #> '{form,sections}'),
    'docs', case when c.status = 'active' then coalesce((select jsonb_agg(d - array['by', 'checked', 'kind', 'medic', 'file'] order by o) from jsonb_array_elements(private.sel_docs(c, s, false)) with ordinality x(d, o)), '[]') else '[]' end);
end $$;
create or replace function public.make_member(p_id text, p_approved_by text, p_approved_on date) returns text language plpgsql security definer set search_path = '' as $$
declare c public.candidates := private.my_candidate(p_id); s jsonb := private.sel_setup(c.team_id); i text; who text := trim(coalesce(p_approved_by, ''));
begin
  perform private.need(c.status = 'active', 'conflict');
  perform private.need(private.stage_no(s, c.stage) = jsonb_array_length(s -> 'stages'), 'not_last');
  perform private.need(c.role is not null, 'need_role');
  perform private.need(who <> '' and length(who) <= 200 and p_approved_on <= private.today(), 'need_approval');
  insert into public.crew (team_id, name, role, user_id) values (c.team_id, c.name, c.role, c.user_id) returning id into i;
  insert into public.crew_cards values (i, (c.data - 'note') || private.form_card(c.id, s) || coalesce((select jsonb_build_object('licence_no', d.answer) from jsonb_array_elements(s -> 'docs') e
    join public.candidate_docs d on d.candidate_id = p_id and d.doc = e ->> 'id' where e ->> 'kind' = 'licencija' and e ->> 'type' = 'text' and d.status = 'ok' and d.answer <> '' and length(d.answer) <= 200), '{}'));
  insert into public.crew_docs (crew_id, kind, valid_until, checked_on, checked_by)
    select i, e ->> 'kind', d.valid_until, d.checked_on, d.checked_by from jsonb_array_elements(s -> 'docs') e
    join public.candidate_docs d on d.candidate_id = p_id and d.doc = e ->> 'id' where e ->> 'kind' is not null and d.status = 'ok';
  update public.candidates set status = 'member', crew_id = i, invite_hash = null, invite_until = null where id = p_id;
  update public.member_forms set crew_id = i where candidate_id = p_id;
  update public.candidate_docs set file = null where candidate_id = p_id and file is not null and not (s ->> 'keep')::boolean;
  perform private.sel_log(p_id, 'member', jsonb_build_object('by', who, 'on', p_approved_on));
  return i;
end $$;

revoke execute on function private.clean_form(jsonb), private.form_state(public.candidates, jsonb), private.form_part(jsonb, public.member_forms, boolean), private.form_card(text, jsonb), public.my_form(), public.save_my_form(integer, jsonb, boolean),
  public.candidate_form(text), public.check_form(text, integer, boolean, text), public.crew_form(text), public.form_health(uuid) from public, anon, authenticated;
grant execute on function public.my_form(), public.save_my_form(integer, jsonb, boolean), public.candidate_form(text), public.check_form(text, integer, boolean, text), public.crew_form(text), public.form_health(uuid) to authenticated;
