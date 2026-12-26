-- Klinika: užkrečiamųjų ligų atranka (SOP 88 ir 21 priedai) ir gydytojo dalis: apžiūra, matavimai (79), tyrimai (35), žaizdos (89).
-- Paleidžiama vieną kartą po 20270725000000_mds_apibrezimai.sql.
--
--  * viskas laikoma kortelės duomenyse (clinic_visits.data), todėl naujų stulpelių nėra ir su kortele keliauja iš misijos serverio:
--    scr – atranka, exam ir care – apžiūra ir suteikta pagalba, vitals, tests, wounds – įrašų sąrašai;
--  * atranką pildo ir registracija: ji pirmoji mato pacientą ir turi jį atskirti. Bent vienas „taip“ – pacientas eilėje pažymėtas, kol medikas nurodo, kad izoliuoti nereikia;
--  * matavimo, tyrimo ar žaizdos įrašas nekeičiamas ir netrinamas: klaidingas pažymimas netinkamu su priežastimi ir lieka matomas;
--  * kokie laukai yra įraše, nurodo private.clinic_parts(), tą patį sąrašą gauna ir langas.

create function private.clinic_parts() returns jsonb language sql immutable set search_path = '' as $$ select '{
  "vital": [{"id":"pulsas","type":"num","lo":0,"hi":350},{"id":"kvepavimas","type":"num","lo":0,"hi":150},{"id":"spo2","type":"num","lo":0,"hi":100},{"id":"temperatura","type":"num","lo":10,"hi":47},{"id":"kraujospudis","type":"bp"},
    {"id":"samone","type":"pick","opts":["budrus","balsas","skausmas","nereaguoja"]},{"id":"gks","type":"gks"},{"id":"skausmas","type":"num","lo":0,"hi":10},{"id":"deguonis_duotas","type":"text"},{"id":"pastaba","type":"text"}],
  "test": [{"id":"gliukoze","type":"num","lo":0,"hi":100},{"id":"ketonai","type":"num","lo":0,"hi":30},{"id":"t_covid","type":"pick","opts":["neigiamas","teigiamas","neaiskus"]},{"id":"t_gripas","type":"pick","opts":["neigiamas","teigiamas","neaiskus"]},
    {"id":"t_nestumas","type":"pick","opts":["neigiamas","teigiamas","neaiskus"]},{"id":"t_slapimas","type":"text"},{"id":"pastaba","type":"text"}],
  "wound": [{"id":"z_vieta","type":"text","req":true},{"id":"z_rusis","type":"pick","req":true,"opts":["trauma","operacine","pragula","diabetine","venine","arterine","nudegimas","kita"]},{"id":"z_nudegimas","type":"num","lo":0,"hi":100},{"id":"z_kada","type":"text"},{"id":"z_priezastis","type":"text"},
    {"id":"z_ilgis","type":"num","lo":0,"hi":200},{"id":"z_plotis","type":"num","lo":0,"hi":200},{"id":"z_gylis","type":"num","lo":0,"hi":50},
    {"id":"z_dugnas","type":"many","opts":["epitelis","granuliacija","fibrinas","nekroze"]},{"id":"z_isskyros","type":"pick","opts":["nera","mazai","vidutiniskai","daug"]},{"id":"z_isskyru_rusis","type":"many","opts":["serozines","kraujingos","serozines_kraujingos","pulingos"]},{"id":"z_kvapas","type":"yn"},
    {"id":"z_krastai","type":"many","opts":["sveiki","maceruoti","uzsiverte","pakasti"]},{"id":"z_oda","type":"many","opts":["normali","paraudusi","silta","patinusi","maceruota","trapi"]},{"id":"skausmas","type":"num","lo":0,"hi":10},{"id":"z_kraujotaka","type":"text"},
    {"id":"z_vietiniai","type":"many","opts":["skausmas","paraudimas","siluma","tinimas","puliai","kvapas"]},{"id":"z_bendri","type":"many","opts":["karsciavimas","tachikardija","hipotenzija","sumisimas","bloga_savijauta"]},{"id":"z_rizika","type":"many","opts":["diabetas","imunitetas","kraujagysles","kreseta","neuropatija","pragulos"]},
    {"id":"z_plauta","type":"text"},{"id":"z_plovimas_ml","type":"num","lo":0,"hi":10000},{"id":"z_valymas","type":"text"},{"id":"z_tvarstis","type":"text"},{"id":"z_tvarstis2","type":"text"},{"id":"z_siulai","type":"text"},{"id":"z_stablige","type":"pick","opts":["skiepytas","reikia","neaisku"]},{"id":"z_antibiotikai","type":"text"},{"id":"pastaba","type":"text"}]
}'::jsonb $$;

create function private.clinic_list(what text) returns text language sql immutable set search_path = '' as $$ select case what when 'vital' then 'vitals' when 'test' then 'tests' when 'wound' then 'wounds' end $$;

-- Teigiama atranka galioja, kol medikas nenurodo, kad izoliuoti nereikia
create function private.clinic_risk(v public.clinic_visits) returns boolean language sql immutable set search_path = '' as $$
  select coalesce(jsonb_array_length(v.data #> '{scr,yes}') > 0, false) and v.data ->> 'izoliacija' is distinct from 'ne'
$$;
create function private.clinic_scr(p jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare y jsonb;
begin
  perform private.need(jsonb_typeof(p -> 'yes') = 'array', 'missing:scr');
  select coalesce(jsonb_agg(c order by n), '[]') into y from unnest(array['fever', 'resp', 'gut', 'rash', 'bleed', 'weak', 'contact', 'outbreak']) with ordinality x(c, n) where p -> 'yes' ? c;
  perform private.need(jsonb_array_length(y) = jsonb_array_length(p -> 'yes'), 'bad_request');
  perform private.need(jsonb_array_length(y) > 0 or coalesce((p ->> 'none')::boolean, false), 'missing:scr');
  return jsonb_build_object('yes', y, 'at', now(), 'by', private.name_of(auth.uid()));
end $$;

create function public.clinic_screen(p_visit uuid, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old;
begin
  perform private.need(old.status not in ('isejo', 'baigtas'), 'conflict');
  v.data := v.data || jsonb_build_object('scr', private.clinic_scr(p));
  perform private.clinic_store(old, v, 'screen');
end $$;

create function public.clinic_save_doc(p_visit uuid, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old; f jsonb; lack text[]; e text := trim(coalesce(p ->> 'exam', '')); c text := trim(coalesce(p ->> 'care', ''));
begin
  perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(old.status in ('vyksta', 'baigtas'), 'conflict');
  perform private.need(e <> '', 'missing:exam');
  perform private.need(length(e) <= 4000, 'bad_value:exam');
  perform private.need(length(c) <= 4000, 'bad_value:care');
  select fields into f from public.clinic_templates where team_id = v.team_id and version = v.template;
  v.data := (v.data - 'care' - array(select value ->> 'id' from jsonb_array_elements(f) where value ->> 'sec' = 'doc')) || private.clinic_data(f, 'doc', coalesce(p -> 'fields', '{}'))
    || jsonb_build_object('exam', e) || case when c <> '' then jsonb_build_object('care', c) else '{}' end;
  lack := private.clinic_lack(f, 'doc', v.data);
  perform private.need(cardinality(lack) = 0, 'missing:' || coalesce(lack[1], ''));
  perform private.clinic_store(old, v, 'doc');
end $$;

-- p_key sugalvoja naršyklė, todėl nutrūkus ryšiui pakartotas siuntimas antro įrašo nesukuria
create function public.clinic_add(p_visit uuid, p_version integer, p_what text, p_key uuid, p_at timestamptz, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits; k text := private.clinic_list(p_what); f jsonb; x jsonb; res jsonb := '{}'; r text;
begin
  perform private.need(k is not null and p_key is not null and jsonb_typeof(p) = 'object', 'bad_request');
  select * into v from public.clinic_visits where id = p_visit for update;
  r := private.clinic_role(v.mission_id);
  perform private.need(r in ('medikas', 'vadovas'), 'denied');
  if exists (select 1 from jsonb_array_elements(v.data -> k) where value ->> 'id' = p_key::text) then return; end if;
  v := private.clinic_take(p_visit, p_version);
  perform private.need(v.status <> 'isejo', 'conflict');
  perform private.need(p_at between v.arrived_at - interval '1 day' and now() + interval '5 minutes', 'bad_value:kada');
  perform private.need(coalesce(jsonb_array_length(v.data -> k), 0) < 200, 'bad_request');
  for f in select value from jsonb_array_elements(private.clinic_parts() -> p_what) loop
    x := p -> (f ->> 'id');
    if f ->> 'type' = 'many' then
      if jsonb_typeof(x) = 'array' and jsonb_array_length(x) > 0 then
        perform private.need(x <@ (f -> 'opts'), 'bad_value:' || (f ->> 'id'));
        res := res || jsonb_build_object(f ->> 'id', (select jsonb_agg(distinct value) from jsonb_array_elements(x)));
      end if;
    else
      res := res || jsonb_strip_nulls(jsonb_build_object(f ->> 'id', private.clinic_value(f, trim(coalesce(p ->> (f ->> 'id'), '')))));
    end if;
    perform private.need(not coalesce((f ->> 'req')::boolean, false) or res ? (f ->> 'id'), 'missing:' || (f ->> 'id'));
  end loop;
  perform private.need((res - 'pastaba') <> '{}', 'empty_entry');
  update public.clinic_visits set data = data || jsonb_build_object(k, coalesce(data -> k, '[]') || jsonb_build_object('id', p_key, 'at', p_at, 'by', private.name_of(auth.uid()), 'v', res)), version = version + 1 where id = p_visit;
  perform private.clinic_log(v.mission_id, p_visit, 'add_' || p_what, jsonb_build_object('entry', p_key));
end $$;

create function public.clinic_void(p_visit uuid, p_version integer, p_what text, p_entry uuid, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits := private.clinic_take(p_visit, p_version); k text := private.clinic_list(p_what); w text := trim(coalesce(p_reason, ''));
begin
  perform private.need(private.clinic_role(v.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(k is not null and exists (select 1 from jsonb_array_elements(v.data -> k) where value ->> 'id' = p_entry::text and not value ? 'void'), 'conflict');
  perform private.need(w <> '', 'missing:void_reason');
  perform private.need(length(w) <= 300, 'bad_value:void_reason');
  update public.clinic_visits set data = data || jsonb_build_object(k, (select jsonb_agg(case when value ->> 'id' = p_entry::text then value || jsonb_build_object('void', jsonb_build_object('by', private.name_of(auth.uid()), 'at', now(), 'reason', w)) else value end order by ordinality)
    from jsonb_array_elements(v.data -> k) with ordinality)), version = version + 1 where id = p_visit;
  perform private.clinic_log(v.mission_id, p_visit, 'void_' || p_what, jsonb_build_object('entry', p_entry, 'reason', w));
end $$;

do $$ declare c record; f text; begin
  for c in select * from (values
    ('private.clinic_view(public.clinic_visits,boolean)', '    || case when medic and v.data ? ''mds''', '    || case when v.data ? ''scr'' then jsonb_build_object(''scr'', v.data -> ''scr'') else ''{}'' end
    || case when medic then (select coalesce(jsonb_object_agg(key, value), ''{}'') from jsonb_each(v.data) where key in (''exam'', ''care'', ''vitals'', ''tests'', ''wounds'')) else ''{}'' end
    || case when medic and v.data ? ''mds'''),
    ('public.clinic_state(text)', '''missing'', to_jsonb(private.clinic_missing(v))', '''risk'', private.clinic_risk(v), ''missing'', to_jsonb(private.clinic_missing(v) || case when v.data ? ''scr'' or v.status in (''isejo'', ''baigtas'') then ''{}''::text[] else array[''scr''] end)'),
    ('public.clinic_card(uuid)', '''missing'', to_jsonb(private.clinic_missing(v))', '''risk'', private.clinic_risk(v), ''parts'', case when medic then private.clinic_parts() end, ''missing'', to_jsonb(private.clinic_missing(v) || case when v.data ? ''scr'' or v.status in (''isejo'', ''baigtas'') then ''{}''::text[] else array[''scr''] end)'),
    ('public.clinic_register(text,uuid,integer,jsonb)', '  update public.clinic_visits set name', '  if p ? ''scr'' then v.data := v.data || jsonb_build_object(''scr'', private.clinic_scr(p -> ''scr'')); end if;
  update public.clinic_visits set name')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;

revoke execute on function private.clinic_parts(), private.clinic_list(text), private.clinic_risk(public.clinic_visits), private.clinic_scr(jsonb), public.clinic_screen(uuid, integer, jsonb), public.clinic_save_doc(uuid, integer, jsonb),
  public.clinic_add(uuid, integer, text, uuid, timestamptz, jsonb), public.clinic_void(uuid, integer, text, uuid, text) from public, anon, authenticated;
grant execute on function public.clinic_screen(uuid, integer, jsonb), public.clinic_save_doc(uuid, integer, jsonb), public.clinic_add(uuid, integer, text, uuid, timestamptz, jsonb), public.clinic_void(uuid, integer, text, uuid, text) to authenticated;
