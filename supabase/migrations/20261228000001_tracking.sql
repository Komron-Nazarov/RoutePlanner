-- Delivery tracking. The seller's phone writes, a client with a code reads one order.
-- Nothing here knows the name, the phone or the landmark of a client.

create table public.tracking_orders (
    id uuid primary key,
    owner uuid not null default auth.uid() references auth.users (id) on delete cascade,
    tracking_code text not null unique check (tracking_code ~ '^[2-9A-HJKMNP-Z]{12}$'),
    status text not null check (
        status in ('accepted', 'picked_up', 'on_the_way', 'next', 'delivered', 'refused', 'postponed')
    ),
    stops_before integer check (stops_before between 0 and 500),
    arrives_at timestamptz,
    amount_dirams integer not null default 0 check (amount_dirams >= 0),
    payment_method text check (payment_method in ('cash', 'transfer')),
    shop_name text not null default '' check (char_length(shop_name) <= 60),
    shop_phone text not null default '' check (char_length(shop_phone) <= 32),
    -- The point of this one client, for their own map.
    latitude double precision check (latitude between -90 and 90),
    longitude double precision check (longitude between -180 and 180),
    keep_days integer not null default 7 check (keep_days between 1 and 30),
    updated_at timestamptz not null default now(),
    expires_at timestamptz not null default now() + interval '7 days'
);

create index tracking_orders_owner on public.tracking_orders (owner);
create index tracking_orders_expires_at on public.tracking_orders (expires_at);

create table public.tracking_positions (
    tracking_order_id uuid primary key references public.tracking_orders (id) on delete cascade,
    latitude double precision not null check (latitude between -90 and 90),
    longitude double precision not null check (longitude between -180 and 180),
    updated_at timestamptz not null default now()
);

-- Access: the owner sees and changes only own rows. Positions are written only by report_position.

alter table public.tracking_orders enable row level security;
alter table public.tracking_positions enable row level security;

revoke all on public.tracking_orders, public.tracking_positions from anon, authenticated;
grant select, delete on public.tracking_orders to authenticated;
grant insert (
    id, tracking_code, status, stops_before, arrives_at, amount_dirams, payment_method,
    shop_name, shop_phone, latitude, longitude, keep_days
) on public.tracking_orders to authenticated;
grant update (
    id, tracking_code, status, stops_before, arrives_at, amount_dirams, payment_method,
    shop_name, shop_phone, latitude, longitude, keep_days
) on public.tracking_orders to authenticated;
grant select on public.tracking_positions to authenticated;

create policy "owner reads" on public.tracking_orders
    for select to authenticated using (owner = (select auth.uid()));
create policy "owner adds" on public.tracking_orders
    for insert to authenticated with check (owner = (select auth.uid()));
create policy "owner changes" on public.tracking_orders
    for update to authenticated using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy "owner deletes" on public.tracking_orders
    for delete to authenticated using (owner = (select auth.uid()));
create policy "owner reads positions" on public.tracking_positions
    for select to authenticated using (
        exists (
            select 1 from public.tracking_orders o
            where o.id = tracking_order_id and o.owner = (select auth.uid())
        )
    );

-- The server sets the times itself, the clock of a phone can be wrong.
create function public.tracking_orders_stamp() returns trigger
language plpgsql set search_path = '' as $$
begin
    new.updated_at := now();
    -- The seller's choice counts from the end of the order. An open one waits longer.
    new.expires_at := now() + make_interval(
        days => case when new.status in ('delivered', 'refused') then new.keep_days else 30 end
    );
    return new;
end $$;

create trigger tracking_orders_stamp before insert or update on public.tracking_orders
    for each row execute function public.tracking_orders_stamp();

-- "Something changed" for the open client screen. The channel is public, so the message is empty:
-- the client asks get_tracking again. A failed signal never breaks the seller's write.
create function public.tracking_signal(code text) returns void
language plpgsql security definer set search_path = '' as $$
begin
    perform realtime.send('{}'::jsonb, 'changed', 'track:' || code, false);
exception when others then
    null;
end $$;

create function public.tracking_orders_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_op = 'DELETE' then
        perform public.tracking_signal(old.tracking_code);
        return old;
    end if;
    -- Off the road the position is erased at once.
    if new.status not in ('on_the_way', 'next') then
        delete from public.tracking_positions where tracking_order_id = new.id;
    end if;
    perform public.tracking_signal(new.tracking_code);
    return new;
end $$;

create trigger tracking_orders_changed after insert or update or delete on public.tracking_orders
    for each row execute function public.tracking_orders_changed();

-- One call moves the van for all own orders on the way. More often than every 10 seconds is ignored.
create function public.report_position(lat double precision, lon double precision) returns void
language plpgsql security definer set search_path = '' as $$
declare
    code text;
begin
    if auth.uid() is null then
        raise exception 'sign in first' using errcode = '42501';
    end if;
    for code in
        with moved as (
            insert into public.tracking_positions as p (tracking_order_id, latitude, longitude)
            select o.id, lat, lon from public.tracking_orders o
            where o.owner = auth.uid() and o.status in ('on_the_way', 'next') and o.expires_at > now()
            on conflict (tracking_order_id) do update
                set latitude = excluded.latitude, longitude = excluded.longitude, updated_at = now()
                where p.updated_at < now() - interval '10 seconds'
            returning p.tracking_order_id
        )
        select o.tracking_code from public.tracking_orders o join moved on moved.tracking_order_id = o.id
    loop
        perform public.tracking_signal(code);
    end loop;
end $$;

-- The only door for a client: one code, one order, only what the screen shows.
create function public.get_tracking(code text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    o public.tracking_orders;
    p public.tracking_positions;
begin
    select * into o from public.tracking_orders where tracking_code = upper(code);
    if not found then
        return jsonb_build_object('state', 'unknown');
    end if;
    if o.expires_at <= now() then
        return jsonb_build_object('state', 'expired');
    end if;
    if o.status in ('on_the_way', 'next') then
        select * into p from public.tracking_positions
            where tracking_order_id = o.id and updated_at > now() - interval '2 hours';
    end if;
    return jsonb_build_object(
        'state', 'ok',
        'order', jsonb_build_object(
            'status', o.status,
            'stops_before', o.stops_before,
            'arrives_at', extract(epoch from o.arrives_at),
            'amount_dirams', o.amount_dirams,
            'payment_method', o.payment_method,
            'shop_name', o.shop_name,
            'shop_phone', o.shop_phone,
            'latitude', o.latitude,
            'longitude', o.longitude,
            'updated_at', extract(epoch from o.updated_at)
        ),
        'position', case when p.tracking_order_id is null then null else jsonb_build_object(
            'latitude', p.latitude,
            'longitude', p.longitude,
            'updated_at', extract(epoch from p.updated_at)
        ) end
    );
end $$;

revoke all on function
    public.tracking_orders_stamp(), public.tracking_orders_changed(), public.tracking_signal(text),
    public.report_position(double precision, double precision), public.get_tracking(text)
    from public, anon, authenticated;
grant execute on function public.get_tracking(text) to anon, authenticated;
grant execute on function public.report_position(double precision, double precision) to authenticated;
