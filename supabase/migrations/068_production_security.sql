-- TCHAKA 2.0 — Production security foundation
-- Privacy, notification preferences, blocking, reporting moderation,
-- trusted audit logging and self-service account deletion.

alter table public.profiles
  add column if not exists privacy_level text not null default 'public',
  add column if not exists notification_preferences jsonb not null default
    '{"likes":true,"comments":true,"follows":true,"messages":true,"projects":true,"system":true}'::jsonb;

alter table public.profiles
  drop constraint if exists profiles_privacy_level_check;

alter table public.profiles
  add constraint profiles_privacy_level_check
  check (privacy_level in ('public','limited','private'));

create index if not exists profiles_privacy_level_idx
  on public.profiles (privacy_level);

-- ------------------------------------------------------------------
-- Blocking
-- ------------------------------------------------------------------
create table if not exists public.blocked_users (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint blocked_users_not_self check (blocker_id <> blocked_id)
);

create index if not exists blocked_users_blocked_idx
  on public.blocked_users (blocked_id);

alter table public.blocked_users enable row level security;

drop policy if exists blocked_users_select_own on public.blocked_users;
drop policy if exists blocked_users_insert_own on public.blocked_users;
drop policy if exists blocked_users_delete_own on public.blocked_users;

create policy blocked_users_select_own
on public.blocked_users for select to authenticated
using (blocker_id = (select auth.uid()));

create policy blocked_users_insert_own
on public.blocked_users for insert to authenticated
with check (blocker_id = (select auth.uid()) and blocked_id <> (select auth.uid()));

create policy blocked_users_delete_own
on public.blocked_users for delete to authenticated
using (blocker_id = (select auth.uid()));

-- ------------------------------------------------------------------
-- Admin identities
-- ------------------------------------------------------------------
create table if not exists public.admin_users (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.admin_users enable row level security;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admin_users a
    where a.user_id = (select auth.uid())
  );
$$;

revoke all on public.admin_users from anon, authenticated;
revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- ------------------------------------------------------------------
-- Reports: replace broad insert with target-aware validation.
-- ------------------------------------------------------------------
drop policy if exists reports_select_own on public.reports;
drop policy if exists reports_insert_own on public.reports;

create policy reports_select_own
on public.reports for select to authenticated
using (
  reporter_id = (select auth.uid())
  or public.is_admin()
);

create policy reports_insert_own
on public.reports for insert to authenticated
with check (
  reporter_id = (select auth.uid())
  and (reported_profile_id is null or reported_profile_id <> (select auth.uid()))
);

-- Admin-only report queue mutation.
create or replace function public.moderate_report(
  p_report_id uuid,
  p_status text,
  p_resolution_note text default null
)
returns public.reports
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.reports;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required';
  end if;

  if p_status not in ('pending','reviewing','resolved','dismissed') then
    raise exception 'Invalid report status';
  end if;

  update public.reports
  set status = p_status,
      reviewed_by = (select auth.uid()),
      reviewed_at = case when p_status in ('resolved','dismissed') then now() else reviewed_at end,
      resolution_note = nullif(trim(coalesce(p_resolution_note, '')), '')
  where id = p_report_id
  returning * into v_report;

  if v_report.id is null then
    raise exception 'Report not found';
  end if;

  insert into public.audit_logs(actor_id, action, entity_type, entity_id, metadata)
  values (
    (select auth.uid()),
    'moderate_report',
    'report',
    p_report_id,
    jsonb_build_object('status', p_status)
  );

  return v_report;
end;
$$;

revoke all on function public.moderate_report(uuid,text,text) from public, anon, authenticated;
grant execute on function public.moderate_report(uuid,text,text) to authenticated;

-- ------------------------------------------------------------------
-- Trusted audit log: authenticated clients must not write arbitrary logs.
-- Moderation/server functions can insert directly as SECURITY DEFINER.
-- ------------------------------------------------------------------
revoke execute on function public.write_audit_log(text,text,uuid,jsonb)
from authenticated;

-- ------------------------------------------------------------------
-- Self-service account deletion.
-- auth.users cascades into public.profile-owned data where configured.
-- ------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Utilisateur non authentifié';
  end if;

  delete from auth.users where id = (select auth.uid());
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ------------------------------------------------------------------
-- Public profile projection with privacy + block enforcement.
-- ------------------------------------------------------------------
drop view if exists public.public_profiles;

create view public.public_profiles
with (security_invoker = false)
as
select
  p.id,
  case
    when p.privacy_level = 'private' and (select auth.uid()) is distinct from p.id then null
    else p.username
  end as username,
  case
    when p.privacy_level = 'public' or (select auth.uid()) = p.id then p.full_name
    when p.privacy_level = 'limited' then p.full_name
    else null
  end as full_name,
  case
    when p.privacy_level = 'public' or (select auth.uid()) = p.id then p.avatar_url
    when p.privacy_level = 'limited' then p.avatar_url
    else null
  end as avatar_url,
  case
    when p.privacy_level = 'public' or (select auth.uid()) = p.id then p.bio
    else null
  end as bio,
  case
    when p.privacy_level = 'public' or (select auth.uid()) = p.id then p.country
    else null
  end as country,
  case
    when p.privacy_level = 'public' or (select auth.uid()) = p.id then p.city
    else null
  end as city,
  p.is_verified,
  p.is_premium,
  p.created_at,
  p.updated_at
from public.profiles p
where
  (p.privacy_level <> 'private' or (select auth.uid()) = p.id)
  and not exists (
    select 1
    from public.blocked_users b
    where b.blocker_id = (select auth.uid())
      and b.blocked_id = p.id
  );

grant select on public.public_profiles to anon, authenticated;

comment on view public.public_profiles is
  'Privacy-aware public profile projection; excludes profiles blocked by the current authenticated viewer.';

-- ------------------------------------------------------------------
-- Basic notifications preference constraints.
-- ------------------------------------------------------------------
create or replace function public.validate_notification_preferences()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.notification_preferences is null then
    new.notification_preferences := '{}'::jsonb;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_validate_notification_preferences on public.profiles;
create trigger profiles_validate_notification_preferences
before insert or update of notification_preferences on public.profiles
for each row execute function public.validate_notification_preferences();

revoke execute on function public.validate_notification_preferences() from public, anon, authenticated;
