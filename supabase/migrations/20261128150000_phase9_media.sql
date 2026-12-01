-- Phase 9: media messages (features.md section 6): photos, files, voice notes.
-- A media message is a normal message row (text holds the caption or a label so push and
-- previews keep working) plus a pointer to a file in the private 'chat-media' bucket.

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

alter table public.messages
  add column type text not null default 'text'
    check (type in ('text', 'image', 'file', 'voice')),
  add column media_path text,
  add column media_name text,
  add column media_mime text,
  add column media_size integer check (media_size is null or media_size between 1 and 5242880),
  add column media_width integer,
  add column media_height integer,
  add column media_duration_ms integer check (media_duration_ms is null or media_duration_ms between 0 and 125000),
  add column waveform text check (waveform is null or char_length(waveform) <= 400);

alter table public.messages
  add constraint messages_media_shape check (
    (type = 'text' and media_path is null)
    or (type <> 'text' and media_path is not null and media_name is not null and media_mime is not null)
  );

-- ---------------------------------------------------------------------------
-- Insert guard: the file must live under this room and this message, and a user
-- may send at most 30 media messages per day (features.md section 6.1).
-- ---------------------------------------------------------------------------

create or replace function private.messages_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recent integer;
  v_media_today integer;
begin
  -- Server-side send rate: 30 messages per minute per user (logic.md section 1).
  select count(*) into v_recent
  from public.messages m
  where m.user_id = new.user_id and m.created_at > now() - interval '1 minute';
  if v_recent >= 30 and new.kind = 'user' then
    raise exception 'rate_limited' using errcode = 'PT429';
  end if;

  if new.type <> 'text' then
    if new.media_path is null
       or new.media_path <> 'rooms/' || new.room_id::text || '/' || new.id::text || '/' || new.media_name then
      raise exception 'bad_media_path' using errcode = '22023';
    end if;
    select count(*) into v_media_today
    from public.messages m
    where m.user_id = new.user_id and m.type <> 'text' and m.created_at > now() - interval '1 day';
    if v_media_today >= 30 then
      raise exception 'media_cap' using errcode = 'PT429';
    end if;
  end if;

  -- Timer copied from the room at send time; system messages never expire.
  new.ttl := case when new.kind = 'system' then null else
    (select r.message_ttl from public.rooms r where r.id = new.room_id) end;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Storage: private bucket, members only
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat-media',
  'chat-media',
  false,
  5242880,
  array[
    'image/jpeg', 'image/png', 'image/webp',
    'audio/mp4', 'audio/aac', 'audio/mpeg', 'audio/ogg', 'audio/x-m4a',
    'application/pdf', 'text/plain',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation'
  ]
)
on conflict (id) do update
  set file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types,
      public = false;

-- 'rooms/<room uuid>/<message uuid>/<file>' -> the room uuid, or null for any other path.
create or replace function private.media_room(p_name text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when p_name ~ '^rooms/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/'
      then split_part(p_name, '/', 2)::uuid
  end;
$$;

revoke execute on function private.media_room(text) from public, anon;
grant execute on function private.media_room(text) to authenticated;

create policy "members upload chat media" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'chat-media' and private.is_member(private.media_room(name)));

create policy "members read chat media" on storage.objects
  for select to authenticated
  using (bucket_id = 'chat-media' and private.is_member(private.media_room(name)));

-- Uploads are retried with the same path, so an upsert needs update rights on own files.
create policy "members replace own chat media" on storage.objects
  for update to authenticated
  using (bucket_id = 'chat-media' and owner = (select auth.uid()) and private.is_member(private.media_room(name)))
  with check (bucket_id = 'chat-media' and private.is_member(private.media_room(name)));
