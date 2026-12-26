-- Nario dokumentų kopijos: failai prie nario kortelės dokumentų ir kiti pažymėjimai.
-- Paleidžiama vieną kartą po 20270201000000_nario_nuotrauka.sql.
--
-- Taisyklės:
--  * failus prideda, atidaro ir šalina galintys keisti Personalą („kom“ 2 lygis);
--  * sveikatos dokumentus (doc_kinds.health) atidaro tik turintys dar ir teisę „Narių sveikata“ („svk“) bei matantys Personalą;
--  * kiekvienas pridėjimas, atidarymas ir pašalinimas įrašomas į nario žurnalą, failo pavadinimas – ne;
--  * keičiantis Personalą atidaro svetimus asmens dokumentus, todėl jam privalomas kodas iš telefono;
--  * kandidatui tapus nariu, priimtų dokumentų kopijos pereina į jo kortelę.
-- Atskira lentelė, o ne crew_docs stulpeliai: juos tikrina bazės serveris (deze.version).

create or replace function private.strong(u uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.team_people where user_id = u and active and sys)
      or exists (select 1 from public.rights r join public.team_people p using (team_id, user_id) where r.user_id = u and p.active and (r.level = 3 or (r.module in ('atr', 'kom') and r.level = 2) or r.module in ('svk', 'kvs')))
$$;

-- health: sveikatos dokumentas; filed: gali turėti kopiją (artimųjų kontaktai yra laukai, ne dokumentas)
alter table public.doc_kinds add column health boolean not null default false, add column filed boolean not null default true;
update public.doc_kinds set health = true where id in ('skiepai', 'sveikata');
update public.doc_kinds set filed = false where id = 'kontaktai';

create table public.crew_files (
  id uuid primary key default gen_random_uuid(),
  crew_id text not null references public.crew(id) on delete cascade,
  -- kind null: kitas dokumentas, tada title pasako, koks
  kind text references public.doc_kinds(id),
  title text not null default '' check (length(title) <= 120),
  name text not null default '',
  type text not null,
  data bytea not null,
  at timestamptz not null default now(),
  by_name text not null default '',
  check (kind is not null or title <> '')
);
create index crew_files_crew on public.crew_files (crew_id, at);
create index crew_files_kind on public.crew_files (kind);

alter table public.crew_log drop constraint crew_log_action_check;
alter table public.crew_log add constraint crew_log_action_check check (action in ('created', 'edited', 'doc', 'file', 'file_open', 'file_gone'));

create function private.file_log(f public.crew_files, act text) returns void language sql security definer set search_path = '' as $$
  insert into public.crew_log (crew_id, by_name, action, detail) values (f.crew_id, private.name_of(auth.uid()), act, jsonb_build_object('kind', f.kind, 'title', f.title))
$$;
-- Ar prisijungęs žmogus gali atidaryti šį failą
create function private.can_open_file(p_team text, p_kind text) returns boolean language sql stable security definer set search_path = '' as $$
  select case when exists (select 1 from public.doc_kinds where id = p_kind and health)
    then private.my_level(p_team, 'svk') >= 1 and private.my_level(p_team, 'kom') >= 1 else private.my_level(p_team, 'kom') >= 2 end
$$;
-- Failo turinys su įrašu žurnale. TEISIŲ NETIKRINA: jas tikrina kviečianti funkcija (Personalo arba, vėliau, misijos)
create function private.crew_file_data(f public.crew_files) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.file_log(f, 'file_open');
  return jsonb_build_object('name', f.name, 'type', f.type, 'data', translate(encode(f.data, 'base64'), E'\n', ''));
end $$;

create function public.crew_file_list(p_id text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare c public.crew; l smallint;
begin
  select * into c from public.crew where id = p_id;
  l := private.my_level(c.team_id, 'kom');
  perform private.need(l >= 1, 'denied');
  return jsonb_build_object('unfiled', (select coalesce(jsonb_agg(id), '[]') from public.doc_kinds where not filed),
    'files', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'kind', f.kind, 'title', f.title, 'name', f.name, 'type', f.type, 'at', f.at, 'by', f.by_name, 'open', private.can_open_file(c.team_id, f.kind)) order by f.at)
      from public.crew_files f where f.crew_id = p_id and (l >= 2 or private.can_open_file(c.team_id, f.kind))), '[]'));
end $$;
create function public.crew_file(p_file uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.crew_files; t text;
begin
  select * into f from public.crew_files where id = p_file;
  select team_id into t from public.crew where id = f.crew_id;
  -- Ištrintas ir svetimas failas atsako vienodai
  perform private.need(private.can_open_file(t, f.kind), 'denied');
  return private.crew_file_data(f);
end $$;
create function public.add_crew_file(p_id text, p_kind text, p_title text, p_name text, p_data text) returns uuid language plpgsql security definer set search_path = '' as $$
declare c public.crew; f public.crew_files; b bytea; h text; mime text; n text := case when p_kind is null then trim(coalesce(p_title, '')) else '' end;
begin
  -- Eilutė užrakinama, kad vienu metu įkeliant nebūtų viršytas failų skaičius
  select * into c from public.crew where id = p_id for update;
  perform private.need(private.my_level(c.team_id, 'kom') >= 2, 'denied');
  perform private.need(p_kind is null or exists (select 1 from public.doc_kinds where id = p_kind and filed), 'bad_request');
  perform private.need(p_kind is not null or length(n) between 1 and 120, 'need_title');
  perform private.need((select count(*) < 40 from public.crew_files where crew_id = p_id), 'many_files');
  perform private.need(coalesce(p_data, '') <> '', 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880, 'big_file');
  -- Tipas nustatomas pagal turinį, ne pagal pavadinimą
  h := encode(substring(b from 1 for 8), 'hex');
  mime := case when h like '255044462d%' then 'application/pdf' when h like 'ffd8ff%' then 'image/jpeg' when h = '89504e470d0a1a0a' then 'image/png' end;
  perform private.need(mime is not null, 'bad_file');
  insert into public.crew_files (crew_id, kind, title, name, type, data, by_name) values (p_id, p_kind, n, left(coalesce(p_name, ''), 200), mime, b, private.name_of(auth.uid())) returning * into f;
  perform private.file_log(f, 'file');
  return f.id;
end $$;
create function public.drop_crew_file(p_file uuid) returns void language plpgsql security definer set search_path = '' as $$
declare f public.crew_files;
begin
  select * into f from public.crew_files where id = p_file for update;
  perform private.need(private.my_level((select team_id from public.crew where id = f.crew_id), 'kom') >= 2, 'denied');
  delete from public.crew_files where id = p_file;
  perform private.file_log(f, 'file_gone');
end $$;

-- ============ Iš kandidato į nario kortelę ============
-- Lietuvos EMT komanda priimtų dokumentų kopijas nuo šiol palieka. Kitos komandos nusistato pačios.
update public.selection_setup set data = data || '{"keep": true}' where team_id = 'lt-emt';
-- Perkeliami dokumentai, kurie turi vietą nario kortelėje (kind); kiti lieka tik Atrankoje
create function private.member_files() returns trigger language plpgsql security definer set search_path = '' as $$
declare s jsonb := private.sel_setup(new.team_id);
begin
  insert into public.crew_files (crew_id, kind, name, type, data, by_name, at)
    select new.crew_id, e ->> 'kind', d.file_name, d.file_type, d.file, new.name, coalesce(d.sent_at, now()) from jsonb_array_elements(s -> 'docs') e
    join public.candidate_docs d on d.candidate_id = new.id and d.doc = e ->> 'id' join public.doc_kinds k on k.id = e ->> 'kind' and k.filed
    where d.status = 'ok' and d.file is not null and (s ->> 'keep')::boolean;
  update public.candidate_docs d set file = null from jsonb_array_elements(s -> 'docs') e join public.doc_kinds k on k.id = e ->> 'kind' and k.filed
    where d.candidate_id = new.id and d.doc = e ->> 'id' and d.status = 'ok' and d.file is not null;
  return null;
end $$;
create trigger candidate_member_files after update on public.candidates for each row when (old.status <> 'member' and new.status = 'member') execute function private.member_files();

alter table public.crew_files enable row level security;
revoke all on public.crew_files from anon, authenticated;
revoke execute on function private.file_log(public.crew_files, text), private.can_open_file(text, text), private.crew_file_data(public.crew_files), private.member_files(),
  public.crew_file_list(text), public.crew_file(uuid), public.add_crew_file(text, text, text, text, text), public.drop_crew_file(uuid) from public, anon, authenticated;
grant execute on function public.crew_file_list(text), public.crew_file(uuid), public.add_crew_file(text, text, text, text, text), public.drop_crew_file(uuid) to authenticated;
