-- Public bucket still needs a SELECT policy for some Storage API paths / clients.
drop policy if exists "avatars public read" on storage.objects;
create policy "avatars public read" on storage.objects
  for select to public
  using (bucket_id = 'avatars');
