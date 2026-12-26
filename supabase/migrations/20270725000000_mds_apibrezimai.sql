-- Klinika: dienos ataskaita sutikrinta su PSO MDS apibrėžimais (SOP 16 priedas, 2019 m.) ir LEMT dienos ataskaitos forma (13 priedas).
-- Paleidžiama vieną kartą po 20270713000000_dienos_ataskaita.sql.
--
--  * 17 ir 19–22 eilutės skiriasi: LEMT kortelėje (ukr) jos nurodytos, bendroje PSO formoje (std) 17 yra ūminė hemoraginė karštligė, o 19–22 kiekvienai nelaimei parenka EMTCC;
--  * misijos rinkinys – žurnalo įrašas „mds_set“ su diena, nuo kurios galioja, todėl naujų stulpelių nėra ir jis keliauja kartu su misija. Vienos dienos ataskaitoje dviejų rinkinių nebūna;
--  * prie dienos skaičių rodoma ir suma nuo klinikos pradžios: konsultacijos, atvežti mirę, mirę klinikoje;
--  * pažeidžiamas vaikas – iki 18 m., pažeidžiamas suaugęs – nuo 18 m.
create function private.clinic_mds(p_id text, d date) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((select detail from public.clinic_log where mission_id = p_id and action = 'mds_set' and (detail ->> 'from')::date <= d order by id desc limit 1),
    '{"kind": "ukr", "extra": ["", "", "", ""]}')
$$;
create function private.clinic_mds_state(p_id text) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('now', a, 'next', case when b <> a then b end)
  from (select private.clinic_mds(p_id, d) a, private.clinic_mds(p_id, d + 1) b from private.mission_today(p_id) d) x
$$;
-- Jei šiandien jau yra baigtų apsilankymų ar patvirtinta ataskaita, naujas rinkinys galioja nuo rytojaus. Grąžina dieną, nuo kurios galioja
create function public.set_clinic_mds(p_id text, p_kind text, p_extra text[]) returns date language plpgsql security definer set search_path = '' as $$
declare d date; e jsonb;
begin
  perform private.need(private.clinic_role(p_id) = 'vadovas', 'denied');
  perform private.clinic_demo();
  update public.clinics set code = code where mission_id = p_id; -- užraktai, kaip tvirtinant ataskaitą
  perform private.need(found, 'clinic_closed');
  perform private.need(p_kind in ('ukr', 'std') and cardinality(p_extra) = 4, 'bad_request');
  select jsonb_agg(case when p_kind = 'std' then trim(coalesce(x, '')) else '' end order by n) into e from unnest(p_extra) with ordinality u(x, n);
  perform private.need(not exists (select 1 from jsonb_array_elements_text(e) x where length(x) > 60), 'bad_value:mds_extra');
  d := private.mission_today(p_id);
  if exists (select 1 from public.clinic_visits where mission_id = p_id and status = 'baigtas' and private.clinic_left_day(p_id, left_at) = d)
    or exists (select 1 from public.clinic_log where mission_id = p_id and action = 'report' and detail ->> 'day' = d::text) then d := d + 1; end if;
  perform private.clinic_log(p_id, null, 'mds_set', jsonb_build_object('kind', p_kind, 'extra', e, 'from', d));
  return d;
end $$;

-- Nuo klinikos pradžios iki dienos pabaigos: [iki 5 m., 5 m. ir vyresni, amžius neįrašytas]
create function private.clinic_event(p_id text, d date) returns jsonb language sql stable security definer set search_path = '' as $$
  with v as (select age, data -> 'mds' m from public.clinic_visits where mission_id = p_id and status = 'baigtas' and private.clinic_left_day(p_id, left_at) <= d)
  select jsonb_build_object('all', jsonb_build_array(count(*) filter (where age < 5), count(*) filter (where age >= 5), count(*) filter (where age is null)),
    '41', jsonb_build_array(count(*) filter (where age < 5 and m @> '41'), count(*) filter (where age >= 5 and m @> '41'), count(*) filter (where age is null and m @> '41')),
    '42', jsonb_build_array(count(*) filter (where age < 5 and m @> '42'), count(*) filter (where age >= 5 and m @> '42'), count(*) filter (where age is null and m @> '42'))) from v
$$;

do $$ declare c record; f text; begin
  for c in select * from (values
    ('public.clinic_finish(uuid,integer,integer[])', 'r integer[];', 'r integer[]; s jsonb;'),
    ('public.clinic_finish(uuid,integer,integer[])', '  v.data := v.data ||', '  perform private.need(not (47 = any(r) and coalesce(old.age, 0) >= 18), ''mds_child'');
  perform private.need(not (48 = any(r) and coalesce(old.age, 18) < 18), ''mds_adult'');
  s := private.clinic_mds(old.mission_id, coalesce(private.clinic_left_day(old.mission_id, old.left_at), private.mission_today(old.mission_id)));
  perform private.need(s ->> ''kind'' = ''ukr'' or not exists (select 1 from unnest(r) x where x between 19 and 22 and s -> ''extra'' ->> (x - 19) = ''''), ''bad_request'');
  v.data := v.data ||'),
    ('public.clinic_state(text)', '''now'', now(),', '''now'', now(), ''mds'', private.clinic_mds_state(p_id),'),
    ('public.clinic_card(uuid)', '''medic'', medic,', '''medic'', medic, ''mds'', private.clinic_mds(v.mission_id, coalesce(case when v.status = ''baigtas'' then private.clinic_left_day(v.mission_id, v.left_at) end, private.mission_today(v.mission_id))),'),
    ('public.clinic_report(text,date)', '''tally'', t,', '''tally'', t, ''mds'', private.clinic_mds(p_id, d), ''event'', private.clinic_event(p_id, d),'),
    ('public.clinic_report_approve(text,date,text,text,text)', '''tally'', t)', '''tally'', t, ''mds'', private.clinic_mds(p_id, p_day), ''event'', private.clinic_event(p_id, p_day))'),
    ('public.clinic_history(text)', '- ''tally''', '- ''tally'' - ''mds'' - ''event''')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;

revoke execute on function private.clinic_mds(text, date), private.clinic_mds_state(text), private.clinic_event(text, date), public.set_clinic_mds(text, text, text[]) from public, anon, authenticated;
grant execute on function public.set_clinic_mds(text, text, text[]) to authenticated;
