-- Tighten default grants.

-- Supabase's default grants give anon every privilege on public tables. RLS
-- already returns no rows to anon, but revoke explicitly (defense in depth).
revoke all on public.profiles from anon;

-- Platform helper that the event trigger calls to enable RLS on new tables.
-- It is SECURITY DEFINER and was callable as an RPC by anon and authenticated.
-- The trigger runs as the owner, so removing these grants does not affect it.
-- Not every project has this helper, so only revoke when it exists.
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end;
$$;
