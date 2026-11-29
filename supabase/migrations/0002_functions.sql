-- AI Front Desk: functions
-- All SECURITY DEFINER, search_path pinned, every input validated.
-- Public functions return {ok:true, data} or {ok:false, error_code, message}.

-- ---------------------------------------------------------------- helpers
create or replace function public._ok(p jsonb) returns jsonb
language sql immutable set search_path = public as $$ select jsonb_build_object('ok', true, 'data', coalesce(p, '{}'::jsonb)) $$;

create or replace function public._err(p_code text, p_msg text, p_extra jsonb default null) returns jsonb
language sql immutable set search_path = public as $$
  select jsonb_build_object('ok', false, 'error_code', p_code, 'message', p_msg)
         || case when p_extra is null then '{}'::jsonb else jsonb_build_object('data', p_extra) end
$$;

create or replace function public._tz() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select timezone from business_info order by created_at limit 1), 'Asia/Hebron')
$$;

create or replace function public._weekday_ar(p_dow int) returns text
language sql immutable set search_path = public as $$
  select (array['الأحد','الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت'])[p_dow + 1]
$$;

create or replace function public._weekday_en(p_dow int) returns text
language sql immutable set search_path = public as $$
  select (array['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'])[p_dow + 1]
$$;

-- Arabic-aware normalisation for matching service names
create or replace function public._norm(p text) returns text
language sql immutable set search_path = public as $$
  select btrim(regexp_replace(
           translate(lower(regexp_replace(coalesce(p, ''), '[ً-ْـ]', '', 'g')), 'أإآةىؤئ', 'اااهيوي'),
           '\s+', ' ', 'g'))
$$;

create or replace function public._clean_phone(p text) returns text
language sql immutable set search_path = public as $$
  select regexp_replace(translate(coalesce(p, ''), '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789'), '[\s\-\(\)\.]', '', 'g')
$$;

create or replace function public._valid_phone(p text) returns boolean
language sql immutable set search_path = public as $$ select public._clean_phone(p) ~ '^\+?[0-9]{7,15}$' $$;

create or replace function public._clean_name(p text) returns text
language sql immutable set search_path = public as $$ select btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g')) $$;

create or replace function public._valid_name(p text) returns boolean
language sql immutable set search_path = public as $$
  select char_length(public._clean_name(p)) between 2 and 80 and public._clean_name(p) !~ '[<>{}\[\]@#$%^*=_|\\/0-9]'
$$;

-- Local labels for a booking/slot
create or replace function public._slot_json(p_start timestamptz, p_end timestamptz) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'time', to_char(p_start at time zone public._tz(), 'HH24:MI'),
    'end_time', to_char(p_end at time zone public._tz(), 'HH24:MI'),
    'date', to_char(p_start at time zone public._tz(), 'YYYY-MM-DD'),
    'weekday_ar', public._weekday_ar(extract(dow from p_start at time zone public._tz())::int),
    'weekday_en', public._weekday_en(extract(dow from p_start at time zone public._tz())::int),
    'starts_at', p_start, 'ends_at', p_end)
$$;

-- All bookable start times for a service on a local date.
create or replace function public._compute_slots(p_service_id uuid, p_date date, p_ignore_bookings boolean default false)
returns table (slot_start timestamptz, slot_end timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare
  v_tz text := public._tz();
  v_dur int; v_step int := 30; v_notice int := 120;
  v_wh public.working_hours;
begin
  select duration_min into v_dur from services where id = p_service_id and active and bookable;
  if v_dur is null or p_date is null then return; end if;
  select * into v_wh from working_hours where weekday = extract(dow from p_date)::int;
  if not found or v_wh.closed then return; end if;
  select coalesce(slot_step_min, 30), coalesce(min_notice_minutes, 120) into v_step, v_notice
    from business_info order by created_at limit 1;
  v_step := coalesce(v_step, 30); v_notice := coalesce(v_notice, 120);

  return query
  select (g at time zone v_tz), ((g + make_interval(mins => v_dur)) at time zone v_tz)
  from generate_series(p_date + v_wh.open_time, p_date + v_wh.close_time - make_interval(mins => v_dur),
                       make_interval(mins => v_step)) as g
  where not (v_wh.break_start is not null
             and g < p_date + v_wh.break_end
             and g + make_interval(mins => v_dur) > p_date + v_wh.break_start)
    and (g at time zone v_tz) >= now() + make_interval(mins => v_notice)
    and (p_ignore_bookings or not exists (
          select 1 from bookings b
          where b.status = 'confirmed'
            and tstzrange(b.starts_at, b.ends_at, '[)') &&
                tstzrange(g at time zone v_tz, (g + make_interval(mins => v_dur)) at time zone v_tz, '[)')))
  order by g;
end $$;

-- Resolve a free-text service name to one active service.
create or replace function public._find_service(p_name text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  q text := public._norm(p_name);
  v_best int; v_count int; v_row record;
begin
  if char_length(q) < 2 or char_length(q) > 100 then
    return public._err('INVALID_INPUT', 'service_name is required');
  end if;
  with s as (
    select id, name, duration_min, price_display, bookable,
           public._norm(name || ' ' || aliases) as hay, public._norm(name) as n
    from services where active
  ), scored as (
    select s.*,
      case when s.n = q then 1000
           when position(q in s.hay) > 0 then 500
           when position(s.n in q) > 0 then 400
           else (select count(*) from unnest(string_to_array(q, ' ')) w
                  where char_length(regexp_replace(w, '^ال', '')) >= 3
                    and position(regexp_replace(w, '^ال', '') in s.hay) > 0)::int * 10
      end as score
    from s
  )
  select max(score), count(*) filter (where score = (select max(score) from scored))
    into v_best, v_count from scored;

  if coalesce(v_best, 0) = 0 then
    return public._err('SERVICE_NOT_FOUND', 'No matching service',
      jsonb_build_object('services', (select coalesce(jsonb_agg(name order by sort, name), '[]') from services where active)));
  end if;
  if v_count > 1 then
    return public._err('AMBIGUOUS_SERVICE', 'Several services match; ask which one',
      jsonb_build_object('options', (
        select jsonb_agg(name) from (
          select s.name from services s where s.active
          and (position(q in public._norm(s.name || ' ' || s.aliases)) > 0
               or exists (select 1 from unnest(string_to_array(q, ' ')) w
                          where char_length(regexp_replace(w, '^ال', '')) >= 3
                            and position(regexp_replace(w, '^ال', '') in public._norm(s.name || ' ' || s.aliases)) > 0))
          order by s.sort) x)));
  end if;

  with s as (
    select id, name, duration_min, price_display, bookable,
           public._norm(name || ' ' || aliases) as hay, public._norm(name) as n
    from services where active
  )
  select id, name, duration_min, price_display, bookable into v_row from s
  order by case when n = q then 1000
                when position(q in hay) > 0 then 500
                when position(n in q) > 0 then 400
                else (select count(*) from unnest(string_to_array(q, ' ')) w
                       where char_length(regexp_replace(w, '^ال', '')) >= 3
                         and position(regexp_replace(w, '^ال', '') in hay) > 0)::int * 10 end desc
  limit 1;
  return public._ok(jsonb_build_object('id', v_row.id, 'name', v_row.name, 'duration_min', v_row.duration_min,
                                       'price_display', v_row.price_display, 'bookable', v_row.bookable));
end $$;

-- ---------------------------------------------------------------- rate limit
create or replace function public.check_rate_limit(p_chat_id bigint) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_limit constant int := 20;
  v_window timestamptz := date_bin('10 minutes', now(), timestamptz '2000-01-01');
  v_count int;
begin
  if p_chat_id is null then return public._err('INVALID_INPUT', 'chat_id is required'); end if;
  insert into rate_limits (telegram_chat_id, window_start, count) values (p_chat_id, v_window, 1)
  on conflict (telegram_chat_id, window_start) do update set count = rate_limits.count + 1
  returning count into v_count;
  delete from rate_limits where window_start < now() - interval '1 day';
  return public._ok(jsonb_build_object('allowed', v_count <= v_limit, 'count', v_count, 'limit', v_limit,
    'first_block', v_count = v_limit + 1, 'window_minutes', 10));
end $$;

-- ---------------------------------------------------------------- events
create or replace function public.log_event(p_chat_id bigint, p_step text, p_detail jsonb default '{}'::jsonb,
                                            p_run_id text default null, p_channel text default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_cust uuid; v_detail jsonb := coalesce(p_detail, '{}'::jsonb);
begin
  if p_step is null or p_step not in ('message_received', 'voice_transcribed', 'image_described', 'intent_detected',
      'info_searched', 'availability_checked', 'summary_shown', 'booking_created', 'booking_cancelled',
      'handoff_created', 'reply_sent', 'guard_blocked', 'error') then
    return public._err('INVALID_STEP', 'Unknown step');
  end if;
  if jsonb_typeof(v_detail) <> 'object' then v_detail := jsonb_build_object('value', v_detail); end if;
  if octet_length(v_detail::text) > 4000 then
    v_detail := jsonb_build_object('truncated', true, 'preview', left(v_detail::text, 1000));
  end if;
  if p_channel is not null and p_channel not in ('text', 'voice', 'image', 'staff', 'system') then p_channel := null; end if;
  select id into v_cust from customers where telegram_chat_id = p_chat_id;
  insert into events (customer_id, conversation_id, run_id, channel, step, detail)
  values (v_cust, p_chat_id::text, left(p_run_id, 64), p_channel, p_step, v_detail);
  return public._ok('{}'::jsonb);
end $$;

-- ---------------------------------------------------------------- start of every message
-- Upserts the customer, applies the rate limit, logs message_received/guard_blocked,
-- and returns the context the agent needs (local date, calendar, pending summary, pause state).
create or replace function public.begin_message(p_chat_id bigint, p_first_name text, p_language text,
                                                p_channel text, p_preview text, p_run_id text,
                                                p_block_reason text default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_cust public.customers;
  v_rate jsonb;
  v_tz text := public._tz();
  v_today date := (now() at time zone public._tz())::date;
  v_route text; v_notice boolean := false;
  v_biz public.business_info;
  v_draft jsonb;
begin
  if p_chat_id is null or p_chat_id <= 0 then return public._err('INVALID_INPUT', 'private chat_id required'); end if;

  insert into customers (telegram_chat_id, tg_first_name, language, last_seen_at)
  values (p_chat_id, left(public._clean_name(p_first_name), 60), left(p_language, 10), now())
  on conflict (telegram_chat_id) do update
    set tg_first_name = coalesce(excluded.tg_first_name, customers.tg_first_name),
        language = coalesce(excluded.language, customers.language),
        last_seen_at = now()
  returning * into v_cust;

  v_rate := public.check_rate_limit(p_chat_id) -> 'data';

  perform public.log_event(p_chat_id, 'message_received',
    jsonb_build_object('preview', left(coalesce(p_preview, ''), 120), 'ai_paused', v_cust.ai_paused), p_run_id, p_channel);

  if not (v_rate ->> 'allowed')::boolean then
    v_route := case when (v_rate ->> 'first_block')::boolean then 'reply_only' else 'drop' end;
    perform public.log_event(p_chat_id, 'guard_blocked', jsonb_build_object('reason', 'rate_limit', 'count', v_rate -> 'count'), p_run_id, p_channel);
    return public._ok(jsonb_build_object('route', v_route, 'reason', 'rate_limit'));
  end if;

  if p_block_reason is not null then
    perform public.log_event(p_chat_id, 'guard_blocked', jsonb_build_object('reason', left(p_block_reason, 60)), p_run_id, p_channel);
    return public._ok(jsonb_build_object('route', 'reply_only', 'reason', p_block_reason));
  end if;

  if v_cust.ai_paused then
    if v_cust.paused_notice_at is null or v_cust.paused_notice_at < now() - interval '1 hour' then
      update customers set paused_notice_at = now() where id = v_cust.id;
      v_notice := true;
    end if;
    perform public.log_event(p_chat_id, 'guard_blocked', jsonb_build_object('reason', 'ai_paused', 'notice_sent', v_notice), p_run_id, p_channel);
    return public._ok(jsonb_build_object('route', case when v_notice then 'reply_only' else 'drop' end, 'reason', 'ai_paused'));
  end if;

  select * into v_biz from business_info order by created_at limit 1;

  select jsonb_build_object('service', s.name, 'full_name', d.full_name, 'phone', d.phone) || public._slot_json(d.starts_at, d.ends_at)
    into v_draft
  from booking_drafts d join services s on s.id = d.service_id
  where d.chat_id = p_chat_id and d.expires_at > now();

  return public._ok(jsonb_build_object(
    'route', 'proceed',
    'customer', jsonb_build_object('first_name', v_cust.tg_first_name, 'full_name', v_cust.full_name,
                                   'phone', v_cust.phone, 'returning', v_cust.created_at < now() - interval '1 minute'),
    'business', jsonb_build_object('name', v_biz.name, 'type', v_biz.type, 'language_style', v_biz.language_style, 'timezone', v_tz),
    'now_local', to_char(now() at time zone v_tz, 'YYYY-MM-DD HH24:MI'),
    'today', v_today,
    'weekday_ar', public._weekday_ar(extract(dow from v_today)::int),
    'weekday_en', public._weekday_en(extract(dow from v_today)::int),
    'calendar', (select jsonb_agg(jsonb_build_object(
                    'date', d::date, 'weekday_ar', public._weekday_ar(extract(dow from d)::int),
                    'weekday_en', public._weekday_en(extract(dow from d)::int),
                    'note', case (d::date - v_today) when 0 then 'اليوم / today' when 1 then 'بكرا / tomorrow'
                                                     when 2 then 'بعد بكرا / day after tomorrow' else null end,
                    'closed', coalesce((select closed from working_hours w where w.weekday = extract(dow from d)::int), true))
                    order by d)
                 from generate_series(v_today, v_today + 13, interval '1 day') d),
    'pending_summary', v_draft));
end $$;

-- ---------------------------------------------------------------- information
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
    'working_hours', (select jsonb_agg(jsonb_build_object(
        'weekday_ar', public._weekday_ar(weekday), 'weekday_en', public._weekday_en(weekday), 'closed', closed,
        'open', to_char(open_time, 'HH24:MI'), 'close', to_char(close_time, 'HH24:MI'),
        'break', case when break_start is null then null else to_char(break_start, 'HH24:MI') || '-' || to_char(break_end, 'HH24:MI') end)
        order by (weekday + 1) % 7) from working_hours)));
end $$;

create or replace function public.list_services() returns jsonb
language sql stable security definer set search_path = public as $$
  select public._ok(jsonb_build_object('services', coalesce(jsonb_agg(jsonb_build_object(
    'name', name, 'description', description, 'duration_min', duration_min,
    'price', price_display, 'bookable', bookable) order by sort, name), '[]'::jsonb)))
  from services where active
$$;

-- ---------------------------------------------------------------- availability
create or replace function public.get_available_slots(p_service_id uuid, p_date date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_svc public.services; v_today date := (now() at time zone public._tz())::date;
  v_horizon int; v_total int; v_every int; v_slots jsonb; v_wh public.working_hours; v_next jsonb;
begin
  if p_service_id is null or p_date is null then return public._err('INVALID_INPUT', 'service and date are required'); end if;
  select * into v_svc from services where id = p_service_id and active;
  if not found then return public._err('SERVICE_NOT_FOUND', 'Unknown service'); end if;
  if not v_svc.bookable then return public._err('NOT_BOOKABLE', 'This service is not booked online; offer a human'); end if;
  if p_date < v_today then return public._err('DATE_IN_PAST', 'That date has passed'); end if;
  select coalesce(booking_horizon_days, 30) into v_horizon from business_info order by created_at limit 1;
  if p_date > v_today + coalesce(v_horizon, 30) then
    return public._err('DATE_TOO_FAR', format('Bookings open up to %s days ahead', coalesce(v_horizon, 30)));
  end if;

  select count(*) into v_total from public._compute_slots(p_service_id, p_date);
  v_every := greatest(1, ceil(v_total / 8.0)::int);
  select coalesce(jsonb_agg(public._slot_json(slot_start, slot_end) order by slot_start), '[]'::jsonb) into v_slots
  from (select slot_start, slot_end, row_number() over (order by slot_start) rn
        from public._compute_slots(p_service_id, p_date)) x
  where v_total <= 8 or rn in (select 1 + floor(k * (v_total - 1) / 7.0)::int from generate_series(0, 7) k);

  select * into v_wh from working_hours where weekday = extract(dow from p_date)::int;

  if jsonb_array_length(v_slots) = 0 then
    select coalesce(jsonb_agg(e), '[]') into v_next from (
      select jsonb_build_object('date', d, 'weekday_ar', public._weekday_ar(extract(dow from d)::int),
                                'first_time', to_char(f at time zone public._tz(), 'HH24:MI')) e
      from (select d::date as d, (select min(slot_start) from public._compute_slots(p_service_id, d::date)) f
            from generate_series(p_date + 1, p_date + 14, interval '1 day') d) y
      where f is not null and d <= v_today + coalesce(v_horizon, 30)
      order by d limit 3) z;
  end if;

  return public._ok(jsonb_build_object(
    'service', v_svc.name, 'duration_min', v_svc.duration_min, 'price', v_svc.price_display,
    'date', p_date, 'weekday_ar', public._weekday_ar(extract(dow from p_date)::int),
    'weekday_en', public._weekday_en(extract(dow from p_date)::int),
    'closed', coalesce(v_wh.closed, true),
    'slots', v_slots, 'total_free', v_total,
    'next_available_dates', coalesce(v_next, '[]'::jsonb)));
end $$;

-- ---------------------------------------------------------------- bookings
create or replace function public._new_code() returns text
language plpgsql volatile security definer set search_path = public as $$
declare v text; alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  loop
    v := 'FD-' || (select string_agg(substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1), '')
                   from generate_series(1, 4));
    exit when not exists (select 1 from bookings where code = v);
  end loop;
  return v;
end $$;

create or replace function public.create_booking(p_chat_id bigint, p_service_id uuid, p_starts_at timestamptz,
                                                 p_full_name text, p_phone text, p_notes text, p_confirmed boolean) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_svc public.services; v_cust uuid; v_end timestamptz; v_code text; v_id uuid;
  v_name text := public._clean_name(p_full_name); v_phone text := public._clean_phone(p_phone);
  v_local date;
begin
  if p_confirmed is distinct from true then
    return public._err('NOT_CONFIRMED', 'The customer has not confirmed the summary');
  end if;
  if p_chat_id is null or p_chat_id <= 0 then return public._err('INVALID_INPUT', 'chat_id required'); end if;
  if not public._valid_name(v_name) then return public._err('INVALID_NAME', 'Name must be 2-80 letters'); end if;
  if not public._valid_phone(v_phone) then return public._err('INVALID_PHONE', 'Phone must be 7-15 digits, optional +'); end if;
  if char_length(coalesce(p_notes, '')) > 300 then return public._err('INVALID_INPUT', 'Notes too long'); end if;
  select * into v_svc from services where id = p_service_id and active;
  if not found then return public._err('SERVICE_NOT_FOUND', 'Unknown service'); end if;
  if not v_svc.bookable then return public._err('NOT_BOOKABLE', 'This service is not booked online'); end if;
  if p_starts_at is null then return public._err('INVALID_INPUT', 'start time required'); end if;

  v_local := (p_starts_at at time zone public._tz())::date;
  if not exists (select 1 from public._compute_slots(p_service_id, v_local, true) s where s.slot_start = p_starts_at) then
    return public._err('INVALID_SLOT', 'Not a valid start time (hours, break, notice or horizon)');
  end if;
  v_end := p_starts_at + make_interval(mins => v_svc.duration_min);

  insert into customers (telegram_chat_id, full_name, phone, last_seen_at)
  values (p_chat_id, v_name, v_phone, now())
  on conflict (telegram_chat_id) do update set full_name = excluded.full_name, phone = excluded.phone, last_seen_at = now()
  returning id into v_cust;

  if (select count(*) from bookings where customer_id = v_cust and status = 'confirmed' and starts_at > now()) >= 3 then
    return public._err('TOO_MANY_BOOKINGS', 'Max 3 upcoming bookings per customer');
  end if;

  v_code := public._new_code();
  begin
    insert into bookings (code, customer_id, service_id, starts_at, ends_at, status, notes)
    values (v_code, v_cust, p_service_id, p_starts_at, v_end, 'confirmed', nullif(btrim(coalesce(p_notes, '')), ''))
    returning id into v_id;
  exception when exclusion_violation then
    return public._err('SLOT_TAKEN', 'That time was just taken');
  end;

  return public._ok(jsonb_build_object('code', v_code, 'service', v_svc.name, 'price', v_svc.price_display,
    'full_name', v_name, 'phone', v_phone) || public._slot_json(p_starts_at, v_end));
end $$;

-- Validates everything and stores the summary the customer must confirm.
create or replace function public.prepare_booking(p_chat_id bigint, p_service_name text, p_date text, p_time text,
                                                  p_full_name text, p_phone text, p_notes text default null) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_svc jsonb; v_sid uuid; v_date date; v_time time; v_start timestamptz; v_end timestamptz;
  v_name text := public._clean_name(p_full_name); v_phone text := public._clean_phone(p_phone);
  v_alts jsonb; v_free boolean; v_valid boolean;
begin
  if p_chat_id is null or p_chat_id <= 0 then return public._err('INVALID_INPUT', 'chat_id required'); end if;
  v_svc := public._find_service(p_service_name);
  if not (v_svc ->> 'ok')::boolean then return v_svc; end if;
  v_sid := (v_svc -> 'data' ->> 'id')::uuid;
  if not (v_svc -> 'data' ->> 'bookable')::boolean then return public._err('NOT_BOOKABLE', 'This service is not booked online; offer a human'); end if;

  if coalesce(p_date, '') !~ '^\d{4}-\d{2}-\d{2}$' then return public._err('INVALID_DATE', 'date must be YYYY-MM-DD'); end if;
  begin v_date := p_date::date; exception when others then return public._err('INVALID_DATE', 'date must be YYYY-MM-DD'); end;
  if coalesce(p_time, '') !~ '^\d{1,2}:\d{2}$' then return public._err('INVALID_TIME', 'time must be HH:MM (24h) from the slots list'); end if;
  begin v_time := p_time::time; exception when others then return public._err('INVALID_TIME', 'time must be HH:MM'); end;

  if not public._valid_name(v_name) then return public._err('INVALID_NAME', 'Ask for the full name (2-80 letters)'); end if;
  if not public._valid_phone(v_phone) then return public._err('INVALID_PHONE', 'Ask for a valid phone number (7-15 digits)'); end if;
  if char_length(coalesce(p_notes, '')) > 300 then return public._err('INVALID_INPUT', 'Notes too long'); end if;

  v_start := (v_date + v_time) at time zone public._tz();
  v_end := v_start + make_interval(mins => (v_svc -> 'data' ->> 'duration_min')::int);
  v_valid := exists (select 1 from public._compute_slots(v_sid, v_date, true) s where s.slot_start = v_start);
  v_free := exists (select 1 from public._compute_slots(v_sid, v_date, false) s where s.slot_start = v_start);

  if not v_free then
    v_alts := public.get_available_slots(v_sid, v_date);
    return public._err(case when v_valid then 'SLOT_TAKEN' else 'INVALID_SLOT' end,
      case when v_valid then 'That time is already booked; offer the alternatives'
           else 'Not an available time; offer the alternatives' end,
      jsonb_build_object('alternatives', coalesce(v_alts -> 'data', v_alts)));
  end if;

  insert into booking_drafts (chat_id, service_id, starts_at, ends_at, full_name, phone, notes, expires_at)
  values (p_chat_id, v_sid, v_start, v_end, v_name, v_phone, nullif(btrim(coalesce(p_notes, '')), ''), now() + interval '30 minutes')
  on conflict (chat_id) do update set service_id = excluded.service_id, starts_at = excluded.starts_at, ends_at = excluded.ends_at,
    full_name = excluded.full_name, phone = excluded.phone, notes = excluded.notes, expires_at = excluded.expires_at, created_at = now();

  return public._ok(jsonb_build_object('service', v_svc -> 'data' ->> 'name', 'price', v_svc -> 'data' ->> 'price_display',
    'full_name', v_name, 'phone', v_phone, 'notes', p_notes, 'status', 'awaiting_confirmation',
    'next_step', 'Show this exact summary and ask «نأكد؟». Book only after a clear yes.')
    || public._slot_json(v_start, v_end));
end $$;

-- Books the stored summary. The model cannot change any detail at this point.
create or replace function public.confirm_booking(p_chat_id bigint, p_confirmed boolean) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_d public.booking_drafts; v_res jsonb; v_date date;
begin
  if p_confirmed is distinct from true then return public._err('NOT_CONFIRMED', 'The customer has not confirmed'); end if;
  select * into v_d from booking_drafts where chat_id = p_chat_id and expires_at > now();
  if not found then
    return public._err('NO_PENDING_SUMMARY', 'No summary to confirm (or it expired). Prepare the summary again.');
  end if;
  v_res := public.create_booking(p_chat_id, v_d.service_id, v_d.starts_at, v_d.full_name, v_d.phone, v_d.notes, true);
  if (v_res ->> 'ok')::boolean or v_res ->> 'error_code' in ('SLOT_TAKEN', 'INVALID_SLOT') then
    delete from booking_drafts where chat_id = p_chat_id;
  end if;
  if v_res ->> 'error_code' in ('SLOT_TAKEN', 'INVALID_SLOT') then
    v_date := (v_d.starts_at at time zone public._tz())::date;
    v_res := v_res || jsonb_build_object('data', jsonb_build_object('alternatives',
               public.get_available_slots(v_d.service_id, v_date) -> 'data'));
  end if;
  return v_res;
end $$;

create or replace function public.discard_booking_draft(p_chat_id bigint) returns jsonb
language sql volatile security definer set search_path = public as $$
  with d as (delete from booking_drafts where chat_id = p_chat_id returning 1)
  select public._ok(jsonb_build_object('discarded', (select count(*) from d) > 0))
$$;

create or replace function public.list_my_bookings(p_chat_id bigint) returns jsonb
language sql stable security definer set search_path = public as $$
  select public._ok(jsonb_build_object('bookings', coalesce(jsonb_agg(
           jsonb_build_object('code', b.code, 'service', s.name, 'status', b.status) || public._slot_json(b.starts_at, b.ends_at)
           order by b.starts_at), '[]'::jsonb)))
  from bookings b join customers c on c.id = b.customer_id join services s on s.id = b.service_id
  where c.telegram_chat_id = p_chat_id and b.status = 'confirmed' and b.starts_at > now()
$$;

create or replace function public.cancel_booking(p_chat_id bigint, p_code text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_b record; v_min int; v_policy text; v_code text := upper(btrim(coalesce(p_code, '')));
begin
  if p_chat_id is null then return public._err('INVALID_INPUT', 'chat_id required'); end if;
  if v_code !~ '^FD-[A-Z0-9]{4}$' then return public._err('INVALID_CODE', 'Booking code looks like FD-7K2Q'); end if;
  select b.*, s.name as service_name into v_b
  from bookings b join customers c on c.id = b.customer_id join services s on s.id = b.service_id
  where b.code = v_code and c.telegram_chat_id = p_chat_id;
  -- Same answer whether the code does not exist or belongs to someone else.
  if not found then return public._err('NOT_FOUND', 'No booking with this code for this customer'); end if;
  if v_b.status <> 'confirmed' then return public._err('NOT_ACTIVE', 'This booking is already ' || v_b.status); end if;
  if v_b.starts_at <= now() then return public._err('PAST', 'This booking has already started'); end if;
  select cancellation_min_hours, cancellation_policy into v_min, v_policy from business_info order by created_at limit 1;
  if v_b.starts_at < now() + make_interval(hours => coalesce(v_min, 0)) then
    return public._err('TOO_LATE', 'Too late to cancel online; offer a human', jsonb_build_object('policy', v_policy));
  end if;
  update bookings set status = 'cancelled', cancelled_at = now() where id = v_b.id;
  return public._ok(jsonb_build_object('code', v_code, 'service', v_b.service_name, 'status', 'cancelled')
                    || public._slot_json(v_b.starts_at, v_b.ends_at));
end $$;

-- ---------------------------------------------------------------- handoffs
create or replace function public.create_handoff(p_chat_id bigint, p_reason text, p_summary text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_cust public.customers; v_id uuid; v_reason text := lower(btrim(coalesce(p_reason, ''))); v_msg text; v_existing boolean := false;
begin
  if p_chat_id is null or p_chat_id <= 0 then return public._err('INVALID_INPUT', 'chat_id required'); end if;
  if v_reason not in ('customer_request', 'complaint', 'sensitive', 'payment_dispute', 'repeated_failure', 'unknown_answer', 'other') then
    v_reason := 'other';
  end if;
  insert into customers (telegram_chat_id, last_seen_at) values (p_chat_id, now())
  on conflict (telegram_chat_id) do update set last_seen_at = now() returning * into v_cust;

  select id into v_id from handoffs where customer_id = v_cust.id and status = 'open' order by created_at desc limit 1;
  if v_id is null then
    insert into handoffs (customer_id, reason, summary) values (v_cust.id, v_reason, left(coalesce(p_summary, ''), 1000)) returning id into v_id;
  else
    v_existing := true;
    update handoffs set summary = left(coalesce(p_summary, ''), 1000) where id = v_id;
  end if;
  update customers set ai_paused = true, paused_notice_at = now() where id = v_cust.id;
  select handoff_message into v_msg from business_info order by created_at limit 1;
  return public._ok(jsonb_build_object('handoff_id', v_id, 'already_open', v_existing, 'reason', v_reason,
    'summary', left(coalesce(p_summary, ''), 1000), 'handoff_message', coalesce(v_msg, 'تم تحويل طلبك لفريقنا.'),
    'customer', jsonb_build_object('first_name', v_cust.tg_first_name, 'full_name', v_cust.full_name, 'phone', v_cust.phone)));
end $$;

create or replace function public.handoff_target(p_handoff_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select public._ok(jsonb_build_object('chat_id', c.telegram_chat_id, 'status', h.status, 'first_name', c.tg_first_name, 'is_sample', c.is_sample))
     from handoffs h join customers c on c.id = h.customer_id where h.id = p_handoff_id),
    public._err('NOT_FOUND', 'Unknown handoff'))
$$;

create or replace function public.resolve_handoff(p_handoff_id uuid, p_resolved_by text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare v_h public.handoffs; v_chat bigint;
begin
  select * into v_h from handoffs where id = p_handoff_id;
  if not found then return public._err('NOT_FOUND', 'Unknown handoff'); end if;
  update handoffs set status = 'resolved', resolved_by = left(coalesce(nullif(btrim(p_resolved_by), ''), 'staff'), 80),
                      resolved_at = coalesce(resolved_at, now())
  where id = p_handoff_id;
  update customers set ai_paused = false
  where id = v_h.customer_id and not exists (select 1 from handoffs where customer_id = v_h.customer_id and status = 'open');
  select telegram_chat_id into v_chat from customers where id = v_h.customer_id;
  return public._ok(jsonb_build_object('handoff_id', p_handoff_id, 'chat_id', v_chat,
    'ai_paused', (select ai_paused from customers where id = v_h.customer_id)));
end $$;

-- ---------------------------------------------------------------- the single entry point for agent tools
-- Dispatches a tool call and logs its pipeline event in the same transaction.
create or replace function public.run_tool(p_chat_id bigint, p_action text, p_args jsonb, p_run_id text, p_channel text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  a jsonb := coalesce(p_args, '{}'::jsonb);
  v_res jsonb; v_step text; v_intent text; v_svc jsonb; v_date date; v_detail jsonb;
begin
  if p_chat_id is null or p_chat_id <= 0 then return public._err('INVALID_INPUT', 'chat_id required'); end if;

  case p_action
    when 'get_business_info' then v_res := public.get_business_info(); v_step := 'info_searched'; v_intent := 'inquiry';
    when 'list_services' then v_res := public.list_services(); v_step := 'info_searched'; v_intent := 'inquiry';
    when 'check_availability' then
      v_step := 'availability_checked'; v_intent := 'booking';
      v_svc := public._find_service(a ->> 'service_name');
      if not (v_svc ->> 'ok')::boolean then v_res := v_svc;
      elsif coalesce(a ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$' then v_res := public._err('INVALID_DATE', 'date must be YYYY-MM-DD');
      else
        begin v_date := (a ->> 'date')::date; exception when others then v_date := null; end;
        if v_date is null then v_res := public._err('INVALID_DATE', 'date must be YYYY-MM-DD');
        else v_res := public.get_available_slots((v_svc -> 'data' ->> 'id')::uuid, v_date); end if;
      end if;
    when 'prepare_booking' then
      v_step := 'summary_shown'; v_intent := 'booking';
      v_res := public.prepare_booking(p_chat_id, a ->> 'service_name', a ->> 'date', a ->> 'time',
                                      a ->> 'full_name', a ->> 'phone', a ->> 'notes');
    when 'confirm_booking' then
      v_step := 'booking_created'; v_intent := 'booking';
      v_res := public.confirm_booking(p_chat_id, coalesce((a ->> 'confirmed')::boolean, false));
    when 'discard_booking_draft' then v_res := public.discard_booking_draft(p_chat_id); v_step := null; v_intent := 'booking';
    when 'list_my_bookings' then v_res := public.list_my_bookings(p_chat_id); v_step := 'info_searched'; v_intent := 'my_bookings';
    when 'cancel_booking' then v_res := public.cancel_booking(p_chat_id, a ->> 'code'); v_step := 'booking_cancelled'; v_intent := 'cancel';
    when 'request_human' then v_res := public.create_handoff(p_chat_id, a ->> 'reason', a ->> 'summary'); v_step := 'handoff_created'; v_intent := 'handoff';
    else return public._err('UNKNOWN_ACTION', 'Unknown tool');
  end case;

  -- first tool of this message → the intent is now known
  if p_run_id is not null and not exists (select 1 from events where run_id = p_run_id and step = 'intent_detected') then
    perform public.log_event(p_chat_id, 'intent_detected', jsonb_build_object('intent', v_intent, 'tool', p_action), p_run_id, p_channel);
  end if;

  v_detail := jsonb_build_object('tool', p_action, 'ok', (v_res ->> 'ok')::boolean, 'error_code', v_res ->> 'error_code');
  if v_step = 'availability_checked' and (v_res ->> 'ok')::boolean then
    v_detail := v_detail || jsonb_build_object('service', v_res -> 'data' ->> 'service', 'date', v_res -> 'data' ->> 'date',
                                               'free', jsonb_array_length(v_res -> 'data' -> 'slots'));
  elsif v_step in ('summary_shown', 'booking_created', 'booking_cancelled') and (v_res ->> 'ok')::boolean then
    v_detail := v_detail || jsonb_build_object('service', v_res -> 'data' ->> 'service', 'date', v_res -> 'data' ->> 'date',
                                               'time', v_res -> 'data' ->> 'time', 'code', v_res -> 'data' ->> 'code');
  elsif v_step = 'handoff_created' and (v_res ->> 'ok')::boolean then
    v_detail := v_detail || jsonb_build_object('reason', v_res -> 'data' ->> 'reason');
  elsif p_action in ('get_business_info', 'list_services', 'list_my_bookings') then
    v_detail := v_detail || jsonb_build_object('source', p_action);
  end if;

  -- a failed write is logged as info/availability, not as "booked"
  if v_step in ('booking_created', 'booking_cancelled', 'summary_shown', 'handoff_created') and not (v_res ->> 'ok')::boolean then
    v_step := case when v_res ->> 'error_code' in ('SLOT_TAKEN', 'INVALID_SLOT') then 'availability_checked' else 'error' end;
  end if;
  if v_step is not null then perform public.log_event(p_chat_id, v_step, v_detail, p_run_id, p_channel); end if;

  return v_res;
end $$;

-- End of every handled message.
create or replace function public.finish_message(p_chat_id bigint, p_run_id text, p_channel text, p_reply_preview text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_run_id is not null and not exists (select 1 from events where run_id = p_run_id and step = 'intent_detected') then
    perform public.log_event(p_chat_id, 'intent_detected', jsonb_build_object('intent', 'chat'), p_run_id, p_channel);
  end if;
  perform public.log_event(p_chat_id, 'reply_sent', jsonb_build_object('preview', left(coalesce(p_reply_preview, ''), 140)), p_run_id, p_channel);
  return public._ok('{}'::jsonb);
end $$;

-- ---------------------------------------------------------------- reminders & digest
create or replace function public.due_reminders() returns jsonb
language sql stable security definer set search_path = public as $$
  select public._ok(jsonb_build_object('reminders', coalesce(jsonb_agg(
    jsonb_build_object('booking_id', b.id, 'chat_id', c.telegram_chat_id, 'code', b.code, 'service', s.name,
                       'full_name', c.full_name, 'business', (select name from business_info order by created_at limit 1))
    || public._slot_json(b.starts_at, b.ends_at) order by b.starts_at), '[]'::jsonb)))
  from bookings b join customers c on c.id = b.customer_id join services s on s.id = b.service_id
  where b.status = 'confirmed' and not b.reminder_sent and not c.is_sample
    and b.starts_at between now() + interval '20 hours' and now() + interval '28 hours'
$$;

create or replace function public.mark_reminder_sent(p_booking_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
begin
  update bookings set reminder_sent = true where id = p_booking_id;
  if not found then return public._err('NOT_FOUND', 'Unknown booking'); end if;
  return public._ok('{}'::jsonb);
end $$;

create or replace function public.bookings_digest(p_date date default null) returns jsonb
language sql stable security definer set search_path = public as $$
  with d as (select coalesce(p_date, (now() at time zone public._tz())::date + 1) as day)
  select public._ok(jsonb_build_object('date', (select day from d),
    'weekday_ar', public._weekday_ar(extract(dow from (select day from d))::int),
    'bookings', coalesce(jsonb_agg(jsonb_build_object('code', b.code, 'service', s.name, 'full_name', c.full_name, 'phone', c.phone,
                                                      'time', to_char(b.starts_at at time zone public._tz(), 'HH24:MI'))
                                   order by b.starts_at), '[]'::jsonb)))
  from bookings b join customers c on c.id = b.customer_id join services s on s.id = b.service_id
  where b.status = 'confirmed' and (b.starts_at at time zone public._tz())::date = (select day from d)
$$;

-- ---------------------------------------------------------------- datasets
create or replace function public.load_dataset(p_name text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  t public.dataset_templates; v_cust uuid; v_day date; v_svc record; v_slot record; i int := 0;
  v_samples jsonb := '[{"chat":900000001,"name":"سارة أحمد (عينة)","phone":"0599000001"},
                       {"chat":900000002,"name":"محمد خليل (عينة)","phone":"0599000002"},
                       {"chat":900000003,"name":"ليان يوسف (عينة)","phone":"0599000003"}]';
  s jsonb;
begin
  select * into t from dataset_templates where name = p_name;
  if not found then
    return public._err('UNKNOWN_DATASET', 'Use one of: ' || coalesce((select string_agg(name, ', ' order by name) from dataset_templates), '(none loaded)'));
  end if;

  delete from booking_drafts;
  delete from bookings where customer_id in (select id from customers where is_sample);
  delete from handoffs where customer_id in (select id from customers where is_sample);
  delete from customers where is_sample;
  -- keep services that real bookings point to, but hide them
  update services set active = false, bookable = false;
  delete from services where id not in (select service_id from bookings);

  delete from business_info;
  delete from working_hours;

  insert into business_info (dataset, name, type, timezone, language_style, address, phone_display, booking_policy,
                             cancellation_policy, cancellation_min_hours, payment_methods, handoff_message, faq)
  select p_name, b ->> 'name', b ->> 'type', coalesce(b ->> 'timezone', 'Asia/Hebron'),
         coalesce(b ->> 'language_style', 'Levantine Arabic (Palestinian/Jordanian), friendly and polite'), b ->> 'address',
         b ->> 'phone_display', b ->> 'booking_policy', b ->> 'cancellation_policy', coalesce((b ->> 'cancellation_min_hours')::int, 3),
         b ->> 'payment_methods', coalesce(b ->> 'handoff_message', 'تم تحويل طلبك لفريقنا، رح يتواصل معك موظف بأقرب وقت.'),
         coalesce(b -> 'faq', '[]')
  from (select t.business as b) x;

  insert into services (name, description, duration_min, price_display, bookable, active, aliases, sort)
  select e ->> 'name', e ->> 'description', (e ->> 'duration_min')::int, e ->> 'price_display',
         coalesce((e ->> 'bookable')::boolean, true), true, coalesce(e ->> 'aliases', ''), ord::int
  from jsonb_array_elements(t.services) with ordinality as x(e, ord);

  insert into working_hours (weekday, open_time, close_time, break_start, break_end, closed)
  select (e ->> 'weekday')::smallint, (e ->> 'open')::time, (e ->> 'close')::time,
         (e ->> 'break_start')::time, (e ->> 'break_end')::time, coalesce((e ->> 'closed')::boolean, false)
  from jsonb_array_elements(t.hours) e;

  -- 3 sample bookings on the next open day (tomorrow if open)
  select d::date into v_day
  from generate_series((now() at time zone public._tz())::date + 1, (now() at time zone public._tz())::date + 8, interval '1 day') d
  where exists (select 1 from working_hours w where w.weekday = extract(dow from d)::int and not w.closed)
  order by d limit 1;

  for s in select * from jsonb_array_elements(v_samples) loop
    insert into customers (telegram_chat_id, tg_first_name, full_name, phone, is_sample)
    values ((s ->> 'chat')::bigint, split_part(s ->> 'name', ' ', 1), s ->> 'name', s ->> 'phone', true)
    returning id into v_cust;
    select id, duration_min into v_svc from services where active and bookable order by sort offset (i % 3) limit 1;
    if v_svc.id is null then
      select id, duration_min into v_svc from services where active and bookable order by sort limit 1;
    end if;
    select * into v_slot from public._compute_slots(v_svc.id, v_day) order by slot_start offset (i * 3) limit 1;
    if v_slot.slot_start is not null then
      insert into bookings (code, customer_id, service_id, starts_at, ends_at, notes)
      values (public._new_code(), v_cust, v_svc.id, v_slot.slot_start, v_slot.slot_end, 'بيانات تجريبية / sample data');
    end if;
    i := i + 1;
  end loop;

  return public._ok(jsonb_build_object('dataset', p_name, 'services', (select count(*) from services where active),
                                       'sample_day', v_day, 'sample_bookings', (select count(*) from bookings b join customers c on c.id = b.customer_id where c.is_sample)));
end $$;
