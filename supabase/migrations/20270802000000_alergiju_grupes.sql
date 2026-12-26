-- Klinika: įspėjimas ir apie tos pačios ar giminingos grupės vaistą, ne tik apie tą patį žodį.
-- Paleidžiama vieną kartą po 20270730000000_vaistai_ir_skiepai.sql.
--
--  * GRUPIŲ SĄRAŠAS LAUKIA GYDYTOJO PATIKROS. Jis nepilnas, todėl įspėjimo nebuvimas nereiškia, kad vaistas saugus: tai parašyta ir lange;
--  * text – kaip grupė vadinama paciento alergijose, drug – vaistų pavadinimų dalys (LT, EN ir keli prekiniai), near – giminingos grupės, su kuriomis kryžminė reakcija galima, bet reta;
--  * sulfatai ir sulfitai su sulfonamidais nesusiję, todėl „sulfat“ neatpažįstama sąmoningai. Furozemidui ir kitiems ne antibiotikams kryžminės reakcijos nesitikima (NHS SPS), todėl jų čia nėra;
--  * langas naudoja tą patį sąrašą (clinic_card parts.groups).
create function private.clinic_allergy_groups() returns jsonb language sql immutable set search_path = '' as $$ select '[
  {"id":"pen","text":"beta.?lakt|beta.?lact","drug":"penicil|[a-z]cilin|[a-z]cillin|amoksi|amoxi|amoksik|ampic|augmentin|klavulan|clavulan|piperac|tazobakt|tazobact|tazocin|unasyn","near":["cef","karb"]},
  {"id":"cef","text":"beta.?lakt|beta.?lact","drug":"cef|kefzol|ceph","near":["pen","karb"]},
  {"id":"karb","text":"karbapen|carbapen","drug":"penem","near":["pen","cef"]},
  {"id":"sulf","text":"sulfa(?!t)|sulfon","drug":"sulfamet|sulfadiaz|sulfasalaz|sulfanil|trimoks|trimox|biseptol|bactrim","near":[]},
  {"id":"nvnu","text":"nvnu|nsaid|nesteroid|salicil|salicyl","drug":"aspirin|acetilsalic|acetylsalic|ibuprof|ibumet|nurofen|ketoprof|naproks|naprox|diklofen|diclofen|voltaren|ketorol|ketanov|indomet|meloks|melox|lornoks|lornox|piroks|pirox|nimesul|metamiz|analgin|koksib|coxib","near":[]},
  {"id":"makr","text":"makrolid|macrolid","drug":"eritromic|erythromyc|azitromic|azithromyc|klaritromic|clarithromyc|roksitromic|roxithromyc","near":[]},
  {"id":"chin","text":"chinolon|quinolon","drug":"floksac|floxac","near":[]},
  {"id":"tetr","text":"tetracikl","drug":"tetracikl|tetracycl|doksicikl|doxycycl|minocikl|minocycl|tigecikl|tigecycl","near":[]},
  {"id":"amgl","text":"aminoglik|aminoglyc","drug":"gentamic|amikac|tobramic|tobramyc|streptomic|streptomyc|neomic|neomyc","near":[]},
  {"id":"link","text":"linkozamid|lincosamid","drug":"klindamic|clindamyc|linkomic|lincomyc","near":[]},
  {"id":"nitr","text":"nitroimidaz","drug":"nidazol","near":[]},
  {"id":"anes","text":"vietin[a-ząčęėįšųūž]* (anestet|nejautr)|local an","drug":"lidok|lidoc|bupivak|bupivac|ropivak|ropivac|mepivak|mepivac|artikain|articain|prilok|prilocain","near":[]}
]'::jsonb $$;

create or replace function private.clinic_allergic(v public.clinic_visits, drug text) returns boolean language sql stable set search_path = '' as $$
  select v.allergy is not distinct from 'yra' and (
    exists (select 1 from regexp_split_to_table(lower(v.allergy_text), '[^[:alpha:]]+') w where length(w) >= 5 and strpos(lower(drug), left(w, 5)) > 0)
    or exists (select 1 from jsonb_array_elements(private.clinic_allergy_groups()) a, jsonb_array_elements(private.clinic_allergy_groups()) d
      where lower(v.allergy_text) ~ ((a ->> 'text') || '|' || (a ->> 'drug')) and lower(drug) ~ (d ->> 'drug') and (a ->> 'id' = d ->> 'id' or a -> 'near' ? (d ->> 'id'))))
$$;

do $$ declare f text := pg_get_functiondef('private.clinic_parts()'::regprocedure); begin
  if strpos(f, '|| private.clinic_med_parts()') = 0 then raise exception 'nerasta vieta: clinic_parts'; end if;
  execute replace(f, '|| private.clinic_med_parts()', '|| private.clinic_med_parts() || jsonb_build_object(''groups'', private.clinic_allergy_groups())');
end $$;

revoke execute on function private.clinic_allergy_groups() from public, anon, authenticated;
