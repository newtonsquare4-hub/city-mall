-- Video support for Mova posts
-- Ensure products table can distinguish media type and store video URLs
-- Uses existing media bucket (public) for videos at videos/{user_id}/{uuid}.mp4

-- Ensure pgcrypto for gen_random_uuid
create extension if not exists "pgcrypto";

-- Add columns if not exists
do $$
begin
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='products' and column_name='video_url') then
    alter table public.products add column video_url text;
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='products' and column_name='media_type') then
    alter table public.products add column media_type text default 'image' check (media_type in ('image','video'));
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='products' and column_name='thumbnail_url') then
    alter table public.products add column thumbnail_url text;
  end if;
end $$;

-- Backfill existing rows: if video_url present => media_type='video' else 'image'
update public.products set media_type='video' where video_url is not null and video_url <> '' and (media_type is null or media_type <> 'video');
update public.products set media_type='image' where (media_type is null or media_type = '') and (video_url is null or video_url = '');

-- Ensure media bucket exists and is public (videos stored under videos/ prefix in same bucket)
insert into storage.buckets (id, name, public)
values ('media', 'media', true)
on conflict (id) do update set public = true;

-- Storage policies: authenticated users can manage own videos under videos/{user_id}/*
-- Use existing "media authenticated all" if present, otherwise create granular policies
do $$
begin
  -- Drop legacy broad policy if exists to enforce per-user isolation? Keep permissive for backward compat but ensure videos path allowed
  -- We ensure a policy exists that allows authenticated to upload videos/*
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='media videos owner policy') then
    -- Create policy for videos prefix; since we already have "media authenticated all" that is permissive, this is additional safety
    -- We will not drop the broad one to avoid breaking image posts
    begin
      create policy "media videos owner policy" on storage.objects
        for all
        using (bucket_id='media' and auth.role()='authenticated' and (storage.foldername(name))[1]='videos' and (storage.foldername(name))[2]=auth.uid()::text)
        with check (bucket_id='media' and auth.role()='authenticated' and (storage.foldername(name))[1]='videos' and (storage.foldername(name))[2]=auth.uid()::text);
    exception when others then null;
    end;
  end if;

  -- Ensure public read remains
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='media public read videos') then
    begin
      create policy "media public read videos" on storage.objects
        for select using (bucket_id='media');
    exception when others then null;
    end;
  end if;
end $$;
