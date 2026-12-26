-- Nario langas „Aktyvios misijos“: kada ir iš kur išvyksta, ko trūksta, ką pasiimti.
-- Paleidžiama vieną kartą po 20270708000000_misijos_uzdarymas.sql.
--
-- Taisyklės:
--  * narys mato tik savo keliones ir tik savo duomenis: kitų vardų, svorių ir atsakingų čia nėra. Teisės į Misijų modulį nereikia;
--  * kelionė matoma tik tada, kai dalyvavimas patvirtintas arba sudėtis pateikta tvirtinti. Kol vadovas tik renkasi žmones, narys nieko nemato;
--  * „pasiėmiau“ narys žymisi pats, ta pati žyma matoma vadovui lange „Vykimas ir atvykimas“;
--  * krepšių svorį įrašo tik galintys keisti misiją, dokumentus tikrina Personalas: čia jie tik rodomi.

-- Kam jau pranešta, kad vyksta (parinktas, bet dar nepaklaustas žmogus čia nepatenka)
create function private.trip_told(p_id text, p_no integer) returns table (id text, post text) language sql stable security definer set search_path = '' as $$
  select z.id, z.post from private.trip_people(p_id, p_no) z
  where exists (select 1 from public.team_sheets s where s.mission_id = p_id and s.no = p_no and s.status <> 'draft')
    or exists (select 1 from public.team_picks p where p.mission_id = p_id and p.no = p_no and p.crew_id = z.id and p.state = 'confirmed')
$$;
-- Misijos nariai aplankams: tas pats sąrašas. Iki šiol po išvykimo pridėtas narys į jį nepatekdavo.
create or replace function private.mission_crew(p_id text) returns setof text language sql stable security definer set search_path = '' as $$
  select distinct z.id from public.rotations r cross join lateral private.trip_told(p_id, r.no) z where r.mission_id = p_id
$$;

create function public.my_trips() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'no', r.no, 'name', i.name, 'kind', m.kind, 'country', m.country, 'place', m.place, 'tz', m.tz, 'today', private.today(), 'from', r.starts_on, 'to', r.ends_on,
      'post', z.post, 'final', exists (select 1 from public.team_sheets s where s.mission_id = m.id and s.no = r.no and s.status = 'approved'), 'lead', private.lead_name(m.id),
      'info', nullif(n.info, ''), 'limit', n.bag_limit,
      'legs', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'way', g.way, 'origin', g.origin, 'target', g.target, 'depart_at', g.depart_at, 'arrive_at', g.arrive_at, 'depart_tz', g.depart_tz, 'arrive_tz', g.arrive_tz,
          'carrier', g.carrier, 'note', g.note, 'left_at', g.left_at, 'came_at', g.came_at) order by coalesce(g.left_at, g.depart_at) nulls last, g.arrive_at nulls last, g.id)
        from public.trip_legs g where g.mission_id = m.id and g.no = r.no and not g.cancelled and g.what <> 'cargo' and c.id <> all (g.skip)), '[]'),
      'docs', (select coalesce(jsonb_agg(jsonb_build_object('kind', d -> 'kind', 'name', d -> 'name', 'from', d -> 'from', 'state', d -> 'state', 'until', d -> 'until', 'travel', d -> 'travel')), '[]') from jsonb_array_elements(private.member_docs(c)) d),
      'items', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'note', t.note, 'must', t.must, 'has', coalesce(p.has, false)) order by t.must desc, t.sort)
        from public.trip_items t left join public.trip_packed p on p.item_id = t.id and p.crew_id = c.id
        where t.mission_id = m.id and t.no = r.no and t.active and (t.grp is null or t.grp = coalesce((select grp from public.crew_roles where id = z.post), 'kita'))), '[]'),
      'bags', coalesce((select jsonb_agg(jsonb_build_object('kind', b.kind, 'hold', b.hold, 'weight', b.weight, 'note', b.note) order by b.at, b.id) from public.trip_bags b where b.mission_id = m.id and b.no = r.no and b.crew_id = c.id and b.active), '[]')
    ) order by r.starts_on nulls last, m.created_at, r.no), '[]')
  from public.crew c join public.module_items i on i.team_id = c.team_id join public.missions m on m.id = i.id join public.rotations r on r.mission_id = m.id
    cross join lateral private.trip_told(m.id, r.no) z left join public.trip_info n on n.mission_id = m.id and n.no = r.no
  where c.user_id = auth.uid() and c.active and c.team_id in (select private.my_teams()) and z.id = c.id
    and m.stage <> 'po' and not private.is_closed(m.id) and coalesce(r.ends_on, 'infinity') >= private.today()
$$;
create function public.my_pack(p_item text, p_has boolean) returns void language plpgsql security definer set search_path = '' as $$
declare t public.trip_items; who text;
begin
  select * into t from public.trip_items where id = p_item;
  select c.id into who from public.crew c where c.user_id = auth.uid() and c.active and c.team_id in (select private.my_teams()) and c.id in (select id from private.trip_told(t.mission_id, t.no));
  perform private.need(who is not null, 'not_going');
  perform private.need(t.active and p_has is not null, 'conflict');
  insert into public.trip_packed (item_id, crew_id, has, by_name) values (p_item, who, p_has, private.name_of(auth.uid()))
  on conflict (item_id, crew_id) do update set has = excluded.has, at = now(), by_name = excluded.by_name;
end $$;

revoke execute on function private.trip_told(text, integer), public.my_trips(), public.my_pack(text, boolean) from public, anon, authenticated;
grant execute on function public.my_trips(), public.my_pack(text, boolean) to authenticated;
