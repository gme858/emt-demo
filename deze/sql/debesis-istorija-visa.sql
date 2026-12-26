-- „LEMTis dėžė“, debesies pusė: sinchronizavimo istorija saugoma visa (Giedriaus sprendimas 2026-12-26). Paleidžiama vieną kartą po debesis-istorija.sql.
create or replace function deze.sync_note(p_box integer, p_dir text, p_items jsonb, p_first boolean default false) returns void language plpgsql set search_path = '' as $$
declare s deze.syncs;
begin
  if p_items is null or p_items = '{}' then return; end if;
  -- vieno siuntimo dalys (ne daugiau kaip 200 pakeitimų kiekviena) rodomos kartu
  select * into s from deze.syncs where box = p_box order by id desc limit 1;
  if s.dir = p_dir and not s.first and not p_first and s.at > now() - interval '30 seconds' then
    update deze.syncs set at = now(), items = (select jsonb_object_agg(k, coalesce((s.items ->> k)::int, 0) + coalesce((p_items ->> k)::int, 0)) from jsonb_object_keys(s.items || p_items) k) where id = s.id;
  else
    insert into deze.syncs (box, dir, first, items) values (p_box, p_dir, p_first, p_items);
  end if;
end $$;

-- 20 naujausių kiekvienos dėžės įrašų
create or replace function public.base_syncs(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return coalesce((select jsonb_object_agg(b.id, (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'at', s.at, 'dir', s.dir, 'first', s.first, 'items', s.items) order by s.id desc), '[]')
    from (select * from deze.syncs where box = b.id order by id desc limit 20) s)) from deze.boxes b where b.team_id = p_team), '{}');
end $$;
-- Senesni įrašai po 50: p_before – seniausio jau rodomo įrašo numeris
create function public.base_syncs_older(p_team text, p_box integer, p_before bigint) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team) and exists (select 1 from deze.boxes where id = p_box and team_id = p_team), 'denied');
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'at', s.at, 'dir', s.dir, 'first', s.first, 'items', s.items) order by s.id desc), '[]')
    from (select * from deze.syncs where box = p_box and id < p_before order by id desc limit 50) s);
end $$;
revoke execute on function deze.sync_note(integer, text, jsonb, boolean) from public, anon, authenticated;
revoke execute on function public.base_syncs(text), public.base_syncs_older(text, integer, bigint) from public, anon, authenticated;
grant execute on function public.base_syncs(text), public.base_syncs_older(text, integer, bigint) to authenticated;
