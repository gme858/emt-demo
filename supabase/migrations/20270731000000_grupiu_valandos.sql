-- Mokymų grupės trukmė: žymint rezultatus įrašoma, kiek valandų mokymai truko iš tikrųjų.
-- Paleidžiama vieną kartą po 20270730000000_vaistai_ir_skiepai.sql.
--
-- Taisyklės:
--  * įrašytos valandos patenka į dalyvių mokymų įrašus (training_passes.hours) vietoje kurso valandų;
--  * neįrašius lieka kurso valandos, kaip ir anksčiau; pataisius grupės valandas pasitaiso ir jau esantys įrašai.

alter table public.train_groups add column hours numeric(5,1) check (hours > 0 and hours <= 999);

-- Keičiama tik nurodyta vieta, visa kita lieka kaip buvo. Jei vietos nėra arba jų ne tiek, migracija sustoja.
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.group_mark(text, integer, jsonb, boolean)', '  update public.train_groups set version = version + 1, state', $a$  if p_done and private.group_meet(g.training_id) then
    update public.training_passes p set hours = coalesce(g.hours, t.hours) from public.trainings t where t.id = g.training_id and p.training_id = t.id and p.ref = 'group:' || p_id and p.hours is distinct from coalesce(g.hours, t.hours);
  end if;
  update public.train_groups set version = version + 1, state$a$);
  perform pg_temp.patch('public.group_state(text)', $a$'meet', private.group_meet(g.training_id),$a$, $a$'meet', private.group_meet(g.training_id), 'course_hours', (select t.hours from public.trainings t where t.id = g.training_id),$a$);
end $do$;

-- Senesnė funkcija be valandų lieka: ją naudoja prieš atnaujinimą atidaryti langai
create function public.group_mark(p_id text, p_version integer, p jsonb, p_done boolean, p_hours numeric) returns void language plpgsql security definer set search_path = '' as $$
declare g public.train_groups := private.group_open(p_id, p_version);
begin
  perform private.need(p_hours is null or p_hours > 0 and p_hours <= 999 and p_hours = round(p_hours, 1), 'group_hours');
  update public.train_groups set hours = p_hours where id = g.id and hours is distinct from p_hours;
  perform public.group_mark(p_id, p_version, p, p_done);
end $$;
revoke execute on function public.group_mark(text, integer, jsonb, boolean, numeric) from public, anon;
grant execute on function public.group_mark(text, integer, jsonb, boolean, numeric) to authenticated;
