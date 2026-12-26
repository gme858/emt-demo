-- „Misijos serveris“, debesies pusė: į serverį keliauja ir misijos veikla – išvykos, trumpi išėjimai, užduotys, įvykių registras –
-- bei išvykusios rotacijos užraktas ir vėlesni jos pakeitimai. Paleidžiama vieną kartą po debesis-mygtukai.sql ir misijos dalių migracijų
-- (iki 20270723000000_registro_formos.sql), kai nė viena misija nėra serveryje.
-- Pakeičia deze.version(): anksčiau įdiegtus serverius po to reikia įdiegti iš naujo.
do $$ begin
  if exists (select 1 from deze.boxes where state = 'misijoje') then raise exception 'mission_at_base'; end if;
end $$;
-- Naujai diegiant šios eilutės jau yra (bendra.sql)
insert into deze.tables values
  ('rotation_locks', 14, 'mission_id', false, false),
  ('team_changes', 15, 'mission_id', false, false),
  ('outing_rules', 16, 'mission_id', false, false),
  ('mission_duty', 17, 'mission_id', false, false),
  ('outings', 18, 'mission_id', false, false),
  ('outing_people', 19, 'mission_id', false, false),
  ('outing_events', 20, 'mission_id', true, false),
  ('away_rules', 21, 'mission_id', false, false),
  ('away', 22, 'mission_id', false, false),
  ('mission_jobs', 23, 'mission_id', false, false),
  ('mission_job_marks', 24, 'mission_id', false, false),
  ('mission_events', 25, 'mission_id', false, false),
  ('mission_event_old', 26, 'mission_id', true, false),
  ('mission_incidents', 27, 'mission_id', false, false),
  ('mission_incident_notes', 28, 'mission_id', true, false)
on conflict (name) do nothing;
-- Vėlesnės misijos dalys debesies užraktą prisideda pačios, todėl kuriamas tik ten, kur jo dar nėra
do $$ declare t deze.tables; begin
  for t in select * from deze.tables loop
    if not exists (select 1 from pg_catalog.pg_trigger where tgrelid = format('public.%I', t.name)::regclass and tgname = 'a_deze_lock') then
      execute format('create trigger a_deze_lock before insert or update or delete on public.%I for each row execute function deze.cloud_lock(%L)', t.name, t.scope);
    end if;
  end loop;
end $$;
-- Iš kitos pusės atėjusi išvyka trumpų išėjimų pati neužbaigia: jų pabaiga atkeliauja atskirai, su tikru laiku ir vardu
create or replace trigger outings_away after update on public.outings for each row
  when (new.state = 'out' and old.state <> 'out' and coalesce(current_setting('deze.apply', true), '') <> 'on') execute function private.away_left();

-- Trumpai išeina ir užduotis žymi ir tie misijos nariai, kurie Misijų teisės neturi, todėl paskyrą serveryje gauna ir jie
do $do$ declare f regprocedure := 'deze.team_part(deze.boxes)'; d text := pg_get_functiondef(f); was text := $a$i.user_id = m.user_id and i.level > 0))$a$; begin
  if (length(d) - length(replace(d, was, ''))) / length(was) <> 1 then raise exception '% : vieta nerasta', f; end if;
  execute replace(d, was, $a$i.user_id = m.user_id and i.level > 0)
          or exists (select 1 from public.crew x where x.user_id = m.user_id and x.team_id = b.team_id and x.active and x.id in (select private.mission_crew(b.mission_id))))$a$);
end $do$;
