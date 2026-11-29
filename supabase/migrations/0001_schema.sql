-- AI Front Desk: schema
-- Principle: the model understands, the code decides. Every write goes through the
-- SECURITY DEFINER functions in 0002_functions.sql, called by n8n with the service_role key.

create extension if not exists btree_gist with schema extensions;

do $$ begin
  create type public.booking_status as enum ('confirmed', 'cancelled', 'completed', 'no_show');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.handoff_status as enum ('open', 'resolved');
exception when duplicate_object then null; end $$;

-- One row: the active business. Replaced by load_dataset().
create table if not exists public.business_info (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  dataset text not null,
  name text not null,
  type text not null,
  timezone text not null default 'Asia/Hebron',
  language_style text not null default 'Levantine Arabic (Palestinian/Jordanian), friendly and polite',
  address text,
  phone_display text,
  booking_policy text,
  cancellation_policy text,
  cancellation_min_hours int not null default 3 check (cancellation_min_hours between 0 and 168),
  payment_methods text,
  handoff_message text not null default 'تم تحويل طلبك لفريقنا، رح يتواصل معك موظف بأقرب وقت.',
  faq jsonb not null default '[]'::jsonb check (jsonb_typeof(faq) = 'array'),
  min_notice_minutes int not null default 120 check (min_notice_minutes >= 0),
  slot_step_min int not null default 30 check (slot_step_min between 5 and 240),
  booking_horizon_days int not null default 30 check (booking_horizon_days between 1 and 365)
);

create table if not exists public.services (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  name text not null,
  description text,
  duration_min int not null check (duration_min > 0 and duration_min <= 600),
  price_display text,
  bookable boolean not null default true,
  active boolean not null default true,
  aliases text not null default '',      -- extra words to match (e.g. English names)
  sort int not null default 0
);

create table if not exists public.working_hours (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  weekday smallint not null unique check (weekday between 0 and 6),  -- 0 = Sunday
  open_time time,
  close_time time,
  break_start time,
  break_end time,
  closed boolean not null default false,
  check (closed or (open_time is not null and close_time is not null and open_time < close_time)),
  check ((break_start is null) = (break_end is null)),
  check (break_start is null or break_start < break_end)
);

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  telegram_chat_id bigint not null unique,
  tg_first_name text,                 -- Telegram first name, for the dashboard feed
  full_name text,                     -- given by the customer when booking
  phone text,
  language text,
  ai_paused boolean not null default false,
  paused_notice_at timestamptz,       -- last "a human will answer" notice (max once per hour)
  last_seen_at timestamptz,
  is_sample boolean not null default false
);

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  code text not null unique,
  customer_id uuid not null references public.customers(id) on delete cascade,
  service_id uuid not null references public.services(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status public.booking_status not null default 'confirmed',
  notes text,
  reminder_sent boolean not null default false,
  cancelled_at timestamptz,
  check (ends_at > starts_at)
);

-- Double booking is impossible at the database level.
do $$ begin
  alter table public.bookings add constraint bookings_no_overlap
    exclude using gist (tstzrange(starts_at, ends_at, '[)') with &&) where (status = 'confirmed');
exception when duplicate_object or duplicate_table then null; end $$;

create index if not exists bookings_starts_idx on public.bookings (starts_at);
create index if not exists bookings_customer_idx on public.bookings (customer_id);

-- The summary shown to the customer. confirm_booking() books exactly this, nothing the model retypes.
create table if not exists public.booking_drafts (
  chat_id bigint primary key,
  created_at timestamptz not null default now(),
  service_id uuid not null references public.services(id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  full_name text not null,
  phone text not null,
  notes text,
  expires_at timestamptz not null
);

create table if not exists public.handoffs (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  reason text not null,
  summary text,
  status public.handoff_status not null default 'open',
  resolved_by text,
  resolved_at timestamptz
);
create index if not exists handoffs_status_idx on public.handoffs (status, created_at desc);

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  customer_id uuid references public.customers(id) on delete set null,
  conversation_id text,
  run_id text,                        -- n8n execution id: groups the steps of one message
  channel text check (channel in ('text', 'voice', 'image', 'staff', 'system')),
  step text not null check (step in (
    'message_received', 'voice_transcribed', 'image_described', 'intent_detected', 'info_searched',
    'availability_checked', 'summary_shown', 'booking_created', 'booking_cancelled', 'handoff_created',
    'reply_sent', 'guard_blocked', 'error')),
  detail jsonb not null default '{}'::jsonb
);
create index if not exists events_created_idx on public.events (created_at desc);
create index if not exists events_run_idx on public.events (run_id);

create table if not exists public.rate_limits (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  telegram_chat_id bigint not null,
  window_start timestamptz not null,
  count int not null default 0,
  unique (telegram_chat_id, window_start)
);

create table if not exists public.staff (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  display_name text not null,
  role text not null default 'staff' check (role in ('staff', 'admin'))
);

-- Demo datasets (office-services, clinic, salon). load_dataset(name) copies one into the live tables.
create table if not exists public.dataset_templates (
  name text primary key,
  created_at timestamptz not null default now(),
  business jsonb not null,
  services jsonb not null,
  hours jsonb not null
);
