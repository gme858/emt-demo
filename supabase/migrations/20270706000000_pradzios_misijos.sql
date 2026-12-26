-- Pradžios langas: kai vyksta kelios misijos ar pratybos, matomos visos ir pasirenkama, kurios skaičiai rodomi.
-- Paleidžiama vieną kartą po 20270705000000_mano_uzduotys.sql.
--
-- Taisyklės:
--  * sąraše tik tos misijos ir pratybos, kurias žmogus gali matyti ir kurios dar ne etape „Po misijos“;
--  * nepasirinkus, pasirinkus svetimą arba jau pasibaigusią, rodoma ta pati kaip iki šiol: misija prieš pratybas, naujausia.

create function private.home_trips(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', i.name, 'kind', m.kind, 'stage', m.stage) order by m.kind = 'misija' desc, m.notified_on desc, m.created_at desc), '[]')
  from public.missions m join public.module_items i on i.id = m.id
  where i.team_id = p_team and m.stage <> 'po' and m.id in (select private.my_items('mis', 1))
$$;
create function public.home_state(p_team text, p_mission text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare m public.missions; c public.crew; trips jsonb; mis boolean := exists (select 1 from public.module_items where team_id = p_team and module = 'mis' and private.item_level(id) >= 1);
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  trips := private.home_trips(p_team);
  if exists (select 1 from jsonb_array_elements(trips) x where x ->> 'id' = p_mission) then select * into m from public.missions where id = p_mission; else m := private.home_mission(p_team); end if;
  select * into c from public.crew where user_id = auth.uid() and team_id = p_team and active;
  return jsonb_strip_nulls(jsonb_build_object(
    'trips', trips,
    'kom', case when private.my_level(p_team, 'kom') >= 1 then private.home_crew(p_team, m) end,
    'inv', case when private.my_level(p_team, 'inv') >= 1 then private.home_stock(p_team) end,
    'mis', case when mis or private.my_level(p_team, 'mis') >= 1 then private.home_trip(p_team, m) end,
    'atr', case when private.my_level(p_team, 'atr') >= 1 then private.home_selection(p_team) end,
    'proj', case when exists (select 1 from public.module_items where team_id = p_team and module = 'proj' and private.item_level(id) >= 1) then private.home_budget(p_team) end,
    'cargo', case when m.id is not null and private.my_level(p_team, 'inv') >= 1 then private.home_cargo(m.id) end,
    'man', case when c.id is not null then private.home_mine(c) end,
    'days', private.home_days(p_team, c),
    'layout', (select jsonb_build_object('order', sequence, 'hidden', hidden, 'first', coalesce(opens, first)) from public.home_layouts where team_id = p_team and user_id = auth.uid())));
end $$;
create or replace function public.home_state(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$ select public.home_state(p_team, null) $$;

revoke execute on function private.home_trips(text), public.home_state(text, text) from public, anon, authenticated;
grant execute on function public.home_state(text, text) to authenticated;
