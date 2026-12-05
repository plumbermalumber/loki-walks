-- LOKI update 4: live household updates. No data is touched.
-- Run once, after update 3: Supabase → SQL Editor → New query → paste this whole file → Run.
-- Safe to run more than once.

-- Lets the server tap the other phones the moment a record changes, while LOKI is open.
-- The tap only reaches phones in the same household (the same rules as reading records),
-- and the records themselves stay encrypted.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'records'
  ) then
    alter publication supabase_realtime add table public.records;
  end if;
end $$;
