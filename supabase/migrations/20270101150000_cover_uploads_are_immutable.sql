-- =============================================================================
-- 20270101150000_cover_uploads_are_immutable.sql — close the bait-and-switch.
-- =============================================================================
-- 20270101140000_cover_reports.sql gave the media-covers bucket the same four
-- policies as avatars: read for everyone, and insert / update / delete scoped
-- to the uploader's own folder. For an avatar that is right — the path is
-- stable (`<uid>/avatar.jpg`) and changing your picture means overwriting it.
--
-- For a cover it is a hole, and a bad one. `report_cover()` checks that the
-- object exists and sits in the caller's folder, and `media.cover_path` then
-- points at it — but the uploader kept UPDATE on that path. So: upload a real
-- book jacket, have it adopted because the title had no cover, then overwrite
-- the bytes with anything at all. Every account on venn is now looking at
-- whatever replaced it, on a row nobody reviewed again. DELETE is the milder
-- version of the same thing: remove the object and the cover goes blank.
--
-- Covers do not need either. The path carries a random suffix, so a second
-- attempt is a second object rather than an overwrite, and nothing in the
-- product deletes one. An adopted cover is shared property from the moment it
-- is adopted; leaving it mutable by one person was the mistake.
--
-- ONE THING KEPT ON PURPOSE. The bucket stays public-read. A cover is shown
-- to anyone who can see the title, and the title is public — scoping reads to
-- the uploader's own folder would break every cover on the site. The
-- consequence worth naming is that an upload which was NOT adopted is public
-- too, at a path somebody would have to be told to find. Anyone uploading a
-- replacement is offering a picture for everybody to see, so that is the deal
-- they are already making; it is not a leak of anything they kept private.
--
-- Idempotent: safe to replay.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- An upload is write-once.
-- -----------------------------------------------------------------------------
drop policy if exists media_covers_update_own_folder on storage.objects;
drop policy if exists media_covers_delete_own_folder on storage.objects;

-- -----------------------------------------------------------------------------
-- The ceiling is the bucket's, not the button's.
-- -----------------------------------------------------------------------------
-- Rule 8: both clients check the size and the type before they upload, and
-- both checks are UX — anything on the user's device can be bypassed by not
-- using the device. These are the same two numbers where they are actually
-- enforced. `do update` rather than `do nothing` so a replay applies them to a
-- bucket the previous migration already created.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'media-covers',
  'media-covers',
  true,
  4194304, -- 4 MiB; matches COVER_MAX_BYTES / CoverReport.maximumBytes
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- -----------------------------------------------------------------------------
-- A path is a path.
-- -----------------------------------------------------------------------------
-- `public.media` is insertable by any authenticated account with
-- `with check (true)`, because the composer creates catalog rows as people log
-- things. That means `cover_path` can be set directly on a NEW row, without
-- going through `report_cover()` — which is no worse than `cover_url`, already
-- unconstrained, and which cannot touch an EXISTING title because `media` has
-- no update policy at all.
--
-- What is worth constraining is the shape, so the column cannot hold something
-- that is not an object path: one uuid folder, one file, no traversal
-- segments. `storage.foldername()` treats names as opaque strings and the
-- existence check in `report_cover()` requires the object to really be there,
-- so '..' was never resolvable — this makes a value that looks like an attack
-- impossible to store rather than merely harmless.
do $$ begin
  alter table public.media
    add constraint media_cover_path_shape
    check (
      cover_path is null
      or cover_path ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9._-]+$'
    );
exception when duplicate_object then null; end $$;

comment on constraint media_cover_path_shape on public.media is
  'A cover path is one uuid folder and one filename. The uuid is the '
  'uploader''s, which is what the bucket policy and report_cover() both check.';
