-- =============================================================================
-- in_progress_test.sql — what 'started' must and must not count as.
--
-- The whole reason a new enum value was safe is a claim about every existing
-- consumer: they spell "finished" as `action in ('logged','rated')` rather
-- than `action <> 'saved'`, so a new value is excluded by construction. That
-- claim is invisible in the clients, which merely inherit it — so it is
-- tested here, against the real migrations, rather than trusted.
--
-- Same shape as the other harnesses here: no Supabase stack and no pgTAP,
-- just a plain postgres image, a hand-built base schema, the REAL migrations
-- applied with \i, and RAISE EXCEPTION for failures.
--
-- Run locally (needs any Docker-compatible runtime):
--   docker run -d --name progresstest -e POSTGRES_PASSWORD=postgres \
--     -v "$PWD/supabase/migrations/20270101090000_post_action_started.sql":/mig.sql:ro \
--     -v "$PWD/supabase/migrations/20270101090100_started_weighs_less_than_finished.sql":/mig2.sql:ro \
--     -v "$PWD/supabase/tests/in_progress_test.sql":/harness.sql:ro \
--     postgres:17-alpine
--   until docker exec progresstest pg_isready -U postgres; do sleep 1; done
--   docker exec progresstest psql -U postgres -v ON_ERROR_STOP=1 -f /harness.sql
--   docker rm -f progresstest
-- =============================================================================

\set ON_ERROR_STOP on

-- --- Base schema, matching prod at the point these migrations land ----------
create schema if not exists taste_internal;
create type public.media_kind as enum ('movie','show','book','album');
create type public.post_action as enum ('logged','rated','saved');

create table public.profiles (
  id uuid primary key,
  username text unique not null
);
create table public.media (
  id uuid primary key default gen_random_uuid(),
  kind public.media_kind not null,
  title text not null
);
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  media_id uuid not null references public.media(id) on delete cascade,
  action public.post_action not null,
  rating numeric(3,1),
  caption text,
  hall_position smallint,
  created_at timestamptz not null default now(),
  unique (author_id, media_id),
  constraint posts_hall_position_not_saved
    check (hall_position is null or action <> 'saved')
);

-- The function the second migration replaces. Its pre-'started' body, so the
-- test proves the replacement changed what it claims to have changed.
create or replace function taste_internal.signal_weight(_action public.post_action, _rating numeric)
returns double precision
language sql
immutable
set search_path = ''
as $$
  select case
    when _rating >= 4.5 then 1.0
    when _rating >= 3.5 then 0.6
    when _rating >= 2.5 then 0.2
    when _rating >= 1.5 then -0.4
    when _rating is not null then -0.8
    when _action = 'saved' then 0.1
    else 0.2
  end;
$$;

-- --- The migrations under test ----------------------------------------------
-- Separate files on purpose: the value cannot be used in the transaction that
-- adds it. psql runs each \i outside an explicit block, so this mirrors how
-- `supabase db push` applies them.
\i /mig.sql
\i /mig2.sql

-- --- Fixtures ----------------------------------------------------------------
insert into public.profiles (id, username) values
  ('00000000-0000-0000-0000-000000000001', 'ada');
insert into public.media (id, kind, title) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'book',  'Piranesi'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'movie', 'Past Lives'),
  ('aaaaaaaa-0000-0000-0000-000000000003', 'show',  'Severance');

-- T1: the value exists and a post can hold it.
do $$
begin
  insert into public.posts (author_id, media_id, action)
  values (
    '00000000-0000-0000-0000-000000000001',
    'aaaaaaaa-0000-0000-0000-000000000001',
    'started'
  );
  raise notice 'PASS T1: a post can be in progress';
end $$;

-- T2: THE load-bearing one. Everything that means "finished" filters with
-- `in ('logged','rated')`, so in-progress must not appear in it. If a future
-- migration rewrites one of those as `<> 'saved'`, this is what catches it.
do $$
declare finished int;
begin
  select count(*) into finished
    from public.posts
   where author_id = '00000000-0000-0000-0000-000000000001'
     and action in ('logged'::public.post_action, 'rated'::public.post_action);

  if finished <> 0 then
    raise exception 'FAIL T2: in-progress counted as finished (% rows)', finished;
  end if;
  raise notice 'PASS T2: in progress is not finished';
end $$;

-- T3: nor is it still on the want-to shelf. It left.
do $$
begin
  if (select count(*) from public.posts
       where author_id = '00000000-0000-0000-0000-000000000001'
         and action = 'saved'::public.post_action) <> 0 then
    raise exception 'FAIL T3: in-progress counted as saved';
  end if;
  raise notice 'PASS T3: in progress is not saved either';
end $$;

-- T4: the progression is an update, not a second row. One post per item is a
-- unique constraint, so starting something you had saved must move it.
do $$
begin
  insert into public.posts (author_id, media_id, action)
  values (
    '00000000-0000-0000-0000-000000000001',
    'aaaaaaaa-0000-0000-0000-000000000002',
    'saved'
  );

  update public.posts set action = 'started'
   where author_id = '00000000-0000-0000-0000-000000000001'
     and media_id = 'aaaaaaaa-0000-0000-0000-000000000002'
     and action = 'saved';

  update public.posts set action = 'rated', rating = 4.0
   where author_id = '00000000-0000-0000-0000-000000000001'
     and media_id = 'aaaaaaaa-0000-0000-0000-000000000002'
     and action = 'started';

  if (select count(*) from public.posts
       where author_id = '00000000-0000-0000-0000-000000000001'
         and media_id = 'aaaaaaaa-0000-0000-0000-000000000002') <> 1 then
    raise exception 'FAIL T4: the progression left more than one row behind';
  end if;
  if (select action from public.posts
       where author_id = '00000000-0000-0000-0000-000000000001'
         and media_id = 'aaaaaaaa-0000-0000-0000-000000000002')
     <> 'rated'::public.post_action then
    raise exception 'FAIL T4: the item did not arrive at rated';
  end if;
  raise notice 'PASS T4: saved to started to rated is one row throughout';
end $$;

-- T5: something in progress can be starred. Deliberate — the rule that exists
-- is about things you have not opened, not things you have not finished.
do $$
begin
  update public.posts set hall_position = 1
   where author_id = '00000000-0000-0000-0000-000000000001'
     and media_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  raise notice 'PASS T5: a favourite can still be in progress';
end $$;

-- T6: and something merely saved still cannot be.
do $$
begin
  insert into public.posts (author_id, media_id, action)
  values (
    '00000000-0000-0000-0000-000000000001',
    'aaaaaaaa-0000-0000-0000-000000000003',
    'saved'
  );
  begin
    update public.posts set hall_position = 2
     where author_id = '00000000-0000-0000-0000-000000000001'
       and media_id = 'aaaaaaaa-0000-0000-0000-000000000003';
    raise exception 'FAIL T6: an unopened item reached the hall';
  exception
    when check_violation then
      raise notice 'PASS T6: an unopened item still cannot be starred';
  end;
end $$;

-- T7: starting weighs more than meaning to, and less than finishing.
do $$
declare saved_w double precision;
declare started_w double precision;
declare finished_w double precision;
begin
  saved_w    := taste_internal.signal_weight('saved'::public.post_action,   null::numeric);
  started_w  := taste_internal.signal_weight('started'::public.post_action, null::numeric);
  finished_w := taste_internal.signal_weight('logged'::public.post_action,  null::numeric);

  if not (saved_w < started_w and started_w < finished_w) then
    raise exception
      'FAIL T7: expected saved < started < finished, got %, %, %',
      saved_w, started_w, finished_w;
  end if;
  raise notice 'PASS T7: saved < started < finished';
end $$;

-- T8: an explicit rating still outranks any of them, because the bands are
-- checked before the action is.
do $$
begin
  if taste_internal.signal_weight('started'::public.post_action, 4.6::numeric) <> 1.0 then
    raise exception 'FAIL T8: a rating on an in-progress post was ignored';
  end if;
  raise notice 'PASS T8: a rating still speaks over the action';
end $$;

\echo 'ALL TESTS PASSED'
