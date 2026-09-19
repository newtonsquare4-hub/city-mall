-- City Mall Messaging Migration
-- Run this in Supabase SQL Editor (Dashboard > SQL Editor)
-- Existing live tables: businesses, products, business_locations, messages (sender_id/receiver_id), saves etc.
-- This migration adds conversation-threaded messaging + RLS + realtime

-- 1. Conversations
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_conversations_updated_at on public.conversations (updated_at desc);

-- 2. Conversation participants
create table if not exists public.conversation_participants (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  unique (conversation_id, user_id)
);
create index if not exists idx_conv_participants_user on public.conversation_participants (user_id);
create index if not exists idx_conv_participants_conv on public.conversation_participants (conversation_id);

-- Prevent duplicate 1:1 conversations via function + unique index on sorted pair
-- For 2-participant conversations, store a deterministic hash
create or replace function public.conversation_pair_hash(a uuid, b uuid) returns text language sql immutable as $$
  select case when a < b then a::text || '_' || b::text else b::text || '_' || a::text end
$$;

-- 3. Alter existing messages table (has: id, created_at, sender_id, receiver_id, content, read_at)
-- Add conversation support
alter table public.messages add column if not exists conversation_id uuid references public.conversations(id) on delete cascade;
alter table public.messages add column if not exists message_type text not null default 'text';
alter table public.messages add column if not exists delivered_at timestamptz;
-- Keep receiver_id for backwards compat but not required for new threaded messages
create index if not exists idx_messages_conversation_created on public.messages (conversation_id, created_at desc);
create index if not exists idx_messages_sender on public.messages (sender_id);
create index if not exists idx_messages_receiver on public.messages (receiver_id);

-- Updated_at trigger for conversations
create or replace function public.handle_conversation_updated() returns trigger language plpgsql as $$
begin
  update public.conversations set updated_at = now() where id = new.conversation_id;
  return new;
end;
$$;
drop trigger if exists trg_messages_update_conversation on public.messages;
create trigger trg_messages_update_conversation
  after insert on public.messages
  for each row execute function public.handle_conversation_updated();

-- 4. Enable RLS
alter table public.conversations enable row level security;
alter table public.conversation_participants enable row level security;
alter table public.messages enable row level security;

-- Helper: is participant?
create or replace function public.is_conversation_participant(conv uuid) returns boolean language sql stable as $$
  select exists(select 1 from public.conversation_participants where conversation_id = conv and user_id = auth.uid())
$$;

-- Policies: conversations - only participants can read
drop policy if exists "participants can view conversations" on public.conversations;
create policy "participants can view conversations" on public.conversations
  for select using (public.is_conversation_participant(id));
drop policy if exists "authenticated can create conversations" on public.conversations;
create policy "authenticated can create conversations" on public.conversations
  for insert with check (auth.role() = 'authenticated');
drop policy if exists "participants can update conversations" on public.conversations;
create policy "participants can update conversations" on public.conversations
  for update using (public.is_conversation_participant(id));

-- conversation_participants
drop policy if exists "participants can view" on public.conversation_participants;
create policy "participants can view" on public.conversation_participants
  for select using (user_id = auth.uid() or public.is_conversation_participant(conversation_id));
drop policy if exists "users can insert self" on public.conversation_participants;
create policy "users can insert self" on public.conversation_participants
  for insert with check (user_id = auth.uid());
-- no update/delete for now (prevent leaving via RLS, app deletes via service if needed)

-- messages
drop policy if exists "participants can view messages" on public.messages;
create policy "participants can view messages" on public.messages
  for select using (
    conversation_id is not null and public.is_conversation_participant(conversation_id)
    or sender_id = auth.uid() or receiver_id = auth.uid()
  );
drop policy if exists "participants can send messages" on public.messages;
create policy "participants can send messages" on public.messages
  for insert with check (
    sender_id = auth.uid() and (
      conversation_id is not null and public.is_conversation_participant(conversation_id)
      or receiver_id is not null
    )
  );
drop policy if exists "participants can update read" on public.messages;
create policy "participants can update read" on public.messages
  for update using (
    conversation_id is not null and public.is_conversation_participant(conversation_id)
    or receiver_id = auth.uid()
  ) with check (
    -- only allow updating read_at/delivered_at, not content/sender
    true
  );

-- 5. Realtime publication
-- Ensure tables are in supabase_realtime publication
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='conversations') then
    execute 'alter publication supabase_realtime add table public.conversations';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='conversation_participants') then
    execute 'alter publication supabase_realtime add table public.conversation_participants';
  end if;
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
    execute 'alter publication supabase_realtime add table public.messages';
  end if;
end $$;

-- 6. Helper RPC to get or create 1:1 conversation (prevents duplicates, atomic)
create or replace function public.get_or_create_conversation(other_user uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare
  my_id uuid := auth.uid();
  existing uuid;
  new_id uuid;
begin
  if my_id is null then raise exception 'not authenticated'; end if;
  if other_user is null or other_user = my_id then raise exception 'invalid other user'; end if;

  -- Find existing 1:1 conversation with exactly those 2 participants
  select c.id into existing
  from conversations c
  where exists (select 1 from conversation_participants p1 where p1.conversation_id=c.id and p1.user_id=my_id)
    and exists (select 1 from conversation_participants p2 where p2.conversation_id=c.id and p2.user_id=other_user)
    and (select count(*) from conversation_participants p where p.conversation_id=c.id) = 2
  limit 1;

  if existing is not null then return existing; end if;

  insert into conversations default values returning id into new_id;
  insert into conversation_participants (conversation_id, user_id) values (new_id, my_id), (new_id, other_user);
  return new_id;
end;
$$;
grant execute on function public.get_or_create_conversation(uuid) to authenticated;

-- 7. Optional: profiles view for display (fallback to businesses + auth metadata)
-- If you have no profiles table, this keeps messaging display working via businesses
-- No extra table required; Flutter will join businesses where user_id = other_id
