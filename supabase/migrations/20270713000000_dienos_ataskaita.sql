-- Klinika: baigtas apsilankymas su MDS žymomis ir dienos pacientų ataskaita.
-- Paleidžiama vieną kartą po 20270712000000_moduliu_jungikliai.sql.
--
-- Taisyklės:
--  * naujų lentelių ir stulpelių nėra: žymos yra kortelės duomenyse (clinic_visits.data, raktas „mds“), todėl iš misijos serverio į debesį keliauja kartu su kortele;
--  * žyma – MDS eilutės numeris kaip LEMT kortelėje (Ukrainos ir Moldovos variantas nuo 2022-11): 4–29 būklės, 30–35 procedūros, 36–42 baigtis, 43 reabilitacija, 44–46 ryšys su įvykiu, 47–50 pažeidžiamumas ir smurtas;
--  * ataskaita niekur nelaikoma, ji kaskart suskaičiuojama iš baigtų apsilankymų; diena – kada apsilankymas baigtas misijos vietos laiku;
--  * patvirtinimas – žurnalo įrašas su tos akimirkos skaičiais. Jis nekeičiamas; pataisymas yra naujas patvirtinimas su priežastimi;
--  * ataskaitą mato klinikos vadovas ir valdymo grandis, tvirtina tik klinikos vadovas. Vardų joje nėra.
alter table public.clinic_visits drop constraint clinic_visits_status_check;
alter table public.clinic_visits add constraint clinic_visits_status_check check (status in ('rusiavimas', 'gydytojas', 'vyksta', 'isejo', 'baigtas'));

-- Kortelės vaizdas papildomas žymomis; pagal jį clinic_store įrašo, kas pasikeitė
create or replace function private.clinic_view(v public.clinic_visits, medic boolean) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', v.name, 'age', v.age, 'sex', v.sex, 'why', v.why, 'informed', v.informed)
    || case when medic then jsonb_build_object('allergy', v.allergy, 'allergy_text', v.allergy_text, 'triage', v.triage) else '{}' end
    || case when medic and v.data ? 'mds' then jsonb_build_object('mds', v.data -> 'mds') else '{}' end
    || coalesce((select jsonb_object_agg(d.key, d.value) from jsonb_each(v.data) d join public.clinic_templates t on t.team_id = v.team_id and t.version = v.template
         join lateral jsonb_array_elements(t.fields) f on f.value ->> 'id' = d.key where medic or f.value ->> 'sec' = 'reg'), '{}')
$$;

-- Baigti apsilankymą arba pataisyti jau baigto žymas
create function public.clinic_finish(p_visit uuid, p_version integer, p_rows integer[]) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old; r integer[];
begin
  perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
  perform private.need(old.status in ('vyksta', 'baigtas'), 'conflict');
  select coalesce(array_agg(distinct x order by x), '{}') into r from unnest(p_rows) x;
  perform private.need(not exists (select 1 from unnest(r) x where x is null or x not between 4 and 50), 'bad_request');
  -- Atvežtam mirusiam būklė neprivaloma
  perform private.need(41 = any(r) or exists (select 1 from unnest(r) x where x between 4 and 29), 'missing:mds_cond');
  perform private.need((select count(*) = 1 from unnest(r) x where x between 44 and 46), 'missing:mds_rel');
  perform private.need((select count(*) = 1 from unnest(r) x where x between 36 and 42), 'missing:mds_out');
  v.data := v.data || jsonb_build_object('mds', to_jsonb(r));
  if old.status = 'vyksta' then v.status := 'baigtas'; v.left_at := now(); end if;
  perform private.clinic_store(old, v, case when old.status = 'vyksta' then 'finish' else 'mds' end);
end $$;

create or replace function public.clinic_move(p_visit uuid, p_version integer, p_to text) returns void language plpgsql security definer set search_path = '' as $$
declare old public.clinic_visits := private.clinic_take(p_visit, p_version); v public.clinic_visits := old;
begin
  if p_to = 'isejo' then
    perform private.need(old.status in ('rusiavimas', 'gydytojas'), 'conflict');
    v.left_at := now();
  elsif p_to = 'grizo' then
    perform private.need(old.status = 'isejo', 'conflict');
    p_to := case when old.triage is null then 'rusiavimas' else 'gydytojas' end; v.left_at := null; v.waiting_at := now();
  else
    perform private.need(private.clinic_role(old.mission_id) in ('medikas', 'vadovas'), 'denied');
    -- iš „baigtas“ grąžinama, jei apsilankymas baigtas per klaidą; žymos lieka
    perform private.need((old.status, p_to) in (('gydytojas', 'vyksta'), ('vyksta', 'gydytojas'), ('baigtas', 'vyksta')), 'conflict');
    v.waiting_at := now(); v.left_at := null;
  end if;
  v.status := p_to;
  perform private.clinic_store(old, v, 'move');
end $$;

-- Misijos vietos diena, kurią apsilankymas baigtas
create function private.clinic_left_day(p_id text, p_at timestamptz) returns date language sql stable security definer set search_path = '' as $$
  select (p_at at time zone (select tz from public.missions where id = p_id))::date
$$;

-- ============ Dienos skaičiai ============
-- sex: { vyras: [iki 1, 1–4, 5–17, 18–64, 65+, amžius neįrašytas] }, rows: { eilutė: [iki 5 m., 5 m. ir vyresni, amžius neįrašytas] }
create function private.clinic_tally(p_id text, d date) returns jsonb language sql stable security definer set search_path = '' as $$
  with v as (select coalesce(sex, 'nera') sex, age, data from public.clinic_visits where mission_id = p_id and status = 'baigtas' and private.clinic_left_day(p_id, left_at) = d)
  select jsonb_build_object('total', (select count(*) from v),
    'sex', coalesce((select jsonb_object_agg(sex, a) from (select sex, jsonb_build_array(count(*) filter (where age < 1), count(*) filter (where age between 1 and 4), count(*) filter (where age between 5 and 17),
      count(*) filter (where age between 18 and 64), count(*) filter (where age >= 65), count(*) filter (where age is null)) a from v group by sex) x), '{}'),
    'rows', coalesce((select jsonb_object_agg(no, a) from (select no, jsonb_build_array(count(*) filter (where age < 5), count(*) filter (where age >= 5), count(*) filter (where age is null)) a
      from v, jsonb_array_elements_text(data -> 'mds') no group by no) x), '{}'))
$$;
create function private.clinic_day_lack(p_id text, d date) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'no', no, 'missing', to_jsonb(array_remove(array[case when age is null then 'age' end, case when sex is null then 'sex' end], null))) order by no), '[]')
  from public.clinic_visits where mission_id = p_id and status = 'baigtas' and private.clinic_left_day(p_id, left_at) = d and (age is null or sex is null)
$$;

create function public.clinic_report(p_id text, p_day date) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r text := private.clinic_role(p_id); now_d date; d date; t jsonb;
begin
  perform private.need(r in ('vadovas', 'valdymas'), 'denied');
  now_d := private.mission_today(p_id); d := least(coalesce(p_day, now_d), now_d); t := private.clinic_tally(p_id, d);
  return jsonb_build_object('day', d, 'today', now_d, 'tally', t, 'hash', md5(t::text), 'lack', private.clinic_day_lack(p_id, d),
    'inside', case when d = now_d then (select count(*) from public.clinic_visits where mission_id = p_id and status in ('rusiavimas', 'gydytojas', 'vyksta')) else 0 end,
    'gone', (select count(*) from public.clinic_visits where mission_id = p_id and status = 'isejo' and private.clinic_left_day(p_id, left_at) = d),
    'days', (select jsonb_agg(jsonb_build_object('day', x.day, 'n', x.n, 'ok', exists (select 1 from public.clinic_log l where l.mission_id = p_id and l.action = 'report' and l.detail ->> 'day' = x.day::text)) order by x.day desc)
      from (select y.day, sum(y.n) n from (select private.clinic_left_day(p_id, left_at) as day, 1 n from public.clinic_visits where mission_id = p_id and status = 'baigtas'
        union all select now_d, 0 union all select d, 0
        union all select (detail ->> 'day')::date, 0 from public.clinic_log where mission_id = p_id and action = 'report') y group by y.day) x),
    'approved', (select coalesce(jsonb_agg(jsonb_build_object('at', at, 'by', by_name) || detail order by id desc), '[]') from public.clinic_log where mission_id = p_id and action = 'report' and detail ->> 'day' = d::text));
end $$;

-- p_hash – skaičiai, kuriuos žmogus matė: jei kas nors tuo metu pakeista, tvirtinti neleidžiama
create function public.clinic_report_approve(p_id text, p_day date, p_hash text, p_note text, p_reason text) returns void language plpgsql security definer set search_path = '' as $$
declare t jsonb; last jsonb; n text := trim(coalesce(p_note, '')); w text := trim(coalesce(p_reason, ''));
begin
  perform private.need(private.clinic_role(p_id) = 'vadovas', 'denied');
  perform private.clinic_demo();
  -- Klinikos eilutė paliečiama tyčia: taip suveikia uždarytos ir misijos serveriui perduotos misijos užraktai, o du tvirtinimai eina paeiliui
  update public.clinics set code = code where mission_id = p_id;
  perform private.need(found, 'clinic_closed');
  perform private.need(p_day <= private.mission_today(p_id), 'bad_request');
  perform private.need(length(n) <= 2000, 'bad_value:note');
  perform private.need(length(w) <= 300, 'bad_value:reason');
  t := private.clinic_tally(p_id, p_day);
  perform private.need(md5(t::text) = p_hash, 'conflict');
  perform private.need(private.clinic_day_lack(p_id, p_day) = '[]', 'report_lack');
  select detail into last from public.clinic_log where mission_id = p_id and action = 'report' and detail ->> 'day' = p_day::text order by id desc limit 1;
  if last is not null then
    perform private.need(last ->> 'hash' <> p_hash or last ->> 'note' <> n, 'report_same');
    perform private.need(w <> '', 'missing:reason');
  end if;
  perform private.clinic_log(p_id, null, 'report', jsonb_build_object('day', p_day, 'n', t -> 'total', 'hash', p_hash, 'note', n, 'reason', w, 'tally', t));
end $$;

-- ============ Esamos funkcijos ============
-- Keičiama tik nurodyta vieta; jei jos nėra, migracija sustoja
do $$ declare c record; f text; begin
  for c in select * from (values
    ('public.clinic_state(text)', '''isejo'', count(*) filter (where status = ''isejo'' and day = d)', '''isejo'', count(*) filter (where status = ''isejo'' and day = d), ''baigtas'', count(*) filter (where status = ''baigtas'' and private.clinic_left_day(p_id, left_at) = d)'),
    ('public.clinic_state(text)', '(v.status <> ''isejo'' or v.day = d)', '(v.status not in (''isejo'', ''baigtas'') or v.status = ''isejo'' and v.day = d or v.status = ''baigtas'' and private.clinic_left_day(p_id, v.left_at) = d)'),
    -- Pažeidžiamumą ir smurtą (47–50) kortelėje mato tik medikai ir klinikos vadovas
    ('public.clinic_card(uuid)', '''data'', private.clinic_view(v, medic)', '''data'', private.clinic_view(case when r = ''valdymas'' then private.clinic_shielded(v) else v end, medic)'),
    ('public.clinic_history(text)', 'when x.visit_id is null then x.detail else', 'when x.visit_id is null then x.detail - ''tally'' - ''note'' - ''hash'' else'),
    ('private.closing_open(text)', 'status <> ''isejo''', 'status not in (''isejo'', ''baigtas'')')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;
create function private.clinic_shielded(v public.clinic_visits) returns public.clinic_visits language plpgsql immutable set search_path = '' as $$
begin
  if v.data ? 'mds' then v.data := v.data || jsonb_build_object('mds', (select coalesce(jsonb_agg(x order by x), '[]') from jsonb_array_elements(v.data -> 'mds') x where x::int < 47)); end if;
  return v;
end $$;

revoke execute on function private.clinic_left_day(text, timestamptz), private.clinic_tally(text, date), private.clinic_day_lack(text, date), private.clinic_shielded(public.clinic_visits),
  public.clinic_finish(uuid, integer, integer[]), public.clinic_report(text, date), public.clinic_report_approve(text, date, text, text, text) from public, anon, authenticated;
grant execute on function public.clinic_finish(uuid, integer, integer[]), public.clinic_report(text, date), public.clinic_report_approve(text, date, text, text, text) to authenticated;
