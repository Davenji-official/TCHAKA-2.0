-- ============================================================
-- TCHAKA 2.0
-- Migration 064
-- Reposting a status to your own story ("republier"). The
-- repost is a normal status row — it shows up in the reposter's
-- own story bar, expires after its own 24h like any other status
-- — just tagged with which status it came from, so the viewer
-- can credit the original author.
-- ============================================================

alter table public.statuses
    add column if not exists repost_of_status_id uuid
        references public.statuses(id)
        on delete set null;

create index if not exists statuses_repost_of_idx
    on public.statuses (repost_of_status_id)
    where repost_of_status_id is not null;

-- ============================================================
-- END OF MIGRATION 064
-- ============================================================
