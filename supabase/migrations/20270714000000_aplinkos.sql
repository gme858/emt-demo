-- Kitų komandų aplinkos: kūrimas, laikina pagalba, užšaldymas, archyvas ir visų vartotojų išjungimas.
-- Paleidžiama vieną kartą po 20270709000000_aktyvios_misijos.sql. Nuo 20270710 ir 20270712 migracijų nepriklauso, tinka bet kuri tvarka.
--
-- Taisyklės:
--  * platformos administratorius (platform_admins) – lygis virš komandų. Jis tvarko aplinkas, bet jų turinio nemato;
--    jis įrašomas tik SQL komanda, per puslapį juo tapti negalima;
--  * padėti kitai komandai galima tik su priežastimi ir 24 val.: tada tvarkomos jos paskyros ir teisės, matomas veiksmų žurnalas.
--    Pacientai, misijos ir dokumentai lieka uždaryti, nes private.is_sys ir private.my_teams padedančiajam neatsako „taip“;
--  * kiekvienas padedančiojo veiksmas žurnale pažymimas ir apie jį pranešama tos komandos administratoriams, jie gali pagalbą nutraukti;
--  * užšaldytos ir archyvuotos aplinkos duomenys tik skaitomi. Tai saugo trigeris frozen_lock ant kiekvienos lentelės su komandos duomenimis;
--  * niekas netrinama. Suėjus saugojimo terminui sistema tik primena;
--  * išjungiant visus, platformos administratoriai praleidžiami, o atšaukus įjungiami tik tie, kuriuos išjungė šis veiksmas.
--
-- NAUJA LENTELĖ su komandos duomenimis: migracijos pabaigoje kviesti „select private.lock_teams();“ (žr. README „Aplinkos“).

create table public.platform_admins (user_id uuid primary key references public.members(user_id) on delete cascade, at timestamptz not null default now());

-- Be eilutės aplinka veikia įprastai ir sutarties duomenų neturi
create table public.team_envs (
  team_id text primary key references public.teams(id),
  state text not null default 'active' check (state in ('active', 'frozen', 'archived')),
  state_at timestamptz,
  state_by text not null default '',
  contract_until date,
  -- kiek mėnesių po sutarties pabaigos saugomi asmens duomenys
  keep_months smallint check (keep_months between 0 and 600),
  -- organizacijos kortelė: rekvizitai, vadovas, atstovas. Laukų sąrašas yra aplinkos.js, bazėje tikrinama tik forma
  org jsonb not null default '{}'
);
create table public.team_help (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  -- be nuorodos į members: ištrynus paskyrą įrašas lieka
  user_id uuid not null,
  by_name text not null,
  reason text not null,
  started_at timestamptz not null default now(),
  until timestamptz not null default now() + interval '24 hours',
  ended_at timestamptz,
  ended_by text
);
create index team_help_active on public.team_help (user_id, team_id) where ended_at is null;
create index team_help_team on public.team_help (team_id);
create table public.team_bulk (
  id bigint generated always as identity primary key,
  team_id text not null references public.teams(id),
  users uuid[] not null,
  keep_admins boolean not null,
  at timestamptz not null default now(),
  by_name text not null,
  undone_at timestamptz
);
create index team_bulk_team on public.team_bulk (team_id);
alter table public.platform_admins enable row level security;
alter table public.team_envs enable row level security;
alter table public.team_help enable row level security;
alter table public.team_bulk enable row level security;
revoke all on public.platform_admins, public.team_envs, public.team_help, public.team_bulk from anon, authenticated;

-- ============ Kas ką gali ============
create function private.is_platform() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.platform_admins where user_id = auth.uid()) and private.gate()
$$;
create function private.helper(t text, u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_help h join public.platform_admins p using (user_id) where h.team_id = t and h.user_id = u and h.ended_at is null and h.until > now())
$$;
create function private.helping(t text) returns boolean language sql stable security definer set search_path = '' as $$ select private.helper(t, auth.uid()) and private.gate() $$;
-- Kas tvarko komandos paskyras ir teises: jos sistemos administratorius arba laikinai padedantis
create function private.runs(t text) returns boolean language sql stable security definer set search_path = '' as $$ select private.is_sys(t) or private.helping(t) $$;
create function private.env_state(t text) returns text language sql stable security definer set search_path = '' as $$ select coalesce((select state from public.team_envs where team_id = t), 'active') $$;

-- ============ Esamų funkcijų papildymas ============
-- Keičiama tik nurodyta vieta. Jei jos nėra arba jų ne tiek, migracija sustoja.
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;

do $do$ begin
  perform pg_temp.patch('private.strong(uuid)', 'select exists (select 1 from public.team_people where user_id = u and active and sys)', 'select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.platform_admins where user_id = u)');
  -- Padedančiojo veiksmas pažymimas, nesvarbu, kurią funkciją jis kviestų, ir apie jį pranešama
  perform pg_temp.patch('private.log(text, uuid, uuid, text, text, jsonb, text)', 'act, m, d) returning id into n;', $a$act, m, case when private.helper(t, who) then d || '{"help": true}' else d end) returning id into n;
  if private.helper(t, who) or act in ('help_start', 'help_end', 'env_state', 'bulk_off', 'bulk_on') then
    insert into public.notices (user_id, log_id) select user_id, n from public.team_people where team_id = t and sys and active and user_id is distinct from who;
  end if;$a$);
  perform pg_temp.patch('private.admin_teams()', 'private.my_teams() t where private.is_admin(t)', $a$private.my_teams() t where private.is_admin(t)
  union select h.team_id from public.team_help h where h.user_id = auth.uid() and h.ended_at is null and private.helping(h.team_id)$a$);
  perform pg_temp.patch('public.am_sys(text)', 'private.is_sys(p_team)', 'private.runs(p_team)');
  perform pg_temp.patch('public.audit_list(text, text, text, date, date, jsonb)', 'private.is_sys(p_team)', 'private.runs(p_team)');
  perform pg_temp.patch('public.set_active(text, uuid, boolean)', 'private.is_sys(p_team)', 'private.runs(p_team)');
  perform pg_temp.patch('public.set_sys(text, uuid, boolean)', 'private.is_sys(p_team)', 'private.runs(p_team)');
  -- Žmogaus vardas komandos neturi, todėl užšaldymą tikrina pati funkcija
  perform pg_temp.patch('public.set_person(text, uuid, text, text)', $a$private.is_sys(p_team), 'denied');$a$, $a$private.runs(p_team), 'denied');
  perform private.need(private.env_state(p_team) = 'active', 'team_frozen');$a$);
  perform pg_temp.patch('public.set_right(text, uuid, text, integer)', 'private.can_grant(p_team, p_module)', 'private.can_grant(p_team, p_module) or private.helping(p_team)');
  perform pg_temp.patch('public.set_right(text, uuid, text, integer)', 'private.is_sys(p_team)', 'private.runs(p_team)');
  -- Nežinomo vardo bandymas prisijungti komandos neturi: kai komandų kelios, jo adresą mato tik platformos administratorius
  perform pg_temp.patch('private.audit_rows(text, text, text, date, date, jsonb, integer)', $a$(l.team_id is null and l.action = 'login_failed')$a$,
    $a$(l.team_id is null and l.action = 'login_failed' and (private.is_platform() or (select count(*) from public.teams) = 1))$a$);
  perform pg_temp.patch('public.my_access()', $a$'org', m.org,$a$, $a$'org', m.org, 'platform', private.is_platform(),
    'helping', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'lang', t.lang, 'state', private.env_state(t.id), 'help', h.id, 'until', h.until, 'reason', h.reason) order by h.id)
      from public.team_help h join public.teams t on t.id = h.team_id where h.user_id = m.user_id and h.ended_at is null and h.until > now() and private.helping(t.id)), '[]'),$a$);
  perform pg_temp.patch('public.my_access()', $a$'lang', t.lang, 'sys'$a$, $a$'lang', t.lang, 'state', private.env_state(t.id), 'sys'$a$);
end $do$;
create policy "padedantis mato teises" on public.rights for select to authenticated using (private.helping(team_id));

-- ============ Užšaldymas ============
create function private.frozen_lock() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb; t text; m text; whole boolean := tg_table_name in ('team_people', 'rights');
begin
  -- Kol neužšaldyta nė viena aplinka, trigeris nieko neieško
  if exists (select 1 from public.team_envs where state <> 'active') and coalesce(current_setting('lemtis.env', true), '') <> 'on'
     -- Gilesnis lygis – pačios duomenų bazės pakeitimai. Paskyros su teisėmis saugomos ir nuo jų, kad jos nebūtų ištrintos
     and (whole or pg_trigger_depth() = 1) then
    r := to_jsonb(case when tg_op = 'INSERT' then new else old end);
    t := r ->> 'team_id';
    if t is null then
      m := case when tg_table_name = 'missions' then r ->> 'id' else r ->> 'mission_id' end;
      if m is null and r ? 'doc_id' then r := r || jsonb_build_object('folder_id', (select folder_id from public.mission_docs where id = r ->> 'doc_id')); end if;
      if m is null and r ? 'folder_id' then m := (select mission_id from public.mission_folders where id = r ->> 'folder_id'); end if;
      if m is null and r ? 'item_id' then m := (select mission_id from public.trip_items where id = r ->> 'item_id'); end if;
      t := coalesce((select team_id from public.module_items where id = coalesce(m, r ->> 'project_id')),
        (select team_id from public.crew where id = r ->> 'crew_id'), (select team_id from public.candidates where id = r ->> 'candidate_id'),
        (select team_id from public.inv_boxes where id = r ->> 'box_id'), (select team_id from public.inv_ships where id = r ->> 'ship_id'));
    end if;
    -- Vienam žmogui prieigą išjungti galima ir užšaldžius: tai tik sumažina, kas ką mato
    if tg_table_name = 'team_people' and tg_op = 'UPDATE' then
      if to_jsonb(new) - 'active' = r - 'active' and not (to_jsonb(new) ->> 'active')::boolean then return new; end if;
    end if;
    if private.env_state(t) <> 'active' then raise exception 'team_frozen'; end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

-- Uždeda užraktą visoms lentelėms, kurios turi nuorodą į komandą. Kviečiama ir užšaldant, todėl vėliau atsiradusi lentelė taip pat užrakinama.
-- Grąžina lenteles, kurių komandos nustatyti nemoka: jos turi būti tik bendri sąrašai
create function private.lock_teams() returns text[] language plpgsql security definer set search_path = '' as $$
declare x record; left_out text[] := '{}';
begin
  for x in select c.oid, c.relname::text as n,
      c.relname = 'missions' or exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
        and a.attname in ('team_id', 'mission_id', 'doc_id', 'folder_id', 'item_id', 'project_id', 'crew_id', 'candidate_id', 'box_id', 'ship_id')) as known,
      exists (select 1 from pg_catalog.pg_trigger g where g.tgrelid = c.oid and g.tgname = 'frozen_lock') as has
    from pg_catalog.pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
      -- Žurnalai pildomi ir užšaldžius; home_layouts – paties žmogaus lango išdėstymas; kitos – šios migracijos ir paskyrų lentelės
      and c.relname !~ '_log$' and c.relname not in ('history', 'notices', 'members', 'home_layouts', 'platform_admins', 'team_envs', 'team_help', 'team_bulk')
  loop
    if not x.known then left_out := left_out || x.n;
    elsif not x.has then execute format('create trigger frozen_lock before insert or update or delete on public.%I for each row execute function private.frozen_lock()', x.n); end if;
  end loop;
  return left_out;
end $$;
select private.lock_teams();

-- Užšaldytos aplinkos misijos serveriui neperduodamos
create function private.box_frozen() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (tg_op = 'INSERT' or new.want is not null or new.state is distinct from old.state and new.state = 'misijoje') and private.env_state(new.team_id) <> 'active' then raise exception 'team_frozen'; end if;
  return new;
end $$;
do $do$ begin
  if to_regclass('deze.boxes') is not null then create trigger frozen_lock before insert or update of state, want on deze.boxes for each row execute function private.box_frozen(); end if;
end $do$;
create function private.at_base(t text) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare r boolean;
begin
  if to_regclass('deze.boxes') is null then return false; end if;
  execute 'select exists (select 1 from deze.boxes where team_id = $1 and state = ''misijoje'')' into r using t;
  return r;
end $$;

-- ============ Pagalba kitai komandai ============
create function private.need_platform(p_code boolean default true) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_platform(), 'denied');
  perform private.need(not p_code or private.fresh_code(), 'fresh_code');
end $$;

create function private.help_open(p_team text, p_reason text) returns bigint language plpgsql security definer set search_path = '' as $$
declare n bigint; u timestamptz;
begin
  insert into public.team_help (team_id, user_id, by_name, reason) values (p_team, auth.uid(), private.name_of(auth.uid()), p_reason) returning id, until into n, u;
  perform private.log(p_team, auth.uid(), null, 'help_start', null, jsonb_build_object('reason', p_reason, 'until', u));
  return n;
end $$;
create function public.help_start(p_team text, p_reason text) returns bigint language plpgsql security definer set search_path = '' as $$
declare r text := trim(coalesce(p_reason, ''));
begin
  perform private.need_platform();
  perform private.need(length(r) between 5 and 300, 'bad_reason');
  perform pg_advisory_xact_lock(858);
  perform private.need(exists (select 1 from public.teams where id = p_team), 'not_found');
  perform private.need(not exists (select 1 from public.team_people where team_id = p_team and user_id = auth.uid()), 'own_team');
  perform private.need(not private.helper(p_team, auth.uid()), 'exists');
  return private.help_open(p_team, r);
end $$;
-- Baigia pats padedantis arba nutraukia tos komandos sistemos administratorius
create function public.help_end(p_id bigint) returns void language plpgsql security definer set search_path = '' as $$
declare h public.team_help; n bigint;
begin
  select * into h from public.team_help where id = p_id for update;
  perform private.need(h.id is not null and (h.user_id = auth.uid() or private.is_sys(h.team_id)), 'denied');
  if h.ended_at is not null or h.until <= now() then return; end if;
  n := private.log(h.team_id, auth.uid(), h.user_id, 'help_end', null, '{}', h.by_name);
  update public.team_help set ended_at = now(), ended_by = private.name_of(auth.uid()) where id = p_id;
  if h.user_id <> auth.uid() then insert into public.notices (user_id, log_id) select user_id, n from public.members where user_id = h.user_id; end if;
end $$;
-- Kas dabar padeda šiai komandai: jos sistemos administratoriams
create function public.team_helpers(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.is_sys(p_team), 'denied');
  return coalesce((select jsonb_agg(jsonb_build_object('id', h.id, 'name', h.by_name, 'reason', h.reason, 'until', h.until) order by h.id) from public.team_help h where h.team_id = p_team and private.helper(p_team, h.user_id) and h.ended_at is null and h.until > now()), '[]');
end $$;

-- ============ Aplinkos ============
-- Tik skaičiai ir sutarties duomenys, jokio turinio
create function public.env_list() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need_platform(false);
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'created', t.created_at, 'state', private.env_state(t.id), 'state_at', e.state_at, 'state_by', coalesce(e.state_by, ''),
      'org', coalesce(e.org, '{}'), 'contract', e.contract_until, 'keep', e.keep_months, 'keep_until', private.keep_until(e), 'due', coalesce(private.keep_until(e) <= private.today(), false),
      'people', (select count(*) from public.team_people p where p.team_id = t.id and p.active), 'off', (select count(*) from public.team_people p where p.team_id = t.id and not p.active),
      'admins', (select count(*) from public.team_people p where p.team_id = t.id and p.active and p.sys),
      'member', exists (select 1 from public.team_people p where p.team_id = t.id and p.user_id = auth.uid()), 'at_base', private.at_base(t.id),
      'help', (select jsonb_agg(jsonb_build_object('id', h.id, 'name', h.by_name, 'until', h.until, 'mine', h.user_id = auth.uid()) order by h.id) from public.team_help h where h.team_id = t.id and h.ended_at is null and h.until > now() and private.helper(t.id, h.user_id)),
      'bulk', (select jsonb_build_object('id', b.id, 'n', cardinality(b.users), 'at', b.at, 'by', b.by_name) from public.team_bulk b where b.team_id = t.id and b.undone_at is null order by b.id desc limit 1)
    ) order by t.created_at) from public.teams t left join public.team_envs e on e.team_id = t.id), '[]');
end $$;
create function private.keep_until(e public.team_envs) returns date language sql stable set search_path = '' as $$ select (e.contract_until + make_interval(months => e.keep_months))::date $$;

-- Kiek aplinkų laukia sprendimo dėl asmens duomenų: rodoma „Mano darbuose“
create function public.env_due() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'until', private.keep_until(e)) order by private.keep_until(e)), '[]')
  from public.team_envs e join public.teams t on t.id = e.team_id where private.is_platform() and private.keep_until(e) <= private.today()
$$;

create function private.env_name(p_team text, p_name text) returns text language plpgsql stable security definer set search_path = '' as $$
declare n text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  perform private.need(length(n) between 3 and 80, 'bad_env_name');
  perform private.need(not exists (select 1 from public.teams where lower(name) = lower(n) and id is distinct from p_team), 'env_taken');
  return n;
end $$;

-- Tuščios reikšmės nesaugomos
create function private.env_org(p jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
begin
  perform private.need(jsonb_typeof(coalesce(p, '{}')) = 'object' and not exists (select 1 from jsonb_each(coalesce(p, '{}')) where key !~ '^[a-z_]{1,30}$' or jsonb_typeof(value) <> 'string' or length(value #>> '{}') > 300)
    and (select count(*) from jsonb_object_keys(coalesce(p, '{}'))) <= 40, 'bad_request');
  return coalesce((select jsonb_object_agg(key, trim(value)) from jsonb_each_text(coalesce(p, '{}')) where trim(value) <> ''), '{}');
end $$;

-- Sukuria aplinką su pradiniais nustatymais ir iškart atidaro 24 val. pagalbą joje, kad būtų galima pakviesti pirmąjį administratorių
create function public.env_create(p_name text, p_short text, p_contract date, p_keep integer, p_org jsonb default '{}') returns text language plpgsql security definer set search_path = '' as $$
declare n text; s text := upper(trim(coalesce(p_short, ''))); t text;
begin
  perform private.need_platform();
  perform pg_advisory_xact_lock(860);
  n := private.env_name(null, p_name);
  perform private.need(s ~ '^[A-Z][A-Z0-9]{1,7}$', 'bad_short');
  perform private.need(p_keep is null or p_keep between 0 and 600, 'bad_keep');
  insert into public.teams (name) values (n) returning id into t;
  insert into public.team_envs (team_id, contract_until, keep_months, org) values (t, p_contract, p_keep, private.env_org(p_org));
  insert into public.selection_setup values (t, private.first_selection());
  insert into public.folder_templates values (t, replace(private.first_folders(), '{short}', s)::jsonb);
  insert into public.team_comp (team_id, comp) values (t, '{"roles": {"vadovas": 1, "pavaduotojas": 1, "med_vadovas": 1, "log_vadovas": 1, "rysiai": 1, "saugumas": 1, "gydytojas": 3, "slaugytojas": 6, "paramedikas": 3, "logistas": 2, "wash": 2, "med_logistas": 2}, "extra": []}');
  insert into public.badge_setup (team_id, prefix, logo, text) values (t, s, 'emt', 'The holder of this card is a member of ' || n || '.');
  insert into public.inv_setup (team_id, data) values (t, jsonb_build_object('owners', jsonb_build_array(s), 'warn', 90));
  perform private.log(t, auth.uid(), null, 'env_new', null, jsonb_build_object('name', n));
  perform private.help_open(t, 'Naujos aplinkos paruošimas');
  return t;
end $$;

create function public.env_save(p_team text, p_name text, p_contract date, p_keep integer, p_org jsonb default '{}') returns void language plpgsql security definer set search_path = '' as $$
declare n text; o record; g jsonb := private.env_org(p_org);
begin
  perform private.need_platform(false);
  perform pg_advisory_xact_lock(860);
  select t.name, e.contract_until, e.keep_months, coalesce(e.org, '{}') as org into o from public.teams t left join public.team_envs e on e.team_id = t.id where t.id = p_team;
  perform private.need(found, 'not_found');
  n := private.env_name(p_team, p_name);
  perform private.need(p_keep is null or p_keep between 0 and 600, 'bad_keep');
  if (o.name, o.contract_until, o.keep_months, o.org) is not distinct from (n, p_contract, p_keep::smallint, g) then return; end if;
  update public.teams set name = n where id = p_team;
  insert into public.team_envs (team_id, contract_until, keep_months, org) values (p_team, p_contract, p_keep, g)
    on conflict (team_id) do update set org = excluded.org, contract_until = excluded.contract_until, keep_months = excluded.keep_months;
  perform private.log(p_team, auth.uid(), null, 'env_edit', null, jsonb_build_object('name', n, 'contract', p_contract, 'keep', p_keep, 'org', o.org is distinct from g));
end $$;

create function public.env_set_state(p_team text, p_from text, p_to text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.need_platform();
  perform pg_advisory_xact_lock(860);
  perform private.need(exists (select 1 from public.teams where id = p_team), 'not_found');
  perform private.need(p_to in ('active', 'frozen', 'archived') and p_to is distinct from p_from, 'bad_request');
  perform private.need(private.env_state(p_team) = p_from, 'conflict');
  if p_to <> 'active' then
    perform private.need(not private.at_base(p_team), 'env_at_base');
    perform private.lock_teams();
  end if;
  -- Archyvuojant be sutarties pabaigos datos ja laikoma šiandiena, kad būtų nuo ko skaičiuoti saugojimą
  insert into public.team_envs (team_id, state, state_at, state_by, contract_until) values (p_team, p_to, now(), private.name_of(auth.uid()), case when p_to = 'archived' then private.today() end)
    on conflict (team_id) do update set state = excluded.state, state_at = excluded.state_at, state_by = excluded.state_by, contract_until = coalesce(public.team_envs.contract_until, excluded.contract_until);
  perform private.log(p_team, auth.uid(), null, 'env_state', null, jsonb_build_object('from', p_from, 'to', p_to));
end $$;

-- ============ Visų vartotojų išjungimas ============
create function public.bulk_off(p_team text, p_keep_admins boolean) returns integer language plpgsql security definer set search_path = '' as $$
declare w uuid[];
begin
  perform private.need_platform();
  perform private.need(p_keep_admins is not null, 'bad_request');
  perform pg_advisory_xact_lock(858);
  perform set_config('lemtis.env', 'on', true);
  with x as (update public.team_people p set active = false where team_id = p_team and active and not (p_keep_admins and sys)
      and not exists (select 1 from public.platform_admins a where a.user_id = p.user_id) returning user_id)
    select coalesce(array_agg(user_id), '{}') into w from x;
  perform set_config('lemtis.env', '', true);
  perform private.need(cardinality(w) > 0, 'nobody');
  insert into public.team_bulk (team_id, users, keep_admins, by_name) values (p_team, w, p_keep_admins, private.name_of(auth.uid()));
  perform private.bulk_log(p_team, w, false);
  return cardinality(w);
end $$;
create function private.bulk_log(t text, w uuid[], p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.log(t, auth.uid(), null, case when p_on then 'bulk_on' else 'bulk_off' end, null, jsonb_build_object('n', cardinality(w)));
  -- Kiekvieno žmogaus įrašas atskirai, be pranešimų
  insert into public.audit_log (team_id, by_user, by_name, target, target_name, action, detail)
    select t, auth.uid(), private.name_of(auth.uid()), u, private.name_of(u), 'active', jsonb_build_object('to', p_on, 'bulk', true) from unnest(w) u;
end $$;
create function public.bulk_undo(p_id bigint) returns integer language plpgsql security definer set search_path = '' as $$
declare b public.team_bulk; w uuid[];
begin
  perform private.need_platform();
  perform pg_advisory_xact_lock(858);
  select * into b from public.team_bulk where id = p_id for update;
  perform private.need(b.id is not null and b.undone_at is null, 'conflict');
  perform set_config('lemtis.env', 'on', true);
  with x as (update public.team_people set active = true where team_id = b.team_id and user_id = any (b.users) and not active returning user_id)
    select coalesce(array_agg(user_id), '{}') into w from x;
  perform set_config('lemtis.env', '', true);
  update public.team_bulk set undone_at = now() where id = p_id;
  perform private.bulk_log(b.team_id, w, true);
  return cardinality(w);
end $$;

-- ============ Naujos aplinkos pradiniai nustatymai ============
create function private.first_selection() returns jsonb language sql immutable set search_path = '' as $f$ select $json${"keep": false, "stages": [
  {"id": "prasymas", "name": "Prašymas gautas", "info": "Jūsų anketa gauta. Susisieksime dėl kitų žingsnių."},
  {"id": "dokumentai", "name": "Dokumentai", "info": "Pateikite žemiau išvardytus dokumentus. Kiekvieną patikrinsime ir parašysime, jei ką nors reikės pataisyti."},
  {"id": "pokalbis", "name": "Pokalbis", "info": "Pakviesime Jus į pokalbį gyvai arba nuotoliu."},
  {"id": "mokymai", "name": "Įvadiniai mokymai", "info": "24 val. įvadiniai mokymai. Apie datą ir vietą pranešime atskirai."},
  {"id": "anketa", "name": "Nario anketa", "info": "Reikės užpildyti pilną nario anketą."},
  {"id": "pratybos", "name": "Pilnos pratybos", "info": "Dalyvausite pilnose komandos pratybose."},
  {"id": "tvirtinimas", "name": "Tvirtinimas", "info": "Jūsų kandidatūra teikiama komandos vadovybei."}
], "docs": [
  {"id": "prasymas", "name": "Prašymas tapti komandos nariu", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": "Pasirašytas"},
  {"id": "pasas", "name": "Paso kopija", "stage": "dokumentai", "type": "file", "must": true, "dated": true, "medic": false, "kind": "pasas", "note": "Puslapis su nuotrauka"},
  {"id": "licencija", "name": "Medicinos licencijos numeris", "stage": "dokumentai", "type": "text", "must": true, "dated": false, "medic": true, "kind": "licencija", "note": ""},
  {"id": "vaikai", "name": "QR kodas darbui su vaikais", "stage": "dokumentai", "type": "file", "must": true, "dated": true, "medic": false, "kind": "vaikai", "note": ""},
  {"id": "cv", "name": "CV", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": "cv", "note": ""},
  {"id": "anglu", "name": "Anglų kalbos B1 ar aukštesnio lygio įrodymas", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": ""},
  {"id": "neteistumas", "name": "Neteistumo pažyma", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": ""},
  {"id": "patirtis", "name": "Darbo patirties pažyma", "stage": "dokumentai", "type": "file", "must": true, "dated": false, "medic": false, "kind": null, "note": "Išduoda darbdavys"},
  {"id": "vairuotojo", "name": "Vairuotojo pažymėjimas", "stage": "dokumentai", "type": "file", "must": false, "dated": true, "medic": false, "kind": "vairuotojo", "note": "Jei turite"}
]}$json$::jsonb $f$;
-- {short} – komandos trumpinys
create function private.first_folders() returns text language sql immutable set search_path = '' as $f$ select $json$[
 {"k":"pre","b":1,"n":"01 Pre-mission information"},
 {"k":"admin","b":1,"n":"02 Admin","s":[
  {"k":"cards","n":"Business cards"},
  {"k":"copies","n":"Copies of important documents","s":[{"k":"licences","b":0,"n":"Driving licences","x":true},{"k":"passports","b":0,"n":"Passports","x":true}]},
  {"k":"insurance","n":"Insurance"},
  {"k":"team","n":"General Team Information","e":["ANNEX68 Fact Sheet Module EMT1 {short}","Presentation of the team"]},
  {"k":"travel","n":"Travel arrangement"}]},
 {"k":"contacts","b":1,"n":"03 Contacts","s":[
  {"k":"contacts_ext","b":2,"n":"External contacts","e":["ANNEX54 External Contacts"]},
  {"k":"contacts_int","n":"Internal contacts","s":[{"k":"contacts_team","n":"Team member contacts"},{"k":"contacts_hq","n":"HQ contacts"}]}]},
 {"k":"logbook","b":2,"n":"04 Logbook","e":["ANNEX53 Mission Logbook"]},
 {"k":"reports","b":1,"n":"05 Reports","s":[
  {"k":"sitrep_emtcc","n":"SitRep to EMTCC or ERCC","e":["ANNEX16 MDS-SIM","ANNEX16 MDS-SIM Definitions"]},
  {"k":"sitrep_hq","n":"SitRep to HQ","e":["ANNEX13 Daily Reporting Form"]},
  {"k":"sitrep_lema","n":"SitRep from LEMA"},
  {"k":"sitrep_other","n":"SitRep from Others"}]},
 {"k":"coordination","b":2,"n":"06 Coordination","s":[{"k":"maps","n":"Maps"},{"k":"weather","n":"Weather information"}]},
 {"k":"media","b":1,"n":"07 Media","s":[{"k":"media_pack","n":"Media pack"},{"k":"media_plan","n":"Media plan"},{"k":"media_statements","n":"Media Statements"},{"k":"photos","b":2,"n":"Photos"},{"k":"videos","b":2,"n":"Videos"},{"k":"vip","n":"VIP visits"}]},
 {"k":"safety","b":1,"n":"08 Safety and Security","s":[
  {"k":"safety_plan","n":"Team Plan","e":["ANNEX4 Safety and Security Plan UNDAC"]},
  {"k":"safety_hq","n":"Info from HQ","e":["ANNEX6 Risk Assessment Template"]},
  {"k":"safety_other","n":"Info from Others"},
  {"k":"incidents","b":0,"n":"Incidents","e":["ANNEX7 {short} Incident Report Form"]}]},
 {"k":"meetings","b":2,"n":"09 Meetings","s":[{"k":"meetings_ext","n":"External Meetings","e":["ANNEX55 Meeting Agenda General"]},{"k":"meetings_int","n":"Internal Meetings","e":["ANNEX56 Meeting Agenda Team"]}]},
 {"k":"handover","b":1,"n":"10 Handover","e":["ANNEX37 Donation in Kind Form"]},
 {"k":"rdc","b":1,"n":"11 RDC","e":["ANNEX15 Emergency Medical Team Registration Form","ANNEX20 Emergency Medical Team Exit Form"]},
 {"k":"complaints_ethical","b":0,"n":"12 Complaints and Ethical","s":[
  {"k":"complaints","n":"Complaints","e":["ANNEX17 Complaint Record and Investigation Form","ANNEX18 Complaints Log"]},
  {"k":"ethical","n":"Ethical","e":["ANNEX66 Ethical Committee"]}]},
 {"k":"medical","b":1,"n":"13 Medical","e":["ANNEX23 Birth Certificate","ANNEX24 Certificate of Death","ANNEX26 Birth Register","ANNEX27 Death Register","ANNEX65 Instruction to patient for medication use"]},
 {"k":"pharmacy","b":2,"n":"14 Medical equipment and pharmacy","e":["ANNEX28 Regulated Drugs Register","ANNEX29 Vaccination Register","ANNEX35 Laboratory form","ANNEX34 Daily medicines Refrigerator Monitoring form","Priemonių sąrašas (Excel)"]},
 {"k":"logistics","b":2,"n":"15 Logistics","e":["ANNEX41 Vehicle Logbook","ANNEX40 Accident Report Form","ANNEX38 Loss and Damage Report","Priemonių sąrašas (Excel)"]},
 {"k":"wash","b":2,"n":"16 WASH","e":["ANNEX10 Water Quality Log","ANNEX44 Waste management log","ANNEX46 Vector Control Checklist"]},
 {"k":"finances","b":0,"n":"17 Finances","e":["ANNEX47 Procurement Journal","ANNEX49 Cash Policy","ANNEX49 Request for Procurement"]}
]$json$ $f$;

revoke execute on function private.is_platform(), private.helper(text, uuid), private.helping(text), private.runs(text), private.env_state(text), private.frozen_lock(), private.lock_teams(), private.box_frozen(), private.at_base(text),
  private.need_platform(boolean), private.help_open(text, text), private.keep_until(public.team_envs), private.env_name(text, text), private.env_org(jsonb), private.bulk_log(text, uuid[], boolean), private.first_selection(), private.first_folders(),
  public.help_start(text, text), public.help_end(bigint), public.team_helpers(text), public.env_list(), public.env_due(), public.env_create(text, text, date, integer, jsonb), public.env_save(text, text, date, integer, jsonb),
  public.env_set_state(text, text, text), public.bulk_off(text, boolean), public.bulk_undo(bigint) from public, anon, authenticated;
-- helping kviečia teisių lentelės taisyklė prisijungusio žmogaus vardu
grant execute on function private.helping(text), public.help_start(text, text), public.help_end(bigint), public.team_helpers(text), public.env_list(), public.env_due(), public.env_create(text, text, date, integer, jsonb),
  public.env_save(text, text, date, integer, jsonb), public.env_set_state(text, text, text), public.bulk_off(text, boolean), public.bulk_undo(bigint) to authenticated;
