-- LOKI update 6: let signed-in phones use the sharing tables. No data is touched.
-- Run once: Supabase → SQL Editor → New query → paste this whole file → Run.
-- Safe to run more than once.
--
-- Newer Supabase projects no longer give apps access to new tables automatically, so every
-- read of households, household_members and records was refused (403). These lines give that
-- access to signed-in phones only. The security rules (row level security) still decide
-- which rows each phone can see: only its own households, and only while it's a member.
-- The public "anon" role gets nothing.

grant usage on schema public to authenticated;

grant select on public.households to authenticated;
grant select, delete on public.household_members to authenticated;
grant select, insert, update, delete on public.records to authenticated;

revoke all on public.households from anon;
revoke all on public.household_members from anon;
revoke all on public.records from anon;

-- The rules stay on.
alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.records enable row level security;

-- LOKI's server functions: signed-in phones only (same as update 3).
grant execute on function public.is_member(uuid) to authenticated;
grant execute on function public.create_household(text) to authenticated;
grant execute on function public.join_household(uuid, text, text) to authenticated;
grant execute on function public.create_pass(text, timestamptz) to authenticated;
grant execute on function public.set_pass_end(uuid, timestamptz) to authenticated;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
grant execute on function public.close_household(uuid) to authenticated;
