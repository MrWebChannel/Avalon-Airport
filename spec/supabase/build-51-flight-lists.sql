-- Build 51: public flight lists, and the server's three checks before a website sees anything.
--   1. Does this airport have the right to publish? An operator approved it, under exactly this name.
--   2. Is the flight public? Every flight says so itself; one that doesn't is refused.
--   3. How many seats are left? Paid tickets take seats, full refunds give them back (build-51-payments.sql).
-- Replaces build-48-flight-lists.sql, which was never applied.
--
-- The list is worked out here and written as one public file by the function supabase/functions/flights. No account
-- can write to the public files directly. This is apart from Jet-Stream: no messages, passengers or journeys.
begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- Public files: anyone with the address can read one. There are no policies on purpose, so only the server writes them.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('flight-lists', 'flight-lists', true, 524288, array['application/json'])
on conflict (id) do update set public = true, file_size_limit = 524288, allowed_mime_types = array['application/json'];

-- Who decides which airports may publish. Added by hand, never from the app.
create table private.operators (user_id uuid primary key references auth.users(id) on delete cascade);

-- One airport asking to publish, or allowed to.
create table private.publishers (
  id uuid primary key,
  owner_id uuid not null references auth.users(id) on delete cascade,
  airport_name text not null check (length(airport_name) between 1 and 140),
  status text not null default 'pending' check (status in ('pending', 'approved', 'refused', 'suspended')),
  asked_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid references auth.users(id) on delete set null
);
create index publishers_owner on private.publishers (owner_id);
create index publishers_decided_by on private.publishers (decided_by);

-- What the airport last sent. The version tells the function when it changed while a file was being written.
create table private.flight_lists (
  id uuid primary key references private.publishers(id) on delete cascade,
  body jsonb not null,
  version bigint not null default 1,
  updated_at timestamptz not null default now()
);

-- Seats per flight: the number the airport gave, and what was sold since it gave that number.
create table private.flight_seats (
  list_id uuid not null references private.publishers(id) on delete cascade,
  flight text not null,
  base integer not null check (base >= 0),
  sold integer not null default 0,
  primary key (list_id, flight)
);

alter table private.operators enable row level security;
alter table private.publishers enable row level security;
alter table private.flight_lists enable row level security;
alter table private.flight_seats enable row level security;
revoke all on private.operators, private.publishers, private.flight_lists, private.flight_seats from public, anon, authenticated;

create function private.is_operator() returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from private.operators where user_id = (select auth.uid()));
$$;

-- An airport asks. A new name needs a new yes, so an approved airport can't turn into another one.
create function public.publish_ask(p_id uuid, p_name text) returns text language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); clean text := btrim(p_name); there private.publishers;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if clean is null or clean = '' then raise exception 'The airport needs a name'; end if;
  select * into there from private.publishers where id = p_id for update;
  if not found then
    if (select count(*) from private.publishers where owner_id = me) >= 25 then raise exception 'Up to 25 airports per account'; end if;
    insert into private.publishers (id, owner_id, airport_name) values (p_id, me, clean);
    return 'pending';
  end if;
  if there.owner_id <> me then raise exception 'Another account runs this airport''s list'; end if;
  if there.status = 'suspended' or (there.status = 'approved' and there.airport_name = clean) then return there.status; end if;
  update private.publishers set airport_name = clean, status = 'pending', asked_at = now(), decided_at = null, decided_by = null where id = p_id;
  return 'pending';
end;
$$;

-- The owner sees where it stands, whether a list is up, and flights with more seats sold than there were.
create function public.publish_state(p_id uuid) returns table (status text, airport_name text, live boolean, oversold jsonb)
language sql stable security definer set search_path to '' as $$
  select p.status, p.airport_name, exists (select 1 from private.flight_lists l where l.id = p.id),
    coalesce((select jsonb_object_agg(s.flight, s.sold - s.base) from private.flight_seats s where s.list_id = p.id and s.sold > s.base), '{}'::jsonb)
  from private.publishers p where p.id = p_id and p.owner_id = (select auth.uid());
$$;

-- The airport sends its list. This is where the first two checks are made.
create function public.publish_put(p_id uuid, p_body jsonb) returns void language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); who private.publishers; f jsonb; seats integer;
begin
  if me is null then raise exception 'Sign in first'; end if;
  select * into who from private.publishers where id = p_id for update;
  if not found then raise exception 'This airport hasn''t asked to publish yet'; end if;
  if who.owner_id <> me then raise exception 'Another account runs this airport''s list'; end if;
  if who.status <> 'approved' then raise exception 'This airport isn''t approved to publish (%)', who.status; end if;
  if jsonb_typeof(p_body) is distinct from 'object' or p_body->>'format' is distinct from 'avalon-flights/1' or jsonb_typeof(p_body->'flights') is distinct from 'array'
     or octet_length(p_body::text) > 262144 or jsonb_array_length(p_body->'flights') > 200 then raise exception 'That isn''t a flight list'; end if;
  if p_body->'airport'->>'name' is distinct from who.airport_name then raise exception 'This list is for %, but the approved airport is %', coalesce(p_body->'airport'->>'name', 'nobody'), who.airport_name; end if;
  if (select count(distinct x->>'id') from jsonb_array_elements(p_body->'flights') x) <> jsonb_array_length(p_body->'flights') then raise exception 'Two flights share an id'; end if;
  for f in select * from jsonb_array_elements(p_body->'flights') loop
    if coalesce(f->>'id', '') !~ '^[A-Za-z0-9-]{1,64}$' or coalesce(f->>'title', '') = '' then raise exception 'A flight has no id or name'; end if;
    if f->>'visibility' is distinct from 'public' then raise exception 'The flight % isn''t marked public', left(f->>'title', 80); end if;
    if jsonb_typeof(f->'seatsLeft') = 'number' then
      seats := least(greatest(floor((f->>'seatsLeft')::numeric), 0), 1000000)::integer;
      -- A new number means "this many now". The same number keeps counting what was sold.
      insert into private.flight_seats as s (list_id, flight, base) values (p_id, f->>'id', seats)
        on conflict (list_id, flight) do update set base = excluded.base, sold = 0 where s.base <> excluded.base;
    else
      delete from private.flight_seats where list_id = p_id and flight = f->>'id';
    end if;
  end loop;
  insert into private.flight_lists as l (id, body) values (p_id, p_body)
    on conflict (id) do update set body = excluded.body, version = l.version + 1, updated_at = now();
end;
$$;

create function public.publish_remove(p_id uuid) returns void language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from private.publishers where id = p_id and owner_id = (select auth.uid())) then raise exception 'Another account runs this airport''s list'; end if;
  delete from private.flight_lists where id = p_id;
end;
$$;

-- For operators: who is asking, and the decision. Suspending takes the list off the web; approving again brings it back.
create function public.publish_requests() returns table (id uuid, airport_name text, status text, asked_at timestamptz, username text, live boolean)
language sql stable security definer set search_path to '' as $$
  select p.id, p.airport_name, p.status, p.asked_at, u.username, exists (select 1 from private.flight_lists l where l.id = p.id)
  from private.publishers p left join public.profiles u on u.id = p.owner_id
  where (select private.is_operator()) order by (p.status = 'pending') desc, p.asked_at desc limit 200;
$$;

create function public.publish_decide(p_id uuid, p_name text, p_status text) returns void language plpgsql security definer set search_path to '' as $$
begin
  if not private.is_operator() then raise exception 'Only an operator can decide this'; end if;
  if p_status not in ('approved', 'refused', 'suspended') then raise exception 'Unknown decision'; end if;
  -- The name the operator saw must still be the name that is asking.
  update private.publishers set status = p_status, decided_at = now(), decided_by = auth.uid() where id = p_id and airport_name = p_name;
  if not found then raise exception 'That request has changed. Look again.'; end if;
  update private.flight_lists set version = version + 1 where id = p_id;
end;
$$;

create function public.is_publish_operator() returns boolean language sql stable security definer set search_path to '' as $$ select private.is_operator(); $$;

-- For the server's functions only: the list as the public may see it now, with the seats that are really left.
-- Nothing comes back when the airport isn't approved or took its list down, and then the public file is removed.
create function public.flight_board(p_id uuid) returns table (version bigint, body jsonb) language sql stable security definer set search_path to '' as $$
  select l.version, jsonb_set(l.body, '{flights}', coalesce((
    select jsonb_agg(case when s.flight is null then f.x else f.x || jsonb_build_object('seatsLeft', greatest(s.base - s.sold, 0)) end order by f.n)
    from jsonb_array_elements(l.body->'flights') with ordinality f(x, n) left join private.flight_seats s on s.list_id = l.id and s.flight = f.x->>'id'), '[]'::jsonb))
  from private.flight_lists l join private.publishers p on p.id = l.id where l.id = p_id and p.status = 'approved';
$$;

-- The list a flight is on.
create function private.list_of(p_owner uuid, p_flight text) returns uuid language sql stable security definer set search_path to '' as $$
  select s.list_id from private.flight_seats s join private.publishers p on p.id = s.list_id where p.owner_id = p_owner and s.flight = p_flight limit 1;
$$;

-- Takes a seat (1) or gives one back (-1), and says which list has to be written again.
create function private.take_seat(p_owner uuid, p_flight text, p_seats integer) returns uuid language plpgsql security definer set search_path to '' as $$
declare list uuid;
begin
  update private.flight_seats s set sold = s.sold + p_seats from private.publishers p
    where p.id = s.list_id and p.owner_id = p_owner and s.flight = p_flight returning s.list_id into list;
  if list is not null then update private.flight_lists set version = version + 1 where id = list; end if;
  return list;
end;
$$;

revoke all on all functions in schema private from public, anon, authenticated;
revoke all on function public.publish_ask(uuid, text), public.publish_state(uuid), public.publish_put(uuid, jsonb), public.publish_remove(uuid), public.publish_requests(),
  public.publish_decide(uuid, text, text), public.is_publish_operator(), public.flight_board(uuid) from public, anon, authenticated;
grant execute on function public.publish_ask(uuid, text), public.publish_state(uuid), public.publish_put(uuid, jsonb), public.publish_remove(uuid), public.publish_requests(),
  public.publish_decide(uuid, text, text), public.is_publish_operator() to authenticated;
grant execute on function public.flight_board(uuid) to service_role;

commit;
