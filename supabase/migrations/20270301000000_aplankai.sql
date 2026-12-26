-- Misijos dokumentų aplankai: kiekviena nauja misija gauna komandos aplankų struktūrą, o kiekvienas aplankas turi savo teises.
-- Paleidžiama vieną kartą po 20270202000000_nario_failai.sql. Nuo „Vykimo ir atvykimo“ dalies nepriklauso.
--
-- Taisyklės:
--  * lygiai: 0 – nemato, 1 – mato, 2 – papildo (įkelia, taiso ir šalina savo dokumentus), 3 – taiso visus, 4 – taiso ir šalina visus;
--  * kuriant misiją galima pasirinkti, kurių aplankų reikia, pridėti savų ir nustatyti jų teises; tai galima įsiminti kaip komandos struktūrą;
--  * numatytoji teisė (base) galioja visiems misijos nariams; atskiram žmogui galima duoti kitą, taip pat ir ne misijos nariui;
--  * poaplankis be savo nustatymo naudoja aukštesnio aplanko teises; arčiau esantis nustatymas svarbesnis;
--  * misijos narys – patvirtinęs dalyvavimą arba esantis pateiktoje ar patvirtintoje sudėtyje;
--  * galintys keisti misiją tvarko aplankus ir teises, jiems prieinama viskas; vien matantys misiją aplankų nemato;
--  * ištrintas dokumentas lieka ir gali būti grąžintas; nauja versija senosios nepakeičia, o pridedama šalia;
--  * narių dokumentų aplankai (strict) numatytai atviri tik galintiems keisti misiją, o failams atidaryti visada reikia kodo iš telefono;
--  * nario paso ir vairuotojo pažymėjimo kopijos rodomos iš Personalo, čia jos nekopijuojamos;
--  * viskas įrašoma į aplankų žurnalą, ne į misijos žurnalą.

-- list: [{k: pastovus raktas, n: pavadinimas, b: teisė visiems misijos nariams, e: laukiami dokumentai, x: griežtas aplankas, off: nesiūlomas, s: poaplankiai}]
create table public.folder_templates (team_id text primary key references public.teams(id), list jsonb not null);
insert into public.folder_templates values ('lt-emt', $json$[
 {"k":"pre","b":1,"n":"01 Pre-mission information"},
 {"k":"admin","b":1,"n":"02 Admin","s":[
  {"k":"cards","n":"Business cards"},
  {"k":"copies","n":"Copies of important documents","s":[{"k":"licences","b":0,"n":"Driving licences","x":true},{"k":"passports","b":0,"n":"Passports","x":true}]},
  {"k":"insurance","n":"Insurance"},
  {"k":"team","n":"General Team Information","e":["ANNEX68 Fact Sheet Module EMT1 LEMT","Prezentacija apie komandą"]},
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
  {"k":"incidents","b":0,"n":"Incidents","e":["ANNEX7 LEMT Incident Report Form"]}]},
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
 {"k":"finances","b":0,"n":"17 Finances","e":["ANNEX47 Procurement Journal","ANNEX49 GMPT kasos tvarka EMT","ANNEX49 Request for Procurement"]}
]$json$);

create table public.mission_folders (
  id text primary key default gen_random_uuid()::text,
  -- cascade reikalingas tik bazės serveriui, kuris misijos kopiją perrašo; aplankas su dokumentais neištrinamas
  mission_id text not null references public.missions(id) on delete cascade,
  parent_id text references public.mission_folders(id) on delete cascade,
  -- raktas, pagal kurį sistema randa aplanką ir jį pervadinus; komandos sukurtas aplankas rakto neturi
  key text,
  name text not null check (length(name) between 1 and 120),
  expected jsonb not null default '[]',
  -- null – kaip aukštesniame aplanke
  base smallint check (base between 0 and 4),
  -- asmens dokumentai: failams atidaryti būtinas kodas iš telefono
  strict boolean not null default false,
  sort integer not null,
  version integer not null default 1,
  active boolean not null default true,
  unique (mission_id, key),
  check (parent_id is not null or base is not null)
);
create index mission_folders_parent on public.mission_folders (parent_id);
create table public.folder_rights (
  folder_id text not null references public.mission_folders(id),
  user_id uuid not null references public.members(user_id) on delete cascade,
  -- null – atskira teisė panaikinta
  level smallint check (level between 0 and 4),
  primary key (folder_id, user_id)
);
create index folder_rights_user on public.folder_rights (user_id);
create table public.mission_docs (
  id text primary key default gen_random_uuid()::text,
  folder_id text not null references public.mission_folders(id),
  title text not null check (length(title) between 1 and 200),
  -- kuris iš laukiamų dokumentų (mission_folders.expected)
  slot text not null default '' check (length(slot) <= 200),
  version integer not null default 1,
  active boolean not null default true,
  by_user uuid,
  at timestamptz not null default now()
);
create index mission_docs_folder on public.mission_docs (folder_id);
create table public.mission_doc_files (
  doc_id text not null references public.mission_docs(id),
  no smallint not null,
  name text not null,
  type text not null,
  size integer not null,
  data bytea not null,
  at timestamptz not null default now(),
  by_name text not null,
  primary key (doc_id, no)
);
create table public.folder_log (
  id bigint generated always as identity primary key,
  mission_id text not null references public.missions(id),
  at timestamptz not null default now(),
  by_user uuid,
  by_name text not null,
  action text not null,
  detail jsonb not null default '{}'
);
create index folder_log_mission on public.folder_log (mission_id, id desc);
create trigger folder_log_locked before update or delete on public.folder_log for each row execute function private.log_locked();
create trigger folder_log_locked_all before truncate on public.folder_log for each statement execute function private.log_locked();

alter table public.folder_templates enable row level security;
alter table public.mission_folders enable row level security;
alter table public.folder_rights enable row level security;
alter table public.mission_docs enable row level security;
alter table public.mission_doc_files enable row level security;
alter table public.folder_log enable row level security;
revoke all on public.folder_templates, public.mission_folders, public.folder_rights, public.mission_docs, public.mission_doc_files, public.folder_log from anon, authenticated;
revoke update, delete, truncate on public.folder_log from service_role;

-- ============ Aplankų sukūrimas ============
create function private.make_folders(p_id text, p_parent text, p_list jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; n integer; i text;
begin
  for e, n in select v, o from jsonb_array_elements(p_list) with ordinality x(v, o) where v -> 'off' is null loop
    insert into public.mission_folders (mission_id, parent_id, key, name, expected, base, strict, sort) values (p_id, p_parent, e ->> 'k', e ->> 'n', coalesce(e -> 'e', '[]'), coalesce((e ->> 'b')::smallint, case when p_parent is null then 2 end), e ? 'x', n * 10) returning id into i;
    if e ? 's' then perform private.make_folders(p_id, i, e -> 's'); end if;
  end loop;
end $$;
create function private.mission_new_folders() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- create_mission_folders palieka kuriančiojo pasirinktą struktūrą
  perform private.make_folders(new.id, null, coalesce(nullif(current_setting('lemtis.folders', true), '')::jsonb, (select t.list from public.folder_templates t join public.module_items i on i.team_id = t.team_id where i.id = new.id), '[]'));
  return null;
end $$;
create trigger mission_folders_new after insert on public.missions for each row execute function private.mission_new_folders();
-- Kuriančiojo sąrašas sutikrinamas: raktai, laukiami dokumentai ir griežtumas imami tik iš komandos struktūros
create function private.clean_folders(p_known jsonb, p_list jsonb, p_depth integer default 1, p_strict boolean default false) returns jsonb language plpgsql immutable set search_path = '' as $$
declare e jsonb; k jsonb; o jsonb := '[]'; x boolean;
begin
  perform private.need(jsonb_typeof(p_list) = 'array', 'bad_request');
  perform private.need(p_depth <= 4 or p_list = '[]', 'too_deep');
  for e in select v from jsonb_array_elements(p_list) v loop
    perform private.need(length(trim(coalesce(e ->> 'n', ''))) between 1 and 120, 'need_name');
    perform private.need(coalesce(e ->> 'b', case when p_depth = 1 then 'x' else '0' end) ~ '^[0-4]$', 'bad_request');
    k := coalesce((select v from jsonb_array_elements(p_known) v where v ->> 'k' = e ->> 'k'), '{}');
    x := p_strict or k ? 'x';
    o := o || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('k', k -> 'k', 'n', trim(e ->> 'n'), 'b', (e ->> 'b')::integer, 'e', k -> 'e', 'x', case when x then true end, 'off', case when (e ->> 'off')::boolean then true end))
      || case when jsonb_array_length(coalesce(e -> 's', '[]')) > 0 then jsonb_build_object('s', private.clean_folders(p_known, e -> 's', p_depth + 1, x)) else '{}' end);
  end loop;
  return o;
end $$;
create function public.folder_template(p_team text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(private.my_level(p_team, 'mis') = 3, 'denied');
  return coalesce((select list from public.folder_templates where team_id = p_team), '[]');
end $$;
-- p_remember: šią struktūrą siūlyti ir kitoms misijoms
create function public.create_mission_folders(p_team text, p_kind text, p_name text, p_country text, p_place text, p_notified date, p_situation text, p_tz text, p_folders jsonb, p_remember boolean) returns text language plpgsql security definer set search_path = '' as $$
declare i text; l jsonb;
begin
  l := private.clean_folders((select coalesce(jsonb_agg(v), '[]') from jsonb_path_query(public.folder_template(p_team), 'strict $.** ? (@.type() == "object" && exists(@.k))') v), p_folders);
  perform private.need((select count(*) <= 200 and count(v ->> 'k') = count(distinct v ->> 'k') from jsonb_path_query(l, 'strict $.** ? (@.type() == "object")') v), 'too_long');
  perform set_config('lemtis.folders', l::text, true);
  i := public.create_mission(p_team, p_kind, p_name, p_country, p_place, p_notified, p_situation, p_tz);
  perform set_config('lemtis.folders', '', true);
  if p_remember then insert into public.folder_templates values (p_team, l) on conflict (team_id) do update set list = excluded.list; end if;
  return i;
end $$;
-- Jau esančios misijos
select private.make_folders(m.id, null, t.list) from public.missions m join public.module_items i on i.id = m.id join public.folder_templates t on t.team_id = i.team_id;

-- ============ Teisės ============
-- Kodas iš telefono privalomas ir galinčiam keisti bent vieną misiją (jis mato narių dokumentus), ir gavusiam teisę į griežtą aplanką
create or replace function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and (r.level = 3 or (r.module in ('atr', 'kom', 'mis') and r.level = 2) or r.module in ('svk', 'kvs')))
      or exists (select 1 from public.item_rights e join public.missions m on m.id = e.item_id where e.user_id = u and e.level >= 2)
      or exists (select 1 from public.folder_rights q join public.mission_folders f on f.id = q.folder_id where q.user_id = u and q.level > 0 and f.strict and f.active)
$$;
create function private.folder_code(p_folder text) returns void language plpgsql stable security definer set search_path = '' as $$
begin perform private.need(coalesce(auth.jwt() ->> 'aal', '') = 'aal2' or not exists (select 1 from public.mission_folders where id = p_folder and strict), 'need_code'); end $$;
create function private.mission_crew(p_id text) returns setof text language sql stable security definer set search_path = '' as $$
  select crew_id from public.team_picks where mission_id = p_id and state = 'confirmed'
  union
  select x ->> 'id' from public.team_sheets s, jsonb_array_elements(s.list) x where s.mission_id = p_id and s.status <> 'draft'
    and not exists (select 1 from public.team_picks p where p.mission_id = p_id and p.no = s.no and p.crew_id = x ->> 'id' and p.state in ('declined', 'out'))
$$;
create function private.mission_member(p_id text, p_user uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.crew c where c.user_id = p_user and c.active and c.id in (select private.mission_crew(p_id)))
$$;
create function private.folder_level(p_folder text) returns smallint language plpgsql stable security definer set search_path = '' as $$
declare f public.mission_folders; l smallint;
begin
  select * into f from public.mission_folders where id = p_folder and active;
  if f.id is null then return 0; end if;
  if private.item_level(f.mission_id) >= 2 then return 4; end if;
  if not exists (select 1 from public.module_items where id = f.mission_id and team_id in (select private.my_teams())) then return 0; end if;
  loop
    select level into l from public.folder_rights where folder_id = f.id and user_id = auth.uid();
    if l is not null then return l; end if;
    if f.base is not null then return case when private.mission_member(f.mission_id, auth.uid()) then f.base else 0 end; end if;
    select * into f from public.mission_folders where id = f.parent_id;
  end loop;
end $$;
create function private.folder_log(p_id text, act text, d jsonb) returns void language sql security definer set search_path = '' as $$
  insert into public.folder_log (mission_id, by_user, by_name, action, detail) values (p_id, auth.uid(), private.name_of(auth.uid()), act, d)
$$;
create function private.folder_manage(p_id text) returns void language plpgsql stable security definer set search_path = '' as $$
begin perform private.need(private.item_level(p_id) >= 2, 'denied'); end $$;

-- ============ Dokumentai, kuriuos į aplankus padeda pati sistema ============
-- Jie lieka savo vietoje, aplankas juos tik parodo. key – aplanko raktas, ref – kurį failą atidaryti
create function private.folder_auto(p_id text) returns table (key text, kind text, ref text, info jsonb) language sql stable security definer set search_path = '' as $$
  select 'copies', 'team', s.no::text, jsonb_build_object('no', s.no, 'type', s.file_type, 'by', s.recorded_by, 'on', s.approved_on) from public.team_sheets s where s.mission_id = p_id and s.file is not null
  union all
  -- misijos narių dokumentų kopijos iš Personalo; sveikatos dokumentų čia nėra
  select k.folder, 'crew', f.id::text, jsonb_build_object('name', c.name, 'type', f.type, 'at', f.at) from (values ('pasas', 'passports'), ('vairuotojo', 'licences')) k(kind, folder)
    join public.crew_files f on f.kind = k.kind join public.crew c on c.id = f.crew_id where c.id in (select private.mission_crew(p_id))
$$;
create function private.folder_auto_file(p_id text, p_kind text, p_ref text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.crew_files;
begin
  if p_kind = 'crew' then
    -- atidarymas įrašomas į nario žurnalą
    select * into f from public.crew_files where id::text = p_ref;
    return case when f.id is not null then private.crew_file_data(f) end;
  end if;
  return (select jsonb_build_object('name', s.file_name, 'type', s.file_type, 'data', translate(encode(s.file, 'base64'), E'\n', '')) from public.team_sheets s where s.mission_id = p_id and s.no::text = p_ref and s.file is not null);
end $$;

-- ============ Langas ============
-- Misijos, kurių aplankus žmogus mato
create function public.folder_missions() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', i.name, 'kind', m.kind, 'country', m.country, 'member', private.mission_member(m.id, auth.uid())) order by m.notified_on desc, m.created_at desc), '[]')
  from public.missions m join public.module_items i on i.id = m.id where i.team_id in (select private.my_teams())
    and (private.item_level(m.id) >= 2 or private.mission_member(m.id, auth.uid()) or exists (select 1 from public.folder_rights r join public.mission_folders f on f.id = r.folder_id where f.mission_id = m.id and r.user_id = auth.uid() and r.level > 0))
    and exists (select 1 from public.mission_folders f where f.mission_id = m.id and private.folder_level(f.id) > 0)
$$;
create function public.folder_state(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare m public.missions; t text; g boolean := private.item_level(p_id) >= 2; r jsonb;
begin
  select * into m from public.missions where id = p_id;
  select team_id into t from public.module_items where id = p_id;
  perform private.need(m.id is not null and t in (select private.my_teams()), 'mission_not_found');
  with recursive v as materialized (select f.*, private.folder_level(f.id) l from public.mission_folders f where f.mission_id = p_id and f.active),
  -- aplankas, kurio pats žmogus nemato, rodomas tik kaip kelias iki matomo poaplankio
  up as (select id, parent_id from v where l > 0 union select v.id, v.parent_id from v join up on up.parent_id = v.id)
  select jsonb_agg(jsonb_build_object('id', v.id, 'parent', v.parent_id, 'key', v.key, 'name', v.name, 'level', v.l, 'strict', v.strict, 'version', v.version, 'expected', case when v.l > 0 then v.expected else '[]' end,
      'docs', case when v.l = 0 then '[]' else coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'title', d.title, 'slot', d.slot, 'version', d.version, 'mine', d.by_user = auth.uid(),
          'files', (select jsonb_agg(jsonb_build_object('no', x.no, 'name', x.name, 'type', x.type, 'size', x.size, 'at', x.at, 'by', x.by_name) order by x.no desc) from public.mission_doc_files x where x.doc_id = d.id)) order by d.title, d.at)
        from public.mission_docs d where d.folder_id = v.id and d.active), '[]') end,
      'auto', case when v.l = 0 then '[]' else coalesce((select jsonb_agg(jsonb_build_object('kind', a.kind, 'ref', a.ref, 'info', a.info) order by a.kind, a.info ->> 'name', a.ref) from private.folder_auto(p_id) a where a.key = v.key), '[]') end)
      || case when g then jsonb_build_object('base', v.base, 'rights', coalesce((select jsonb_agg(jsonb_build_object('user', q.user_id, 'name', private.name_of(q.user_id), 'level', q.level) order by private.name_of(q.user_id)) from public.folder_rights q where q.folder_id = v.id and q.level is not null), '[]'),
        'gone', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'title', d.title, 'version', d.version) order by d.title) from public.mission_docs d where d.folder_id = v.id and not d.active), '[]')) else '{}' end order by v.sort, v.name)
    into r from v where v.id in (select id from up);
  perform private.need(g or r is not null or private.item_level(p_id) >= 1, 'mission_not_found');
  return jsonb_build_object('manage', g, 'mission', private.item_level(p_id), 'name', (select name from public.module_items where id = p_id), 'kind', m.kind, 'country', m.country, 'place', m.place, 'folders', coalesce(r, '[]'))
    || case when g then jsonb_build_object('people', (select coalesce(jsonb_agg(jsonb_build_object('id', p.user_id, 'name', private.name_of(p.user_id), 'member', private.mission_member(p_id, p.user_id)) order by private.name_of(p.user_id)), '[]') from public.team_people p where p.team_id = t and p.active),
      'log', (select coalesce(jsonb_agg(to_jsonb(x) - 'mission_id' - 'by_user' order by x.id desc), '[]') from (select * from public.folder_log where mission_id = p_id order by id desc limit 100) x)) else '{}' end;
end $$;

-- ============ Aplankai ============
create function public.folder_save(p_id text, p_folder text, p_parent text, p_version integer, p_name text, p_expected text[]) returns text language plpgsql security definer set search_path = '' as $$
declare f public.mission_folders; n text := trim(coalesce(p_name, '')); e text[]; i text; d integer := 0; q text := p_parent;
begin
  perform private.folder_manage(p_id);
  perform private.need(length(n) between 1 and 120, 'need_name');
  select coalesce(array_agg(trim(v) order by o), '{}') into e from unnest(p_expected) with ordinality x(v, o) where trim(v) <> '';
  perform private.need(cardinality(e) <= 40 and not exists (select 1 from unnest(e) v where length(v) > 200), 'too_long');
  if p_folder is null then
    -- Ne daugiau kaip keturi lygiai, kad telefone būtų patogu rasti
    while q is not null loop
      select * into f from public.mission_folders where id = q and mission_id = p_id and active;
      perform private.need(f.id is not null, 'conflict');
      d := d + 1; q := f.parent_id;
    end loop;
    perform private.need(d < 4, 'too_deep');
    perform private.need((select count(*) < 300 from public.mission_folders where mission_id = p_id), 'too_long');
    insert into public.mission_folders (mission_id, parent_id, name, expected, base, strict, sort) values (p_id, p_parent, n, to_jsonb(e), case when p_parent is null then 2 end, coalesce((select strict from public.mission_folders where id = p_parent), false),
      (select coalesce(max(sort), 0) + 10 from public.mission_folders where mission_id = p_id and parent_id is not distinct from p_parent)) returning id into i;
    perform private.folder_log(p_id, 'folder_new', jsonb_build_object('name', n));
    return i;
  end if;
  select * into f from public.mission_folders where id = p_folder and mission_id = p_id and active for update;
  perform private.need(f.version = p_version, 'conflict');
  update public.mission_folders set name = n, expected = to_jsonb(e), version = version + 1 where id = p_folder;
  perform private.folder_log(p_id, 'folder_edit', jsonb_build_object('from', f.name, 'name', n));
  return p_folder;
end $$;
create function public.folder_remove(p_folder text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare f public.mission_folders;
begin
  select * into f from public.mission_folders where id = p_folder and active for update;
  perform private.folder_manage(f.mission_id);
  perform private.need(f.version = p_version, 'conflict');
  perform private.need(not exists (select 1 from public.mission_folders where parent_id = p_folder and active) and not exists (select 1 from public.mission_docs where folder_id = p_folder and active)
    and not exists (select 1 from private.folder_auto(f.mission_id) a where a.key = f.key), 'folder_full');
  update public.mission_folders set active = false, version = version + 1 where id = p_folder;
  perform private.folder_log(f.mission_id, 'folder_gone', jsonb_build_object('name', f.name));
end $$;
-- p_rights: {žmogus: lygis}; kas nenurodytas, atskiros teisės nebeturi
create function public.folder_set_rights(p_folder text, p_version integer, p_base integer, p_rights jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare f public.mission_folders; t text; d jsonb;
begin
  select * into f from public.mission_folders where id = p_folder and active for update;
  perform private.folder_manage(f.mission_id);
  perform private.need(f.version = p_version, 'conflict');
  perform private.need(p_base between 0 and 4 or (p_base is null and f.parent_id is not null), 'bad_request');
  select team_id into t from public.module_items where id = f.mission_id;
  perform private.need(jsonb_typeof(p_rights) = 'object' and not exists (select 1 from jsonb_each_text(p_rights) x where x.value !~ '^[0-4]$' or not (exists (select 1 from public.team_people p where p.team_id = t and p.active and p.user_id::text = x.key)
    or exists (select 1 from public.folder_rights q where q.folder_id = p_folder and q.user_id::text = x.key and q.level is not null))), 'bad_request');
  -- į žurnalą rašomi tik pasikeitę žmonės
  select coalesce(jsonb_agg(jsonb_build_object('name', private.name_of(u), 'from', o, 'to', n) order by private.name_of(u)), '[]') into d from (
    select coalesce(q.user_id, x.key::uuid) u, q.level o, x.value::smallint n from (select * from public.folder_rights where folder_id = p_folder and level is not null) q full join jsonb_each_text(p_rights) x on x.key = q.user_id::text) y where o is distinct from n;
  if d = '[]' and p_base is not distinct from f.base then return; end if;
  update public.folder_rights set level = null where folder_id = p_folder;
  insert into public.folder_rights select p_folder, key::uuid, value::smallint from jsonb_each_text(p_rights) on conflict (folder_id, user_id) do update set level = excluded.level;
  update public.mission_folders set base = p_base, version = version + 1 where id = p_folder;
  perform private.folder_log(f.mission_id, 'rights', jsonb_build_object('name', f.name, 'people', d) || case when p_base is distinct from f.base then jsonb_build_object('base', jsonb_build_object('from', f.base, 'to', p_base)) else '{}' end);
end $$;

-- ============ Dokumentai ============
-- Tipas nustatomas pagal turinį; „Word“, „Excel“ ir „PowerPoint“ failai yra ZIP, todėl juos dar skiria pavadinimo galūnė
create function private.file_type(b bytea, p_name text) returns text language sql immutable set search_path = '' as $$
  select case when h like '255044462d%' then 'application/pdf' when h like 'ffd8ff%' then 'image/jpeg' when h = '89504e470d0a1a0a' then 'image/png'
    when h like '504b0304%' then case lower(substring(p_name from '\.([A-Za-z]+)$')) when 'docx' then 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' when 'xlsx' then 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
      when 'pptx' then 'application/vnd.openxmlformats-officedocument.presentationml.presentation' end end from (select encode(substring(b from 1 for 8), 'hex') h) x
$$;
create function private.add_doc_file(p_doc text, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare b bytea; mime text; n text := left(trim(coalesce(p_name, '')), 200);
begin
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880, 'big_file');
  mime := private.file_type(b, n);
  perform private.need(mime is not null, 'bad_file');
  insert into public.mission_doc_files (doc_id, no, name, type, size, data, by_name) values (p_doc, (select coalesce(max(no), 0) + 1 from public.mission_doc_files where doc_id = p_doc), n, mime, length(b), b, private.name_of(auth.uid()));
end $$;
-- Dokumentas, kurį prisijungęs žmogus gali taisyti (p_need 3) arba šalinti (p_need 4); savo įkeltą – ir su 2 lygiu
create function private.doc_edit(p_doc text, p_version integer, p_need integer) returns public.mission_docs language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs; l smallint;
begin
  select * into d from public.mission_docs where id = p_doc for update;
  l := private.folder_level(d.folder_id);
  perform private.need(l >= p_need or (l >= 2 and d.by_user = auth.uid()), 'denied');
  perform private.need(d.active and d.version = p_version, 'conflict');
  return d;
end $$;
create function private.doc_log(d public.mission_docs, act text, x jsonb default '{}') returns void language sql security definer set search_path = '' as $$
  select private.folder_log(f.mission_id, act, jsonb_build_object('title', d.title, 'folder', f.name) || x) from public.mission_folders f where f.id = d.folder_id
$$;
create function private.doc_slot(p_folder text, p_slot text) returns text language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.need(coalesce(p_slot, '') = '' or exists (select 1 from public.mission_folders where id = p_folder and expected ? p_slot), 'conflict');
  return coalesce(p_slot, '');
end $$;
create function public.doc_add(p_folder text, p_title text, p_slot text, p_name text, p_data text) returns text language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs; t text := trim(coalesce(p_title, ''));
begin
  perform private.need(private.folder_level(p_folder) >= 2, 'denied');
  -- Aplankas užrakinamas, kad tuo metu nebūtų pašalintas
  perform 1 from public.mission_folders where id = p_folder and active for update;
  perform private.need(found, 'conflict');
  perform private.need(length(t) between 1 and 200, 'need_title');
  perform private.need((select count(*) < 500 from public.mission_docs where folder_id = p_folder and active), 'many_files');
  insert into public.mission_docs (folder_id, title, slot, by_user) values (p_folder, t, private.doc_slot(p_folder, p_slot), auth.uid()) returning * into d;
  perform private.add_doc_file(d.id, p_name, p_data);
  perform private.doc_log(d, 'doc_new');
  return d.id;
end $$;
create function public.doc_new_version(p_doc text, p_version integer, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs := private.doc_edit(p_doc, p_version, 3);
begin
  perform private.need((select count(*) < 50 from public.mission_doc_files where doc_id = p_doc), 'many_files');
  perform private.add_doc_file(p_doc, p_name, p_data);
  update public.mission_docs set version = version + 1 where id = p_doc;
  perform private.doc_log(d, 'doc_version', jsonb_build_object('no', (select max(no) from public.mission_doc_files where doc_id = p_doc)));
end $$;
-- Pavadinimas, vieta sąraše ir aplankas; perkelti galima tik ten, kur žmogus gali įkelti
create function public.doc_save(p_doc text, p_version integer, p_title text, p_slot text, p_folder text) returns void language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs := private.doc_edit(p_doc, p_version, 3); t text := trim(coalesce(p_title, '')); g public.mission_folders;
begin
  perform private.need(length(t) between 1 and 200, 'need_title');
  select * into g from public.mission_folders where id = p_folder and active for update;
  perform private.need(g.mission_id = (select mission_id from public.mission_folders where id = d.folder_id), 'conflict');
  if p_folder <> d.folder_id then perform private.need(private.folder_level(p_folder) >= 2, 'denied'); end if;
  update public.mission_docs set title = t, folder_id = p_folder, slot = private.doc_slot(p_folder, p_slot), version = version + 1 where id = p_doc;
  perform private.doc_log(d, case when p_folder <> d.folder_id then 'doc_move' else 'doc_edit' end, jsonb_build_object('to', case when p_folder <> d.folder_id then g.name else t end));
end $$;
create function public.doc_remove(p_doc text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs := private.doc_edit(p_doc, p_version, 4);
begin
  update public.mission_docs set active = false, version = version + 1 where id = p_doc;
  perform private.doc_log(d, 'doc_gone');
end $$;
create function public.doc_restore(p_doc text, p_version integer) returns void language plpgsql security definer set search_path = '' as $$
declare d public.mission_docs;
begin
  select * into d from public.mission_docs where id = p_doc for update;
  perform private.folder_manage((select mission_id from public.mission_folders where id = d.folder_id));
  perform private.need(not d.active and d.version = p_version and exists (select 1 from public.mission_folders where id = d.folder_id and active), 'conflict');
  update public.mission_docs set active = true, version = version + 1 where id = p_doc;
  perform private.doc_log(d, 'doc_back');
end $$;
create function public.doc_file(p_doc text, p_no integer) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare d public.mission_docs;
begin
  select * into d from public.mission_docs where id = p_doc and active;
  -- Ištrintas ir svetimas dokumentas atsako vienodai
  perform private.need(private.folder_level(d.folder_id) >= 1, 'no_file');
  perform private.folder_code(d.folder_id);
  return (select jsonb_build_object('name', f.name, 'type', f.type, 'data', translate(encode(f.data, 'base64'), E'\n', '')) from public.mission_doc_files f where f.doc_id = p_doc and f.no = p_no);
end $$;
create function public.folder_auto_open(p_id text, p_kind text, p_ref text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r jsonb; g text;
begin
  select f.id into g from private.folder_auto(p_id) a join public.mission_folders f on f.mission_id = p_id and f.key = a.key where a.kind = p_kind and a.ref = p_ref;
  perform private.need(private.folder_level(g) >= 1, 'no_file');
  perform private.folder_code(g);
  r := private.folder_auto_file(p_id, p_kind, p_ref);
  perform private.need(r is not null, 'no_file');
  return r;
end $$;

revoke execute on function private.make_folders(text, text, jsonb), private.clean_folders(jsonb, jsonb, integer, boolean), public.folder_template(text), public.create_mission_folders(text, text, text, text, text, date, text, text, jsonb, boolean), private.mission_new_folders(), private.mission_crew(text), private.mission_member(text, uuid), private.folder_level(text), private.folder_code(text), private.folder_log(text, text, jsonb), private.folder_manage(text), private.folder_auto(text), private.folder_auto_file(text, text, text),
  private.file_type(bytea, text), private.add_doc_file(text, text, text), private.doc_edit(text, integer, integer), private.doc_log(public.mission_docs, text, jsonb), private.doc_slot(text, text),
  public.folder_missions(), public.folder_state(text), public.folder_save(text, text, text, integer, text, text[]), public.folder_remove(text, integer), public.folder_set_rights(text, integer, integer, jsonb), public.doc_add(text, text, text, text, text),
  public.doc_new_version(text, integer, text, text), public.doc_save(text, integer, text, text, text), public.doc_remove(text, integer), public.doc_restore(text, integer), public.doc_file(text, integer), public.folder_auto_open(text, text, text) from public, anon, authenticated;
grant execute on function public.folder_template(text), public.create_mission_folders(text, text, text, text, text, date, text, text, jsonb, boolean), public.folder_missions(), public.folder_state(text), public.folder_save(text, text, text, integer, text, text[]), public.folder_remove(text, integer), public.folder_set_rights(text, integer, integer, jsonb), public.doc_add(text, text, text, text, text),
  public.doc_new_version(text, integer, text, text), public.doc_save(text, integer, text, text, text), public.doc_remove(text, integer), public.doc_restore(text, integer), public.doc_file(text, integer), public.folder_auto_open(text, text, text) to authenticated;
