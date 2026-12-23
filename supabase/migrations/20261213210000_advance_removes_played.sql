-- When a song finishes (or is skipped), remove it from room_queue so Up next
-- only shows songs that have not played yet. Keep the ended video on
-- room_playback when the queue is empty (MUS-12).

create or replace function public.advance_queue(p_room uuid, p_expected_queue_id uuid)
returns public.room_playback
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_current public.room_playback;
  v_cur_pos integer;
  v_next public.room_queue;
  v_result public.room_playback;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not private.is_member(p_room) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  perform 1 from public.rooms rm where rm.id = p_room for update;

  select * into v_current from public.room_playback where room_id = p_room;
  if v_current.queue_item_id is distinct from p_expected_queue_id then
    return v_current;                          -- someone else already advanced
  end if;

  select q.position into v_cur_pos from public.room_queue q
  where q.id = p_expected_queue_id;
  v_cur_pos := coalesce(v_cur_pos, 0);

  select * into v_next from public.room_queue q
  where q.room_id = p_room and q.position > v_cur_pos
  order by q.position limit 1;

  if v_next.id is null then
    -- End of queue: keep the finished song visible, but drop its queue row.
    update public.room_playback
       set is_playing = false,
           position_ms = coalesce(duration_ms, position_ms),
           queue_item_id = null,
           updated_at = now(),
           updated_by = v_uid,
           version = version + 1
     where room_id = p_room
     returning * into v_result;
  else
    update public.room_playback
       set video_id = v_next.video_id,
           queue_item_id = v_next.id,
           is_playing = true,
           position_ms = 0,
           duration_ms = null,
           updated_at = now(),
           updated_by = v_uid,
           version = version + 1
     where room_id = p_room
     returning * into v_result;
  end if;

  -- Drop the song that just finished / was skipped (and any leftover earlier rows).
  if p_expected_queue_id is not null then
    delete from public.room_queue
     where room_id = p_room
       and (id = p_expected_queue_id or position <= v_cur_pos);
  end if;

  update public.rooms set last_activity_at = now() where id = p_room;
  return v_result;
end;
$$;
