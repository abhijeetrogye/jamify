-- Phase 0: profiles table with RLS (architecture.md section 6.1),
-- plus get_server_time() for the connection check and clock-offset sampling
-- (architecture.md section 6.3, used by ClockSyncService in Phase 4).

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 24),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Owner-only access for now. Phase 1 adds read access for users who share a room.
create policy "profiles: read own"
  on public.profiles for select
  to authenticated
  using ((select auth.uid()) = id);

create policy "profiles: insert own"
  on public.profiles for insert
  to authenticated
  with check ((select auth.uid()) = id);

create policy "profiles: update own"
  on public.profiles for update
  to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- New tables are not exposed to the Data API automatically
-- (Supabase changelog, 2026-04-28), so grant access explicitly.
grant select, insert, update on public.profiles to authenticated;

-- Server clock in epoch milliseconds. clock_timestamp() (not now()) so each
-- call returns the real current time rather than the transaction start.
create function public.get_server_time()
returns bigint
language sql
set search_path = ''
as $$
  select floor(extract(epoch from clock_timestamp()) * 1000)::bigint;
$$;

revoke execute on function public.get_server_time() from public;
grant execute on function public.get_server_time() to anon, authenticated;
