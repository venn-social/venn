-- Teach the taste engine the five-tier recommendation scale.
--
-- venn's rating stopped being a three-way sentiment (Love / Like / Dislike,
-- written as 5 / 3 / 1) and became five tiers written as 5 / 4 / 3 / 2 / 1:
--
--   5  Don't Miss It
--   4  Worth It
--   3  Maybe
--   2  Not For Me
--   1  Don't Bother
--
-- `taste_internal.signal_weight` had three bands and a comment asserting that
-- "ratings are written as 5 / 3 / 1 by both clients and both importers". That
-- is no longer true, and the arithmetic went wrong in both directions:
--
--   * A 4 ("Worth It") landed in the `>= 3` band at 0.6, which is right by
--     luck rather than by design.
--   * A 3 ("Maybe") landed in the *same* 0.6 band as a genuine recommendation,
--     so "it was fine" counted as "worth your time".
--   * A 2 ("Not For Me") fell through to the catch-all at -0.8, the same
--     weight as "Don't Bother" — so declining to recommend something scored
--     exactly as harshly as telling people to avoid it.
--
-- Function body only. No column changes: `posts.rating` is already a
-- `numeric(2,1)` constrained to 0–5, so every tier fits the column it has
-- always had, and `create or replace` leaves dependent views untouched.
--
-- Data written before this ships is corrected separately, by
-- `web/scripts/rescue-like-ratings.ts` — a re-runnable script rather than
-- values in a migration (CLAUDE.md rule 14).

-- The bands are the half-point either side of each tier, matching
-- `ratingToRecommendation` on web and `Recommendation.init?(rating:)` on iOS,
-- so an imported half-star rating weighs the same as the tier it displays as.
--
-- Why "Maybe" weighs exactly what an unrated log weighs (0.2): saying "it was
-- fine" and saying nothing at all are the same amount of evidence that you
-- would want more like it. The tiers still differ everywhere it matters —
-- averages, stats, and what the profile shows — but as a recommendation
-- signal they are the same shrug, and pretending otherwise would let a wall
-- of middling logs drift somebody's recommendations.
--
-- Why the top tier is not worth double the one below it (1.0 against 0.6):
-- Netflix shipped the same doubled-thumb idea in 2022 and said explicitly
-- that two thumbs is not twice the weight of one. A scale people reach for
-- freely has to stay cheap to use; making the top tier dominate would punish
-- enthusiasm.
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
    else 0.2
  end;
$$;

comment on function taste_internal.signal_weight(public.post_action, numeric) is
  'Weight of one post as a taste signal. Bands match the five recommendation '
  'tiers on both clients; see 20261231130000_five_tier_signal_weight.sql.';
