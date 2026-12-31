/**
 * What to call the handful of things that represent you.
 *
 * The shelf was labelled **"Starred"** and the composer's control said **"Add
 * to your profile"**, which is two names for one place and neither of them is
 * the word anybody used. The feedback was literally *"the favorites list
 * seems to be gone?"* — it was not gone, it was the first tab on the profile,
 * under a name nobody was looking for.
 *
 * So: **Favorites**, everywhere, with the star as its mark. ★ is Favorites, 🔖
 * is Up Next, ♥ is somebody liking a post, and venn's own verdict is five
 * thumbs. Four symbols, four meanings, no overlap — which is the end of a
 * question that got asked three separate times.
 *
 * Membership is one column, `posts.hall_position`: null means not a favorite,
 * 1..12 is the place in the grid. The internal name stays `hall` because the
 * database, its RLS and its `reorder_hall` RPC all use it and renaming a
 * shipped column to fix a label would be the tail wagging the dog. This file
 * is the whole of the copy layer, the same way `savedShelf.ts` is for Up Next.
 *
 * Ported to iOS as `FavoritesShelf.swift`. Copy matches across platforms
 * (rule 17).
 */

/** The shelf's name, wherever it is named as a place. */
export const FAVORITES = "Favorites";

/** The call to action. */
export const ADD_TO_FAVORITES = `Add to ${FAVORITES}`;

/** The same control once the thing is already there. */
export const IN_FAVORITES = `In ${FAVORITES}`;

/** What is announced after it lands. */
export const FAVORITES_CONFIRMATION = `Added to ${FAVORITES}`;

/**
 * How many things may represent you at once.
 *
 * Kept scarce deliberately. A collection records what you got through and
 * Favorites says what you would hand to somebody — and those are only
 * different if the second one has an edge. Forty posts already sit at the top
 * rating against these twelve slots, which is the argument made by the data:
 * "I would not miss this" and "this is me" are not the same claim.
 *
 * Enforced by the database, not here — a range check plus a unique index per
 * author — so nothing counts before inserting and two tabs cannot both claim
 * a twelfth slot.
 */
export const FAVORITES_CAPACITY = 12;

/** What to say when there is no room left. */
export const FAVORITES_FULL = `${FAVORITES} is full — remove one to add another`;
