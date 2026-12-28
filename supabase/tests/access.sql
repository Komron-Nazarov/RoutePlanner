-- Who can see and change what. Any failed check stops the script.
\set ON_ERROR_STOP on
\set QUIET on
set client_min_messages = warning;

create schema test;
grant usage on schema test to anon, authenticated;
create function test.ok(passed boolean, name text) returns void language plpgsql as $$
begin
    if passed is not true then raise exception 'FAILED: %', name; end if;
    raise info 'ok: %', name;
end $$;
-- Runs a statement and expects it to be refused.
create function test.refused(statement text, name text) returns void language plpgsql as $$
begin
    begin
        execute statement;
    exception when insufficient_privilege or check_violation or unique_violation then
        raise info 'ok: %', name;
        return;
    end;
    raise exception 'FAILED: % (was allowed)', name;
end $$;
create function test.rows(statement text) returns bigint language plpgsql as $$
declare n bigint;
begin
    execute statement;
    get diagnostics n = row_count;
    return n;
end $$;

insert into auth.users values ('aaaaaaaa-0000-0000-0000-000000000000'), ('bbbbbbbb-0000-0000-0000-000000000000');

-- Seller A publishes three orders.
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000000';
insert into public.tracking_orders (id, tracking_code, status, stops_before, amount_dirams, shop_name, shop_phone, latitude, longitude) values
    ('00000000-0000-0000-0000-000000000001', 'AAAA2222BBBB', 'next', 0, 24000, 'Rason', '+992', 38.57, 68.78),
    ('00000000-0000-0000-0000-000000000002', 'CCCC3333DDDD', 'on_the_way', 1, 5000, 'Rason', '+992', 38.58, 68.79),
    ('00000000-0000-0000-0000-000000000003', 'EEEE4444FFFF', 'accepted', 2, 7000, 'Rason', '+992', 38.59, 68.80);
select test.ok((select count(*) = 3 from public.tracking_orders), 'seller reads own orders');
select public.report_position(38.5, 68.7);
select test.ok((select count(*) = 2 from public.tracking_positions), 'position goes only to orders on the way');
select public.report_position(38.6, 68.8);
select test.ok((select count(*) = 2 from public.tracking_positions where latitude = 38.5), 'position is not taken more often than in 10 seconds');
select test.refused($$insert into public.tracking_positions values ('00000000-0000-0000-0000-000000000003', 1, 1)$$, 'seller cannot write a position past the function');
select test.refused($$insert into public.tracking_orders (id, tracking_code, status, owner) values (gen_random_uuid(), 'GGGG5555HHHH', 'next', 'bbbbbbbb-0000-0000-0000-000000000000')$$, 'seller cannot choose the owner');
select test.refused($$update public.tracking_orders set expires_at = now() + interval '1 year'$$, 'seller cannot choose the deletion date');
select test.refused($$insert into public.tracking_orders (id, tracking_code, status) values (gen_random_uuid(), 'SHORT', 'next')$$, 'short code is refused');
select test.refused($$insert into public.tracking_orders (id, tracking_code, status) values (gen_random_uuid(), 'AAAA2222BBBB', 'next')$$, 'code is unique');
select test.refused($$update public.tracking_orders set shop_name = repeat('x', 61)$$, 'long texts are refused');
select test.refused($$select public.delete_expired_tracking()$$, 'seller cannot run the cleanup');

-- Seller B cannot reach them.
set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-000000000000';
select test.ok((select count(*) = 0 from public.tracking_orders), 'another seller sees no orders');
select test.ok((select count(*) = 0 from public.tracking_positions), 'another seller sees no positions');
select test.ok(test.rows($$update public.tracking_orders set status = 'refused'$$) = 0, 'another seller changes nothing');
select test.ok(test.rows($$delete from public.tracking_orders$$) = 0, 'another seller deletes nothing');
select test.refused($$insert into public.tracking_orders (id, tracking_code, status) values ('00000000-0000-0000-0000-000000000001', 'JJJJ6666KKKK', 'next') on conflict (id) do update set status = 'refused'$$, 'another seller cannot take over an order');
select public.report_position(1, 1);
reset role;
select test.ok((select count(*) = 0 from public.tracking_positions where latitude = 1), 'another seller does not move the van');

-- A client without a login.
set role anon;
set request.jwt.claim.sub = '';
select test.refused('select * from public.tracking_orders', 'client cannot read the table of orders');
select test.refused('select * from public.tracking_positions', 'client cannot read the table of positions');
select test.refused('select public.report_position(1, 1)', 'client cannot send a position');
select test.refused($$select public.tracking_signal('AAAA2222BBBB')$$, 'client cannot send signals');
select test.ok(public.get_tracking('ZZZZ9999ZZZZ') = '{"state": "unknown"}', 'wrong code');
select test.ok(public.get_tracking('%') = '{"state": "unknown"}', 'pattern instead of a code');
select test.ok(public.get_tracking(null) = '{"state": "unknown"}', 'empty code');
select test.ok(public.get_tracking('aaaa2222bbbb') -> 'order' ->> 'amount_dirams' = '24000', 'client reads the order by code');
select test.ok((public.get_tracking('AAAA2222BBBB') -> 'position' ->> 'latitude')::float = 38.5, 'client sees the van');
select test.ok(public.get_tracking('EEEE4444FFFF') -> 'position' = 'null', 'no van before the order is on the way');
select test.ok((select array_agg(k order by k) from jsonb_object_keys(public.get_tracking('AAAA2222BBBB') -> 'order') k)
    = array['amount_dirams','arrives_at','latitude','longitude','payment_method','shop_name','shop_phone','status','stops_before','updated_at'],
    'client gets only the listed fields');

-- After the delivery.
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000000';
update public.tracking_orders set status = 'delivered', payment_method = 'cash' where tracking_code = 'AAAA2222BBBB';
update public.tracking_orders set status = 'postponed' where tracking_code = 'CCCC3333DDDD';
select test.ok((select count(*) = 0 from public.tracking_positions), 'positions are erased with the status');
select public.report_position(38.6, 68.8);
select test.ok((select count(*) = 0 from public.tracking_positions), 'no position after the delivery');
reset role;
select test.ok((select bool_and(payload = '{}' and event = 'changed' and not private and topic like 'track:%') and count(*) > 0 from realtime.sent), 'signals carry no data');

-- Expiry.
select test.ok((select expires_at between now() + interval '6 days' and now() + interval '8 days' from public.tracking_orders where status = 'delivered'), 'closed order is kept for 7 days by default');
select test.ok((select bool_and(expires_at > now() + interval '29 days') from public.tracking_orders where status <> 'delivered'), 'open order is kept for 30 days');
alter table public.tracking_orders disable trigger user;
update public.tracking_orders set expires_at = now() - interval '1 minute' where tracking_code = 'AAAA2222BBBB';
update public.tracking_orders set expires_at = now() - interval '2 days' where tracking_code = 'CCCC3333DDDD';
alter table public.tracking_orders enable trigger user;
set role anon;
select test.ok(public.get_tracking('AAAA2222BBBB') = '{"state": "expired"}', 'expired order does not open');
reset role;
select public.delete_expired_tracking();
select test.ok((select count(*) = 2 from public.tracking_orders), 'cleanup removes only old rows');

-- A broken signal must not stop the seller.
drop function realtime.send(jsonb, text, text, boolean);
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000000';
update public.tracking_orders set status = 'on_the_way' where tracking_code = 'EEEE4444FFFF';
select test.ok((select status = 'on_the_way' from public.tracking_orders where tracking_code = 'EEEE4444FFFF'), 'write works without realtime');
select test.ok(test.rows('delete from public.tracking_orders') = 2, 'seller deletes everything');
reset role;
\echo all checks passed
