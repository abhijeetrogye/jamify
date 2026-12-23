-- Honest presence, chat tools (delete for everyone, view once, pin, wallpaper,
-- keep chat), profiles with pictures, friends, and room invites.

-- ---------------------------------------------------------------------------
-- Presence: leaving the app clears "I am here" at once, so push is not held back.
-- ---------------------------------------------------------------------------

create function public.mark_away()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.room_members set last_seen_at = null where user_id = (select auth.uid());
$$;

revoke execute on function public.mark_away() from public, anon;
grant execute on function public.mark_away() to authenticated;

-- ---------------------------------------------------------------------------
-- Messages: view once (photos only)
-- ---------------------------------------------------------------------------

alter table public.messages add column view_once boolean not null default false;
alter table public.messages
  add constraint messages_view_once_image check (not view_once or type = 'image');

-- ---------------------------------------------------------------------------
-- Message events: delete for everyone and "opened" for view once. Like reactions, they are
-- kept for a few days so a phone that was offline can catch up. Each phone applies a delete
-- only to a message that the deleting user sent.
-- ---------------------------------------------------------------------------

create table public.message_events (
  id bigint generated always as identity primary key,
  room_id uuid not null references public.rooms (id) on delete cascade,
  message_id uuid not null,
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('delete', 'open')),
  created_at timestamptz not null default now()
);
create unique index message_events_once_idx on public.message_events (message_id, user_id, kind);
create index message_events_room_idx on public.message_events (room_id, id);

alter table public.message_events enable row level security;
create policy "members read message events" on public.message_events
  for select to authenticated
  using (private.is_member(room_id));
revoke all on public.message_events from anon, authenticated;
grant select on public.message_events to authenticated;

create function public.delete_message(p_room uuid, p_message uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_owner uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select m.user_id into v_owner from public.messages m where m.id = p_message and m.room_id = p_room;
  if found and v_owner <> v_uid then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  delete from public.messages m where m.id = p_message and m.room_id = p_room and m.user_id = v_uid;

  insert into public.message_events (room_id, message_id, user_id, kind)
  values (p_room, p_message, v_uid, 'delete')
  on conflict (message_id, user_id, kind) do nothing;
end;
$$;

-- True the first time this user opens a view-once photo, false after that.
create function public.open_view_once(p_room uuid, p_message uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  insert into public.message_events (room_id, message_id, user_id, kind)
  values (p_room, p_message, v_uid, 'open')
  on conflict (message_id, user_id, kind) do nothing;
  get diagnostics v_count = row_count;
  return v_count > 0;
end;
$$;

revoke execute on function public.delete_message(uuid, uuid) from public, anon;
revoke execute on function public.open_view_once(uuid, uuid) from public, anon;
grant execute on function public.delete_message(uuid, uuid) to authenticated;
grant execute on function public.open_view_once(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Rooms: keep chat, wallpaper, pinned message
-- ---------------------------------------------------------------------------

alter table public.rooms
  add column keep_chat boolean not null default false,
  add column wallpaper text check (wallpaper is null or char_length(wallpaper) <= 200),
  add column pinned_message_id uuid,
  add column pinned_text text check (pinned_text is null or char_length(pinned_text) <= 140),
  add column pinned_by uuid,
  add column pinned_at timestamptz;

create function private.display_name(p_user uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select p.name from public.profiles p where p.id = p_user), 'Someone');
$$;

revoke execute on function private.display_name(uuid) from public, anon;
grant execute on function private.display_name(uuid) to authenticated;

create function public.set_keep_chat(p_room uuid, p_keep boolean)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room public.rooms;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  update public.rooms
     set keep_chat = p_keep,
         message_ttl = case when p_keep then null else message_ttl end,
         last_activity_at = now()
   where id = p_room
   returning * into v_room;

  if p_keep then
    -- Anything already counting down stops.
    update public.messages set ttl = null, expires_at = null where room_id = p_room and ttl is not null;
  end if;

  insert into public.messages (id, room_id, user_id, text, kind)
  values (
    gen_random_uuid(), p_room, v_uid,
    case when p_keep
      then private.display_name(v_uid) || ' turned on Keep chat. This room and its messages are kept.'
      else 'Keep chat is off' end,
    'system'
  );
  return v_room;
end;
$$;

-- A timer cannot be set while the chat is kept.
create or replace function public.set_room_ttl(p_room uuid, p_ttl interval)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room public.rooms;
  v_label text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_ttl is not null and p_ttl not in (interval '1 hour', interval '24 hours', interval '7 days') then
    raise exception 'invalid_ttl' using errcode = '22023';
  end if;
  if p_ttl is not null and exists (select 1 from public.rooms r where r.id = p_room and r.keep_chat) then
    raise exception 'keep_chat_on' using errcode = '22023';
  end if;

  update public.rooms set message_ttl = p_ttl where id = p_room returning * into v_room;

  v_label := case
    when p_ttl is null then 'Disappearing messages are off'
    when p_ttl = interval '1 hour' then 'Messages now disappear after 1 hour'
    when p_ttl = interval '24 hours' then 'Messages now disappear after 24 hours'
    else 'Messages now disappear after 7 days'
  end;

  insert into public.messages (id, room_id, user_id, text, kind)
  values (gen_random_uuid(), p_room, v_uid, v_label, 'system');

  return v_room;
end;
$$;

-- p_wallpaper: null (default), 'preset:<name>', or 'img:rooms/<room>/wallpaper/<file>'.
create function public.set_wallpaper(p_room uuid, p_wallpaper text)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room public.rooms;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_wallpaper is not null
     and p_wallpaper !~ '^preset:[a-z0-9_-]{1,30}$'
     and p_wallpaper !~ ('^img:rooms/' || p_room::text || '/wallpaper/[A-Za-z0-9._-]{1,80}$') then
    raise exception 'invalid_wallpaper' using errcode = '22023';
  end if;

  update public.rooms set wallpaper = p_wallpaper where id = p_room returning * into v_room;

  insert into public.messages (id, room_id, user_id, text, kind)
  values (
    gen_random_uuid(), p_room, v_uid,
    private.display_name(v_uid) || case when p_wallpaper is null
      then ' reset the chat wallpaper' else ' changed the chat wallpaper' end,
    'system'
  );
  return v_room;
end;
$$;

create function public.pin_message(p_room uuid, p_message uuid, p_text text)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room public.rooms;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_message is null then
    update public.rooms
       set pinned_message_id = null, pinned_text = null, pinned_by = null, pinned_at = null
     where id = p_room returning * into v_room;
    return v_room;
  end if;

  update public.rooms
     set pinned_message_id = p_message,
         pinned_text = left(coalesce(nullif(btrim(p_text), ''), 'Message'), 140),
         pinned_by = v_uid,
         pinned_at = now()
   where id = p_room returning * into v_room;

  insert into public.messages (id, room_id, user_id, text, kind)
  values (gen_random_uuid(), p_room, v_uid, private.display_name(v_uid) || ' pinned a message', 'system');
  return v_room;
end;
$$;

revoke execute on function public.set_keep_chat(uuid, boolean) from public, anon;
revoke execute on function public.set_room_ttl(uuid, interval) from public, anon;
revoke execute on function public.set_wallpaper(uuid, text) from public, anon;
revoke execute on function public.pin_message(uuid, uuid, text) from public, anon;
grant execute on function public.set_keep_chat(uuid, boolean) to authenticated;
grant execute on function public.set_room_ttl(uuid, interval) to authenticated;
grant execute on function public.set_wallpaper(uuid, text) to authenticated;
grant execute on function public.pin_message(uuid, uuid, text) to authenticated;

-- Kept rooms are never cleaned up: no message purge, no idle deletion.
select cron.unschedule(jobid) from cron.job where jobname in ('purge-messages', 'delete-idle-rooms');

select cron.schedule('purge-messages', '* * * * *',
  $$ delete from public.messages m
     where not exists (select 1 from public.rooms r where r.id = m.room_id and r.keep_chat)
       and ((m.expires_at is not null and m.expires_at < now())
         or m.created_at < now() - interval '7 days'
         or (m.ttl is null and not exists (
               select 1 from public.message_receipts x
               where x.message_id = m.id and x.delivered_at is null))) $$);

select cron.schedule('delete-idle-rooms', '0 * * * *',
  $$ delete from public.rooms r
     where not r.keep_chat
       and r.last_activity_at < now() - interval '24 hours'
       and not exists (select 1 from public.listening_sessions s where s.room_id = r.id) $$);

select cron.unschedule(jobid) from cron.job where jobname = 'prune-message-events';
select cron.schedule('prune-message-events', '30 3 * * *',
  $$ delete from public.message_events where created_at < now() - interval '8 days' $$);

-- ---------------------------------------------------------------------------
-- Profiles: picture, short bio, friend code
-- ---------------------------------------------------------------------------

create function private.new_friend_code()
returns text
language sql
volatile
set search_path = ''
as $$
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(r.b, i) % 32) + 1, 1), '')
  from (select decode(replace(gen_random_uuid()::text, '-', ''), 'hex') as b) r,
       generate_series(0, 7) as i;
$$;

revoke execute on function private.new_friend_code() from public, anon;
grant execute on function private.new_friend_code() to authenticated;

alter table public.profiles
  add column avatar_path text check (avatar_path is null or char_length(avatar_path) <= 200),
  add column bio text check (bio is null or char_length(bio) <= 80),
  add column friend_code text unique;

update public.profiles set friend_code = private.new_friend_code() where friend_code is null;
alter table public.profiles alter column friend_code set default private.new_friend_code();
alter table public.profiles alter column friend_code set not null;

-- Friend codes are shared on purpose, not read off other people's rows.
revoke select, insert, update on public.profiles from authenticated;
grant select (id, name, created_at, avatar_path, bio) on public.profiles to authenticated;
grant insert (id, name) on public.profiles to authenticated;
grant update (id, name, avatar_path, bio) on public.profiles to authenticated;

create function public.my_friend_code()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.friend_code from public.profiles p where p.id = (select auth.uid());
$$;

revoke execute on function public.my_friend_code() from public, anon;
grant execute on function public.my_friend_code() to authenticated;

-- Profile pictures: public bucket, one folder per user, random file names.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 1048576, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types,
      public = true;

create policy "avatars insert own folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars update own folder" on storage.objects
  for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "avatars delete own folder" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------------
-- Friends
-- ---------------------------------------------------------------------------

create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null references public.profiles (id) on delete cascade,
  addressee uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (requester <> addressee)
);
create unique index friendships_pair_idx
  on public.friendships (least(requester, addressee), greatest(requester, addressee));
create index friendships_addressee_idx on public.friendships (addressee);
create index friendships_requester_idx on public.friendships (requester);

alter table public.friendships enable row level security;
create policy "own friendships" on public.friendships
  for select to authenticated
  using ((select auth.uid()) in (requester, addressee));
revoke all on public.friendships from anon, authenticated;
grant select on public.friendships to authenticated;

create function private.are_friends(p_a uuid, p_b uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and least(f.requester, f.addressee) = least(p_a, p_b)
      and greatest(f.requester, f.addressee) = greatest(p_a, p_b)
  );
$$;

revoke execute on function private.are_friends(uuid, uuid) from public, anon;
grant execute on function private.are_friends(uuid, uuid) to authenticated;

-- Statuses: sent | accepted (they had already asked you) | already_requested | already_friends | not_found
create function public.send_friend_request(p_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_row public.friendships;
  v_recent integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_user is null or p_user = v_uid then
    raise exception 'invalid_user' using errcode = '22023';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_user) then
    return 'not_found';
  end if;

  select * into v_row from public.friendships f
   where least(f.requester, f.addressee) = least(v_uid, p_user)
     and greatest(f.requester, f.addressee) = greatest(v_uid, p_user);
  if found then
    if v_row.status = 'accepted' then
      return 'already_friends';
    end if;
    if v_row.requester = v_uid then
      return 'already_requested';
    end if;
    update public.friendships set status = 'accepted', responded_at = now() where id = v_row.id;
    return 'accepted';
  end if;

  select count(*) into v_recent from public.friendships f
   where f.requester = v_uid and f.created_at > now() - interval '1 hour';
  if v_recent >= 30 then
    raise exception 'rate_limited' using errcode = 'PT429';
  end if;

  insert into public.friendships (requester, addressee) values (v_uid, p_user);
  return 'sent';
end;
$$;

-- Statuses: accepted | declined | gone
create function public.respond_friend_request(p_user uuid, p_accept boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  select f.id into v_id from public.friendships f
   where f.requester = p_user and f.addressee = v_uid and f.status = 'pending';
  if not found then
    return 'gone';
  end if;
  if p_accept then
    update public.friendships set status = 'accepted', responded_at = now() where id = v_id;
    return 'accepted';
  end if;
  delete from public.friendships where id = v_id;
  return 'declined';
end;
$$;

-- Unfriend, cancel your own request, or (same call) remove a pending one.
create function public.remove_friendship(p_user uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.friendships f
   where least(f.requester, f.addressee) = least((select auth.uid()), p_user)
     and greatest(f.requester, f.addressee) = greatest((select auth.uid()), p_user);
$$;

create function public.friend_overview()
returns table (
  friendship_id uuid,
  user_id uuid,
  name text,
  avatar_path text,
  bio text,
  status text,
  direction text,
  since timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select f.id,
         o.id,
         o.name,
         o.avatar_path,
         o.bio,
         f.status,
         case when f.requester = (select auth.uid()) then 'outgoing' else 'incoming' end,
         coalesce(f.responded_at, f.created_at)
    from public.friendships f
    join public.profiles o
      on o.id = case when f.requester = (select auth.uid()) then f.addressee else f.requester end
   where (select auth.uid()) in (f.requester, f.addressee)
   order by f.status, coalesce(f.responded_at, f.created_at) desc;
$$;

create function public.find_user_by_code(p_code text)
returns table (user_id uuid, name text, avatar_path text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.name, p.avatar_path
    from public.profiles p
   where (select auth.uid()) is not null
     and p.friend_code = upper(btrim(p_code));
$$;

-- relation: self | friends | outgoing | incoming | none
create function public.profile_card(p_user uuid)
returns table (
  user_id uuid,
  name text,
  avatar_path text,
  bio text,
  created_at timestamptz,
  relation text,
  shared_rooms integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id,
         p.name,
         p.avatar_path,
         p.bio,
         p.created_at,
         case
           when p.id = (select auth.uid()) then 'self'
           when private.are_friends((select auth.uid()), p.id) then 'friends'
           when exists (select 1 from public.friendships f
                         where f.requester = (select auth.uid()) and f.addressee = p.id) then 'outgoing'
           when exists (select 1 from public.friendships f
                         where f.requester = p.id and f.addressee = (select auth.uid())) then 'incoming'
           else 'none'
         end,
         (select count(*)::integer
            from public.room_members a
            join public.room_members b on b.room_id = a.room_id
           where a.user_id = (select auth.uid()) and b.user_id = p.id)
    from public.profiles p
   where p.id = p_user and (select auth.uid()) is not null;
$$;

revoke execute on function public.send_friend_request(uuid) from public, anon;
revoke execute on function public.respond_friend_request(uuid, boolean) from public, anon;
revoke execute on function public.remove_friendship(uuid) from public, anon;
revoke execute on function public.friend_overview() from public, anon;
revoke execute on function public.find_user_by_code(text) from public, anon;
revoke execute on function public.profile_card(uuid) from public, anon;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.remove_friendship(uuid) to authenticated;
grant execute on function public.friend_overview() to authenticated;
grant execute on function public.find_user_by_code(text) to authenticated;
grant execute on function public.profile_card(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Room invites: friends invite friends; accepting joins the room (no code needed)
-- ---------------------------------------------------------------------------

create table public.room_invites (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  inviter uuid not null references public.profiles (id) on delete cascade,
  invitee uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (room_id, invitee)
);
create index room_invites_invitee_idx on public.room_invites (invitee);

alter table public.room_invites enable row level security;
create policy "own room invites" on public.room_invites
  for select to authenticated
  using ((select auth.uid()) in (inviter, invitee));
revoke all on public.room_invites from anon, authenticated;
grant select on public.room_invites to authenticated;

-- Statuses: invited | already_member | already_invited | not_friends | room_full
create function public.invite_to_room(p_room uuid, p_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_count integer;
  v_recent integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_user is null or p_user = v_uid then
    raise exception 'invalid_user' using errcode = '22023';
  end if;
  if not private.are_friends(v_uid, p_user) then
    return 'not_friends';
  end if;
  if exists (select 1 from public.room_members m where m.room_id = p_room and m.user_id = p_user) then
    return 'already_member';
  end if;
  select count(*) into v_count from public.room_members m where m.room_id = p_room;
  if v_count >= 8 then
    return 'room_full';
  end if;
  if exists (select 1 from public.room_invites i where i.room_id = p_room and i.invitee = p_user) then
    return 'already_invited';
  end if;
  select count(*) into v_recent from public.room_invites i
   where i.inviter = v_uid and i.created_at > now() - interval '1 hour';
  if v_recent >= 20 then
    raise exception 'rate_limited' using errcode = 'PT429';
  end if;

  insert into public.room_invites (room_id, inviter, invitee) values (p_room, v_uid, p_user);
  return 'invited';
end;
$$;

-- Statuses: joined | already_member | room_full | declined | gone
create function public.respond_room_invite(p_invite uuid, p_accept boolean)
returns table (out_status text, out_room_id uuid)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_invite public.room_invites;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_invite from public.room_invites i where i.id = p_invite and i.invitee = v_uid;
  if not found then
    return query select 'gone'::text, null::uuid;
    return;
  end if;

  delete from public.room_invites where id = p_invite;
  if not p_accept then
    return query select 'declined'::text, null::uuid;
    return;
  end if;

  perform 1 from public.rooms r where r.id = v_invite.room_id for update;
  if not found then
    return query select 'gone'::text, null::uuid;
    return;
  end if;

  if exists (select 1 from public.room_members m where m.room_id = v_invite.room_id and m.user_id = v_uid) then
    return query select 'already_member'::text, v_invite.room_id;
    return;
  end if;

  select count(*) into v_count from public.room_members m where m.room_id = v_invite.room_id;
  if v_count >= 8 then
    return query select 'room_full'::text, null::uuid;
    return;
  end if;

  insert into public.room_members (room_id, user_id) values (v_invite.room_id, v_uid);
  update public.rooms set last_activity_at = now() where id = v_invite.room_id;
  return query select 'joined'::text, v_invite.room_id;
end;
$$;

create function public.my_room_invites()
returns table (
  id uuid,
  room_id uuid,
  code text,
  inviter_id uuid,
  inviter_name text,
  inviter_avatar text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select i.id, i.room_id, r.code, i.inviter, p.name, p.avatar_path, i.created_at
    from public.room_invites i
    join public.rooms r on r.id = i.room_id
    join public.profiles p on p.id = i.inviter
   where i.invitee = (select auth.uid())
   order by i.created_at desc;
$$;

revoke execute on function public.invite_to_room(uuid, uuid) from public, anon;
revoke execute on function public.respond_room_invite(uuid, boolean) from public, anon;
revoke execute on function public.my_room_invites() from public, anon;
grant execute on function public.invite_to_room(uuid, uuid) to authenticated;
grant execute on function public.respond_room_invite(uuid, boolean) to authenticated;
grant execute on function public.my_room_invites() to authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'prune-room-invites';
select cron.schedule('prune-room-invites', '45 3 * * *',
  $$ delete from public.room_invites where created_at < now() - interval '7 days' $$);

-- ---------------------------------------------------------------------------
-- Push for friend requests, accepted requests, and room invites
-- ---------------------------------------------------------------------------

create function private.push_post(p_body jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
  v_url text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'project_url';
  if v_url is null then
    return;
  end if;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  perform net.http_post(
    url := rtrim(v_url, '/') || '/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', coalesce(v_secret, '')),
    body := p_body
  );
end;
$$;

create function private.friendships_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.push_post(jsonb_build_object('kind', 'friend_request', 'id', new.id));
  elsif new.status = 'accepted' and old.status = 'pending' then
    perform private.push_post(jsonb_build_object('kind', 'friend_accepted', 'id', new.id));
  end if;
  return new;
end;
$$;

create trigger friendships_push
  after insert or update of status on public.friendships
  for each row execute function private.friendships_push();

create function private.room_invites_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.push_post(jsonb_build_object('kind', 'room_invite', 'id', new.id));
  return new;
end;
$$;

create trigger room_invites_push
  after insert on public.room_invites
  for each row execute function private.room_invites_push();

-- ---------------------------------------------------------------------------
-- Realtime
-- ---------------------------------------------------------------------------

do $$
declare
  t text;
begin
  foreach t in array array['rooms', 'message_events', 'friendships', 'room_invites'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;
