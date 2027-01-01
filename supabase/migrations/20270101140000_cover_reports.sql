-- =============================================================================
-- 20270101140000_cover_reports.sql — report a bad cover, and supply a better one.
-- =============================================================================
-- A tester: "some books don't have a good picture or any picture, should add a
-- feature where we can report those and manually add one."
--
-- The hard part is not the upload. `public.media` holds ONE row per title,
-- shared by everybody, so a replacement is not a personal setting — it changes
-- what every other account sees. That cuts the feature in two:
--
--   * A title with NO cover adopts the first replacement immediately. That is
--     the tester's actual complaint, the downside is bounded (anything beats a
--     grey placeholder), and the report row names who supplied it.
--   * A title that HAS a cover does not. The report is recorded and counted,
--     and swapping a cover that already works needs a human to look — which is
--     a query against this table, not a moderation queue nobody will staff.
--
-- WHY A PATH AND NOT A URL. The obvious shape is for the client to upload, call
-- `getPublicUrl`, and hand the URL to this RPC. Then the RPC has to decide
-- whether to trust it, and it cannot: `https://evil.example/storage/v1/object/
-- public/media-covers/<their-uid>/x.jpg` satisfies every pattern a `like` can
-- express, and the database has no reliable way to know its own public host. So
-- `media.cover_path` stores the object path only. The clients resolve it with
-- `getPublicUrl`, exactly as they already do for avatars, and there is no URL
-- anywhere for anyone to forge.
--
-- Ownership is checked twice over: the path must sit in the caller's own folder,
-- AND the object must actually exist in the bucket. The first stops somebody
-- claiming another person's upload; the second stops a report pointing at
-- nothing, which would blank a cover that was merely mediocre.
--
-- Idempotent: safe to replay.
-- =============================================================================

do $$ begin
  create type public.cover_report_reason as enum ('missing', 'wrong', 'poor');
exception when duplicate_object then null; end $$;

-- -----------------------------------------------------------------------------
-- Where a replacement lives once the client has resolved it.
-- -----------------------------------------------------------------------------
-- Separate from `cover_url` rather than overwriting it. A provider's URL is
-- worth keeping even once it has been superseded: it is how the cover gets
-- restored if a replacement turns out to be wrong, and it is the only record of
-- what the catalog actually said.
alter table public.media
  add column if not exists cover_path text;

comment on column public.media.cover_path is
  'Object path in the media-covers bucket, set when a reader supplied a cover. '
  'Clients prefer it over cover_url and resolve it with getPublicUrl.';

create table if not exists public.media_cover_reports (
  id uuid primary key default gen_random_uuid(),
  media_id uuid not null references public.media(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reason public.cover_report_reason not null,
  -- Null for a plain report: "this is wrong" is worth hearing on its own from
  -- somebody who has no better picture to hand.
  replacement_path text,
  -- Stamped when this replacement became the title's cover.
  adopted_at timestamptz,
  created_at timestamptz not null default now()
);

-- One report per person per title. A second one replaces the first rather than
-- stacking, so a count of this table is a count of *people* who think a cover
-- is wrong — which is the number any review would want.
create unique index if not exists media_cover_reports_once
  on public.media_cover_reports (media_id, reporter_id);

create index if not exists media_cover_reports_media_idx
  on public.media_cover_reports (media_id);

alter table public.media_cover_reports enable row level security;

-- Readable by their author only. A count of who dislikes a cover is not
-- something the app shows anybody, and "N people reported this" would be an
-- invitation to pile on.
drop policy if exists media_cover_reports_select_own on public.media_cover_reports;
create policy media_cover_reports_select_own
  on public.media_cover_reports for select to authenticated
  using (auth.uid() = reporter_id);

-- No direct INSERT, UPDATE or DELETE policy, deliberately. Everything goes
-- through report_cover() so the ownership checks and the adoption rule cannot
-- be skipped by writing the row directly.

-- -----------------------------------------------------------------------------
-- The bucket.
-- -----------------------------------------------------------------------------
-- Public-read like avatars: a cover is shown to anyone who can see the title,
-- and the title is public. Writes are folder-scoped to the uploader's own uid,
-- which is what makes the path check in report_cover() meaningful.
insert into storage.buckets (id, name, public)
values ('media-covers', 'media-covers', true)
on conflict (id) do nothing;

drop policy if exists media_covers_read_all on storage.objects;
create policy media_covers_read_all
  on storage.objects for select
  using (bucket_id = 'media-covers');

drop policy if exists media_covers_insert_own_folder on storage.objects;
create policy media_covers_insert_own_folder
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'media-covers'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists media_covers_update_own_folder on storage.objects;
create policy media_covers_update_own_folder
  on storage.objects for update to authenticated
  using (
    bucket_id = 'media-covers'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists media_covers_delete_own_folder on storage.objects;
create policy media_covers_delete_own_folder
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'media-covers'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- -----------------------------------------------------------------------------
-- report_cover(media, reason, path) — the only way a report is written.
-- -----------------------------------------------------------------------------
create or replace function public.report_cover(
  _media_id uuid,
  _reason text,
  _replacement_path text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  _uid uuid := auth.uid();
  _reason_value public.cover_report_reason;
  _has_cover boolean;
  _adopted boolean := false;
begin
  if _uid is null then
    raise exception 'Sign in to report a cover.' using errcode = '42501';
  end if;

  -- Rule 8: the ceiling lives here, not in a disabled button. Ten an hour is
  -- generous for somebody tidying up their shelves and useless for anybody
  -- trying to churn covers.
  if not public.rl_check('cover_report:' || _uid::text, 10, interval '1 hour') then
    raise exception 'Too many cover reports. Try again later.' using errcode = '53400';
  end if;

  begin
    _reason_value := _reason::public.cover_report_reason;
  exception when invalid_text_representation then
    raise exception 'Unknown reason: %', _reason using errcode = '22023';
  end;

  -- Parenthesised rather than leaning on AND binding tighter than OR. It does,
  -- and the next person to read it should not have to know that.
  select (cover_url is not null and cover_url <> '') or (cover_path is not null)
    into _has_cover
    from public.media
   where id = _media_id;

  if _has_cover is null then
    raise exception 'No such title.' using errcode = '23503';
  end if;

  if _replacement_path is not null then
    -- Must be inside the caller's own folder. Without this, one account could
    -- attribute another account's upload to itself.
    if (storage.foldername(_replacement_path))[1] is distinct from _uid::text then
      raise exception 'A replacement must be your own upload.' using errcode = '42501';
    end if;

    -- And must actually be there. A report pointing at nothing would blank a
    -- cover that was merely mediocre.
    if not exists (
      select 1 from storage.objects
       where bucket_id = 'media-covers' and name = _replacement_path
    ) then
      raise exception 'That upload is not in the bucket.' using errcode = '23503';
    end if;
  end if;

  insert into public.media_cover_reports (media_id, reporter_id, reason, replacement_path)
  values (_media_id, _uid, _reason_value, _replacement_path)
  on conflict (media_id, reporter_id) do update
    set reason = excluded.reason,
        replacement_path = excluded.replacement_path,
        created_at = now();

  -- The whole of the adoption rule, in one condition: a replacement, and
  -- nothing there to lose.
  if _replacement_path is not null and not _has_cover then
    update public.media set cover_path = _replacement_path where id = _media_id;
    update public.media_cover_reports
       set adopted_at = now()
     where media_id = _media_id and reporter_id = _uid;
    _adopted := true;
  end if;

  return jsonb_build_object('adopted', _adopted);
end;
$$;

revoke all on function public.report_cover(uuid, text, text) from public;
grant execute on function public.report_cover(uuid, text, text) to authenticated;

comment on function public.report_cover(uuid, text, text) is
  'Record that a title''s cover is wrong, optionally with a replacement the '
  'caller has already uploaded to media-covers/<uid>/. Adopts the replacement '
  'only when the title has no cover at all. Rate-limited to 10 an hour.';
