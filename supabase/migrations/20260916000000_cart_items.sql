-- Mova Cart Feature
-- Persistent per-user cart, product/variant dedup, business grouping, RLS isolation
create extension if not exists "pgcrypto";

-- ======================================================
-- 1. TABLE: cart_items
-- ======================================================
create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  quantity int not null default 1 check (quantity > 0 and quantity <= 99),
  selected_variant text,
  -- snapshot fields for fast UI without extra joins (kept in sync on insert)
  product_name text not null,
  product_image text,
  price numeric(12,2) not null check (price >= 0),
  business_id uuid references public.businesses(id) on delete set null,
  business_name text,
  business_location text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Indexes for performance
create index if not exists idx_cart_items_user on public.cart_items (user_id);
create index if not exists idx_cart_items_user_product on public.cart_items (user_id, product_id);
create index if not exists idx_cart_items_business on public.cart_items (business_id);
create index if not exists idx_cart_items_product on public.cart_items (product_id);

-- Prevent duplicate rows for same product/variant per user: increment quantity instead
-- Using coalesce to treat NULL variant as empty string so NULLs are deduped as well
create unique index if not exists uq_cart_user_product_variant
  on public.cart_items (user_id, product_id, coalesce(selected_variant, ''));

-- updated_at trigger
create or replace function public.handle_cart_items_updated() returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
drop trigger if exists trg_cart_items_updated on public.cart_items;
create trigger trg_cart_items_updated before update on public.cart_items
  for each row execute function public.handle_cart_items_updated();

-- ======================================================
-- 2. RLS: user can only access own rows
-- ======================================================
alter table public.cart_items enable row level security;

drop policy if exists "cart_items owner select" on public.cart_items;
create policy "cart_items owner select" on public.cart_items
  for select using (auth.uid() = user_id);

drop policy if exists "cart_items owner insert" on public.cart_items;
create policy "cart_items owner insert" on public.cart_items
  for insert with check (auth.uid() = user_id);

drop policy if exists "cart_items owner update" on public.cart_items;
create policy "cart_items owner update" on public.cart_items
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "cart_items owner delete" on public.cart_items;
create policy "cart_items owner delete" on public.cart_items
  for delete using (auth.uid() = user_id);

-- ======================================================
-- 3. Realtime
-- ======================================================
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='cart_items') then
    execute 'alter publication supabase_realtime add table public.cart_items';
  end if;
end $$;

-- ======================================================
-- 4. Cleanup helper: cart rows are auto-deleted via FK cascade when product is deleted
-- Also ensure orphaned cart rows are cleaned if product removed (already via cascade)
-- No extra action needed.
-- ======================================================
