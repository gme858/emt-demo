-- „Mano darbai“: kas laukia prisijungusio žmogaus sprendimo. Pirma dalis – kandidatų dokumentai ir anketos.
-- Paleidžiama vieną kartą po 20270601000000_personalo_administravimas.sql.
--
-- Taisyklės:
--  * darbas rodomas tik tam, kas jį gali atlikti: Atranką keičiančiam ar administruojančiam, o ne tik matančiam;
--  * skaičiuojama taip pat kaip Atrankos lange: aktyvūs kandidatai, jau pasiektų etapų dokumentai;
--  * nieko neišsaugoma: patikrinus ar grąžinus dokumentą, darbas dingsta visiems, kas jį matė.
-- Naujam moduliui: pridėti savo dalį funkcijoje my_work ir jos vaizdą WORK (lemtis.js).

create function private.work_selection(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare s jsonb := private.sel_setup(p_team);
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'docs', q.docs, 'form', q.form, 'since', q.since) order by q.since nulls last, q.name), '[]') from (
    select c.id, c.name, w.docs, f.candidate_id is not null form, least(w.since, f.sent_at) since
    from public.candidates c
    cross join lateral (select coalesce(jsonb_agg(d ->> 'name' order by o), '[]') docs, min((d ->> 'sent_at')::timestamptz) since
      from jsonb_array_elements(private.sel_docs(c, s, false)) with ordinality x(d, o) where d ->> 'status' = 'sent') w
    left join public.member_forms f on f.candidate_id = c.id and private.form_state(c, s) = 'sent'
    where c.team_id = p_team and c.status = 'active' and (w.docs <> '[]' or f.candidate_id is not null)) q);
end $$;
create function public.my_work(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  return jsonb_strip_nulls(jsonb_build_object('atr', case when private.my_level(p_team, 'atr') >= 2 then private.work_selection(p_team) end));
end $$;

revoke execute on function private.work_selection(text), public.my_work(text) from public, anon, authenticated;
grant execute on function public.my_work(text) to authenticated;
