-- Phase 7: disappearing messages setting, scheduled cleanup, room auto-delete
-- (architecture.md 6.3, 6.6; logic.md 12 and 13). Phase 8: minimum app version.

-- ---------------------------------------------------------------------------
-- Message timer setting (CHAT-9). Applies to new messages only; announced in chat.
-- ---------------------------------------------------------------------------

create function public.set_room_ttl(p_room uuid, p_ttl interval)
returns public.rooms
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_name text;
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

-- ---------------------------------------------------------------------------
-- Minimum supported version (phase 8). Readable by everyone, including signed-out clients.
-- ---------------------------------------------------------------------------

create table public.app_config (
  key text primary key,
  value text not null
);
alter table public.app_config enable row level security;
create policy "app config readable" on public.app_config for select to anon, authenticated using (true);
grant select on public.app_config to anon, authenticated;
insert into public.app_config (key, value) values ('min_android_version', '1.0.0')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Scheduled jobs (architecture.md 6.6). pg_cron lives in pg_catalog on Supabase.
-- ---------------------------------------------------------------------------

create extension if not exists pg_cron with schema pg_catalog;

-- Replace existing jobs so the migration can be re-applied.
select cron.unschedule(jobid) from cron.job
where jobname in ('purge-messages', 'delete-idle-rooms', 'prune-search-cache', 'prune-search-usage');

-- Message cleanup: expired, older than 7 days, or delivered to every member with no timer.
select cron.schedule('purge-messages', '* * * * *',
  $$ delete from public.messages m
     where (m.expires_at is not null and m.expires_at < now())
        or m.created_at < now() - interval '7 days'
        or (m.ttl is null and not exists (
              select 1 from public.message_receipts r
              where r.message_id = m.id and r.delivered_at is null)) $$);

-- Idle rooms (24 hours), but never a room someone is listening to.
select cron.schedule('delete-idle-rooms', '0 * * * *',
  $$ delete from public.rooms r
     where r.last_activity_at < now() - interval '24 hours'
       and not exists (select 1 from public.listening_sessions s where s.room_id = r.id) $$);

select cron.schedule('prune-search-cache', '0 3 * * *',
  $$ delete from public.search_cache where fetched_at < now() - interval '30 days' $$);

select cron.schedule('prune-search-usage', '0 3 * * *',
  $$ delete from public.search_usage where day < current_date - 7 $$);

revoke execute on function public.set_room_ttl(uuid, interval) from public, anon;
grant execute on function public.set_room_ttl(uuid, interval) to authenticated;
