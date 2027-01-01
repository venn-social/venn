import { ProfileRow } from "@/components/ProfileRow";
import { StarIcon } from "@/components/Icon";
import { FAVORITES } from "@/lib/favoritesShelf";
import { FRIENDS_HEADING, theirStanding, type FriendStanding } from "@/lib/mediaSocial";
import type { MediaKind } from "@/lib/media";

/** The same claim as `IN_FAVORITES`, about somebody else. */
const IN_THEIR_FAVORITES = `In their ${FAVORITES}`;

interface MediaFriendsProps {
  standings: FriendStanding[];
  kind: MediaKind;
}

/**
 * The people you follow who have this title, and what each of them did
 * with it. Mirrors iOS's `MediaFriendsSection.swift` (CLAUDE.md rule 17).
 *
 * This is the other half of the tester's "disjointed" complaint. The app
 * could already tell you a title existed and could already tell you what
 * you thought of it; what it could never tell you is the thing you
 * actually open a title to find out — whether anybody you trust has read
 * it, and whether they got anything out of it.
 *
 * Renders nothing at all when nobody has it. An empty "Your people"
 * heading over a blank space is a worse answer than no heading: it says
 * the feature is broken rather than that the question has no answer yet.
 */
export function MediaFriends({ standings, kind }: MediaFriendsProps) {
  if (standings.length === 0) return null;

  return (
    <section className="flex flex-col gap-1">
      <h2 className="font-semibold text-(--color-text-primary)">{FRIENDS_HEADING}</h2>
      <ul className="flex flex-col">
        {standings.map((standing) => (
          <li key={standing.userId}>
            <ProfileRow
              profile={standing}
              detail={theirStanding(standing.action, standing.rating, kind)}
              trailing={
                standing.inFavorites ? (
                  // Same shape and same sentence as the star on a cover
                  // (`LibraryTile`), so one glyph means one thing across
                  // the app. The icon set is deliberately aria-hidden, so
                  // the words live beside it rather than on it.
                  <span title={IN_THEIR_FAVORITES} className="text-(--color-accent)">
                    <StarIcon size={14} filled />
                    <span className="sr-only">{IN_THEIR_FAVORITES}</span>
                  </span>
                ) : null
              }
            />
          </li>
        ))}
      </ul>
    </section>
  );
}
