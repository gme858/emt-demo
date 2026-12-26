-- Klinika: vaistų paskyrimas ir davimas (SOP 81 ir 82 priedai), skiepai (29), kontroliuojamų vaistų panaudojimai (28).
-- Paleidžiama vieną kartą po 20270728000000_gydytojo_langas.sql.
--
--  * trys nauji įrašų sąrašai kortelės duomenyse: rx – paskyrimai, given – duoti ir išduoti vaistai, vax – skiepai. Rašomi ta pačia clinic_add, papildomas taisykles tikrina private.clinic_med;
--  * antras žmogus būtinas vaikui iki 12 m. (ir kai amžius nežinomas), leidžiamajam ar kontroliuojamam vaistui ir skaičiuotai dozei. Jei jo nebuvo, rašoma kodėl:
--    jau duoto vaisto nutylėti neverčiame, o klinikos vadovas tokį įrašą mato;
--  * namo – ne daugiau kaip 3 dienoms;
--  * kontroliuojamas vaistas atpažįstamas ir iš pavadinimo (clinic_med_parts, „auto“), tada žymos nuimti negalima. Popierinis registras lieka, sistemoje kiekvienas panaudojimas pažymimas ir klinikos vadovo patikrinamas;
--  * alergija lyginama tik pagal žodžius: vaistų grupių sistema nežino, todėl tikrina žmogus.

create function private.clinic_med_parts() returns jsonb language sql immutable set search_path = '' as $$ select '{
  "rx": [{"id":"v_vaistas","type":"text","req":true},{"id":"v_kontr","type":"yn","auto":"morfin|morphin|fentan|ketamin|esketam|diazepam|midazolam|lorazepam|klonazepam|clonazepam|tramadol|oksikod|oxycod|petidin|pethidin|metadon|methadon|buprenor|fenobarb|phenobarb|kodein|codein"},
    {"id":"v_doze","type":"text","req":true},{"id":"v_kelias","type":"pick","req":true,"opts":["po","iv","im","sc","inh","rec","loc","kita"]},{"id":"v_daznis","type":"text","req":true},
    {"id":"v_kur","type":"pick","req":true,"opts":["klinikoje","namo"]},{"id":"v_dienos","type":"num","lo":1,"hi":3},{"id":"v_trukme","type":"text"},{"id":"v_alergija","type":"text"},{"id":"pastaba","type":"text"}],
  "given": [{"id":"v_rx","type":"text"},{"id":"v_vaistas","type":"text","req":true},{"id":"v_kontr","type":"yn"},{"id":"v_doze","type":"text","req":true},{"id":"v_kelias","type":"pick","req":true,"opts":["po","iv","im","sc","inh","rec","loc","kita"]},
    {"id":"v_kur","type":"pick","req":true,"opts":["klinikoje","namo"]},{"id":"v_dienos","type":"num","lo":1,"hi":3},{"id":"v_partija","type":"text"},{"id":"v_kiekis","type":"num","lo":0.001,"hi":10000},{"id":"v_vienetas","type":"pick","opts":["amp","tab","ml","mg","mcg"]},{"id":"v_likutis","type":"text"},{"id":"v_registre","type":"yn"},
    {"id":"v_skaiciuota","type":"yn"},{"id":"v_antras","type":"text"},{"id":"v_be_antro","type":"text"},{"id":"v_alergija","type":"text"},{"id":"v_patikra","type":"yn"},{"id":"pastaba","type":"text"}],
  "vax": [{"id":"v_skiepas","type":"text","req":true},{"id":"v_partija","type":"text","req":true},{"id":"v_dozes_nr","type":"text"},{"id":"v_vieta","type":"text"},{"id":"v_antras","type":"text"},{"id":"v_be_antro","type":"text"},{"id":"v_alergija","type":"text"},{"id":"v_patikra","type":"yn"},{"id":"pastaba","type":"text"}]
}'::jsonb $$;

create or replace function private.clinic_list(what text) returns text language sql immutable set search_path = '' as $$
  select case what when 'vital' then 'vitals' when 'test' then 'tests' when 'wound' then 'wounds' when 'rx' then 'rx' when 'given' then 'given' when 'vax' then 'vax' end
$$;

-- Ar vaisto pavadinime yra žodis iš paciento alergijų (lyginamos pirmos 5 raidės, todėl galūnės netrukdo)
create function private.clinic_allergic(v public.clinic_visits, drug text) returns boolean language sql stable set search_path = '' as $$
  select v.allergy is not distinct from 'yra' and exists (select 1 from regexp_split_to_table(lower(v.allergy_text), '[^[:alpha:]]+') w where length(w) >= 5 and strpos(lower(drug), left(w, 5)) > 0)
$$;

create function private.clinic_med(v public.clinic_visits, what text, p jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare x jsonb := p; o jsonb; drug text; cd boolean; s uuid;
begin
  if what not in ('rx', 'given', 'vax') then return p; end if;
  if x ? 'v_rx' then
    select value into o from jsonb_array_elements(v.data -> 'rx') where value ->> 'id' = x ->> 'v_rx' and not value ? 'void';
    perform private.need(o is not null, 'rx_stopped');
    -- pagal paskyrimą duodamas tas pats vaistas tuo pačiu būdu
    x := x || jsonb_strip_nulls(jsonb_build_object('v_vaistas', o #> '{v,v_vaistas}', 'v_kelias', o #> '{v,v_kelias}', 'v_kur', o #> '{v,v_kur}', 'v_kontr', case when o #>> '{v,v_kontr}' = 'taip' then 'taip' end));
  end if;
  drug := coalesce(x ->> 'v_vaistas', x ->> 'v_skiepas');
  perform private.need(not private.clinic_allergic(v, drug) or x ? 'v_alergija', 'missing:v_alergija');
  if what <> 'vax' then
    cd := x ->> 'v_kontr' is not distinct from 'taip' or lower(drug) ~ (select value ->> 'auto' from jsonb_array_elements(private.clinic_med_parts() -> 'rx') where value ? 'auto');
    x := x || jsonb_build_object('v_kontr', case when cd then 'taip' else 'ne' end);
    if x ->> 'v_kur' = 'namo' then perform private.need(x ? 'v_dienos', 'missing:v_dienos'); else x := x - 'v_dienos'; end if;
  end if;
  if what = 'rx' then return x; end if;
  perform private.need(x ->> 'v_patikra' is not distinct from 'taip', 'missing:v_patikra');
  if cd then
    perform private.need(x ? 'v_kiekis', 'missing:v_kiekis');
    perform private.need(x ? 'v_vienetas', 'missing:v_vienetas');
    perform private.need(x ? 'v_registre', 'missing:v_registre');
  end if;
  if x ? 'v_antras' then
    begin s := (x ->> 'v_antras')::uuid; exception when others then s := null; end;
    perform private.need(s is distinct from auth.uid() and exists (select 1 from public.clinic_staff c where c.mission_id = v.mission_id and c.user_id = s and c.role in ('medikas', 'vadovas')), 'bad_value:v_antras');
    x := (x - 'v_be_antro') || jsonb_build_object('v_antras', private.name_of(s));
  elsif what = 'vax' or cd or v.age is null or v.age < 12 or x ->> 'v_kelias' in ('iv', 'im', 'sc') or x ->> 'v_skaiciuota' is not distinct from 'taip' then
    perform private.need(x ? 'v_be_antro', 'missing:v_antras');
  else x := x - 'v_be_antro';
  end if;
  return x;
end $$;

-- Klinikos vadovas pažymi, kad kontroliuojamo vaisto panaudojimą patikrino
create function public.clinic_cd_check(p_visit uuid, p_version integer, p_entry uuid, p_ok boolean, p_note text) returns void language plpgsql security definer set search_path = '' as $$
declare v public.clinic_visits := private.clinic_take(p_visit, p_version); w text := trim(coalesce(p_note, ''));
begin
  perform private.need(private.clinic_role(v.mission_id) = 'vadovas', 'denied');
  perform private.need(p_ok is not null, 'missing:cd_ok');
  perform private.need(p_ok or w <> '', 'missing:cd_note');
  perform private.need(length(w) <= 300, 'bad_value:cd_note');
  perform private.need(exists (select 1 from jsonb_array_elements(v.data -> 'given') where value ->> 'id' = p_entry::text and value #>> '{v,v_kontr}' = 'taip'), 'conflict');
  update public.clinic_visits set data = data || jsonb_build_object('given', (select jsonb_agg(case when value ->> 'id' = p_entry::text then value || jsonb_build_object('rev', jsonb_build_object('by', private.name_of(auth.uid()), 'at', now(), 'ok', p_ok, 'note', w)) else value end order by ordinality)
    from jsonb_array_elements(v.data -> 'given') with ordinality)), version = version + 1 where id = p_visit;
  perform private.clinic_log(v.mission_id, p_visit, case when p_ok then 'cd_ok' else 'cd_ask' end, jsonb_build_object('entry', p_entry, 'reason', w));
end $$;

-- Misijos skiepų sąrašas (mato medikai) ir kontroliuojamų vaistų panaudojimai (klinikos vadovas ir valdymo grandis)
create function public.clinic_meds(p_id text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text := private.clinic_role(p_id); res jsonb;
begin
  perform private.need(r in ('medikas', 'vadovas', 'valdymas'), 'denied');
  if not exists (select 1 from public.clinic_log where mission_id = p_id and visit_id is null and by_user = auth.uid() and action = 'meds' and at > now() - interval '10 minutes') then
    perform private.clinic_log(p_id, null, 'meds', '{}');
  end if;
  select jsonb_build_object('vax', coalesce(jsonb_agg(e.j order by e.j ->> 'at' desc) filter (where e.k = 'vax'), '[]')) || case when r <> 'medikas' then
      jsonb_build_object('cd', coalesce(jsonb_agg(e.j order by e.j ->> 'at' desc) filter (where e.k = 'given' and e.j #>> '{v,v_kontr}' = 'taip'), '[]')) else '{}' end into res
    from (select k, value || jsonb_build_object('visit', v.id, 'no', v.no, 'name', v.name, 'unknown_no', v.unknown_no, 'version', v.version) j
      from public.clinic_visits v, unnest(array['given', 'vax']) k, jsonb_array_elements(v.data -> k) where v.mission_id = p_id) e;
  return res;
end $$;

do $$ declare c record; f text; begin
  for c in select * from (values
    ('private.clinic_parts()', '}''::jsonb ', '}''::jsonb || private.clinic_med_parts() '),
    ('private.clinic_view(public.clinic_visits,boolean)', '''tests'', ''wounds'')', '''tests'', ''wounds'', ''rx'', ''given'', ''vax'')'),
    ('public.clinic_add(uuid,integer,text,uuid,timestamptz,jsonb)', '''empty_entry'');', '''empty_entry'');
  res := private.clinic_med(v, p_what, res);'),
    ('public.clinic_card(uuid)', '''parts'', case when medic then private.clinic_parts() end,', '''parts'', case when medic then private.clinic_parts() end,
    ''team'', case when medic then (select coalesce(jsonb_agg(jsonb_build_object(''id'', s.user_id, ''name'', private.name_of(s.user_id)) order by private.name_of(s.user_id)), ''[]'') from public.clinic_staff s where s.mission_id = v.mission_id and s.role in (''medikas'', ''vadovas'') and s.user_id <> auth.uid()) end,')) v(fn, a, b) loop
    f := pg_get_functiondef(c.fn::regprocedure);
    if strpos(f, c.a) = 0 then raise exception 'nerasta vieta: %', c.fn; end if;
    execute replace(f, c.a, c.b);
  end loop;
end $$;

revoke execute on function private.clinic_med_parts(), private.clinic_allergic(public.clinic_visits, text), private.clinic_med(public.clinic_visits, text, jsonb), public.clinic_cd_check(uuid, integer, uuid, boolean, text), public.clinic_meds(text) from public, anon, authenticated;
grant execute on function public.clinic_cd_check(uuid, integer, uuid, boolean, text), public.clinic_meds(text) to authenticated;
