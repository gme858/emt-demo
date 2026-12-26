-- Klinika: mirtys (SOP 24 ir 27 priedai), gimimai ir naujagimio kortelė (23, 25, 26), vaikų skysčių balansas (80).
-- Paleidžiama vieną kartą po 20270805000000_siuntimas_ir_isleidimas.sql.
--
--  * trys nauji įrašų sąrašai kortelės duomenyse: deaths, births (motinos kortelėje), fluids. Naujų stulpelių nėra;
--  * mirtis kortelėje gali būti tik viena: klaidingą pirmiausia reikia pažymėti klaidinga;
--  * naujagimio kortelė sukuriama iš gimimo įrašo atskiru veiksmu ir susiejama su motinos (data.mother, gimimo įrašo baby). Ji įskaičiuojama kaip atskiras apsilankymas;
--  * komandos pažymos nepakeičia vietos valdžios išduodamų dokumentų.

create function private.clinic_life_parts() returns jsonb language sql immutable set search_path = '' as $$ select '{
  "death": [{"id":"m_kur","type":"pick","req":true,"opts":["klinikoje","atvezta"]},{"id":"m_apytiksle","type":"yn"},{"id":"m_vieta","type":"text","req":true},{"id":"m_diagnoze","type":"area","req":true},{"id":"m_priezastis","type":"area","req":true},{"id":"m_nestumas","type":"pick","opts":["ne","nescia","gimdo","po42"]},{"id":"pastaba","type":"text"}],
  "birth": [{"id":"g_gyvas","type":"yn","req":true},{"id":"g_lytis","type":"pick","req":true,"opts":["vyras","moteris","neaisku"]},{"id":"g_svoris","type":"num","lo":0.2,"hi":8},{"id":"g_budas","type":"pick","req":true,"opts":["naturalus","cezaris","kita"]},{"id":"g_apgar1","type":"num","lo":0,"hi":10},{"id":"g_apgar5","type":"num","lo":0,"hi":10},{"id":"g_apgar10","type":"num","lo":0,"hi":10},
    {"id":"g_vieta","type":"text","req":true},{"id":"g_prieme","type":"text","req":true},{"id":"g_vardas","type":"text"},{"id":"pastaba","type":"text"}],
  "fluid": [{"id":"s_burna","type":"num","lo":0,"hi":5000},{"id":"s_vena","type":"num","lo":0,"hi":5000},{"id":"s_kita","type":"num","lo":0,"hi":5000},{"id":"s_slapimas","type":"num","lo":0,"hi":5000},{"id":"s_vemimas","type":"num","lo":0,"hi":5000},{"id":"s_ismatos","type":"num","lo":0,"hi":5000},{"id":"s_kiti","type":"num","lo":0,"hi":5000},{"id":"pastaba","type":"text"}]
}'::jsonb $$;

create or replace function private.clinic_list(what text) returns text language sql immutable set search_path = '' as $$
  select case what when 'vital' then 'vitals' when 'test' then 'tests' when 'wound' then 'wounds' when 'rx' then 'rx' when 'given' then 'given' when 'vax' then 'vax' when 'ctrl' then 'ctrls' when 'slip' then 'slips'
    when 'death' then 'deaths' when 'birth' then 'births' when 'fluid' then 'fluids' end
$$;

create function private.clinic_life(v public.clinic_visits, what text, p jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if what = 'death' then
    perform private.need(not exists (select 1 from jsonb_array_elements(v.data -> 'deaths') where not value ? 'void'), 'death_exists');
    return case when v.sex = 'vyras' then p - 'm_nestumas' else p end;
  end if;
  perform private.need(v.sex is distinct from 'vyras', 'birth_sex');
  perform private.need(p ->> 'g_gyvas' = 'ne' or p ? 'g_svoris', 'missing:g_svoris');
  -- Apgar balai sveikieji
  perform private.need(not exists (select 1 from jsonb_each_text(p) where key like 'g\_apgar%' and value ~ '\.'), 'bad_value:g_apgar1');
  return p;
end $$;

-- Naujagimio kortelė iš gimimo įrašo. p_key sugalvoja naršyklė, todėl pakartotas siuntimas antros kortelės nesukuria
create function public.clinic_newborn(p_visit uuid, p_version integer, p_entry uuid, p_key uuid) returns uuid language plpgsql security definer set search_path = '' as $$
declare m public.clinic_visits; b jsonb; v public.clinic_visits;
begin
  select * into m from public.clinic_visits where id = p_visit for update;
  perform private.need(private.clinic_role(m.mission_id) in ('medikas', 'vadovas'), 'denied');
  select value into b from jsonb_array_elements(m.data -> 'births') where value ->> 'id' = p_entry::text and not value ? 'void';
  perform private.need(p_key is not null and b is not null and b #>> '{v,g_gyvas}' = 'taip', 'conflict');
  if b #>> '{baby,visit}' = p_key::text then return p_key; end if;
  m := private.clinic_take(p_visit, p_version);
  perform private.need(not b ? 'baby', 'conflict');
  v := private.clinic_new(m.mission_id, p_key, 'rusiavimas', false);
  update public.clinic_visits set name = left(coalesce(b #>> '{v,g_vardas}', 'Naujagimis (' || coalesce(m.name, m.no) || ')'), 120), age = 0, sex = nullif(b #>> '{v,g_lytis}', 'neaisku'), why = 'nestumas',
    data = data || jsonb_strip_nulls(jsonb_build_object('mother', jsonb_build_object('visit', m.id, 'no', m.no, 'name', m.name, 'born', b -> 'at'), 'svoris', b #> '{v,g_svoris}',
      'gimimo_data', to_char((b ->> 'at')::timestamptz at time zone (select tz from public.missions where id = m.mission_id), 'YYYY-MM-DD'))) where id = v.id;
  update public.clinic_visits set data = data || jsonb_build_object('births', (select jsonb_agg(case when value ->> 'id' = p_entry::text then value || jsonb_build_object('baby', jsonb_build_object('visit', v.id, 'no', v.no)) else value end order by ordinality)
    from jsonb_array_elements(m.data -> 'births') with ordinality)), version = version + 1 where id = m.id;
  perform private.clinic_log(m.mission_id, v.id, 'newborn', jsonb_build_object('mother', m.no));
  return v.id;
end $$;

-- Misijos gimimų ir mirčių registrai. nodeath – baigta su žyma „atvežtas miręs“ ar „mirė klinikoje“ (MDS 41, 42), bet mirtis neįrašyta
create function public.clinic_registers(p_id text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare res jsonb;
begin
  perform private.need(private.clinic_role(p_id) in ('medikas', 'vadovas', 'valdymas'), 'denied');
  if not exists (select 1 from public.clinic_log where mission_id = p_id and visit_id is null and by_user = auth.uid() and action = 'registers' and at > now() - interval '10 minutes') then
    perform private.clinic_log(p_id, null, 'registers', '{}');
  end if;
  with v as (select data, status, left_at, jsonb_build_object('visit', id, 'no', no, 'name', name, 'unknown_no', unknown_no, 'age', age, 'sex', sex, 'born', data -> 'gimimo_data') who from public.clinic_visits where mission_id = p_id)
  select jsonb_build_object(
    'births', (select coalesce(jsonb_agg(value || who order by value ->> 'at'), '[]') from v, jsonb_array_elements(data -> 'births') where not value ? 'void'),
    'deaths', (select coalesce(jsonb_agg(value || who order by value ->> 'at'), '[]') from v, jsonb_array_elements(data -> 'deaths') where not value ? 'void'),
    'nodeath', (select coalesce(jsonb_agg(who || jsonb_build_object('at', left_at) order by left_at), '[]') from v where status = 'baigtas' and (data -> 'mds' @> '41' or data -> 'mds' @> '42') and not exists (select 1 from jsonb_array_elements(data -> 'deaths') where not value ? 'void'))) into res;
  return res;
end $$;

do $$ declare c record; f text; begin
  for c in select * from (values
    ('private.clinic_med(public.clinic_visits,text,jsonb)', 'if what in (''ctrl'', ''slip'')', 'if what in (''death'', ''birth'') then return private.clinic_life(v, what, p); end if;
  if what in (''ctrl'', ''slip'')'),
    ('private.clinic_parts()', '|| private.clinic_out_parts()', '|| private.clinic_out_parts() || private.clinic_life_parts()'),
    ('private.clinic_view(public.clinic_visits,boolean)', '''ctrls'', ''slips'')', '''ctrls'', ''slips'', ''deaths'', ''births'', ''fluids'', ''mother'')')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;

revoke execute on function private.clinic_life_parts(), private.clinic_life(public.clinic_visits, text, jsonb), public.clinic_newborn(uuid, integer, uuid, uuid), public.clinic_registers(text) from public, anon, authenticated;
grant execute on function public.clinic_newborn(uuid, integer, uuid, uuid), public.clinic_registers(text) to authenticated;
