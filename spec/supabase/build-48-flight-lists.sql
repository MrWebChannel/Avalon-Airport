-- Build 48: public flight lists for websites.
-- One small JSON file per list, in a public bucket. Anyone who has the address can read it (that is its purpose).
-- Only the account that published it can change or remove it. Nobody can browse the bucket for other people's lists.
-- This is separate from Jet-Stream: nothing here is a message, a passenger or a journey, and messages stay sealed.
begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('flight-lists', 'flight-lists', true, 262144, array['application/json'])
on conflict (id) do update set public = true, file_size_limit = 262144, allowed_mime_types = array['application/json'];

-- Counts my own lists. It lives outside the public schema, so it can't be called from the internet.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;
create function private.my_flight_lists() returns bigint language sql stable security definer set search_path to '' as $$
  select count(*) from storage.objects where bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text;
$$;
revoke all on function private.my_flight_lists() from public, anon;
grant execute on function private.my_flight_lists() to authenticated;

-- An account can see its own files here (needed to replace one), never other people's.
create policy "own flight lists: see" on storage.objects for select to authenticated
  using (bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text);

-- A random name, so an address can't be guessed, and at most 25 lists per account.
create policy "own flight lists: publish" on storage.objects for insert to authenticated
  with check (bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text
    and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.json$'
    and (select private.my_flight_lists()) < 25);

create policy "own flight lists: update" on storage.objects for update to authenticated
  using (bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text)
  with check (bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text
    and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.json$');

create policy "own flight lists: remove" on storage.objects for delete to authenticated
  using (bucket_id = 'flight-lists' and owner_id = (select auth.uid())::text);

commit;
