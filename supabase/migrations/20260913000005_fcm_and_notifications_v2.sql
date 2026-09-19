-- Mova Push Notifications and Enhanced Notifications

-- 1. Enhanced Notifications Table
alter table public.notifications add column if not exists title text;
alter table public.notifications add column if not exists body text;

-- Backfill title/body from message if they are null
update public.notifications set
  title = case when type = 'message' then 'New Message' else 'Notification' end,
  body = message
where title is null or body is null;

-- 2. Push Tokens Table
create table if not exists public.user_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null,
  platform text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(user_id, token)
);
create index if not exists idx_push_tokens_user on public.user_push_tokens (user_id);

alter table public.user_push_tokens enable row level security;

create policy "Users can manage their own push tokens"
  on public.user_push_tokens for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- 3. Update notify_on_message trigger to populate title and body
create or replace function public.notify_on_message() returns trigger language plpgsql security definer set search_path = public as $$
declare
  other_user uuid;
  actor_name text;
  notification_body text;
begin
  select coalesce(display_name, username, 'Someone') into actor_name from public.profiles where id = new.sender_id;
  notification_body := actor_name || ': ' || case when length(new.content) > 50 then left(new.content, 47) || '...' else new.content end;

  -- Only for conversation messages
  if new.conversation_id is null then
    if new.receiver_id is not null and new.receiver_id <> new.sender_id then
      if not exists (select 1 from public.notifications where recipient_id = new.receiver_id and type='message' and reference_id = new.id) then
        insert into public.notifications (recipient_id, actor_id, type, reference_id, message, title, body)
        values (new.receiver_id, new.sender_id, 'message', new.id, notification_body, 'New Message', notification_body);
      end if;
    end if;
    return new;
  end if;

  -- Threaded: notify each other participant
  for other_user in select user_id from public.conversation_participants where conversation_id = new.conversation_id and user_id <> new.sender_id
  loop
    if not exists (select 1 from public.notifications where recipient_id = other_user and type='message' and reference_id = new.id) then
      insert into public.notifications (recipient_id, actor_id, type, reference_id, message, title, body)
      values (other_user, new.sender_id, 'message', new.id, notification_body, 'New Message', notification_body);
    end if;
  end loop;
  return new;
end;
$$;

-- 4. Enable Realtime for push tokens (optional but good)
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='user_push_tokens') then
    execute 'alter publication supabase_realtime add table public.user_push_tokens';
  end if;
end $$;
