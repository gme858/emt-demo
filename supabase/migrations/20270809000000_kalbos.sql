-- Kalbos: aplinkos (komandos) ir kiekvieno žmogaus.
-- Paleidžiama vieną kartą po 20270808000000_gimimai_mirtys_skysciai.sql.
--
-- Taisyklės:
--  * aplinkos kalba (teams.lang) nurodoma kuriant aplinką; vėliau ją keičia komandos sistemos administratorius arba platformos administratorius;
--  * kiekvienas gali pasirinkti savo kalbą (user_look.lang), ji galioja visuose jo įrenginiuose. Tuščia – kaip aplinkoje;
--  * verčiami tik langų užrašai. Vertimai yra kode (kalbos/), bazė žino tik kalbos trumpinį.

-- Nauja kalba pridedama čia ir kalba.js
create function private.need_lang(p_lang text) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(coalesce(p_lang in ('lt', 'en', 'de'), false), 'bad_request');
end $$;

alter table public.user_look alter column theme set default 'light', add column lang text;

create function public.save_lang(p_lang text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.gate(), 'denied');
  if p_lang is not null then perform private.need_lang(p_lang); end if;
  insert into public.user_look (user_id, lang) values (auth.uid(), p_lang) on conflict (user_id) do update set lang = excluded.lang;
end $$;
-- Įrašoma pagal vardus, nes lentelėje atsirado daugiau stulpelių
create or replace function public.save_theme(p_theme text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need(private.gate(), 'denied');
  perform private.need(coalesce(p_theme in ('light', 'dark', 'auto'), false), 'bad_request');
  insert into public.user_look (user_id, theme) values (auth.uid(), p_theme) on conflict (user_id) do update set theme = excluded.theme;
end $$;

create function public.save_team_lang(p_team text, p_lang text) returns void language plpgsql security definer set search_path = '' as $$
declare was text;
begin
  perform private.need(private.is_sys(p_team) or private.is_platform(), 'denied');
  perform private.need_lang(p_lang);
  select lang into was from public.teams where id = p_team for update;
  perform private.need(found, 'not_found');
  -- Užšaldytos aplinkos duomenis, kaip ir jos pavadinimą, keičia tik platformos administratorius
  perform private.need(private.env_state(p_team) = 'active' or private.is_platform(), 'team_frozen');
  if was = p_lang then return; end if;
  update public.teams set lang = p_lang where id = p_team;
  perform private.log(p_team, auth.uid(), null, 'lang', null, jsonb_build_object('from', was, 'to', p_lang));
end $$;

-- Aplinka sukuriama iškart su kalba. Ankstesnė env_create lieka: ją kviečia prieš atnaujinimą atidaryti langai
create function public.env_create(p_name text, p_short text, p_contract date, p_keep integer, p_org jsonb, p_lang text) returns text language plpgsql security definer set search_path = '' as $$
declare t text;
begin
  perform private.need_platform();
  perform private.need_lang(p_lang);
  t := public.env_create(p_name, p_short, p_contract, p_keep, p_org);
  update public.teams set lang = p_lang where id = t;
  return t;
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.my_access()', $a$'org', m.org,$a$, $a$'org', m.org, 'lang', (select k.lang from public.user_look k where k.user_id = m.user_id),$a$);
  perform pg_temp.patch('public.env_list()', $a$'name', t.name,$a$, $a$'name', t.name, 'lang', t.lang,$a$);
end $do$;

revoke execute on function public.save_lang(text), public.save_team_lang(text, text), public.env_create(text, text, date, integer, jsonb, text) from public, anon, authenticated;
grant execute on function public.save_lang(text), public.save_team_lang(text, text), public.env_create(text, text, date, integer, jsonb, text) to authenticated;
