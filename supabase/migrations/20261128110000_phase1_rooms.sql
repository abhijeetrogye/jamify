-- Phase 1: rooms, membership, playback row, join rate limiting, and RPCs
-- (architecture.md sections 6.1 to 6.3, logic.md sections 4.1 to 4.3).

create schema if not exists private;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{6}$'),
  created_by uuid not null references public.profiles (id),  -- creator, for display only (no owner role in MVP)
  message_ttl interval,                                      -- null = messages do not expire
  last_activity_at timestamptz not null default now(),
  expiry_warned boolean not null default false,
  created_at timestamptz not null default now(),
  constraint rooms_message_ttl_allowed check (
    message_ttl is null
    or message_ttl in (interval '1 hour', interval '24 hours', interval '7 days')
  )
);

create table public.room_members (
  room_id uuid not null references public.rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  muted boolean not null default false,
  last_seen_at timestamptz,
  primary key (room_id, user_id)
);
create index room_members_user_idx on public.room_members (user_id);

create table public.room_playback (
  room_id uuid primary key references public.rooms (id) on delete cascade,
  video_id text,
  duration_ms integer,
  is_playing boolean not null default false,
  position_ms integer not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  version integer not null default 0,
  queue_item_id uuid                                         -- set when room_queue exists (Phase 6)
);

-- Failed and successful join attempts, for the code-guessing lockout (ROOM-7).
create table public.join_attempts (
  user_id uuid not null references public.profiles (id) on delete cascade,
  at timestamptz not null default now(),
  success boolean not null
);
create index join_attempts_user_at_idx on public.join_attempts (user_id, at desc);

-- ---------------------------------------------------------------------------
-- Private helpers (not in the exposed schema, so the Data API cannot call them)
-- ---------------------------------------------------------------------------

-- Membership check used by RLS policies. Security definer avoids recursion
-- through room_members' own policy.
create function private.is_member(p_room uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.room_members m
    where m.room_id = p_room and m.user_id = (select auth.uid())
  );
$$;

-- Six-digit code from a random UUID's bytes (leading zeros allowed).
create function private.new_room_code()
returns text
language sql
volatile
set search_path = ''
as $$
  select lpad(((
      get_byte(r.b, 0)::bigint * 16777216
    + get_byte(r.b, 1)::bigint * 65536
    + get_byte(r.b, 2)::bigint * 256
    + get_byte(r.b, 3)::bigint) % 1000000)::text, 6, '0')
  from (select decode(replace(gen_random_uuid()::text, '-', ''), 'hex') as b) as r;
$$;

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------

-- Create a room with a unique code, add the creator, and create the playback row.
create function public.create_room()
returns table (out_room_id uuid, out_code text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room uuid;
  v_code text;
  i int;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  for i in 1..5 loop
    v_code := private.new_room_code();
    begin
      insert into public.rooms (code, created_by) values (v_code, v_uid)
      returning id into v_room;
      exit;
    exception when unique_violation then
      if i = 5 then
        raise exception 'could_not_create_room' using errcode = 'P0001';
      end if;
    end;
  end loop;

  insert into public.room_members (room_id, user_id) values (v_room, v_uid);
  insert into public.room_playback (room_id) values (v_room);

  return query select v_room, v_code;
end;
$$;

-- Join by code. Expected outcomes are returned as statuses, not raised, so the
-- failed-attempt record is kept (raising would roll it back).
-- Statuses: joined | already_member | invalid_code | room_full | too_many_attempts
create function public.join_room(p_code text)
returns table (out_status text, out_room_id uuid, out_code text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room public.rooms;
  v_failures integer;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- Lockout: 5 failed attempts in the last 10 minutes (logic.md section 1).
  select count(*) into v_failures
  from public.join_attempts a
  where a.user_id = v_uid and not a.success and a.at > now() - interval '10 minutes';

  if v_failures >= 5 then
    return query select 'too_many_attempts'::text, null::uuid, null::text;
    return;
  end if;

  -- Lock the room row so two people cannot take the last seat at once.
  select * into v_room from public.rooms r where r.code = p_code for update;

  if not found then
    insert into public.join_attempts (user_id, success) values (v_uid, false);
    return query select 'invalid_code'::text, null::uuid, null::text;
    return;
  end if;

  if exists (
    select 1 from public.room_members m
    where m.room_id = v_room.id and m.user_id = v_uid
  ) then
    return query select 'already_member'::text, v_room.id, v_room.code;
    return;
  end if;

  select count(*) into v_count from public.room_members m where m.room_id = v_room.id;
  if v_count >= 8 then                                       -- MEMBER_CAP
    return query select 'room_full'::text, null::uuid, null::text;
    return;
  end if;

  insert into public.room_members (room_id, user_id) values (v_room.id, v_uid);
  update public.rooms set last_activity_at = now() where id = v_room.id;
  insert into public.join_attempts (user_id, success) values (v_uid, true);

  return query select 'joined'::text, v_room.id, v_room.code;
end;
$$;

-- Leave a room. Deletes the room when the last member leaves (logic.md 4.3).
-- Statuses: left | room_deleted | not_member
create function public.leave_room(p_room uuid)
returns table (out_status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_remaining integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  delete from public.room_members m
  where m.room_id = p_room and m.user_id = v_uid;

  if not found then
    return query select 'not_member'::text;
    return;
  end if;

  select count(*) into v_remaining from public.room_members m where m.room_id = p_room;

  if v_remaining = 0 then
    delete from public.rooms r where r.id = p_room;
    return query select 'room_deleted'::text;
    return;
  end if;

  return query select 'left'::text;
end;
$$;

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
alter table public.room_playback enable row level security;
alter table public.join_attempts enable row level security;   -- no policies: no client access

create policy "members read rooms" on public.rooms
  for select to authenticated
  using (private.is_member(id));

create policy "members read members" on public.room_members
  for select to authenticated
  using (private.is_member(room_id));

create policy "members read playback" on public.room_playback
  for select to authenticated
  using (private.is_member(room_id));

-- Profiles: users see their own profile and the profiles of people in their rooms.
create policy "profiles: read room co-members" on public.profiles
  for select to authenticated
  using (exists (
    select 1
    from public.room_members me
    join public.room_members them on them.room_id = me.room_id
    where me.user_id = (select auth.uid()) and them.user_id = profiles.id
  ));

-- ---------------------------------------------------------------------------
-- Grants (explicit, because new tables are not exposed to the Data API by default)
-- ---------------------------------------------------------------------------

revoke all on public.rooms, public.room_members, public.room_playback, public.join_attempts from anon;
revoke all on public.join_attempts from authenticated;
grant select on public.rooms, public.room_members, public.room_playback to authenticated;

revoke execute on function public.create_room() from public, anon;
revoke execute on function public.join_room(text) from public, anon;
revoke execute on function public.leave_room(uuid) from public, anon;
grant execute on function public.create_room() to authenticated;
grant execute on function public.join_room(text) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;

revoke execute on function private.is_member(uuid) from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.is_member(uuid) to authenticated;
revoke execute on function private.new_room_code() from public, anon, authenticated;
