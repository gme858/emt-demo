-- Gyvesnis nario langas: socialinių tinklų nuorodos prie kontaktų, paties įkeliama nuotrauka, baigti mokymai.
-- Paleidžiama vieną kartą po 20270818000000_kandidato_langas.sql, prieš įkeliant langus. Seni langai su nauja baze veikia kaip anksčiau.
--
-- Taisyklės:
--  * facebook, linkedin, instagram saugomi kortelėje kaip kiti kontaktai ir matomi tiems patiems: pačiam nariui ir galintiems keisti Personalą;
--  * tinka ir visa nuoroda, ir vien vardas tinkle; saugoma tik to tinklo https nuoroda, todėl kitur ji nenuves;
--  * savo nuotrauką narys įkelia ir keičia pats, kol neišduotas pažymėjimas; vėliau ją keičia tik Personalas, nes ji spausdinama ant pažymėjimo.

create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;

/* ---------- socialiniai tinklai ---------- */
-- Iš nuorodos ar vardo padaro vienodą to tinklo nuorodą; jau sutvarkytos nepakeičia
create function private.social(net text, v text) returns text language plpgsql immutable set search_path = '' as $$
declare x text := regexp_replace(trim(v), '^https?://', '', 'i'); host text := '^([a-z0-9-]+\.)?' || net || '\.com/'; full_link boolean := x ~* host;
begin
  perform private.need(full_link or x !~ '/', 'bad_social');
  x := regexp_replace(x, host, '', 'i');
  if not (net = 'facebook' and x ~ '^profile\.php\?id=[0-9]+') then x := regexp_replace(x, '[?#].*$', ''); else x := substring(x from '^profile\.php\?id=[0-9]+'); end if;
  x := regexp_replace(regexp_replace(x, '/+$', ''), '^@', '');
  if net = 'linkedin' and not full_link then x := 'in/' || x; end if;
  perform private.need(x ~ '^[^][:space:]/<>"''&\\@:]+(/[^][:space:]/<>"''&\\@:]+){0,3}$' and (net <> 'linkedin' or x ~ '^(in|pub)/.') and (net <> 'instagram' or x !~ '/'), 'bad_social');
  return 'https://www.' || net || '.com/' || x;
end $$;
do $$ begin
  perform pg_temp.patch('private.clean_card(jsonb)', $a$'langs', 'licence_no',$a$, $a$'langs', 'facebook', 'linkedin', 'instagram', 'licence_no',$a$);
  perform pg_temp.patch('private.clean_card(jsonb)', $a$    r := r || jsonb_build_object(k, v);$a$, $a$    if k in ('facebook', 'linkedin', 'instagram') then v := private.social(k, v); end if;
    r := r || jsonb_build_object(k, v);$a$);
  perform pg_temp.patch('private.own_fields()', $a$'langs', 'kin1_name'$a$, $a$'langs', 'facebook', 'linkedin', 'instagram', 'kin1_name'$a$);
end $$;

/* ---------- nuotrauka ---------- */
-- Bendra Personalui ir pačiam nariui; teisę patikrina kviečianti funkcija
create function private.put_photo(p_id text, p_version integer, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare f bytea; was public.crew_photos;
begin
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
create or replace function public.save_crew_photo(p_id text, p_version integer, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.put_photo(p_id, p_version, p_data);
end $$;
-- p_known – kurią versiją langas jau turi; mine – ar narys gali ją pakeisti pats
create function public.my_photo(p_known integer) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew := private.me_crew(); f public.crew_photos;
begin
  if c.id is null then return null; end if;
  select * into f from public.crew_photos where crew_id = c.id;
  return jsonb_build_object('version', coalesce(f.version, 0), 'has', f.data is not null, 'mine', not exists (select 1 from public.crew_badges where crew_id = c.id),
    'data', case when f.version is distinct from p_known then translate(encode(f.data, 'base64'), E'\n', '') end);
end $$;
create function public.save_my_photo(p_version integer, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.crew;
begin
  -- Ta pati eilutė užrakinama ir išduodant pažymėjimą
  select * into c from public.crew where id = (private.me_crew()).id for update;
  perform private.need(c.id is not null, 'denied');
  perform private.need(not exists (select 1 from public.crew_badges where crew_id = c.id), 'photo_locked');
  perform private.put_photo(c.id, p_version, p_data);
end $$;

/* ---------- baigti mokymai ---------- */
-- list – kiekvienas baigtas kursas vieną kartą, naujausi viršuje; hours – visų baigtų mokymų valandos
create function public.my_results() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew := private.me_crew();
begin
  if c.id is null or not private.module_on(c.team_id, 'mok') then return null; end if;
  return jsonb_build_object('today', private.today(),
    'hours', (select coalesce(sum(p.hours), 0) from public.training_passes p where p.team_id = c.team_id and (p.crew_id = c.id or p.user_id = c.user_id)),
    'list', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'open', x.state = 'open', 'hours', l.hours, 'at', (l.at at time zone 'Europe/Vilnius')::date, 'until', private.training_end(l)) order by l.at desc, x.title), '[]')
      from public.trainings x cross join lateral private.training_last(x.id, c.user_id, c.id) l where x.team_id = c.team_id and l.id is not null),
    'programs', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'title', g.title, 'n', private.program_done(g.id, c.user_id, c.id), 'all', q.n) order by g.title), '[]')
      from public.training_programs g cross join lateral (select count(*) n from public.training_program_items i join public.trainings x on x.id = i.training_id where i.program_id = g.id and x.state = 'open') q
      where g.team_id = c.team_id and g.state = 'open' and q.n > 0 and private.training_fit(g.team_id, g.who, c.user_id, c.id)));
end $$;

revoke execute on function private.social(text, text), private.put_photo(text, integer, text) from public, anon, authenticated;
revoke execute on function public.my_photo(integer), public.save_my_photo(integer, text), public.my_results() from public, anon;
grant execute on function public.my_photo(integer), public.save_my_photo(integer, text), public.my_results() to authenticated;
