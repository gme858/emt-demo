-- Išvaizda: komandos logotipas bei spalvos ir kiekvieno žmogaus tema (šviesi, tamsi).
-- Paleidžiama vieną kartą po 20270708000000_misijos_uzdarymas.sql.
--
-- Taisyklės:
--  * komandos išvaizdą keičia tik sistemos administratorius, mato visi jos žmonės;
--  * be įrašo galioja neutrali išvaizda, todėl naujai komandai nieko pildyti nereikia;
--  * temą kiekvienas keičia tik sau, ji galioja visuose jo įrenginiuose;
--  * logotipas – tik PNG: naršyklė kitus formatus prieš siųsdama perpiešia.

create table public.team_look (
  team_id text primary key references public.teams(id) on delete cascade,
  brand text check (brand ~ '^#[0-9a-f]{6}$'),
  bar text check (bar ~ '^#[0-9a-f]{6}$'),
  -- base64; „iVBORw0KGgo“ – PNG failo pradžia
  logo text check (logo ~ '^iVBORw0KGgo[A-Za-z0-9+/]+=*$' and length(logo) <= 400000),
  plate boolean not null default true,
  version integer not null default 1
);
create table public.user_look (
  user_id uuid primary key references public.members(user_id) on delete cascade,
  theme text not null check (theme in ('light', 'dark', 'auto'))
);
alter table public.team_look enable row level security;
alter table public.user_look enable row level security;
revoke all on public.team_look, public.user_look from anon, authenticated;

-- p_known – naršyklės turima versija: jei ji naujausia, logotipas iš naujo nesiunčiamas
create function public.my_look(p_team text, p_known integer default null) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(p_team in (select private.my_teams()), 'denied');
  return jsonb_build_object(
    'theme', (select theme from public.user_look where user_id = auth.uid()),
    'look', (select case when version = p_known then jsonb_build_object('same', true) else jsonb_build_object('brand', brand, 'bar', bar, 'logo', logo, 'plate', plate, 'version', version) end from public.team_look where team_id = p_team));
end $$;

create function public.save_theme(p_theme text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.gate(), 'denied');
  perform private.need(coalesce(p_theme in ('light', 'dark', 'auto'), false), 'bad_request');
  insert into public.user_look values (auth.uid(), p_theme) on conflict (user_id) do update set theme = excluded.theme;
end $$;

-- p: { brand, bar, plate, logo }; tuščia spalva ar logotipas – neutralūs. Be rakto „logo“ logotipas nekeičiamas
create function public.save_look(p_team text, p_version integer, p jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare o public.team_look; n public.team_look; what text[];
begin
  perform private.need(private.is_sys(p_team), 'denied');
  perform pg_advisory_xact_lock(860, hashtext(p_team));
  select * into o from public.team_look where team_id = p_team;
  perform private.need(coalesce(o.version, 0) = coalesce(p_version, 0), 'conflict');
  n := o;
  n.team_id := p_team; n.brand := lower(p ->> 'brand'); n.bar := lower(p ->> 'bar'); n.plate := coalesce((p ->> 'plate')::boolean, true); n.version := coalesce(o.version, 0) + 1;
  if p ? 'logo' then n.logo := p ->> 'logo'; end if;
  what := array_remove(array[
    case when (n.brand, n.bar) is distinct from (o.brand, o.bar) then 'colors' end,
    case when (n.logo, n.plate) is distinct from (o.logo, coalesce(o.plate, true)) then 'logo' end], null);
  if cardinality(what) > 0 then
    begin
      insert into public.team_look select n.* on conflict (team_id) do update set brand = excluded.brand, bar = excluded.bar, logo = excluded.logo, plate = excluded.plate, version = excluded.version;
    exception when check_violation then raise exception 'bad_look';
    end;
    perform private.log(p_team, auth.uid(), auth.uid(), 'look', null, jsonb_build_object('parts', what));
  end if;
  return public.my_look(p_team);
end $$;

revoke execute on function public.my_look(text, integer), public.save_theme(text), public.save_look(text, integer, jsonb) from public, anon, authenticated;
grant execute on function public.my_look(text, integer), public.save_theme(text), public.save_look(text, integer, jsonb) to authenticated;
