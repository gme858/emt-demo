-- DEMO inventorius: prekės, dėžės, normos. VISKAS PRAMANYTA: kiekiai, partijos, terminai, svoriai ir vaistų pavadinimai.
-- Paleisti vieną kartą TIK DEMO bazėje, po migracijos 20270103000000_inventorius.sql.
do $$ begin
  if to_regclass('public.demo_aplinka') is null then raise exception 'Tai ne DEMO duomenų bazė, nieko nepakeista.'; end if;
  if exists (select 1 from public.inv_products) then raise exception 'Prekių jau yra, nieko nepakeista.'; end if;
end $$;
insert into public.inv_products (id, team_id, lt, en, code, pack, weight, controlled) values
  ('demo-p01', 'lt-emt', 'Vienkartinės pirštinės M', 'Disposable gloves M', 'DEMO-001', 100, 5, false),
  ('demo-p02', 'lt-emt', 'Sterilus tvarstis 10 × 10 cm', 'Sterile dressing 10 × 10 cm', 'DEMO-002', 25, 8, false),
  ('demo-p03', 'lt-emt', 'Elastinis bintas', 'Elastic bandage', 'DEMO-003', null, 40, false),
  ('demo-p04', 'lt-emt', 'Vienkartinis švirkštas 5 ml', 'Disposable syringe 5 ml', 'DEMO-004', 100, 6, false),
  ('demo-p05', 'lt-emt', 'Lašinė sistema', 'Infusion set', 'DEMO-005', null, 30, false),
  ('demo-p06', 'lt-emt', 'Pramanytas skystis 500 ml', 'Invented fluid 500 ml', 'DEMO-006', 10, 560, false),
  ('demo-p07', 'lt-emt', 'Pramanytas vaistas A, tabletės', 'Invented medicine A, tablets', 'DEMO-007', 20, 0.6, false),
  ('demo-p08', 'lt-emt', 'Pramanytas kontroliuojamas vaistas K', 'Invented controlled medicine K', 'DEMO-008', 5, 12, true),
  ('demo-p09', 'lt-emt', 'Kraujospūdžio matuoklis', 'Blood pressure monitor', 'DEMO-009', null, 450, false),
  ('demo-p10', 'lt-emt', 'Įtvaras galūnei', 'Limb splint', 'DEMO-010', null, 120, false),
  ('demo-p11', 'lt-emt', 'Vandens filtras', 'Water filter', 'DEMO-011', null, 900, false),
  ('demo-p12', 'lt-emt', 'LED prožektorius', '', 'DEMO-012', null, 1300, false),
  ('demo-p13', 'lt-emt', 'Ilgintuvas 25 m', 'Extension cord 25 m', 'DEMO-013', null, 3200, false),
  ('demo-p14', 'lt-emt', 'Rankų dezinfekavimo skystis 1 l', 'Hand sanitiser 1 l', 'DEMO-014', null, null, false);
insert into public.inv_boxes (id, team_id, code, lt, en, tare, l, w, h, un, place)
select id::uuid::text, 'lt-emt', code, lt, en, tare, l, w, h, un, place from (values
  ('00000000-0000-4000-8000-000000000001', 'M-01', 'Tvarstymas', 'Dressings', 4.5, 80, 60, 40, '', 'Pramanytas sandėlis, A zona'),
  ('00000000-0000-4000-8000-000000000002', 'M-02', 'Lašinės ir skysčiai', 'Infusions and fluids', 4.5, 80, 60, 40, '', 'Pramanytas sandėlis, A zona'),
  ('00000000-0000-4000-8000-000000000003', 'M-03', 'Vaistai', 'Medicines', 3.2, 60, 40, 40, '', 'Pramanyta vaistinė'),
  ('00000000-0000-4000-8000-000000000004', 'M-04', 'Apžiūros priemonės', 'Examination equipment', 3.2, 60, 40, 40, '', 'Pramanytas sandėlis, A zona'),
  ('00000000-0000-4000-8000-000000000005', 'L-01', 'Vanduo ir higiena', 'Water and hygiene', 6, 80, 60, 60, 'UN 0000 (DEMO)', 'Pramanytas sandėlis, B zona'),
  ('00000000-0000-4000-8000-000000000006', 'L-02', 'Elektra ir apšvietimas', 'Power and lighting', 6, 80, 60, 60, '', 'Pramanytas sandėlis, B zona')) x(id, code, lt, en, tare, l, w, h, un, place);
insert into public.inv_lots (team_id, product_id, box_id, place, batch, expires, qty, pack, owner, price)
select 'lt-emt', 'demo-p' || p, case when b > 0 then '00000000-0000-4000-8000-00000000000' || b end, case when b = 0 then 'Pramanytas sandėlis, lentyna 3' else '' end, batch, case when d is not null then (date_trunc('month', current_date + d) + interval '1 month - 1 day')::date end, qty, pack, owner, price from (values
  ('01', 1, 'D101', 600, 6, true, 'ESSC', 4.90), ('01', 0, 'D102', 900, 20, true, 'ESSC', 4.90), ('02', 1, 'D201', 45, 8, true, 'ESSC', 6.50), ('03', 1, '', null, 30, false, 'GMPT', 1.10),
  ('04', 2, 'D401', 700, 4, true, 'ESSC', 7.00), ('05', 2, 'D501', 400, 60, false, 'ESSC', 0.80), ('06', 2, 'D601', -40, 2, true, 'ESSC', 9.00), ('06', 2, 'D602', 380, 3, true, 'ESSC', 9.00),
  ('07', 3, 'D701', 70, 15, true, 'ESSC', 2.30), ('08', 3, 'D801', 500, 4, true, 'ESSC', null), ('09', 4, '', null, 4, false, 'GMPT', 45.00), ('10', 4, '', null, 12, false, 'GMPT', 6.00),
  ('11', 5, '', null, 6, false, 'PAGD', 38.00), ('14', 5, 'D141', 300, 10, false, 'PAGD', 5.20), ('12', 6, '', null, 8, false, 'PAGD', 29.00), ('13', 6, '', null, 6, false, 'PAGD', 24.00)) x(p, b, batch, d, qty, pack, owner, price);
insert into public.inv_norms (box_id, product_id, qty, pack)
select '00000000-0000-4000-8000-00000000000' || b, 'demo-p' || p, qty, pack from (values
  (1, '01', 6, true), (1, '02', 10, true), (1, '03', 30, false), (2, '04', 4, true), (2, '05', 60, false), (2, '06', 50, false), (3, '07', 15, true), (4, '09', 4, false), (4, '10', 12, false), (5, '11', 6, false), (6, '12', 8, false), (6, '13', 8, false)) x(b, p, qty, pack);
insert into public.inv_moves (box_id, action, place, by_name) select id, 'moved', place, 'DEMO' from public.inv_boxes where team_id = 'lt-emt';
