-- TCHAKA 2.0 — Sprint 10: Production Emergency Mobilization Hardening
-- Makes the emergency network enforceable at the database boundary.
-- The app may call the RPCs; clients cannot bypass the workflow with direct writes.

-- 1. Response writes are controlled exclusively by SECURITY DEFINER RPCs.
drop policy if exists "urgent_responses_insert_self" on public.urgent_responses;
drop policy if exists "urgent_responses_update_self" on public.urgent_responses;

-- 2. Only participants can read responses; keep this explicit and idempotent.
drop policy if exists "urgent_responses_read_participants" on public.urgent_responses;
create policy "urgent_responses_read_participants"
on public.urgent_responses for select to authenticated
using (
  responder_id = (select auth.uid())
  or exists (
    select 1 from public.urgent_needs u
    where u.id = urgency_id and u.author_id = (select auth.uid())
  )
);

-- 3. Harden response creation and status transitions.
create or replace function public.respond_to_urgent_need(
  p_urgency_id uuid,
  p_message text default null
) returns public.urgent_responses
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_need public.urgent_needs;
  v_response public.urgent_responses;
  v_actor_name text;
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_message is not null and char_length(trim(p_message)) > 1000 then
    raise exception 'MESSAGE_TOO_LONG';
  end if;

  select * into v_need from public.urgent_needs where id = p_urgency_id;
  if not found then raise exception 'URGENCY_NOT_FOUND'; end if;
  if v_need.author_id = v_user then raise exception 'AUTHOR_CANNOT_RESPOND'; end if;
  if v_need.status not in ('active','mobilizing') then raise exception 'URGENCY_NOT_ACTIVE'; end if;
  if v_need.expires_at is not null and v_need.expires_at <= now() then raise exception 'URGENCY_EXPIRED'; end if;

  insert into public.urgent_responses(urgency_id,responder_id,message,status,updated_at)
  values (p_urgency_id,v_user,nullif(trim(p_message),''),'offered',now())
  on conflict (urgency_id,responder_id) do update set
    message = excluded.message,
    status = case when public.urgent_responses.status = 'accepted' then 'accepted' else 'offered' end,
    updated_at = now()
  returning * into v_response;

  update public.urgent_needs
  set status = case when status = 'active' then 'mobilizing' else status end
  where id = p_urgency_id;

  select coalesce(nullif(full_name,''),nullif(username,''),'Un utilisateur')
  into v_actor_name from public.profiles where id = v_user;

  insert into public.notifications(recipient_id,actor_id,type,title,body,entity_type,entity_id)
  values(v_need.author_id,v_user,'urgent',v_actor_name,
         'Une personne propose son aide pour votre urgence.',
         'urgent_need',p_urgency_id);

  return v_response;
end;
$$;

create or replace function public.set_urgent_response_status(
  p_response_id uuid,
  p_status text
) returns public.urgent_responses
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_response public.urgent_responses;
  v_need public.urgent_needs;
  v_now timestamptz := now();
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_status not in ('accepted','declined','withdrawn') then raise exception 'INVALID_STATUS'; end if;

  select * into v_response from public.urgent_responses where id = p_response_id;
  if not found then raise exception 'RESPONSE_NOT_FOUND'; end if;
  select * into v_need from public.urgent_needs where id = v_response.urgency_id;
  if not found then raise exception 'URGENCY_NOT_FOUND'; end if;

  if v_need.status not in ('active','mobilizing') or
     (v_need.expires_at is not null and v_need.expires_at <= v_now) then
    raise exception 'URGENCY_NOT_ACTIVE';
  end if;

  if v_response.responder_id = v_user then
    if p_status not in ('withdrawn','declined') then raise exception 'RESPONDER_CANNOT_ACCEPT'; end if;
  elsif v_need.author_id = v_user then
    if p_status <> 'accepted' then raise exception 'AUTHOR_CAN_ONLY_ACCEPT'; end if;
  else
    raise exception 'FORBIDDEN';
  end if;

  update public.urgent_responses
  set status = p_status, updated_at = v_now
  where id = p_response_id
  returning * into v_response;

  if v_need.author_id = v_user then
    insert into public.notifications(recipient_id,actor_id,type,title,body,entity_type,entity_id)
    values(v_response.responder_id,v_user,'urgent','Urgence — aide acceptée',
           'Votre proposition d’aide a été acceptée.', 'urgent_need',v_need.id);
  end if;

  return v_response;
end;
$$;

revoke execute on function public.respond_to_urgent_need(uuid,text) from public, anon;
grant execute on function public.respond_to_urgent_need(uuid,text) to authenticated;
revoke execute on function public.set_urgent_response_status(uuid,text) from public, anon;
grant execute on function public.set_urgent_response_status(uuid,text) to authenticated;

-- 4. Fast queries for emergency feeds and response dashboards.
create index if not exists urgent_needs_active_priority_idx
on public.urgent_needs (status, severity, created_at desc)
where status in ('active','mobilizing');

create index if not exists urgent_needs_location_idx
on public.urgent_needs (location)
where location is not null;

-- 5. Keep target notifications strictly deduplicated, even if a trigger is retried.
-- Clean legacy duplicates first so the unique index can be applied safely.
delete from public.notifications a
using public.notifications b
where a.ctid < b.ctid
  and a.recipient_id = b.recipient_id
  and a.entity_id = b.entity_id
  and a.entity_type = 'urgent_need'
  and b.entity_type = 'urgent_need'
  and a.type = 'urgent'
  and b.type = 'urgent';

create unique index if not exists notifications_urgent_target_unique_idx
on public.notifications (recipient_id, entity_id)
where entity_type = 'urgent_need' and type = 'urgent';

-- 6. Ensure the targeting trigger is present after all prior migrations.
drop trigger if exists urgent_need_notify_targets on public.urgent_needs;
create trigger urgent_need_notify_targets
after insert on public.urgent_needs
for each row execute function public.notify_urgent_need_targets();

comment on table public.urgent_responses is
  'TCHAKA emergency responses. Direct client writes are disabled; use the response RPCs.';
comment on table public.urgent_needs is
  'TCHAKA emergency network. Targeting is executed server-side on creation.';
