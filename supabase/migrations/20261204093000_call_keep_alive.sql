-- Keep an active call alive while at least one person is still joined.
-- Ending as soon as joined drops below 2 killed the whole call when one
-- phone failed to join Agora and left (~200ms after answer in production).
create or replace function private.settle_call(p_call uuid)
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
  elsif v_status = 'active' and v_joined = 0 then
    perform private.finish_call(p_call, 'hangup');
  end if;
end;
$$;
