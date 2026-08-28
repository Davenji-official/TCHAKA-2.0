-- TCHAKA 2.0 — Sprint 06
-- Trust & Safety hardening: anti-abuse report intake, moderation actions,
-- user warnings and immutable moderation traceability.

create table if not exists public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports(id) on delete cascade,
  moderator_id uuid not null references public.profiles(id) on delete restrict,
  action text not null check (action in ('review','warning','hide','remove','dismiss')),
  note text,
  created_at timestamptz not null default now(),
  constraint moderation_actions_note_length check (note is null or char_length(note) between 1 and 5000)
);

create index if not exists moderation_actions_report_idx on public.moderation_actions(report_id, created_at desc);
create index if not exists moderation_actions_moderator_idx on public.moderation_actions(moderator_id, created_at desc);

alter table public.moderation_actions enable row level security;
revoke all on public.moderation_actions from anon, authenticated;

create table if not exists public.user_warnings (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  report_id uuid references public.reports(id) on delete set null,
  moderator_id uuid not null references public.profiles(id) on delete restrict,
  reason text not null,
  note text,
  created_at timestamptz not null default now(),
  acknowledged_at timestamptz,
  constraint user_warnings_reason_length check (char_length(trim(reason)) between 2 and 200),
  constraint user_warnings_note_length check (note is null or char_length(note) between 1 and 5000)
);

create index if not exists user_warnings_profile_idx on public.user_warnings(profile_id, created_at desc);

alter table public.user_warnings enable row level security;
revoke all on public.user_warnings from anon;

drop policy if exists user_warnings_select_own on public.user_warnings;
create policy user_warnings_select_own on public.user_warnings
for select to authenticated using (profile_id = (select auth.uid()) or public.is_admin());

-- Centralized, validated report intake. Normal clients call this instead of inserting
-- directly so duplicate/flooded reports are constrained server-side.
create or replace function public.submit_report(
  p_profile_id uuid default null,
  p_project_id uuid default null,
  p_comment_id uuid default null,
  p_message_id uuid default null,
  p_reason text default 'other',
  p_description text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  target_count integer;
  report_id uuid;
  desc_clean text := nullif(trim(coalesce(p_description, '')), '');
begin
  if uid is null then raise exception 'Utilisateur non authentifié'; end if;

  target_count := (case when p_profile_id is not null then 1 else 0 end)
                + (case when p_project_id is not null then 1 else 0 end)
                + (case when p_comment_id is not null then 1 else 0 end)
                + (case when p_message_id is not null then 1 else 0 end);
  if target_count <> 1 then raise exception 'Un seul contenu peut être signalé à la fois'; end if;

  if p_reason not in ('spam','harassment','fraud','scam','hate','sexual_content','violence','copyright','impersonation','misinformation','other') then
    raise exception 'Motif de signalement invalide';
  end if;
  if desc_clean is not null and char_length(desc_clean) > 5000 then raise exception 'Description trop longue'; end if;
  if p_profile_id = uid then raise exception 'Impossible de signaler votre propre profil'; end if;

  if p_profile_id is not null and not exists (select 1 from public.profiles where id = p_profile_id) then raise exception 'Profil introuvable'; end if;
  if p_project_id is not null and not exists (select 1 from public.projects where id = p_project_id) then raise exception 'Projet introuvable'; end if;
  if p_comment_id is not null and not exists (select 1 from public.comments where id = p_comment_id) then raise exception 'Commentaire introuvable'; end if;
  if p_message_id is not null and not exists (select 1 from public.messages where id = p_message_id) then raise exception 'Message introuvable'; end if;

  if (select count(*) from public.reports where reporter_id = uid and created_at >= now() - interval '24 hours') >= 20 then
    raise exception 'Trop de signalements. Réessayez plus tard.';
  end if;

  if exists (
    select 1 from public.reports r
    where r.reporter_id = uid
      and r.created_at >= now() - interval '24 hours'
      and ((p_profile_id is not null and r.reported_profile_id = p_profile_id)
        or (p_project_id is not null and r.reported_project_id = p_project_id)
        or (p_comment_id is not null and r.reported_comment_id = p_comment_id)
        or (p_message_id is not null and r.reported_message_id = p_message_id))
  ) then
    raise exception 'Vous avez déjà signalé ce contenu récemment';
  end if;

  insert into public.reports(reporter_id, reported_profile_id, reported_project_id, reported_comment_id, reported_message_id, reason, description)
  values (uid, p_profile_id, p_project_id, p_comment_id, p_message_id, p_reason, desc_clean)
  returning id into report_id;

  return report_id;
end;
$$;

revoke all on function public.submit_report(uuid,uuid,uuid,uuid,text,text) from public, anon;
grant execute on function public.submit_report(uuid,uuid,uuid,uuid,text,text) to authenticated;

-- Replace the older direct-insert path with the hardened RPC while keeping RLS as defense in depth.
drop policy if exists reports_insert_own on public.reports;
create policy reports_insert_own on public.reports
for insert to authenticated
with check (reporter_id = (select auth.uid()));

-- One server-side moderation operation. It records every action and applies reversible
-- visibility enforcement where possible. Destructive chat/comment removal is deliberate.
create or replace function public.moderate_report_action(
  p_report_id uuid,
  p_action text,
  p_note text default null
)
returns public.reports
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  r public.reports;
  target_profile uuid;
  clean_note text := nullif(trim(coalesce(p_note, '')), '');
begin
  if not public.is_admin() then raise exception 'Administrator privileges required'; end if;
  if p_action not in ('review','warning','hide','remove','dismiss') then raise exception 'Action de modération invalide'; end if;
  if clean_note is not null and char_length(clean_note) > 5000 then raise exception 'Note trop longue'; end if;

  select * into r from public.reports where id = p_report_id for update;
  if r.id is null then raise exception 'Signalement introuvable'; end if;

  if p_action = 'warning' then
    target_profile := coalesce(r.reported_profile_id,
      (select p.creator_id from public.projects p where p.id = r.reported_project_id),
      (select c.profile_id from public.comments c where c.id = r.reported_comment_id),
      (select m.sender_id from public.messages m where m.id = r.reported_message_id));
    if target_profile is not null then
      insert into public.user_warnings(profile_id, report_id, moderator_id, reason, note)
      values (target_profile, r.id, uid, r.reason, clean_note);
    end if;
  elsif p_action = 'hide' then
    if r.reported_profile_id is not null then
      update public.profiles set privacy_level = 'private', updated_at = now() where id = r.reported_profile_id;
    elsif r.reported_project_id is not null then
      update public.projects set visibility = 'private', status = case when status = 'archived' then status else 'paused' end, updated_at = now() where id = r.reported_project_id;
    else
      raise exception 'Masquage non supporté pour ce type de contenu';
    end if;
  elsif p_action = 'remove' then
    if r.reported_project_id is not null then
      update public.projects set visibility = 'private', status = 'archived', updated_at = now() where id = r.reported_project_id;
    elsif r.reported_comment_id is not null then
      delete from public.comments where id = r.reported_comment_id;
    elsif r.reported_message_id is not null then
      delete from public.messages where id = r.reported_message_id;
    elsif r.reported_profile_id is not null then
      update public.profiles set privacy_level = 'private', updated_at = now() where id = r.reported_profile_id;
    end if;
  end if;

  update public.reports
  set status = case when p_action in ('dismiss') then 'dismissed' when p_action in ('review') then 'reviewing' else 'resolved' end,
      reviewed_by = uid,
      reviewed_at = case when p_action in ('dismiss') or p_action in ('warning','hide','remove') then now() else reviewed_at end,
      resolution_note = clean_note
  where id = r.id
  returning * into r;

  insert into public.moderation_actions(report_id, moderator_id, action, note)
  values (p_report_id, uid, p_action, clean_note);

  insert into public.audit_logs(actor_id, action, entity_type, entity_id, metadata)
  values (uid, 'moderation_action', 'report', p_report_id,
          jsonb_build_object('action', p_action, 'target_type',
            case when r.reported_profile_id is not null then 'profile'
                 when r.reported_project_id is not null then 'project'
                 when r.reported_comment_id is not null then 'comment'
                 else 'message' end));

  return r;
end;
$$;

revoke all on function public.moderate_report_action(uuid,text,text) from public, anon, authenticated;
grant execute on function public.moderate_report_action(uuid,text,text) to authenticated;

comment on table public.moderation_actions is 'Immutable moderation action history. Written only by trusted moderation functions.';
comment on table public.user_warnings is 'User-facing moderation warnings issued by administrators.';
