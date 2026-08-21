-- ============================================================
-- TCHAKA 2.0
-- Migration 067
-- Shorts: permanent, publicly browsable vertical videos —
-- distinct from the 24h statuses they otherwise share every
-- table with. Deliberately not a parallel system: a short IS a
-- status (same table, same likes/comments/reposts/RLS), just
-- flagged is_short and given a far-future expires_at instead of
-- the usual +24h default. Every interaction already built for
-- statuses (migrations 058/064/065) works on shorts for free.
-- ============================================================

alter table public.statuses
    add column if not exists is_short boolean not null default false;

create index if not exists statuses_shorts_idx
    on public.statuses (is_short, created_at desc)
    where is_short = true;

-- ============================================================
-- END OF MIGRATION 067
-- ============================================================
