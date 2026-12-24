-- Our Home: setup. Paste all of this into Supabase > SQL Editor and press Run.

-- 1) Tables
create table if not exists public.homes (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'Our home' check (char_length(name) <= 40),
  invite_code text not null unique default upper(substr(encode(extensions.gen_random_bytes(8), 'hex'), 1, 8)),
  created_at timestamptz not null default now()
);

create table if not exists public.members (
  home_id uuid not null references public.homes on delete cascade,
  user_id uuid not null unique references auth.users on delete cascade default auth.uid(),
  display_name text not null default '' check (char_length(display_name) <= 30),
  joined_at timestamptz not null default now(),
  primary key (home_id, user_id)
);

create table if not exists public.memories (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes on delete cascade,
  created_by uuid default auth.uid() references auth.users on delete set null,
  happened_on date not null default current_date,
  caption text not null default '' check (char_length(caption) <= 300),
  photo_path text,
  created_at timestamptz not null default now()
);

create table if not exists public.plans (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes on delete cascade,
  created_by uuid default auth.uid() references auth.users on delete set null,
  title text not null check (char_length(title) between 1 and 120),
  plan_date date,
  plan_time time,
  done boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.date_ideas (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes on delete cascade,
  created_by uuid default auth.uid() references auth.users on delete set null,
  idea text not null check (char_length(idea) between 1 and 120),
  created_at timestamptz not null default now()
);

create table if not exists public.items (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes on delete cascade,
  created_by uuid default auth.uid() references auth.users on delete set null,
  kind text not null check (kind in ('grocery', 'chore')),
  text text not null check (char_length(text) between 1 and 120),
  assignee uuid references auth.users on delete set null,
  done boolean not null default false,
  done_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists memories_home on public.memories (home_id, happened_on desc);
create index if not exists plans_home on public.plans (home_id, plan_date);
create index if not exists ideas_home on public.date_ideas (home_id);
create index if not exists items_home on public.items (home_id, kind);

-- 2) Who belongs where
create or replace function public.is_member(h uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.members m where m.home_id = h and m.user_id = (select auth.uid()))
$$;

-- photos are stored as <home id>/<file>, so check the folder name
create or replace function public.is_member_path(p text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare f text := split_part(p, '/', 1);
begin
  if f !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return false; end if;
  return public.is_member(f::uuid);
end $$;

-- start a home (you), or join one with its code (your boyfriend). A home holds two people.
create or replace function public.create_home(home_name text, my_name text) returns public.homes
language plpgsql security definer set search_path = '' as $$
declare h public.homes;
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  if exists (select 1 from public.members where user_id = auth.uid()) then raise exception 'You already have a home'; end if;
  insert into public.homes (name) values (coalesce(nullif(trim(home_name), ''), 'Our home')) returning * into h;
  insert into public.members (home_id, user_id, display_name) values (h.id, auth.uid(), left(coalesce(trim(my_name), ''), 30));
  return h;
end $$;

create or replace function public.join_home(code text, my_name text) returns public.homes
language plpgsql security definer set search_path = '' as $$
declare h public.homes;
begin
  if auth.uid() is null then raise exception 'Please sign in first'; end if;
  if exists (select 1 from public.members where user_id = auth.uid()) then raise exception 'You already have a home'; end if;
  select * into h from public.homes where invite_code = upper(trim(code)) for update;
  if h.id is null then raise exception 'That code doesn''t match a home'; end if;
  if (select count(*) from public.members where home_id = h.id) >= 2 then raise exception 'This home already has two people'; end if;
  insert into public.members (home_id, user_id, display_name) values (h.id, auth.uid(), left(coalesce(trim(my_name), ''), 30));
  return h;
end $$;

-- 3) The lock: only the two of you can see or change your home's things
alter table public.homes enable row level security;
alter table public.members enable row level security;
alter table public.memories enable row level security;
alter table public.plans enable row level security;
alter table public.date_ideas enable row level security;
alter table public.items enable row level security;

drop policy if exists "members see home" on public.homes;
create policy "members see home" on public.homes for select to authenticated using (public.is_member(id));
drop policy if exists "members rename home" on public.homes;
create policy "members rename home" on public.homes for update to authenticated using (public.is_member(id)) with check (public.is_member(id));

drop policy if exists "members see members" on public.members;
create policy "members see members" on public.members for select to authenticated using (public.is_member(home_id));
drop policy if exists "change own name" on public.members;
create policy "change own name" on public.members for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

do $$
declare t text;
begin
  foreach t in array array['memories', 'plans', 'date_ideas', 'items'] loop
    execute format('drop policy if exists "home members" on public.%I', t);
    execute format('create policy "home members" on public.%I for all to authenticated using (public.is_member(home_id)) with check (public.is_member(home_id))', t);
  end loop;
end $$;

revoke all on public.homes, public.members, public.memories, public.plans, public.date_ideas, public.items from anon;
grant select, update (name) on public.homes to authenticated;
grant select, update (display_name) on public.members to authenticated;
grant select, insert, update, delete on public.memories, public.plans, public.date_ideas, public.items to authenticated;
revoke execute on function public.create_home(text, text), public.join_home(text, text), public.is_member(uuid), public.is_member_path(text) from public, anon;
grant execute on function public.create_home(text, text), public.join_home(text, text), public.is_member(uuid), public.is_member_path(text) to authenticated;

-- 4) Live updates on both phones
do $$
declare t text;
begin
  foreach t in array array['memories', 'plans', 'date_ideas', 'items', 'members', 'homes'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- 5) A private photo album (5 MB per photo, pictures only)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('memories', 'memories', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "home photos read" on storage.objects;
create policy "home photos read" on storage.objects for select to authenticated using (bucket_id = 'memories' and public.is_member_path(name));
drop policy if exists "home photos add" on storage.objects;
create policy "home photos add" on storage.objects for insert to authenticated with check (bucket_id = 'memories' and public.is_member_path(name));
drop policy if exists "home photos change" on storage.objects;
create policy "home photos change" on storage.objects for update to authenticated using (bucket_id = 'memories' and public.is_member_path(name)) with check (bucket_id = 'memories' and public.is_member_path(name));
drop policy if exists "home photos remove" on storage.objects;
create policy "home photos remove" on storage.objects for delete to authenticated using (bucket_id = 'memories' and public.is_member_path(name));

-- 6) A cat for each of you
alter table public.members add column if not exists cat_name text not null default '' check (char_length(cat_name) <= 20);
alter table public.members add column if not exists cat_coat text not null default '' check (cat_coat in ('', 'black', 'ginger', 'grey', 'cream', 'white'));
grant update (display_name, cat_name, cat_coat) on public.members to authenticated;
-- 7) Up to 4 photos per memory
alter table public.memories add column if not exists photo_paths text[] not null default '{}';
alter table public.memories drop constraint if exists memories_photo_paths_max;
alter table public.memories add constraint memories_photo_paths_max check (cardinality(photo_paths) <= 4);
update public.memories set photo_paths = array[photo_path] where photo_path is not null and cardinality(photo_paths) = 0;
-- 8) One note each per memory
create table if not exists public.memory_notes (
  id uuid primary key default gen_random_uuid(),
  memory_id uuid not null references public.memories on delete cascade,
  home_id uuid not null references public.homes on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  updated_at timestamptz not null default now(),
  unique (memory_id, user_id)
);
create index if not exists memory_notes_home on public.memory_notes (home_id);
alter table public.memory_notes enable row level security;
drop policy if exists "notes read" on public.memory_notes;
create policy "notes read" on public.memory_notes for select to authenticated using (public.is_member(home_id));
drop policy if exists "notes write own" on public.memory_notes;
create policy "notes write own" on public.memory_notes for insert to authenticated
  with check (user_id = (select auth.uid()) and public.is_member(home_id) and exists (select 1 from public.memories m where m.id = memory_id and m.home_id = memory_notes.home_id));
drop policy if exists "notes change own" on public.memory_notes;
create policy "notes change own" on public.memory_notes for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and public.is_member(home_id) and exists (select 1 from public.memories m where m.id = memory_id and m.home_id = memory_notes.home_id));
drop policy if exists "notes remove own" on public.memory_notes;
create policy "notes remove own" on public.memory_notes for delete to authenticated using (user_id = (select auth.uid()));
revoke all on public.memory_notes from anon;
grant select, insert, update, delete on public.memory_notes to authenticated;
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'memory_notes') then
    alter publication supabase_realtime add table public.memory_notes;
  end if;
end $$;

-- 9. repeating plans 🔁
alter table public.plans add column if not exists repeat text;
alter table public.plans add column if not exists repeat_until date;
alter table public.plans add column if not exists done_dates date[] not null default '{}';
alter table public.plans add column if not exists skip_dates date[] not null default '{}';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'plans_repeat_ok') then
    alter table public.plans add constraint plans_repeat_ok check (
      (repeat is null or (repeat in ('weekly', 'biweekly', 'monthly', 'yearly') and plan_date is not null))
      and (repeat_until is null or repeat_until >= plan_date)
      and cardinality(done_dates) <= 2000 and cardinality(skip_dates) <= 2000);
  end if;
end $$;
notify pgrst, 'reload schema';

-- 10. memories made from a plan 📸
-- a memory can point at the plan it came from, so the calendar shows them as one
alter table public.memories add column if not exists plan_id uuid references public.plans (id) on delete set null;
create index if not exists memories_plan on public.memories (plan_id);
notify pgrst, 'reload schema';

select 'All set! 🏡' as result;
