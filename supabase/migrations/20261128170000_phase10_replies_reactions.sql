-- Phase 10: replies (F-201), reactions (F-202), and clearing the room's music.

-- ---------------------------------------------------------------------------
-- Replies: a pointer only. No foreign key: the relay purges delivered messages, and each
-- phone renders the quote from its own copy of the original.
-- ---------------------------------------------------------------------------

alter table public.messages add column reply_to_id uuid;

-- ---------------------------------------------------------------------------
-- Reactions: one per person per message. No foreign key to messages for the same reason;
-- rows go with the room. A removed reaction keeps its row with an empty emoji, because
-- realtime cannot filter DELETE events by room but can filter UPDATEs.
-- ---------------------------------------------------------------------------

create table public.message_reactions (
  message_id uuid not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  room_id uuid not null references public.rooms (id) on delete cascade,
  emoji text not null check (char_length(emoji) <= 16),
  updated_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index message_reactions_room_updated_idx on public.message_reactions (room_id, updated_at);
create index message_reactions_user_updated_idx on public.message_reactions (user_id, updated_at);

alter table public.message_reactions replica identity full;
alter table public.message_reactions enable row level security;

create policy "members read reactions" on public.message_reactions
  for select to authenticated
  using (private.is_member(room_id));

revoke all on public.message_reactions from anon, authenticated;
grant select on public.message_reactions to authenticated;

-- Set, change, or remove (null or '') this user's reaction. 20 changes a minute at most.
create function public.react(p_room uuid, p_message uuid, p_emoji text)
returns public.message_reactions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_emoji text := coalesce(nullif(btrim(p_emoji), ''), '');
  v_recent integer;
  r public.message_reactions;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if char_length(v_emoji) > 16 then
    raise exception 'invalid_emoji' using errcode = '22023';
  end if;

  select count(*) into v_recent
  from public.message_reactions m
  where m.user_id = v_uid and m.updated_at > now() - interval '1 minute';
  if v_recent >= 20 then
    raise exception 'rate_limited' using errcode = 'PT429';
  end if;

  insert into public.message_reactions (message_id, user_id, room_id, emoji, updated_at)
  values (p_message, v_uid, p_room, v_emoji, now())
  on conflict (message_id, user_id) do update
    set emoji = excluded.emoji, updated_at = now()
    where public.message_reactions.room_id = excluded.room_id
  returning * into r;
  return r;
end;
$$;

revoke execute on function public.react(uuid, uuid, text) from public, anon;
grant execute on function public.react(uuid, uuid, text) to authenticated;

alter publication supabase_realtime add table public.message_reactions;

-- Phones keep their own copies; the server only needs reactions for catch-up.
select cron.unschedule(jobid) from cron.job where jobname = 'prune-reactions';
select cron.schedule('prune-reactions', '15 3 * * *',
  $$delete from public.message_reactions
    where updated_at < now() - interval '8 days'
       or (emoji = '' and updated_at < now() - interval '1 day')$$);

-- ---------------------------------------------------------------------------
-- Clear the room's music: no current song, and optionally an empty queue.
-- ---------------------------------------------------------------------------

create function public.clear_music(p_room uuid, p_clear_queue boolean default false)
returns public.room_playback
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  r public.room_playback;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  perform 1 from public.rooms x where x.id = p_room for update;

  if p_clear_queue then
    delete from public.room_queue where room_id = p_room;
  end if;

  update public.room_playback
     set video_id = null,
         queue_item_id = null,
         is_playing = false,
         position_ms = 0,
         duration_ms = null,
         updated_at = now(),
         updated_by = v_uid,
         version = version + 1
   where room_id = p_room
   returning * into r;
  return r;
end;
$$;

revoke execute on function public.clear_music(uuid, boolean) from public, anon;
grant execute on function public.clear_music(uuid, boolean) to authenticated;
