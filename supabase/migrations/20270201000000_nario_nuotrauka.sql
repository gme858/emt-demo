-- Nario nuotrauka kortelėje (vėliau ji bus naudojama pažymėjimams).
-- Paleidžiama vieną kartą po 20270103000000_inventorius.sql.
--
-- Taisyklės:
--  * nuotrauką mato matantys nario kortelę („kom“ 1 lygis), keičia ir šalina galintys keisti (2 lygis);
--  * saugoma tik dabartinė nuotrauka; pakeitus ar pašalinus ankstesnė ištrinama;
--  * žurnale rašoma, kas ir kada pakeitė, bet ne pati nuotrauka.
-- Atskira lentelė, o ne crew stulpelis: crew stulpelius tikrina bazės serveris (deze.version).

create table public.crew_photos (
  crew_id text primary key references public.crew(id) on delete cascade,
  version integer not null default 1,
  -- null: nuotrauka pašalinta; versija lieka, kad pasenęs langas neperrašytų naujesnės
  data bytea
);

-- p_known: kurią versiją langas jau turi, kad ta pati nuotrauka nebūtų siunčiama iš naujo. Versija 0 – nuotraukos dar nebuvo.
create function public.crew_photo(p_id text, p_known integer) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; f public.crew_photos;
begin
  select * into c from public.crew where id = p_id;
  perform private.need(private.my_level(c.team_id, 'kom') >= 1, 'denied');
  select * into f from public.crew_photos where crew_id = p_id;
  return jsonb_build_object('version', coalesce(f.version, 0), 'has', f.data is not null,
    'data', case when f.version is distinct from p_known then translate(encode(f.data, 'base64'), E'\n', '') end);
end $$;

-- p_data: JPG base64 tekstu; null – pašalinti
create function public.save_crew_photo(p_id text, p_version integer, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew; f bytea; was public.crew_photos;
begin
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  select * into was from public.crew_photos where crew_id = p_id;
  perform private.need(coalesce(was.version, 0) = p_version, 'conflict');
  if p_data is null then
    if was.data is null then return; end if;
  else
    perform private.need(length(p_data) <= 1500000, 'big_photo');
    begin f := decode(p_data, 'base64'); exception when others then raise exception 'bad_photo'; end;
    perform private.need(length(f) <= 1048576, 'big_photo');
    -- Langas visada siunčia apkarpytą JPG; tipas tikrinamas pagal turinį
    perform private.need(length(f) > 100 and encode(substring(f from 1 for 3), 'hex') = 'ffd8ff', 'bad_photo');
  end if;
  insert into public.crew_photos (crew_id, data) values (p_id, f)
    on conflict (crew_id) do update set version = crew_photos.version + 1, data = excluded.data;
  insert into public.crew_log (crew_id, by_name, action, detail) values (p_id, private.name_of(auth.uid()), 'edited', jsonb_build_object('photo', f is not null));
end $$;

alter table public.crew_photos enable row level security;
revoke all on public.crew_photos from anon, authenticated;
revoke execute on function public.crew_photo(text, integer), public.save_crew_photo(text, integer, text) from public, anon, authenticated;
grant execute on function public.crew_photo(text, integer), public.save_crew_photo(text, integer, text) to authenticated;
