-- Phase 3 and 4: playback writes (compare-and-set), listening sessions, realtime for playback.
-- (architecture.md 6.3, 6.4, 8; logic.md 7 and 8.)

-- ---------------------------------------------------------------------------
-- Playback write (MUS-3, compare-and-set on version)
-- ---------------------------------------------------------------------------

create function public.set_playback(
  p_room uuid,
  p_video text,
  p_is_playing boolean,
  p_position_ms integer,
  p_expected_version integer,
  p_duration_ms integer default null,
  p_queue_item_id uuid default null
)
returns public.room_playback
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.room_playback;
begin
  if (select auth.uid()) is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_video is not null and p_video !~ '^[A-Za-z0-9_-]{11}$' then
    raise exception 'invalid_video' using errcode = '22023';
  end if;
  if p_position_ms < 0 then
    raise exception 'invalid_position' using errcode = '22023';
  end if;

  update public.room_playback
     set video_id = p_video,
         is_playing = p_is_playing,
         position_ms = p_position_ms,
         duration_ms = coalesce(p_duration_ms, duration_ms),
         queue_item_id = p_queue_item_id,
         updated_at = now(),                    -- authoritative time
         updated_by = (select auth.uid()),
         version = version + 1
   where room_id = p_room and version = p_expected_version
   returning * into r;

  if r is null then                              -- stale write: return the current state
    select * into r from public.room_playback where room_id = p_room;
  end if;

  update public.rooms set last_activity_at = now() where id = p_room
     and last_activity_at < now() - interval '5 minutes';
  return r;
end;
$$;

-- ---------------------------------------------------------------------------
-- Listening sessions (MUS-19: one listening room per account, newest device wins)
-- ---------------------------------------------------------------------------

create table public.listening_sessions (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  room_id uuid references public.rooms (id) on delete cascade,
  device_id text not null check (char_length(device_id) between 1 and 100),
  updated_at timestamptz not null default now()
);

-- Other devices detect a takeover from a change to their own row.
alter table public.listening_sessions replica identity full;

create function public.set_listening(p_room uuid, p_device text)
returns public.listening_sessions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  r public.listening_sessions;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  insert into public.listening_sessions (user_id, room_id, device_id, updated_at)
  values (v_uid, p_room, p_device, now())
  on conflict (user_id) do update
    set room_id = excluded.room_id,
        device_id = excluded.device_id,
        updated_at = excluded.updated_at
  returning * into r;
  return r;
end;
$$;

-- Clears the session only if this device still owns it.
create function public.stop_listening(p_device text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.listening_sessions
  where user_id = (select auth.uid()) and device_id = p_device;
$$;

-- Leaving also clears this user's listening session for the room.
create or replace function public.leave_room(p_room uuid)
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

  delete from public.listening_sessions s
  where s.user_id = v_uid and s.room_id = p_room;

  delete from public.message_receipts r
  using public.messages m
  where r.message_id = m.id and m.room_id = p_room and r.user_id = v_uid;

  update public.messages m
     set expires_at = now() + m.ttl
   where m.room_id = p_room
     and m.ttl is not null
     and m.expires_at is null
     and not exists (
       select 1 from public.message_receipts r
       where r.message_id = m.id and r.read_at is null
     );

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
-- RLS, grants, realtime
-- ---------------------------------------------------------------------------

alter table public.listening_sessions enable row level security;

create policy "own listening session read" on public.listening_sessions
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.listening_sessions from anon;
grant select on public.listening_sessions to authenticated;

revoke execute on function public.set_playback(uuid, text, boolean, integer, integer, integer, uuid) from public, anon;
revoke execute on function public.set_listening(uuid, text) from public, anon;
revoke execute on function public.stop_listening(text) from public, anon;
revoke execute on function public.leave_room(uuid) from public, anon;
grant execute on function public.set_playback(uuid, text, boolean, integer, integer, integer, uuid) to authenticated;
grant execute on function public.set_listening(uuid, text) to authenticated;
grant execute on function public.stop_listening(text) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;

alter publication supabase_realtime add table public.room_playback;
alter publication supabase_realtime add table public.listening_sessions;
