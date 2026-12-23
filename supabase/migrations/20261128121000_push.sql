-- Device tokens and the push trigger.

-- ---------------------------------------------------------------------------
-- Device tokens. A token belongs to one account at a time: if someone signs in on
-- the same phone, the token moves to them.
-- ---------------------------------------------------------------------------

create table public.device_tokens (
  token text primary key check (char_length(token) between 10 and 4096),
  user_id uuid not null references public.profiles (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

create function public.register_device_token(p_token text, p_platform text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  insert into public.device_tokens (token, user_id, platform, updated_at)
  values (p_token, (select auth.uid()), p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        updated_at = now();
end;
$$;

create function public.unregister_device_token(p_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.device_tokens
  where token = p_token and user_id = (select auth.uid());
$$;

alter table public.device_tokens enable row level security;

create policy "own device tokens read" on public.device_tokens
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.device_tokens from anon, authenticated;
grant select on public.device_tokens to authenticated;

revoke execute on function public.register_device_token(text, text) from public, anon;
revoke execute on function public.unregister_device_token(text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Push trigger. Posts the new message id to the send-push Edge Function. The
-- function checks the shared secret (stored in Vault, never in the repository).
-- ---------------------------------------------------------------------------

create extension if not exists pg_net with schema extensions;

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'push_webhook_secret') then
    perform vault.create_secret(
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      'push_webhook_secret',
      'Shared secret for the send-push Edge Function. Copy to the function secret PUSH_WEBHOOK_SECRET.'
    );
  end if;
end;
$$;

create function private.messages_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
  v_url text;
begin
  if new.kind <> 'user' then
    return new;
  end if;

  -- Push stays off until you save your project URL in Vault (see README).
  select decrypted_secret into v_url
  from vault.decrypted_secrets
  where name = 'project_url';
  if v_url is null then
    return new;
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'push_webhook_secret';

  perform net.http_post(
    url := rtrim(v_url, '/') || '/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret', coalesce(v_secret, '')
    ),
    body := jsonb_build_object('message_id', new.id)
  );
  return new;
end;
$$;

-- Runs after messages_after_insert (names sort after), so receipts exist when the
-- function reads them. pg_net sends only after the transaction commits.
create trigger messages_push
  after insert on public.messages
  for each row execute function private.messages_push();
