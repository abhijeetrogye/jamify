-- Phase 6: search cache and quota tables, shared queue, advance_queue (MUS-9, MUS-10, MUS-21).
-- (architecture.md 6.3, 6.4, 6.6, 11; logic.md 7.6 and 11.)

-- ---------------------------------------------------------------------------
-- Search tables. Only the search Edge Function (service role) touches them.
-- ---------------------------------------------------------------------------

create table public.search_cache (
  query_key text primary key,
  results jsonb not null,
  fetched_at timestamptz not null default now()
);

create table public.search_usage (
  user_id uuid not null references public.profiles (id) on delete cascade,
  day date not null default ((now() at time zone 'utc')::date),   -- UTC days (logic.md 11.2)
  count integer not null default 0,
  primary key (user_id, day)
);

-- YouTube quota flag: remembers exhaustion until the quota resets.
create table public.api_quota (
  name text primary key,
  exhausted_until timestamptz not null
);

alter table public.search_cache enable row level security;
alter table public.search_usage enable row level security;
alter table public.api_quota enable row level security;
revoke all on public.search_cache, public.search_usage, public.api_quota from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Shared queue
-- ---------------------------------------------------------------------------

create table public.room_queue (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  video_id text not null check (video_id ~ '^[A-Za-z0-9_-]{11}$'),
  title text check (char_length(title) <= 200),
  thumbnail text check (char_length(thumbnail) <= 500),
  added_by uuid references public.profiles (id) on delete set null,
  position integer not null,
  created_at timestamptz not null default now(),
  unique (room_id, position) deferrable initially deferred
);

-- Realtime DELETE/UPDATE filtering on room_id needs full rows.
alter table public.room_queue replica identity full;
alter table public.room_queue enable row level security;

create policy "members read queue" on public.room_queue
  for select to authenticated
  using (private.is_member(room_id));

revoke all on public.room_queue from anon;
grant select on public.room_queue to authenticated;

create function public.enqueue_song(p_room uuid, p_video text, p_title text, p_thumb text)
returns public.room_queue
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_pos integer;
  v_item public.room_queue;
  v_current public.room_playback;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- Serialize queue writes for this room.
  perform 1 from public.rooms r where r.id = p_room for update;

  select coalesce(max(q.position), 0) + 1 into v_pos
  from public.room_queue q where q.room_id = p_room;

  insert into public.room_queue (room_id, video_id, title, thumbnail, added_by, position)
  values (p_room, p_video, left(p_title, 200), left(p_thumb, 500), v_uid, v_pos)
  returning * into v_item;

  -- Nothing playing yet: make this the current song, paused at 0 (no autoplay, logic 7.9).
  select * into v_current from public.room_playback where room_id = p_room;
  if v_current.video_id is null then
    update public.room_playback
       set video_id = v_item.video_id,
           queue_item_id = v_item.id,
           is_playing = false,
           position_ms = 0,
           updated_at = now(),
           updated_by = v_uid,
           version = version + 1
     where room_id = p_room;
  end if;

  update public.rooms set last_activity_at = now() where id = p_room;
  return v_item;
end;
$$;

create function public.remove_queue_item(p_item uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_room uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  select q.room_id into v_room from public.room_queue q where q.id = p_item;
  if v_room is null then
    return;
  end if;
  if not private.is_member(v_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  delete from public.room_queue where id = p_item;
end;
$$;

-- Moves to the next item only if the current item is still the expected one.
-- Five clients detecting the same song end cause exactly one advance (MUS-21).
create function public.advance_queue(p_room uuid, p_expected_queue_id uuid)
returns public.room_playback
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_current public.room_playback;
  v_cur_pos integer;
  v_next public.room_queue;
  r public.room_playback;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  perform 1 from public.rooms r where r.id = p_room for update;

  select * into v_current from public.room_playback where room_id = p_room;
  if v_current.queue_item_id is distinct from p_expected_queue_id then
    return v_current;                          -- someone else already advanced
  end if;

  select q.position into v_cur_pos from public.room_queue q
  where q.id = p_expected_queue_id;
  v_cur_pos := coalesce(v_cur_pos, 0);

  select * into v_next from public.room_queue q
  where q.room_id = p_room and q.position > v_cur_pos
  order by q.position limit 1;

  if v_next.id is null then
    -- End of queue: stop at the end of the current song.
    update public.room_playback
       set is_playing = false,
           position_ms = coalesce(duration_ms, position_ms),
           updated_at = now(),
           updated_by = v_uid,
           version = version + 1
     where room_id = p_room
     returning * into r;
  else
    update public.room_playback
       set video_id = v_next.video_id,
           queue_item_id = v_next.id,
           is_playing = true,
           position_ms = 0,
           duration_ms = null,
           updated_at = now(),
           updated_by = v_uid,
           version = version + 1
     where room_id = p_room
     returning * into r;
  end if;

  update public.rooms set last_activity_at = now() where id = p_room;
  return r;
end;
$$;

revoke execute on function public.enqueue_song(uuid, text, text, text) from public, anon;
revoke execute on function public.remove_queue_item(uuid) from public, anon;
revoke execute on function public.advance_queue(uuid, uuid) from public, anon;
grant execute on function public.enqueue_song(uuid, text, text, text) to authenticated;
grant execute on function public.remove_queue_item(uuid) to authenticated;
grant execute on function public.advance_queue(uuid, uuid) to authenticated;

alter publication supabase_realtime add table public.room_queue;
