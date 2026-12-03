-- Voice and video calls. One live call per room, group-sized (the room cap is 8).
-- Clients never write these tables. They call the RPCs, then ask the agora-token
-- Edge Function for a short-lived token. The Agora certificate stays on the server.

create table public.calls (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  started_by uuid not null references public.profiles (id),
  kind text not null check (kind in ('voice', 'video')),
  status text not null check (status in ('ringing', 'active', 'ended')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  end_reason text check (
    end_reason is null
    or end_reason in ('hangup', 'declined', 'missed', 'cancelled', 'busy')
  )
);

-- A room has at most one call that is still ringing or going.
create unique index calls_one_live_per_room
  on public.calls (room_id)
  where status in ('ringing', 'active');

create index calls_room_created_idx on public.calls (room_id, created_at desc);

create table public.call_participants (
  call_id uuid not null references public.calls (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  agora_uid integer not null check (agora_uid > 0),
  state text not null check (state in ('invited', 'joined', 'declined', 'missed', 'left', 'busy')),
  mic_on boolean not null default true,
  camera_on boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (call_id, user_id)
);

-- One incoming or ongoing call per person. Declined, missed, left, and busy do not count.
create unique index call_participants_one_live
  on public.call_participants (user_id)
  where state in ('invited', 'joined');

create index call_participants_call_idx on public.call_participants (call_id);

alter table public.calls replica identity full;
alter table public.call_participants replica identity full;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Stable Agora uid for a user. 31-bit positive, never 0 (0 means "assign one").
create function private.agora_uid(p_user uuid)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case when u = 0 then 1 else u::integer end
  from (
    select (
      ('x' || substr(md5(p_user::text), 1, 8))::bit(32)::bigint & 2147483647
    ) as u
  ) s;
$$;

create function private.finish_call(p_call uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_call public.calls;
  v_secs integer;
  v_clock text;
  v_noun text;
  v_text text;
begin
  select * into v_call from public.calls where id = p_call for update;
  if not found or v_call.status = 'ended' then
    return;
  end if;

  update public.call_participants
     set state = 'missed', updated_at = now()
   where call_id = p_call and state = 'invited';

  update public.call_participants
     set state = 'left', updated_at = now()
   where call_id = p_call and state = 'joined';

  update public.calls
     set status = 'ended',
         ended_at = now(),
         end_reason = p_reason
   where id = p_call
   returning * into v_call;

  -- A call that never rang (everyone was already busy) stays out of the chat.
  if not exists (
    select 1 from public.call_participants p
    where p.call_id = p_call
      and p.user_id <> v_call.started_by
      and p.state <> 'busy'
  ) then
    return;
  end if;

  v_noun := case when v_call.kind = 'video' then 'video call' else 'voice call' end;
  if v_call.answered_at is not null then
    v_secs := greatest(0, floor(extract(epoch from (v_call.ended_at - v_call.answered_at)))::int);
    if v_secs >= 3600 then
      v_clock := (v_secs / 3600)::text
        || ':' || lpad(((v_secs % 3600) / 60)::text, 2, '0')
        || ':' || lpad((v_secs % 60)::text, 2, '0');
    else
      v_clock := (v_secs / 60)::text || ':' || lpad((v_secs % 60)::text, 2, '0');
    end if;
    v_text := initcap(v_noun) || ' · ' || v_clock;
  elsif p_reason = 'declined' then
    v_text := 'Declined ' || v_noun;
  elsif p_reason = 'cancelled' then
    v_text := 'Cancelled ' || v_noun;
  else
    v_text := 'Missed ' || v_noun;
  end if;

  insert into public.messages (id, room_id, user_id, text, kind)
  values (gen_random_uuid(), v_call.room_id, v_call.started_by, v_text, 'system');
end;
$$;

-- Ends a ringing call once nobody is left to answer, and an active call once
-- fewer than two people are still in it (a group call does not continue alone).
create function private.settle_call(p_call uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_joined integer;
  v_invited integer;
  v_declined integer;
  v_busy integer;
begin
  select status into v_status from public.calls where id = p_call;
  if v_status is null or v_status = 'ended' then
    return;
  end if;

  select
    count(*) filter (where state = 'joined'),
    count(*) filter (where state = 'invited'),
    count(*) filter (where state = 'declined'),
    count(*) filter (where state = 'busy')
  into v_joined, v_invited, v_declined, v_busy
  from public.call_participants
  where call_id = p_call;

  if v_status = 'ringing' then
    if v_joined >= 2 then
      update public.calls
         set status = 'active',
             answered_at = coalesce(answered_at, now())
       where id = p_call and status = 'ringing';
    elsif v_joined = 0 then
      perform private.finish_call(p_call, 'cancelled');
    elsif v_invited = 0 then
      perform private.finish_call(
        p_call,
        case
          when v_declined > 0 then 'declined'
          when v_busy > 0 then 'busy'
          else 'missed'
        end
      );
    end if;
  elsif v_status = 'active' and v_joined < 2 then
    perform private.finish_call(p_call, 'hangup');
  end if;
end;
$$;

-- Invite [p_user] to [p_call], or mark them busy when they are already in another call.
create function private.ring_member(p_call uuid, p_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_state text;
  v_uid integer := private.agora_uid(p_user);
begin
  select state into v_state
  from public.call_participants
  where call_id = p_call and user_id = p_user;

  if v_state = 'joined' then
    return 'joined';
  end if;
  if v_state = 'invited' then
    return 'invited';
  end if;

  if exists (
    select 1
    from public.call_participants p
    join public.calls c on c.id = p.call_id
    where p.user_id = p_user
      and p.call_id <> p_call
      and p.state in ('invited', 'joined')
      and c.status in ('ringing', 'active')
  ) then
    if v_state is null then
      insert into public.call_participants (call_id, user_id, agora_uid, state)
      values (p_call, p_user, v_uid, 'busy');
    else
      update public.call_participants
         set state = 'busy', updated_at = now()
       where call_id = p_call and user_id = p_user and state <> 'joined';
    end if;
    return 'busy';
  end if;

  if v_state is null then
    insert into public.call_participants (call_id, user_id, agora_uid, state)
    values (p_call, p_user, v_uid, 'invited');
  else
    update public.call_participants
       set state = 'invited', mic_on = true, updated_at = now()
     where call_id = p_call and user_id = p_user and state not in ('joined', 'invited');
  end if;
  return 'invited';
end;
$$;

create function private.expire_ringing_calls()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in
    select id from public.calls
    where status = 'ringing' and created_at < now() - interval '45 seconds'
  loop
    perform private.finish_call(r.id, 'missed');
  end loop;
end;
$$;

-- Ring the other people in the room. Statuses:
-- started | joined_existing | incoming | busy | alone | not_member
create function public.start_call(p_room uuid, p_kind text)
returns table (
  out_status text,
  out_call_id uuid,
  out_uid integer,
  out_kind text,
  out_call_status text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_live public.calls;
  v_me public.call_participants;
  v_call uuid;
  v_member record;
  v_status text;
  v_reason text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_kind not in ('voice', 'video') then
    raise exception 'invalid_kind' using errcode = '22023';
  end if;
  if not private.is_member(p_room) then
    return query select 'not_member'::text, null::uuid, null::integer, null::text, null::text;
    return;
  end if;
  if (select count(*) from public.room_members m where m.room_id = p_room) < 2 then
    return query select 'alone'::text, null::uuid, null::integer, null::text, null::text;
    return;
  end if;

  -- Two taps at once must not create two live calls.
  perform 1 from public.rooms where id = p_room for update;

  if exists (
    select 1
    from public.call_participants p
    join public.calls c on c.id = p.call_id
    where p.user_id = v_uid
      and p.state in ('invited', 'joined')
      and c.status in ('ringing', 'active')
      and c.room_id <> p_room
  ) then
    return query select 'busy'::text, null::uuid, null::integer, null::text, null::text;
    return;
  end if;

  select * into v_live
  from public.calls
  where room_id = p_room and status in ('ringing', 'active')
  for update;

  if found then
    select * into v_me
    from public.call_participants
    where call_id = v_live.id and user_id = v_uid;

    if found and v_me.state = 'invited' then
      return query select 'incoming'::text, v_live.id, v_me.agora_uid, v_live.kind, v_live.status;
      return;
    end if;
    if found and v_me.state = 'joined' then
      return query select 'joined_existing'::text, v_live.id, v_me.agora_uid, v_live.kind, v_live.status;
      return;
    end if;

    if found then
      update public.call_participants
         set state = 'joined',
             camera_on = p_kind = 'video' and v_live.kind = 'video',
             updated_at = now()
       where call_id = v_live.id and user_id = v_uid;
    else
      insert into public.call_participants (call_id, user_id, agora_uid, state, camera_on)
      values (
        v_live.id,
        v_uid,
        private.agora_uid(v_uid),
        'joined',
        p_kind = 'video' and v_live.kind = 'video'
      );
    end if;
    perform private.settle_call(v_live.id);
    select status into v_status from public.calls where id = v_live.id;
    return query select 'joined_existing'::text, v_live.id, private.agora_uid(v_uid), v_live.kind, v_status;
    return;
  end if;

  insert into public.calls (room_id, started_by, kind, status)
  values (p_room, v_uid, p_kind, 'ringing')
  returning id into v_call;

  insert into public.call_participants (call_id, user_id, agora_uid, state, camera_on)
  values (v_call, v_uid, private.agora_uid(v_uid), 'joined', p_kind = 'video');

  for v_member in
    select m.user_id from public.room_members m where m.room_id = p_room and m.user_id <> v_uid
  loop
    perform private.ring_member(v_call, v_member.user_id);
  end loop;

  perform private.settle_call(v_call);
  select c.status, c.end_reason into v_status, v_reason from public.calls c where c.id = v_call;

  return query select
    case when v_status = 'ended' then 'no_answer'::text else 'started'::text end,
    v_call,
    private.agora_uid(v_uid),
    p_kind,
    v_status;
end;
$$;

-- Accept or decline. An accept on a video call can still be voice-only (p_video false).
create function public.respond_call(p_call uuid, p_accept boolean, p_video boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_call public.calls;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_call from public.calls where id = p_call for update;
  if not found or v_call.status = 'ended' then
    return 'ended';
  end if;
  if not exists (
    select 1 from public.call_participants
    where call_id = p_call and user_id = v_uid and state = 'invited'
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_accept then
    update public.call_participants
       set state = 'joined',
           camera_on = coalesce(p_video, false),
           mic_on = true,
           updated_at = now()
     where call_id = p_call and user_id = v_uid;
    perform private.settle_call(p_call);
    return 'joined';
  end if;

  update public.call_participants
     set state = 'declined', updated_at = now()
   where call_id = p_call and user_id = v_uid;
  perform private.settle_call(p_call);
  return 'declined';
end;
$$;

create function public.set_call_media(p_call uuid, p_mic boolean, p_video boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  update public.call_participants
     set mic_on = p_mic,
         camera_on = p_video,
         updated_at = now()
   where call_id = p_call and user_id = v_uid and state = 'joined';
  if not found then
    raise exception 'forbidden' using errcode = '42501';
  end if;
end;
$$;

-- Add a room member to a call that is already going. Statuses: invited | busy | joined | forbidden | ended
create function public.invite_to_call(p_call uuid, p_user uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room uuid;
  v_status text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select room_id, status into v_room, v_status from public.calls where id = p_call for update;
  if not found or v_status = 'ended' then
    return 'ended';
  end if;
  if not exists (
    select 1 from public.call_participants
    where call_id = p_call and user_id = v_uid and state = 'joined'
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.room_members m where m.room_id = v_room and m.user_id = p_user
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_user = v_uid then
    return 'joined';
  end if;

  return private.ring_member(p_call, p_user);
end;
$$;

create function public.leave_call(p_call uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_state text;
  v_status text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select status into v_status from public.calls where id = p_call for update;
  if not found or v_status = 'ended' then
    return 'ended';
  end if;

  select state into v_state
  from public.call_participants
  where call_id = p_call and user_id = v_uid
  for update;

  if v_state is null or v_state not in ('invited', 'joined') then
    return 'ended';
  end if;

  update public.call_participants
     set state = case when v_state = 'invited' then 'declined' else 'left' end,
         updated_at = now()
   where call_id = p_call and user_id = v_uid;

  perform private.settle_call(p_call);
  return 'left';
end;
$$;

-- The ringing phone gives up after 45 seconds. Early calls are ignored.
create function public.expire_call(p_call uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_created timestamptz;
  v_status text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.call_participants where call_id = p_call and user_id = v_uid
  ) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select status, created_at into v_status, v_created from public.calls where id = p_call for update;
  if v_status is distinct from 'ringing' then
    return;
  end if;
  if v_created > now() - interval '40 seconds' then
    return;
  end if;
  perform private.finish_call(p_call, 'missed');
end;
$$;

-- What the signed-in user is being rung for, or is already in.
create function public.my_live_calls()
returns table (
  call_id uuid,
  room_id uuid,
  kind text,
  status text,
  started_by uuid,
  caller_name text,
  room_code text,
  my_state text,
  my_uid integer,
  mic_on boolean,
  camera_on boolean,
  answered_at timestamptz,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id,
         c.room_id,
         c.kind,
         c.status,
         c.started_by,
         coalesce(p.name, 'Someone'),
         r.code,
         me.state,
         me.agora_uid,
         me.mic_on,
         me.camera_on,
         c.answered_at,
         c.created_at
  from public.call_participants me
  join public.calls c on c.id = me.call_id
  join public.rooms r on r.id = c.room_id
  join public.profiles p on p.id = c.started_by
  where me.user_id = (select auth.uid())
    and me.state in ('invited', 'joined')
    and c.status in ('ringing', 'active');
$$;

create function public.call_roster(p_call uuid)
returns table (
  user_id uuid,
  name text,
  avatar_path text,
  state text,
  agora_uid integer,
  mic_on boolean,
  camera_on boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_room uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  select c.room_id into v_room from public.calls c where c.id = p_call;
  if v_room is null or not private.is_member(v_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select p.user_id,
         coalesce(pr.name, 'Member'),
         pr.avatar_path,
         p.state,
         p.agora_uid,
         p.mic_on,
         p.camera_on
  from public.call_participants p
  join public.profiles pr on pr.id = p.user_id
  where p.call_id = p_call
  order by p.updated_at;
end;
$$;

-- Checked by the agora-token function before it signs anything.
-- Only someone who has joined this live call gets a channel and uid.
create function public.call_credentials(p_call uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_status text;
  v_state text;
  v_agora integer;
  v_kind text;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select c.status, c.kind, p.state, p.agora_uid
    into v_status, v_kind, v_state, v_agora
  from public.calls c
  join public.call_participants p on p.call_id = c.id and p.user_id = v_uid
  where c.id = p_call;

  if v_state is distinct from 'joined' or v_status not in ('ringing', 'active') then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'uid', v_agora,
    'channel', p_call::text,
    'kind', v_kind
  );
end;
$$;

revoke all on function private.agora_uid(uuid) from public;
revoke all on function private.finish_call(uuid, text) from public;
revoke all on function private.settle_call(uuid) from public;
revoke all on function private.ring_member(uuid, uuid) from public;
revoke all on function private.expire_ringing_calls() from public;

revoke execute on function public.start_call(uuid, text) from public, anon;
revoke execute on function public.respond_call(uuid, boolean, boolean) from public, anon;
revoke execute on function public.set_call_media(uuid, boolean, boolean) from public, anon;
revoke execute on function public.invite_to_call(uuid, uuid) from public, anon;
revoke execute on function public.leave_call(uuid) from public, anon;
revoke execute on function public.expire_call(uuid) from public, anon;
revoke execute on function public.my_live_calls() from public, anon;
revoke execute on function public.call_roster(uuid) from public, anon;
revoke execute on function public.call_credentials(uuid) from public, anon;

grant execute on function public.start_call(uuid, text) to authenticated;
grant execute on function public.respond_call(uuid, boolean, boolean) to authenticated;
grant execute on function public.set_call_media(uuid, boolean, boolean) to authenticated;
grant execute on function public.invite_to_call(uuid, uuid) to authenticated;
grant execute on function public.leave_call(uuid) to authenticated;
grant execute on function public.expire_call(uuid) to authenticated;
grant execute on function public.my_live_calls() to authenticated;
grant execute on function public.call_roster(uuid) to authenticated;
grant execute on function public.call_credentials(uuid) to authenticated;

alter table public.calls enable row level security;
alter table public.call_participants enable row level security;

create policy "calls readable by room members"
  on public.calls for select
  to authenticated
  using (private.is_member(room_id));

create policy "call participants readable by room members"
  on public.call_participants for select
  to authenticated
  using (
    exists (
      select 1 from public.calls c
      where c.id = call_id and private.is_member(c.room_id)
    )
  );

revoke all on public.calls from anon, authenticated;
revoke all on public.call_participants from anon, authenticated;
grant select on public.calls to authenticated;
grant select on public.call_participants to authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['calls', 'call_participants']
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;

-- A new invite rings that phone. The send-push function sends only to user_id.
create function private.calls_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
begin
  if new.state <> 'invited' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.state = 'invited' then
    return new;
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret';

  perform net.http_post(
    url := 'https://dcdqxccpgozrchbflzxq.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret', coalesce(v_secret, '')
    ),
    body := jsonb_build_object('kind', 'call', 'id', new.call_id, 'user_id', new.user_id)
  );
  return new;
end;
$$;

create trigger call_participants_push
  after insert or update on public.call_participants
  for each row execute function private.calls_push();

select cron.unschedule(jobid) from cron.job where jobname = 'expire-ringing-calls';
select cron.schedule(
  'expire-ringing-calls',
  '* * * * *',
  $$select private.expire_ringing_calls()$$
);
