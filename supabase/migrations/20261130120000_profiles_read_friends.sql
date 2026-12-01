-- Friends can read each other's profiles (avatars/names) even when they do not share a room.
drop policy if exists "profiles: read own or room co-members" on public.profiles;
drop policy if exists "profiles: read own, co-members, or friends" on public.profiles;

create policy "profiles: read own, co-members, or friends" on public.profiles
  for select to authenticated
  using (
    (select auth.uid()) = id
    or exists (
      select 1
      from public.room_members me
      join public.room_members them on them.room_id = me.room_id
      where me.user_id = (select auth.uid()) and them.user_id = profiles.id
    )
    or exists (
      select 1
      from public.friendships f
      where f.status = 'accepted'
        and (
          (f.requester = (select auth.uid()) and f.addressee = profiles.id)
          or (f.addressee = (select auth.uid()) and f.requester = profiles.id)
        )
    )
  );
