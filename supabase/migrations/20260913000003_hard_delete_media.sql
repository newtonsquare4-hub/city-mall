-- Ensure deleted media/products never reappear — hard delete with full cleanup

-- 1. Ensure products has proper FK cascades / cleanup triggers for dependent tables

-- Helper to clean all product-dependent rows before/after delete
create or replace function public.cleanup_product_dependencies() returns trigger language plpgsql as $$
begin
  -- Saved items (both table name variants)
  begin
    delete from public.saved_products where product_id = old.id;
  exception when undefined_table then null;
  end;
  begin
    delete from public.saves where product_id = old.id;
  exception when undefined_table then null;
  end;
  -- Likes
  begin
    delete from public.product_likes where product_id = old.id;
  exception when undefined_table then null;
  end;
  -- Comments
  begin
    delete from public.product_comments where product_id = old.id;
  exception when undefined_table then null;
  end;
  -- Notifications referencing this product (like/comment/product)
  begin
    delete from public.notifications where reference_id = old.id;
  exception when undefined_table then null;
  end;
  -- Likes/comments from old naming variants
  begin
    delete from public.likes where product_id = old.id;
  exception when undefined_table then null;
  end;
  begin
    delete from public.comments where product_id = old.id;
  exception when undefined_table then null;
  end;
  return old;
end;
$$;

drop trigger if exists trg_products_cleanup_before_delete on public.products;
create trigger trg_products_cleanup_before_delete before delete on public.products
  for each row execute function public.cleanup_product_dependencies();

-- Keep existing after-delete cleanup (idempotent)
-- Already exists: trg_cleanup_saved_on_product_delete

-- 2. Ensure storage objects are not referenced after product delete
-- Note: actual file deletion must be done by client (Flutter) via storage.remove()
-- but we ensure no DB row keeps a stale URL after product is gone (already handled).

-- 3. Make sure RLS does not block owner delete due to dependent policies
-- Ensure products policy already allows owner delete (from previous migration)
-- Re-apply to be safe
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='products') then
    -- Ensure enable RLS
    execute 'alter table public.products enable row level security';
    -- Recreate owner delete if missing
    if not exists (select 1 from pg_policies where schemaname='public' and tablename='products' and policyname='products owner delete') then
      execute 'create policy "products owner delete" on public.products for delete using (auth.uid() = user_id)';
    end if;
  end if;
end $$;

-- 4. Ensure realtime is enabled for products so deletes propagate immediately to all clients
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='products') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='products') then
      execute 'alter publication supabase_realtime add table public.products';
    end if;
  end if;
  -- Also ensure saved tables are realtime so stale saves disappear live
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='saved_products') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='saved_products') then
      execute 'alter publication supabase_realtime add table public.saved_products';
    end if;
  end if;
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='product_likes') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='product_likes') then
      execute 'alter publication supabase_realtime add table public.product_likes';
    end if;
  end if;
  if exists (select 1 from information_schema.tables where table_schema='public' and table_name='product_comments') then
    if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='product_comments') then
      execute 'alter publication supabase_realtime add table public.product_comments';
    end if;
  end if;
end $$;

-- 5. Defensive: remove any orphaned saved rows that reference non-existent products (one-time cleanup)
do $$
begin
  begin
    delete from public.saved_products where product_id not in (select id from public.products);
  exception when undefined_table then null;
  end;
  begin
    delete from public.saves where product_id not in (select id from public.products);
  exception when undefined_table then null;
  end;
  begin
    delete from public.product_likes where product_id not in (select id from public.products);
  exception when undefined_table then null;
  end;
  begin
    delete from public.product_comments where product_id not in (select id from public.products);
  exception when undefined_table then null;
  end;
end $$;
