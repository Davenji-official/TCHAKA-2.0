-- ============================================================
-- TCHAKA 2.0
-- Migration 065
-- Real targeting for urgent needs. Until now, target_types and
-- required_skill_ids (migration 062) were declared at creation
-- but nothing ever acted on them — this is what actually reads
-- them and notifies the right people, the gap flagged directly
-- to the user on 17 août.
-- ============================================================


-- ============================================================
-- 1. ALLOW THE 'urgent' NOTIFICATION TYPE
-- ============================================================

alter table public.notifications
    drop constraint if exists notifications_type_check;

alter table public.notifications
    add constraint notifications_type_check
    check (
        type in (
            'like',
            'comment',
            'follow',
            'message',
            'funding',
            'project_update',
            'team_invite',
            'verification',
            'system',
            'urgent'
        )
    );


-- ============================================================
-- 2. TARGETING + NOTIFICATION TRIGGER
-- Reads target_types and required_skill_ids exactly as the
-- create-urgency screen already sends them and notifies every
-- profile matching at least one requested dimension:
--   expert       -> has one of the required skills
--   investor     -> holds the 'investor' role (migration 003)
--   organization -> holds the 'organization' role (migration 003)
--   follower     -> follows the author
--   nearby       -> same city or country as the alert's location
-- A profile matching several dimensions still gets exactly one
-- notification (deduped before insert), and the author is
-- always excluded from their own alert.
-- ============================================================

create or replace function public.notify_urgent_need_targets()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_author_name text;
    v_recipient uuid;
begin
    select coalesce(nullif(full_name, ''), nullif(username, ''), 'Un utilisateur')
    into v_author_name
    from public.profiles
    where id = new.author_id;

    for v_recipient in
        (
            -- experts, by required skill
            select us.profile_id
            from public.user_skills us
            where new.required_skill_ids <> '{}'
              and us.skill_id::text = any (new.required_skill_ids)
              and 'expert' = any (new.target_types)

            union

            -- investors
            select pr.profile_id
            from public.profile_roles pr
            join public.roles r on r.id = pr.role_id
            where r.slug = 'investor'
              and 'investor' = any (new.target_types)

            union

            -- organizations
            select pr.profile_id
            from public.profile_roles pr
            join public.roles r on r.id = pr.role_id
            where r.slug = 'organization'
              and 'organization' = any (new.target_types)

            union

            -- the author's followers
            select f.follower_id
            from public.follows f
            where f.following_id = new.author_id
              and 'follower' = any (new.target_types)

            union

            -- same city/country as the alert
            select p.id
            from public.profiles p
            where 'nearby' = any (new.target_types)
              and new.location is not null
              and (
                  lower(coalesce(p.city, '')) = lower(new.location)
                  or lower(coalesce(p.country, '')) = lower(new.location)
              )
        ) as targets
        where targets.profile_id is not null
          and targets.profile_id <> new.author_id
    loop
        insert into public.notifications (
            recipient_id, actor_id, type, title, body, entity_type, entity_id
        )
        values (
            v_recipient,
            new.author_id,
            'urgent',
            v_author_name,
            left(new.title, 140),
            'urgent_need',
            new.id
        );
    end loop;

    return new;
end;
$$;

drop trigger if exists urgent_need_notify_targets
on public.urgent_needs;

create trigger urgent_need_notify_targets
after insert on public.urgent_needs
for each row
execute function public.notify_urgent_need_targets();


-- ============================================================
-- END OF MIGRATION 065
-- ============================================================
