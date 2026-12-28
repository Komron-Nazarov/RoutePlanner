-- Expired orders stop opening at once, get_tracking checks the date. This job erases the rows.
-- A code stays "expired" for a day before the row goes, later it is simply unknown.

create extension if not exists pg_cron;

create function public.delete_expired_tracking() returns void
language sql security definer set search_path = '' as $$
    delete from public.tracking_orders where expires_at < now() - interval '1 day';
    -- A courier who stopped without closing the day must not stay on the map.
    delete from public.tracking_positions where updated_at < now() - interval '2 hours';
$$;

revoke all on function public.delete_expired_tracking() from public, anon, authenticated;

select cron.schedule('delete-expired-tracking', '17 * * * *', 'select public.delete_expired_tracking()');
