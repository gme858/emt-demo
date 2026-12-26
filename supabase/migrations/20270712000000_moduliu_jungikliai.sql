-- Modulių ir misijos dalių įjungimas bei išjungimas. Paleidžiama vieną kartą po 20270708000000_misijos_uzdarymas.sql.
--
-- Taisyklės:
--  * jungia tik sistemos administratorius, kiekvienas perjungimas įrašomas į žurnalą;
--  * išjungus niekas netrinama: duomenys ir suteiktos teisės lieka, tik nebepasiekiami, o įjungus viskas grįžta;
--  * prieigą uždaro duomenų bazė (private.module_on), langas tik nerodo nuorodų. Vien pačiam žmogui skirti keliai
--    (kandidato puslapis, mano užduotys, misijos aplankai) uždaromi taip pat, nors modulio teisės jiems nereikia;
--  * team_modules_off eilutė atsiranda tik pirmą kartą išjungus, todėl nauja komanda ir naujas modulis iškart įjungti;
--  * išjungus tai, nuo ko priklauso kiti, nustoja veikti ir jie (module_switches.under).

-- under: pats jungiklis ir viskas, be ko jis neveikia. can = false: atskirai nejungiama, tai tik teisė kitame modulyje
create table public.module_switches (
  id text primary key,
  under text[] not null,
  sort smallint not null,
  can boolean not null default true,
  check (id = any (under))
);
insert into public.module_switches (id, under, sort) values
  ('mis', '{mis,kom}', 1), ('kli', '{kli,mis,kom}', 2), ('vyk', '{vyk,mis,kom}', 3), ('dok', '{dok,mis,kom}', 4),
  ('kom', '{kom}', 5), ('atr', '{atr,kom}', 6), ('inv', '{inv}', 7), ('proj', '{proj}', 8), ('rys', '{rys}', 9);
insert into public.module_switches values ('svk', '{svk,kom}', 10, false), ('kvs', '{kvs,inv}', 11, false);
create table public.team_modules_off (
  team_id text not null references public.teams(id),
  module text not null references public.module_switches(id),
  off boolean not null default true,
  by_user uuid,
  by_name text not null default '',
  at timestamptz not null default now(),
  primary key (team_id, module)
);
create index team_modules_off_module on public.team_modules_off (module);
alter table public.module_switches enable row level security;
alter table public.team_modules_off enable row level security;
revoke all on public.module_switches, public.team_modules_off from anon, authenticated;

create function private.module_on(t text, m text) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from public.team_modules_off o where o.team_id = t and o.off and o.module = any (coalesce((select under from public.module_switches where id = m), array[m])))
$$;
-- Tas pats pagal misiją: ar jos komandai įjungta misijos dalis
create function private.mission_on(p_id text, m text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select private.module_on(team_id, m) from public.module_items where id = p_id), true)
$$;
create function private.need_part(p_id text, m text) returns void language sql stable security definer set search_path = '' as $$ select private.need(private.mission_on(p_id, m), 'module_off') $$;
-- Taisyklės vykdomos prisijungusio žmogaus vardu ir kviečia my_level, o ši – module_on
grant execute on function private.module_on(text, text) to authenticated;

-- ============ Esamų funkcijų papildymas ============
-- Keičiama tik nurodyta vieta, visa kita lieka kaip buvo. Jei vietos nėra arba jų ne tiek, migracija sustoja.
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;

do $do$ begin
  -- Teisės lygis: per jį eina visi moduliai
  perform pg_temp.patch('private.my_level(text, text)', 't in (select private.my_teams())', 't in (select private.my_teams()) and private.module_on(t, m)');
  perform pg_temp.patch('private.item_level(text)', 'x.team_id in (select private.my_teams())', 'x.team_id in (select private.my_teams()) and private.module_on(x.team_id, x.module)');
  perform pg_temp.patch('private.is_admin(text)', 'r.level = 3 and', 'r.level = 3 and private.module_on(t, r.module) and');
  perform pg_temp.patch('private.can_set_lead(text)', $a$i.module = 'mis' and$a$, $a$i.module = 'mis' and private.module_on(i.team_id, 'mis') and$a$);

  -- Klinika
  perform pg_temp.patch('private.clinic_role(text)', 'private.item_level(m) >= 1', $a$private.item_level(m) >= 1 and private.mission_on(m, 'kli')$a$);
  perform pg_temp.patch('public.clinic_state(text)', $a$'mission_not_found');$a$, $a$'mission_not_found');
  perform private.need_part(p_id, 'kli');$a$);
  perform pg_temp.patch('public.clinic_open(text, text, uuid)', $a$'denied');$a$, $a$'denied');
  perform private.need_part(p_id, 'kli');$a$);
  perform pg_temp.patch('public.set_clinic_staff(text, uuid, text, text)', $a$= 'vadovas', 'denied');$a$, $a$= 'vadovas', 'denied');
  perform private.need_part(p_id, 'kli');$a$);
  perform pg_temp.patch('public.clinic_history(text)', $a$'denied');$a$, $a$'denied');
  perform private.need_part(p_id, 'kli');$a$);

  -- Vykimas ir atvykimas; savo užduotį narys pažymi ir be misijos teisės (my_task)
  perform pg_temp.patch('private.trip_edit(text, integer)', $a$'mission_not_found');$a$, $a$'mission_not_found');
  perform private.need_part(p_id, 'vyk');$a$);
  perform pg_temp.patch('private.my_task(public.trip_tasks)', 'c.team_id in (select private.my_teams())', $a$c.team_id in (select private.my_teams()) and private.module_on(c.team_id, 'vyk')$a$);
  perform pg_temp.patch('public.trip_state(text)', $a$'mission_not_found');$a$, $a$'mission_not_found');
  perform private.need_part(p_id, 'vyk');$a$);
  perform pg_temp.patch('public.trip_state(text)', $a$where s.mission_id = p_id), '[]')$a$, $a$where s.mission_id = p_id and private.mission_on(p_id, 'inv')), '[]')$a$);
  perform pg_temp.patch('public.trip_state(text)', 'from public.clinic_visits where mission_id = p_id)', $a$from public.clinic_visits where mission_id = p_id and private.mission_on(p_id, 'kli'))$a$);

  -- Nario langas „Aktyvios misijos“ (20270709000000), jei jis šioje bazėje jau yra
  if to_regprocedure('public.my_trips()') is not null then
    perform pg_temp.patch('public.my_trips()', 'c.team_id in (select private.my_teams())', $a$c.team_id in (select private.my_teams()) and private.module_on(c.team_id, 'vyk')$a$);
    perform pg_temp.patch('public.my_pack(text, boolean)', 'c.team_id in (select private.my_teams())', $a$c.team_id in (select private.my_teams()) and private.module_on(c.team_id, 'vyk')$a$);
  end if;

  -- Misijos dokumentai: nariai juos mato be Misijų teisės
  perform pg_temp.patch('private.folder_level(text)', 'if f.id is null then', $a$if f.id is null or not private.mission_on(f.mission_id, 'dok') then$a$);
  perform pg_temp.patch('private.folder_manage(text)', $a$'denied');$a$, $a$'denied'); perform private.need_part(p_id, 'dok');$a$);
  perform pg_temp.patch('public.folder_state(text)', $a$t in (select private.my_teams()), 'mission_not_found');$a$, $a$t in (select private.my_teams()), 'mission_not_found');
  perform private.need_part(p_id, 'dok');$a$);

  -- Atranka: kandidato puslapis, jo nuoroda ir anketa
  perform pg_temp.patch('private.me_candidate()', 'team_id in (select private.my_teams())', $a$team_id in (select private.my_teams()) and private.module_on(team_id, 'atr')$a$);
  perform pg_temp.patch('private.by_invite(text)', $a$'bad_link');$a$, $a$'bad_link');
  perform private.need(private.module_on(c.team_id, 'atr'), 'module_off');$a$);
  perform pg_temp.patch('public.store_form(uuid, integer, jsonb, text, text, boolean)', $a$need(c.id is not null, 'denied');$a$, $a$need(c.id is not null and private.module_on(c.team_id, 'atr'), 'denied');$a$);

  -- Personalas: paties nario pažymėjimas ir dokumentai
  perform pg_temp.patch('public.my_badge(boolean)', 'team_id in (select private.my_teams())', $a$team_id in (select private.my_teams()) and private.module_on(team_id, 'kom')$a$);

  -- Pradžios langas ir misijos uždarymas neskaičiuoja išjungtų dalių
  perform pg_temp.patch('public.home_state(text, text)', 'team_id = p_team and active;', $a$team_id = p_team and active and private.module_on(p_team, 'kom');$a$);
  perform pg_temp.patch('private.home_mine(public.crew)', 'where i.team_id = c.team_id and', $a$where i.team_id = c.team_id and private.module_on(c.team_id, 'mis') and$a$);
  perform pg_temp.patch('private.home_trip(text, public.missions)', '(select private.home_rotation(m.id) r) q', $a$(select private.home_rotation(m.id) r, private.module_on(p_team, 'vyk') v) q$a$);
  perform pg_temp.patch('private.home_trip(text, public.missions)', 'mission_id = m.id and no = q.r and', 'mission_id = m.id and no = q.r and q.v and', 6);
  perform pg_temp.patch('private.home_days(text, public.crew)', 'on ms.id = k.mission_id where k.active', $a$on ms.id = k.mission_id where private.module_on(p_team, 'vyk') and k.active$a$);
  perform pg_temp.patch('private.home_days(text, public.crew)', 'on ms.id = g.mission_id where not g.cancelled', $a$on ms.id = g.mission_id where private.module_on(p_team, 'vyk') and not g.cancelled$a$);
  perform pg_temp.patch('private.closing_open(text)', $a$status <> 'isejo')$a$, $a$status <> 'isejo' and private.mission_on(p_id, 'kli'))$a$);
  perform pg_temp.patch('private.closing_open(text)', $a$state in ('todo', 'doing'))$a$, $a$state in ('todo', 'doing') and private.mission_on(p_id, 'vyk'))$a$);
  perform pg_temp.patch('private.closing_open(text)', 'not closed)', $a$not closed and private.mission_on(p_id, 'inv'))$a$);

  -- Kas išjungta, žino kiekvienas langas
  perform pg_temp.patch('public.my_access()', $a$'levels', $a$, $a$'off', (select coalesce(jsonb_agg(s.id), '[]') from public.module_switches s where not private.module_on(t.id, s.id)),
        'levels', $a$);
end $do$;

-- ============ Jungikliai ============
-- Misijos serveryje jungiklių nėra: ten galioja tai, kas atkeliavo su misija
create function private.in_cloud() returns boolean language sql stable security definer set search_path = '' as $$ select to_regnamespace('deze') is null or to_regclass('deze.boxes') is not null $$;
-- Ruošiamas serveris irgi stabdo: jis pats paima misiją, todėl ji neturi likti išjungtame modulyje
create function private.team_at_base(t text) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare r boolean;
begin
  if to_regclass('deze.boxes') is null then return false; end if;
  execute 'select exists (select 1 from deze.boxes b join public.module_items i on i.id = b.mission_id where i.team_id = $1 and b.state in (''ruosiama'', ''misijoje''))' into r using t;
  return r;
end $$;

-- use: kas dabar vyksta, kad išjungiantysis žinotų, kam tai trukdys. Tik skaičiai, vardų nėra
create function public.module_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return jsonb_build_object('cloud', private.in_cloud(), 'at_base', private.team_at_base(p_team), 'list', (select jsonb_agg(jsonb_build_object('id', s.id, 'needs', to_jsonb(array_remove(s.under, s.id)), 'on', o.off is not true, 'at', o.at, 'by', o.by_name,
      'people', case when s.id in (select id from public.modules) then (select count(distinct p.user_id) from public.team_people p where p.team_id = p_team and p.active and (
          exists (select 1 from public.rights r where r.team_id = p_team and r.user_id = p.user_id and r.module = s.id)
          or exists (select 1 from public.item_rights e join public.module_items i on i.id = e.item_id where i.team_id = p_team and i.module = s.id and e.user_id = p.user_id and e.level > 0))) end,
      'use', case s.id
        when 'mis' then (select count(*) from public.missions m join public.module_items i on i.id = m.id where i.team_id = p_team and m.stage <> 'po')
        when 'kli' then (select count(*) from public.clinic_visits v join public.module_items i on i.id = v.mission_id where i.team_id = p_team and v.status <> 'isejo' and not private.is_closed(v.mission_id))
        when 'vyk' then (select count(*) from public.trip_tasks k join public.missions m on m.id = k.mission_id join public.module_items i on i.id = m.id where i.team_id = p_team and m.stage <> 'po' and k.active and k.state in ('todo', 'doing'))
        when 'dok' then (select count(*) from public.mission_docs d join public.mission_folders f on f.id = d.folder_id join public.module_items i on i.id = f.mission_id where i.team_id = p_team and d.active)
        when 'kom' then (select count(*) from public.crew where team_id = p_team and active)
        when 'atr' then (select count(*) from public.candidates where team_id = p_team and status = 'active')
        when 'inv' then (select count(*) from public.inv_ships where team_id = p_team and not closed) end) order by s.sort)
    from public.module_switches s left join public.team_modules_off o on o.team_id = p_team and o.module = s.id where s.can));
end $$;

create function public.set_module(p_team text, p_module text, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare s public.module_switches;
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform private.need(private.in_cloud(), 'only_in_cloud');
  -- Komandos eilutė užrakinama, kad du administratoriai vienu metu nepaliktų įjungto modulio be to, kurio jam reikia
  perform 1 from public.teams where id = p_team for update;
  select * into s from public.module_switches where id = p_module and can;
  perform private.need(s.id is not null and p_on is not null, 'bad_request');
  if p_on = not exists (select 1 from public.team_modules_off where team_id = p_team and module = p_module and off) then return; end if;
  if p_on then
    perform private.need(not exists (select 1 from public.team_modules_off where team_id = p_team and off and module = any (s.under) and module <> p_module), 'module_needs');
  else
    -- Misijos dalys išsijungia kartu su Misijomis, o atskiri moduliai pirmiausia išjungiami patys
    perform private.need(p_module <> 'kom' or not exists (select 1 from public.module_switches x where x.id in ('mis', 'atr') and private.module_on(p_team, x.id)), 'module_needed');
    perform private.need(p_module not in ('mis', 'kli', 'kom') or not private.team_at_base(p_team), 'module_at_base');
  end if;
  insert into public.team_modules_off (team_id, module, off, by_user, by_name) values (p_team, p_module, not p_on, auth.uid(), private.name_of(auth.uid()))
    on conflict (team_id, module) do update set off = excluded.off, by_user = excluded.by_user, by_name = excluded.by_name, at = now();
  perform private.log(p_team, auth.uid(), null, 'module', p_module, jsonb_build_object('to', p_on));
end $$;

revoke execute on function private.mission_on(text, text), private.need_part(text, text), private.in_cloud(), private.team_at_base(text), private.module_on(text, text), public.module_state(text), public.set_module(text, text, boolean) from public, anon, authenticated;
grant execute on function public.module_state(text), public.set_module(text, text, boolean), private.module_on(text, text) to authenticated;
