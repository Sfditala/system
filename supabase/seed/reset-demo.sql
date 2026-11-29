-- Reset the demo to a clean state before recording (SAMPLE DATA ONLY).
-- Clears the live log, tickets, drafts, rate limits and test bookings; reloads office-services
-- with 3 sample bookings on the next open day. Staff users are kept.
-- Also bump `memory_version` in the n8n Config node so every chat starts with an empty memory.
begin;
delete from public.events;
delete from public.rate_limits;
delete from public.booking_drafts;
delete from public.handoffs;
delete from public.bookings where customer_id in (select id from public.customers where not is_sample);
update public.customers set ai_paused = false, paused_notice_at = null;
select public.load_dataset('office-services');
commit;
