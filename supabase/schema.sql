-- LOKI household sharing.
-- Paste this whole file into Supabase: SQL Editor → New query → Run.
--
-- Privacy model:
-- * People never create an account. Each phone signs in anonymously.
-- * Everything shared is encrypted on the phone before it's sent. The key travels
--   only inside the invite link, never to this server, so the server stores
--   scrambled data it cannot read.

create table if not exists public.households (
    id uuid primary key default gen_random_uuid(),
    join_code text not null,
    created_by uuid not null default auth.uid(),
    created_at timestamptz not null default now()
);

create table if not exists public.household_members (
    household_id uuid not null references public.households(id) on delete cascade,
    user_id uuid not null default auth.uid(),
    display_name text not null default '',
    joined_at timestamptz not null default now(),
    primary key (household_id, user_id)
);

create table if not exists public.records (
    id uuid primary key,
    household_id uuid not null references public.households(id) on delete cascade,
    kind text not null,               -- dog, activity, weight, vaccine
    payload text not null,            -- encrypted on the phone
    deleted boolean not null default false,
    updated_at timestamptz not null default now()
);
create index if not exists records_household_updated on public.records (household_id, updated_at);

-- The server sets the time, so phones with wrong clocks can't confuse sync.
create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
    new.updated_at := clock_timestamp();
    return new;
end $$;

drop trigger if exists records_touch on public.records;
create trigger records_touch before insert or update on public.records
for each row execute function public.touch_updated_at();

-- Membership check used by the security rules.
create or replace function public.is_member(h uuid) returns boolean
language sql stable security definer set search_path = public as $$
    select exists (select 1 from household_members where household_id = h and user_id = auth.uid());
$$;

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.records enable row level security;

drop policy if exists "members read household" on public.households;
create policy "members read household" on public.households
    for select using (public.is_member(id));

drop policy if exists "members read members" on public.household_members;
create policy "members read members" on public.household_members
    for select using (public.is_member(household_id));

drop policy if exists "leave household" on public.household_members;
create policy "leave household" on public.household_members
    for delete using (user_id = auth.uid());

drop policy if exists "members use records" on public.records;
create policy "members use records" on public.records
    for all using (public.is_member(household_id)) with check (public.is_member(household_id));

-- Start a household. Returns its id and a secret join code.
create or replace function public.create_household(display_name text default '')
returns table (id uuid, join_code text)
language plpgsql security definer set search_path = public as $$
declare
    new_id uuid;
    code text := replace(gen_random_uuid()::text, '-', '');
begin
    insert into households (join_code, created_by) values (code, auth.uid()) returning households.id into new_id;
    insert into household_members (household_id, user_id, display_name) values (new_id, auth.uid(), display_name);
    return query select new_id, code;
end $$;

-- Join with the id and code from an invite link. Returns true if it worked.
create or replace function public.join_household(h uuid, c text, display_name text default '')
returns boolean
language plpgsql security definer set search_path = public as $$
begin
    if exists (select 1 from households where households.id = h and households.join_code = c) then
        insert into household_members (household_id, user_id, display_name)
        values (h, auth.uid(), display_name)
        on conflict (household_id, user_id) do update set display_name = excluded.display_name;
        return true;
    end if;
    return false;
end $$;

grant execute on function public.create_household(text) to authenticated;
grant execute on function public.join_household(uuid, text, text) to authenticated;
