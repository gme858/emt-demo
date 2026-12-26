-- Bendri dokumentai: visai komandai skirti dokumentai (SOP, tvarkos, formos) ir prašymas su jais susipažinti iki termino.
-- Paleidžiama vieną kartą po 20270714000000_isvykos.sql. Funkciją „saugykla“ reikia įdiegti iš naujo: ji šifruoja ir šiuos failus.
--
-- Taisyklės:
--  * skaito visa komanda (private.lib_people): nariai, kurių paskyra susieta su kortele, ir žmonės, turintys bet kokią teisę. Kandidatai – ne;
--  * teisė „bib“: 2 kelia dokumentus ir prašo susipažinti, 3 dar mato, kas susipažino, ir primena. 1 nenaudojama, nes skaito visi;
--  * susipažįstama su konkrečia versija. lib_docs.must_no – nuo kurios versijos prašoma: nauja versija jį pakelia tik keliančiajam pasirinkus,
--    todėl dėl rašybos klaidos pataisymo visų iš naujo neprašoma;
--  * „Susipažinau“ priimama tik atidarius naujausią versiją; tai patikrina duomenų bazė, bet ne tai, ar žmogus ją perskaitė;
--  * atsiradusiam jau po prašymo duodama bent 14 dienų, kad naujokas iškart nevėluotų;
--  * niekas netrinama: dokumentas išimamas ir gali būti grąžintas, ankstesnės versijos ir kas su jomis susipažino lieka.
-- Laiškų ir SMS sistema nesiunčia: primenama pradžios lange ir „Mano darbuose“.

insert into public.modules values ('bib', 9);
insert into public.module_switches (id, under, sort) values ('bib', '{bib}', 12);
alter table public.rights add constraint bib_ne_mato check (module <> 'bib' or level >= 2);

create table public.lib_docs (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  version integer not null default 1,
  title text not null check (title <> '' and length(title) <= 200),
  kind text not null check (kind in ('sop', 'tvarka', 'instrukcija', 'forma', 'aktas', 'kita')),
  note text not null default '' check (length(note) <= 1000),
  must_no integer,
  due date,
  asked_at timestamptz,
  active boolean not null default true,
  check ((must_no is null) = (due is null) and (must_no is null) = (asked_at is null))
);
create index lib_docs_team on public.lib_docs (team_id);
create table public.lib_files (
  doc_id text not null references public.lib_docs(id),
  no integer not null,
  team_id text not null references public.teams(id),
  -- kaip versiją vadina pati komanda, pvz., V3
  label text not null default '' check (length(label) <= 40),
  changes text not null default '' check (length(changes) <= 1000),
  name text not null,
  type text not null,
  size integer not null,
  data bytea not null check (coalesce(private.sealed_kind(data) in ('p', 'j', 'n', 'z'), false)),
  at timestamptz not null default now(),
  by_name text not null,
  primary key (doc_id, no)
);
create index lib_files_team on public.lib_files (team_id);
-- Vardas saugomas tekstu, kad įrašas liktų ir ištrynus paskyrą
create table public.lib_reads (
  doc_id text not null,
  no integer not null,
  user_id uuid not null,
  team_id text not null references public.teams(id),
  name text not null,
  opened_at timestamptz not null default now(),
  read_at timestamptz,
  primary key (doc_id, no, user_id),
  foreign key (doc_id, no) references public.lib_files(doc_id, no)
);
create index lib_reads_team on public.lib_reads (team_id);
create index lib_reads_user on public.lib_reads (user_id);
alter table public.lib_docs enable row level security;
alter table public.lib_files enable row level security;
alter table public.lib_reads enable row level security;
revoke all on public.lib_docs, public.lib_files, public.lib_reads from anon, authenticated;

-- ============ Kas skaito ============
-- since – kada žmogus atsirado komandoje: paskyra arba, tapus nariu iš kandidato, nario kortelė
create function private.lib_people(t text) returns table (user_id uuid, name text, role text, org text, crew_id text, since timestamptz) language sql stable security definer set search_path = '' as $$
  select p.user_id, coalesce(c.name, private.name_of(p.user_id)), c.role, m.org, c.id, greatest(p.created_at, (select min(l.at) from public.crew_log l where l.crew_id = c.id and l.action = 'created'))
  from public.team_people p join public.members m on m.user_id = p.user_id left join public.crew c on c.user_id = p.user_id and c.team_id = t and c.active
  where p.team_id = t and p.active and (c.id is not null or p.sys
    or exists (select 1 from public.rights r where r.team_id = t and r.user_id = p.user_id)
    or exists (select 1 from public.item_rights i where i.team_id = t and i.user_id = p.user_id and i.level > 0))
$$;
create function private.lib_in(t text) returns boolean language sql stable security definer set search_path = '' as $$
  select t in (select private.my_teams()) and private.module_on(t, 'bib') and exists (select 1 from private.lib_people(t) where user_id = auth.uid())
$$;
create function private.lib_due(d public.lib_docs, since timestamptz) returns date language sql stable set search_path = '' as $$
  select case when since > d.asked_at then greatest(d.due, (since at time zone 'Europe/Vilnius')::date + 14) else d.due end
$$;
-- Kada žmogus susipažino su prašoma arba naujesne versija
create function private.lib_done(d public.lib_docs, u uuid) returns timestamptz language sql stable security definer set search_path = '' as $$
  select min(read_at) from public.lib_reads where doc_id = d.id and user_id = u and no >= d.must_no
$$;
create function private.lib_last(p_doc text) returns integer language sql stable security definer set search_path = '' as $$ select max(no) from public.lib_files where doc_id = p_doc $$;
create function private.lib_log(d public.lib_docs, act text, x jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  insert into public.action_log (team_id, by_user, by_name, module, action, detail)
  values (d.team_id, auth.uid(), private.name_of(auth.uid()), 'bib', act, jsonb_strip_nulls(jsonb_build_object('doc', d.id, 'title', d.title) || x))
$$;
-- Dokumentas keitimui: užrakinamas, patikrinama teisė ir ar jo niekas ką tik nepakeitė
create function private.lib_edit(p_doc text, p_version integer, p_level integer default 2) returns public.lib_docs language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs;
begin
  select * into d from public.lib_docs where id = p_doc for update;
  perform private.need(d.id is not null and private.my_level(d.team_id, 'bib') >= p_level, 'denied');
  perform private.need(p_version is null or d.version = p_version, 'conflict');
  return d;
end $$;

-- ============ Sąrašas ============
create function public.lib_state(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare lv integer := private.my_level(p_team, 'bib'); me timestamptz;
begin
  perform private.need(private.lib_in(p_team), 'denied');
  select since into me from private.lib_people(p_team) where user_id = auth.uid();
  return jsonb_build_object('level', lv, 'today', private.today(),
    'people', case when lv >= 2 then (select count(*) from private.lib_people(p_team)) end,
    'no_account', case when lv >= 2 then (select count(*) from public.crew where team_id = p_team and active and user_id is null) end,
    'docs', (select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'version', d.version, 'title', d.title, 'kind', d.kind, 'note', d.note, 'active', d.active,
        'ask', d.must_no is not null, 'must', d.must_no, 'team_due', d.due, 'due', private.lib_due(d, me), 'done', private.lib_done(d, auth.uid()),
        'opened', exists (select 1 from public.lib_reads r where r.doc_id = d.id and r.no = private.lib_last(d.id) and r.user_id = auth.uid()),
        'read', case when lv >= 2 and d.must_no is not null then (select count(*) from private.lib_people(p_team) p where private.lib_done(d, p.user_id) is not null) end,
        'late', case when lv >= 2 and d.must_no is not null then (select count(*) from private.lib_people(p_team) p where private.lib_done(d, p.user_id) is null and private.lib_due(d, p.since) < private.today()) end,
        'files', (select jsonb_agg(jsonb_build_object('no', f.no, 'label', f.label, 'changes', f.changes, 'name', f.name, 'type', f.type, 'size', f.size, 'at', f.at, 'by', f.by_name) order by f.no desc) from public.lib_files f where f.doc_id = d.id)
      ) order by d.title, d.id), '[]') from public.lib_docs d where d.team_id = p_team and (d.active or lv >= 2)));
end $$;

-- ============ Kėlimas ir keitimas ============
create function private.lib_store(d public.lib_docs, p jsonb, p_name text, p_data text) returns integer language plpgsql security definer set search_path = '' as $$
declare b bytea; mime text; n integer := coalesce(private.lib_last(d.id), 0) + 1; f text := left(trim(coalesce(p_name, '')), 200);
begin
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880 + 37, 'big_file');
  mime := private.file_type(b, f);
  perform private.need(mime is not null, 'bad_file');
  insert into public.lib_files (doc_id, no, team_id, label, changes, name, type, size, data, by_name)
    values (d.id, n, d.team_id, left(trim(coalesce(p ->> 'label', '')), 40), left(trim(coalesce(p ->> 'changes', '')), 1000), f, mime, length(b) - 37, b, private.name_of(auth.uid()));
  return n;
end $$;
-- Terminas negali būti jau praėjęs, nes visi iškart vėluotų
create function private.lib_date(x text) returns date language plpgsql stable set search_path = '' as $$
declare d date;
begin
  begin d := x::date; exception when others then raise exception 'lib_due'; end;
  perform private.need(d >= private.today() and d < private.today() + 1100, 'lib_due');
  return d;
end $$;

-- p: title, kind, note, label, ask, due
create function public.lib_add(p_team text, p jsonb, p_name text, p_data text) returns text language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs; ask boolean := coalesce((p ->> 'ask')::boolean, false);
begin
  perform private.need(private.my_level(p_team, 'bib') >= 2, 'denied');
  perform private.need(trim(coalesce(p ->> 'title', '')) <> '', 'need_title');
  insert into public.lib_docs (team_id, title, kind, note, must_no, due, asked_at)
    values (p_team, left(trim(p ->> 'title'), 200), p ->> 'kind', left(trim(coalesce(p ->> 'note', '')), 1000), case when ask then 1 end, case when ask then private.lib_date(p ->> 'due') end, case when ask then now() end) returning * into d;
  perform private.lib_store(d, p, p_name, p_data);
  perform private.lib_log(d, 'lib_new', jsonb_build_object('due', d.due));
  return d.id;
end $$;
-- p: label, changes, ask – ar visų prašyti susipažinti (iš naujo), due
create function public.lib_new_version(p_doc text, p_version integer, p jsonb, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs := private.lib_edit(p_doc, p_version); n integer; ask boolean := coalesce((p ->> 'ask')::boolean, false);
begin
  perform private.need(d.active, 'conflict');
  n := private.lib_store(d, p, p_name, p_data);
  update public.lib_docs set version = version + 1, must_no = case when ask then n else must_no end, due = case when ask then private.lib_date(p ->> 'due') else due end, asked_at = case when ask then now() else asked_at end
    where id = d.id returning * into d;
  perform private.lib_log(d, 'lib_version', jsonb_build_object('no', n, 'due', case when ask then d.due end));
end $$;
-- p: title, kind, note, ask, due. Pradėjus prašyti, prašoma susipažinti su naujausia versija
create function public.lib_save(p_doc text, p_version integer, p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs := private.lib_edit(p_doc, p_version); o public.lib_docs := d; ask boolean := coalesce((p ->> 'ask')::boolean, false);
begin
  perform private.need(trim(coalesce(p ->> 'title', '')) <> '', 'need_title');
  update public.lib_docs set version = version + 1, title = left(trim(p ->> 'title'), 200), kind = p ->> 'kind', note = left(trim(coalesce(p ->> 'note', '')), 1000),
      must_no = case when ask then coalesce(must_no, private.lib_last(id)) end, asked_at = case when ask then coalesce(asked_at, now()) end,
      due = case when ask then case when p ->> 'due' = due::text then due else private.lib_date(p ->> 'due') end end
    where id = d.id returning * into d;
  perform private.lib_log(d, 'lib_edit');
  if o.due is distinct from d.due then perform private.lib_log(d, case when d.due is null then 'lib_ask_off' else 'lib_ask' end, jsonb_build_object('due', d.due)); end if;
end $$;
create function public.lib_active(p_doc text, p_version integer, p_on boolean) returns void language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs := private.lib_edit(p_doc, p_version);
begin
  if d.active = p_on then return; end if;
  update public.lib_docs set active = p_on, version = version + 1 where id = d.id;
  perform private.lib_log(d, case when p_on then 'lib_back' else 'lib_gone' end);
end $$;

-- ============ Skaitymas ============
create function public.lib_file(p_doc text, p_no integer) returns jsonb language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs; r jsonb;
begin
  select * into d from public.lib_docs where id = p_doc;
  perform private.need(d.id is not null and private.lib_in(d.team_id) and (d.active or private.my_level(d.team_id, 'bib') >= 2), 'denied');
  select jsonb_build_object('name', name, 'type', type, 'data', private.b64(data)) into r from public.lib_files where doc_id = p_doc and no = p_no;
  perform private.need(r is not null, 'no_file');
  -- Užšaldytoje aplinkoje nieko įrašyti negalima, bet skaityti galima
  begin
    insert into public.lib_reads (doc_id, no, user_id, team_id, name) values (p_doc, p_no, auth.uid(), d.team_id, private.name_of(auth.uid())) on conflict do nothing;
  exception when raise_exception then if sqlerrm <> 'team_frozen' then raise; end if;
  end;
  return r;
end $$;
create function public.lib_read(p_doc text, p_no integer) returns void language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs;
begin
  select * into d from public.lib_docs where id = p_doc for share;
  perform private.need(d.id is not null and d.active and private.lib_in(d.team_id), 'denied');
  -- Kol žmogus skaitė, galėjo atsirasti nauja versija
  perform private.need(d.must_no is not null and p_no = private.lib_last(p_doc), 'conflict');
  if exists (select 1 from public.lib_reads where doc_id = p_doc and no = p_no and user_id = auth.uid() and read_at is not null) then return; end if;
  update public.lib_reads set read_at = now() where doc_id = p_doc and no = p_no and user_id = auth.uid();
  perform private.need(found, 'lib_open_first');
  perform private.lib_log(d, 'lib_read', jsonb_build_object('no', p_no));
end $$;

-- ============ Ataskaita ir priminimas ============
-- El. paštas atiduodamas tik galinčiam keisti Personalą: kitur kontaktus mato tik jis
create function public.lib_report(p_doc text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare d public.lib_docs; mail boolean;
begin
  select * into d from public.lib_docs where id = p_doc;
  perform private.need(d.id is not null and private.my_level(d.team_id, 'bib') = 3, 'denied');
  mail := private.my_level(d.team_id, 'kom') >= 2;
  return jsonb_build_object('mail', mail,
    'reminded', (select jsonb_build_object('at', at, 'by', by_name, 'n', detail -> 'n') from public.action_log where team_id = d.team_id and module = 'bib' and action = 'lib_remind' and detail ->> 'doc' = d.id order by id desc limit 1),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object('name', q.name, 'role', q.role, 'org', q.org, 'at', q.done, 'due', q.due, 'opened', q.opened, 'account', q.account, 'late', q.done is null and q.account and q.due < private.today(),
          'email', case when mail then (select nullif(k.data ->> 'email', '') from public.crew_cards k where k.crew_id = q.crew_id) end) order by q.name), '[]')
      from (select p.name, p.role, p.org, p.crew_id, private.lib_done(d, p.user_id) done, private.lib_due(d, p.since) due, true account,
              exists (select 1 from public.lib_reads r where r.doc_id = d.id and r.user_id = p.user_id and r.no >= d.must_no) opened from private.lib_people(d.team_id) p
            union all select c.name, c.role, '', c.id, null, null, false, false from public.crew c where c.team_id = d.team_id and c.active and c.user_id is null) q));
end $$;
-- Pats priminimas siunčiamas administratoriaus paštu; čia lieka tik įrašas, kada ir keliems priminta
create function public.lib_remind(p_doc text, p_n integer) returns void language plpgsql security definer set search_path = '' as $$
declare d public.lib_docs := private.lib_edit(p_doc, null, 3);
begin
  perform private.need(d.must_no is not null and d.active and p_n between 1 and 10000, 'bad_request');
  perform private.lib_log(d, 'lib_remind', jsonb_build_object('n', p_n));
end $$;

-- „Mano darbai“ ir pradžios langas: su kuo dar nesusipažinta. soon – liko 7 dienos ar mažiau
create function private.work_reads(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title, 'due', q.due, 'late', q.due < private.today(), 'soon', q.due < private.today() + 8) order by q.due, q.title), '[]')
  from (select d.id, d.title, private.lib_due(d, p.since) due from private.lib_people(p_team) p join public.lib_docs d on d.team_id = p_team and d.active and d.must_no is not null
        where p.user_id = auth.uid() and private.module_on(p_team, 'bib') and private.lib_done(d, p.user_id) is null) q
$$;

-- ============ Esamų funkcijų papildymas ============
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ begin
  perform pg_temp.patch('public.my_work(text)', $a$'tasks', private.work_tasks(p_team)$a$, $a$'tasks', private.work_tasks(p_team), 'reads', nullif(private.work_reads(p_team), '[]')$a$);
  -- lib: ar žmogus skaito bendrus dokumentus; teisės „bib“ tam nereikia
  perform pg_temp.patch('public.my_access()', $a$'levels', $a$, $a$'lib', private.lib_in(t.id), 'levels', $a$);
  perform pg_temp.patch('public.module_state(text)', $a$when 'inv' then$a$, $a$when 'bib' then (select count(*) from public.lib_docs where team_id = p_team and active)
        when 'inv' then$a$);
  -- Nauja lentelė su užšaldymo užraktu, jei aplinkų migracija jau paleista
  if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if;
end $do$;

-- Esami sistemos administratoriai gauna ir šio modulio administravimą, kad kas nors galėtų įkelti pirmą dokumentą
insert into public.rights (team_id, user_id, module, level) select team_id, user_id, 'bib', 3 from public.team_people where sys and active;

revoke execute on function private.lib_people(text), private.lib_in(text), private.lib_due(public.lib_docs, timestamptz), private.lib_done(public.lib_docs, uuid), private.lib_last(text), private.lib_log(public.lib_docs, text, jsonb),
  private.lib_edit(text, integer, integer), private.lib_store(public.lib_docs, jsonb, text, text), private.lib_date(text), private.work_reads(text),
  public.lib_state(text), public.lib_add(text, jsonb, text, text), public.lib_new_version(text, integer, jsonb, text, text), public.lib_save(text, integer, jsonb), public.lib_active(text, integer, boolean),
  public.lib_file(text, integer), public.lib_read(text, integer), public.lib_report(text), public.lib_remind(text, integer) from public, anon, authenticated;
grant execute on function public.lib_state(text), public.lib_add(text, jsonb, text, text), public.lib_new_version(text, integer, jsonb, text, text), public.lib_save(text, integer, jsonb), public.lib_active(text, integer, boolean),
  public.lib_file(text, integer), public.lib_read(text, integer), public.lib_report(text), public.lib_remind(text, integer) to authenticated;
