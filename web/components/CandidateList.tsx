"use client";

import { BookmarkIcon, CheckIcon, InfoIcon, PlusIcon } from "@/components/Icon";
import { MediaKindIcon } from "@/components/MediaKindIcon";
import type { MediaCandidate } from "@/lib/catalog/types";
import { kindNoun } from "@/lib/media";
import { SAVED_SHELF, wantLabel } from "@/lib/savedShelf";

interface CandidateListProps {
  candidates: MediaCandidate[];
  onPick: (candidate: MediaCandidate) => void;
  /**
   * Save a result without opening the composer. Omitted where there is
   * nobody to save it for.
   */
  onSave?: (candidate: MediaCandidate) => void;
  /** Ids already saved this session, so the control can say so. */
  savedIds?: ReadonlySet<string>;
  /** The id currently being written, so its control can go quiet. */
  savingId?: string | null;
  /**
   * Open the result's page, for hosts whose row tap does something else.
   *
   * Every surface that lists results had exactly one of these two actions
   * and no way to reach the other: the composer's row went straight to the
   * log form with no way to read about the thing first, and Explorer's row
   * went to the page with no way to log it from there. Both were one tap
   * from what you wanted and no taps from the other one.
   */
  onDetails?: (candidate: MediaCandidate) => void;
  /** Log the result, for hosts whose row tap opens the page instead. */
  onLog?: (candidate: MediaCandidate) => void;
  /**
   * The id whose row tap is still working, so the row says so.
   *
   * Explorer has to write a catalog row before there is a page to go to,
   * which is a round trip the tap gives no sign of; the row looked dead
   * and invited a second tap.
   */
  openingId?: string | null;
}

/**
 * Search results — cover thumb, title, a kind glyph with "2023 · Celine
 * Song" metadata, and up to three controls.
 *
 * The row's own tap is the host's primary action, and the controls beside
 * it are the ones that tap does not cover. The composer's tap opens the log
 * form and so carries an **About** control; Explorer's tap opens the page
 * and so carries a **Log** one. Both carry the bookmark. Nobody gets all
 * three, because three glyphs and a cover leaves no room for a title on a
 * phone — and the one the tap already does would be the dead one.
 *
 * The older shape of this component had exactly one action per surface and
 * no way to reach the other.
 *
 * The bookmark is the point of this component now. Saying "I want to read
 * this" used to mean picking the result, waiting for the composer, and then
 * choosing the quieter of two buttons in the row where a confirm/cancel
 * pair normally sits — a flow built around having finished something, used
 * to say you have not started it. The intent belongs on the result itself,
 * next to the thing it refers to.
 *
 * The row stays one button for picking, and the bookmark is its sibling
 * rather than a child: a button inside a button is not valid HTML and the
 * nested one never receives the click.
 */
export function CandidateList({
  candidates,
  onPick,
  onSave,
  savedIds,
  savingId = null,
  onDetails,
  onLog,
  openingId = null
}: CandidateListProps) {
  return (
    <ul className="flex flex-col divide-y divide-(--color-separator)">
      {candidates.map((candidate) => {
        const metadata = [candidate.year?.toString(), candidate.primaryCreator]
          .filter((part): part is string => Boolean(part))
          .join(" · ");
        const saved = savedIds?.has(candidate.id) ?? false;

        return (
          <li key={candidate.id} className="flex items-center gap-0.5">
            <button
              type="button"
              onClick={() => onPick(candidate)}
              disabled={openingId === candidate.id}
              aria-busy={openingId === candidate.id}
              className="flex min-w-0 flex-1 items-center gap-3 py-2 text-left disabled:opacity-50"
            >
              <span className="flex h-[60px] w-[40px] shrink-0 items-center justify-center overflow-hidden rounded-sm bg-(--color-surface-strong)">
                {candidate.coverUrl && (
                  // eslint-disable-next-line @next/next/no-img-element -- see the Phase 3 spec on next/image
                  <img
                    src={candidate.coverUrl}
                    alt=""
                    loading="lazy"
                    className="h-full w-full object-cover"
                  />
                )}
              </span>
              <span className="flex min-w-0 flex-col">
                <span className="truncate font-medium text-(--color-text-primary)">
                  {candidate.title}
                </span>
                {/* The kind, as a glyph on the metadata line. An "All"
                    search mixes four of them and the covers do not say
                    which is which — a film poster and a book jacket are
                    the same portrait rectangle, and at 40px a sleeve and a
                    paperback are the same picture. */}
                <span className="flex min-w-0 items-center gap-1.5 text-sm text-(--color-text-secondary)">
                  <MediaKindIcon kind={candidate.kind} size={13} decorative />
                  <span className="truncate">{metadata || kindNoun(candidate.kind)}</span>
                </span>
              </span>
            </button>

            {onDetails && (
              <button
                type="button"
                onClick={() => onDetails(candidate)}
                aria-label={`About ${candidate.title}`}
                title={`About ${candidate.title}`}
                className="flex h-11 w-9 shrink-0 items-center justify-center rounded-pill text-(--color-text-secondary) hover:text-(--color-text-primary)"
              >
                <InfoIcon size={18} />
              </button>
            )}

            {onLog && (
              <button
                type="button"
                onClick={() => onLog(candidate)}
                aria-label={`Log ${candidate.title}`}
                title={`Log ${candidate.title}`}
                className="flex h-11 w-9 shrink-0 items-center justify-center rounded-pill text-(--color-text-secondary) hover:text-(--color-text-primary)"
              >
                <PlusIcon size={18} />
              </button>
            )}

            {onSave && (
              <button
                type="button"
                disabled={saved || savingId === candidate.id}
                onClick={() => onSave(candidate)}
                // The verb, not the shelf: on a book this reads "Want to
                // read", which is the whole reason the control exists.
                aria-label={saved ? `In ${SAVED_SHELF}` : wantLabel(candidate.kind)}
                title={saved ? `In ${SAVED_SHELF}` : wantLabel(candidate.kind)}
                className={
                  saved
                    ? "flex h-11 w-9 shrink-0 items-center justify-center rounded-pill text-(--color-accent)"
                    : "flex h-11 w-9 shrink-0 items-center justify-center rounded-pill text-(--color-text-secondary) hover:text-(--color-text-primary) disabled:opacity-50"
                }
              >
                {saved ? <CheckIcon size={18} /> : <BookmarkIcon size={18} />}
              </button>
            )}
          </li>
        );
      })}
    </ul>
  );
}
