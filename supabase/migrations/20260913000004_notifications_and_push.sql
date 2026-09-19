-- Mova Notifications & Push Tokens Migration

-- 1. Notifications Table
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  type text not null, -- 'message', 'like', 'follow', 'system'
  title text not null,
  body text,
  reference_id uuid, -- ID of the related object (message_id, product_id, etc.)
  read boolean not null default false,
  created_at timestamptz not null default now()
);

-- Indexes for performance
create index if not exists idx_notifications_recipient_read on public.notifications (recipient_id, read);
create index if not exists idx_notifications_created_at on public.notifications (created_at desc);

-- 2. Push Tokens Table
create table if not exists public.user_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null,
  platform text, -- 'android', 'ios', 'web'
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

-- Index for searching tokens by user
create index if not exists idx_push_tokens_user on public.user_push_tokens (user_id);

-- 3. RLS Policies

-- Notifications
alter table public.notifications enable row level security;

create policy "Users can view their own notifications"
  on public.notifications for select
  using (auth.uid() = recipient_id);

create policy "Users can update their own notifications"
  on public.notifications for update
  using (auth.uid() = recipient_id)
  with check (auth.uid() = recipient_id);

-- Push Tokens
alter table public.user_push_tokens enable row level security;

create policy "Users can manage their own tokens"
  on public.user_push_tokens for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 4. Automatic Message Notifications

-- Function to handle new message notification
create or replace function public.handle_new_message_notification()
returns trigger language plpgsql security definer as $$
declare
  sender_name text;
begin
  -- Get sender name from profiles or auth metadata
  select coalesce(display_name, username, 'Someone') into sender_name
  from public.businesses where user_id = new.sender_id limit 1;

  if sender_name is null then
    sender_name := 'A user';
  end if;

  -- Create notification for the receiver
  -- new.receiver_id is used for backwards compatibility if conversation_id is null
  -- otherwise we find the other participant in the conversation
  insert into public.notifications (recipient_id, actor_id, type, title, body, reference_id)
  values (
    coalesce(new.receiver_id, (select user_id from public.conversation_participants where conversation_id = new.conversation_id and user_id != new.sender_id limit 1)),
    new.sender_id,
    'message',
    'New Message',
    sender_name || ': ' || case when length(new.content) > 50 then left(new.content, 47) || '...' else new.content end,
    new.id
  );

  return new;
end;
$$;

-- Trigger on messages insert
drop trigger if exists trg_messages_notification on public.messages;
create trigger trg_messages_notification
  after insert on public.messages
  for each row
  execute function public.handle_new_message_notification();

-- 5. Realtime
alter publication supabase_realtime add table public.notifications;

-- 6. Updated_at Trigger for Push Tokens
create or replace function public.handle_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger trg_push_tokens_updated_at
  before update on public.user_push_tokens
  for each row
  execute function public.handle_updated_at();
