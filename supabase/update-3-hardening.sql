-- LOKI update 3: tighter server rules. Nothing in the app changes, and no data is touched.
-- Run once, after update 2: Supabase → SQL Editor → New query → paste this whole file → Run.
-- Safe to run more than once.

-- 1. Only signed-in phones can call LOKI's server functions.
-- Postgres lets everyone (including the public "anon" key) call new functions unless told
-- otherwise. LOKI always signs in first, so nothing it does needs the public access.
revoke execute on function public.is_member(uuid) from public, anon;
revoke execute on function public.create_household(text) from public, anon;
revoke execute on function public.join_household(uuid, text, text) from public, anon;
revoke execute on function public.create_pass(text, timestamptz) from public, anon;
revoke execute on function public.set_pass_end(uuid, timestamptz) from public, anon;
revoke execute on function public.remove_member(uuid, uuid) from public, anon;
revoke execute on function public.close_household(uuid) from public, anon;

grant execute on function public.is_member(uuid) to authenticated;
grant execute on function public.create_household(text) to authenticated;
grant execute on function public.join_household(uuid, text, text) to authenticated;
grant execute on function public.create_pass(text, timestamptz) to authenticated;
grant execute on function public.set_pass_end(uuid, timestamptz) to authenticated;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
grant execute on function public.close_household(uuid) to authenticated;

-- 2. Size limits, so no one can stuff the database with huge rows.
-- Generous: a dog with a photo is well under 1 MB once encrypted. Existing rows aren't checked.
alter table public.records drop constraint if exists records_payload_size;
alter table public.records add constraint records_payload_size check (length(payload) <= 4000000) not valid;
alter table public.records drop constraint if exists records_kind_size;
alter table public.records add constraint records_kind_size check (length(kind) <= 32) not valid;
alter table public.household_members drop constraint if exists members_name_size;
alter table public.household_members add constraint members_name_size check (length(display_name) <= 1000) not valid;
