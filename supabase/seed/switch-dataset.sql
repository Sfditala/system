-- Switch the active demo dataset (SAMPLE DATA).
-- Truncates and reloads business_info / services / working_hours from dataset_templates,
-- and recreates 3 sample bookings on the next open day. Real customer bookings are kept.
--
-- psql:               psql "$DATABASE_URL" -v name=salon -f supabase/seed/switch-dataset.sql
-- Supabase SQL editor: select public.load_dataset('salon');   -- or 'office-services' / 'clinic'
--
-- No workflow edit is needed: the agent reads everything through the tools on every message.

select public.load_dataset(:'name');
