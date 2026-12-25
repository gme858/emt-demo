-- Projekto eigos langas (d4shboard): turinys laikomas čia, ne viešoje saugykloje.
-- Mato tik sistemos administratorius, įvedęs kodą iš telefono. Per puslapį nekeičiama: turinį atnaujina kūrėjas SQL užklausa.
create table public.project_board (
  team_id text not null references public.teams(id),
  key text not null,          -- skiltis (pvz., wait, plan) arba img:pavadinimas
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (team_id, key)
);
create function private.stamp_board() returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;
create trigger project_board_stamp before update on public.project_board for each row execute function private.stamp_board();
revoke execute on function private.stamp_board() from public, anon, authenticated;

alter table public.project_board enable row level security;
revoke all on public.project_board from anon, authenticated;
grant select on public.project_board to authenticated;
create policy "mato sistemos administratorius" on public.project_board for select to authenticated using (private.is_sys(team_id));
