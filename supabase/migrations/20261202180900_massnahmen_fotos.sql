alter table public.massnahmen
add column if not exists fotos jsonb not null default '[]'::jsonb;

insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'massnahmen-fotos',
  'massnahmen-fotos',
  false,
  10485760,
  array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'image/heic',
    'image/heif'
  ]
)
on conflict (id) do nothing;

create policy "Allow reading massnahmen photos"
on storage.objects
for select
to anon, authenticated
using (
  bucket_id = 'massnahmen-fotos'
  and (storage.foldername(name))[1] = 'massnahmen'
);

create policy "Allow uploading massnahmen photos"
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'massnahmen-fotos'
  and (storage.foldername(name))[1] = 'massnahmen'
);

create policy "Allow deleting massnahmen photos"
on storage.objects
for delete
to anon, authenticated
using (
  bucket_id = 'massnahmen-fotos'
  and (storage.foldername(name))[1] = 'massnahmen'
);
