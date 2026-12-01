-- Deleting a message for everyone also unpins it, so its text does not stay visible in the banner.
create or replace function public.delete_message(p_room uuid, p_message uuid)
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

  update public.rooms r
     set pinned_message_id = null, pinned_text = null, pinned_by = null, pinned_at = null
   where r.id = p_room and r.pinned_message_id = p_message;

  insert into public.message_events (room_id, message_id, user_id, kind)
  values (p_room, p_message, v_uid, 'delete')
  on conflict (message_id, user_id, kind) do nothing;
end;
$$;
