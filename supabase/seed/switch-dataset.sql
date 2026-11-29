-- Reload the business data (SAMPLE DATA) from public.dataset_templates.
-- Resets business_info / services / working_hours and recreates 3 sample bookings on the next open day.
-- Real customer bookings are kept.
--
-- psql:                psql "$DATABASE_URL" -v name=office-services -f supabase/seed/switch-dataset.sql
-- Supabase SQL editor: select public.load_dataset('office-services');
--
-- To add another business later: insert a row into dataset_templates (same JSON shape as
-- office-services.sql) and load it by name. No workflow change is needed.

select public.load_dataset(:'name');
