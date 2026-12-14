-- Removes the sample protests, complaints and maintenance requests created
-- by golive_demo_ops.sql (and any other row flagged is_demo on these
-- tables). Boats, comments and incident boats cascade. Real records
-- (is_demo = false) are never touched.
begin;
delete from public.incidents where is_demo;
delete from public.maintenance_requests where is_demo;
delete from public.scheduled_maintenance where is_demo;
commit;
