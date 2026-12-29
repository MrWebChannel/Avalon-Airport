-- Build 36: Jet-Stream end-to-end encryption. NOT applied automatically.
-- Run it on the Jet-Stream project when build 36 is merged. Earlier builds can't send messages after this.

begin;

-- One public key per device. Public keys only: the private half never leaves the device.
create table public.device_keys (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  public_key text not null check (public_key ~ '^[A-Za-z0-9+/]{43}=$'),   -- 32 bytes, base64
  created_at timestamptz not null default now(),
  primary key (user_id, public_key)
);
alter table public.device_keys enable row level security;
revoke all on public.device_keys from anon, authenticated;
grant select, insert, delete on public.device_keys to authenticated;
create policy "own keys: read" on public.device_keys for select to authenticated using ((select auth.uid()) = user_id);
create policy "own keys: add" on public.device_keys for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "own keys: remove" on public.device_keys for delete to authenticated using ((select auth.uid()) = user_id);

-- Keys for exactly the accounts asked for, so nobody can list who has an account.
create function public.jetstream_device_keys(p_users uuid[])
returns table (user_id uuid, public_key text)
language sql stable security definer set search_path to ''
as $$
  select k.user_id, k.public_key from public.device_keys k
  where k.user_id = any (p_users[1:200]) order by k.user_id, k.created_at;
$$;
revoke all on function public.jetstream_device_keys(uuid[]) from public, anon;
grant execute on function public.jetstream_device_keys(uuid[]) to authenticated;

-- The server refuses anything that isn't a sealed package, so a readable message can't be stored by mistake.
alter table public.messages add constraint messages_sealed_only
  check (yaml_body ~ '^sealed: 1\nbox: [A-Za-z0-9+/=]+\n$');

-- Any signed-in account could read every profile. The app only reads its own; people are found by exact
-- email or @username through jetstream_find_user.
drop policy "signed-in users can look up the directory" on public.profiles;
create policy "users read their own profile" on public.profiles for select to authenticated using ((select auth.uid()) = id);

commit;
