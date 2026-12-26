-- Nario pažymėjimas: numeris, išdavimas, galiojimas; narys savo pažymėjimą mato prisijungęs.
-- Paleidžiama vieną kartą po 20270202000000_nario_failai.sql.
--
-- Taisyklės:
--  * pažymėjimą turi tik nariai (crew); kandidatas nario kortelės neturi, todėl ir pažymėjimo negauna;
--  * mato matantys nario kortelę („kom“ 1 lygis), išduoda galintys keisti (2), su paskyra susieja ir grąžinimo adresą keičia modulio administratorius (3);
--    susieta paskyra laikoma to nario ir misijose (private.mission_member), todėl ją keisti gali tik administratorius;
--  * narys mato tik savo pažymėjimą, tik kol yra komandoje ir tik išduotą;
--  * numeris nariui suteikiamas vieną kartą; išdavus iš naujo keičiasi tik datos.
-- Atskiros lentelės, o ne crew stulpeliai: crew stulpelius tikrina bazės serveris (deze.version).

create table public.badge_setup (
  team_id text primary key references public.teams(id),
  version integer not null default 1,
  prefix text not null check (prefix <> ''),
  -- logotipo failas lib/<logo>-en.svg; visi pažymėjimo užrašai angliški
  logo text not null check (logo ~ '^[a-z0-9-]+$'),
  text text not null,
  -- kam grąžinti radus (abiejose kortelėse) ir kur skambinti nelaimės atveju (tik misijos rolės kortelėje)
  contact text not null default '' check (length(contact) <= 160),
  emergency text not null default '' check (length(emergency) <= 80)
);
insert into public.badge_setup (team_id, prefix, logo, text)
  select id, 'LEMT', 'lemt', 'The holder of this card is a member of the Lithuanian Emergency Medical Team.' from public.teams where id = 'lt-emt';

create table public.crew_badges (
  crew_id text primary key references public.crew(id) on delete cascade,
  team_id text not null references public.badge_setup(team_id),
  no integer not null,
  version integer not null default 1,
  issued date not null,
  valid_until date not null check (valid_until > issued),
  unique (team_id, no)
);

-- Pažymėjimo turinys be nuotraukos; teisių netikrina
create function private.badge(c public.crew) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('name', c.name, 'role', c.role, 'logo', s.logo, 'text', s.text, 'contact', s.contact,
    'version', coalesce(b.version, 0), 'code', case when b.no is not null then s.prefix || '-' || lpad(b.no::text, greatest(3, length(b.no::text)), '0') end,
    'issued', b.issued, 'until', b.valid_until, 'valid', c.active and coalesce(b.valid_until >= private.today(), false))
  from public.badge_setup s left join public.crew_badges b on b.crew_id = c.id where s.team_id = c.team_id
$$;

create function public.crew_badge(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; r jsonb; l smallint;
begin
  select * into c from public.crew where id = p_id;
  l := private.my_level(c.team_id, 'kom');
  perform private.need(l >= 1, 'denied');
  r := private.badge(c);
  if r is null or l < 3 then return r; end if;
  -- Paskyros: susieta su šiuo nariu ir laisvos (be kandidatų, kurių atranka dar vyksta)
  return r || jsonb_build_object('account', c.user_id, 'accounts',
    coalesce((select jsonb_agg(jsonb_build_object('id', p.user_id, 'name', private.name_of(p.user_id), 'username', m.username) order by private.name_of(p.user_id))
      from public.team_people p join public.members m using (user_id)
      where p.team_id = c.team_id and (p.user_id = c.user_id or (p.active
        and not exists (select 1 from public.crew x where x.user_id = p.user_id)
        and not exists (select 1 from public.candidates k where k.user_id = p.user_id and k.status <> 'member')))), '[]'));
end $$;

create function public.issue_badge(p_id text, p_version integer, p_until date) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew; b public.crew_badges; t date := private.today();
begin
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  -- Eilutė užrakinama, kad du nariai negautų to paties numerio
  perform 1 from public.badge_setup where team_id = c.team_id for update;
  perform private.need(found and c.active, 'bad_request');
  select * into b from public.crew_badges where crew_id = p_id;
  perform private.need(coalesce(b.version, 0) = p_version, 'conflict');
  perform private.need(exists (select 1 from public.crew_photos where crew_id = p_id and data is not null), 'badge_photo');
  perform private.need(p_until > t and p_until <= t + interval '10 years', 'badge_date');
  insert into public.crew_badges (crew_id, team_id, no, issued, valid_until)
    values (p_id, c.team_id, coalesce((select max(no) from public.crew_badges where team_id = c.team_id), 0) + 1, t, p_until)
    on conflict (crew_id) do update set version = crew_badges.version + 1, issued = excluded.issued, valid_until = excluded.valid_until;
  insert into public.crew_log (crew_id, by_name, action, detail) values (p_id, private.name_of(auth.uid()), 'edited', jsonb_build_object('badge', p_until));
end $$;

-- Bendri kortelių nustatymai; iš jų piešiamos misijos rolių kortelės, kuriose asmens duomenų nėra. null – komanda kortelių neturi
create function public.badge_cards(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'kom') >= 1, 'denied');
  return (select jsonb_build_object('version', version, 'logo', logo, 'contact', contact, 'emergency', emergency) from public.badge_setup where team_id = p_team);
end $$;
create function public.save_badge_contact(p_team text, p_version integer, p_contact text, p_emergency text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'kom') >= 3, 'denied');
  perform private.need(length(trim(p_contact)) <= 160 and trim(p_contact) !~ '(\n[^\n]*){3}'
    and length(trim(p_emergency)) <= 80 and trim(p_emergency) !~ '(\n[^\n]*){2}', 'badge_contact');
  update public.badge_setup set contact = trim(p_contact), emergency = trim(p_emergency), version = version + 1 where team_id = p_team and version = p_version;
  perform private.need(found, 'conflict');
end $$;

-- p_user null – atsieti. p_from: ką langas matė, kad pasenęs langas neperrašytų kito žmogaus pakeitimo
create function public.link_crew_account(p_id text, p_from uuid, p_user uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 3, 'denied');
  perform private.need(c.user_id is not distinct from p_from, 'conflict');
  if p_user is not distinct from p_from then return; end if;
  perform private.need(p_user is null or exists (select 1 from public.team_people where team_id = c.team_id and user_id = p_user and active), 'bad_request');
  perform private.need(p_user is null or (not exists (select 1 from public.crew where user_id = p_user)
    and not exists (select 1 from public.candidates where user_id = p_user and status <> 'member')), 'account_taken');
  update public.crew set user_id = p_user where id = p_id;
  insert into public.crew_log (crew_id, by_name, action, detail) values (p_id, private.name_of(auth.uid()), 'edited', jsonb_build_object('account', p_user is not null));
end $$;

-- Paties nario pažymėjimas; null – prisijungęs žmogus nėra narys. p_photo: ar kartu siųsti nuotrauką
create function public.my_badge(p_photo boolean) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; r jsonb;
begin
  select * into c from public.crew where user_id = auth.uid() and active and team_id in (select private.my_teams());
  if c.id is null then return null; end if;
  r := private.badge(c);
  if r is null or r ->> 'code' is null or not p_photo then return r; end if;
  return r || jsonb_build_object('photo', (select translate(encode(data, 'base64'), E'\n', '') from public.crew_photos where crew_id = c.id));
end $$;

alter table public.badge_setup enable row level security;
alter table public.crew_badges enable row level security;
revoke all on public.badge_setup, public.crew_badges from anon, authenticated;
revoke execute on function private.badge(public.crew) from public, anon, authenticated;
revoke execute on function public.crew_badge(text), public.issue_badge(text, integer, date), public.badge_cards(text), public.save_badge_contact(text, integer, text, text), public.link_crew_account(text, uuid, uuid), public.my_badge(boolean) from public, anon, authenticated;
grant execute on function public.crew_badge(text), public.issue_badge(text, integer, date), public.badge_cards(text), public.save_badge_contact(text, integer, text, text), public.link_crew_account(text, uuid, uuid), public.my_badge(boolean) to authenticated;
