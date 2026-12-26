-- Paruošti užduočių sąrašai: iš eilės atliekami darbai (stovyklos ir mobilios klinikos statymas bei išardymas).
-- Paleidžiama vieną kartą po 20270730000000_vaistai_ir_skiepai.sql.
--
-- Taisyklės:
--  * sąrašas pridedamas visas iš karto; tą patį galima pridėti kelis kartus (pvz., kiekvienai išvykai), bet kitu pavadinimu;
--  * kiekvienas darbas yra paprasta misijos užduotis: ją galima keisti, pažymėti ar išimti atskirai;
--  * eilė tik rodoma: vėlesnį darbą galima pažymėti anksčiau, nes keli žmonės dirba vienu metu;
--  * visą sąrašą mato visi misijos nariai, pažymi tik tas, kam darbas skirtas, arba galintis skirti;
--  * „Mano darbuose“ rodomas tik artimiausias savo darbas iš kiekvieno sąrašo;
--  * pačių sąrašų turinys laikomas tik bazėje (job_templates), į saugyklą nekeliamas; jį mato tik galintis skirti užduotis;
--  * išėmus sąrašą išimami tik nepažymėti darbai, žymėjimai lieka.

alter table public.mission_jobs
  add column list text check (length(list) between 1 and 80),
  add column step integer check (step between 1 and 99),
  add constraint mission_jobs_list check ((list is null) = (step is null) and (list is null or not daily));

-- steps: [{name, role, note}]
create table public.job_templates (
  team_id text not null references public.teams(id),
  key text not null check (length(key) between 1 and 40),
  sort integer not null default 0,
  name text not null check (length(name) between 1 and 80),
  steps jsonb not null check (jsonb_typeof(steps) = 'array' and jsonb_array_length(steps) between 1 and 60),
  primary key (team_id, key)
);
alter table public.job_templates enable row level security;
revoke all on public.job_templates from anon, authenticated;
create function public.job_templates(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss, 'denied');
  return (select coalesce(jsonb_agg(jsonb_build_object('key', t.key, 'name', t.name, 'steps', t.steps) order by t.sort, t.key), '[]') from public.job_templates t join public.module_items i on i.team_id = t.team_id where i.id = p_id);
end $$;
create function public.job_list(p_id text, p_list text, p_steps jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare w record; v_list text := trim(coalesce(p_list, '')); x record; v_name text; v_note text; v_role text;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss, 'denied');
  perform private.need(length(v_list) between 1 and 80, 'job_list');
  perform private.need(jsonb_typeof(p_steps) = 'array' and jsonb_array_length(p_steps) between 1 and 60, 'bad_request');
  -- Du žmonės vienu metu to paties sąrašo nepridės
  perform 1 from public.missions where id = p_id for update;
  perform private.need(not exists (select 1 from public.mission_jobs where mission_id = p_id and active and lower(list) = lower(v_list)), 'job_list_have');
  for x in select value v, ordinality::integer n from jsonb_array_elements(p_steps) with ordinality loop
    v_name := private.trip_text(x.v, 'name'); v_note := private.trip_text(x.v, 'note'); v_role := nullif(x.v ->> 'role', '');
    perform private.need(length(v_name) between 1 and 200 and length(v_note) <= 1000, 'job_name');
    perform private.need(v_role is null or exists (select 1 from public.crew_roles where id = v_role), 'bad_request');
    insert into public.mission_jobs (mission_id, name, note, daily, role, from_day, made_name, list, step) values (p_id, v_name, v_note, false, v_role, private.job_day(p_id), private.name_of(auth.uid()), v_list, x.n);
  end loop;
  perform private.mission_log(p_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', 'list', 'name', v_list)));
end $$;
create function public.job_list_off(p_id text, p_list text) returns void language plpgsql security definer set search_path = '' as $$
declare w record;
begin
  select * into w from private.outing_who(p_id);
  perform private.need(w.edit or w.duty or w.boss, 'denied');
  update public.mission_jobs j set active = false, version = version + 1 where j.mission_id = p_id and j.active and j.list = p_list
    and not exists (select 1 from public.mission_job_marks k where k.job_id = j.id and k.state <> 'open');
  perform private.need(found, 'conflict');
  perform private.mission_log(p_id, 'edited', jsonb_build_object('job', jsonb_build_object('what', 'list_off', 'name', p_list)));
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.job_state(text)', $a$(v_all or private.job_mine(j, w.crew))$a$, $a$(v_all or j.list is not null or private.job_mine(j, w.crew))$a$);
  perform pg_temp.patch('private.work_jobs(text)', $a$'name', j.name,$a$, $a$'name', concat_ws(': ', j.list, j.name),$a$);
  perform pg_temp.patch('private.work_jobs(text)', $a$and private.job_mine(j, c.id)$a$, $a$and private.job_mine(j, c.id)
    and not exists (select 1 from private.jobs_open(m.id) e join public.mission_jobs b on b.id = e.id where b.list = j.list and b.step < j.step and (b.role is not null or b.crew_id is not null) and private.job_mine(b, c.id))$a$);
end $do$;
revoke execute on function public.job_templates(text), public.job_list(text, text, jsonb), public.job_list_off(text, text) from public, anon, authenticated;
grant execute on function public.job_templates(text), public.job_list(text, text, jsonb), public.job_list_off(text, text) to authenticated;
select private.lock_teams();
