-- Builds 49 and 51: tickets paid through an airport's own Stripe account, and the seats they take.
-- Apply after build-51-flight-lists.sql. Replaces build-49-payments.sql, which was never applied.
-- Every airport is the same: it brings its own Stripe and gets its own address for Stripe's notices.
-- Kept per payment: the ticket's fingerprint (if it was bought in Avalon), which flight, the payment's fingerprint,
-- paid or refunded, and when.
-- Never kept: a name, email, amount, card, Stripe id or Stripe key.
-- The signing secret (whsec_...) is encrypted in Supabase Vault. It can only check that a notice is from Stripe.
-- No app, browser or signed-in account can read it back, not even its owner.
begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table private.payment_accounts (
  id uuid primary key,
  owner_id uuid not null references auth.users(id) on delete cascade,
  secret_id uuid not null,
  created_at timestamptz not null default now(),
  last_notice_at timestamptz
);
create index payment_accounts_owner on private.payment_accounts (owner_id);

create table private.payments (
  account_id uuid not null references private.payment_accounts(id) on delete cascade,
  payment text not null check (payment ~ '^[0-9a-f]{64}$'),
  ticket text check (ticket ~ '^[0-9a-f]{64}$'),   -- none for someone who paid on a website
  flight text check (flight ~ '^[A-Za-z0-9-]{1,64}$'),
  seat_taken boolean not null default false,
  test boolean not null,
  paid_at timestamptz not null default now(),
  refunded_at timestamptz,
  primary key (account_id, payment)
);
create index payments_ticket on private.payments (account_id, ticket);
alter table private.payment_accounts enable row level security;
alter table private.payments enable row level security;
revoke all on private.payment_accounts, private.payments from public, anon, authenticated;

-- An account's encrypted secret goes when the account does.
create function private.forget_payment_secret() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  delete from vault.secrets where id = old.secret_id;
  return old;
end;
$$;
create trigger payment_accounts_forget after delete on private.payment_accounts for each row execute function private.forget_payment_secret();

-- The airport's owner stores or replaces the signing secret.
create function public.payment_account_save(p_account uuid, p_secret text) returns void
language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); there private.payment_accounts;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if p_account is null or p_secret is null or p_secret !~ '^whsec_[A-Za-z0-9+/=_-]{8,200}$' then
    raise exception 'That is not a signing secret. It starts with whsec_';
  end if;
  select * into there from private.payment_accounts where id = p_account for update;
  if found then
    if there.owner_id <> me then raise exception 'Another account connected these payments'; end if;
    perform vault.update_secret(there.secret_id, p_secret);
  else
    if (select count(*) from private.payment_accounts where owner_id = me) >= 25 then raise exception 'Up to 25 airports can take payments'; end if;
    insert into private.payment_accounts (id, owner_id, secret_id)
      values (p_account, me, vault.create_secret(p_secret, 'avalon-stripe-' || p_account::text));
  end if;
end;
$$;

-- The owner sees whether it is connected, and when Stripe last got through. Never the secret.
create function public.payment_account_status(p_account uuid) returns table (connected boolean, last_notice_at timestamptz)
language sql stable security definer set search_path to '' as $$
  select true, a.last_notice_at from private.payment_accounts a where a.id = p_account and a.owner_id = (select auth.uid());
$$;

create function public.payment_account_remove(p_account uuid) returns void
language sql security definer set search_path to '' as $$
  delete from private.payment_accounts where id = p_account and owner_id = (select auth.uid());
$$;

-- Whoever holds a ticket can ask about it. Its fingerprint can't be guessed, and the answer names nobody.
create function public.ticket_status(p_account uuid, p_ticket text) returns table (status text, test boolean)
language sql stable security definer set search_path to '' as $$
  select case when p.refunded_at is null then 'paid' else 'refunded' end, p.test
  from private.payments p where p.account_id = p_account and p.ticket = p_ticket
  order by p.refunded_at nulls first, p.paid_at desc limit 1;
$$;

-- For the notice function only.
create function public.payment_secret(p_account uuid) returns text
language sql stable security definer set search_path to '' as $$
  select s.decrypted_secret from private.payment_accounts a join vault.decrypted_secrets s on s.id = a.secret_id where a.id = p_account;
$$;

-- Answers with the flight list whose seats changed, so its public file is written again.
create function public.payment_record(p_account uuid, p_kind text, p_ticket text, p_flight text, p_payment text, p_test boolean) returns uuid
language plpgsql security definer set search_path to '' as $$
declare owner uuid; list uuid; what private.payments; link text;
begin
  update private.payment_accounts set last_notice_at = now() where id = p_account returning owner_id into owner;
  if owner is null then return null; end if;
  if p_kind = 'paid' then
    insert into private.payments (account_id, payment, ticket, flight, test) values (p_account, p_payment, p_ticket, p_flight, p_test)
      on conflict (account_id, payment) do nothing returning * into what;   -- Stripe may send the same notice twice
    if what.payment is null then
      -- Seen before. Its seat is already counted, but the board may still have to be written.
      return (select private.list_of(owner, p.flight) from private.payments p where p.account_id = p_account and p.payment = p_payment and p.seat_taken);
    end if;
    if p_flight is null then return null; end if;
    -- A practice payment only takes a seat on a flight that is sold with a practice link.
    select f->>'url' into link from private.flight_lists l join private.publishers p on p.id = l.id, jsonb_array_elements(l.body->'flights') f
      where p.owner_id = owner and f->>'id' = p_flight limit 1;
    if p_test and coalesce(link, '') !~ '^https://[a-z]+\.stripe\.com/test_' then return null; end if;
    list := private.take_seat(owner, p_flight, 1);
    if list is not null then update private.payments set seat_taken = true where account_id = p_account and payment = p_payment; end if;
  elsif p_kind = 'refunded' then
    update private.payments set refunded_at = now() where account_id = p_account and payment = p_payment and refunded_at is null returning * into what;
    if what.payment is null then
      return (select private.list_of(owner, p.flight) from private.payments p where p.account_id = p_account and p.payment = p_payment and p.seat_taken);
    end if;
    if what.seat_taken then list := private.take_seat(owner, what.flight, -1); end if;
  end if;
  return list;
end;
$$;

revoke all on function private.forget_payment_secret() from public, anon, authenticated;
revoke all on function public.payment_account_save(uuid, text), public.payment_account_status(uuid), public.payment_account_remove(uuid),
  public.ticket_status(uuid, text), public.payment_secret(uuid), public.payment_record(uuid, text, text, text, text, boolean) from public, anon, authenticated;
grant execute on function public.payment_account_save(uuid, text), public.payment_account_status(uuid), public.payment_account_remove(uuid) to authenticated;
grant execute on function public.ticket_status(uuid, text) to anon, authenticated;
grant execute on function public.payment_secret(uuid), public.payment_record(uuid, text, text, text, text, boolean) to service_role;

commit;
