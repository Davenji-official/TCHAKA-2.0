-- TCHAKA 2.0 — Sprint 12
-- Real device media uploads for projects, urgent needs and Shorts.

-- PROJECT MEDIA: images + videos. The table already supports both;
-- this migration opens the Storage bucket to video as well.
update storage.buckets
set public = true,
    file_size_limit = 104857600,
    allowed_mime_types = array[
      'image/jpeg','image/png','image/webp',
      'video/mp4','video/quicktime'
    ]
where id = 'project-media';

-- URGENT MEDIA
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'urgent-media', 'urgent-media', true, 104857600,
  array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime']
)
on conflict (id) do update set
  public = true,
  file_size_limit = 104857600,
  allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.urgent_media (
  id uuid primary key default gen_random_uuid(),
  urgency_id uuid not null references public.urgent_needs(id) on delete cascade,
  uploaded_by uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null unique,
  media_type text not null check (media_type in ('image','video')),
  mime_type text,
  file_size_bytes bigint check (file_size_bytes is null or file_size_bytes >= 0),
  width integer check (width is null or width > 0),
  height integer check (height is null or height > 0),
  duration_seconds numeric(12,3),
  sort_order integer not null default 0 check (sort_order >= 0),
  created_at timestamptz not null default now()
);

create index if not exists urgent_media_urgency_idx on public.urgent_media(urgency_id, sort_order, created_at desc);
alter table public.urgent_media enable row level security;

drop policy if exists urgent_media_select on public.urgent_media;
create policy urgent_media_select on public.urgent_media for select to authenticated using (exists (
  select 1 from public.urgent_needs u where u.id = urgent_media.urgency_id
));

drop policy if exists urgent_media_insert on public.urgent_media;
create policy urgent_media_insert on public.urgent_media for insert to authenticated with check (
  uploaded_by = auth.uid() and exists (
    select 1 from public.urgent_needs u where u.id = urgent_media.urgency_id and u.author_id = auth.uid()
  )
);

drop policy if exists urgent_media_delete on public.urgent_media;
create policy urgent_media_delete on public.urgent_media for delete to authenticated using (
  uploaded_by = auth.uid() or exists (
    select 1 from public.urgent_needs u where u.id = urgent_media.urgency_id and u.author_id = auth.uid()
  )
);

drop policy if exists urgent_media_storage_insert on storage.objects;
create policy urgent_media_storage_insert on storage.objects for insert to authenticated with check (
  bucket_id = 'urgent-media' and split_part(name, '/', 1) = auth.uid()::text
  and exists (select 1 from public.urgent_needs u where u.id::text = split_part(name, '/', 2) and u.author_id = auth.uid())
);

drop policy if exists urgent_media_storage_select on storage.objects;
create policy urgent_media_storage_select on storage.objects for select to public using (bucket_id = 'urgent-media');

drop policy if exists urgent_media_storage_delete on storage.objects;
create policy urgent_media_storage_delete on storage.objects for delete to authenticated using (
  bucket_id = 'urgent-media' and split_part(name, '/', 1) = auth.uid()::text
);

-- Keep the bucket used by Shorts/stories compatible with camera/gallery video.
update storage.buckets
set public = true,
    file_size_limit = 104857600,
    allowed_mime_types = array[
      'image/jpeg','image/png','image/webp','video/mp4','video/quicktime'
    ]
where id = 'status-media';

