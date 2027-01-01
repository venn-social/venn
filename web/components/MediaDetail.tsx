import { headers } from "next/headers";
import { notFound, redirect } from "next/navigation";
import { CoverReport } from "@/components/CoverReport";
import { DetailUnavailable } from "@/components/DetailUnavailable";
import { MediaCover } from "@/components/MediaCover";
import { StarIcon } from "@/components/Icon";
import { MediaActions } from "@/components/MediaActions";
import { MediaFriends } from "@/components/MediaFriends";
import { WatchLinks } from "@/components/WatchLinks";
import { regionFrom } from "@/lib/catalog/detail";
import { fetchMediaStanding } from "@/lib/hallOfFame";
import { fetchFriendStandings, yourStanding } from "@/lib/mediaSocial";
import { fetchMediaById, formatRuntime, loadMediaDetail } from "@/lib/mediaDetail";
import { mediaMetadata } from "@/lib/media";
import { createClient } from "@/lib/supabase/server";

interface MediaDetailProps {
  id: string;
}

/**
 * Everything worth knowing about one title, without deciding what frames
 * it. `/media/[id]` puts it in a page; the feed's intercepted route puts
 * the same component in a dialog, which is the whole reason it is a
 * component — a modal that re-implemented the page would drift from it by
 * the second section.
 *
 * It renders from our own `media` row first and layers provider detail on
 * top, so it stays useful even when the provider is unreachable.
 */
export async function MediaDetail({ id }: MediaDetailProps) {
  const supabase = await createClient();
  const {
    data: { user }
  } = await supabase.auth.getUser();

  if (!user) {
    redirect("/login");
  }

  const media = await fetchMediaById(supabase, id);
  if (!media) {
    notFound();
  }

  // What this viewer has already done with it. Non-critical: the page is
  // worth reading whether or not we can say, so a failure leaves the
  // controls in their untouched state rather than taking the page down.
  const standing = await fetchMediaStanding(supabase, {
    userId: user.id,
    mediaId: media.id
  }).catch(() => null);

  // Who you follow that has it. Non-critical in the same way the standing
  // is: the screen is worth reading without it, and an empty list and a
  // failed query render identically on purpose — neither is worth an error
  // box over a synopsis.
  const friends = await fetchFriendStandings(supabase, {
    viewerId: user.id,
    mediaId: media.id
  }).catch(() => []);

  // The provider is called in-process rather than over HTTP to our own
  // API. Building an outbound URL from the request's Host header and
  // forwarding the session cookie to it would let a spoofed Host ship that
  // cookie to an attacker; there's no reason for a Server Component to
  // round-trip through its own origin at all.
  const detail = await loadMediaDetail(media, regionFrom(await headers()));

  const metadata = mediaMetadata(media);
  const runtime = formatRuntime(detail.runtime);

  return (
    <>
      <div className="flex items-start gap-4">
        <div className="w-[120px] shrink-0">
          <MediaCover media={media} />
          {/* Under the picture, because that is the only place on the screen
              where "this one is wrong" means anything. */}
          <CoverReport
            userId={user.id}
            mediaId={media.id}
            mediaTitle={media.title}
            hasCover={Boolean(media.coverUrl)}
          />
        </div>

        <div className="flex flex-1 flex-col gap-1">
          <h1 className="text-xl font-semibold text-(--color-text-primary)">{media.title}</h1>
          {metadata && <p className="text-(--color-text-secondary)">{metadata}</p>}

          <div className="mt-1 flex flex-wrap gap-x-3 gap-y-1 text-sm text-(--color-text-secondary)">
            {runtime && <span>{runtime}</span>}
            {detail.pageCount && <span>{detail.pageCount} pages</span>}
            {detail.rating !== null && (
              <span className="flex items-center gap-1">
                <StarIcon size={14} className="text-(--color-accent)" /> {detail.rating.toFixed(1)}
              </span>
            )}
          </div>
        </div>

        {/* Top right, and three of them: what you have already done with a
            title is the first thing you want to know when you open it, and
            a single "Log this" button answered none of it. */}
        <MediaActions
          userId={user.id}
          mediaId={media.id}
          mediaKind={media.kind}
          initialStanding={standing}
        />
      </div>

      {/* In words, under the three glyphs that already imply it. The lit
          states answer "can I still do this"; they never answered "what did
          I say about this", which is the first thing a tester asked a title
          to tell them. Server-rendered from the same standing the controls
          start from, so the two cannot disagree on arrival. */}
      {standing && (
        <p className="-mt-3 text-sm text-(--color-text-secondary)">
          {yourStanding(standing.action, standing.rating, media.kind, standing.hallPosition !== null)}
        </p>
      )}

      <MediaFriends standings={friends} kind={media.kind} />

      {detail.unavailable && <DetailUnavailable />}

      {detail.overview && (
        <section className="flex flex-col gap-2">
          <h2 className="font-semibold text-(--color-text-primary)">About</h2>
          <p className="text-(--color-text-primary)">{detail.overview}</p>
        </section>
      )}

      <WatchLinks links={detail.watchLinks} region={detail.watchRegion} kind={media.kind} />

      {detail.creators.length > 0 && (
        <section className="flex flex-col gap-2">
          <h2 className="font-semibold text-(--color-text-primary)">
            {detail.creators[0].role === "Author"
              ? "Author"
              : detail.creators[0].role === "Artist"
                ? "Artist"
                : "Directed by"}
          </h2>
          <p className="text-(--color-text-primary)">
            {detail.creators.map((person) => person.name).join(", ")}
          </p>
        </section>
      )}

      {detail.credits.length > 0 && (
        <section className="flex flex-col gap-2">
          <h2 className="font-semibold text-(--color-text-primary)">Cast</h2>
          <ul className="flex flex-col gap-1">
            {detail.credits.map((person) => (
              <li key={`${person.name}-${person.role ?? ""}`} className="text-sm">
                <span className="text-(--color-text-primary)">{person.name}</span>
                {person.role && (
                  <span className="text-(--color-text-secondary)"> as {person.role}</span>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {detail.genres.length > 0 && (
        <section className="flex flex-col gap-2">
          <h2 className="font-semibold text-(--color-text-primary)">Genres</h2>
          <div className="flex flex-wrap gap-2">
            {detail.genres.map((genre) => (
              <span
                key={genre}
                className="rounded-pill bg-(--color-surface-strong) px-3 py-1 text-sm text-(--color-text-secondary)"
              >
                {genre}
              </span>
            ))}
          </div>
        </section>
      )}

      {detail.sourceUrl && (
        <a
          href={detail.sourceUrl}
          target="_blank"
          rel="noopener noreferrer"
          className="text-sm font-semibold text-(--color-accent)"
        >
          More on {sourceLabel(media.externalSource)} ↗
        </a>
      )}
    </>
  );
}

function sourceLabel(source: string | null): string {
  switch (source) {
    case "tmdb":
      return "TMDB";
    case "openlibrary":
      return "OpenLibrary";
    case "musicbrainz":
      return "MusicBrainz";
    default:
      return "the source";
  }
}
