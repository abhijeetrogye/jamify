-- Phase 5: per-room mute (logic 9, "mute per room"). room_members has no client update
-- policy, so the caller changes only their own membership row through this RPC.

create or replace function public.set_room_muted(p_room uuid, p_muted boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  update public.room_members
     set muted = p_muted
   where room_id = p_room
     and user_id = auth.uid();

  if not found then
    raise exception 'not a member of this room' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.set_room_muted(uuid, boolean) from public, anon;
grant execute on function public.set_room_muted(uuid, boolean) to authenticated;
