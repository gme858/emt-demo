-- DEMO narių kortelės: kontaktai ir papildomi dokumentai. VISKAS PRAMANYTA.
-- Paleisti vieną kartą TIK DEMO bazėje, po migracijos 20261229000000_nario_kortele.sql ir demo/komanda.sql.
do $$ begin
  if to_regclass('public.demo_aplinka') is null then raise exception 'Tai ne DEMO duomenų bazė, nieko nepakeista.'; end if;
  if exists (select 1 from public.crew_cards) then raise exception 'Kortelės jau yra, nieko nepakeista.'; end if;
end $$;
with c as (select c.id, c.name, r.medic, row_number() over (order by c.name) n from public.crew c join public.crew_roles r on r.id = c.role where c.name ~ '(Pavyzd|Bandom|Praman|Išgalvot)')
insert into public.crew_cards
select id, jsonb_build_object('phone', '+370 600 000' || lpad(n::text, 2, '0'), 'email', 'narys' || n || '@example.com', 'workplace', 'Pramanyta įstaiga Nr. ' || (1 + n % 3), 'langs', case when n % 3 = 0 then 'lietuvių, anglų, ispanų' else 'lietuvių, anglų' end)
  || case when medic then jsonb_build_object('licence_no', 'DEMO-' || lpad(n::text, 4, '0')) else '{}' end
  || case when n % 4 <> 0 then jsonb_build_object('kin1_name', 'Artimasis Pramanytas ' || n, 'kin1_rel', case when n % 2 = 0 then 'sutuoktinis' else 'brolis' end, 'kin1_phone', '+370 600 001' || lpad(n::text, 2, '0')) else '{}' end
from c;
with c as (select c.id, row_number() over (order by c.name) n from public.crew c where c.name ~ '(Pavyzd|Bandom|Praman|Išgalvot)')
insert into public.crew_docs (crew_id, kind, valid_until, checked_on, checked_by)
select c.id, k.kind, case when k.yearly then null else current_date + (case when (n + k.o) % 7 = 0 then 40 else 300 + 60 * n end)::int end, current_date - (n * 3)::int, 'DEMO'
from c cross join (values ('sveikata', 1, false), ('vaikai', 2, false), ('vairuotojo', 3, false), ('kontaktai', 4, true), ('cv', 5, true)) k(kind, o, yearly)
where (n + k.o) % 5 <> 0;
