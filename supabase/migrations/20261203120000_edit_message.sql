-- Edit your own text message for 15 minutes, and allow longer emoji reactions.

alter table public.messages
  add column if not exists edited_at timestamptz;

alter table public.message_reactions
  drop constraint if exists message_reactions_emoji_check;

alter table public.message_reactions
  add constraint message_reactions_emoji_check check (char_length(emoji) <= 64);

create or replace function public.react(p_room uuid, p_message uuid, p_emoji text)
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
  if char_length(v_emoji) > 64 then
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

create or replace function public.edit_message(p_room uuid, p_message uuid, p_text text)
returns public.messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_msg public.messages;
  v_text text := btrim(coalesce(p_text, ''));
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if char_length(v_text) < 1 or char_length(v_text) > 1000 then
    raise exception 'invalid_text' using errcode = '22023';
  end if;

  select * into v_msg
  from public.messages m
  where m.id = p_message and m.room_id = p_room
  for update;

  if v_msg.id is null then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if v_msg.user_id <> v_uid or v_msg.kind <> 'user' then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_msg.type <> 'text' then
    raise exception 'not_text' using errcode = '22023';
  end if;
  if v_msg.created_at < now() - interval '15 minutes' then
    raise exception 'edit_window' using errcode = '22023';
  end if;

  update public.messages
     set text = v_text,
         edited_at = now()
   where id = p_message
   returning * into v_msg;

  update public.rooms set last_activity_at = now() where id = p_room;
  return v_msg;
end;
$$;

revoke execute on function public.edit_message(uuid, uuid, text) from public, anon;
grant execute on function public.edit_message(uuid, uuid, text) to authenticated;
