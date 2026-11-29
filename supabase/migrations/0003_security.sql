-- AI Front Desk: security
-- RLS on every table. anon gets nothing. Staff (rows in public.staff) may read everything
-- and may only update handoffs.status/resolved_* and customers.ai_paused.

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff where user_id = auth.uid())
$$;

do $$
declare t text;
begin
  foreach t in array array['business_info', 'services', 'working_hours', 'customers', 'bookings', 'booking_drafts',
                           'handoffs', 'events', 'rate_limits', 'staff', 'dataset_templates'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated, public', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('drop policy if exists staff_read on public.%I', t);
    execute format('create policy staff_read on public.%I for select to authenticated using (public.is_staff())', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- Column-level: staff may change only these columns.
grant update (status, resolved_by, resolved_at) on public.handoffs to authenticated;
grant update (ai_paused) on public.customers to authenticated;

drop policy if exists staff_update on public.handoffs;
create policy staff_update on public.handoffs for update to authenticated using (public.is_staff()) with check (public.is_staff());
drop policy if exists staff_update on public.customers;
create policy staff_update on public.customers for update to authenticated using (public.is_staff()) with check (public.is_staff());

-- Functions: only the service role (n8n) may call them; staff may call is_staff().
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to service_role;
grant execute on function public.is_staff() to authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from anon;

-- Realtime for the dashboard (respects RLS: staff only)
do $$
declare t text;
begin
  foreach t in array array['events', 'bookings', 'handoffs'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
