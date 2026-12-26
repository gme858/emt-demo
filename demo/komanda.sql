-- DEMO nariai, dokumentai, įranga ir atsargos. VISKAS PRAMANYTA.
-- Paleisti vieną kartą TIK DEMO bazėje, po migracijos 20261226100000_parengtis.sql.
do $$ begin
  if to_regclass('public.demo_aplinka') is null then raise exception 'Tai ne DEMO duomenų bazė, nieko nepakeista.'; end if;
  if exists (select 1 from public.crew) then raise exception 'Nariai jau yra, nieko nepakeista.'; end if;
end $$;
with n(name, role, ago, until) as (values
  ('Jonas Pavyzdenis', 'vadovas', 30, 900), ('Ona Pavyzdytė', 'gydytojas', 20, 700), ('Petras Bandomasis', 'gydytojas', 40, 45), ('Rasa Išgalvotė', 'gydytojas', 500, 800),
  ('Lina Bandomoji', 'slaugytojas', 25, 1000), ('Marius Pramanytis', 'slaugytojas', 60, 600), ('Eglė Pavyzdienė', 'slaugytojas', 15, -10), ('Tomas Išgalvotis', 'slaugytojas', null, null),
  ('Saulius Bandomasis', 'logistas', 35, 1200), ('Vytas Pavyzdys', 'logistas', 50, 400), ('Asta Pramanytė', 'wash', 10, 1500), ('Karolis Išgalvotas', 'rysiai', 45, 1100)),
c as (insert into public.crew (team_id, name, role) select 'lt-emt', name, role from n returning id, name, role)
insert into public.crew_docs (crew_id, kind, valid_until, checked_on, checked_by)
select c.id, k.id, case k.id when 'pasas' then current_date + n.until when 'licencija' then current_date + 1000 end, current_date - n.ago, 'DEMO'
from c join n using (name) join public.crew_roles r on r.id = c.role join public.doc_kinds k on r.medic or not k.medic
where n.ago is not null and k.id in ('pasas', 'skiepai', 'licencija');
insert into public.stock_checks (team_id, area, name, ok, note, changed_by) values
  ('lt-emt', 'iranga', 'Palapinės supakuotos', true, '', 'DEMO'), ('lt-emt', 'iranga', 'Generatorius patikrintas', true, '', 'DEMO'), ('lt-emt', 'iranga', 'Medicinos įrangos dėžės supakuotos', false, 'Pramanyta: 6 iš 9', 'DEMO'), ('lt-emt', 'iranga', 'Dėžių sąrašai ir svoriai muitinei', false, '', 'DEMO'),
  ('lt-emt', 'atsargos', 'Tvarsliava', true, '', 'DEMO'), ('lt-emt', 'atsargos', 'Vaistai: patikrintas galiojimas', false, '', 'DEMO'), ('lt-emt', 'atsargos', 'Vandens valymo priemonės', true, '', 'DEMO');
