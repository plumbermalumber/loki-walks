-- LOKI update 2: sitter passes, and removing someone from a household.
-- Run once, after schema.sql: Supabase → SQL Editor → New query → paste this whole file → Run.
-- Safe to run more than once.

-- A household is either a home (partners, family) or a sitter pass for one dog.
alter table public.households add column if not exists kind text not null default 'home';
-- When a sitter pass ends. Empty for homes.
alter table public.households add column if not exists ends_at timestamptz;

-- Start a sitter pass that ends at a set time. Returns its id and a secret join code.
create or replace function public.create_pass(display_name text, ends timestamptz)
returns table (id uuid, join_code text)
language plpgsql security definer set search_path = public as $$
declare
    new_id uuid;
    code text := replace(gen_random_uuid()::text, '-', '');
begin
    insert into households (join_code, created_by, kind, ends_at)
    values (code, auth.uid(), 'pass', ends) returning households.id into new_id;
    insert into household_members (household_id, user_id, display_name) values (new_id, auth.uid(), display_name);
    return query select new_id, code;
end $$;

-- The owner can end a pass early (or change when it ends).
create or replace function public.set_pass_end(h uuid, ends timestamptz)
returns void
language plpgsql security definer set search_path = public as $$
begin
    update households set ends_at = ends where id = h and created_by = auth.uid() and kind = 'pass';
end $$;

-- Remove someone from a household you started. Their phone stops getting updates right away,
-- and the old invite stops working. Returns the new join code for future invites.
create or replace function public.remove_member(h uuid, member uuid)
returns text
language plpgsql security definer set search_path = public as $$
declare
    code text := replace(gen_random_uuid()::text, '-', '');
begin
    if not exists (select 1 from households where id = h and created_by = auth.uid()) then
        raise exception 'Only the person who started sharing can remove people.';
    end if;
    if member = auth.uid() then
        raise exception 'Use Stop sharing to leave.';
    end if;
    delete from household_members where household_id = h and user_id = member;
    update households set join_code = code where id = h;
    return code;
end $$;

-- Delete a household or pass you started, with everything stored for it.
create or replace function public.close_household(h uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
    delete from households where id = h and created_by = auth.uid();
end $$;

-- Joining: same as before, but an ended sitter pass can't be joined.
create or replace function public.join_household(h uuid, c text, display_name text default '')
returns boolean
language plpgsql security definer set search_path = public as $$
begin
    if exists (select 1 from households
               where households.id = h and households.join_code = c
                 and not (households.kind = 'pass' and households.ends_at is not null and households.ends_at <= now())) then
        insert into household_members (household_id, user_id, display_name)
        values (h, auth.uid(), display_name)
        on conflict (household_id, user_id) do update set display_name = excluded.display_name;
        return true;
    end if;
    return false;
end $$;

grant execute on function public.create_pass(text, timestamptz) to authenticated;
grant execute on function public.set_pass_end(uuid, timestamptz) to authenticated;
grant execute on function public.remove_member(uuid, uuid) to authenticated;
grant execute on function public.close_household(uuid) to authenticated;
