-- Klinika: siuntimas į kitą įstaigą (SOP 30, 76 ir 77 priedai), kontrolės sąrašas (75), paciento nuorašas ir atmintinės (65, 83, 90).
-- Paleidžiama vieną kartą po 20270802000000_alergiju_grupes.sql.
--
--  * viskas laikoma kortelės duomenyse, naujų stulpelių nėra: ref – siuntimas, ctrls – kontrolės vizitai, slips – pacientui atiduoti lapai;
--  * siuntimo patikros sąrašas išvykimo neužrakina: skubiu atveju galima išvykti ir be visko, bet tada rašoma kodėl, o kas liko nepadaryta, įrašoma (ref.go.lack);
--  * pacientui atiduotas lapas įrašomas toks, koks buvo: kalba, tekstai, vaistai. Todėl vėliau matyti, ką pacientas gavo, ir tą patį lapą galima atspausdinti dar kartą;
--  * sistema tekstų neverčia: kita kalba atiduodamam lapui medikas patvirtina, kad tekstas išverstas ir patikrintas.

create function private.clinic_out_parts() returns jsonb language sql immutable set search_path = '' as $$ select '{
  "ref": [{"id":"r_kam","type":"text","req":true},{"id":"r_diagnoze","type":"area","req":true},{"id":"r_priezastis","type":"area","req":true},{"id":"r_alergijos","type":"text"},{"id":"r_atsargumas","type":"text"},{"id":"r_sutikimas","type":"pick","opts":["pasirase","zodziu","negali"]},
    {"id":"r_valdzia","type":"yn"},{"id":"r_informuota","type":"yn"},{"id":"r_veza","type":"pick","opts":["vietos","kita","mes"]},{"id":"r_vadovas","type":"yn"},{"id":"r_pavaduotojas","type":"yn"},{"id":"r_lydi","type":"text"},{"id":"r_transportas","type":"yn"},{"id":"r_stebejimas","type":"yn"},{"id":"r_deguonis","type":"text"},
    {"id":"r_patikra","type":"many","opts":["tapatybe","dokumentai","izoliacija","skausmas","deguonis","stabilus","iranga"]},{"id":"pastaba","type":"text"}],
  "ctrl": [{"id":"k_data","type":"date","req":true},{"id":"k_kodel","type":"text","req":true},{"id":"k_kur","type":"text"}],
  "slip": [{"id":"sl_kalba","type":"pick","req":true,"opts":["lt","en","es"]},{"id":"sl_dalys","type":"many","req":true,"opts":["nuorasas","vaistai","salutinis","zaizda","kortele"]},{"id":"sl_diagnoze","type":"area"},{"id":"sl_pagalba","type":"area"},{"id":"sl_rekomendacijos","type":"area"},
    {"id":"sl_kartai","type":"num","lo":1,"hi":10},{"id":"sl_dienos","type":"num","lo":1,"hi":30},{"id":"sl_kuo","type":"pick","opts":["fiziologinis","vanduo"]},{"id":"sl_rezimas","type":"many","opts":["sausa","dusas","nemirkyti","pakelti","ramybe","saltis"]},{"id":"sl_zaizda","type":"area"},{"id":"sl_isversta","type":"yn"}]
}'::jsonb $$;

create or replace function private.clinic_list(what text) returns text language sql immutable set search_path = '' as $$
  select case what when 'vital' then 'vitals' when 'test' then 'tests' when 'wound' then 'wounds' when 'rx' then 'rx' when 'given' then 'given' when 'vax' then 'vax' when 'ctrl' then 'ctrls' when 'slip' then 'slips' end
$$;

-- Papildomos kontrolės vizito ir paciento lapo taisyklės
create function private.clinic_out(v public.clinic_visits, what text, p jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare x jsonb := p; m jsonb;
begin
  if what = 'ctrl' then
    perform private.need((x ->> 'k_data')::date between v.arrived_at::date and v.arrived_at::date + 366, 'bad_value:k_data');
    return x;
  end if;
  if x ->> 'sl_kalba' <> 'lt' and x ?| array['sl_diagnoze', 'sl_pagalba', 'sl_rekomendacijos', 'sl_zaizda'] then perform private.need(x ->> 'sl_isversta' is not distinct from 'taip', 'missing:sl_isversta'); else x := x - 'sl_isversta'; end if;
  if x -> 'sl_dalys' ? 'vaistai' then
    select jsonb_agg(value -> 'v' order by value ->> 'at') into m from jsonb_array_elements(coalesce(v.data -> 'rx', '[]') || coalesce(v.data -> 'given', '[]')) where value #>> '{v,v_kur}' = 'namo' and not value ? 'void' and not value -> 'v' ? 'v_rx';
    perform private.need(m is not null, 'slip_no_meds');
    x := x || jsonb_build_object('meds', (select jsonb_agg((select jsonb_object_agg(key, value) from jsonb_each(e.value) where key in ('v_vaistas', 'v_doze', 'v_kelias', 'v_dienos', 'v_rytas', 'v_pietus', 'v_vakaras', 'v_naktis'))) from jsonb_array_elements(m) e));
  end if;
  if x -> 'sl_dalys' ? 'nuorasas' then
    x := x || jsonb_strip_nulls(jsonb_build_object('ctrl', (select (value -> 'v') - 'k_kodel' from jsonb_array_elements(v.data -> 'ctrls') where not value ? 'void' and not value ? 'rev' order by value #>> '{v,k_data}' limit 1), 'kam', v.data #>> '{ref,v,r_kam}'));
  end if;
  return x;
end $$;

-- Ko trūksta prieš išvykstant. Matavimai turi būti ne senesni kaip valandos.
create function private.clinic_ref_lack(v public.clinic_visits) returns text[] language sql stable set search_path = '' as $$
  select array_remove(array(select id from unnest(array['r_valdzia', 'r_informuota', 'r_transportas'] || case when r ->> 'r_veza' = 'mes' then array['r_vadovas', 'r_pavaduotojas'] else '{}' end) id where r ->> id is distinct from 'taip')
    || array(select id from unnest(array['r_sutikimas', 'r_veza'] || case when r ->> 'r_veza' = 'mes' then array['r_lydi'] else '{}' end) id where not r ? id)
    || array[case when not v.data ? 'exam' then 'exam' end, case when not exists (select 1 from jsonb_array_elements(v.data -> 'vitals') where not value ? 'void' and (value ->> 'at')::timestamptz > coalesce((v.data #>> '{ref,go,at}')::timestamptz, now()) - interval '1 hour') then 'vital' end]
    || array(select 'p_' || o from unnest(array['tapatybe', 'dokumentai', 'izoliacija', 'skausmas', 'deguonis', 'stabilus', 'iranga']) o where not coalesce(r -> 'r_patikra' ? o, false)), null)
  from (select coalesce(v.data #> '{ref,v}', '{}') r) x
$$;

create function public.clinic_save_ref(p_visit uuid, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old; t jsonb; f jsonb; x jsonb; res jsonb := '{}'; lack text[];
begin
  perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
  -- išvykus siuntimas nebekeičiamas; jei pacientas neišvyko, pirmiausia atšaukiamas išvykimas
  perform private.need(old.status in ('vyksta', 'baigtas') and old.data #> '{ref,go}' is null, 'conflict');
  perform private.need(jsonb_typeof(p -> 'v') = 'object', 'bad_request');
  for f in select value from jsonb_array_elements(private.clinic_out_parts() -> 'ref') loop
    x := p -> 'v' -> (f ->> 'id');
    if f ->> 'type' = 'many' then
      if jsonb_typeof(x) = 'array' and jsonb_array_length(x) > 0 then
        perform private.need(x <@ (f -> 'opts'), 'bad_value:' || (f ->> 'id'));
        res := res || jsonb_build_object(f ->> 'id', (select jsonb_agg(distinct value) from jsonb_array_elements(x)));
      end if;
    else res := res || jsonb_strip_nulls(jsonb_build_object(f ->> 'id', private.clinic_value(f, trim(coalesce(x #>> '{}', '')))));
    end if;
    perform private.need(not coalesce((f ->> 'req')::boolean, false) or res ? (f ->> 'id'), 'missing:' || (f ->> 'id'));
  end loop;
  if res ->> 'r_veza' is distinct from 'mes' then res := res - 'r_vadovas' - 'r_pavaduotojas'; end if;
  select fields into t from public.clinic_templates where team_id = v.team_id and version = v.template;
  v.data := (v.data - array(select value ->> 'id' from jsonb_array_elements(t) where value ->> 'sec' = 'ref')) || private.clinic_data(t, 'ref', coalesce(p -> 'fields', '{}')) || jsonb_build_object('ref', jsonb_build_object('v', res, 'at', now(), 'by', private.name_of(auth.uid())));
  -- išvykimo laikas įrašomas pažymint išvykimą
  lack := array_remove(private.clinic_lack(t, 'ref', v.data), 'perd_isvyko');
  perform private.need(cardinality(lack) = 0, 'missing:' || coalesce(lack[1], ''));
  perform private.clinic_store(old, v, 'ref');
end $$;

-- go – išvyko, got – įstaiga priėmė, undo – vis dėlto neišvyko
create function public.clinic_ref_step(p_visit uuid, p_version integer, p_step text, p_at timestamptz, p_text text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits := private.clinic_take(p_visit, p_version); r jsonb := v.data -> 'ref'; w text := trim(coalesce(p_text, '')); lack text[] := private.clinic_ref_lack(v); me text := private.name_of(auth.uid());
begin
  perform private.need(private.clinic_role(v.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(p_step in ('go', 'got', 'undo'), 'bad_request');
  perform private.need(v.status in ('vyksta', 'baigtas') and r is not null and (r ? 'go') = (p_step <> 'go') and not r ? 'got', 'conflict');
  perform private.need(length(w) <= 300, 'bad_value:' || case p_step when 'go' then 'r_be' when 'got' then 'r_prieme' else 'void_reason' end);
  if p_step = 'go' then
    perform private.need(cardinality(lack) = 0 or w <> '', 'missing:r_be');
    perform private.need(p_at between date_trunc('minute', v.arrived_at) and now() + interval '5 minutes', 'bad_value:kada');
    r := r || jsonb_build_object('go', jsonb_build_object('at', p_at, 'by', me) || case when cardinality(lack) > 0 then jsonb_build_object('why', w, 'lack', to_jsonb(lack)) else '{}' end);
  elsif p_step = 'got' then
    perform private.need(w <> '', 'missing:r_prieme');
    perform private.need(p_at between date_trunc('minute', (r #>> '{go,at}')::timestamptz) and now() + interval '5 minutes', 'bad_value:kada');
    r := r || jsonb_build_object('got', jsonb_build_object('at', p_at, 'by', me, 'who', w));
  else
    perform private.need(w <> '', 'missing:void_reason');
    r := r - 'go';
  end if;
  update public.clinic_visits set data = data || jsonb_build_object('ref', r), version = version + 1 where id = p_visit;
  perform private.clinic_log(v.mission_id, p_visit, 'ref_' || p_step, jsonb_build_object('reason', w));
end $$;

-- Kuo baigėsi kontrolės vizitas
create function public.clinic_ctrl_done(p_visit uuid, p_version integer, p_entry uuid, p_res text, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits := private.clinic_take(p_visit, p_version); w text := trim(coalesce(p_note, ''));
begin
  perform private.need(private.clinic_role(v.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(coalesce(p_res, '') <> '', 'missing:k_baigtis');
  perform private.need(p_res in ('atvyko', 'neatvyko', 'nereikia'), 'bad_request');
  perform private.need(length(w) <= 300, 'bad_value:pastaba');
  perform private.need(exists (select 1 from jsonb_array_elements(v.data -> 'ctrls') where value ->> 'id' = p_entry::text and not value ? 'void'), 'conflict');
  update public.clinic_visits set data = data || jsonb_build_object('ctrls', (select jsonb_agg(case when value ->> 'id' = p_entry::text then value || jsonb_build_object('rev', jsonb_build_object('by', private.name_of(auth.uid()), 'at', now(), 'res', p_res, 'note', w)) else value end order by ordinality)
    from jsonb_array_elements(v.data -> 'ctrls') with ordinality)), version = version + 1 where id = p_visit;
  perform private.clinic_log(v.mission_id, p_visit, 'ctrl_done', jsonb_build_object('entry', p_entry, 'reason', w));
end $$;

-- Misijos kontrolės ir perdavimų sąrašas. nodate – baigta su žyma „reikės kontrolės“ (MDS 37), bet kontrolės data neįrašyta
create function public.clinic_followup(p_id text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare res jsonb;
begin
  perform private.need(private.clinic_role(p_id) in ('medikas', 'vadovas', 'valdymas'), 'denied');
  if not exists (select 1 from public.clinic_log where mission_id = p_id and visit_id is null and by_user = auth.uid() and action = 'followup' and at > now() - interval '10 minutes') then
    perform private.clinic_log(p_id, null, 'followup', '{}');
  end if;
  with v as (select id, data, status, left_at, jsonb_build_object('visit', id, 'no', no, 'name', name, 'unknown_no', unknown_no, 'version', version) who from public.clinic_visits where mission_id = p_id)
  select jsonb_build_object(
    'ctrls', (select coalesce(jsonb_agg(value || who order by value #>> '{v,k_data}', value ->> 'at'), '[]') from v, jsonb_array_elements(data -> 'ctrls') where not value ? 'void'),
    'nodate', (select coalesce(jsonb_agg(who || jsonb_build_object('at', left_at) order by left_at), '[]') from v where status = 'baigtas' and data -> 'mds' @> '37' and not exists (select 1 from jsonb_array_elements(data -> 'ctrls') where not value ? 'void')),
    'refs', (select coalesce(jsonb_agg(who || jsonb_build_object('ref', data -> 'ref') order by coalesce(data #>> '{ref,go,at}', data #>> '{ref,at}') desc), '[]') from v where data ? 'ref')) into res;
  return res;
end $$;

do $$ declare c record; f text; begin
  for c in select * from (values
    -- namo išduodamo vaisto lentelė pacientui: kiek išgerti ryte, dieną, vakare ir nakčiai (65 priedas)
    ('private.clinic_med_parts()', '{"id":"v_trukme","type":"text"}', '{"id":"v_rytas","type":"text"},{"id":"v_pietus","type":"text"},{"id":"v_vakaras","type":"text"},{"id":"v_naktis","type":"text"},{"id":"v_trukme","type":"text"}'),
    ('private.clinic_med(public.clinic_visits,text,jsonb)', 'if what not in (''rx''', 'if what in (''ctrl'', ''slip'') then return private.clinic_out(v, what, p); end if;
  if what not in (''rx'''),
    ('private.clinic_med(public.clinic_visits,text,jsonb)', 'x := x - ''v_dienos'';', 'x := x - array[''v_dienos'', ''v_rytas'', ''v_pietus'', ''v_vakaras'', ''v_naktis''];'),
    ('private.clinic_parts()', '|| private.clinic_med_parts()', '|| private.clinic_med_parts() || private.clinic_out_parts()'),
    ('private.clinic_view(public.clinic_visits,boolean)', '''given'', ''vax'')', '''given'', ''vax'', ''ref'', ''ctrls'', ''slips'')'),
    ('public.clinic_card(uuid)', '''parts'', case when medic', '''ref_lack'', case when medic and v.data ? ''ref'' then to_jsonb(private.clinic_ref_lack(v)) end, ''parts'', case when medic')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;

revoke execute on function private.clinic_out_parts(), private.clinic_out(public.clinic_visits, text, jsonb), private.clinic_ref_lack(public.clinic_visits), public.clinic_save_ref(uuid, integer, jsonb), public.clinic_ref_step(uuid, integer, text, timestamptz, text),
  public.clinic_ctrl_done(uuid, integer, uuid, text, text), public.clinic_followup(text) from public, anon, authenticated;
grant execute on function public.clinic_save_ref(uuid, integer, jsonb), public.clinic_ref_step(uuid, integer, text, timestamptz, text), public.clinic_ctrl_done(uuid, integer, uuid, text, text), public.clinic_followup(text) to authenticated;
