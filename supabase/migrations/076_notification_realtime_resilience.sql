-- TCHAKA 2.0 — Sprint 09
-- Realtime notification delivery + indexes for resilient notification reads.

create index if not exists notifications_recipient_created_id_idx
on public.notifications (recipient_id, created_at desc, id desc);

create index if not exists notifications_recipient_unread_created_idx
on public.notifications (recipient_id, is_read, created_at desc);

do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;

comment on table public.notifications is
  'TCHAKA user notifications. Realtime-enabled; clients must still respect RLS.';
