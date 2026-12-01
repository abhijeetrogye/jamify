-- The app saves a profile with upsert (INSERT ... ON CONFLICT DO UPDATE SET id, name),
-- which needs UPDATE on the id column too. RLS (id = auth.uid()) still stops anyone
-- from touching another user's row.
grant update (id, name, avatar_path, bio) on public.profiles to authenticated;
