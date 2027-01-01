-- =============================================================================
-- Starting something is weaker evidence than finishing it.
--
-- `signal_weight` scores a post for the taste engine. Its unrated branches
-- were written when there were two of them:
--
--   when _action = 'saved' then 0.1   -- you mean to
--   else 0.2                          -- you did, and said nothing about it
--
-- 'started' (20270101090000) falls into that `else`, which would score being
-- half-way through a novel exactly as highly as having finished one. It is
-- not nothing — you picked it up, which 'saved' does not tell you — but it is
-- not the same as having stayed with it to the end. People abandon things.
--
-- 0.15 sits between the two, and the ordering is the part that matters:
-- saved < started < finished-and-unrated < any explicit rating above a shrug.
--
-- Rated bands are untouched; see 20261231130000_five_tier_signal_weight.sql
-- for why the top tier is 1.0 rather than double the one below it.
-- =============================================================================

create or replace function taste_internal.signal_weight(_action public.post_action, _rating numeric)
returns double precision
language sql
immutable
set search_path = ''
as $$
  select case
    when _rating >= 4.5 then 1.0    -- Don't Miss It
    when _rating >= 3.5 then 0.6    -- Worth It
    when _rating >= 2.5 then 0.2    -- Maybe — a shrug, same as an unrated log
    when _rating >= 1.5 then -0.4   -- Not For Me
    when _rating is not null then -0.8  -- Don't Bother
    when _action = 'saved' then 0.1
    when _action = 'started' then 0.15
    else 0.2
  end;
$$;

comment on function taste_internal.signal_weight(public.post_action, numeric) is
  'Weight of one post as a taste signal. Rated bands match the five '
  'recommendation tiers on both clients; unrated posts are scored by how far '
  'the author got. See 20270101090100_started_weighs_less_than_finished.sql.';
