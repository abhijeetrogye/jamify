-- Phase 8 hardening: advisor follow-ups from the security and performance linters.

-- Covering indexes for foreign keys (unindexed_foreign_keys).
create index if not exists listening_sessions_room_idx on public.listening_sessions (room_id);
create index if not exists messages_user_idx on public.messages (user_id);
create index if not exists room_queue_added_by_idx on public.room_queue (added_by);
create index if not exists rooms_created_by_idx on public.rooms (created_by);

-- join_attempts has no client access; a primary key is still good hygiene (no_primary_key).
alter table public.join_attempts
  add column if not exists id bigint generated always as identity primary key;

-- One SELECT policy for profiles instead of two permissive ones (multiple_permissive_policies).
-- The rules are the same: your own profile, or a profile of someone in one of your rooms.
drop policy if exists "profiles: read own" on public.profiles;
drop policy if exists "profiles: read room co-members" on public.profiles;

create policy "profiles: read own or room co-members" on public.profiles
  for select to authenticated
  using (
    (select auth.uid()) = id
    or exists (
      select 1
      from public.room_members me
      join public.room_members them on them.room_id = me.room_id
      where me.user_id = (select auth.uid()) and them.user_id = profiles.id
    )
  );
