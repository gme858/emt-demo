-- Mokymų grupės rezultatas įrašomas į žmogaus mokymus: tą patį įrašą rodo Mokymai ir nario kortelė.
-- Paleidžiama vieną kartą po 20270728000000_gydytojo_langas.sql.
--
-- Taisyklės:
--  * jei grupės kursas turi praktinę dalį („meet“), pažymėjus „Baigė“ kursas užskaitomas grupės pabaigos data, o pataisius rezultatą įrašas atšaukiamas;
--  * jei praktinės dalies nėra, kursą žmogus baigia pats iki mokymų, kaip ir anksčiau;
--  * kandidatui tapus nariu įrašas pereina į nario kortelę (20270724000000_mokymu_programos.sql).

create function private.group_meet(p_course text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.training_parts where training_id = p_course and active and kind = 'meet')
$$;
-- Ar iki mokymų padaryta tai, ką žmogus kurse atlieka pats; null – tokių dalių nėra
create function private.group_studied(p_course text, u uuid, k text) returns boolean language sql stable security definer set search_path = '' as $$
  select case when exists (select 1 from public.training_passes p where p.training_id = p_course and (p.user_id = u or p.candidate_id = k)) then true
    when private.group_meet(p_course) then (select bool_and(exists (select 1 from public.training_marks m where m.part_id = p.id and m.user_id = u)) from public.training_parts p where p.training_id = p_course and p.active and p.kind not in ('meet', 'video'))
    else false end
$$;

-- Keičiama tik nurodyta vieta, visa kita lieka kaip buvo. Jei vietos nėra arba jų ne tiek, migracija sustoja.
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.group_mark(text, integer, jsonb, boolean)', 'update public.train_groups set version = version + 1, state', $a$if p_done and g.training_id is not null then
    for x in select q.candidate_id c, q.result, d.user_id, d.crew_id from public.train_group_people q join public.candidates d on d.id = q.candidate_id where q.group_id = p_id order by q.candidate_id loop
      if x.result <> 'passed' then
        perform private.training_untake(g.training_id, x.c, 'group:' || p_id);
        perform private.training_untake(g.training_id, x.crew_id, 'group:' || p_id);
      elsif private.group_meet(g.training_id) then
        perform private.training_give(t, x.user_id, coalesce(x.crew_id, x.c), least(g.ends_at, now()), private.name_of(auth.uid()), 'group:' || p_id) from public.trainings t where t.id = g.training_id;
      end if;
    end loop;
  end if;
  update public.train_groups set version = version + 1, state$a$);
  perform pg_temp.patch('public.group_state(text)', $a$jsonb_build_object('id', t.id, 'title', t.title) order$a$, $a$jsonb_build_object('id', t.id, 'title', t.title, 'meet', private.group_meet(t.id)) order$a$);
  perform pg_temp.patch('public.group_state(text)', $a$where t.id = g.training_id),$a$, $a$where t.id = g.training_id), 'meet', private.group_meet(g.training_id),$a$);
  perform pg_temp.patch('public.group_state(text)', 'exists (select 1 from public.training_passes q where q.training_id = g.training_id and q.user_id = c.user_id)', 'private.group_studied(g.training_id, c.user_id, c.id)');
  perform pg_temp.patch('private.my_group(public.candidates)', $a$'done', exists (select 1 from public.training_passes q where q.training_id = t.id and q.user_id = c.user_id))$a$, $a$'meet', private.group_meet(t.id), 'done', private.group_studied(t.id, c.user_id, c.id))$a$);
end $do$;

revoke execute on function private.group_meet(text), private.group_studied(text, uuid, text) from public, anon, authenticated;
