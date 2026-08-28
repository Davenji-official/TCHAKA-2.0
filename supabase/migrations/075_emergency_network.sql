-- TCHAKA 2.0 — Sprint 08: Emergency Network 2.0
-- Real responder workflow, geographic targeting and deduplicated alerts.

create table if not exists public.urgent_responses (
  id uuid primary key default gen_random_uuid(),
  urgency_id uuid not null references public.urgent_needs(id) on delete cascade,
  responder_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'offered',
  message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint urgent_responses_status_check check (status in ('offered','accepted','declined','withdrawn')),
  constraint urgent_responses_message_length check (message is null or char_length(message) <= 1000),
  unique (urgency_id, responder_id)
);

create index if not exists urgent_responses_urgency_idx on public.urgent_responses(urgency_id, created_at desc);
create index if not exists urgent_responses_responder_idx on public.urgent_responses(responder_id, created_at desc);

alter table public.urgent_responses enable row level security;

create policy "urgent_responses_read_participants"
on public.urgent_responses for select to authenticated
using (
  responder_id = (select auth.uid())
  or exists (
    select 1 from public.urgent_needs u
    where u.id = urgency_id and u.author_id = (select auth.uid())
  )
);

create policy "urgent_responses_insert_self"
on public.urgent_responses for insert to authenticated
with check (responder_id = (select auth.uid()));

create policy "urgent_responses_update_self"
on public.urgent_responses for update to authenticated
using (responder_id = (select auth.uid()))
with check (responder_id = (select auth.uid()));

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
  v_title text;
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;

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

  select coalesce(nullif(full_name,''),nullif(username,''),'Un utilisateur') into v_title
  from public.profiles where id = v_user;

  insert into public.notifications(recipient_id,actor_id,type,title,body,entity_type,entity_id)
  values(v_need.author_id,v_user,'urgent',v_title,
         'Une personne propose son aide pour votre urgence.',
         'urgent_need',p_urgency_id);

  return v_response;
end;
$$;

revoke execute on function public.respond_to_urgent_need(uuid,text) from public, anon;
grant execute on function public.respond_to_urgent_need(uuid,text) to authenticated;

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
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_status not in ('accepted','declined','withdrawn') then raise exception 'INVALID_STATUS'; end if;

  select * into v_response from public.urgent_responses where id = p_response_id;
  if not found then raise exception 'RESPONSE_NOT_FOUND'; end if;
  select * into v_need from public.urgent_needs where id = v_response.urgency_id;

  if v_response.responder_id = v_user then
    if p_status not in ('withdrawn','declined') then raise exception 'RESPONDER_CANNOT_ACCEPT'; end if;
  elsif v_need.author_id = v_user then
    if p_status <> 'accepted' then raise exception 'AUTHOR_CAN_ONLY_ACCEPT'; end if;
  else
    raise exception 'FORBIDDEN';
  end if;

  update public.urgent_responses set status=p_status, updated_at=now() where id=p_response_id returning * into v_response;

  if v_need.author_id = v_user then
    insert into public.notifications(recipient_id,actor_id,type,title,body,entity_type,entity_id)
    values(v_response.responder_id,v_user,'urgent','Urgence — aide acceptée',
           'Votre proposition d’aide a été acceptée.', 'urgent_need',v_need.id);
  end if;

  return v_response;
end;
$$;

revoke execute on function public.set_urgent_response_status(uuid,text) from public, anon;
grant execute on function public.set_urgent_response_status(uuid,text) to authenticated;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='urgent_responses') then
    alter publication supabase_realtime add table public.urgent_responses;
  end if;
end $$;

-- Improve nearby targeting: exact coordinates within 50 km when both sides have coordinates,
-- with city/country fallback for profiles that do not expose coordinates.
create or replace function public.notify_urgent_need_targets()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_author_name text; v_recipient uuid;
begin
  select coalesce(nullif(full_name,''),nullif(username,''),'Un utilisateur') into v_author_name from public.profiles where id=new.author_id;
  for v_recipient in (
    select us.profile_id from public.user_skills us
      where new.required_skill_ids <> '{}' and us.skill_id::text = any(new.required_skill_ids) and 'expert'=any(new.target_types)
    union select pr.profile_id from public.profile_roles pr join public.roles r on r.id=pr.role_id
      where r.slug='investor' and 'investor'=any(new.target_types)
    union select pr.profile_id from public.profile_roles pr join public.roles r on r.id=pr.role_id
      where r.slug='organization' and 'organization'=any(new.target_types)
    union select f.follower_id from public.follows f where f.following_id=new.author_id and 'follower'=any(new.target_types)
    union select p.id from public.profiles p where 'nearby'=any(new.target_types) and (
      (new.latitude is not null and new.longitude is not null and p.map_latitude is not null and p.map_longitude is not null
       and 6371 * 2 * asin(sqrt(power(sin(radians(p.map_latitude-new.latitude)/2),2) + cos(radians(new.latitude))*cos(radians(p.map_latitude))*power(sin(radians(p.map_longitude-new.longitude)/2),2))) <= 50)
      or (new.location is not null and (lower(coalesce(p.city,''))=lower(new.location) or lower(coalesce(p.country,''))=lower(new.location)))
    )
  ) targets where targets.profile_id is not null and targets.profile_id<>new.author_id
  loop
    insert into public.notifications(recipient_id,actor_id,type,title,body,entity_type,entity_id)
    select v_recipient,new.author_id,'urgent',v_author_name,left(new.title,140),'urgent_need',new.id
    where not exists (
      select 1 from public.notifications n where n.recipient_id=v_recipient and n.entity_type='urgent_need' and n.entity_id=new.id
    );
  end loop;
  return new;
end;
$$;
