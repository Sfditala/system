-- get_business_info also returns the services, so one call gives the agent every fact (incl. FAQ).
create or replace function public.get_business_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_biz public.business_info;
begin
  select * into v_biz from business_info order by created_at limit 1;
  if not found then return public._err('NO_BUSINESS', 'Business information is not configured'); end if;
  return public._ok(jsonb_build_object(
    'name', v_biz.name, 'type', v_biz.type, 'address', v_biz.address, 'phone', v_biz.phone_display,
    'booking_policy', v_biz.booking_policy, 'cancellation_policy', v_biz.cancellation_policy,
    'payment_methods', v_biz.payment_methods, 'faq', v_biz.faq, 'timezone', v_biz.timezone,
    'services', public.list_services() -> 'data' -> 'services',
    'working_hours', (select jsonb_agg(jsonb_build_object(
        'weekday_ar', public._weekday_ar(weekday), 'weekday_en', public._weekday_en(weekday), 'closed', closed,
        'open', to_char(open_time, 'HH24:MI'), 'close', to_char(close_time, 'HH24:MI'),
        'break', case when break_start is null then null else to_char(break_start, 'HH24:MI') || '-' || to_char(break_end, 'HH24:MI') end)
        order by (weekday + 1) % 7) from working_hours)));
end $$;
revoke execute on function public.get_business_info() from public, anon, authenticated;
