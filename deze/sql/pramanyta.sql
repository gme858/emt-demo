-- Pramanyta misija dėžei išbandyti be debesies (./lemtis.sh pramanyti). Tikrai misijai nenaudojama.
begin;
select 1 from public.demo_aplinka;   -- be DEMO žymos neveikia
select set_config('deze.apply', 'on', true);
insert into public.rights select 'lt-emt', user_id, 'mis', case username when 'vadovas' then 3 else 1 end from public.members;
-- laikini slaptažodžiai dar nepakeisti, todėl teisės šiam veiksmui suteikiamos tik šioje operacijoje
update public.members set must_change = false where username = 'vadovas';
select set_config('request.jwt.claims', json_build_object('sub', user_id, 'role', 'authenticated', 'aal', 'aal2')::text, true) from public.members where username = 'vadovas';
select public.create_mission('lt-emt', 'pratybos', 'Dėžės bandymas', 'Venesuela', 'Karakasas', current_date, 'Pramanyta misija.', 'America/Caracas') as m \gset
select public.clinic_open(:'m', 'BAZ', (select user_id from public.members where username = 'vadovas'));
select public.set_clinic_staff(:'m', user_id, null, username) from public.members where username in ('medikas', 'registracija');
update public.members set must_change = true where username = 'vadovas';
insert into deze.me (box, name, mission_id, team_id, patients, parts) values (0, 'Bandomoji dėžė', :'m', 'lt-emt', false, deze.all_parts());
commit;
