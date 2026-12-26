-- Misijos užduotis kelioms rolėms ir keliems žmonėms.
-- Paleidžiama vieną kartą po 20270805000000_siuntimas_ir_isleidimas.sql ir 20270731000000_uzduociu_sarasai.sql.
--
-- Taisyklės:
--  * galima pasirinkti kelias roles, kelis žmones arba ir roles, ir žmones; nieko nepasirinkus užduotis skirta visai komandai;
--  * užduotis viena visiems: pažymėjus bet kuriam, kam ji skirta, ji atlikta;
--  * senieji stulpeliai role ir crew_id lieka anksčiau skirtoms užduotims, pakeitus užduotį jie ištuštėja.

alter table public.mission_jobs
  add column roles text[] not null default '{}',
  add column crew_ids text[] not null default '{}',
  add constraint mission_jobs_to check (cardinality(roles) <= 20 and cardinality(crew_ids) <= 100);

create function private.job_roles(j public.mission_jobs) returns text[] language sql immutable set search_path = '' as $$ select array_remove(j.role || j.roles, null) $$;
create function private.job_crew(j public.mission_jobs) returns text[] language sql immutable set search_path = '' as $$ select array_remove(j.crew_id || j.crew_ids, null) $$;
-- Ar užduotis kam nors skirta, ar visai komandai
create function private.job_named(j public.mission_jobs) returns boolean language sql immutable set search_path = '' as $$ select cardinality(private.job_roles(j)) + cardinality(private.job_crew(j)) > 0 $$;
create or replace function private.job_mine(j public.mission_jobs, p_crew text) returns boolean language sql stable security definer set search_path = '' as $$
  select p_crew is not null and (not private.job_named(j) or p_crew = any (private.job_crew(j))
    or exists (select 1 from private.outing_crew(j.mission_id) z where z.id = p_crew and z.post = any (private.job_roles(j))))
$$;
-- Pasirinktos rolės: sąrašas arba viena (senesni langai)
create function private.job_pick(p jsonb, p_many text, p_one text) returns text[] language plpgsql immutable set search_path = '' as $$
begin
  perform private.need(coalesce(jsonb_typeof(p -> p_many), 'array') = 'array', 'bad_request');
  return (select coalesce(array_agg(distinct x), '{}') from (select jsonb_array_elements_text(p -> p_many) x union all select p ->> p_one) y where x <> '');
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
-- Funkcija keičiama keliais žingsniais, todėl tarpiniai variantai netikrinami
set check_function_bodies = off;
do $do$ declare a regprocedure := 'public.job_save(text,text,integer,jsonb)'; begin
  perform pg_temp.patch(a, $a$v_role text := nullif(p ->> 'role', ''); v_crew text := nullif(p ->> 'crew', '');$a$, $a$v_roles text[] := private.job_pick(p, 'roles', 'role'); v_crew text[] := private.job_pick(p, 'crew_ids', 'crew');$a$);
  perform pg_temp.patch(a, $a$private.need(v_role is null or v_crew is null and exists (select 1 from public.crew_roles where id = v_role), 'bad_request')$a$, $a$private.need(v_roles <@ (select array_agg(id) from public.crew_roles), 'bad_request')$a$);
  perform pg_temp.patch(a, $a$private.need(v_crew is null or v_crew in (select id from private.outing_crew(p_id)) or v_crew = j.crew_id, 'not_going')$a$, $a$private.need(v_crew <@ ((select coalesce(array_agg(id), '{}') from private.outing_crew(p_id)) || case when j.id is null then '{}' else private.job_crew(j) end), 'not_going')$a$);
  perform pg_temp.patch(a, $a$note, daily, role, crew_id, due_at$a$, $a$note, daily, roles, crew_ids, due_at$a$);
  perform pg_temp.patch(a, $a$v_daily, v_role, v_crew, v_due$a$, $a$v_daily, v_roles, v_crew, v_due$a$);
  perform pg_temp.patch(a, $a$role = v_role, crew_id = v_crew,$a$, $a$role = null, crew_id = null, roles = v_roles, crew_ids = v_crew,$a$);
  a := 'public.job_list(text,text,jsonb)';
  perform pg_temp.patch(a, $a$v_role text;$a$, $a$v_roles text[];$a$);
  perform pg_temp.patch(a, $a$v_role := nullif(x.v ->> 'role', '');$a$, $a$v_roles := private.job_pick(x.v, 'roles', 'role');$a$);
  perform pg_temp.patch(a, $a$v_role is null or exists (select 1 from public.crew_roles where id = v_role)$a$, $a$v_roles <@ (select array_agg(id) from public.crew_roles)$a$);
  perform pg_temp.patch(a, $a$daily, role, from_day$a$, $a$daily, roles, from_day$a$);
  perform pg_temp.patch(a, $a$false, v_role, private$a$, $a$false, v_roles, private$a$);
  a := 'public.job_state(text)';
  perform pg_temp.patch(a, $a$to_jsonb(j) - 'mission_id' ||$a$, $a$to_jsonb(j) - array['mission_id', 'role', 'crew_id'] ||$a$);
  perform pg_temp.patch(a, $a$'who', c.name,$a$, $a$'roles', private.job_roles(j), 'crew_ids', private.job_crew(j), 'who', (select coalesce(jsonb_agg(c.name order by array_position(private.job_crew(j), c.id)), '[]') from public.crew c where c.id = any (private.job_crew(j))),$a$);
  perform pg_temp.patch(a, $a$from public.mission_jobs j left join public.crew c on c.id = j.crew_id where$a$, $a$from public.mission_jobs j where$a$);
  a := 'private.work_jobs(text)';
  perform pg_temp.patch(a, $a$(j.role is not null or j.crew_id is not null)$a$, $a$private.job_named(j)$a$);
  perform pg_temp.patch(a, $a$(b.role is not null or b.crew_id is not null)$a$, $a$private.job_named(b)$a$);
end $do$;
set check_function_bodies = on;
revoke execute on function private.job_roles(public.mission_jobs), private.job_crew(public.mission_jobs), private.job_named(public.mission_jobs), private.job_pick(jsonb, text, text) from public, anon, authenticated;
