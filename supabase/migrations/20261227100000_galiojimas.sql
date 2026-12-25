-- Dokumentų galiojimas pagal kiekvieno dokumento taisyklę.
-- Paleidžiama vieną kartą po 20261227000000_sudetis.sql.
--
--  * pasas: jei galioja mažiau nei 6 mėn., narys vykti negali; perspėjama likus 12 mėn.;
--  * skiepai ir licencija: pagal jų galiojimo datą, kasmet iš naujo netikrinami;
--  * yearly: dokumentas, kurį reikia atnaujinti kasmet (sausį dar galioja praėjusių metų patikra).

alter table public.doc_kinds add column yearly boolean not null default false, add column least_months smallint not null default 0, add column warn_months smallint not null default 2;
update public.doc_kinds set least_months = 6, warn_months = 12 where id = 'pasas';

create function private.doc_state(until date, checked date, d date, k public.doc_kinds) returns text language sql stable set search_path = '' as $$
  select case when checked is null then 'nera' when until < d then 'pasibaiges'
    when k.least_months > 0 and until is null then 'be_datos'
    when k.least_months > 0 and until < d + make_interval(months => k.least_months) then 'trumpas'
    when k.yearly and checked < make_date(extract(year from d)::int - case when extract(month from d) = 1 then 1 else 0 end, 1, 1) then 'atnaujinti'
    when until < d + make_interval(months => k.warn_months) then 'baigiasi' else 'gerai' end
$$;
create or replace function private.member_docs(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kind', k.id, 'until', d.valid_until, 'checked', d.checked_on, 'by', d.checked_by,
    'state', private.doc_state(d.valid_until, d.checked_on, private.today(), k)) order by k.sort), '[]')
  from public.doc_kinds k join public.crew_roles r on r.id = c.role left join public.crew_docs d on d.crew_id = c.id and d.kind = k.id
  where r.medic or not k.medic
$$;
create or replace function private.docs_ok(c public.crew) returns boolean language sql stable security definer set search_path = '' as $$
  select not exists (select 1 from jsonb_array_elements(private.member_docs(c)) x where x ->> 'state' not in ('gerai', 'baigiasi'))
$$;

revoke execute on function private.doc_state(date, date, date, public.doc_kinds) from public, anon, authenticated;
