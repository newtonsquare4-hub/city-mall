-- Mova Profile Production Migration
-- Real data only, no mocks. Handles profiles, follows, notifications, support_requests, avatars bucket, RLS, realtime, triggers.

-- Extensions
create extension if not exists "pgcrypto";

-- ============================================================
-- 1. PROFILES TABLE (linked to auth.users)
-- ============================================================
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  display_name text,
  bio text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_profiles_username on public.profiles (username);
create index if not exists idx_profiles_updated on public.profiles (updated_at);

-- updated_at trigger
create or replace function public.handle_profiles_updated() returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
drop trigger if exists trg_profiles_updated on public.profiles;
create trigger trg_profiles_updated before update on public.profiles
  for each row execute function public.handle_profiles_updated();

-- Auto-create profile on new auth user
create or replace function public.handle_new_user_profile() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name, username)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    lower(regexp_replace(split_part(new.email, '@', 1), '[^a-z0-9_]', '', 'g'))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;
drop trigger if exists trg_new_user_profile on auth.users;
create trigger trg_new_user_profile after insert on auth.users
  for each row execute function public.handle_new_user_profile();

-- Backfill existing users without profile
insert into public.profiles (id, display_name)
select u.id, coalesce(u.raw_user_meta_data->>'full_name', split_part(u.email, '@', 1))
from auth.users u left join public.profiles p on p.id = u.id
where p.id is null
on conflict (id) do nothing;

alter table public.profiles enable row level security;

drop policy if exists "profiles public read" on public.profiles;
create policy "profiles public read" on public.profiles
  for select using (true);

drop policy if exists "profiles owner insert" on public.profiles;
create policy "profiles owner insert" on public.profiles
  for insert with check (auth.uid() = id);

drop policy if exists "profiles owner update" on public.profiles;
create policy "profiles owner update" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "profiles owner delete" on public.profiles;
create policy "profiles owner delete" on public.profiles
  for delete using (auth.uid() = id);

-- ============================================================
-- 2. FOLLOWS TABLE
-- ============================================================
create table if not exists public.follows (
  id uuid primary key default gen_random_uuid(),
  follower_id uuid not null references auth.users(id) on delete cascade,
  following_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint follows_self_check check (follower_id <> following_id),
  unique(follower_id, following_id)
);
create index if not exists idx_follows_follower on public.follows (follower_id);
create index if not exists idx_follows_following on public.follows (following_id);
create index if not exists idx_follows_pair on public.follows (follower_id, following_id);

alter table public.follows enable row level security;

drop policy if exists "follows can read" on public.follows;
create policy "follows can read" on public.follows
  for select using (auth.role() = 'authenticated');

drop policy if exists "follows owner insert" on public.follows;
create policy "follows owner insert" on public.follows
  for insert with check (auth.uid() = follower_id and follower_id <> following_id);

drop policy if exists "follows owner delete" on public.follows;
create policy "follows owner delete" on public.follows
  for delete using (auth.uid() = follower_id);

-- ============================================================
-- 3. NOTIFICATIONS TABLE
-- ============================================================
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid not null references auth.users(id) on delete cascade,
  type text not null check (type in ('follow','message','like','comment','product')),
  reference_id uuid,
  message text,
  read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_notifications_recipient_read on public.notifications (recipient_id, read, created_at desc);
create index if not exists idx_notifications_created on public.notifications (created_at desc);

alter table public.notifications enable row level security;

drop policy if exists "notifications owner read" on public.notifications;
create policy "notifications owner read" on public.notifications
  for select using (auth.uid() = recipient_id);

drop policy if exists "notifications owner update" on public.notifications;
create policy "notifications owner update" on public.notifications
  for update using (auth.uid() = recipient_id) with check (auth.uid() = recipient_id);

drop policy if exists "notifications owner delete" on public.notifications;
create policy "notifications owner delete" on public.notifications
  for delete using (auth.uid() = recipient_id);

-- Insert allowed via security definer functions/triggers only; no direct insert policy for client
-- But allow authenticated to insert via app logic if needed (guarded by type)
drop policy if exists "notifications authenticated insert" on public.notifications;
create policy "notifications authenticated insert" on public.notifications
  for insert with check (auth.uid() = actor_id and auth.uid() <> recipient_id);

-- ============================================================
-- 4. SUPPORT_REQUESTS TABLE
-- ============================================================
create table if not exists public.support_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category text not null,
  message text not null check (char_length(message) >= 10),
  created_at timestamptz not null default now()
);
create index if not exists idx_support_user on public.support_requests (user_id);

alter table public.support_requests enable row level security;

drop policy if exists "support owner insert" on public.support_requests;
create policy "support owner insert" on public.support_requests
  for insert with check (auth.uid() = user_id);

drop policy if exists "support owner read" on public.support_requests;
create policy "support owner read" on public.support_requests
  for select using (auth.uid() = user_id);

-- ============================================================
-- 5. PRODUCTS RLS FIX (ensure owner can delete own)
-- ============================================================
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='products') then
    alter table public.products enable row level security;
    -- Allow public read
    drop policy if exists "products public read" on public.products;
    create policy "products public read" on public.products for select using (true);
    -- Owner can insert
    drop policy if exists "products owner insert" on public.products;
    create policy "products owner insert" on public.products for insert with check (auth.uid() = user_id);
    -- Owner can update
    drop policy if exists "products owner update" on public.products;
    create policy "products owner update" on public.products for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
    -- Owner can delete
    drop policy if exists "products owner delete" on public.products;
    create policy "products owner delete" on public.products for delete using (auth.uid() = user_id);
  end if;
end $$;

-- Clean stale saves when product deleted
create or replace function public.cleanup_saved_products_on_product_delete() returns trigger language plpgsql as $$
begin
  delete from public.saved_products where product_id = old.id;
  delete from public.saves where product_id = old.id;
  return old;
exception when undefined_table then
  return old;
end;
$$;
drop trigger if exists trg_cleanup_saved_on_product_delete on public.products;
create trigger trg_cleanup_saved_on_product_delete after delete on public.products
  for each row execute function public.cleanup_saved_products_on_product_delete();

-- ============================================================
-- 6. SAVED_PRODUCTS RLS (both possible table names)
-- ============================================================
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='saved_products') then
    alter table public.saved_products enable row level security;
    drop policy if exists "saved_products owner read" on public.saved_products;
    create policy "saved_products owner read" on public.saved_products for select using (auth.uid() = user_id);
    drop policy if exists "saved_products owner insert" on public.saved_products;
    create policy "saved_products owner insert" on public.saved_products for insert with check (auth.uid() = user_id);
    drop policy if exists "saved_products owner delete" on public.saved_products;
    create policy "saved_products owner delete" on public.saved_products for delete using (auth.uid() = user_id);
  end if;
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='saves') then
    alter table public.saves enable row level security;
    drop policy if exists "saves owner read" on public.saves;
    create policy "saves owner read" on public.saves for select using (auth.uid() = user_id);
    drop policy if exists "saves owner insert" on public.saves;
    create policy "saves owner insert" on public.saves for insert with check (auth.uid() = user_id);
    drop policy if exists "saves owner delete" on public.saves;
    create policy "saves owner delete" on public.saves for delete using (auth.uid() = user_id);
  end if;
end $$;

-- ============================================================
-- 7. NOTIFICATION TRIGGERS (Follow + Message)
-- ============================================================
-- Follow notification (only on insert, not on delete)
create or replace function public.notify_on_follow() returns trigger language plpgsql security definer set search_path = public as $$
declare
  actor_name text;
begin
  select coalesce(display_name, username, 'Someone') into actor_name from public.profiles where id = new.follower_id;
  -- Avoid duplicate follow notification within 1 hour
  if exists (select 1 from public.notifications where recipient_id = new.following_id and actor_id = new.follower_id and type='follow' and created_at > now() - interval '1 hour') then
    return new;
  end if;
  insert into public.notifications (recipient_id, actor_id, type, reference_id, message)
  values (new.following_id, new.follower_id, 'follow', new.id, actor_name || ' followed you');
  return new;
end;
$$;
drop trigger if exists trg_notify_follow on public.follows;
create trigger trg_notify_follow after insert on public.follows
  for each row execute function public.notify_on_follow();

-- Message notification (threaded messages via conversation_id)
create or replace function public.notify_on_message() returns trigger language plpgsql security definer set search_path = public as $$
declare
  other_user uuid;
  actor_name text;
begin
  -- Only for conversation messages
  if new.conversation_id is null then
    -- legacy direct message via receiver_id
    if new.receiver_id is not null and new.receiver_id <> new.sender_id then
      select coalesce(display_name, username, 'Someone') into actor_name from public.profiles where id = new.sender_id;
      if not exists (select 1 from public.notifications where recipient_id = new.receiver_id and type='message' and reference_id = new.id) then
        insert into public.notifications (recipient_id, actor_id, type, reference_id, message)
        values (new.receiver_id, new.sender_id, 'message', new.id, actor_name || ' sent you a message');
      end if;
    end if;
    return new;
  end if;
  -- Threaded: notify each other participant
  select coalesce(display_name, username, 'Someone') into actor_name from public.profiles where id = new.sender_id;
  for other_user in select user_id from public.conversation_participants where conversation_id = new.conversation_id and user_id <> new.sender_id
  loop
    if not exists (select 1 from public.notifications where recipient_id = other_user and type='message' and reference_id = new.id) then
      insert into public.notifications (recipient_id, actor_id, type, reference_id, message)
      values (other_user, new.sender_id, 'message', new.id, actor_name || ' sent you a message');
    end if;
  end loop;
  return new;
end;
$$;
drop trigger if exists trg_notify_message on public.messages;
create trigger trg_notify_message after insert on public.messages
  for each row execute function public.notify_on_message();

-- ============================================================
-- 8. STORAGE BUCKET FOR AVATARS
-- ============================================================
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do update set public = true;

-- Storage policies for avatars
drop policy if exists "avatars public read" on storage.objects;
create policy "avatars public read" on storage.objects
  for select using (bucket_id = 'avatars');

drop policy if exists "avatars authenticated upload" on storage.objects;
create policy "avatars authenticated upload" on storage.objects
  for insert with check (bucket_id = 'avatars' and auth.role() = 'authenticated');

drop policy if exists "avatars owner update" on storage.objects;
create policy "avatars owner update" on storage.objects
  for update using (bucket_id = 'avatars' and auth.role() = 'authenticated')
  with check (bucket_id = 'avatars' and auth.role() = 'authenticated');

drop policy if exists "avatars owner delete" on storage.objects;
create policy "avatars owner delete" on storage.objects
  for delete using (bucket_id = 'avatars' and auth.role() = 'authenticated');

-- Also ensure media bucket exists for fallback
insert into storage.buckets (id, name, public)
values ('media', 'media', true)
on conflict (id) do update set public = true;

drop policy if exists "media public read" on storage.objects;
create policy "media public read" on storage.objects
  for select using (bucket_id = 'media');
-- media already has policies from earlier, keep permissive for authenticated
do $$
begin
  if not exists (select 1 from pg_policies where policyname = 'media authenticated all' and tablename='objects' and schemaname='storage') then
    create policy "media authenticated all" on storage.objects for all using (bucket_id = 'media' and auth.role()='authenticated') with check (bucket_id='media' and auth.role()='authenticated');
  end if;
exception when duplicate_object then null;
end $$;

-- ============================================================
-- 9. REALTIME PUBLICATION
-- ============================================================
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='profiles') then
    execute 'alter publication supabase_realtime add table public.profiles';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='follows') then
    execute 'alter publication supabase_realtime add table public.follows';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='notifications') then
    execute 'alter publication supabase_realtime add table public.notifications';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='support_requests') then
    execute 'alter publication supabase_realtime add table public.support_requests';
  end if;
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='saved_products') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='saved_products') then
      execute 'alter publication supabase_realtime add table public.saved_products';
    end if;
  end if;
end $$;

-- Ensure products in realtime (for deletion sync)
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='products') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='products') then
      execute 'alter publication supabase_realtime add table public.products';
    end if;
  end if;
end $$;
