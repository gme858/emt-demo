-- Paprastesnis kandidato langas: paaiškinimai prie dokumentų, pagalbos kontaktas, pasiruošimas anketai ir klausimai, rodomi tik atsakius į kitą.
-- Paleidžiama vieną kartą po 20270816000000_mokymu_kvietimai.sql, prieš įkeliant langus. Seni langai su nauja baze veikia kaip anksčiau.
--
-- Taisyklės:
--  * selection_setup.docs[]: why – kam reikia, wher – kur gauti, fits – kas tinka (nebūtini, iki 500 ženklų);
--  * selection_setup.help { name, phone, email } – atranką vedantis žmogus, kurio kontaktus mato kandidatas;
--  * selection_setup.form.prep – ką pasiruošti prieš pildant anketą;
--  * klausimo „when“ { id, is }: rodomas tik tada, kai tos pačios dalies klausimas „id“ (vienas iš sąrašo) atsakytas „is“. Toks klausimas negali būti būtinas.

create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;

create function private.doc_hints(e jsonb) returns jsonb language sql immutable set search_path = '' as $$
  select coalesce(jsonb_object_agg(k, trim(e ->> k)), '{}') from unnest(array['why', 'wher', 'fits']) k where trim(coalesce(e ->> k, '')) <> ''
$$;
create function private.clean_help(h jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
declare r jsonb := jsonb_build_object('name', trim(coalesce(h ->> 'name', '')), 'phone', trim(coalesce(h ->> 'phone', '')), 'email', trim(coalesce(h ->> 'email', '')));
begin
  perform private.need(length(r ->> 'name') <= 120 and length(r ->> 'email') <= 200, 'bad_request');
  perform private.need(r ->> 'phone' = '' or r ->> 'phone' ~ '^\+?[0-9][0-9 ()-]{4,24}$', 'bad_phone');
  perform private.need(r ->> 'email' = '' or r ->> 'email' ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$', 'bad_email');
  return r;
end $$;
-- Neteisinga ar nebegaliojanti sąlyga nutylima: klausimas tada rodomas visada
create function private.field_when(s jsonb, q jsonb) returns jsonb language sql immutable set search_path = '' as $$
  select case when not (q ->> 'must')::boolean and exists (select 1 from jsonb_array_elements(s -> 'fields') x
      where x ->> 'id' = q #>> '{when,id}' and x ->> 'id' <> q ->> 'id' and x ->> 'type' = 'select' and x -> 'when' is null
        and exists (select 1 from jsonb_array_elements_text(x -> 'options') o where trim(o) = q #>> '{when,is}'))
    then jsonb_build_object('when', jsonb_build_object('id', q #>> '{when,id}', 'is', q #>> '{when,is}')) else '{}' end
$$;
revoke execute on function private.doc_hints(jsonb), private.clean_help(jsonb), private.field_when(jsonb, jsonb) from public, anon, authenticated;

do $$ begin
  perform pg_temp.patch('private.clean_setup(jsonb)', $a$length(coalesce(e ->> 'note', '')) > 500$a$, $a$greatest(length(coalesce(e ->> 'note', '')), length(coalesce(e ->> 'why', '')), length(coalesce(e ->> 'wher', '')), length(coalesce(e ->> 'fits', ''))) > 500$a$);
  perform pg_temp.patch('private.clean_setup(jsonb)', $a$'dated', e -> 'dated', 'medic', e -> 'medic')$a$, $a$'dated', e -> 'dated', 'medic', e -> 'medic') || private.doc_hints(e)$a$);
  perform pg_temp.patch('private.clean_setup(jsonb)', $a$'talk_stage', d ->> 'talk_stage', 'talk', q)$a$, $a$'talk_stage', d ->> 'talk_stage', 'talk', q, 'help', private.clean_help(d -> 'help'))$a$);
  perform pg_temp.patch('private.clean_form(jsonb)', $a$'fields') q where length(trim(coalesce(q ->> 'label', '')))$a$, $a$'fields') q where length(coalesce(f ->> 'prep', '')) > 500 or length(trim(coalesce(q ->> 'label', '')))$a$);
  perform pg_temp.patch('private.clean_form(jsonb)', $a$else '[]' end) order by m)$a$, $a$else '[]' end) || private.field_when(s, q) order by m)$a$);
  perform pg_temp.patch('private.clean_form(jsonb)', $a$'sections', r)$a$, $a$'prep', trim(coalesce(f ->> 'prep', '')), 'sections', r)$a$);
  perform pg_temp.patch('public.my_selection()', $a$'keep', s -> 'keep',$a$, $a$'keep', s -> 'keep', 'help', s -> 'help',$a$);
end $$;

-- Visos komandos: naujos dalys tuščios, kad išsaugotas ir lange laikomas nustatymas sutaptų
update public.selection_setup set data = data || jsonb_build_object('help', '{"name": "", "phone": "", "email": ""}'::jsonb, 'form', '{"prep": ""}'::jsonb || (data -> 'form'));

-- Lietuvos EMT komanda: pradiniai paaiškinimai (pasiūlyti Claude, tikslina atranką vedantis žmogus Atrankos nustatymuose)
update public.selection_setup t set data = jsonb_set(t.data, '{docs}', (select coalesce(jsonb_agg(d || coalesce(h.x, '{}') order by n), '[]') from jsonb_array_elements(t.data -> 'docs') with ordinality e(d, n)
  left join (values
    ('prasymas', '{"why": "Juo oficialiai prašote priimti Jus į komandą.", "wher": "Užpildysite čia. Pasirašysite elektroniniu parašu arba ranka.", "fits": "Pasirašytas PDF arba aiški nuotrauka."}'::jsonb),
    ('pasas', '{"why": "Be galiojančio paso negalėtumėte vykti į misiją.", "wher": "Nufotografuokite savo pasą.", "fits": "Puslapis su nuotrauka. Turi matytis visi kampai ir skaičiai."}'),
    ('licencija', '{"why": "Tikriname, ar licencija galioja.", "fits": "Licencijos numeris."}'),
    ('vaikai', '{"why": "Misijose gydomi ir vaikai.", "wher": "Informatikos ir ryšių departamente.", "fits": "QR kodo nuotrauka arba PDF."}'),
    ('cv', '{"why": "Kad žinotume Jūsų patirtį.", "wher": "Tinka Jūsų turimas CV.", "fits": "PDF arba nuotrauka."}'),
    ('anglu', '{"why": "Misijose dirbama angliškai. Reikia B1 ar aukštesnio lygio.", "wher": "Tinka brandos egzamino, kursų ar kalbos testo pažymėjimas.", "fits": "PDF arba nuotrauka, kurioje matyti lygis."}'),
    ('neteistumas', '{"why": "Jos reikia visiems komandos nariams.", "wher": "Informatikos ir ryšių departamente.", "fits": "PDF arba nuotrauka."}'),
    ('patirtis', '{"why": "Patvirtina, kur ir kiek dirbote.", "wher": "Išduoda Jūsų darbdavys.", "fits": "PDF arba nuotrauka."}'),
    ('vairuotojo', '{"why": "Praverčia skirstant darbus misijoje.", "wher": "Nufotografuokite savo pažymėjimą.", "fits": "Turi matytis kategorijos ir galiojimo data."}')
  ) h(id, x) on h.id = d ->> 'id')) where team_id = 'lt-emt';
update public.selection_setup t set data = jsonb_set(t.data, '{form,prep}', '"Pasą, medicinos licenciją, skiepų datas ir dviejų artimųjų telefonus."') where team_id = 'lt-emt';
update public.selection_setup t set data = jsonb_set(t.data, '{form,sections}', (select coalesce(jsonb_agg(jsonb_set(s, '{fields}', (select coalesce(jsonb_agg(case when q ->> 'id' = 'rez_pav' then q || private.field_when(s, q || '{"when": {"id": "rez", "is": "Taip"}}') else q end order by m), '[]') from jsonb_array_elements(s -> 'fields') with ordinality y(q, m))) order by n), '[]')
  from jsonb_array_elements(t.data #> '{form,sections}') with ordinality x(s, n))) where team_id = 'lt-emt';
