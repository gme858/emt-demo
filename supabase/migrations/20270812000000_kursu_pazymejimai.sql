-- Kursų baigimo pažymėjimai: žmogus prisega pažymėjimą, instruktorius jį patikrina, tik tada kursas laikomas baigtu.
-- Paleidžiama vieną kartą po 20270810000000_platformos_lenta.sql, kai jau įdiegta funkcija „saugykla“ su my_proof_send, training_proof_add ir training_proof.
--
-- Taisyklės:
--  * trainings.proof – kursui baigti reikia pažymėjimo. Kol instruktorius jo nepatvirtino, kursas nebaigtas;
--  * pažymėjimą galima prisegti ir prie kurso, kuriam jis nebūtinas, bet tik jau baigto: baigimo jis nekeičia;
--  * kurso baigimo data yra pažymėjime nurodyta data, „patvirtino“ – pažymėjimą patikrinęs instruktorius;
--  * eilutė priklauso arba žmogui (user_id, kol kursas nebaigtas), arba baigimo įrašui (pass_id). Atšaukus įrašą, dingsta ir pažymėjimas;
--  * failas laikomas tik užšifruotas, atidaromas su kodu iš telefono (private.open_gate). Pats žmogus įkelto failo neatidaro, kaip ir kitų savo dokumentų.

alter table public.trainings add column proof boolean not null default false;
create table public.training_proofs (
  id text primary key default gen_random_uuid()::text,
  team_id text not null references public.teams(id),
  training_id text not null references public.trainings(id),
  user_id uuid references auth.users(id) on delete cascade,
  pass_id bigint unique references public.training_passes(id) on delete cascade,
  round integer not null,
  version integer not null default 1,
  status text not null default 'sent' check (status in ('sent', 'ok', 'back')),
  got date not null,
  note text not null default '' check (length(note) <= 500),
  name text not null,
  type text not null,
  data bytea not null check (private.sealed_type(data) is not null),
  sent_at timestamptz not null default now(),
  checked_by text,
  unique (training_id, user_id, round),
  check ((user_id is null) <> (pass_id is null))
);
create index training_proofs_team on public.training_proofs (team_id) where status = 'sent';
create index training_proofs_user on public.training_proofs (user_id);
alter table public.training_proofs enable row level security;
revoke all on public.training_proofs from public, anon, authenticated;
create trigger action_traced after insert or update or delete on public.training_proofs for each row execute function private.trace('training_proof', 'mok');

-- Instruktorius atidaro narių pažymėjimus, todėl ir jam privalomas kodas iš telefono. Visa kita lieka kaip buvo
create or replace function pg_temp.patch(f regprocedure, old text, new text, times integer default 1) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f); n integer := (length(d) - length(replace(d, old, ''))) / length(old);
begin
  if n <> times then raise exception '% : vieta rasta % kart.: %', f, n, old; end if;
  execute replace(d, old, new);
end $$;

-- Tikrina įkeliamą failą: jau užšifruotas funkcijos „saugykla“
create function private.proof_file(p_name text, p_data text) returns bytea language plpgsql immutable set search_path = '' as $$
declare b bytea;
begin
  perform private.need(coalesce(p_data, '') <> '' and length(trim(coalesce(p_name, ''))) > 0, 'need_file');
  perform private.need(length(p_data) <= 7000000, 'big_file');
  begin b := decode(p_data, 'base64'); exception when others then raise exception 'bad_file'; end;
  perform private.need(length(b) <= 5242880 + 37, 'big_file');
  perform private.need(private.sealed_type(b) is not null, 'proof_type');
  return b;
end $$;

-- Atsiradus baigimo įrašui (taip pat kai jį padaro instruktorius ar mokymų grupė), žmogaus pažymėjimas pereina prie jo
create function private.proof_joined() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.training_proofs set user_id = null, pass_id = new.id where training_id = new.training_id and user_id = new.user_id and round = new.round;
  return null;
end $$;
create trigger proof_joined after insert on public.training_passes for each row when (new.user_id is not null) execute function private.proof_joined();

-- Jei viskas atlikta ir pažymėjimas (kai jo reikia) patvirtintas, kursas įrašomas kaip baigtas
create function private.training_finish(c public.trainings, u uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare r integer := private.training_round(c.id, u); f public.training_proofs;
begin
  if r is null or exists (select 1 from public.training_parts x where x.training_id = c.id and x.active and x.kind <> 'video' and not exists (select 1 from public.training_marks m where m.part_id = x.id and m.user_id = u and m.round = r)) then return false; end if;
  select * into f from public.training_proofs where training_id = c.id and user_id = u and round = r and status = 'ok';
  if c.proof and f.id is null then return false; end if;
  perform private.training_give(c, u, null, coalesce((f.got + time '12:00') at time zone 'Europe/Vilnius', now()), f.checked_by);
  return true;
end $$;

create function public.my_proof_send(p_course text, p_at date, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.trainings; r integer; l public.training_passes; f public.training_proofs; b bytea;
begin
  select * into c from public.trainings where id = p_course for share;
  perform private.need(c.id is not null and private.training_mine(c), 'training_gone');
  b := private.proof_file(p_name, p_data);
  perform pg_advisory_xact_lock(860, hashtext(c.id || auth.uid()::text));
  r := private.training_round(c.id, auth.uid()); l := private.training_last(c.id, auth.uid(), null);
  -- Kursas nebaigtas arba jau kartojamas: pažymėjimas skirtas naujam baigimui. Kitu atveju jis prisegamas prie baigto
  if r is not null and c.proof then
    perform private.need(p_at between private.today() - 3650 and private.today(), 'record_date');
    perform private.need(l.id is null or p_at > (l.at at time zone 'Europe/Vilnius')::date, 'proof_old');
    select * into f from public.training_proofs where training_id = c.id and user_id = auth.uid() and round = r;
    insert into public.training_marks (part_id, user_id, round, team_id) select p.id, auth.uid(), r, c.team_id from public.training_parts p where p.training_id = c.id and p.active and p.kind = 'link' on conflict do nothing;
  else
    perform private.need(l.id is not null, 'bad_request');
    select * into f from public.training_proofs where pass_id = l.id;
    p_at := (l.at at time zone 'Europe/Vilnius')::date;
  end if;
  perform private.need(f.id is null or f.status <> 'ok', 'proof_done');
  if f.id is null then
    insert into public.training_proofs (team_id, training_id, user_id, pass_id, round, got, name, type, data)
      values (c.team_id, c.id, case when r is not null and c.proof then auth.uid() end, case when r is null or not c.proof then l.id end, coalesce(case when c.proof then r end, l.round), p_at, left(trim(p_name), 200), private.sealed_type(b), b);
  else
    update public.training_proofs set version = version + 1, status = 'sent', got = p_at, note = '', name = left(trim(p_name), 200), type = private.sealed_type(b), data = b, sent_at = now(), checked_by = null where id = f.id;
  end if;
end $$;

-- Instruktorius prisega pats, pavyzdžiui, kai žmogus neturi paskyros. Toks pažymėjimas iškart patvirtintas
create function public.training_proof_add(p_pass bigint, p_name text, p_data text) returns void language plpgsql security definer set search_path = '' as $$
declare p public.training_passes; b bytea;
begin
  select * into p from public.training_passes where id = p_pass;
  perform private.training_edit(p.training_id);
  b := private.proof_file(p_name, p_data);
  insert into public.training_proofs (team_id, training_id, pass_id, round, status, got, name, type, data, checked_by)
    values (p.team_id, p.training_id, p.id, p.round, 'ok', (p.at at time zone 'Europe/Vilnius')::date, left(trim(p_name), 200), private.sealed_type(b), b, private.name_of(auth.uid()))
  on conflict (pass_id) do update set version = training_proofs.version + 1, status = 'ok', note = '', name = excluded.name, type = excluded.type, data = excluded.data, sent_at = now(), checked_by = excluded.checked_by;
end $$;

create function public.training_proof_check(p_id text, p_version integer, p_ok boolean, p_note text default '') returns void language plpgsql security definer set search_path = '' as $$
declare f public.training_proofs; c public.trainings; n text := trim(coalesce(p_note, ''));
begin
  select * into f from public.training_proofs where id = p_id;
  c := private.training_edit(f.training_id);
  if f.user_id is not null then perform pg_advisory_xact_lock(860, hashtext(c.id || f.user_id::text)); end if;
  select * into f from public.training_proofs where id = p_id for update;
  perform private.need(f.id is not null and f.version = p_version and f.status = 'sent' and p_ok is not null, 'conflict');
  perform private.need(p_ok or length(n) between 1 and 500, 'proof_note');
  update public.training_proofs set version = version + 1, status = case when p_ok then 'ok' else 'back' end, note = case when p_ok then '' else n end, checked_by = private.name_of(auth.uid()) where id = f.id;
  if p_ok and f.user_id is not null then perform private.training_finish(c, f.user_id); end if;
end $$;

-- Failas atiduodamas tikrinančiam instruktoriui ir galinčiam keisti Personalą
create function public.training_proof(p_id text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.training_proofs;
begin
  select * into f from public.training_proofs where id = p_id;
  perform private.need(f.id is not null and (private.my_level(f.team_id, 'mok') >= 2 or private.my_level(f.team_id, 'kom') >= 2), 'denied');
  perform private.open_gate(f.team_id);
  insert into public.action_log (team_id, by_user, by_name, module, action, detail) values (f.team_id, auth.uid(), private.name_of(auth.uid()), 'mok', 'training_proof_open', jsonb_build_object('title', (select title from public.trainings where id = f.training_id)));
  return jsonb_build_object('name', f.name, 'type', f.type, 'data', private.b64(f.data));
end $$;

create function private.work_proofs(p_team text) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.title, 'n', x.n, 'since', x.since) order by x.since), '[]')
  from (select c.id, c.title, count(*) n, min(f.sent_at) since from public.training_proofs f join public.trainings c on c.id = f.training_id where f.team_id = p_team and f.status = 'sent' group by 1, 2) x
$$;

do $do$ begin
  perform pg_temp.patch('private.strong(uuid)', $a$(r.module in ('atr', 'kom', 'mis') and r.level = 2)$a$, $a$(r.module in ('atr', 'kom', 'mis', 'mok') and r.level = 2)$a$);
  perform pg_temp.patch('public.my_training_mark(text, integer[])', $a$  if exists (select 1 from public.training_parts x where x.training_id = c.id and x.active and x.kind <> 'video' and not exists (select 1 from public.training_marks m where m.part_id = x.id and m.user_id = auth.uid() and m.round = r)) then
    return jsonb_build_object('done', false);
  end if;
  perform private.training_give(c, auth.uid(), null, now(), null);$a$, $a$  if not private.training_finish(c, auth.uid()) then return jsonb_build_object('done', false); end if;$a$);
  perform pg_temp.patch('public.my_training()', $a$'must', w.must, 'open', r.n is not null,$a$, $a$'must', w.must, 'open', r.n is not null, 'proof', c.proof,
      'cert', (select jsonb_build_object('status', f.status, 'note', f.note, 'name', f.name, 'kept', f.pass_id is not null) from public.training_proofs f where f.training_id = c.id and (f.user_id = auth.uid() and f.round = r.n or f.pass_id = l.id) order by f.user_id is null limit 1),$a$);
  perform pg_temp.patch('public.training_state(text)', $a$'months', c.months, 'hours', c.hours, 'state', c.state,$a$, $a$'months', c.months, 'hours', c.hours, 'proof', c.proof, 'state', c.state,$a$);
  perform pg_temp.patch('public.training_state(text)', $a$'by', s.by_name,
$a$, $a$'by', s.by_name, 'last', s.id,
          'cert', (select jsonb_build_object('id', f.id, 'version', f.version, 'status', f.status, 'name', f.name, 'type', f.type, 'got', f.got) from public.training_proofs f where f.training_id = c.id and (f.user_id = x.user_id or f.pass_id = s.id) order by f.user_id is null limit 1),
$a$);
  perform pg_temp.patch('public.training_save(text, text, integer, jsonb)', 'must, due, months, hours, by_name)', 'must, due, months, hours, proof, by_name)');
  perform pg_temp.patch('public.training_save(text, text, integer, jsonb)', 'n.months, n.hours, private.name_of', $a$n.months, n.hours, coalesce((p ->> 'proof')::boolean, false), private.name_of$a$);
  -- Seniau atidarytas langas šio nustatymo nesiunčia, tada jis nesikeičia
  perform pg_temp.patch('public.training_save(text, text, integer, jsonb)', 'hours = n.hours, version', $a$hours = n.hours, proof = coalesce((p ->> 'proof')::boolean, proof), version$a$);
  perform pg_temp.patch('public.member_training(text)', $a$'by', s.by_name)$a$, $a$'by', s.by_name, 'cert', (select jsonb_build_object('id', f.id, 'type', f.type) from public.training_proofs f where f.pass_id = s.id and f.status = 'ok'))$a$);
  perform pg_temp.patch('public.my_work(text)', $a$'tasks', private.work_tasks(p_team)$a$, $a$'tasks', private.work_tasks(p_team), 'mok', case when private.my_level(p_team, 'mok') >= 2 then nullif(private.work_proofs(p_team), '[]') end$a$);
  if to_regprocedure('private.lock_teams()') is not null then perform private.lock_teams(); end if;
end $do$;

revoke execute on function private.proof_file(text, text), private.proof_joined(), private.training_finish(public.trainings, uuid), private.work_proofs(text), public.my_proof_send(text, date, text, text), public.training_proof_add(bigint, text, text), public.training_proof_check(text, integer, boolean, text), public.training_proof(text) from public, anon, authenticated;
grant execute on function public.my_proof_send(text, date, text, text), public.training_proof_add(bigint, text, text), public.training_proof_check(text, integer, boolean, text), public.training_proof(text) to authenticated;
