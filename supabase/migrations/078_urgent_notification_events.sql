-- TCHAKA 2.0 — Sprint 11
-- Reliable emergency lifecycle notifications + safe deduplication.

-- Sprint 10 used recipient/entity/type as the unique key. That is too broad:
-- an accepted-response notification can legitimately follow an earlier target
-- notification for the same emergency. Include the title in the event key.
drop index if exists public.notifications_urgent_target_unique_idx;

create unique index if not exists notifications_urgent_event_unique_idx
on public.notifications (recipient_id, entity_id, type, title)
where entity_type = 'urgent_need' and type = 'urgent';

-- Notify an accepted responder when the emergency is resolved.
create or replace function public.notify_urgent_resolution()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_response record;
  v_author_name text;
begin
  if new.status = 'resolved' and old.status is distinct from new.status then
    select coalesce(nullif(full_name,''), nullif(username,''), 'Un utilisateur')
      into v_author_name
      from public.profiles
      where id = new.author_id;

    for v_response in
      select responder_id
      from public.urgent_responses
      where urgency_id = new.id
        and status = 'accepted'
    loop
      insert into public.notifications(
        recipient_id, actor_id, type, title, body, entity_type, entity_id
      )
      values(
        v_response.responder_id,
        new.author_id,
        'urgent',
        'Urgence résolue',
        left(coalesce(v_author_name, 'Un utilisateur') || ' a clôturé cette urgence.', 1000),
        'urgent_need',
        new.id
      )
      on conflict do nothing;
    end loop;
  end if;

  return new;
end;
$$;

drop trigger if exists urgent_need_resolution_notification on public.urgent_needs;
create trigger urgent_need_resolution_notification
after update of status on public.urgent_needs
for each row
execute function public.notify_urgent_resolution();

-- Notify a responder when the author explicitly declines their proposal.
create or replace function public.notify_urgent_response_status()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title text;
  v_body text;
  v_actor uuid;
begin
  if new.status is distinct from old.status and new.status = 'declined' then
    select title, author_id
      into v_title, v_actor
      from public.urgent_needs
      where id = new.urgency_id;

    insert into public.notifications(
      recipient_id, actor_id, type, title, body, entity_type, entity_id
    )
    values(
      new.responder_id,
      v_actor,
      'urgent',
      'Proposition non retenue',
      left('Votre proposition pour « ' || coalesce(v_title,'urgence') || ' » n’a pas été retenue.', 1000),
      'urgent_need',
      new.urgency_id
    )
    on conflict do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists urgent_response_status_notification on public.urgent_responses;
create trigger urgent_response_status_notification
after update of status on public.urgent_responses
for each row
execute function public.notify_urgent_response_status();

comment on index public.notifications_urgent_event_unique_idx is
  'Prevents duplicate emergency events without blocking distinct lifecycle notifications.';
