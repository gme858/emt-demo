-- Visų narių pažymėjimų spausdinimas; pavojaus telefonas rodomas ir nario pažymėjime.
-- Paleidžiama vieną kartą po 20270203000000_nario_pazymejimas.sql. Lentelės nekeičiamos.

create or replace function private.badge(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', c.name, 'role', c.role, 'logo', s.logo, 'text', s.text, 'contact', s.contact, 'emergency', s.emergency,
    'version', coalesce(b.version, 0), 'code', case when b.no is not null then s.prefix || '-' || lpad(b.no::text, greatest(3, length(b.no::text)), '0') end,
    'issued', b.issued, 'until', b.valid_until, 'valid', c.active and coalesce(b.valid_until >= private.today(), false))
  from public.badge_setup s left join public.crew_badges b on b.crew_id = c.id where s.team_id = c.team_id
$$;

-- Dabar komandoje esančių narių pažymėjimai; nuotraukos imamos atskirai per crew_photo, kai jų prireikia spausdinti
create function public.team_badges(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'kom') >= 2, 'denied');
  return (select coalesce(jsonb_agg(private.badge(c) || jsonb_build_object('id', c.id, 'has_photo', exists (select 1 from public.crew_photos f where f.crew_id = c.id and f.data is not null))), '[]')
    from public.crew c where c.team_id = p_team and c.active and exists (select 1 from public.badge_setup s where s.team_id = p_team));
end $$;
revoke execute on function public.team_badges(text) from public, anon, authenticated;
grant execute on function public.team_badges(text) to authenticated;
