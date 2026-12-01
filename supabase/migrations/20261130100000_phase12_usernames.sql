-- Phase 12: unique usernames so anyone can be found and sent a friend request.
-- Works for every kind of account (guest, email, Google): the username belongs to the profile.

alter table public.profiles add column username text;

-- Lowercase letters, digits and underscore, 3 to 20 characters. Lowercase only, so the
-- unique index below is case-insensitive without extra tooling.
alter table public.profiles
  add constraint profiles_username_format check (username is null or username ~ '^[a-z0-9_]{3,20}$');
create unique index profiles_username_key on public.profiles (username);
create index profiles_username_prefix on public.profiles (username text_pattern_ops);

grant select (username) on public.profiles to authenticated;

-- Statuses: ok | invalid | taken | no_profile
create function public.set_username(p_username text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v text := lower(btrim(coalesce(p_username, '')));
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if left(v, 1) = '@' then
    v := substr(v, 2);
  end if;
  if v !~ '^[a-z0-9_]{3,20}$' or v in ('admin', 'administrator', 'jamify', 'support', 'system', 'root', 'null', 'everyone') then
    return 'invalid';
  end if;
  if exists (select 1 from public.profiles p where p.username = v and p.id <> v_uid) then
    return 'taken';
  end if;
  update public.profiles set username = v where id = v_uid;
  if not found then
    return 'no_profile';
  end if;
  return 'ok';
exception when unique_violation then
  return 'taken';
end;
$$;

create function public.username_available(p_username text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v text := lower(btrim(coalesce(p_username, '')));
begin
  if (select auth.uid()) is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if left(v, 1) = '@' then
    v := substr(v, 2);
  end if;
  if v !~ '^[a-z0-9_]{3,20}$' or v in ('admin', 'administrator', 'jamify', 'support', 'system', 'root', 'null', 'everyone') then
    return false;
  end if;
  return not exists (select 1 from public.profiles p where p.username = v and p.id <> (select auth.uid()));
end;
$$;

-- relation: friends | outgoing | incoming | none
create function public.search_users(p_query text)
returns table (user_id uuid, name text, username text, avatar_path text, relation text)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v text := lower(btrim(coalesce(p_query, '')));
  v_like text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if left(v, 1) = '@' then
    v := substr(v, 2);
  end if;
  if char_length(v) < 2 or char_length(v) > 20 then
    return;
  end if;
  v_like := replace(replace(replace(v, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
    select p.id,
           p.name,
           p.username,
           p.avatar_path,
           case
             when private.are_friends(v_uid, p.id) then 'friends'
             when exists (select 1 from public.friendships f
                           where f.requester = v_uid and f.addressee = p.id) then 'outgoing'
             when exists (select 1 from public.friendships f
                           where f.requester = p.id and f.addressee = v_uid) then 'incoming'
             else 'none'
           end
      from public.profiles p
     where p.username is not null
       and p.id <> v_uid
       and p.username like v_like
     order by (p.username = v) desc, p.username
     limit 20;
end;
$$;

-- find_user_by_code, friend_overview and profile_card now also return the username.
drop function public.find_user_by_code(text);
create function public.find_user_by_code(p_code text)
returns table (user_id uuid, name text, avatar_path text, username text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.name, p.avatar_path, p.username
    from public.profiles p
   where (select auth.uid()) is not null
     and p.friend_code = upper(btrim(p_code));
$$;

drop function public.friend_overview();
create function public.friend_overview()
returns table (
  friendship_id uuid,
  user_id uuid,
  name text,
  avatar_path text,
  bio text,
  status text,
  direction text,
  since timestamptz,
  username text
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
         coalesce(f.responded_at, f.created_at),
         o.username
    from public.friendships f
    join public.profiles o
      on o.id = case when f.requester = (select auth.uid()) then f.addressee else f.requester end
   where (select auth.uid()) in (f.requester, f.addressee)
   order by f.status, coalesce(f.responded_at, f.created_at) desc;
$$;

drop function public.profile_card(uuid);
create function public.profile_card(p_user uuid)
returns table (
  user_id uuid,
  name text,
  avatar_path text,
  bio text,
  created_at timestamptz,
  relation text,
  shared_rooms integer,
  username text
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
           where a.user_id = (select auth.uid()) and b.user_id = p.id),
         p.username
    from public.profiles p
   where p.id = p_user and (select auth.uid()) is not null;
$$;

revoke execute on function public.set_username(text) from public, anon;
revoke execute on function public.username_available(text) from public, anon;
revoke execute on function public.search_users(text) from public, anon;
revoke execute on function public.find_user_by_code(text) from public, anon;
revoke execute on function public.friend_overview() from public, anon;
revoke execute on function public.profile_card(uuid) from public, anon;
grant execute on function public.set_username(text) to authenticated;
grant execute on function public.username_available(text) to authenticated;
grant execute on function public.search_users(text) to authenticated;
grant execute on function public.find_user_by_code(text) to authenticated;
grant execute on function public.friend_overview() to authenticated;
grant execute on function public.profile_card(uuid) to authenticated;
