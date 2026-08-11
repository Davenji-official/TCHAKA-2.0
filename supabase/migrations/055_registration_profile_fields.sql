-- ============================================================
-- TCHAKA 2.0
-- Migration 055
-- Richer registration: phone + terms acceptance timestamp, and
-- teach handle_new_user() to read country/city/phone from signup
-- metadata (it already read username/full_name/avatar_url).
-- ============================================================


-- ============================================================
-- 1. NEW COLUMNS
-- ============================================================

alter table public.profiles
    add column if not exists phone text;

alter table public.profiles
    add column if not exists terms_accepted_at timestamptz;


-- ============================================================
-- 2. UPDATED SIGNUP TRIGGER
-- Same function as migration 017, extended to also populate
-- country, city, phone, and terms_accepted_at from the signup
-- call's metadata. terms_accepted_at is stamped unconditionally:
-- the Flutter registration form requires checking the terms
-- checkbox before it will call signUp() at all, so by the time
-- this trigger runs, consent was already given.
-- ============================================================

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin

    insert into public.profiles (
        id,
        username,
        full_name,
        avatar_url,
        country,
        city,
        phone,
        terms_accepted_at
    )
    values (
        new.id,

        nullif(
            coalesce(new.raw_user_meta_data ->> 'username', ''),
            ''
        ),

        nullif(
            coalesce(
                new.raw_user_meta_data ->> 'full_name',
                new.raw_user_meta_data ->> 'name',
                ''
            ),
            ''
        ),

        nullif(
            coalesce(new.raw_user_meta_data ->> 'avatar_url', ''),
            ''
        ),

        nullif(
            coalesce(new.raw_user_meta_data ->> 'country', ''),
            ''
        ),

        nullif(
            coalesce(new.raw_user_meta_data ->> 'city', ''),
            ''
        ),

        nullif(
            coalesce(new.raw_user_meta_data ->> 'phone', ''),
            ''
        ),

        now()
    )

    on conflict (id) do nothing;

    return new;
end;
$$;


-- ============================================================
-- END OF MIGRATION 055
-- ============================================================
