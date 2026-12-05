-- LOKI update 5: a sitter pass really ends when it ends. No data is touched.
-- Run once, after update 4: Supabase → SQL Editor → New query → paste this whole file → Run.
-- Safe to run more than once.
--
-- Before: once a pass ended, no new sitter could join, but a sitter who had already joined
-- could still read the dog's updates until the owner's phone closed the pass.
-- Now: an hour after a pass ends, the sitter can't read or write anything in it. The hour lets
-- the sitter's last walks finish uploading. The owner keeps access, so the sitter's logs still
-- arrive and the pass can be cleaned up.

create or replace function public.is_member(h uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (
        select 1
        from household_members m
        join households x on x.id = m.household_id
        where m.household_id = h
          and m.user_id = auth.uid()
          and (x.kind <> 'pass'
               or x.ends_at is null
               or x.ends_at > now() - interval '1 hour'
               or x.created_by = auth.uid())
    );
$$;

-- Keep the update 3 rule: only signed-in phones can call it.
revoke execute on function public.is_member(uuid) from public, anon;
grant execute on function public.is_member(uuid) to authenticated;
