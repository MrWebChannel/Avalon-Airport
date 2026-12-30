-- Build 43: each device gets its own copy of every message, and senders can't set the time or status.
-- NOT applied automatically. Run it on the Jet-Stream project BEFORE anyone uses build 43.
-- Builds 36 to 42 keep working after it.

begin;

-- Which device has dealt with which message. Only the recipient sees or adds these.
create table public.message_receipts (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  device_key text not null check (device_key ~ '^[A-Za-z0-9+/]{43}=$'),
  received_at timestamptz not null default now(),
  primary key (message_id, device_key)
);
create index message_receipts_user on public.message_receipts (user_id, device_key);
alter table public.message_receipts enable row level security;
revoke all on public.message_receipts from anon, authenticated;
grant select on public.message_receipts to authenticated;
grant insert (message_id, device_key) on public.message_receipts to authenticated;
create policy "own receipts: read" on public.message_receipts for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "own receipts: add" on public.message_receipts for insert to authenticated
  with check ((select auth.uid()) = user_id
    and exists (select 1 from public.messages m where m.id = message_id and m.recipient_id = (select auth.uid()))
    and exists (select 1 from public.device_keys k where k.user_id = (select auth.uid()) and k.public_key = device_key));

-- Messages already received don't come back: every device there is today counts as having them.
insert into public.message_receipts (message_id, user_id, device_key)
select m.id, m.recipient_id, k.public_key
from public.messages m join public.device_keys k on k.user_id = m.recipient_id
where m.status = 'applied'
on conflict do nothing;

-- My messages that one of my devices hasn't dealt with, oldest first. Runs with the caller's own rights.
create function public.jetstream_waiting(p_device text)
returns table (id uuid, sender_id uuid, yaml_body text)
language sql stable security invoker set search_path to ''
as $$
  select m.id, m.sender_id, m.yaml_body
  from public.messages m
  join public.device_keys k on k.user_id = m.recipient_id and k.public_key = p_device
  where m.recipient_id = (select auth.uid())
    and m.created_at >= k.created_at
    and not exists (select 1 from public.message_receipts r where r.message_id = m.id and r.device_key = p_device)
  order by m.created_at, m.id
  limit 200;
$$;
revoke all on function public.jetstream_waiting(text) from public, anon;
grant execute on function public.jetstream_waiting(text) to authenticated;

-- The server decides when a message was sent and that it starts as undelivered.
create or replace function public.messages_set_sha256()
returns trigger language plpgsql set search_path to ''
as $$
begin
  new.sha256 := encode(extensions.digest(convert_to(new.yaml_body, 'UTF8'), 'sha256'), 'hex');
  new.created_at := clock_timestamp();
  new.status := 'sent';
  new.applied_at := null;
  return new;
end;
$$;

commit;
