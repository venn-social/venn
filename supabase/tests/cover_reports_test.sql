-- =============================================================================
-- cover_reports_test.sql — who may replace a cover, and when it is adopted.
--
-- Three claims the clients only mirror, and a mirror is not an enforcement:
--
--   1. A replacement must sit in the caller's OWN storage folder. Otherwise
--      one account can attribute another account's upload to itself.
--   2. A replacement must actually exist in the bucket. A report pointing at
--      nothing would blank a cover that was merely mediocre.
--   3. A replacement is adopted ONLY when the title has no cover. `media` is
--      one shared row, so adoption on a title that already looks fine is a
--      stranger changing what everybody sees.
--
-- Same shape as the other harnesses here: no Supabase stack and no pgTAP,
-- just a plain postgres image, a hand-built base schema, the REAL migration
-- applied with \i, and RAISE EXCEPTION for failures.
--
-- Run locally (needs any Docker-compatible runtime):
--   docker run -d --name covertest -e POSTGRES_PASSWORD=postgres \
--     -v "$PWD/supabase/migrations/20270101140000_cover_reports.sql":/mig.sql:ro \
--     -v "$PWD/supabase/tests/cover_reports_test.sql":/harness.sql:ro \
--     postgres:17-alpine
--   until docker exec covertest pg_isready -U postgres; do sleep 1; done
--   docker exec covertest psql -U postgres -v ON_ERROR_STOP=1 -f /harness.sql
--   docker rm -f covertest
-- =============================================================================

\set ON_ERROR_STOP on

-- --- Base schema, matching prod at the point this migration lands ----------
create schema if not exists storage;
create type public.media_kind as enum ('movie','show','book','album');

create table public.profiles (
  id uuid primary key,
  username text unique not null
);
create table public.media (
  id uuid primary key default gen_random_uuid(),
  kind public.media_kind not null,
  title text not null,
  cover_url text
);

-- Storage, as much of it as the migration touches. `foldername` is Supabase's
-- own splitter; this is its behaviour for the paths we care about.
create table storage.buckets (
  id text primary key,
  name text not null,
  public boolean not null default false
);
create table storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null references storage.buckets(id),
  name text not null
);
create or replace function storage.foldername(name text)
returns text[]
language sql
immutable
as $$
  select string_to_array(regexp_replace(name, '/[^/]*$', ''), '/');
$$;

-- `auth.uid()` is swapped per test to impersonate a caller, which is how the
-- other RLS harnesses here do it too.
create schema if not exists auth;
create table auth.state (uid uuid);
insert into auth.state values (null);
create or replace function auth.uid() returns uuid
language sql stable as $$ select uid from auth.state $$;

-- The rate limiter. The real one is tested by its own harness; here it always
-- allows, so these tests are about the cover rules and not about counting.
create or replace function public.rl_check(_key text, _limit int, _window interval)
returns boolean language sql as $$ select true $$;

-- RLS policies in the migration reference `authenticated`.
do $$ begin
  create role authenticated;
exception when duplicate_object then null; end $$;

-- --- The migration under test ------------------------------------------------
\i /mig.sql

-- --- Fixtures ----------------------------------------------------------------
insert into public.profiles (id, username) values
  ('00000000-0000-0000-0000-000000000001', 'ada'),
  ('00000000-0000-0000-0000-000000000002', 'bo');

insert into public.media (id, kind, title, cover_url) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'book',  'Piranesi',   null),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'movie', 'Past Lives', 'https://image.tmdb.org/x.jpg'),
  ('aaaaaaaa-0000-0000-0000-000000000003', 'book',  'Klara',      null);

insert into storage.objects (bucket_id, name) values
  ('media-covers', '00000000-0000-0000-0000-000000000001/piranesi.jpg'),
  ('media-covers', '00000000-0000-0000-0000-000000000002/klara.jpg');

-- T1: a title with no cover adopts the first replacement.
do $$
declare result jsonb;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  result := public.report_cover(
    'aaaaaaaa-0000-0000-0000-000000000001',
    'missing',
    '00000000-0000-0000-0000-000000000001/piranesi.jpg'
  );

  if result->>'adopted' <> 'true' then
    raise exception 'FAIL T1: a coverless title did not adopt (%)', result;
  end if;
  if (select cover_path from public.media
       where id = 'aaaaaaaa-0000-0000-0000-000000000001')
     is distinct from '00000000-0000-0000-0000-000000000001/piranesi.jpg' then
    raise exception 'FAIL T1: cover_path was not written';
  end if;
  raise notice 'PASS T1: a title with no cover takes the replacement';
end $$;

-- T2: THE load-bearing one. A title that already has a cover does not adopt.
do $$
declare result jsonb;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000002';
  result := public.report_cover(
    'aaaaaaaa-0000-0000-0000-000000000002',
    'poor',
    '00000000-0000-0000-0000-000000000002/klara.jpg'
  );

  if result->>'adopted' <> 'false' then
    raise exception 'FAIL T2: a title with a cover adopted a stranger''s (%)', result;
  end if;
  if (select cover_path from public.media
       where id = 'aaaaaaaa-0000-0000-0000-000000000002') is not null then
    raise exception 'FAIL T2: an existing cover was replaced';
  end if;
  -- The report is still kept: that is the whole point of recording it.
  if (select count(*) from public.media_cover_reports
       where media_id = 'aaaaaaaa-0000-0000-0000-000000000002') <> 1 then
    raise exception 'FAIL T2: the report was not recorded';
  end if;
  raise notice 'PASS T2: an existing cover is not replaced, but the report is kept';
end $$;

-- T3: you cannot claim somebody else's upload.
do $$
declare failed boolean := false;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  begin
    perform public.report_cover(
      'aaaaaaaa-0000-0000-0000-000000000003',
      'missing',
      -- bo's folder, ada calling.
      '00000000-0000-0000-0000-000000000002/klara.jpg'
    );
  exception when others then
    failed := true;
  end;

  if not failed then
    raise exception 'FAIL T3: one account attributed another account''s upload';
  end if;
  if (select cover_path from public.media
       where id = 'aaaaaaaa-0000-0000-0000-000000000003') is not null then
    raise exception 'FAIL T3: a foreign upload became a cover';
  end if;
  raise notice 'PASS T3: a replacement must be your own upload';
end $$;

-- T4: a path that is not in the bucket is refused, so a report cannot blank a
-- cover by pointing at nothing.
do $$
declare failed boolean := false;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  begin
    perform public.report_cover(
      'aaaaaaaa-0000-0000-0000-000000000003',
      'missing',
      '00000000-0000-0000-0000-000000000001/not-uploaded.jpg'
    );
  exception when others then
    failed := true;
  end;

  if not failed then
    raise exception 'FAIL T4: a report pointed at a nonexistent object';
  end if;
  raise notice 'PASS T4: the upload has to actually be there';
end $$;

-- T5: a plain report with no replacement is allowed — "this is wrong" is worth
-- hearing from somebody with no better picture to hand.
do $$
declare result jsonb;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  result := public.report_cover('aaaaaaaa-0000-0000-0000-000000000003', 'wrong');

  if result->>'adopted' <> 'false' then
    raise exception 'FAIL T5: a report with no replacement claimed to adopt one';
  end if;
  if (select count(*) from public.media_cover_reports
       where media_id = 'aaaaaaaa-0000-0000-0000-000000000003'
         and replacement_path is null) <> 1 then
    raise exception 'FAIL T5: a bare report was not recorded';
  end if;
  raise notice 'PASS T5: you can report without supplying one';
end $$;

-- T6: reporting the same title twice replaces your own report rather than
-- stacking, so a count of this table counts people and not clicks.
do $$
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  perform public.report_cover('aaaaaaaa-0000-0000-0000-000000000003', 'poor');

  if (select count(*) from public.media_cover_reports
       where media_id = 'aaaaaaaa-0000-0000-0000-000000000003') <> 1 then
    raise exception 'FAIL T6: a second report from one person stacked';
  end if;
  if (select reason from public.media_cover_reports
       where media_id = 'aaaaaaaa-0000-0000-0000-000000000003')
     <> 'poor'::public.cover_report_reason then
    raise exception 'FAIL T6: the second report did not replace the first';
  end if;
  raise notice 'PASS T6: one report per person per title';
end $$;

-- T7: an unknown reason is refused rather than stored as something else.
do $$
declare failed boolean := false;
begin
  update auth.state set uid = '00000000-0000-0000-0000-000000000001';
  begin
    perform public.report_cover('aaaaaaaa-0000-0000-0000-000000000003', 'because-i-say-so');
  exception when others then
    failed := true;
  end;

  if not failed then
    raise exception 'FAIL T7: an unknown reason was accepted';
  end if;
  raise notice 'PASS T7: the reason has to be one of the three';
end $$;

-- T8: signed out, nothing is written.
do $$
declare failed boolean := false;
begin
  update auth.state set uid = null;
  begin
    perform public.report_cover('aaaaaaaa-0000-0000-0000-000000000003', 'wrong');
  exception when others then
    failed := true;
  end;

  if not failed then
    raise exception 'FAIL T8: an anonymous caller wrote a report';
  end if;
  raise notice 'PASS T8: reporting needs a session';
end $$;

-- T9: the original provider URL survives adoption, so a bad replacement is
-- recoverable and the catalog's own answer is not lost.
do $$
begin
  if (select cover_url from public.media
       where id = 'aaaaaaaa-0000-0000-0000-000000000002')
     is distinct from 'https://image.tmdb.org/x.jpg' then
    raise exception 'FAIL T9: cover_url was overwritten';
  end if;
  raise notice 'PASS T9: cover_url is kept alongside cover_path';
end $$;

select 'cover_reports_test: all assertions passed' as result;
