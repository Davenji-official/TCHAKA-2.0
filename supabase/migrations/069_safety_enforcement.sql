-- TCHAKA 2.0 — Safety enforcement
-- Prevent messaging between users who have blocked each other.

create or replace function public.prevent_blocked_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_blocked boolean;
begin
  select exists (
    select 1
    from public.conversation_members cm_other
    where cm_other.conversation_id = new.conversation_id
      and cm_other.profile_id <> new.sender_id
      and exists (
        select 1
        from public.blocked_users b
        where (b.blocker_id = new.sender_id and b.blocked_id = cm_other.profile_id)
           or (b.blocker_id = cm_other.profile_id and b.blocked_id = new.sender_id)
      )
  ) into v_blocked;

  if v_blocked then
    raise exception 'Message blocked because one participant has blocked the other';
  end if;

  return new;
end;
$$;

drop trigger if exists messages_prevent_blocked_users on public.messages;
create trigger messages_prevent_blocked_users
before insert on public.messages
for each row execute function public.prevent_blocked_message();

revoke execute on function public.prevent_blocked_message() from public, anon, authenticated;

-- Prevent creating a new direct conversation with a blocked participant.
create or replace function public.prevent_blocked_conversation_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1
    from public.conversation_members cm
    join public.blocked_users b on
      (b.blocker_id = cm.profile_id and b.blocked_id = new.profile_id)
      or (b.blocker_id = new.profile_id and b.blocked_id = cm.profile_id)
    where cm.conversation_id = new.conversation_id
      and cm.profile_id <> new.profile_id
  ) then
    raise exception 'Conversation blocked because one participant has blocked the other';
  end if;
  return new;
end;
$$;

drop trigger if exists conversation_members_prevent_blocked_users on public.conversation_members;
create trigger conversation_members_prevent_blocked_users
before insert on public.conversation_members
for each row execute function public.prevent_blocked_conversation_member();

revoke execute on function public.prevent_blocked_conversation_member() from public, anon, authenticated;
