-- Mova Push Notification Webhook
-- This trigger calls the send-push-notification Edge Function when a new notification is created

-- Enable the http extension if not already enabled
create extension if not exists "http" with schema "extensions";

-- Function to call the edge function
create or replace function public.call_push_webhook()
returns trigger language plpgsql security definer as $$
begin
  perform
    extensions.http_post(
      url := (select value from nextauth.secrets where name = 'SUPABASE_URL') || '/functions/v1/send-push-notification',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (select value from nextauth.secrets where name = 'SUPABASE_SERVICE_ROLE_KEY')
      ),
      body := jsonb_build_object('record', row_to_json(new))
    );
  return new;
exception when others then
  -- Do not fail the transaction if push fails
  return new;
end;
$$;

-- Trigger on notifications insert
drop trigger if exists trg_call_push_webhook on public.notifications;
create trigger trg_call_push_webhook
  after insert on public.notifications
  for each row
  execute function public.call_push_webhook();

-- Note: In a real Supabase environment, you would usually set up a Webhook
-- in the Dashboard (Database > Webhooks) to point to the Edge Function.
-- The above SQL is an alternative using the http extension.
